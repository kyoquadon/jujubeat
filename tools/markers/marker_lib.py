"""Shared helpers for the marker generators (make_*.py).

Every marker is drawn from code at a supersampled size, scaled down for clean
edges, and written as sprite sheets plus marker.json in the format the game's
MarkerSkin reads. All markers render at 60 fps: 36 approach frames (600 ms at
the default speed) and 20 frames per judgement burst (0.33 s). The game also
blends neighbouring frames, so slower speed settings stay smooth.
"""
import json
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FPS = 60
APPROACH_FRAMES = 36
BURST_FRAMES = 20
COLUMNS = 6
JUDGEMENT_ORDER = ["perfect", "great", "good", "poor", "miss"]
FONT = Path(__file__).resolve().parents[2] / "assets" / "fonts" / "Rajdhani-Bold.ttf"


def lerp(a, b, t):
    return a + (b - a) * t


def clamp01(t):
    return max(0.0, min(1.0, t))


def ease_in(t):
    return t * t


def ease_out(t):
    return 1 - (1 - t) * (1 - t)


def ease_in_out(t):
    return 3 * t * t - 2 * t * t * t


def segment(t, start, end):
    """0..1 progress of t through [start, end]."""
    return clamp01((t - start) / (end - start))


def rgba(color, alpha):
    return tuple(int(c) for c in color[:3]) + (int(255 * clamp01(alpha)),)


def mix(c1, c2, t):
    return tuple(lerp(c1[i], c2[i], t) for i in range(3))


class Painter:
    """One supersampled frame. Coordinates are in panel units (0..1)."""

    def __init__(self, size, ss=3):
        self.size, self.ss = size, ss
        self.px = size * ss
        self.img = Image.new("RGBA", (self.px, self.px), (0, 0, 0, 0))

    def p(self, x, y):
        return (x * self.px, y * self.px)

    def layer(self):
        return Image.new("RGBA", (self.px, self.px), (0, 0, 0, 0))

    def add(self, layer, blur=0.0):
        if blur > 0:
            layer = layer.filter(ImageFilter.GaussianBlur(blur * self.px))
        self.img.alpha_composite(layer)

    def poly(self, pts, color, blur=0.0, outline=None, width=0.0):
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        d.polygon([self.p(x, y) for x, y in pts], fill=color)
        if outline is not None and width > 0:
            pp = [self.p(x, y) for x, y in pts]
            d.line(pp + [pp[0]], fill=outline, width=max(1, int(width * self.px)), joint="curve")
        self.add(lay, blur)

    def circle(self, cx, cy, r, color, blur=0.0):
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        x, y = self.p(cx, cy)
        rr = r * self.px
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=color)
        self.add(lay, blur)

    def ring(self, cx, cy, r, color, width, blur=0.0):
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        x, y = self.p(cx, cy)
        rr = r * self.px
        d.ellipse([x - rr, y - rr, x + rr, y + rr], outline=color, width=max(1, int(width * self.px)))
        self.add(lay, blur)

    def line(self, pts, color, width, blur=0.0):
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        d.line([self.p(x, y) for x, y in pts], fill=color, width=max(1, int(width * self.px)), joint="curve")
        self.add(lay, blur)

    def rect(self, x0, y0, x1, y1, color, radius=0.0, blur=0.0):
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        d.rounded_rectangle([*self.p(x0, y0), *self.p(x1, y1)], radius=radius * self.px, fill=color)
        self.add(lay, blur)

    def text(self, s, cx, cy, height, color, stroke=None, stroke_w=0.0, glow=None):
        font = ImageFont.truetype(str(FONT), max(8, int(height * self.px)))
        lay = self.layer()
        d = ImageDraw.Draw(lay)
        x, y = self.p(cx, cy)
        kw = {"anchor": "mm", "font": font}
        if glow is not None:
            g = self.layer()
            ImageDraw.Draw(g).text((x, y), s, fill=glow, stroke_width=int(stroke_w * self.px * 2.5),
                                   stroke_fill=glow, **kw)
            self.add(g, 0.02)
        d.text((x, y), s, fill=color, stroke_width=int(stroke_w * self.px),
               stroke_fill=stroke if stroke else color, **kw)
        self.add(lay)

    def finish(self):
        return self.img.resize((self.size, self.size), Image.LANCZOS)


