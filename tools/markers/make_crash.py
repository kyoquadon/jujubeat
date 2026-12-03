#!/usr/bin/env python3
"""Generates the original "Crash" marker.

Approach: four steel shutter plates slide in from every edge over a blue
backdrop, like a camera shutter closing. Just before they shut, "TOUCH"
slides in from the top and from the bottom; the plates close and the two
words overlap exactly on the hit frame. Bursts are explosions: brown and
dazzling white (PERFECT), a yellow hexagon burst (GREAT), light blue (GOOD),
a small brown pop (POOR, early or late). On MISS the shutter falls open.

Usage: python3 tools/markers/make_crash.py [output_dir] [--preview out.png]
"""
import math
import random
import sys

from marker_lib import (APPROACH_FRAMES, BURST_FRAMES, Painter, Particles, ease_in, ease_in_out, ease_out,
                        lerp, mix, parse_args, regular_points, rgba, segment, star_points, write_marker)

SIZE = 256
BLUE = (40, 110, 255)
DEEP_BLUE = (10, 30, 90)
STEEL = (70, 74, 88)
STEEL_HI = (150, 156, 175)
HAZARD = (255, 150, 40)
BROWN = (150, 85, 35)
INSET = 0.05


def plates(pt, depth, alpha, color=STEEL, edge=HAZARD, edge_alpha=1.0):
    """Four trapezoid plates; at depth 0.5 they tile the panel completely."""
    lo, hi = INSET, 1 - INSET
    span = hi - lo
    d = depth * span
    shapes = [
        [(lo, lo), (hi, lo), (hi - d, lo + d), (lo + d, lo + d)],      # top
        [(lo, hi), (hi, hi), (hi - d, hi - d), (lo + d, hi - d)],      # bottom
        [(lo, lo), (lo, hi), (lo + d, hi - d), (lo + d, lo + d)],      # left
        [(hi, lo), (hi, hi), (hi - d, hi - d), (hi - d, lo + d)],      # right
    ]
    shades = [1.0, 0.72, 0.86, 0.80]
    for shape, k in zip(shapes, shades):
        pt.poly(shape, rgba(tuple(c * k for c in color), alpha))
        # Bevel line along the outer edge and a hazard stripe on the leading edge.
        pt.line([shape[0], shape[1]], rgba(STEEL_HI, alpha * 0.8), 0.010)
        if d > 0.01:
            pt.line([shape[2], shape[3]], rgba(edge, alpha * edge_alpha), 0.014)
    # The seams where plates meet, so the shut shutter still reads as plates.
    if d > 0.01:
        for a, b in [((lo, lo), (lo + d, lo + d)), ((hi, lo), (hi - d, lo + d)),
                     ((lo, hi), (lo + d, hi - d)), ((hi, hi), (hi - d, hi - d))]:
            pt.line([a, b], rgba((20, 22, 30), alpha), 0.008)


def backdrop(pt, alpha):
    pt.rect(INSET, INSET, 1 - INSET, 1 - INSET, rgba(DEEP_BLUE, alpha * 0.85), radius=0.04)
    pt.rect(INSET + 0.1, INSET + 0.1, 0.9 - INSET, 0.9 - INSET, rgba(BLUE, alpha * 0.55), radius=0.08, blur=0.06)


def approach_frame(i):
    t = i / (APPROACH_FRAMES - 1)          # 1 exactly on the hit frame
    pt = Painter(SIZE)
    backdrop(pt, lerp(0.15, 1.0, ease_out(t)))
    # Plates: wait offscreen, then close with a steady, slightly accelerating
    # slide that snaps shut on the hit frame.
    close = ease_in(segment(t, 0.05, 1.0)) * 0.5
    plates(pt, close, lerp(0.35, 1.0, segment(t, 0.0, 0.4)))
    # "TOUCH" enters from the top and bottom in the last 40% and meets in the middle.
    k = ease_in_out(segment(t, 0.58, 1.0))
    if k > 0:
        a = segment(t, 0.58, 0.72)
        for y0 in (0.16, 0.84):
            pt.text("TOUCH", 0.5, lerp(y0, 0.5, k), 0.20, rgba((255, 255, 255), a),
                    stroke=rgba((10, 25, 80), a), stroke_w=0.012, glow=rgba(BLUE, a * 0.8))
    return pt.finish()


