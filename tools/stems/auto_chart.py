#!/usr/bin/env python3
"""Drafts an original practice chart from a song's stems analysis.

Notes go on the strongest drum hits, snapped to the beat grid, and are spread
over the 16 panels by simple pattern rules (no two notes in a row on the same
panel, occasional two-panel chords on accented hits). It is a starting point
to open in the chart recorder and fix by hand, not a finished chart, and it
copies no existing chart: only the timing of hits in the audio is used.

Usage:
    python auto_chart.py "<song file>" --bpm 173 [--preset normal|hard]
        [--division 2] [--density 0.6] [--difficulty ADV] [--level 6]
        [--seed 1] [--out "<song>.memon"]

Presets: normal  = eighth notes, 60% of drum hits, ADV 6.
         hard    = sixteenth notes, 75% of drum hits, more chords, HARD 9.
         extreme = sixteenth notes, 95% of drum, melody and bass hits, frequent
                   chords, EXT 10.
If the chart file already exists, the new difficulty is added to it (an
existing chart of the same difficulty is replaced; others are kept).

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


PRESETS = {
    "normal": {"division": 2, "density": 0.6, "accent": 0.9, "difficulty": "ADV", "level": 6,
               "tracks": ("drums",)},
    "hard": {"division": 4, "density": 0.75, "accent": 0.8, "difficulty": "HARD", "level": 9,
             "tracks": ("drums",)},
    # Extreme also follows the melody and bass, keeps nearly every hit, and
    # chords far more often.
    "extreme": {"division": 4, "density": 0.95, "accent": 0.6, "difficulty": "EXT", "level": 10,
                "tracks": ("drums", "other", "bass")},
}


def draft(analysis: dict, bpm: float, division: int, density: float, seed: int,
          accent: float = 0.9, tracks=("drums",)):
    rate = analysis["rate"]
    all_tracks = analysis["tracks"]
    beat_src = all_tracks.get("drums") or all_tracks.get("mix")
    # The grid is always fitted to the drums; extra tracks only add notes.
    offset = fit_offset(beat_src["onsets"],
                        [strength_at(beat_src["env"], rate, t) for t in beat_src["onsets"]], bpm)
    onsets, strengths = [], []
    for name in tracks:
        src = all_tracks.get(name)
        if src is None:
            continue
        # Melody and bass hits count a little less than drum hits.
        weight = 1.0 if name == "drums" else 0.8
        for t in src["onsets"]:
            onsets.append(t)
            strengths.append(strength_at(src["env"], rate, t) * weight)
    if not onsets:
        onsets = beat_src["onsets"]
        strengths = [strength_at(beat_src["env"], rate, t) for t in onsets]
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
    accent_cut = ws[int(accent * (len(ws) - 1))]
    recent = []   # last few panels, so runs do not hammer one panel
    for k in chosen:
        w = slots[k][0]
        gap = (k - prev_k) if prev_k is not None else division
        # Fast runs stay close; after a gap the chart may move anywhere.
        pool = NEIGHBOURS[last] if gap <= 1 else [q for q in range(16) if q != last]
        fresh = [q for q in pool if q not in recent] or pool
        panel = rng.choice(fresh)
        beat = k / division
        notes.append({"n": panel, "t": int(round(beat * RESOLUTION))})
        # Accented hits on the beat get a mirrored partner (a two-panel chord).
        if w >= accent_cut and k % division == 0 and MIRROR[panel] != panel:
            notes.append({"n": MIRROR[panel], "t": int(round(beat * RESOLUTION))})
        # On the strongest downbeats of hard charts, a third panel joins the chord.
        if division >= 4 and w >= ws[int(min(0.99, accent + 0.35) * (len(ws) - 1))] and k % division == 0:
            third = rng.choice([q for q in range(16) if q not in (panel, MIRROR[panel])])
            notes.append({"n": third, "t": int(round(beat * RESOLUTION))})
        last = panel
        prev_k = k
        recent = (recent + [panel])[-3:]
    return offset, notes


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("song", type=Path)
    ap.add_argument("--bpm", type=float, required=True)
    ap.add_argument("--preset", choices=sorted(PRESETS), default="normal")
    ap.add_argument("--division", type=int, default=None, help="grid steps per beat (2 = eighths)")
    ap.add_argument("--density", type=float, default=None, help="share of grid hits kept, 0..1")
    ap.add_argument("--difficulty", default=None)
    ap.add_argument("--level", type=int, default=None)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--title", default=None)
    ap.add_argument("--out", type=Path, default=None)
    args = ap.parse_args(argv)

    analysis_path = args.song.parent / (args.song.stem + ".stems") / "analysis.json"
    if not analysis_path.exists():
        print(f"No stems analysis for {args.song.name}. Run split_stems.py first.", file=sys.stderr)
        return 1
    analysis = json.loads(analysis_path.read_text())
    p = dict(PRESETS[args.preset])
    for key in ("division", "density", "difficulty", "level"):
        if getattr(args, key) is not None:
            p[key] = getattr(args, key)
    offset, notes = draft(analysis, args.bpm, p["division"], p["density"], args.seed, p["accent"],
                          p["tracks"])
    if not notes:
        print("No hits found to chart.", file=sys.stderr)
        return 1
    timing = {"offset": offset, "resolution": RESOLUTION, "bpms": [{"beat": 0, "bpm": args.bpm}]}
    out = args.out or args.song.with_suffix(".memon")
    title = args.title or clean_title(args.song.stem)
    chart = {
        "version": "1.0.0",
        "metadata": {"title": title, "artist": "", "audio": args.song.name},
        "timing": timing,
        "data": {},
    }
    if out.exists():
        # Keep the other difficulties already in the file, and back the file up
        # first if a chart of the same difficulty is about to be replaced.
        old = json.loads(out.read_text())
        if p["difficulty"] in old.get("data", {}):
            backup = out.with_name(out.name + ".bak")
            backup.write_text(out.read_text())
            print(f"Backed up the existing {p['difficulty']} chart to {backup.name}")
        chart["metadata"] = old.get("metadata", chart["metadata"])
        chart["metadata"]["title"] = clean_title(chart["metadata"].get("title", title))
        old_timing = old.get("timing")
        for name, c in old.get("data", {}).items():
            if name == p["difficulty"]:
                continue
            if "timing" not in c and old_timing is not None:
                c["timing"] = old_timing
            chart["data"][name] = c
    chart["data"][p["difficulty"]] = {"level": p["level"], "notes": notes}
    out.write_text(json.dumps(chart, indent=1))
    kept = [d for d in chart["data"] if d != p["difficulty"]]
    print(f"Wrote {out.name} {p['difficulty']} {p['level']}: {len(notes)} notes at {args.bpm} BPM, "
          f"offset {offset} s" + (f" (kept {', '.join(kept)})" if kept else ""))
    return 0


def clean_title(stem: str) -> str:
    """'05. Stellar Wind' -> 'Stellar Wind'."""
    import re
    return re.sub(r"^\d+\.\s*", "", stem)


if __name__ == "__main__":
    sys.exit(main())
