# jubeat-style gameplay mechanics spec (fan engine, mechanics only)

Prepared by Rhea Search, 2026-12-02. Scope: replicate mechanics of Konami's jubeat (4x4 panel rhythm game). No Konami assets, ROMs, data dumps or song/chart downloads are referenced or needed. Every row below is tagged with a confidence level. Anything marked ASSUMPTION is a design default chosen by us because no reliable public number exists.

Reliability key: High = maintained wiki or spec with cross-checks or primary source. Medium = community wiki or single maintained source. Low = unsourced, AI-generated, or contradicted.

## Summary table

| Item | Value | Confidence | Basis |
|---|---|---|---|
| Grid | 4x4, 16 panels, simultaneous presses allowed | High | S1, S2, S3 |
| Hit trigger | Press (touch down) on the panel at marker's timing point. Release is irrelevant for tap notes | Medium | S1, S3 describe tapping; no source states release is ignored, so this is inferred |
| Judgement set | PERFECT, GREAT, GOOD, POOR, MISS (older versions: Perfect, Good, Early, Late, Miss) | High | S5, S4, S7 |
| Judgement windows (ms) | Not published by any official or wiki source | Low | ASSUMPTION: PERFECT +/-50, GREAT +/-100, GOOD +/-150, POOR +/-200, else MISS. Fan simulator S17 uses 40 / 80 / 160 / 533 ms; consider these as an alternative starting point in playtests |
| Marker lead time | Not published. Markers differ in speed, ranked slow to fast | Medium (qualitative) | S6. ASSUMPTION: 600 ms default animation |
| Player marker speed option | No numeric HI-SPEED. Speed is changed only by choosing a different marker | Medium | S6 |
| Max score | 1,000,000 = 900,000 note score + 100,000 bonus | High | S2, S7 |
| Judgement weights for note score | PERFECT 1.0, GREAT 0.7, GOOD 0.4, POOR 0.1, MISS 0 | High | S2 exact, S7 agrees for PERFECT and GOOD |
| Bonus meter | Integer 0..1024, +floor(2048/n) per PERFECT/GREAT, +floor(1024/n) per GOOD, -floor(8192/n) per POOR/MISS, n = min(1024, note count); bonus = floor(S x 100000 / 1024) | High | S2 exact; S17 implements identical constants, weights and rank cut-offs; S7 sanity numbers agree |
| Ranks | E <500k, D 500k, C 700k, B 800k, A 850k, S 900k, SS 950k, SSS 980k, EXC 1,000,000 | High | S1, S2 (identical) |
| Clear condition | Final score >= 700,000 (rank C or better). No life gauge | High | S1, S2, S7 |
| EXCELLENT | Score exactly 1,000,000 (all PERFECT) | High | S1, S2 |
| FULL COMBO | Not defined by any source found | Low | ASSUMPTION: no POOR and no MISS in the whole chart |
| Hold notes | Introduced in jubeat prop (2015), not festo | High (two sources) | S9, S7. Our earlier plan said festo; sources disagree |
| Hold judgement and scoring | Not documented | None | ASSUMPTION below |
| Difficulties | BASIC, ADVANCED, EXTREME; levels 1 to 10, decimals from festo for level 9+ | High | S1, S10, S11 |
| Memo chart format | Text, 4 lines of 4 symbols per frame, circled-number symbols give beat position | High (read directly from parser source) | S12 |

## 1. Grid and input

The playfield is 16 panels in a 4x4 layout in the lower part of a portrait screen, with score info above (S1, S3). Every panel is touch sensitive and can be pressed at the same time as others, so chords of up to 16 notes are possible. Panels are numbered 0 to 15 row by row, left to right, top to bottom (this is also the lane numbering used by the memon format, S13).

A note is hit when the player taps the panel as the marker reaches its timing point (S1, S3). No source says what happens on release for ordinary tap notes. Design rule for our engine: a tap note is judged on touch-down only, and touch-up is ignored. Hold notes use touch-up (see section 5).

