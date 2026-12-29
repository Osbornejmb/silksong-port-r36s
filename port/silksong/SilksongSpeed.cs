using System;
using System.Collections;
using System.Collections.Generic;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using Newtonsoft.Json;
using Newtonsoft.Json.Serialization;
using Newtonsoft.Json.UnityConverters;
using UnityEngine;
using UnityEngine.AddressableAssets;
using UnityEngine.ResourceManagement.AsyncOperations;

/// <summary>What SilksongSpeedPatch.cs makes the game call. Everything here gives the game the answer
/// its own code would have given, with less work or at a better moment.</summary>
public static class SilksongSpeed
{
    // ---- FindObjectOfType, remembered when the answer is "there is none" ----

    static class Search<T>
    {
        public static volatile bool MayExist;   // every T reports itself (Made), so none has been made until it is set
        public static bool OnlyInactive;    // last time there were some, all switched off or prefabs
    }

    /// <summary>Called by T's constructor. Unity runs it for every T it makes, prefabs included.</summary>
    public static void Made<T>()
    {
        Search<T>.MayExist = true;
    }

    /// <summary>FindObjectOfType, which walks every object in the game (about 50 ms on the handheld).
    /// Once no T exists at all, not even an inactive one, the answer stays "none" until one is made.</summary>
    public static T Find<T>() where T : UnityEngine.Object
    {
        if (!Search<T>.MayExist) return null;
        // The menu's scenery and the effects made ahead look for the hero when they wake up.
        // Before a save opens there is none, only the prefab.
        if ((makingAhead || !saveOpening) && typeof(T) == typeof(HeroController)) return null;
        T found = UnityEngine.Object.FindObjectOfType<T>();
        if (found == null && !Search<T>.OnlyInactive)
        {
            Search<T>.MayExist = false;     // before the check: a T made meanwhile sets it again
            if (Resources.FindObjectsOfTypeAll<T>().Length > 0) Search<T>.MayExist = Search<T>.OnlyInactive = true;
        }
        return found;
    }

    // ---- NestedFadeGroup's list of bridge components ----

    /// <summary>The game asks every type of every assembly for one attribute (1.5 s). The patch reads
    /// the same list from the assemblies' metadata: "assembly/type;assembly/type".</summary>
    public static Type[] BridgeTypes(Assembly assembly, string list)
    {
        // FullName is in memory already; GetName() reads each assembly's file from the card (0.4 s)
        string prefix = assembly.FullName.Substring(0, assembly.FullName.IndexOf(',')) + "/";
        var types = new List<Type>();
        foreach (string entry in list.Split(';'))
        {
            if (entry.StartsWith(prefix, StringComparison.Ordinal))
                types.Add(assembly.GetType(entry.Substring(prefix.Length), true));
        }
        return types.ToArray();
    }

    // ---- Work done on a second thread while the logos show ----

    static bool prepared;
    static AsyncOperationHandle<GameObject> poolFile, heroFile;
    static bool jitStartupFinished;
    [DllImport("__Internal")] static extern void jitwarm_finish_startup();

    /// <summary>Called when the logo scene starts. The save data's JSON description takes 1.1 s to
    /// build and the serializer keeps it, so build it before the title screen asks.</summary>
    public static void Prepare()
    {
        if (prepared) return;
        prepared = true;
        // The pool and the hero take 4 s to read. Read now, they are there when the menu opens; read in the menu,
        // they would hold up its first file clean-up and freeze it for as long. The names are GameManager's.
        poolFile = Addressables.LoadAssetAsync<GameObject>("GlobalPool");
        heroFile = Addressables.LoadAssetAsync<GameObject>("Hero_Hornet");
        IContractResolver resolver = UnityConverterInitializer.defaultUnityConvertersSettings.ContractResolver;
        if (resolver == null) resolver = JsonSerializer.Create().ContractResolver;
        var thread = new Thread(() => PrepareOnThread(resolver));
        thread.IsBackground = true;
        thread.Name = "SilksongSpeed";
        thread.Start();
    }

