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

## Record a chart
Open **Chart recorder** from the start menu.
1. **Open song** (mp3, ogg or wav), or skip it and record against the click track.
2. Set **BPM** (or use **Tap BPM**) and **Offset** until the click lines up with the song's beats.
3. Pick a **Speed** (100%, 75% or 50%; pitch stays the same) and a **Grid**: how each beat is broken down, from 1 beat to 1/32 (1/3, 1/6, 1/12 and 1/24 for triplets). The magnet button (G) turns snapping on or off; the dots button (B) shows or hides the beat lines.
4. Press **Record** (Ctrl+R), then **Play** (Space) to play from the playhead or **Play from start**, and press the panel keys along with the music. Drag the red playhead (or the ruler) to jump anywhere; if it is playing, it carries on from where you let go. Holding a key for half a beat or more records a hold.
5. Pause and fix things on the timeline:
   - Click empty space to add a note. While paused, a panel key adds a note at the playhead.
   - Click a note to select it. **Shift+click** adds or removes notes, **drag a box** over empty space to select a group (Shift keeps the current selection), **Ctrl+A** selects everything.
   - **Drag** any selected note to move the whole selection, or use the arrow keys (Left/Right by one snap step, Up/Down by one panel).
   - Right click deletes. `[` and `]` shorten or lengthen holds, `T` changes which cell a hold's tail sits on.
   - Ctrl+C / Ctrl+V copies the selection to the playhead, Ctrl+Z / Ctrl+Y undo and redo, Ctrl+Q (wand button) quantizes to the grid.
   - Every toolbar button has a tooltip with its shortcut.
6. **Stems (optional):** run `stem-splitter/split_stems.bat` (needs Python; see the README in that folder) to split songs into drums, bass, vocals and other. The recorder then shows a **Tracks** row: turn the full mix or any stem on or off, show a stem's waveform with its detected hits under the ruler, and **Use ... BPM** to apply the detected tempo and offset.
7. **Save** writes a `.memon` file. Keep it in the same folder as the song. **Play test** saves and plays it.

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