def star_points(cx, cy, r_out, r_in, spikes, rng=None, jitter=0.0, rot=0.0):
    pts = []
    for i in range(spikes * 2):
        a = rot + math.pi * i / spikes
        r = r_out if i % 2 == 0 else r_in
        if rng is not None and jitter:
            r *= 1 + rng.uniform(-jitter, jitter)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def regular_points(cx, cy, r, sides, rot=0.0):
    return [(cx + math.cos(rot + 2 * math.pi * i / sides) * r,
             cy + math.sin(rot + 2 * math.pi * i / sides) * r) for i in range(sides)]


def blade_points(bx, by, length, width, angle, profile=0.7, steps=14, start=0.0):
    """A leaf or petal shape growing from (bx, by) along `angle`."""
    ca, sa = math.cos(angle), math.sin(angle)
    left, right = [], []
    for k in range(steps + 1):
        u = k / steps
        half = width / 2 * math.sin(math.pi * u) ** profile
        along = start + u * length
        ax, ay = bx + ca * along, by + sa * along
        left.append((ax - sa * half, ay + ca * half))
        right.append((ax + sa * half, ay - ca * half))
    return left + right[::-1]


class Particles:
    """Seeded particles that fly out from the centre and fade."""

    def __init__(self, seed, count, speed=(0.25, 0.45), size=(0.05, 0.09), spin=(-4, 4), colors=None,
                 gravity=0.08, kinds=None):
        rng = random.Random(seed)
        self.items = []
        for i in range(count):
            a = 2 * math.pi * i / count + rng.uniform(-0.3, 0.3)
            self.items.append({
                "dir": (math.cos(a), math.sin(a)),
                "speed": rng.uniform(*speed),
                "size": rng.uniform(*size),
                "rot0": rng.uniform(0, 2 * math.pi),
                "spin": rng.uniform(*spin),
                "color": colors[i % len(colors)] if colors else (255, 255, 255),
                "kind": kinds[i % len(kinds)] if kinds else "dot",
            })
        self.gravity = gravity

    def at(self, t):
        e = ease_out(t)
        for it in self.items:
            x = 0.5 + it["dir"][0] * it["speed"] * e
            y = 0.5 + it["dir"][1] * it["speed"] * e + self.gravity * t * t
            yield it, x, y, it["rot0"] + it["spin"] * t


def sheet(frames, size):
    rows = math.ceil(len(frames) / COLUMNS)
    out = Image.new("RGBA", (COLUMNS * size, rows * size), (0, 0, 0, 0))
    for n, f in enumerate(frames):
        out.paste(f, ((n % COLUMNS) * size, (n // COLUMNS) * size))
    return out, rows


def write_marker(name, generator, out_dir, size, approach, bursts, preview=None, preview_bg=(32, 33, 40)):
    """Writes the sheets and marker.json; `bursts` maps judgement -> frames."""
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    meta = {
        "name": name,
        "author": f"jujubeat team (generated by tools/markers/{generator})",
        "licence": "Original work, project-owned",
        "size": size,
        "fps": FPS,
        "hit_frame": len(approach) - 1,
        "lead_ms": round(len(approach) * 1000 / FPS),
    }
    all_frames = {"approach": approach, **{k: bursts[k] for k in JUDGEMENT_ORDER}}
    for kind, frames in all_frames.items():
        img, rows = sheet(frames, size)
        img.save(out_dir / f"{kind}.png", optimize=True)
        meta[kind] = {"sprite_sheet": f"{kind}.png", "count": len(frames), "columns": COLUMNS, "rows": rows}
    (out_dir / "marker.json").write_text(json.dumps(meta, indent=4) + "\n")
    if preview:
        step = 4
        cols = max(math.ceil(len(f) / step) + 1 for f in all_frames.values())
        cell = size + 8
        p = Image.new("RGBA", (cols * cell + 8, len(all_frames) * cell + 8), (8, 8, 12, 255))
        for r, frames in enumerate(all_frames.values()):
            pick = frames[::step]
            if (len(frames) - 1) % step:
                pick.append(frames[-1])
            for c, f in enumerate(pick):
                tile = Image.new("RGBA", (size, size), preview_bg + (255,))
                tile.alpha_composite(f)
                p.paste(tile, (8 + c * cell, 8 + r * cell))
        p.convert("RGB").save(preview)
    print(f"{name} marker written to {out_dir}")


def parse_args(argv, default_dir):
    args = list(argv)
    preview = None
    if "--preview" in args:
        k = args.index("--preview")
        preview = args[k + 1]
        del args[k:k + 2]
    return Path(args[0] if args else default_dir), preview