    static void PrepareOnThread(IContractResolver resolver)
    {
        try
        {
            var seen = new HashSet<Type>();
            PrepareContract(resolver, typeof(PlayerData), seen);
            PrepareContract(resolver, typeof(SceneData), seen);
            PrepareContract(resolver, typeof(SaveGameData), seen);
            DateTime now = DateTime.Now;    // reads the time zone file the first time
            // The first search by name in a library makes an index of its classes, from cold pages of its file.
            // An event does that in play, about 0.15 s: do it here.
            foreach (Assembly assembly in AppDomain.CurrentDomain.GetAssemblies())
            {
                assembly.GetType("none");
            }
        }
        catch (Exception e)
        {
            Debug.LogWarning("SilksongSpeed: preparing stopped: " + e);
        }
    }

    static void PrepareContract(IContractResolver resolver, Type type, HashSet<Type> seen)
    {
        if (type == null || !seen.Add(type)) return;
        JsonContract contract = resolver.ResolveContract(type);
        if (contract is JsonObjectContract)
        {
            foreach (JsonProperty property in ((JsonObjectContract)contract).Properties)
            {
                if (!property.Ignored) PrepareContract(resolver, property.PropertyType, seen);
            }
        }
        else if (contract is JsonArrayContract)
        {
            PrepareContract(resolver, ((JsonArrayContract)contract).CollectionItemType, seen);
        }
        else if (contract is JsonDictionaryContract)
        {
            PrepareContract(resolver, ((JsonDictionaryContract)contract).DictionaryKeyType, seen);
            PrepareContract(resolver, ((JsonDictionaryContract)contract).DictionaryValueType, seen);
        }
    }

    // ---- Garbage collection in play ----

    static long usedAfterCollect;       // bytes, set by GiveBack

    /// <summary>Instead of GCManager.Collect() after a fall or a fight: a full collection stops the
    /// game for 0.3 to 0.9 s here. The next door collects anyway, so only do it when much has piled up.</summary>
    public static void CollectInPlay()
    {
        if (GCManager.GetMonoHeapUsage() - usedAfterCollect > 80 << 20) GCManager.Collect();
    }

    // ---- Clearing memory between rooms ----

    /// <summary>Instead of SceneLoad.IsClearMemoryRequired, which compares with half of the memory and so says
    /// yes at every door here (1.5 to 2.5 s each). Ask the system what is really left.</summary>
    public static bool MemoryIsShort()
    {
        return MemoryIsLow(250, 96);
    }

    /// <summary>The same question before the next room is read. The old room is still there, so clearing frees less and
    /// stops the game for over a second: only when there is almost nothing left, or when the next room is a very large
    /// one. A room takes 4 to 5 times the size of its file: usually under 30 MB, but 200 for the largest (48 MB).</summary>
    public static bool MemoryIsNearlyGone(SceneLoad load)
    {
        var file = new System.IO.FileInfo("Game_Data/StreamingAssets/aa/StandaloneLinux64/scenes_scenes_scenes/" + load.TargetSceneName.ToLowerInvariant() + ".bundle");
        int size = file.Exists ? (int)(file.Length >> 20) : 0;
        return MemoryIsLow(Math.Max(150, 100 + 6 * size), Math.Min(96, 32 + 2 * size));
    }

    static bool MemoryIsLow(int combinedLimit, int physicalLimit)
    {
        int available = -1, swap = 0;
        try
        {
            foreach (string line in System.IO.File.ReadLines("/proc/meminfo"))
            {
                if (line.StartsWith("MemAvailable:", StringComparison.Ordinal)) available = Megabytes(line);
                if (line.StartsWith("SwapFree:", StringComparison.Ordinal)) swap = Megabytes(line);
            }
        }
        catch (System.IO.IOException) { return true; }
        if (available < 0 || available + swap < combinedLimit) return true;
        // Logical zram capacity is not physical headroom. Keep a reserve at scene
        // boundaries on the 1.1 R36S profile so free swap cannot suppress cleanup.
        bool pressure = available < physicalLimit && Application.unityVersion == "6000.0.61f1" &&
            Environment.GetEnvironmentVariable("SILKSONG_R36S") == "1" &&
            Environment.GetEnvironmentVariable("SILKSONG_R36S_MEMORY_PRESSURE") != "0";
        if (pressure) Debug.Log($"[memory] room cleanup: {available} MiB available, {swap} MiB swap free");
        return pressure;
    }

