# jujubeat: instructions for Claude sessions

A 4x4 panel rhythm game that plays like the arcade game jubeat. Tablets first (Android, then iOS), a physical 16-button USB controller later.

## Read first
- `docs/build-plan.md` for the phases and who does what.
- `docs/spec.md` for the gameplay numbers (timing windows, scoring, chart format). Every number there has a source and a confidence rating. Do not invent mechanics numbers in code: read them from the spec, and mark anything unverified as `ASSUMPTION` in a comment.

## Content rules (non-negotiable)
- Mechanics may match jubeat exactly. Konami's songs, charts, artwork, UI graphics, sounds and the "jubeat" name may not be committed, bundled or distributed.
- Never write code or instructions that extract assets from arcade data.
- Charts and audio the team owns privately go in `import/`, which git ignores.
- Anything bundled in the app must be original or licensed, with the licence recorded in `docs/licences.md`.

## Chart format
- Native format is memon 1.0.0 (`.memon` JSON). See docs/spec.md section 6 and https://memon-spec.readthedocs.io. Loader is clean-room: do not copy files from the memon repo (no licence); write our own fixtures.

## Architecture
- Godot 4.7, GDScript, mobile renderer. Engine binary is not in the repo.
- `src/core/` pure logic with no nodes where possible (grid, chart, judge, score). Easy to unit test.
- `src/input/` every device ends up as `PanelInput.panel_pressed(index, time_usec)`. Panels are 0..15, left to right, top to bottom.
- `src/audio/` audio clock (song time from the audio hardware) and the generated metronome.
- `scenes/` UI and gameplay scenes. Main scene is `start_menu.tscn`; it opens `play.tscn` (play loop), `touch_test.tscn` (multi-touch smoke test and key remapping) and `recorder/recorder.tscn` (chart recorder: ChartDraft model in `src/core/chart_draft.gd`, RecorderClock in `src/audio/`).
- `src/ui/` neon look: `Neon` (colours, MSDF fonts, cut-corner panels, theme applied by the NeonUI autoload) and `MarkerSkin` (marker styles). `scenes/ui/` has `NeonTile`, `TileGrid` (4x4 menu grid driven by touch or panel keys) and `NeonBackground`. Menus follow the cabinet: song select bottom row is PREV, NEXT, DIFFICULTY, START; `scenes/settings.tscn` holds marker and timing options. Best grades are saved by `HighScores` (user://scores.cfg).
- `charts/` bundled original memon charts. Every chart there must load and score 1,000,000 with autoplay (`tests/unit/test_autoplay.gd`).
- Layout check: `xvfb-run -a $GODOT --rendering-driver opengl3 --resolution 800x1280 -s tools/screenshot_play.gd -- <out_dir> tablet` (repeat at 1920x1080).
- Timing must follow the audio clock, not frame time. Keep judgement code independent of rendering.

## Working rules
- Test first for anything in `src/core/`. Tests live in `tests/unit/`, files named `test_*.gd`, using GUT.
- Run tests: `GODOT=/path/to/godot tools/run_tests.sh` (fetches GUT on first run).
- CI (`.github/workflows/ci.yml`) runs tests, then builds a debug APK as a downloadable artifact.
- Before adding a class, signal or function name, search the repo for collisions.
- No em dashes in docs or UI text.
