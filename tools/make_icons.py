#!/usr/bin/env python3
"""
Redraw the WhoIsCallingCC Control Center glyphs so they reproduce the
detective silhouette of Resources/SettingsIcon.png (fedora + face +
V-collar coat + magnifier).

Geometry is authored in "u" units = the coordinate system of
SettingsIcon@3x.png (87x87), measured off that artwork, then scaled to
each output size with per-size hinting so thin strokes / gaps survive.

A point may be written (x, y) for a smooth spline knot or (x, y, 'c')
for a hard corner.

Usage:  python3 tools/make_icons.py            # rewrites ../Resources/Icon*.png
        ICON_OUT=/tmp python3 tools/make_icons.py

Requires Pillow.  SettingsIcon*.png are the app artwork and are not generated.
"""

import os
from PIL import Image, ImageDraw

_REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get("ICON_OUT") or os.path.join(_REPO, "Resources")

# ---------------------------------------------------------------- geometry (u)

CROWN_PATH = [
    (29.3, 21.8),
    (30.1, 17.0),
    (30.8, 13.6),
    (31.8, 11.5),
    (33.5, 10.3),
    (35.7, 10.2),   # left pinch peak
    (37.8, 11.0),
    (40.0, 12.2),
    (41.9, 12.8),   # centre dent
    (43.8, 12.2),
    (46.0, 11.0),
    (48.1, 10.2),   # right pinch peak
    (50.2, 10.3),
    (51.9, 11.5),
    (52.9, 13.6),
    (53.6, 17.0),
    (54.4, 21.8),
]
CROWN_W = 2.35

BRIM = [
    (23.0, 25.2), (23.4, 23.3), (25.2, 21.7), (28.5, 20.7),
    (34.0, 20.1), (41.5, 19.9), (49.0, 20.1), (54.5, 20.7),
    (57.8, 21.7), (59.6, 23.3), (60.0, 25.2), (59.6, 27.1),
    (58.1, 28.9), (55.8, 30.2), (52.0, 31.2), (46.5, 31.8),
    (41.5, 32.0), (36.5, 31.8), (31.0, 31.2), (27.2, 30.2),
    (24.9, 28.9), (23.4, 27.1),
]

HEAD = [
    (29.0, 32.0), (29.0, 36.5), (29.9, 39.0),
    (31.4, 41.5), (33.0, 43.6), (35.1, 45.6), (37.6, 47.0),
    (41.5, 47.6),                                   # chin
    (45.4, 47.0), (47.9, 45.6), (50.0, 43.6), (51.6, 41.5),
    (53.1, 39.0), (54.0, 36.5), (54.0, 32.0),
    (53.0, 26.0), (48.0, 24.6), (41.5, 24.3), (35.0, 24.6), (30.0, 26.0),
]

# shadow crescent between brim underside and face — erased
CRESCENT = [
    (26.3, 23.2, 'c'),
    (27.6, 25.3), (29.6, 26.6), (33.0, 27.4),
    (37.2, 28.0), (41.5, 28.7), (45.8, 28.0), (50.0, 27.4),
    (53.4, 26.6), (55.4, 25.3),
    (56.7, 23.2, 'c'),
    (58.3, 25.5), (58.0, 27.3), (56.6, 28.7), (54.0, 29.7),
    (50.0, 30.7), (44.6, 31.4), (41.5, 31.7), (38.4, 31.4),
    (33.0, 30.7), (29.0, 29.7), (26.4, 28.7), (25.0, 27.3),
    (24.7, 25.5),
]

COAT = [
    (41.5, 54.6, 'c'),                              # V apex
    (40.2, 53.0), (38.6, 51.4),
    (35.6, 49.1, 'c'),                              # left lapel point
    (33.4, 50.8), (29.2, 52.9), (25.2, 54.5), (21.2, 56.2),
    (18.0, 58.0), (16.3, 60.0), (15.2, 63.0), (14.7, 67.0),
    (14.3, 71.0),
    (14.1, 75.6, 'c'), (59.0, 75.6, 'c'),           # clipped hem
    (59.0, 62.0), (58.4, 58.4), (56.6, 55.7), (53.4, 53.6), (49.8, 51.4),
    (47.4, 49.1, 'c'),                              # right lapel point
    (44.4, 51.4), (42.8, 53.0),
]

LENS_C = (69.5, 53.4)
LENS_RO = 11.0
LENS_RI = 7.85
HANDLE_A = (62.2, 61.0)
HANDLE_B = (55.2, 71.9)
HANDLE_W = 6.2
MAG_GAP = 4.0          # clearance carved out of the coat around the magnifier

WORK = 12.0            # working resolution, px per u

# ------------------------------------------------------------------- utilities