    static int Megabytes(string line)
    {
        string[] words = line.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
        return int.Parse(words[1]) / 1024;
    }

    [DllImport("pace.so")] static extern void return_free_blocks();
    [DllImport("libc.so.6")] static extern int malloc_trim(IntPtr keep);

    /// <summary>Called after each full collection. One room with very much in it made the game 170 MB larger for good:
    /// the heaps keep the space they once needed. Return Mono's free blocks (pace.c) and the C library's free pages.</summary>
    public static void GiveBack()
    {
        try
        {
            return_free_blocks();
        }
        catch (Exception e) when (e is DllNotFoundException || e is EntryPointNotFoundException)
        {
            // without pace.so (UA_PACE=0) only the C library's pages go back
        }
        malloc_trim(IntPtr.Zero);
        usedAfterCollect = GCManager.GetMonoHeapUsage();
    }

    // ---- Objects made ahead, a few per frame, while the menu is open ----

    // Opening a save makes hundreds of effects and keeps them ready: the 'global pool' and the hero's
    // own pools, 6 to 8 s of still black screen. Here the same objects are made while the player is in
    // the menu and set aside. The game's pool code then takes one instead of making one (TakeAhead);
    // what is not finished in time, it makes itself as before.

    const BindingFlags Hidden = BindingFlags.Static | BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public;
    static readonly Dictionary<GameObject, Stack<GameObject>> ahead = new Dictionary<GameObject, Stack<GameObject>>();
    static GameObject pool;             // the global pool made here and not yet given to the game
    static IEnumerator<bool> work;      // one step makes one object
    static bool makingAhead;
    static bool saveOpening;            // the screen fades to black: a long frame does not show
    // these take 0.5 to 0.8 s each and would freeze the menu
    static readonly HashSet<string> large = new HashSet<string> { "Stun Effect", "Dazed Effect" };
    static int slice = 60;              // ms of this work in a frame

    /// <summary>Called when the menu starts.</summary>
    public static void MenuStarted()
    {
        ahead.Clear();
        pool = null;
        work = null;
        saveOpening = false;
        SilksongGraphics.MenuStarted();
        GameManager.instance.StartCoroutine(MakeInMenu());
    }

    static IEnumerator MakeInMenu()
    {
        GameManager game = GameManager.instance;
        while (UIManager.instance == null || UIManager.instance.menuState != GlobalEnums.MainMenuState.MAIN_MENU) yield return null;
        yield return new WaitForSecondsRealtime(1f);
        AsyncOperationHandle<GameObject> poolPrefab = game.LoadGlobalPoolPrefab();
        AsyncOperationHandle<GameObject> heroPrefab = game.LoadHeroPrefab();
        ReleaseStartupPrefabs();
        while (!poolPrefab.IsDone || !heroPrefab.IsDone) yield return null;
        if (work != null || HeroController.SilentInstance != null) yield break;
        work = Steps(poolPrefab.Result, heroPrefab.Result);
        slice = 6;      // more makes the menu itself stutter
        IEnumerator slices = Slices();
        while (slices.MoveNext()) yield return null;
    }

    /// <summary>What the game waits for while a save opens, instead of the pool's prefab alone: the rest of the work, in longer slices.</summary>
    public static object PoolReady(object handle)
    {
        FinishJitStartup();
        return Finish((AsyncOperationHandle<GameObject>)handle);
    }

    static IEnumerator Finish(AsyncOperationHandle<GameObject> poolPrefab)
    {
        saveOpening = true;     // a new game does not call SaveChosen
        slice = 60;
        AsyncOperationHandle<GameObject> heroPrefab = GameManager.instance.LoadHeroPrefab();
        ReleaseStartupPrefabs();
        while (!poolPrefab.IsDone || !heroPrefab.IsDone) yield return null;
        if (work == null) work = Steps(poolPrefab.Result, heroPrefab.Result);
        IEnumerator slices = Slices();
        while (slices.MoveNext()) yield return null;
    }

