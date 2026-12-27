using Mono.Cecil;
using Mono.Cecil.Cil;
using Mono.Cecil.Rocks;

namespace AsmPatch;

/// <summary>Makes Silksong call SilksongSpeed.dll (SilksongSpeed.cs) where it does slow work it need not do.</summary>
sealed class SilksongSpeedPatch : Patch
{
    public override string Name => "silksong-speed";
    public override string Summary => "Silksong: slow searches remembered, start-up work moved off the frames";
    public override Kind Kind => Kind.Optimize;
    public override bool OptIn => true;

    Result result;
    Game game;
    TypeDefinition helper;

    public override Result Run(Game game, bool apply)
    {
        this.game = game;
        var main = game.Load("Assembly-CSharp")?.MainModule;
        if (main?.GetType("HeroController") == null) return Result.NotApplicable("not Silksong");
        helper = game.Load("SilksongSpeed")?.MainModule.GetType("SilksongSpeed");
        if (helper == null) return Result.Failed("SilksongSpeed.dll is missing from the managed input");
        if (main.AssemblyReferences.Any(r => r.Name == "SilksongSpeed")) return new Result { Outcome = Outcome.AlreadyApplied };
        result = new Result { Outcome = Outcome.Applied };
        if (!apply) { result.Details.Add("applies"); return result; }

        Searches(main);
        Searches(game.Load("TeamCherry.SharedUtils").MainModule);
        Bridges(game.Load("TeamCherry.NestedFadeGroup").MainModule);
        CallAtStart(Method(main.GetType("StartManager"), "Start"), "Prepare");
        CallAtStart(Method(main.GetType("UIManager"), "Start"), "MenuStarted");
        GiveBack(Method(main.GetType("GCManager"), "ForceCollect"));
        CallAtStart(Method(main.GetType("GameManager"), "ContinueGame"), "SaveChosen");
        // the second wait of the fade, on a screen that is black already
        var fade = Method(main.GetType("GameManager").NestedTypes.Single(t => t.Name.StartsWith("<RunContinueGame>")), "MoveNext").Body;
        fade.Instructions.Single(i => i.OpCode == OpCodes.Ldc_R4 && (float)i.Operand == 1.6f).Operand = 0.5f;
        PoolTakes(Method(main.GetType("ObjectPool"), "CreatePooledObjects"));
        Pool(main, "RunContinueGame");
        Pool(main, "RunStartNewGame");
        foreach (var type in new[] { "HeroController", "BattleScene" }) CollectInPlay(main.GetType(type));
        var clear = Method(main.GetType("SceneLoad"), "IsClearMemoryRequired").Body;
        clear.Instructions.Clear();
        clear.Instructions.Add(Instruction.Create(OpCodes.Call, Helper(main, "MemoryIsShort")));
        clear.Instructions.Add(Instruction.Create(OpCodes.Ret));
        // some doors, and opening a save, always ask for it
        var load = Method(main.GetType("SceneLoad").NestedTypes.Single(t => t.Name.StartsWith("<BeginRoutine>")), "MoveNext").Body;
        var asked = load.Instructions.Single(i => i.Operand is MethodReference m && m.Name == "get_IsUnloadAssetsRequired");
        asked.OpCode = OpCodes.Pop;
        asked.Operand = null;
        load.GetILProcessor().InsertAfter(asked, Instruction.Create(OpCodes.Ldc_I4_0));
        // it is asked twice in a load: before the next room is read, and after the old one is gone
        var first = load.Instructions.First(i => i.Operand is MethodReference m && m.Name == "IsClearMemoryRequired");
        var self = load.Method.DeclaringType.Fields.Single(f => f.Name.EndsWith("__this"));
        first.OpCode = OpCodes.Ldarg_0;
        first.Operand = null;
        var ask = Instruction.Create(OpCodes.Call, Helper(main, "MemoryIsNearlyGone"));
        load.GetILProcessor().InsertAfter(first, ask);
        load.GetILProcessor().InsertBefore(ask, Instruction.Create(OpCodes.Ldfld, self));
        result.Details.Add("SceneLoad: clears memory between rooms only when it is short");
        Tier(Method(main.GetType("CameraController"), "ApplyEffectConfiguration"));
        SameLanguage(game.Load("TeamCherry.Localization").MainModule);
        SkipToolkit(game.Load("UnityEngine.UIElementsModule").MainModule);
        MissingClasses(game.Load("PlayMaker").MainModule);
        return result;
    }

