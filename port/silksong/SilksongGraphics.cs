using System;
using System.Reflection;
using TeamCherry.SharedUtils;
using UnityEngine;
using UnityEngine.UI;

/// <summary>The "Graphics level" row in the Video menu and what each level leaves out. Only the picture changes:
/// enemies, attacks, platforms and the hero are drawn in every level.</summary>
public class SilksongGraphics : MonoBehaviour
{
    [Flags]
    public enum Cut
    {
        None = 0,
        Effects = 1,            // the game's own low graphics tier: glow only where a room needs it, no noise
        FewParticles = 2,       // the game's own Particle Effects: Low
        SlowBackground = 4,     // the far background, blurred anyway, is drawn again every third frame only while the camera stands still
        NoBackground = 8,       // the far background is not drawn at all
        SmallPicture = 16,      // the world is drawn at 352x220 and stretched
        TinyPicture = 32,       // ... at 256x160
        MediumPicture = 64,     // ... at 512x320
        SmallerWhenHeavy = 128  // ... at 352x220 in a room that cannot keep 30 pictures a second
    }

    public static readonly string[] Names = { "Original", "Light", "Low", "Potato" };

    static readonly bool r36s = Environment.GetEnvironmentVariable("SILKSONG_R36S") == "1";
    static readonly string[] Descriptions = r36s ? new[]
    {
        "Full size, all effects.",
        "512 x 320, less glow and fewer particles. Heavy rooms use 352 x 220.",
        "352 x 220, less glow and fewer particles.",
        "256 x 160, no far background."
    } : new[]
    {
        "Everything the game draws.",
        "Less glow, fewer particles. Heavy rooms get softer.",
        "Also a softer, smaller picture.",
        "No far background, big pixels. Fastest."
    };

    static readonly Cut[] Levels = r36s ? new[]
    {
        Cut.None,
        Cut.Effects | Cut.FewParticles | Cut.MediumPicture | Cut.SmallerWhenHeavy,
        Cut.Effects | Cut.FewParticles | Cut.SmallPicture,
        Cut.Effects | Cut.FewParticles | Cut.NoBackground | Cut.TinyPicture
    } : new[]
    {
        Cut.None,
        Cut.Effects | Cut.FewParticles | Cut.SlowBackground | Cut.MediumPicture | Cut.SmallerWhenHeavy,
        Cut.Effects | Cut.FewParticles | Cut.SlowBackground | Cut.SmallPicture,
        Cut.Effects | Cut.FewParticles | Cut.NoBackground | Cut.TinyPicture
    };

    static string Setting => r36s ? "SilksongGraphicsR36S" : "SilksongSpeedGraphics";
    static int level = -1;     // not read yet
    static Cut cuts;
    static SilksongGraphics instance;

    // SILKSONG_GRAPHICS=0 in port.env: no row in the menu, and the picture stays as the port sets it
    static readonly bool off = Environment.GetEnvironmentVariable("SILKSONG_GRAPHICS") == "0";

    static bool Has(Cut cut) { return (cuts & cut) != 0; }

    public static int Level
    {
        get
        {
            if (level < 0) level = Mathf.Clamp(PlayerPrefs.GetInt(Setting, 2), 0, Levels.Length - 1);
            return level;
        }
        set
        {
            level = value;
            PlayerPrefs.SetInt(Setting, value);
            PlayerPrefs.Save();
            Use(Levels[Level]);
        }
    }

    /// <summary>Called when the menu starts.</summary>
    public static void MenuStarted()
    {
        if (off) return;
        try { AddRow(UIManager.instance); }
        catch (Exception e) { Debug.LogWarning("SilksongSpeed: no graphics level in the Video menu: " + e); }
        Use(Levels[Level]);
    }

    static MenuOptionHorizontal row;
    static Text description;

    /// <summary>Copies the Particle Effects row of the advanced settings to the top of the Video menu.</summary>
    static void AddRow(UIManager ui)
    {
        MenuOptionHorizontal model = ui.particlesOption.GetComponent<MenuOptionHorizontal>();
        MenuButtonList list = ui.videoMenuScreen.GetComponent<MenuButtonList>();
        Transform copy = Instantiate(model.transform.parent, ui.videoMenuScreen.transform.Find("Content"), false);
        copy.name = "GraphicsLevelSetting";
        copy.SetAsFirstSibling();
        row = copy.GetComponentInChildren<MenuOptionHorizontal>(true);
        DestroyImmediate(row.GetComponent<MenuSetting>());
        row.menuSetting = null;
        row.localizeText = false;
        row.optionList = Names;
        row.selectedOptionIndex = Level;
        foreach (AutoLocalizeTextUI translated in copy.GetComponentsInChildren<AutoLocalizeTextUI>(true)) DestroyImmediate(translated);
        row.transform.Find("Label").GetComponent<Text>().text = "Graphics Level:";
        description = row.transform.Find("Description").GetComponent<Text>();
        description.text = Descriptions[Level];

        // the list of rows the cursor walks through is private
        const BindingFlags hidden = BindingFlags.Instance | BindingFlags.NonPublic;
        FieldInfo entriesField = typeof(MenuButtonList).GetField("entries", hidden);
        Array old = (Array)entriesField.GetValue(list);
        Type entryType = entriesField.FieldType.GetElementType();
        object entry = Activator.CreateInstance(entryType);
        entryType.GetField("selectable", hidden).SetValue(entry, row);
        Array longer = Array.CreateInstance(entryType, old.Length + 1);
        longer.SetValue(entry, 0);
        old.CopyTo(longer, 1);
        entriesField.SetValue(list, longer);
    }

