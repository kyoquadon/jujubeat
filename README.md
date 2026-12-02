# jujubeat

A 4x4 panel rhythm game for tablets, built in Godot 4.7. A physical 16-button controller comes later; it will act as a USB keyboard, so the game treats it the same as the keyboard layout below.

## Try it on a tablet
1. Open the **Actions** tab on GitHub, pick the latest green **CI** run, and download **jujubeat-android-debug**.
2. Unzip it and install the APK on an Android tablet (allow installs from unknown sources).
3. The app opens on a touch test: press all 16 panels at once and check that "Most at once" reaches 16.

## Develop
- Install Godot 4.7.2 and open `project.godot`.
- Run tests: `GODOT=/path/to/godot tools/run_tests.sh`
- Keyboard layout for desktop testing:

```
1 2 3 4
Q W E R
A S D F
Z X C V
```

## Docs
- `docs/build-plan.md` phases and roles
- `docs/spec.md` gameplay mechanics, sourced
- `CLAUDE.md` rules for AI build sessions, including the content rules