Engine suggestions (our design, not sourced): judge each touch-down against the nearest unjudged note on that panel within the POOR window; one touch consumes at most one note; a touch with no candidate does nothing (no penalty is documented).

## 2. Marker timing

Markers are small animations drawn on a panel that play toward a timing point. The player picks the marker skin at song select, and the skins differ in how fast they play and where their timing point sits (S1, S6). The RemyWiki marker page rates them only qualitatively, from very slow (Fireworks) through normal (Cyber, Shutter, Ring types) to very fast (Mirror Ball), and compares choosing a marker to choosing a HI-SPEED setting (S6). It publishes no frame counts or durations.

There is no documented numeric speed slider in the arcade game, so marker speed is changed by changing marker skin. The Grokipedia article claims a 0.5x to 2.0x speed range, but it is AI-generated, cites nothing, and appears to describe a mobile or other product, so it is rejected (S14, Low).

Findings we could not verify: total marker frame count, the frame on which PERFECT is aligned, and whether the animation continues after the timing point.

ASSUMPTION for our engine: define a marker as a sprite sequence of N frames plus a `hit_frame` index. Default lead time (start of animation to timing point) 600 ms, user selectable between roughly 350 ms and 1000 ms through a speed setting, and skins are interchangeable because they only supply art plus `hit_frame`. After the timing point, play a short "burst" animation matching the judgement. Tablet screens are small, so a longer default than arcade is safer.

## 3. Judgement windows

Judgement names: PERFECT, GREAT, GOOD, POOR, MISS in current versions (S5 Tachi, S2). Older versions only had Perfect, Good, Early, Late and Miss (S7, S3). The result screen shows judgement counts from jubeat saucer fulfill, in MORE mode only (S2).

Millisecond or frame windows: nothing reliable found. RemyWiki, TV Tropes, the Tachi docs, and the Japanese sources I could reach all omit them. The only number seen is "Perfect is about 1/24 of a beat" in the Grokipedia article (S14, Low), which makes no sense as a fixed rule because it would change window size with BPM, so I rejected it. Arcade windows are most likely fixed in time, not beats, but that is unverified.

ASSUMPTION (defaults, all configurable in a single table, tuned later by playtesting):

| Judgement | Window from note time, either side |
|---|---|
| PERFECT | 50 ms |
| GREAT | 100 ms |
| GOOD | 150 ms |
| POOR | 200 ms |
| MISS | no valid press by note time + 200 ms |

Second data point (added 2 Dec 2026): the MIT-licensed fan simulator jujube (S17) judges PERFECT under 40 ms, GREAT under 80 ms, GOOD under 160 ms and POOR under 533 ms. Its author does not say where these came from, so treat them as one experienced community member's estimate, not arcade truth. Its 533 ms POOR window equals 16 frames at 30 fps, the length of its marker approach animation (S17 marker.json: 16 frames, 30 fps), which hints that POOR may span the whole visible approach. Worth comparing both tables in playtests.

Early or late display (FAST / SLOW) is shown in the older system and can be a purely cosmetic label derived from the sign of the error.

## 4. Scoring

All of this section comes from the RemyWiki scoring revision (S2), with S1 and S7 confirming the 900,000 / 100,000 split, rank table and clear threshold.

Total = note score + bonus, maximum 1,000,000.

**Note score (max 900,000).** Let N be the total number of notes, and P, G, g, p the counts of PERFECT, GREAT, GOOD, POOR. Take the weighted sum P x 1.0 + G x 0.7 + g x 0.4 + p x 0.1, multiply by 1,000,000, divide by N, floor, multiply by 0.9, floor again. MISS adds zero.

**Bonus (max 100,000).** A "shutter" value S is an integer from 0 to 1024. It starts at 0 and is clamped to the range 0..1024 (clamping is implied by "never below zero" and the fixed maximum). Let n = min(1024, N). Per note:

- PERFECT or GREAT: S += floor(2048 / n)
- GOOD: S += floor(1024 / n)
- POOR or MISS: S -= floor(8192 / n)