def _expand(points):
    """Corner knots ('c') are tripled so the spline pins them and stays sharp."""
    out = []
    for p in points:
        if len(p) > 2:
            out += [(p[0], p[1])] * 3
        else:
            out.append((p[0], p[1]))
    return out


def catmull(points, closed, steps=16):
    """Catmull-Rom through `points`, returned as a dense polyline."""
    p = _expand(points)
    ext = ([p[-1]] + p + [p[0], p[1]]) if closed else ([p[0]] + p + [p[-1], p[-1]])
    out = []
    n = len(p) if closed else len(p) - 1
    for i in range(n):
        p0, p1, p2, p3 = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
        if p1 == p2:
            out.append(p1)
            continue
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            out.append((
                0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t
                       + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3),
                0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t
                       + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3),
            ))
    if not closed:
        out.append(p[-1])
    return out


class Layer:
    """Single-channel coverage layer drawn in u-space at WORK px/u."""

    def __init__(self, px):
        self.img = Image.new("L", (px, px), 0)
        self.d = ImageDraw.Draw(self.img)

    @staticmethod
    def T(pt):
        return (pt[0] * WORK, pt[1] * WORK)

    def poly(self, pts, v=255):
        self.d.polygon([self.T(p) for p in catmull(pts, True)], fill=v)

    def stroke(self, pts, w, v=255):
        xy = [self.T(p) for p in catmull(pts, False)]
        wpx = w * WORK
        self.d.line(xy, fill=v, width=int(round(wpx)), joint="curve")
        r = wpx / 2.0
        for x, y in (xy[0], xy[-1]):
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=v)

    def disc(self, c, r, v=255):
        x, y = self.T(c)
        rr = r * WORK
        self.d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=v)

    def capsule(self, a, b, w, v=255):
        (ax, ay), (bx, by) = self.T(a), self.T(b)
        r = w * WORK / 2.0
        self.d.line([(ax, ay), (bx, by)], fill=v, width=int(round(w * WORK)))
        for x, y in ((ax, ay), (bx, by)):
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=v)


def erase(dst, mask):
    return Image.composite(dst, Image.new("L", dst.size, 0),
                           mask.point(lambda v: 255 - v))


def union(a, b):
    return Image.composite(Image.new("L", a.size, 255), a, b)


# --------------------------------------------------------------------- render

FILL = 0.875           # glyph extent as a fraction of the canvas


def render_alpha(size):
    content = size * FILL
    dev = content / 67.0            # device px per u at the target size

    # hinting: keep hairlines and gaps from dissolving at 1x
    crown_w = max(CROWN_W, 1.7 / dev)
    lens_ri = LENS_RO - max(LENS_RO - LENS_RI, 2.1 / dev)
    gap = max(MAG_GAP, 1.8 / dev)

    px = int(WORK * 96)
    body = Layer(px)
    body.stroke(CROWN_PATH, crown_w)
    body.poly(BRIM)
    body.poly(HEAD)
    body.poly(COAT)
    body.poly(CRESCENT, v=0)

    mag = Layer(px)
    mag.disc(LENS_C, LENS_RO)
    mag.disc(LENS_C, lens_ri, v=0)
    mag.capsule(HANDLE_A, HANDLE_B, HANDLE_W)

    clear = Layer(px)
    clear.disc(LENS_C, LENS_RO + gap)
    clear.capsule(HANDLE_A, HANDLE_B, HANDLE_W + 2 * gap)

    glyph = union(erase(body.img, clear.img), mag.img)

    # fit: uniform scale so the longer side lands on `content`, then centre
    box = glyph.getbbox()
    glyph = glyph.crop(box)
    k = content / max(glyph.width, glyph.height)
    w, h = max(1, round(glyph.width * k)), max(1, round(glyph.height * k))
    glyph = glyph.resize((w, h), Image.LANCZOS)

    out = Image.new("L", (size, size), 0)
    out.paste(glyph, ((size - w) // 2, (size - h) // 2))
    return out


def write(name, alpha, rgb):
    img = Image.new("RGBA", alpha.size, rgb + (0,))
    img.putalpha(alpha)
    path = os.path.join(OUT, name)
    img.save(path, optimize=True)
    print("wrote", path, img.size)


VARIANTS = {
    "Icon":      (0, 0, 0),           # template-rendered fallback
    "IconWhite": (255, 255, 255),     # OFF state, dark plate
    "IconOn":    (0, 122, 255),       # ON state, light plate
}

if __name__ == "__main__":
    for size, suffix in ((40, ""), (80, "@2x"), (120, "@3x")):
        a = render_alpha(size)
        for base, rgb in VARIANTS.items():
            write(f"{base}{suffix}.png", a, rgb)
