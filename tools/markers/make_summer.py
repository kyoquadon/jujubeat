#!/usr/bin/env python3
"""Generates the original "Summer" marker.

Approach: a flower rises from far away in the middle of the panel and opens
at a quick, constant pace over a green backdrop. It reaches full bloom on the
hit frame, when "TOUCH" shows in its centre. Bursts: vivid petals and leaves
(PERFECT), orange petals (GREAT), green leaves (GOOD), a small green light
(POOR, early or late). On MISS the flower wilts and fades.

Usage: python3 tools/markers/make_summer.py [output_dir] [--preview out.png]
"""
import math
import sys

from marker_lib import (APPROACH_FRAMES, BURST_FRAMES, Painter, Particles, blade_points, ease_out, lerp, mix,
                        parse_args, rgba, segment, write_marker)

SIZE = 256
GREEN_BG = (20, 110, 60)
LEAF = (70, 200, 90)
LEAF_DARK = (30, 130, 60)
PETAL = (255, 95, 160)
PETAL_LIGHT = (255, 185, 215)
HEART = (255, 210, 60)
VIVID = [(255, 70, 150), (255, 160, 40), (255, 230, 60), (190, 90, 255), (255, 110, 90), (90, 200, 255)]
INSET = 0.05


def backdrop(pt, alpha):
    pt.rect(INSET, INSET, 1 - INSET, 1 - INSET, rgba((8, 40, 25), alpha * 0.85), radius=0.04)
    pt.circle(0.5, 0.5, 0.38, rgba(GREEN_BG, alpha * 0.8), blur=0.08)


def flower(pt, scale, bloom, alpha, petal=PETAL, light=PETAL_LIGHT, leaf=LEAF, droop=0.0, spin=0.0):
    """bloom 0 = closed bud, 1 = fully open. Units are scaled about the centre."""
    c = 0.5
    # Leaves behind the flower.
    for n in range(4):
        a = math.radians(45 + 90 * n) + spin * 0.3
        L = 0.44 * scale * lerp(0.3, 1.0, bloom)
        pt.poly(blade_points(c, c, L, L * 0.42, a + droop, start=L * 0.15), rgba(leaf, alpha))
        pt.line([(c, c), (c + math.cos(a + droop) * L * 0.9, c + math.sin(a + droop) * L * 0.9)],
                rgba(LEAF_DARK, alpha * 0.8), 0.006 * scale + 0.002)
    # Two rings of petals that swing open.
    for ring, (count, length, width, col, off) in enumerate([
            (8, 0.40, 0.20, petal, 0.0), (8, 0.27, 0.15, light, math.pi / 8)]):
        for n in range(count):
            a = off + 2 * math.pi * n / count + spin
            L = length * scale * lerp(0.35, 1.0, bloom)
            W = width * scale * lerp(0.25, 1.0, bloom)
            # Closed petals point inward-up; open petals lie flat.
            pt.poly(blade_points(c, c, L, W, a + droop * (1 if n % 2 else -1), profile=0.55),
                    rgba(mix(col, (255, 255, 255), 0.1 * ring), alpha))
    pt.circle(c, c, 0.075 * scale * lerp(0.6, 1.0, bloom), rgba(HEART, alpha))
    pt.circle(c, c, 0.045 * scale * lerp(0.6, 1.0, bloom), rgba((255, 160, 40), alpha))


def approach_frame(i):
    t = i / (APPROACH_FRAMES - 1)          # constant speed: plain linear time
    pt = Painter(SIZE)
    backdrop(pt, lerp(0.2, 1.0, t))
    flower(pt, scale=lerp(0.18, 1.0, t), bloom=t, alpha=lerp(0.35, 1.0, segment(t, 0.0, 0.3)),
           spin=(1 - t) * 1.2)
    a = segment(t, 0.86, 1.0)
    if a > 0:
        pt.text("TOUCH", 0.5, 0.5, lerp(0.16, 0.22, a), rgba((255, 255, 255), a),
                stroke=rgba((150, 20, 80), a), stroke_w=0.012, glow=rgba((255, 120, 190), a * 0.9))
    return pt.finish()


def scatter(pt, t, parts, petal_len, leaf_len):
    fade = (1 - t) ** 1.4
    for it, x, y, rot in parts.at(t):
        s = it["size"] / 0.07
        if it["kind"] == "leaf":
            L = leaf_len * s
            pt.poly(blade_points(x - math.cos(rot) * L / 2, y - math.sin(rot) * L / 2, L, L * 0.45, rot),
                    rgba(it["color"], fade))
        else:
            L = petal_len * s
            pt.poly(blade_points(x - math.cos(rot) * L / 2, y - math.sin(rot) * L / 2, L, L * 0.6, rot,
                                 profile=0.5), rgba(it["color"], fade))


PARTS = {
    "perfect": Particles(5, 18, speed=(0.25, 0.48), colors=VIVID + [LEAF], spin=(-6, 6),
                         kinds=["petal", "petal", "leaf"]),
    "great": Particles(9, 12, speed=(0.22, 0.42), colors=[(255, 150, 30), (255, 120, 20), (255, 185, 70)],
                       kinds=["petal"]),
    "good": Particles(13, 10, speed=(0.2, 0.4), colors=[LEAF, (110, 220, 110), LEAF_DARK], kinds=["leaf"]),
}


def burst_frame(kind, i):
    t = i / (BURST_FRAMES - 1)
    pt = Painter(SIZE)
    e = ease_out(t)
    if kind == "perfect":
        pt.circle(0.5, 0.5, lerp(0.1, 0.42, e), rgba((255, 225, 140), 0.45 * (1 - t) ** 2), blur=0.05)
        pt.ring(0.5, 0.5, lerp(0.2, 0.5, e), rgba((255, 240, 160), (1 - t) ** 1.5), 0.016 * (1 - t) + 0.004)
        scatter(pt, t, PARTS["perfect"], 0.13, 0.12)
    elif kind == "great":
        pt.circle(0.5, 0.5, lerp(0.08, 0.3, e), rgba((255, 170, 60), 0.35 * (1 - t) ** 2), blur=0.05)
        scatter(pt, t, PARTS["great"], 0.12, 0.1)
    elif kind == "good":
        scatter(pt, t, PARTS["good"], 0.1, 0.11)
    elif kind == "poor":
        # A small green light that swells a little and fades.
        a = (1 - t) ** 1.2
        pt.circle(0.5, 0.5, lerp(0.10, 0.20, e), rgba((90, 255, 140), 0.55 * a), blur=0.05)
        pt.circle(0.5, 0.5, lerp(0.04, 0.07, e), rgba((220, 255, 220), a), blur=0.01)
    else:  # miss: the flower wilts, greys out and sinks
        grey = mix(PETAL, (110, 110, 120), e)
        flower(pt, scale=lerp(1.0, 0.8, e), bloom=1 - 0.4 * e, alpha=(1 - t) * 0.8, petal=grey,
               light=mix(PETAL_LIGHT, (140, 140, 150), e), leaf=mix(LEAF, (90, 100, 90), e), droop=0.35 * e)
    return pt.finish()


def main():
    out_dir, preview = parse_args(sys.argv[1:], "assets/markers/summer")
    approach = [approach_frame(i) for i in range(APPROACH_FRAMES)]
    bursts = {k: [burst_frame(k, i) for i in range(BURST_FRAMES)]
              for k in ("perfect", "great", "good", "poor", "miss")}
    write_marker("Summer", "make_summer.py", out_dir, SIZE, approach, bursts, preview)


if __name__ == "__main__":
    main()
