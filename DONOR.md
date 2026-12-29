# Build local Unity donors

The port uses the mono-arm64 route. Two APKs are needed for each game version, one for the ARM64 Android engine and one for its matching managed engine modules. Silksong 1.0 uses Unity 6000.0.50f1 and Silksong 1.1 uses Unity 6000.0.61f1, so alpha.9 ships four donor APKs. The steps below are for 1.0. Repeat them with `6000.0.61f1` in place of `6000.0.50f1` for 1.1. Keep the two engine versions in separate Unity projects. The game itself still uses its original managed assemblies on ARM64 Mono.

1. In Unity Hub, install the public [Unity 6000.0.50f1 editor](https://unity.com/releases/editor/whats-new/6000.0.50f1). Select Android Build Support, Android SDK & NDK Tools, and OpenJDK. Set up your Unity license in Hub and open the editor once.
2. Create a small built-in 3D project with one empty scene. Add the scene to an Android build profile. Under **Player Settings → Android**, use a unique package name, select **Activity** as the application entry point, disable **Auto Graphics API**, and leave **OpenGLES3** as the only API. Disable managed stripping where available and use **Low** if the IL2CPP profile requires a stripping level. Build APKs with **Build App Bundle** and **Split Application Binary** disabled.
3. Select **Mono** as the scripting backend and **ARMv7** as the only architecture. Build `donor-6000.0.50f1-mono-armv7.apk`.
4. Switch the scripting backend to **IL2CPP** and select **ARM64** as the only architecture. Build `donor-6000.0.50f1-il2cpp-arm64.apk`.
5. Keep the APKs outside the source checkout. Pass their directory to `package-first-launch.sh` to include them in the installer ZIP. The packager places them in `ports/silksong/donor/`. The game files are supplied separately.

On Windows, you can build both profiles automatically from the PortMaster Unity checkout described in the README. Run these commands from the port repository root, replacing the example path with your checkout path.

```powershell
$PortMasterUnity = 'C:\path\to\portmaster-unity'
.\port\silksong\build-donors.ps1 -PortMasterUnity $PortMasterUnity -Version 6000.0.50f1
.\port\silksong\build-donors.ps1 -PortMasterUnity $PortMasterUnity -Version 6000.0.61f1
```

The script defaults to Unity Hub's standard editor location. If your editor is elsewhere, pass its executable path with `-Editor`. The APKs are written to `%LOCALAPPDATA%\SilksongPort\donors` by default.

On a Linux or macOS development host, the upstream [donor builder](https://github.com/wild1walker/portmaster-unity/tree/1ca7998707acd4c19d72e6593578d90bf51d7c9c/tools/donor) can build the same two profiles from your local editor. Run `tools/donor/build.sh <editor> MonoArmv7 <private-output-dir>` and repeat with `Il2cppArm64`. Set `SDK`, `NDK`, and `JDK` to the matching Android support module paths first.

Silksong 1.0 identifies itself as `6000.0.50f1-uum-100966-branch1`, and 1.1 as `6000.0.61f1`. The port lists both in `game.unity_versions`. `player.unity` is the player for 1.0, and the setup switches to `6000.0.61f1` when it finds 1.1. Use the pinned, patched PortMaster Unity checkout from the README to generate the launcher and package the donors. The APKs remain candidates until their player loads this game build in a rehearsal. Do not rename the APK or rewrite the game version to bypass those checks.
