# Licences of bundled and fetched third-party material

| Item | Use | Licence | Bundled in app? |
|---|---|---|---|
| Godot Engine 4.7.2 | Engine | MIT | Yes (runtime) |
| GUT 9.7.1 (bitwes/Gut) | Unit tests, fetched by `tools/fetch_gut.sh` | MIT | No |
| "Orbit" marker (`assets/markers/orbit/`) | Note marker sprite sheets, drawn by `tools/markers/make_orbit.py` | Original, project-owned | Yes |
| "Crash" marker (`assets/markers/crash/`) | Note marker sprite sheets, drawn by `tools/markers/make_crash.py` (TOUCH text set in Rajdhani, OFL) | Original, project-owned | Yes |
| "Summer" marker (`assets/markers/summer/`) | Note marker sprite sheets, drawn by `tools/markers/make_summer.py` (TOUCH text set in Rajdhani, OFL) | Original, project-owned | Yes |
| Orbitron, Rajdhani (`assets/fonts/`, from google/fonts) | UI fonts | SIL Open Font License 1.1, notices in `assets/fonts/OFL-*.txt` | Yes |
| Tabler Icons 3.55.0 (`assets/icons/`, recoloured white) | Recorder toolbar and menu icons | MIT, notice in `assets/icons/LICENSE-tabler.txt` | Yes |

## Bundled content

| Item | Use | Licence | Bundled in app? |
|---|---|---|---|
| `charts/first_steps.memon` (BSC, ADV) | Original test chart, written by the jujubeat team (Joy Stick, 2 Dec 2026). Simple patterns, chords, holds | Original, owned by the project | Yes |
| `charts/tempo_shift.memon` (ADV, EXT) | Original test chart, written by the jujubeat team (Joy Stick, 2 Dec 2026). BPM change 100 to 150, chords, holds, triplets | Original, owned by the project | Yes |
| Metronome click track | Generated at runtime by `src/audio/metronome.gd` (sine clicks) for charts with no audio file. No audio file is stored | Original code, owned by the project | Yes (code only) |
| Placeholder markers and board | Drawn in code by `scenes/board_view.gd` (plain squares and lines), no textures | Original code, owned by the project | Yes (code only) |

## Tools that run on a player's own PC (not bundled in the game)

| Item | Use | Licence |
|---|---|---|
| Demucs 4.1.0 (facebookresearch/demucs), installed by `stem-splitter/split_stems.bat` | Splits songs into stems for charting | Code MIT. Pretrained weights: licence unclear, possibly research use only. Stems stay on the player's machine and are never committed or shipped |
| PyTorch, soundfile (libsndfile), numpy | Dependencies of the stem splitter | BSD-style / LGPL (libsndfile, dynamically linked) |

## Reference code (read, not bundled)

| Item | Use | Licence |
|---|---|---|
| jujube (Stepland/jujube) | Reference for scoring, timing windows and memon loading. If code is ported, keep the MIT notice in the ported file. Step 2 ported no code; only its window table is offered as `Judge.WINDOWS_JUJUBE` | MIT |
| memon spec docs (memon-spec.readthedocs.io) | Read to write our own loader clean-room (`src/core/memon_loader.gd`). No schema or test files copied | Not verified |

Add a row before bundling any song, chart, font, image or sound.