def explosion(pt, t, r_max, outer, inner, seed, spikes=11, core=None, flash=0.0):
    rng = random.Random(seed)
    e = ease_out(t)
    fade = (1 - t) ** 1.3
    if flash:
        pt.rect(INSET, INSET, 1 - INSET, 1 - INSET, rgba((255, 255, 255), flash * (1 - segment(t, 0, 0.25))),
                radius=0.04)
    r = r_max * lerp(0.35, 1.0, e)
    pt.poly(star_points(0.5, 0.5, r, r * 0.62, spikes, random.Random(seed), 0.25, rot=t * 0.6),
            rgba(outer, fade), blur=0.004)
    pt.poly(star_points(0.5, 0.5, r * 0.68, r * 0.42, spikes, random.Random(seed + 1), 0.25, rot=-t * 0.5),
            rgba(inner, fade))
    if core:
        pt.circle(0.5, 0.5, r * 0.38 * (1 - 0.5 * t), rgba(core, fade), blur=0.01)
    # Debris.
    for _ in range(spikes):
        a = rng.uniform(0, 2 * math.pi)
        dist = r_max * rng.uniform(0.7, 1.25) * e
        pt.circle(0.5 + math.cos(a) * dist, 0.5 + math.sin(a) * dist, 0.012 * (1 - t) + 0.004,
                  rgba(inner, fade))


def burst_frame(kind, i):
    t = i / (BURST_FRAMES - 1)
    pt = Painter(SIZE)
    if kind == "perfect":
        # Brown explosion, white hot and dazzling: flash, big burst, glints.
        explosion(pt, t, 0.48, BROWN, (255, 190, 110), 11, spikes=13, core=(255, 255, 255), flash=0.35)
        pt.ring(0.5, 0.5, lerp(0.18, 0.5, ease_out(t)), rgba((255, 255, 255), (1 - t) ** 1.5), 0.02 * (1 - t) + 0.004)
        for n in range(4):
            a = n * math.pi / 2 + t * 1.2
            d = lerp(0.12, 0.36, ease_out(t))
            gx, gy = 0.5 + math.cos(a) * d, 0.5 + math.sin(a) * d
            s = 0.07 * (1 - t) + 0.01
            pt.poly(star_points(gx, gy, s, s * 0.22, 4, rot=t * 2), rgba((255, 255, 255), 1 - t))
    elif kind == "great":
        # Yellow, medium, hexagonal.
        e = ease_out(t)
        fade = (1 - t) ** 1.2
        pt.poly(regular_points(0.5, 0.5, lerp(0.12, 0.36, e), 6, rot=t * 0.8), rgba((255, 215, 40), fade * 0.9))
        pt.poly(regular_points(0.5, 0.5, lerp(0.06, 0.22, e), 6, rot=-t * 0.8), rgba((255, 250, 190), fade))
        pt.poly(regular_points(0.5, 0.5, lerp(0.16, 0.44, e), 6, rot=t * 0.8), (0, 0, 0, 0),
                outline=rgba((255, 230, 80), fade), width=0.014 * (1 - t) + 0.004)
        for n in range(6):
            a = n * math.pi / 3 + math.pi / 6
            d = lerp(0.2, 0.46, e)
            pt.poly(regular_points(0.5 + math.cos(a) * d, 0.5 + math.sin(a) * d, 0.04 * (1 - t) + 0.01, 6,
                                   rot=t * 3), rgba((255, 200, 30), fade))
    elif kind == "good":
        explosion(pt, t, 0.36, (110, 200, 255), (210, 240, 255), 23, spikes=10)
    elif kind == "poor":
        explosion(pt, t, 0.22, BROWN, (200, 140, 80), 37, spikes=8)
    else:  # miss: the shutter falls back open, greyed out
        open_ = 0.5 * (1 - ease_out(t))
        plates(pt, open_, (1 - t) * 0.7, color=(60, 60, 66), edge=(120, 120, 130), edge_alpha=0.6)
    return pt.finish()


def main():
    out_dir, preview = parse_args(sys.argv[1:], "assets/markers/crash")
    approach = [approach_frame(i) for i in range(APPROACH_FRAMES)]
    bursts = {k: [burst_frame(k, i) for i in range(BURST_FRAMES)]
              for k in ("perfect", "great", "good", "poor", "miss")}
    write_marker("Crash", "make_crash.py", out_dir, SIZE, approach, bursts, preview)


if __name__ == "__main__":
    main()