    /// <summary>Called when the player opens a save: the screen fades to black, so more of the work fits in a frame.</summary>
    public static void SaveChosen()
    {
        FinishJitStartup();
        slice = 60;
        saveOpening = true;
        // Read the saved room meanwhile, the way the game does it when the hero dies: the loading thread
        // has nothing to do while the objects are made, and the game's own loading code takes this room.
        GameManager game = GameManager.instance;
        if (game.playerData.IsAct3IntroQueued) return;      // opens with another scene
        object[] respawn = new object[2];                   // out scene, out marker
        typeof(GameManager).GetMethod("GetRespawnInfo", Hidden).Invoke(game, respawn);
        // a room that waits holds up all later loads: first let those the game blocks on finish
        AsyncLoadOrderingManager.DoActionAfterAllLoadsComplete(() => ScenePreloader.SpawnPreloader((string)respawn[0], UnityEngine.SceneManagement.LoadSceneMode.Additive));
    }

    static void ReleaseStartupPrefabs()
    {
        // GameManager has acquired the same Addressables operations. Its handles
        // now control their lifetime, including when it unloads the prefabs.
        ReleaseStartupPrefab(ref poolFile);
        ReleaseStartupPrefab(ref heroFile);
    }

    static void ReleaseStartupPrefab(ref AsyncOperationHandle<GameObject> handle)
    {
        if (handle.IsValid()) Addressables.Release(handle);
        handle = default;
    }

    static void FinishJitStartup()
    {
        if (jitStartupFinished || Environment.GetEnvironmentVariable("SILKSONG_R36S") != "1") return;
        jitStartupFinished = true;
        try { jitwarm_finish_startup(); }
        catch (Exception e) when (e is DllNotFoundException || e is EntryPointNotFoundException)
        {
            // Older hosts can still run the managed helper.
        }
    }

    static IEnumerator Slices()
    {
        IEnumerator<bool> mine = work;      // a step says false when there is nothing to do in this frame
        var clock = new System.Diagnostics.Stopwatch();
        while (true)
        {
            clock.Restart();
            while (clock.ElapsedMilliseconds < slice)
            {
                if (work != mine || !mine.MoveNext()) yield break;
                if (!mine.Current) break;
            }
            yield return null;
        }
    }

    static IEnumerator<bool> Steps(GameObject poolPrefab, GameObject heroPrefab)
    {
        if (poolPrefab == null || heroPrefab == null) yield break;
        pool = UnityEngine.Object.Instantiate(poolPrefab);
        ObjectPool made = pool.GetComponent<ObjectPool>();
        // a second pool destroys itself: then the first one is in use and complete
        if (made == null || ObjectPool.instance != made) yield break;
        yield return true;
        Dictionary<GameObject, int> wanted = Wanted(made, heroPrefab);
        // The game makes the global pool before the hero and the hero's own objects after. Those may look for
        // the hero when they wake up, so make them asleep: they wake when the game takes them.
        var beforeHero = new HashSet<GameObject>();
        if (made.startupPools != null)
        {
            foreach (ObjectPool.StartupPool entry in made.startupPools) beforeHero.Add(entry.prefab);
        }
        var asleep = new GameObject("SilksongSpeed asleep");
        asleep.transform.SetParent(made.transform);
        asleep.SetActive(false);
        MethodInfo creating = typeof(ObjectPool).GetProperty("IsCreatingPool", Hidden).GetSetMethod(true);
        var order = new List<KeyValuePair<GameObject, int>>();
        foreach (KeyValuePair<GameObject, int> entry in wanted) if (entry.Key != null && !large.Contains(entry.Key.name)) order.Add(entry);
        foreach (KeyValuePair<GameObject, int> entry in wanted) if (entry.Key != null && large.Contains(entry.Key.name)) order.Add(entry);
        foreach (KeyValuePair<GameObject, int> entry in order)
        {
            GameObject prefab = entry.Key;
            while (prefab != null && large.Contains(prefab.name) && !saveOpening) yield return false;
            if (prefab == null || prefab.GetComponent<ActiveRecycler>() != null) continue;
            Stack<GameObject> list;
            if (!ahead.TryGetValue(prefab, out list))
            {
                list = new Stack<GameObject>();
                ahead.Add(prefab, list);
            }
            for (int i = 0; i < entry.Value; i++)
            {
                if (made == null) yield break;
                creating.Invoke(null, new object[] { true });
                makingAhead = true;
                try
                {
                    bool awake = beforeHero.Contains(prefab);
                    GameObject one = UnityEngine.Object.Instantiate(prefab, awake ? made.transform : asleep.transform, true);
                    if (awake) one.SetActive(false);
                    list.Push(one);
                }
                finally
                {
                    creating.Invoke(null, new object[] { false });
                    makingAhead = false;
                }
                yield return true;
            }
        }
    }

