# Build plan (v1, 2 Dec 2026)

## Ground rule on content
Mechanics can match jubeat exactly. The look is original, the app has its own name, bundled songs are original or licensed, and charts or audio the team owns privately load from `import/`. No asset extraction, no distribution of Konami content.

## Phases
0. **Setup** (done 2 Dec 2026). Repo, Godot 4.7 project, CLAUDE.md, GUT tests, CI that tests and builds a debug APK. Multi-touch smoke test scene.
1. **Spec the feel** (done 2 Dec 2026). Sourced mechanics spec in `docs/spec.md`.
2. **Core engine** (in review, 2 Dec 2026). Chart parser, audio-clock timing, judgement, scoring. Test-first. Autoplay bot must score perfectly on every chart as the regression test. Includes a minimal play scene with placeholder markers and a start menu.
3. **Tablet play loop.** Grid, original marker animations, song select, results, audio and visual offset calibration.
4. **Content pipeline.** Private import folder, beat-detection chart drafting for original or licensed songs, simple chart editor.
5. **Test and tune.** Slow-motion video latency measurement, device matrix, playtests. Release order: testing, compliance, polish, final check.
6. **Physical controller.** 16 arcade buttons on a frame over the tablet, RP2040 board as a USB keyboard. Parts costed in this phase.

## Automated vs human
Automated: code, tests, CI builds, autoplay regression, chart drafts, screenshot checks, licence scans.
Human: feel in playtests, test devices and parts, signing keys and store accounts, the hardware build.
