# jujubeat

A 4x4 panel rhythm game for tablets, built in Godot 4.7. A physical 16-button controller comes later; it will act as a USB keyboard, so the game treats it the same as the keyboard layout below.

## Try it on a tablet
1. Open the **Actions** tab on GitHub, pick the latest green **CI** run, and download **jujubeat-android-debug**.
2. Unzip it and install the APK on an Android tablet (allow installs from unknown sources).
3. The app opens on the start menu. Tap a chart to play it, or tick **Autoplay** to watch the bot play it. **Touch test and key setup** opens the multi-touch test: press all 16 panels at once and check that "Most at once" reaches 16.
4. If notes feel early or late, change **Audio offset** on the start menu (positive values when the sound reaches you late, for example on Bluetooth speakers).

## Try it on a PC
1. Open the **Actions** tab, pick the latest green **CI** run, and download **jujubeat-windows** (or **jujubeat-linux**).
2. Unzip and run `jujubeat.exe`. Windows may warn that the app is unsigned: choose "More info", then "Run anyway".
3. Pick a chart on the start menu and play with the keys shown on the panels. To change keys, open **Touch test and key setup**, click **Remap keys**, then press a key for each blue panel in turn (16 in total, Esc cancels). Your layout is saved on that PC. **Reset keys** restores the default.

Mac builds need Apple signing and come later. On a Mac, open the project in Godot 4.7.2 and press Play.

## Develop
- Install Godot 4.7.2 and open `project.godot`.
- Run tests: `GODOT=/path/to/godot tools/run_tests.sh`
- Charts are memon 1.0.0 files in `charts/` (bundled, original) or `import/` (private, ignored by git). A chart without an `audio` entry plays with a generated click track.
- Default keyboard layout (remappable in the app):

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