    /// <summary>PlayMaker looks a class up by name. When there is none it goes through every class of every library
    /// (2.2 s), and again the next time: it only trusts a remembered answer that is not "none". Dialogue does this
    /// in many rooms. Trust "none" too, and skip the search for a name with a dot, which it never can find:
    /// it compares with the names without their namespace.</summary>
    void MissingClasses(ModuleDefinition module)
    {
        var body = Method(module.GetType("HutongGames.PlayMaker.ReflectionUtils"), "GetGlobalType").Body;
        body.SimplifyMacros();
        var il = body.GetILProcessor();
        var remembered = body.Instructions.First(i => i.Operand is MethodReference m && m.Name == "TryGetValue");
        var unused = remembered.Next;
        if (unused.OpCode != OpCodes.Pop) throw new InvalidOperationException("GetGlobalType: TryGetValue's answer is used");
        var value = (VariableDefinition)remembered.Previous.Operand;
        var goOn = unused.Next;
        il.Replace(unused, il.Create(OpCodes.Brfalse, goOn));
        il.InsertBefore(goOn, il.Create(OpCodes.Ldloc, value));
        il.InsertBefore(goOn, il.Create(OpCodes.Ret));

        // "for (int j = 0" of the search, and the line after it
        var loop = body.Instructions.First(i => i.Operand is MethodReference m && m.Name == "Types");
        while (!(loop.OpCode == OpCodes.Ldc_I4 && (int)loop.Operand == 0 && loop.Next.Next.OpCode == OpCodes.Br)) loop = loop.Previous;
        var after = body.Instructions.First(i => i.Operand is MethodReference m && m.Name == "Remove");
        while (after.OpCode != OpCodes.Ldsfld) after = after.Previous;
        var indexOf = new MethodReference("IndexOf", module.TypeSystem.Int32, module.TypeSystem.String) { HasThis = true };
        indexOf.Parameters.Add(new ParameterDefinition(module.TypeSystem.Char));
        foreach (var i in new[]
        {
            il.Create(OpCodes.Ldarg, body.Method.Parameters[0]),
            il.Create(OpCodes.Ldc_I4, (int)'.'),
            il.Create(OpCodes.Callvirt, indexOf),
            il.Create(OpCodes.Ldc_I4_0),
            il.Create(OpCodes.Bge, after),
        }) il.InsertBefore(loop, i);
        body.OptimizeMacros();
        game.MarkChanged(module.Assembly);
        result.Details.Add($"{module.Name}: a class that does not exist is looked for once, and not in every library");
    }

    /// <summary>Unity describes about 60 UI Toolkit types to its data binding at every start (2,800
    /// methods, 1.5 s). The game's screens are not made with UI Toolkit, only its developers' statistics panel.</summary>
    void SkipToolkit(ModuleDefinition module)
    {
        var start = Method(module.GetType("UnityEngine.UIElements.UIElementsInitialization"), "InitializeUIElementsManaged");
        start.Body.Instructions.Clear();
        start.Body.Instructions.Add(Instruction.Create(OpCodes.Ret));
        game.MarkChanged(module.Assembly);
        result.Details.Add($"{module.Name}: UI Toolkit's data binding not set up at the start");
    }

    /// <summary>The camera's effects follow the graphics level chosen in the Video menu.</summary>
    void Tier(MethodDefinition method)
    {
        var tier = method.Body.Instructions.Single(i => i.Operand is MethodReference m && m.Name == "get_GraphicsTier");
        tier.OpCode = OpCodes.Call;
        tier.Operand = method.Module.ImportReference(Method(helper.Module.GetType("SilksongGraphics"), "Tier"));
        result.Details.Add("CameraController.ApplyEffectConfiguration: follows the graphics level");
    }

