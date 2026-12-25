# Build local Unity donors

The port uses the mono-arm64 route. Two APKs are needed, one for the ARM64 Android engine and one for its matching managed engine modules. The game itself still uses its original managed assemblies on ARM64 Mono.

1. In Unity Hub, install the public [Unity 6000.0.50f1 editor](https://unity.com/releases/editor/whats-new/6000.0.50f1). Select Android Build Support, Android SDK & NDK Tools, and OpenJDK. Set up your Unity license in Hub and open the editor once.
2. Create a small built-in 3D project with one empty scene. Add the scene to an Android build profile. Under **Player Settings → Android**, use a unique package name, select **Activity** as the application entry point, disable **Auto Graphics API**, and leave **OpenGLES3** as the only API. Disable managed stripping where available and use **Low** if the IL2CPP profile requires a stripping level. Build APKs with **Build App Bundle** and **Split Application Binary** disabled.
3. Select **Mono** as the scripting backend and **ARMv7** as the only architecture. Build `donor-6000.0.50f1-mono-armv7.apk`.
4. Switch the scripting backend to **IL2CPP** and select **ARM64** as the only architecture. Build `donor-6000.0.50f1-il2cpp-arm64.apk`.
5. Keep the APKs outside the source checkout. Pass their directory to `package-first-launch.sh` to include them in the installer ZIP. The packager places them in `ports/silksong/donor/`. The game files are supplied separately.

On a Linux or macOS development host, the upstream [donor builder](https://github.com/wild1walker/portmaster-unity/tree/0562d07184674ef83a27f80892ff1ce8f6aba992/tools/donor) can build the same two profiles from your local editor. Run `tools/donor/build.sh <editor> MonoArmv7 <private-output-dir>` and repeat with `Il2cppArm64`. Set `SDK`, `NDK`, and `JDK` to the matching Android support module paths first.

The game identifies itself as `6000.0.50f1-uum-100966-branch1`. The port pins the full game build in `game.unity_versions` and selects the public editor through `player.donor_version`. Use the locally patched Rust converter to generate the launcher. The APKs remain candidates until their player loads this game build in a rehearsal. Do not rename the APK or rewrite the game version to bypass those checks.