    /// <summary>How many of each object the game will ask for: ObjectPool.CreateStartupPools' sizes, then what
    /// PersonalObjectPool's OnAwake (one pool takes over the others' entries) and CreatePool add for the hero.</summary>
    static Dictionary<GameObject, int> Wanted(ObjectPool made, GameObject heroPrefab)
    {
        var counts = new Dictionary<GameObject, int>();
        if (made.startupPools != null)
        {
            foreach (ObjectPool.StartupPool entry in made.startupPools) Add(counts, entry.prefab, entry.size, true);
        }
        PersonalObjectPool[] pools = heroPrefab.GetComponentsInChildren<PersonalObjectPool>(true);
        var takenOver = new HashSet<PersonalObjectPool>();
        foreach (PersonalObjectPool taker in pools)
        {
            if (taker.StealFromParent == null) continue;
            var largest = new Dictionary<GameObject, int>();
            foreach (PersonalObjectPool child in taker.StealFromParent.GetComponentsInChildren<PersonalObjectPool>(true))
            {
                if (child == taker || child.startupPool == null || !takenOver.Add(child)) continue;
                foreach (StartupPool entry in child.startupPool) Add(largest, entry.prefab, entry.size, true);
            }
            foreach (KeyValuePair<GameObject, int> entry in largest) Add(counts, entry.Key, entry.Value * 2, false);
        }
        foreach (PersonalObjectPool personal in pools)
        {
            if (personal.startupPool == null || takenOver.Contains(personal)) continue;
            foreach (StartupPool entry in personal.startupPool) Add(counts, entry.prefab, entry.size, entry.shared);
        }
        return counts;
    }

    static void Add(Dictionary<GameObject, int> counts, GameObject prefab, int size, bool shared)
    {
        if (prefab == null) return;
        int have;
        counts.TryGetValue(prefab, out have);
        counts[prefab] = shared ? Math.Max(have, size) : have + size;
    }

    /// <summary>In ObjectPool.CreatePooledObjects, instead of Instantiate(prefab, parent, true).</summary>
    public static GameObject TakeAhead(GameObject prefab, Transform parent, bool worldPositionStays)
    {
        Stack<GameObject> list;
        while (ahead.TryGetValue(prefab, out list) && list.Count > 0)
        {
            GameObject one = list.Pop();
            if (one == null) continue;
            if (one.transform.parent != parent) one.transform.SetParent(parent, true);
            return one;
        }
        return UnityEngine.Object.Instantiate(prefab, parent, worldPositionStays);
    }

    /// <summary>Instead of Instantiate(global pool prefab) while a save opens.</summary>
    public static GameObject TakePool(GameObject prefab)
    {
        GameObject made = pool;
        pool = null;
        int left = 0, kinds = 0;
        foreach (Stack<GameObject> list in ahead.Values) { left += list.Count; kinds++; }
        Debug.Log("SilksongSpeed: " + left + " objects of " + kinds + " kinds made ahead");
        return made != null ? made : UnityEngine.Object.Instantiate(prefab);
    }
}