    /// <summary>The pool takes an object made ahead when there is one.</summary>
    void PoolTakes(MethodDefinition method)
    {
        var make = method.Body.Instructions.Single(i => i.Operand is MethodReference m && m.Name == "Instantiate" && m.Parameters.Count == 3);
        make.OpCode = OpCodes.Call;
        make.Operand = Helper(method.Module, "TakeAhead");
        result.Details.Add("ObjectPool.CreatePooledObjects: takes the objects made in the menu");
    }

    /// <summary>The coroutine that opens a save waits for the objects made ahead and uses that pool.</summary>
    void Pool(ModuleDefinition main, string name)
    {
        var manager = main.GetType("GameManager");
        var body = Method(manager.NestedTypes.Single(t => t.Name.StartsWith($"<{name}>")), "MoveNext").Body;
        var load = body.Instructions.Single(i => i.Operand is MethodReference m && m.Name == "LoadGlobalPoolPrefab");
        var box = Next(load, i => i.OpCode == OpCodes.Box);
        body.GetILProcessor().InsertAfter(box, Instruction.Create(OpCodes.Call, Helper(main, "PoolReady")));
        var make = Next(box, i => i.Operand is MethodReference m && m.Name == "Instantiate");
        make.OpCode = OpCodes.Call;
        make.Operand = Helper(main, "TakePool");
        result.Details.Add($"GameManager.{name}: object pool made ahead");
    }

    /// <summary>The full collections after a fall and after a fight, which stop the game in play.</summary>
    void CollectInPlay(TypeDefinition type)
    {
        int calls = 0;
        foreach (var method in type.NestedTypes.SelectMany(t => t.Methods).Where(m => m.HasBody))
        {
            foreach (var i in method.Body.Instructions.Where(i => i.Operand is MethodReference m && m.DeclaringType.Name == "GCManager" && m.Name == "Collect"))
            {
                i.Operand = Helper(type.Module, "CollectInPlay");
                calls++;
            }
        }
        result.Details.Add($"{type.Name}: {calls} full collections in play only when the heap is nearly full");
    }

    static Instruction Next(Instruction i, Func<Instruction, bool> wanted)
    {
        while (!wanted(i)) i = i.Next;
        return i;
    }

    /// <summary>Language.DoSwitch reads and decrypts all the texts again even for the language in use (0.6 s at the title).</summary>
    void SameLanguage(ModuleDefinition module)
    {
        var language = module.GetType("TeamCherry.Localization.Language");
        var body = Method(language, "DoSwitch").Body;
        var told = body.Instructions.Single(i => i.Operand is MethodReference m && m.Name == "OnSwitchedLanguage");
        var assets = body.Instructions.Single(i => i.OpCode == OpCodes.Ldtoken);
        var goOn = told.Next;
        var il = body.GetILProcessor();
        foreach (var i in new[]
        {
            il.Create(OpCodes.Ldarg_0),
            il.Create(OpCodes.Ldsfld, language.Fields.Single(f => f.Name == "_currentLanguage")),
            il.Create(OpCodes.Bne_Un, goOn),
            il.Create(OpCodes.Ldsfld, language.Fields.Single(f => f.Name == "_currentEntrySheets")),
            il.Create(OpCodes.Brtrue, assets),
        }) il.InsertBefore(goOn, i);
        game.MarkChanged(module.Assembly);
        result.Details.Add("Language.DoSwitch: texts kept when the language is the same");
    }

    static MethodDefinition Method(TypeDefinition type, string name) => type.Methods.Single(m => m.Name == name);

    MethodReference Helper(ModuleDefinition module, string name) => module.ImportReference(Method(helper, name));

    void GiveBack(MethodDefinition method)
    {
        var collect = method.Body.Instructions.Single(i => i.Operand is MethodReference m && m.Name == "Collect");
        method.Body.GetILProcessor().InsertAfter(collect, Instruction.Create(OpCodes.Call, Helper(method.Module, "GiveBack")));
        game.MarkChanged(method.Module.Assembly);
        result.Details.Add("GCManager.ForceCollect: returns free memory to the system after it");
    }

