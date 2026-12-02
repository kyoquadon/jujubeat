#!/usr/bin/env python3
"""Drafts an original practice chart from a song's stems analysis.

Notes go on the strongest drum hits, snapped to the beat grid, and are spread
over the 16 panels by simple pattern rules (no two notes in a row on the same
panel, occasional two-panel chords on accented hits). It is a starting point
to open in the chart recorder and fix by hand, not a finished chart, and it
copies no existing chart: only the timing of hits in the audio is used.

Usage:
    python auto_chart.py "<song file>" --bpm 173 [--division 2] [--density 0.6]
        [--difficulty ADV] [--level 6] [--seed 1] [--out "<song>.memon"]

Needs the song's "<song>.stems/analysis.json" (run split_stems.py first).
Writes memon 1.0.0 next to the song unless --out is given.
"""
from __future__ import annotations

import argparse
import json
import math
import random
import sys
from pathlib import Path

RESOLUTION = 240


def fit_offset(onsets, strengths, bpm: float) -> float:
    """Phase of the beat grid (seconds, 0..one beat) that best fits the hits."""
    period = 60.0 / bpm
    best, best_score = 0.0, -1.0
    steps = 200
    for k in range(steps):
        ph = period * k / steps
        score = 0.0
        for t, w in zip(onsets, strengths):
            d = (t - ph) % period
            d = min(d, period - d)
            score += w * math.exp(-0.5 * (d / 0.012) ** 2)
        if score > best_score:
            best, best_score = ph, score
    return round(best, 4)


def strength_at(env, rate, t):
    i = int(round(t * rate))
    return env[i] if 0 <= i < len(env) else 0


# Panel layout: 0..15, rows of 4. Moves are chosen from these shapes so the
# chart flows around the board instead of jumping randomly.
NEIGHBOURS = {p: [q for q in range(16) if q != p and abs(q // 4 - p // 4) <= 2 and abs(q % 4 - p % 4) <= 2]
              for p in range(16)}
MIRROR = {p: (p // 4) * 4 + (3 - p % 4) for p in range(16)}


def draft(analysis: dict, bpm: float, division: int, density: float, seed: int):
    rate = analysis["rate"]
    tracks = analysis["tracks"]
    src = tracks.get("drums") or tracks.get("mix")
    onsets = src["onsets"]
    env = src["env"]
    strengths = [strength_at(env, rate, t) for t in onsets]
    offset = fit_offset(onsets, strengths, bpm)
    step = 60.0 / bpm / division
    window = min(0.035, step * 0.4)

    # Strongest hit per grid slot.
    slots = {}
    for t, w in zip(onsets, strengths):
        k = round((t - offset) / step)
        if abs(t - (offset + k * step)) <= window and k >= 0:
            if w > slots.get(k, (0, 0))[0]:
                slots[k] = (w, t)
    if not slots:
        return offset, []
    # Keep the loudest share of slots, set by density (0..1).
    ws = sorted(w for w, _ in slots.values())
    cut = ws[int((1.0 - density) * (len(ws) - 1))] if density < 1.0 else 0
    chosen = sorted(k for k, (w, _) in slots.items() if w >= cut)

    rng = random.Random(seed)
    notes = []
    last = rng.randrange(16)
    prev_k = None
    accent_cut = ws[int(0.9 * (len(ws) - 1))]
    for k in chosen:
        w = slots[k][0]
        gap = (k - prev_k) if prev_k is not None else division
        # Fast runs stay close; after a gap the chart may move anywhere.
        pool = NEIGHBOURS[last] if gap <= 1 else [q for q in range(16) if q != last]
        panel = rng.choice(pool)
        beat = k / division
        notes.append({"n": panel, "t": int(round(beat * RESOLUTION))})
        # Accented hits on the beat get a mirrored partner (a two-panel chord).
        if w >= accent_cut and k % division == 0 and MIRROR[panel] != panel:
            notes.append({"n": MIRROR[panel], "t": int(round(beat * RESOLUTION))})
        last = panel
        prev_k = k
    return offset, notes


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("song", type=Path)
    ap.add_argument("--bpm", type=float, required=True)
    ap.add_argument("--division", type=int, default=2, help="grid steps per beat (2 = eighths)")
    ap.add_argument("--density", type=float, default=0.6, help="share of grid hits kept, 0..1")
    ap.add_argument("--difficulty", default="ADV")
    ap.add_argument("--level", type=int, default=6)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--title", default=None)
    ap.add_argument("--out", type=Path, default=None)
    args = ap.parse_args(argv)

    analysis_path = args.song.parent / (args.song.stem + ".stems") / "analysis.json"
    if not analysis_path.exists():
        print(f"No stems analysis for {args.song.name}. Run split_stems.py first.", file=sys.stderr)
        return 1
    analysis = json.loads(analysis_path.read_text())
    offset, notes = draft(analysis, args.bpm, args.division, args.density, args.seed)
    if not notes:
        print("No hits found to chart.", file=sys.stderr)
        return 1
    chart = {
        "version": "1.0.0",
        "metadata": {"title": args.title or args.song.stem, "artist": "", "audio": args.song.name},
        "timing": {"offset": offset, "resolution": RESOLUTION, "bpms": [{"beat": 0, "bpm": args.bpm}]},
        "data": {args.difficulty: {"level": args.level, "notes": notes}},
    }
    out = args.out or args.song.with_suffix(".memon")
    out.write_text(json.dumps(chart, indent=1))
    print(f"Wrote {out.name}: {len(notes)} notes at {args.bpm} BPM, offset {offset} s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