Bonus points = floor(S x 100,000 / 1024). The same page says full bonus requires an active combo at the end of the song, i.e. the last notes must be hit well. The clamp plus the large penalty means late play matters more than early play, which matches TV Tropes saying late-song play counts more (S7). The page also records a bug where two charts exceeded 1024 notes, which is why n is capped at 1024.

Sanity checks I ran by hand: all PERFECT gives 900,000 plus a full bonus of 100,000, which is 1,000,000. All GOOD gives 360,000 plus a full 100,000 bonus (GOOD adds floor(1024/n) per note, about 1024 over the chart), about 460,000. TV Tropes independently says an all-Good run reaches about 460,000 and fails (S7). The two sources agree.

**Ranks (S1, S2):**

| Rank | Score |
|---|---|
| EXC | 1,000,000 |
| SSS | 980,000 to 999,999 (exists from jubeat ripples onward) |
| SS | 950,000 to 979,999 |
| S | 900,000 to 949,999 |
| A | 850,000 to 899,999 |
| B | 800,000 to 849,999 |
| C | 700,000 to 799,999 |
| D | 500,000 to 699,999 |
| E | 0 to 499,999 |

**Clear conditions.** There is no life gauge. A song is cleared at 700,000 (rank C) or better, and S1, S2 and S7 agree. Tachi lists the lamps FAILED, CLEAR, FULL COMBO and EXCELLENT (S5), with EXCELLENT being exactly 1,000,000 (S1, S2).

**FULL COMBO.** No source defines it precisely. ASSUMPTION: FULL COMBO means no POOR and no MISS in the chart, so the combo counter never breaks. Combo-breaking rule ASSUMPTION: GOOD keeps the combo, POOR and MISS reset it. This is not confirmed; S2 only says the bonus requires an "active combo" at the end.

**Other documented items:** failure rescue (extra stage) rules exist in the arcade (S2); they are not relevant to a home engine. HARD charts and a HARD mode exist (S5, S11) with separately saved scores (S11), but I found no description of its rules, so it is out of scope until sourced.

## 5. Hold notes

Corrected fact: hold notes (called Hold Markers) were introduced in jubeat prop in 2015, not festo. RemyWiki's prop page says prop introduces the Hold Marker as a new marker type, and TV Tropes says the same and adds that early hold charts were mostly alternate "[2]" charts (S9, S7). Our earlier plan said festo, which these sources correct.

What is documented: hold-marker charts are flagged on the song select screen (S9); since Qubell some songs have only a few holds in quiet sections while others lean on them heavily, and very short holds exist (S7).

What is not documented anywhere I could reach: how a hold is drawn, whether the head is judged like a tap, whether release timing is judged, and how many score units a hold contributes.

ASSUMPTION (design for our engine, mark as unverified in code):
- A hold has a head time and a tail time, on a single panel.
- Head press is judged with the normal windows and counts as one note in N.
- The player must keep the panel pressed until the tail time. Release within the GOOD window of the tail (or later) keeps the head's judgement. Release earlier than that downgrades the hold to POOR (or MISS if it was released before the head's GOOD window ended).
- A hold contributes one note to N and one judgement to the bonus meter, decided when it resolves. This keeps the 900,000 and bonus formulas unchanged.
- Alternative from S17 (fan simulator, unverified against the arcade): a hold counts as TWO events in the shutter denominator (head plus tail), and the tail is graded by the share of the hold that was held: 100% keeps the grade, about 81 to 99% and about 51 to 80% give lower grades. Pick one approach in Step 2 and mark it ASSUMPTION.
- Step 2 decision (2 Dec 2026): the engine uses the first approach above (one note in N, one judgement, release rule as written), not the S17 two-event variant. Still ASSUMPTION; see `src/core/judge.gd`.
- Chart authors in memo format indicate holds with an arrow (see section 6), so the file format supports this without extra rules.
- Hold visuals: show the marker animation held on its last "pressed" frame between head and tail with a tail indicator. Art is ours.