    void CallAtStart(MethodDefinition method, string name)
    {
        var il = method.Body.GetILProcessor();
        il.InsertBefore(method.Body.Instructions[0], il.Create(OpCodes.Call, Helper(method.Module, name)));
        game.MarkChanged(method.Module.Assembly);
        result.Details.Add($"{method.DeclaringType.Name}.{method.Name}: calls {name}");
    }

    /// <summary>FindObjectOfType&lt;T&gt;() and FindAnyObjectByType&lt;T&gt;() of the module's own classes
    /// become SilksongSpeed.Find&lt;T&gt;(), and T's constructors tell it that a T was made.</summary>
    void Searches(ModuleDefinition module)
    {
        var tracked = new Dictionary<string, TypeReference>();
        int calls = 0;
        foreach (var method in Cecil.AllTypes(module).SelectMany(t => t.Methods).Where(m => m.HasBody).ToList())
        {
            foreach (var i in method.Body.Instructions)
            {
                if (i.Operand is not GenericInstanceMethod call || call.Parameters.Count != 0 ||
                    call.DeclaringType.FullName != "UnityEngine.Object" ||
                    call.Name is not ("FindObjectOfType" or "FindAnyObjectByType")) continue;
                var wanted = call.GenericArguments[0];
                // a singleton base class searching for its own T: the base class's constructor is T's too
                var made = wanted is GenericParameter p && p.Owner == method.DeclaringType ? method.DeclaringType : Cecil.TryResolve(wanted);
                if (made == null || made.Module != module) continue;
                tracked.TryAdd(made.FullName, wanted);
                var find = new GenericInstanceMethod(Helper(module, "Find"));
                find.GenericArguments.Add(wanted);
                i.OpCode = OpCodes.Call;
                i.Operand = find;
                calls++;
            }
        }
        foreach (var (name, type) in tracked)
        {
            var madeCall = new GenericInstanceMethod(Helper(module, "Made"));
            madeCall.GenericArguments.Add(type);
            foreach (var ctor in module.GetType(name).Methods.Where(m => m.IsConstructor && !m.IsStatic))
            {
                var il = ctor.Body.GetILProcessor();
                il.InsertBefore(ctor.Body.Instructions[0], il.Create(OpCodes.Call, madeCall));
            }
        }
        game.MarkChanged(module.Assembly);
        result.Details.Add($"{module.Name}: {calls} searches for {tracked.Count} classes");
    }

    /// <summary>NestedFadeGroup.AddMissingBridgeComponents gets the types that carry the attribute from a list made here.</summary>
    void Bridges(ModuleDefinition module)
    {
        const string attribute = "NestedFadeGroupBridgeAttribute";
        var types = new List<string>();
        foreach (var assembly in game.Assemblies)
        {
            foreach (var type in Cecil.AllTypes(assembly.MainModule))
            {
                if (Cecil.Hierarchy(type).Any(t => t.CustomAttributes.Any(a => a.AttributeType.Name == attribute)))
                    types.Add($"{assembly.Name.Name}/{type.FullName.Replace('/', '+')}");
            }
        }
        var lambda = module.GetType("TeamCherry.NestedFadeGroup.NestedFadeGroup").NestedTypes.Single(t => t.Name == "<>c")
            .Methods.Single(m => m.Name.StartsWith("<AddMissingBridgeComponents>"));
        var call = lambda.Body.Instructions.Single(i => i.Operand is MethodReference m && m.Name == "GetTypes");
        lambda.Body.GetILProcessor().InsertBefore(call, Instruction.Create(OpCodes.Ldstr, string.Join(";", types)));
        call.OpCode = OpCodes.Call;
        call.Operand = Helper(module, "BridgeTypes");
        game.MarkChanged(module.Assembly);
        result.Details.Add($"{module.Name}: {types.Count} bridge types listed");
    }
}