    public static void Use(Cut wanted)
    {
        cuts = wanted;
        smaller = false;
        SetPictureSize();
        GameManager game = GameManager.instance;
        game.gameSettings.particleEffectsLevel = Has(Cut.FewParticles) ? 0 : 1;
        game.RefreshParticleSystems();
        GameCameras cameras = GameCameras.SilentInstance;
        if (cameras == null) return;
        if (instance == null) instance = cameras.gameObject.AddComponent<SilksongGraphics>();
        instance.scene.farClipPlane = instance.farthest;    // LightBlurredBackground takes it as the farthest when it is switched on
        cameras.GetComponent<LightBlurredBackground>().enabled = !Has(Cut.NoBackground);
        cameras.cameraController.ApplyEffectConfiguration();
    }

    static bool smaller;       // this room is too heavy
    static bool slowBefore;    // the 60 pictures before these were slow too: not a single hitch
    static int pictures;       // drawn since measureFrom
    static float measureFrom;
    int loggedWidth = -1, loggedHeight = -1, loggedLevel = -1;

    static void SetPictureSize()
    {
        int width = 0, height = 0;
        if (Has(Cut.TinyPicture)) { width = 256; height = 160; }
        else if (Has(Cut.SmallPicture) || smaller) { width = 352; height = 220; }
        else if (Has(Cut.MediumPicture)) { width = 512; height = 320; }
        CameraRenderScaled.Resolution = new ScreenRes(width, height);
        if (r36s)
            Debug.Log($"[graphics] {Names[Level]} requested world {width}x{height} (0x0 is full size)");
    }

    /// <summary>60 pictures take 2 seconds. When they took longer, the room is too heavy: draw it smaller until the next door.</summary>
    static void WatchSpeed()
    {
        GameManager game = GameManager.instance;
        if (game.IsInSceneTransition || game.GameState != GlobalEnums.GameState.PLAYING)
        {
            if (game.IsInSceneTransition && smaller)
            {
                smaller = false;
                SetPictureSize();
            }
            pictures = 0;
            slowBefore = false;
            measureFrom = Time.realtimeSinceStartup + 1;    // the first second in a room has its own hitches
            return;
        }
        if (Time.realtimeSinceStartup < measureFrom) return;
        if (pictures == 0) measureFrom = Time.realtimeSinceStartup;
        if (pictures < 60)
        {
            pictures++;
            return;
        }
        float seconds = Time.realtimeSinceStartup - measureFrom;
        pictures = 0;
        bool slow = seconds > 2.12f;
        if (slow && slowBefore && !smaller)
        {
            smaller = true;
            SetPictureSize();
        }
        slowBefore = slow;
    }

    /// <summary>In CameraController.ApplyEffectConfiguration, instead of Platform.Current.GraphicsTier.</summary>
    public static Platform.GraphicsTiers Tier(Platform platform)
    {
        return Has(Cut.Effects) ? Platform.GraphicsTiers.Low : platform.GraphicsTier;
    }

    Camera scene;
    Camera background;
    float farthest;
    Vector3 lastPosition;       // of the camera, in the frame before
    float lastView;
    int movedAt;                // the last frame in which the camera moved

    void Awake()
    {
        LightBlurredBackground blur = GetComponent<LightBlurredBackground>();
        scene = GetComponent<GameCameras>().tk2dCam.GetComponent<Camera>();
        farthest = (float)typeof(LightBlurredBackground).GetField("distantFarClipPlane", BindingFlags.Instance | BindingFlags.NonPublic).GetValue(blur);
        // the field is set when the blur is switched on; until then the camera still has its own value
        if (farthest < scene.farClipPlane) farthest = scene.farClipPlane;
    }

    // After the game's own LateUpdates have moved the camera and rooms have added their background planes
    void LateUpdate()
    {
        if (row != null && row.selectedOptionIndex != Level)
        {
            Level = row.selectedOptionIndex;
            description.text = Descriptions[Level];
        }
        if (Has(Cut.SmallerWhenHeavy)) WatchSpeed();
        if (r36s)
        {
            var target = scene.targetTexture;
            int width = target ? target.width : scene.pixelWidth;
            int height = target ? target.height : scene.pixelHeight;
            if (width != loggedWidth || height != loggedHeight || level != loggedLevel)
            {
                loggedWidth = width;
                loggedHeight = height;
                loggedLevel = level;
                Debug.Log($"[graphics] {Names[Level]} world camera {width}x{height} ({(target ? "texture" : "viewport")})");
            }
        }
        // On R36S, keep the game's background cameras rendering every frame.
        // Potato alone suppresses the far background.
        if (r36s && !Has(Cut.NoBackground)) return;
        if (Has(Cut.NoBackground))
        {
            BlurPlane plane = BlurPlane.ClosestBlurPlane;
            scene.farClipPlane = plane != null ? plane.PlaneZ - scene.transform.position.z - 0.01f : farthest;
        }
        else
        {
            // made anew each time LightBlurredBackground is switched on
            if (background == null)
            {
                Transform found = scene.transform.Find("BlurCamera");
                if (found != null) background = found.GetComponent<Camera>();
            }
            // A moving camera needs a new background in every frame. An old one moves in jumps behind the room.
            if (scene.transform.position != lastPosition || scene.fieldOfView != lastView) movedAt = Time.frameCount;
            lastPosition = scene.transform.position;
            lastView = scene.fieldOfView;
            bool still = Time.frameCount - movedAt > 5;
            if (background != null) background.enabled = !Has(Cut.SlowBackground) || !still || Time.frameCount % 3 == 0;
        }
    }
}