## 6. Fan chart formats

All details here were read directly from the open-source parser code in the jubeatools repository (S12), so confidence in the syntax is High, but its descriptions are my reading of code, not the format authors' own words. The original jubeat analyser documentation was not reachable.

**Encoding.** Text files, normally Shift-JIS, `.txt` extension. Lines starting with `#` set a command (title, artist, difficulty etc). Chart lines are grouped four at a time to form a 4x4 frame, row by row. The three main layouts are called memo, memo1 and memo2. A fourth, mono-column ("1 column format"), also exists. Format is announced by a tag line such as `#memo2`.

**Header commands seen in the parser:** `#title`, `#artist`, `#jacket` (image name), `#lev` (level number), `#dif` (0 to 3 map to BASIC, ADVANCED, EXTREME, anything else is EDIT), `#prevpos` (preview start), `#pw` and `#ph` (must be 4), `#bpp` (bytes per panel, 1 or 2), `#circlefree`, `#holdbyarrow` (1 enables arrow-style holds), `#holdbytilde` (not supported by jubeatools). Single-letter commands written as `m=`, `o=`, `r=`, `t=`, `b=` set: music file, offset in milliseconds (converted to seconds), extra offset added to the current offset, tempo in BPM, and beats per section (default 4).

**Timing in memo2 (the simplest).** Each chart line is a position part (4 panels) and an optional timing part between pipe characters. The timing part holds the symbols for that row's beat: one row of the grid equals one beat, and the symbols in the pipes split that beat equally. For example a row with two symbols in its pipes is two eighth notes. A tempo change is a number in round brackets placed inside the pipes, for example `(150)`, and takes effect at that point. A square-bracketed whole number inside the pipes is a "stop", only supported at the very start, where it is added to the offset. A default start tempo of 120 BPM applies if none is given.

**Timing in memo (the older double-column form).** The default section is 4 beats. Each frame is four position lines, with timing symbols to the right between pipes. Circled numbers ① to ㊿ name positions in time: ① is the start of the section, and each following number is 1/4 beat later, so ① to ⑯ cover a 4-beat section in 16ths. A note is placed by writing a circled number on its panel in the position grid, then listing which number plays next in the timing column. You can also define extra symbols with `*symbol:beat` lines to place notes at any beat inside a section, and a `b=` line changes the section length.

**Long notes.** Arrow characters (right, left, up, down; several look-alike characters are accepted) written on a panel adjacent to the head give the direction the tail extends; the tail end is another time symbol later in the chart. The parser matches head and tail by direction and distance, with logic to pick the right candidate when several fit (S12). The exact placement rules for `#holdbyarrow` versus the default are not fully clear from reading code. ASSUMPTION: for our own simple format, avoid this and use explicit data.

**Minimal example in my own words (memo2-style idea, not tied to any real song).** After the header giving title, difficulty 2 (EXTREME), level 7, music file, a zero offset and tempo 120, a chart consists of four-line frames. A frame has four rows of four position characters. In row 1 you put a circled-one on the top-left panel and a circled-two on the second panel, and in the timing part after the row you write the same two symbols between pipes, so both fall inside the first beat and land a half beat apart. Rows 2 to 4 each carry one beat with their own symbols. The result is one 4-beat bar with up to 4 timed note groups.

**Decision (2 Dec 2026): use memon 1.0.0 as our native chart format.** Do not depend on the legacy text formats at runtime. Reading and writing memon 1.0.0 as is (rather than a look-alike format) lets the team author original charts in existing community editors such as F.E.I.S. (gitlab.com/Buggyroom/F.E.I.S., licence not yet checked; used as a tool, never bundled) and convert other community-authored charts with jubeatools. Write the loader clean-room from the published docs (S13, S18) with our own test fixtures, because the memon repo has no licence file. Key points of the format:

- `notes` array of objects: `n` = panel 0 to 15, `t` = time in beats, `l` = hold length in beats (optional), `p` = hold tail direction code 0 to 5 (0 to 2 horizontal tails, 3 to 5 vertical) (S13)
- timing object: `offset` in seconds, `resolution` ticks per beat (default 240), `bpms` list of beat plus BPM, default 120 BPM (S13)
- difficulties are named keys with BSC, ADV, EXT by convention (S13)
- ASSUMPTION in our loader: a chart's own `timing` object overrides the song-level one key by key (offset, resolution and bpms each fall back separately). The docs page we read refers to a "Multiple Timing Objects" section for this rule, which we have not checked

**Open-source tools and licences:**

| Tool | What | Licence status |
|---|---|---|
| jubeatools (Stepland, now at gitlab.com/Buggyroom/jubeatools) | Python library and CLI; reads and writes memon, jubeat analyser memo/memo1/memo2/mono-column, Malody pad mode, and Konami-style binary types (S12, S15) | Not verified. PyPI metadata shows no licence field and the GitHub mirror is archived with a redirect; the GitLab page was blocked. Treat as unlicensed until checked. Do not copy code |
| memon spec | JSON chart format spec (S13) | Not verified |
| jubeat analyser (original Windows tool) | Source of the memo format | Not found |
| Malody | Mobile rhythm game with a jubeat-like Pad mode that jubeatools can export to | Not checked |

Safe approach: write our own parser from this document's description. File formats and mechanics are not copyrightable the way code is, but code reuse needs a licence, so clean-room.

## 7. Song select and play flow

- Each song offers three charts: BASIC, ADVANCED, EXTREME (S1, S10, S4). Some versions add alternate charts, HARD versions (Tachi lists HARD BSC, HARD ADV, HARD EXT, S5), and later "[2]" or edit-style charts (S9).
- Levels run 1 to 10 for ordinary charts; from jubeat festo, charts of level 9 and above show a decimal such as 10.9, and Ave. lists EXTREME charts up to 10.9 (S11, S16).
- Example from prop: one song rated 2, 5 and 8 for its three charts (S9).
- Player picks a song, a difficulty, and a marker at song select (S1). Other options (a marker, background colour, EXPERT OPTION modifiers) exist; Ave. added SPLIT, RANDOM and RANDOM+ (S16).
- Play flow: song select, play one chart, result screen with score, rank, and (only in MORE mode, from saucer fulfill) judgement counts (S2), then the next stage. Arcade extras (e-Amusement, jubility, jwatts, multiplayer matching) are not needed for a first version.
- ASSUMPTION for our engine: a 3 to 4 second count-in before the chart, result screen showing score split (note score + bonus), rank, clear lamp, max combo, judgement counts, and early/late counts.

## Sources

| ID | Source | URL | Reliability |
|---|---|---|---|
| S1 | RemyWiki, "What is jubeat" | https://remywiki.com/What_is_jubeat | High. Long-running, maintained BEMANI wiki; rank and clear table matches S2 |
| S2 | RemyWiki, Jubeat Information (scoring revision, exact formula) | https://remywiki.com/Special:MobileDiff/161331...309256 | High for formula (precise, internally consistent, matches S7 sanity numbers), but it is a page revision, so confirm the live page; single source for exact bonus constants |
| S3 | Wikipedia, Jubeat | https://en.wikipedia.org/wiki/Jubeat | Medium. Good for grid and version dates, thin on mechanics |
| S4 | Wikipedia, Jubeat (same as S3, difficulty names) | https://en.wikipedia.org/wiki/Jubeat | Medium |
| S5 | Tachi docs, jubeat support | https://docs.tachi.ac/game-support/games/jubeat-Single | High for lamp and judgement names (a score tracker built from game data); gives no formulas |
| S6 | RemyWiki, Jubeat Markers | https://remywiki.com/Jubeat_Markers | Medium. Qualitative speed ranking only |
| S7 | TV Tropes, jubeat | https://www.tvtropes.org/pmwiki/pmwiki.php/Videogame/Jubeat | Medium. Fan written but its numbers (700k clear, 460k all-Good) cross-check S2; its judgement list is older than S2 |
| S8 | Grokipedia, Jubeat (not relied on) | https://grokipedia.com/page/Jubeat | Low. AI-generated, no citations, several claims contradicted or implausible (see S14) |
| S9 | RemyWiki, jubeat prop | https://remywiki.com/AC_jb_prop | High for the fact that Hold Markers debuted in prop; says nothing on judgement |
| S10 | RemyWiki, jubeat (Basic, Advanced, Extreme levels) via S1 | https://remywiki.com/What_is_jubeat | High |
| S11 | RemyWiki, jubeat festo | https://remywiki.com/AC_jb_festo | High for decimal levels from 9 and separate HARD MODE score saving |
| S12 | jubeatools source (memo, memo1, memo2, mono-column loaders and shared parser) | https://raw.githubusercontent.com/Stepland/jubeatools/master/jubeatools/formats/jubeat_analyser/load_tools.py (and `memo/load.py`, `memo2/load.py`, `symbols.py` in the same tree) | High for actual syntax accepted by a working parser; my wording is my own reading |
| S13 | memon spec | https://memon-spec.readthedocs.io/en/latest/schema.html | High. Versioned schema documentation |
| S14 | Grokipedia, claims on 1/24 beat window and 0.5x to 2.0x speed | https://grokipedia.com/page/Jubeat | Low, rejected |
| S15 | jubeatools on PyPI and docs | https://pypi.org/project/jubeatools/2.0.8 and https://jubeatools.readthedocs.io/en/latest/api/chart%20file%20formats.html | High for supported format list; no licence information |
| S18 | memon repository (format docs, JSON Schema for version 1.0.0, pass/fail test cases) | https://github.com/Stepland/memon | High for the format definition. No licence file, so do not copy schema.json or its test files; write our own. Contains no charts or songs |
| S17 | jujube by Stepland, fan jubeat simulator (C++), files src/Data/Score.cpp, src/Data/GradedNote.cpp, assets/markers/tap/jubeat analyser/marker.json | https://github.com/Stepland/jujube | Medium. MIT licence, so its code may be read and ported with attribution. Same author as jubeatools and the memon spec. Scoring matches S2 exactly; its timing windows are unsourced choices. Contains no charts or songs. Do not bundle its "jubeat analyser" marker images: their origin is unclear |
| S16 | RemyWiki, jubeat Ave. | https://remywiki.com/AC_jb_Ave. | High for EXPERT OPTION additions and level range |

Sources I tried that gave nothing usable: RemyWiki Jubeat Information index, the Konami official site (not reached), wikiwiki.jp and atwiki jubeat pages (searches did not surface a jubeat page with timing data), Zenius-I-vanisher (no jubeat timing thread surfaced), RemyWiki main Jubeat page (blocked by robots rules), jubeatools GitLab (blocked by a bot check), and a Moegirl page (metadata only).

## Open questions

1. Real judgement windows in ms or frames, per version. S17 offers 40/80/160/533 ms as a community estimate. Needs a measurement source (frame-counted video analysis or a Japanese player-run page). Until then use the assumed table.
2. Marker animation length, frame on which PERFECT sits, and whether hit frame differs per marker.
3. Whether the arcade has any numeric marker-speed option in recent versions (Qubell onward) beyond picking a skin.
4. Hold note judgement: is release timing judged, what does an early release score, and does a hold count as one or two notes in N.
5. Exact FULL COMBO and combo-break rules (does GOOD or POOR break combo).
6. HARD mode rules (gauge or score target, any change in weights).
7. Licences of jubeatools and the memon spec (check the GitLab repo and spec repository directly), and any licence on the original jubeat analyser.
8. Exact semantics of `#holdbyarrow` and sign convention of the `o=` offset in the original analyser versus jubeatools.
9. Whether the 0.7 / 0.4 / 0.1 weights and the 1024 shutter constants held across all versions after ripples, or only in the current ruleset.
10. Confirm prop as the hold-note debut if an official Konami page is available.
