"""An abstract portrait, painted by painter2DA from dice.

    python portrait.py                  three portraits of leoTest
    python portrait.py -n 1 --seed 42   one, the one seed 42 makes (more or less: the painter has dice of its own)
    python portrait.py --face "b1"      of somebody else

Each is a recipe: a palette, where the bare part of the background is, where the greyed part and the vivid
part are, which tools paint what on which layer, and how. The recipe's written as a script for the painter (the
Auto tab), which paints it, SAVEs it in painter2DA/saved and closes. The recipe and a check of the rules go in
the same folder.

The rules:
  - something on all seven layers
  - about a quarter of the background left bare
  - at least one purple tool (brush, palette knife, sponge, splatter) and one blue (lines, pencil, flow, outline)
  - an eye and at least part of the mouth can be made out
  - one part nearly without colour, and one part vivid
  - abstract, but still a portrait

Needs numpy and Pillow (the map maker's .venv has both).
"""
import argparse, colorsys, json, math, os, random, subprocess, sys, tempfile, time
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROCESSING = r"C:\Program Files\Processing\Processing.exe"

# the panel's numbers
B, A = 6, 5
PHOTO, CANVAS, MIX, MASSES, RANDOM, PALETTE, MESH, MESH_PAL = range(8)            # pick up from
ONE, START_END, TWO, CHUNK, COPY = range(5)                                        # carry
ANY, BY_MAP, GRID, MOUSE, ON_OUTLINE, AT_VERTEX, AT_TRI, AT_BLOB = range(8)        # start at
ALL, MASS_COLOUR, MESH_COLOUR, BLOBS, TRIS, OBJECTS, PARTS, ZONE, TRI_CENTERS, VERTICES = range(10)   # in area
IMPORTANCE, CURVATURE, DEPTH, LIGHT = 1, 2, 3, 4                                   # maps
C_PHOTO, C_IMPORTANCE, C_CURVATURE, C_DEPTH, C_LIGHT, C_MASSES, C_MASSES_PAL, C_MESH, C_MESH_PAL, C_LINES = range(10)  # COPY's
NORMAL, MULTIPLY, SCREEN = 0, 1, 2
TOOLS = ["brush", "knife", "splat", "line", "pencil", "flow", "outline", "sponge", "scrape", "copy"]
PURPLE, BLUE = {"brush", "knife", "sponge", "splat"}, {"line", "pencil", "flow", "outline"}
# parts.png's numbers
BACKGROUND, SKIN, NOSE, L_EYE, R_EYE, L_BROW, R_BROW, L_EAR, R_EAR, MOUTH, U_LIP, L_LIP, HAIR, NECK, CLOTHES = \
    0, 1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 17, 18


def argb(h, s, v):
    r, g, b = colorsys.hsv_to_rgb(h % 360 / 360, min(1, max(0, s)), min(1, max(0, v)))
    c = 0xFF << 24 | round(r * 255) << 16 | round(g * 255) << 8 | round(b * 255)
    return c - (1 << 32)                          # Processing's colours are signed


# ------------------------------------------------------------------------------------------- the sitter

class Sitter:
    def __init__(self, maps, face):
        self.name = face
        d = os.path.join(maps, face)
        self.w, self.h = Image.open(os.path.join(d, "photo.png")).size
        p = Image.open(os.path.join(d, "parts.png")).convert("L").resize((self.w, self.h), Image.NEAREST)
        self.parts = np.array(p)
        self.yy, self.xx = np.mgrid[0:self.h, 0:self.w]
        self.background = self.parts == BACKGROUND
        self.skin = np.isin(self.parts, [SKIN, NOSE])
        face = self.skin
        y, x = np.where(face)
        self.fx, self.fy = x.mean(), y.mean()
        self.fw, self.fh = np.percentile(x, 98) - np.percentile(x, 2), np.percentile(y, 98) - np.percentile(y, 2)

    def part(self, *k):
        return np.isin(self.parts, k)

    def box(self, *k):
        y, x = np.where(self.part(*k))
        return (x.min(), y.min(), x.max(), y.max()) if len(x) else None

    # a soft lump of a shape round (cx, cy): an ellipse with a wandering edge
    def lump(self, rnd, cx, cy, rx, ry, rough=0.25):
        a = np.arctan2((self.yy - cy) / ry, (self.xx - cx) / rx)
        r = np.hypot((self.xx - cx) / rx, (self.yy - cy) / ry)
        edge = np.ones_like(r)
        for k in (2, 3, 5):
            edge += rough / k * 1.5 * np.sin(k * a + rnd.uniform(0, 2 * math.pi)) * rnd.uniform(0.4, 1)
        return r < edge

    def spots(self, mask, every=9):
        y, x = np.where(mask[::every, ::every])
        out = []
        for i, j in zip(x, y):
            out += [round((i * every + 0.5) / self.w, 5), round((j * every + 0.5) / self.h, 5)]
        return out


# ------------------------------------------------------------------------------------------- the recipe

class Recipe:
    def __init__(self, seed, sitter):
        self.seed, self.s = seed, sitter
        self.rnd = random.Random(seed)
        self.notes, self.stages, self.used = [], [], set()
        self.setup = {"face": sitter.name}
        self.loose = self.r(0.2, 1)               # how abstract: bigger, fewer, wilder marks

    def note(self, what):
        self.notes.append(what)

    def chance(self, p):
        return self.rnd.random() < p

    def r(self, a, b):
        return self.rnd.uniform(a, b)

    def pick(self, *things):
        return self.rnd.choice(things)

    # a stage: nothing painting, while what's been set takes hold
    def wait(self, sets=None, frames=14):
        off = {t + "_on": 0 for t in TOOLS}
        self.stages.append({"name": "wait", "set": {**off, **(sets or {})}, "frames": frames})

    # a stage: one tool painting
    def paint(self, name, tool, layer, frames, **settings):
        self.used.add(tool)
        sets = {tool + "_on": 1, tool + "_layer": layer}
        for k, v in settings.items():
            sets[k if k.startswith(("accent", "mass", "layer")) else tool + "_" + k] = v
        self.stages.append({"name": name, "set": sets, "frames": max(2, round(frames))})

    # COPY's and ERASE's buttons read the panel as it was the frame before, so they're a stage of their own
    def button(self, name, sets, command):
        self.wait(sets, 4)
        self.stages.append({"name": name, "set": {}, "do": [command], "frames": 2})

    def copy(self, name, what, layer, in_area, side=0, fade=-10, tint=None):
        s = {"copy_on": 1, "copyWhat": what, "copy_layer": layer, "copy_inArea": in_area, "copy_areaSide": side,
             "copy_edgeFade": fade, "copyTint": 0 if tint is None else 1}
        if tint is not None: s["copyInk"] = tint
        self.button(name, s, "copyMap")

    def erase(self, name, layer, in_area, side=0, fade=0):
        self.button(name, {"scrape_on": 1, "scrape_kind": 2, "scrape_layer": layer, "scrape_inArea": in_area,
                           "scrape_areaSide": side, "scrape_edgeFade": fade}, "eraseArea")

    # other blobs picked, for what comes next
    def zone(self, mask):
        self.wait({"areaBlobs": self.s.spots(mask)}, 16)

    # -------------------------------------------------------------------------------- choosing

    def palette(self):
        mood = self.pick("night", "fauve", "earth", "ice and fire", "duotone", "acid")
        base = self.r(0, 360)
        if mood == "night":
            hues, sat, lights = [self.r(205, 265), self.r(160, 200), self.r(20, 50)], (0.5, 0.9), (0.08, 0.92)
        elif mood == "fauve":
            hues, sat, lights = [base, base + self.r(100, 140), base + self.r(200, 260)], (0.6, 0.95), (0.16, 1)
        elif mood == "earth":
            hues, sat, lights = [self.r(8, 30), self.r(32, 52), self.r(185, 225)], (0.3, 0.7), (0.1, 0.96)
        elif mood == "ice and fire":
            hues, sat, lights = [self.r(0, 22), self.r(185, 215), self.r(38, 55)], (0.45, 0.95), (0.08, 1)
        elif mood == "duotone":
            hues, sat, lights = [base, base + self.r(165, 195), base + 8], (0.4, 0.85), (0.08, 0.98)
        else:
            hues, sat, lights = [self.r(60, 95), self.r(280, 325), self.r(180, 215)], (0.5, 0.95), (0.12, 1)
        cols = []
        for g, n in enumerate((9, 8, 4)):
            for j in range(n):
                t = (j + self.r(0.2, 0.8)) / n
                v = lights[0] + (lights[1] - lights[0]) * t
                s = self.r(*sat) * (0.45 + 0.55 * math.sin(math.pi * min(1, t * 1.15)))
                cols.append(argb(hues[g] + self.r(-12, 12), s, v))
        for v in (0.1, 0.52, 0.94):
            cols.append(argb(hues[0], self.r(0.04, 0.12), v))
        self.hues = hues
        self.setup["paletteGen"] = {"palette": cols, "changes": [0, 1, 1] * 24, "scheme": 0, "hue": round(hues[0])}
        self.setup["paletteKeepLight"] = round(self.r(0.45, 0.8), 2)
        self.dark = argb(hues[0], self.r(0.4, 0.8), self.r(0.08, 0.2))
        self.note(f"looseness {self.loose:.2f}")
        self.note(f"palette: {mood}, hues {', '.join(str(round(h % 360)) for h in hues)}")

    # the bare part of the background: a quarter of it, in one or two pieces, nearest to a spot on its edge
    def bare(self):
        s = self.s
        inside = s.background.copy()
        spots = [("top left", 0, 0), ("left", 0, 0.5), ("right", 1, 0.55), ("lower right", 1, 0.75), ("top right", 1, 0.02)]
        where = self.rnd.sample(spots, self.pick(1, 1, 2))
        d = np.full(inside.shape, 1e9)
        for _, x, y in where:
            d = np.minimum(d, np.hypot((s.xx / s.w - x) * s.w / s.h, s.yy / s.h - y) + 0.02 * np.sin(s.xx / 37 + x) )
        cut = np.percentile(d[inside], 25)
        self.bare_mask = inside & (d < cut)
        self.setup["areaTris"] = s.spots(self.bare_mask, 5)
        self.note("bare background: " + " and ".join(n for n, _, _ in where))

    # the features that stay readable: one eye or both, and the mouth, or most of it
    def features(self):
        s = self.s
        eyes = self.pick([L_EYE], [R_EYE], [L_EYE, R_EYE], [L_EYE, R_EYE])
        mask = np.zeros_like(s.background)
        for e in eyes:
            x0, y0, x1, y1 = s.box(e)
            w = x1 - x0
            mask |= s.lump(self.rnd, (x0 + x1) / 2, (y0 + y1) / 2 - 0.12 * w, w * self.r(0.72, 0.95), w * self.r(0.42, 0.6), 0.15)
        x0, y0, x1, y1 = s.box(U_LIP, L_LIP)
        w = x1 - x0
        half = self.pick("all", "all", "left", "right")
        shift = {"all": 0, "left": -0.14, "right": 0.14}[half] * w
        mask |= s.lump(self.rnd, (x0 + x1) / 2 + shift, (y0 + y1) / 2, w * (0.6 if half == "all" else 0.48), w * self.r(0.26, 0.36), 0.15)
        if self.chance(0.4):
            x0, y0, x1, y1 = s.box(NOSE)
            mask |= s.lump(self.rnd, (x0 + x1) / 2, y0 + 0.75 * (y1 - y0), (x1 - x0) * 0.55, (y1 - y0) * 0.3, 0.15)
        self.feature_mask, self.eyes = mask, eyes
        self.note(f"eyes: {len(eyes)}, mouth: {half}")

    # the part that's nearly without colour: one side of a line through the head; and the vivid part, a lump well
    # away from it
    def grey_and_vivid(self):
        s = self.s
        kind = self.pick("slice", "slice", "hair", "lower")
        ang = self.r(0, 2 * math.pi)
        side = (s.xx - s.fx) * math.cos(ang) + (s.yy - s.fy) * math.sin(ang)
        if kind == "slice":
            grey = (side > s.fw * self.r(0.1, 0.3)) & ~s.background & (np.hypot(s.xx - s.fx, (s.yy - s.fy) * 0.7) < s.fw * self.r(0.6, 1.0))
        elif kind == "hair":
            grey = s.part(HAIR) & (side > s.fw * self.r(0, 0.35))
        else:
            ang = math.pi / 2 + self.r(-0.35, 0.35)
            side = (s.xx - s.fx) * math.cos(ang) + (s.yy - s.fy) * math.sin(ang)
            grey = (side > s.fh * self.r(0.5, 0.66)) & ~s.background
        self.grey_mask = grey & ~s.background
        if self.grey_mask.mean() < 0.08:          # too little to notice
            return self.grey_and_vivid()
        best = None
        for _ in range(60):
            cx, cy = s.fx + self.r(-0.75, 0.75) * s.fw, s.fy + self.r(-0.95, 0.8) * s.fh
            x, y = int(np.clip(cx, 0, s.w - 1)), int(np.clip(cy, 0, s.h - 1))
            if s.background[y, x] or self.feature_mask[y, x]: continue
            rx, ry = s.fw * self.r(0.16, 0.3), s.fw * self.r(0.16, 0.3)
            m = s.lump(self.rnd, cx, cy, rx, ry, 0.4)
            score = (m & self.grey_mask).sum() / m.sum() + 0.6 * (m & self.feature_mask).sum() / m.sum() + 0.5 * (m & s.background).sum() / m.sum()
            if best is None or score < best[0]: best = (score, m, cx, cy)
        self.vivid_mask = best[1] & ~self.grey_mask
        self.vivid_at = (best[2] / s.w, best[3] / s.h)
        self.vivid_hue = self.pick(*self.hues) + self.pick(0, 0, 180, 150)
        self.note(f"grey part: {kind};  vivid part at {best[2] / s.w:.2f}, {best[3] / s.h:.2f}, hue {round(self.vivid_hue % 360)}")

    def world(self):
        self.setup.update({
            "massBlobs": round(self.r(900, 3200)), "massRound": round(self.r(3, 24), 1), "massJoin": round(self.r(0.3, 1.6), 1), "massSat": round(self.r(1.1, 1.9), 2), "massHue": round(self.r(-0.06, 0.06), 3), "massSmooth": round(self.r(1, 5), 1),
            "meshSpacing": round(self.r(8, 16)), "meshStrength": round(self.r(18, 45)), "meshFill": round(self.r(0.75, 1), 2), "meshJoin": 0,
            "smoothing": self.pick(3, 4, 6, 8),
            "outline_kind": 0, "outline_eyes": 1, "outline_mouth": 1, "outline_sil": int(self.chance(0.6)), "outline_hair": int(self.chance(0.4)),
            "outline_clothes": int(self.chance(0.5)), "outline_face": int(self.chance(0.5)), "outline_brows": int(self.chance(0.6)), "outline_nose": int(self.chance(0.7)),
            "outline_smooth": round(self.r(0.2, 0.9), 2),
            "lightFrom": self.pick(45, 60, 120, 135, 150, 200), "lightHeight": round(self.r(28, 50)), "lightShine": round(self.r(0.1, 0.45), 2),
            "showWhat": 0, "pace": 1, "recolourOpen": 0,
        })
        for i in range(7):
            lifted = i < 5 and self.chance(0.3)
            self.setup.update({f"layerGap{i}": round(self.r(5, 22)) if lifted else 0, f"boxShadow{i}": round(self.r(0.35, 0.7), 2),
                               f"boxSoftness{i}": round(self.r(0.2, 0.7), 2), f"boxRim{i}": round(self.r(0.1, 0.35), 2) if lifted else 0,
                               f"layerImpasto{i}": round(self.r(0.16, 0.42), 2), f"layerBlend{i}": 0, f"layerSeeThrough{i}": 0, f"layerOn{i}": 1})

    # -------------------------------------------------------------------------------- painting

    # outside the bare part, cut at its edge
    def keep(self, extra=None):
        return {"inArea": TRIS, "areaSide": 1, "areaClip": 1, **(extra or {})}

    def ground(self):
        kind = self.pick("masses", "mesh", "masses", "tinted")
        fade = self.pick(0, 0, -6, -20)
        if kind == "masses": self.copy("ground", C_MASSES_PAL, B, TRIS, 1, fade)
        elif kind == "mesh": self.copy("ground", C_MESH_PAL, B, TRIS, 1, fade)
        else:
            what = self.pick(C_CURVATURE, C_LIGHT, C_LIGHT)
            self.copy("ground", what, B, TRIS, 1, fade, argb(self.hues[self.pick(0, 1)], self.r(0.35, 0.75), self.r(0.4, 0.75)))
        self.note(f"layer B: ground, {kind}")

    # big slabs, all over but the bare part
    def slabs(self):
        tool = self.pick("knife", "knife", "brush")
        self.paint("slabs", tool, A, self.r(40, 90), **self.keep(), size=round(self.r(170, 320)), size_by=self.pick(0, 1), size_amt=0.6, size_inv=1,
                   width=round(self.r(0.2, 0.5), 2), perFrame=round(self.r(2, 5)), pickup=self.pick(PALETTE, MASSES, MESH_PAL, PALETTE),
                   carry=self.pick(ONE, START_END, TWO), startAt=self.pick(ANY, AT_BLOB), follow=round(self.r(0.2, 0.9), 2), around=self.pick(0, 1),
                   opacity=round(self.r(0.75, 0.95), 2), washes=0, thickness=round(self.r(0.4, 0.8), 2), jitterH=0.02, jitterS=0.08, jitterB=0.08)
        self.note(f"layer A: {tool} slabs")

    # the head's forms, in middle-sized marks, thickest where it matters
    def forms(self):
        tool = self.pick("brush", "brush", "knife")
        self.zone(~self.s.background)
        self.paint("forms", tool, 0, self.r(90, 170), inArea=BLOBS, areaSide=0, areaClip=int(self.chance(0.4)), size=round(self.r(90, 130) + 130 * self.loose), size_by=1, size_amt=round(0.7 - 0.4 * self.loose, 2), size_inv=1,
                   width=round(self.r(0.2, 0.42), 2), perFrame=round(self.r(8, 13) - 6 * self.loose), pickup=self.pick(PALETTE, PALETTE, MASSES, MESH_PAL),
                   carry=self.pick(ONE, START_END, START_END, TWO), startAt=BY_MAP, startMap=self.pick(IMPORTANCE, CURVATURE, LIGHT, DEPTH),
                   follow=round(self.r(0.95, 1) - 0.5 * self.loose * self.r(0, 1), 2), around=self.pick(0, 0, 1), opacity=round(self.r(0.8, 1), 2), washes=0,
                   thickness=round(self.r(0.35, 0.8), 2), jitterH=0.02, jitterS=0.1, jitterB=0.1, accentChance=0)
        self.note(f"layer 1: {tool}, the forms")

    # a few big sweeps of the arm
    def gestures(self):
        tool = self.pick("flow", "flow", "knife", "brush")
        if tool == "flow":
            self.paint("gestures", "flow", 0, self.r(14, 34), **self.keep({"areaClip": 1}), src=self.pick(0, 3, 4), smooth=round(self.r(12, 28)), count=round(self.r(2, 5)), speed=40,
                       length=round(self.r(350, 900)), width=round(self.r(9, 20)), pressure=round(self.r(0.4, 0.9), 2), steer=round(self.r(0.1, 0.35), 2), startAt=self.pick(ANY, BY_MAP), startMap=DEPTH,
                       pickup=PALETTE, along=1, every=round(self.r(60, 300)), blendOver=round(self.r(0, 1)), opacity=1, accentChance=0, thickness=0.4)
        else:
            self.paint("gestures", tool, 0, self.r(5, 12), **self.keep(), size=round(self.r(300, 400)), size_by=0, width=round(self.r(0.08, 0.22), 2), perFrame=1, pickup=PALETTE, carry=self.pick(START_END, TWO),
                       startAt=BY_MAP, startMap=DEPTH, follow=round(self.r(0, 0.5), 2), opacity=1, washes=0, thickness=0.7, accentChance=0)
        self.note(f"layer 1: gestures, {tool}")

    # a texture over parts of it: a mosaic of drops on the mesh, sponge prints, or splatter
    def texture(self):
        kind = self.pick("mosaic", "mosaic", "corners", "sponge", "splatter")
        if kind in ("mosaic", "corners"):
            shape = self.pick("kDots", "kDots", "kTris", "kSplat")
            self.paint("texture", "splat", 1, self.r(40, 90), inArea=TRI_CENTERS if kind == "mosaic" else VERTICES, kSplat=int(shape == "kSplat"), kDots=int(shape == "kDots"),
                       kDashes=0, kTris=int(shape == "kTris"), rate=round(self.r(0.2, 0.7), 2), drops=round(self.r(12, 34)), scatter=round(self.r(25, 80)),
                       triSize=round(self.r(0.7, 1.5), 2), vary=0.12, drip=0, trails=0, pickup=self.pick(PALETTE, PHOTO, MASSES, MESH_PAL), carry=self.pick(ONE, COPY, COPY),
                       elsewhere=0, startAt=BY_MAP, startMap=self.pick(IMPORTANCE, CURVATURE, DEPTH), opacity=round(self.r(0.7, 1), 2), thickness=round(self.r(0.12, 0.4), 2), contrast=0.2, accentChance=0)
        elif kind == "sponge":
            self.paint("texture", "sponge", 1, self.r(60, 140), **self.keep(), rate=round(self.r(1.5, 5), 1), sizeRange_lo=round(self.r(40, 70)), sizeRange_hi=round(self.r(80, 160)),
                       sizeEachDip=1, pores=round(self.r(2, 6), 1), open=round(self.r(0.2, 0.6), 2), copy=int(self.chance(0.5)), pickup=self.pick(PALETTE, MASSES, MESH_PAL),
                       startAt=BY_MAP, startMap=self.pick(CURVATURE, LIGHT, DEPTH), opacity=0.9, thickness=round(self.r(0.3, 0.7), 2), accentChance=0)
        else:
            self.paint("texture", "splat", 1, self.r(30, 80), **self.keep(), kSplat=1, kDots=int(self.chance(0.4)), kDashes=int(self.chance(0.4)), kTris=int(self.chance(0.3)), rate=round(self.r(0.3, 0.9), 2),
                       drops=round(self.r(20, 60)), size=round(self.r(14, 40)), big=round(self.r(0.1, 0.5), 2), scatter=round(self.r(50, 160)), trails=round(self.r(0, 0.7), 2), vary=0.1,
                       drip=round(self.r(0, 0.4), 2), pickup=PALETTE, carry=self.pick(ONE, TWO, COPY), elsewhere=0, startAt=BY_MAP, startMap=CURVATURE, opacity=0.95, thickness=0.6, contrast=0.3, accentChance=0)
        self.note(f"layer 2: {kind}")

    # the part nearly without colour: a grey map, then worked over in its own greys
    def grey(self):
        self.zone(self.grey_mask)
        self.copy("grey", C_LIGHT, 2, BLOBS, 0, -round(self.r(4, 22)))
        tool = self.pick("knife", "brush", "brush")
        self.paint("grey worked over", tool, 2, self.r(40, 90), inArea=BLOBS, areaSide=0, areaClip=1, size=round(self.r(90, 220)), size_by=1, size_amt=0.5, size_inv=1,
                   width=round(self.r(0.2, 0.45), 2), perFrame=round(self.r(4, 9)), pickup=CANVAS, carry=self.pick(ONE, START_END), startAt=ANY, follow=round(self.r(0.5, 1), 2),
                   around=self.pick(0, 1), opacity=round(self.r(0.6, 0.95), 2), washes=0, thickness=round(self.r(0.2, 0.5), 2), jitterH=0, jitterS=0, jitterB=round(self.r(0.04, 0.14), 2), accentChance=0)
        self.setup["layerBlend2"] = NORMAL
        self.note(f"layer 3: greys, {tool}")

    # the vivid part
    def vivid(self):
        self.zone(self.vivid_mask)
        h = self.vivid_hue % 360
        accent = {"accentHue_lo": max(0, round(h - 14)), "accentHue_hi": min(360, round(h + 14)), "accentSat_lo": 88, "accentSat_hi": 100, "accentBri_lo": 78, "accentBri_hi": 100}
        self.wait(accent, 4)
        tool = self.pick("knife", "brush", "sponge", "splat")
        common = dict(inArea=BLOBS, areaSide=0, areaClip=int(self.chance(0.6)), pickup=RANDOM, opacity=1, startAt=ANY, thickness=round(self.r(0.6, 1), 2), accentChance=1, jitterH=0, jitterS=0, jitterB=0.03, washes=0)
        if tool in ("knife", "brush"):
            self.paint("vivid", tool, 3, self.r(26, 46), **common, size=round(self.r(90, 190)), size_by=0, width=round(self.r(0.25, 0.5), 2), perFrame=2, follow=round(self.r(0.3, 1), 2), around=0, carry=ONE)
        elif tool == "sponge":
            self.paint("vivid", tool, 3, self.r(30, 50), **common, rate=2, sizeRange_lo=50, sizeRange_hi=110, sizeEachDip=1, pores=3, open=0.1, load=100, loss=12, copy=0, stamps=8)
        else:
            self.paint("vivid", tool, 3, self.r(14, 26), **common, kSplat=1, kDots=int(self.chance(0.5)), kDashes=0, kTris=0, rate=0.7, drops=40, size=round(self.r(45, 80)), big=0.6, scatter=40, trails=0.3,
                       vary=0.05, drip=round(self.r(0, 0.5), 2), dripLength=220, carry=ONE, elsewhere=0, contrast=0)
        self.note(f"layer 4: vivid, {tool}")

    # an eye (or two) and the mouth brought back, in small marks that carry what's under them
    def see(self):
        self.zone(self.feature_mask)
        clear = -round(self.r(8, 28))
        for L in (A, 0, 1, 2): self.erase("room for the features", L, BLOBS, 0, clear)
        under = self.pick(C_MASSES, C_MASSES_PAL, C_MASSES_PAL, C_MESH)
        self.copy("features", under, 3, BLOBS, 0, clear)
        tool = self.pick("brush", "brush", "knife")
        small = self.r(44, 60) + 40 * self.loose
        self.paint("features", tool, 3, self.r(16, 34), inArea=BLOBS, areaSide=0, areaClip=int(self.chance(0.4)), size=round(small), size_by=0, width=round(self.r(0.2, 0.34), 2), perFrame=5,
                   pickup=self.pick(PHOTO, PHOTO, PALETTE), carry=self.pick(COPY, START_END), startAt=ANY, follow=round(self.r(0.75, 1), 2), around=0,
                   opacity=round(self.r(0.55, 0.85), 2), washes=0, thickness=round(self.r(0.12, 0.35), 2), jitterH=0.01, jitterS=0.05, jitterB=0.03, accentChance=0)
        self.note(f"layer 4: the features, {tool}, {round(small)} pixels")

    # the drawing over it
    def drawing(self):
        ink = self.dark if self.chance(0.7) else argb(self.vivid_hue + 180, 0.8, 0.5)
        self.paint("outline", "outline", 4, 130, inArea=ALL, speed=150, passes=self.pick(1, 2, 2, 3), wobble=round(self.r(0.2, 0.8), 2), width=round(self.r(2.6, 6.5), 1), pressure=round(self.r(0.5, 0.95), 2),
                   join=int(self.chance(0.5)), one=1, ink=ink, opacity=round(self.r(0.7, 1), 2), accentChance=0)
        more = self.pick("pencil", "flow", "line", "pencil", None)
        if more == "pencil":
            self.paint("pencil", "pencil", 4, self.r(50, 110), **self.keep({"areaClip": 0}), kind=self.pick(0, 1), map=self.pick(1, 2, 3), count=round(self.r(4, 12)), speed=30, length=round(self.r(250, 900)), passes=self.pick(1, 2, 3),
                       wobble=round(self.r(0.2, 0.7), 2), width=round(self.r(0.9, 2.2), 1), startAt=BY_MAP, startMap=self.pick(IMPORTANCE, CURVATURE), pickup=self.pick(PALETTE, PHOTO), contrast=0.8, opacity=0.8, accentChance=0)
        elif more == "flow":
            self.paint("flow", "flow", 4, self.r(50, 110), **self.keep({"areaClip": 0}), src=self.pick(1, 3, 4), smooth=round(self.r(2, 12)), count=round(self.r(3, 8)), speed=24, length=round(self.r(120, 420)),
                       width=round(self.r(1, 4), 1), steer=round(self.r(0.2, 0.7), 2), startAt=BY_MAP, startMap=self.pick(CURVATURE, IMPORTANCE), pickup=self.pick(PALETTE, MESH_PAL), opacity=0.9, accentChance=0)
        elif more == "line":
            self.paint("lines", "line", 4, self.r(40, 90), **self.keep({"areaClip": 0}), rate=round(self.r(1, 4), 1), length=round(self.r(80, 260)), width=round(self.r(0.8, 2.2), 1), wander=round(self.r(0.1, 0.6), 2),
                       broken=round(self.r(0, 0.5), 2), follow=round(self.r(0.6, 1), 2), around=self.pick(0, 1, 2), startAt=BY_MAP, startMap=self.pick(CURVATURE, IMPORTANCE), pickup=self.pick(PALETTE, PHOTO), contrast=0.9, opacity=0.8, accentChance=0)
        self.note(f"layer 5: outline{' and ' + more if more else ''}")

    # bits of the upper layers taken off again
    def torn(self):
        layer = self.pick(0, 1)
        self.paint("scratched", "scrape", layer, self.r(15, 40), inArea=ALL, kind=self.pick(0, 1), rate=round(self.r(0.3, 1.2), 2), length=round(self.r(90, 320)), width=round(self.r(10, 60)), strength=round(self.r(0.6, 1), 2),
                   startAt=BY_MAP, startMap=self.pick(LIGHT, DEPTH), follow=round(self.r(0.3, 1), 2), around=self.pick(0, 1))
        self.note(f"scraped back: layer {layer + 1}")

    def cook(self):
        self.palette(); self.bare(); self.features(); self.grey_and_vivid(); self.world()
        self.setup["areaBlobs"] = self.s.spots(self.feature_mask)
        self.wait(frames=30)
        self.ground()
        self.slabs()
        self.forms()
        if self.chance(0.35 + 0.5 * self.loose): self.gestures()
        self.texture()
        if self.chance(0.5): self.torn()
        steps = [self.grey, self.vivid]
        self.rnd.shuffle(steps)
        for s in steps: s()
        self.see()
        self.drawing()
        # whatever's strayed onto the bare part comes off
        fade = self.pick(0, 0, 0, -5)
        for L in (0, 1, 2, 3, 4, A, B):
            self.erase("bare", L, TRIS, 0, fade)
        self.wait(frames=4)
        assert self.used & PURPLE and self.used & BLUE
        return {"setup": self.setup, "stages": self.stages}


# ------------------------------------------------------------------------------------------- in Rick's style
#
# Learned from the paintings in saved/ that weren't made by the recipe above (leoTest A, E - H, emma, rick):
#   - most of the paper stays white, or a single map (depth or light) tinted lilac or blue sits behind
#   - the eyes and the lips are the photo itself, copied with a wide soft fade, on a layer of their own
#   - ONE mark system carries each picture: flow strands (rick, E, F), knife shards (H, A), impasto drops (emma)
#   - a thin drawing over it (the darkest creases, pencil edges), and a few splatter clusters of violet / indigo
#   - layers part see-through, a gap or two casting shadows, impasto lit low
# Each look below is one of those, by name.

LOOKS = {
    # palettes: anchor colours (hue, saturation, value) the 24 swatches are spread round
    "strands": [(186, 0.6, 0.5), (338, 0.55, 0.38), (44, 0.6, 0.72), (205, 0.4, 0.75), (350, 0.35, 0.8), (215, 0.7, 0.25)],
    "sparse":  [(62, 0.55, 0.45), (248, 0.60, 0.40), (268, 0.35, 0.75), (58, 0.30, 0.92), (20, 0.25, 0.80), (150, 0.15, 0.30)],
    "shards":  [(268, 0.25, 0.85), (215, 0.20, 0.55), (40, 0.15, 0.92), (350, 0.25, 0.80), (30, 0.30, 0.35), (200, 0.35, 0.75)],
}
NAVY, LILAC, PALE_LILAC = 0x285a96, 0xc3a9e9, 0xe6c9f5
SKIN_PARTS = [SKIN, NOSE, L_EYE, R_EYE, L_BROW, R_BROW, L_EAR, R_EAR, MOUTH, U_LIP, L_LIP]


def rgb(c):
    return c | 0xFF000000 if c < 0x80000000 else c
def signed(c):
    c |= 0xFF000000
    return c - (1 << 32)


class Styled(Recipe):
    def __init__(self, seed, sitter, look, maps):
        super().__init__(seed, sitter)
        self.look = look
        self.maps = os.path.join(maps, sitter.name)
        self.picks = {"areaBlobs": [], "areaTris": [], "areaObjects": [], "areaParts": []}
        self.note(f"look: {look}")

    # ---- where things are

    def landmark_box(self, group):
        path = os.path.join(self.maps, "landmarks.json")
        if not os.path.exists(path): return None
        l = json.load(open(path))
        if not l["faces"]: return None
        pts = l["faces"][0]
        idx = {i for e in l["groups"][group] for i in e}
        sx, sy = self.s.w / l["width"], self.s.h / l["height"]
        xs = [pts[i][0] * sx for i in idx]; ys = [pts[i][1] * sy for i in idx]
        return min(xs), min(ys), max(xs), max(ys)

    # the eyes and the mouth, as soft lumps a little bigger than they are
    def features_mask(self):
        s, m = self.s, np.zeros_like(self.s.background)
        for g in ("left_eye", "right_eye"):
            b = self.landmark_box(g)
            if b is None: continue
            x0, y0, x1, y1 = b; w = x1 - x0
            m |= s.lump(self.rnd, (x0 + x1) / 2, (y0 + y1) / 2, w * self.r(0.56, 0.64), w * self.r(0.3, 0.36), 0.1)
        b = self.landmark_box("lips")
        if b is not None:
            x0, y0, x1, y1 = b; w = x1 - x0
            m |= s.lump(self.rnd, (x0 + x1) / 2, (y0 + y1) / 2, w * 0.58, max(y1 - y0, w * 0.3) * 0.7, 0.1)
        return m

    # a spot inside each of the parts / objects with these numbers (one picks the whole of it)
    def spots_in(self, img, ids):
        h, w = img.shape
        out = []
        for k in ids:
            y, x = np.where(img == k)
            if not len(x): continue
            i = np.argmin((x - x.mean()) ** 2 + (y - y.mean()) ** 2)
            out += [round((x[i] + 0.5) / w, 5), round((y[i] + 0.5) / h, 5)]
        return out

    def parts_img(self):
        return np.array(Image.open(os.path.join(self.maps, "parts.png")).convert("L"))

    def objects_img(self):
        return np.array(Image.open(os.path.join(self.maps, "objects.png")).convert("RGB"))[:, :, 0]

    # picks for what comes next (all four kinds sent each time, as LOAD SETTINGS reads them)
    def pick_area(self, **kinds):
        self.picks.update(kinds)
        self.wait(dict(self.picks), 16)

    # ---- the setup

    def palette_from(self, anchors):
        cols = []
        for k in range(24):
            h, sat, v = anchors[k % len(anchors)]
            t = (k // len(anchors)) / 3
            cols.append(argb(h + self.r(-8, 8), sat * self.r(0.8, 1.15), min(1, v * (0.7 + 0.55 * t) + self.r(-0.05, 0.05))))
        self.hues = [a[0] for a in anchors]
        self.setup["paletteGen"] = {"palette": cols, "changes": [0, 1, 1] * 24, "scheme": 0, "hue": round(anchors[0][0])}
        self.setup["paletteKeepLight"] = round(self.r(0.05, 0.15) if self.look == "strands" else self.r(0.55, 0.8), 2)

    def base(self, layers):
        self.world()
        for k in [k for k in self.setup if k.startswith(("lightFrom", "lightHeight"))]: del self.setup[k]
        frm, up = self.pick(112, 135, 150), round(self.r(28, 40))
        self.setup.update({"lightFrom": frm, "lightHeight": up, "lightShine": round(self.r(0.15, 0.25), 2), "zoneExpand": 0})
        for i in range(7):
            gap, see, imp, sh, rim = layers.get(i, (0, 0, 0.5, 0.6, 0))
            self.setup.update({f"layerGap{i}": gap, f"layerSeeThrough{i}": see, f"layerImpasto{i}": imp, f"boxShadow{i}": sh, f"boxRim{i}": rim,
                               f"boxSoftness{i}": 0.4, f"layerBlend{i}": 0, f"layerOn{i}": 1,
                               f"lightFrom{i}": frm, f"lightHeight{i}": up, f"shadowColour{i}": signed(0x1a1426)})

    # as Rick does it: the face parser's eyes and lips, with a wide fade outside them - or, where it missed an
    # eye or the lips, soft lumps of the mesh round them
    def eyes_and_mouth(self, layer, fade):
        parts = self.parts_img()
        have = set(np.unique(parts).tolist())
        if {L_EYE, R_EYE} <= have and have & {U_LIP, L_LIP}:
            self.pick_area(areaParts=self.spots_in(parts, [L_EYE, R_EYE, U_LIP, L_LIP]))
            self.copy("the eyes and the mouth", C_PHOTO, layer, PARTS, 0, 50)
            self.note(f"layer {'12345AB'[layer]}: the eyes and the lips, from the photo, the face parser's shapes, fade 50")
            return
        self.pick_area(areaTris=self.s.spots(self.features_mask(), 4))
        self.copy("the eyes and the mouth", C_PHOTO, layer, TRIS, 0, fade)
        self.note(f"layer {'12345AB'[layer]}: the eyes and the mouth, from the photo, fade {fade}")

    def splatter_corners(self, layer, hue_lo, hue_hi):
        s = self.s
        spots = []
        for _ in range(self.pick(6, 7, 8)):
            edge = self.pick("l", "r", "t", "b")
            x = {"l": self.r(0.02, 0.1), "r": self.r(0.9, 0.98)}.get(edge, self.r(0.05, 0.95))
            y = {"t": self.r(0.02, 0.08), "b": self.r(0.9, 0.98)}.get(edge, self.r(0.05, 0.95))
            spots += [round(x, 4), round(y, 4)]
        self.pick_area(areaBlobs=spots)
        self.wait({"accentHue_lo": hue_lo, "accentHue_hi": hue_hi, "accentSat_lo": 45, "accentSat_hi": 85, "accentBri_lo": 25, "accentBri_hi": 80}, 4)
        self.paint("splatter", "splat", layer, self.r(70, 100), inArea=BLOBS, areaSide=0, areaClip=0, kSplat=1, kDots=0, kDashes=0, kTris=0,
                   rate=0.35, drops=round(self.r(30, 45)), size=round(self.r(60, 85)), big=0.5, scatter=round(self.r(40, 70)), trails=0.3, vary=0.12,
                   drip=round(self.r(0.15, 0.4), 2), dripLength=180, pickup=RANDOM, carry=ONE, elsewhere=0, startAt=ANY, opacity=0.85,
                   thickness=0.5, contrast=0, accentChance=1)
        self.note(f"layer {'12345AB'[layer]}: splatter clusters at the edges, hues {hue_lo} - {hue_hi}")

    def creases(self, layer, width, lift, accent=0):
        self.paint("the drawing", "line", layer, self.r(70, 110), inArea=ALL, kind=1, rate=round(self.r(2.5, 5), 1), length=round(self.r(250, 400)),
                   width=width, darkest=round(self.r(3, 5), 1), lift=lift, startAt=ANY, pickup=PHOTO, contrast=0, opacity=0.9,
                   thickness=0.03, accentChance=accent, jitterH=0.01, jitterS=0.05, jitterB=0.05)
        self.note(f"layer {'12345AB'[layer]}: the darkest creases drawn, width {width}, lift {lift}")

    # ---- the looks

    # rick A / B: a blue depth map round a white head, colour strands over the head, a sponge patch, the eyes and mouth
    def strands(self):
        self.base({1: (0, 0.35, 0.6, 0.6, 0), 2: (7, 0, 0.55, 0.36, 0.35), 0: (0, 0, 0.5, 0.6, 0)})
        self.wait(frames=30)
        self.copy("ground", C_DEPTH, B, ALL, 0, 0, signed(NAVY))
        parts = self.parts_img()
        head = SKIN_PARTS + [HAIR, NECK]
        self.pick_area(areaParts=self.spots_in(parts, head))
        self.erase("a white head", B, PARTS, 0, round(self.r(12, 24)))
        self.note("layer B: the depth map in navy, the head left white")
        # a sponge patch: a lump of the mesh on the brow or a cheek
        x0, y0, x1, y1 = self.s.box(SKIN)
        cx, cy = self.pick((0.35, 0.22), (0.62, 0.2), (0.25, 0.62), (0.72, 0.6))
        patch = self.s.lump(self.rnd, x0 + cx * (x1 - x0), y0 + cy * (y1 - y0), (x1 - x0) * self.r(0.16, 0.24), (y1 - y0) * self.r(0.12, 0.18), 0.45)
        self.pick_area(areaTris=self.s.spots(patch & ~self.features_mask(), 4))
        self.paint("sponge", "sponge", 1, self.r(70, 100), inArea=TRIS, areaSide=0, areaClip=1, rate=3, sizeRange_lo=50, sizeRange_hi=110, sizeEachDip=1,
                   pores=3, open=0.3, pickup=PALETTE, startAt=ANY, opacity=0.9, thickness=0.45, accentChance=0)
        self.note("layer 2: sponge on a patch of the face")
        # slivers of colour along the edges: the curvature map's highest levels, in chunks of the palette
        self.wait({"zoneMapA": 1, "zoneALevels_lo": 17, "zoneALevels_hi": 23, "zoneAClear": 0, "zoneMapB": 3, "zoneBLevels_lo": 0, "zoneBLevels_hi": 23, "zoneBClear": 1}, 6)
        self.paint("edges", "brush", 0, self.r(40, 60), inArea=ZONE, areaSide=0, areaClip=1, size=70, size_by=0, width=0.3, perFrame=8, pickup=PALETTE,
                   carry=CHUNK, startAt=ANY, follow=0.9, around=0, opacity=1, washes=0, thickness=0.5, jitterH=0.02, jitterS=0.1, jitterB=0.08, accentChance=0)
        self.note("layer 1: brush chunks of the palette along the edges")
        # the strands
        self.pick_area(areaParts=self.spots_in(parts, head + [CLOTHES]))
        self.paint("strands", "flow", 2, self.r(460, 560), inArea=PARTS, areaSide=0, areaClip=0, src=0, smooth=2, steer=0.33, count=40, speed=30,
                   length=round(self.r(450, 620)), width=round(self.r(1.3, 1.7), 2), pressure=0.5, along=1, every=round(self.r(50, 110)), blendOver=1,
                   pickup=PALETTE, startAt=ANY, opacity=0.95, thickness=0.25, accentChance=0, contrast=0)
        self.note("layer 3: flow strands over the head, in the palette, a gap and lit edges")
        self.eyes_and_mouth(3, round(self.r(22, 32)))
        self.used |= {"flow", "brush", "sponge"}

    # leo G: white paper, hair as strands on B, the eyes and mouth on A, a drawing, violet splatter at the edges
    def sparse(self):
        self.base({})
        self.wait(frames=30)
        parts = self.parts_img()
        self.pick_area(areaParts=self.spots_in(parts, [HAIR]))
        self.paint("hair", "flow", B, self.r(320, 400), inArea=PARTS, areaSide=0, areaClip=0, src=0, smooth=2, steer=0.4, count=40, speed=30,
                   length=round(self.r(420, 520)), width=round(self.r(2.2, 3.2), 2), pressure=0.5, along=1, every=round(self.r(80, 200)), blendOver=1,
                   pickup=PALETTE, startAt=ANY, opacity=0.9, thickness=0.2, accentChance=0, contrast=0)
        self.note("layer B: the hair as strands")
        self.eyes_and_mouth(A, round(self.r(40, 50)))
        self.creases(0, round(self.r(2.2, 3.2), 1), round(self.r(0.45, 0.7), 2))
        self.paint("edges", "pencil", 1, self.r(40, 60), inArea=ALL, kind=0, map=self.pick(2, 3), count=6, speed=24, length=round(self.r(400, 700)), passes=1,
                   wobble=0.35, width=1.3, startAt=BY_MAP, startMap=IMPORTANCE, pickup=PHOTO, contrast=0.55, opacity=0.8, accentChance=0)
        self.note("layer 2: pencil along the edges")
        self.splatter_corners(4, 235, 275)

    # leo H: lilac light map in the sky, knife shards of the photo with a shadow, the faces from the photo, a drawing
    def shards(self):
        self.base({0: (17, 0.06, 0.5, 0.63, 0), B: (0, 0.5, 0.5, 0.7, 0), 4: (0, 0.1, 0.6, 0.6, 0)})
        self.wait(frames=30)
        obj = self.objects_img()
        sizes = {int(k): (obj == k).mean() for k in np.unique(obj)}
        sky = max(sizes, key=lambda k: sizes[k] if (np.where(obj == k)[0].mean() < 0.4 * obj.shape[0]) else 0)
        ground = max(sizes, key=lambda k: sizes[k] if (np.where(obj == k)[0].mean() > 0.7 * obj.shape[0]) else 0)
        self.pick_area(areaObjects=self.spots_in(obj, [sky]))
        self.copy("sky", C_LIGHT, B, OBJECTS, 0, -10, signed(LILAC))
        self.note("layer B: the light map in lilac, half see-through, in the sky - the clouds stay white")
        things = [k for k, v in sizes.items() if k not in (0, sky, ground) and v > 0.002]
        self.pick_area(areaObjects=self.spots_in(obj, things))
        self.paint("shards", "knife", 0, self.r(110, 150), inArea=OBJECTS, areaSide=0, areaClip=1, size=round(self.r(90, 140)), size_by=0, width=0.43, perFrame=3,
                   pickup=PHOTO, carry=COPY, startAt=ANY, follow=0.55, around=0, opacity=0.99, washes=0, thickness=0.64, jitterH=0.01, jitterS=0.05, jitterB=0.05, accentChance=0)
        self.note(f"layer 1: knife shards of the photo over {len(things)} things, floating")
        # the rider and the horse's head, from the photo
        s = self.s
        m = s.lump(self.rnd, 0.565 * s.w, 0.645 * s.h, 0.036 * s.w, 0.07 * s.h, 0.1) | s.lump(self.rnd, 0.5 * s.w, 0.665 * s.h, 0.025 * s.w, 0.045 * s.h, 0.1)
        self.pick_area(areaTris=s.spots(m, 4))
        self.copy("the rider", C_PHOTO, 3, TRIS, 0, 20)
        self.note("layer 4: the boy and the horse's head, from the photo")
        self.creases(4, 2.2, round(self.r(0.4, 0.6), 2), accent=0.28)
        self.used |= {"knife", "line"}

    def cook(self):
        self.palette_from(LOOKS[self.look])
        getattr(self, self.look)()
        self.wait(frames=4)
        return {"setup": self.setup, "stages": self.stages}


def check_styled(recipe, folder):
    s, name = recipe.s, os.path.basename(folder)
    solid = np.zeros((s.h, s.w))
    layers = []
    for n in ("1", "2", "3", "4", "5", "A", "B"):
        a = np.array(Image.open(os.path.join(folder, f"{name}-layer{n}.png")).convert("RGBA"))[:, :, 3]
        layers.append(f"{n} {100 * (a > 40).mean():.0f}%")
        solid = np.maximum(solid, a)
    img = np.array(Image.open(os.path.join(folder, name + ".png")).convert("RGB")).astype(int)
    white = (img.min(2) > 235).mean()
    return ["layers covered:  " + ",  ".join(layers), f"near-white paper:  {100 * white:.0f}%"]


# ------------------------------------------------------------------------------------------- running and checking

def run(script, sketch):
    folder = tempfile.mkdtemp(prefix="portrait-")
    path = os.path.join(folder, "script.json")
    json.dump(script, open(path, "w"))
    saved = os.path.join(sketch, "saved")
    before = set(os.listdir(saved)) if os.path.isdir(saved) else set()
    p = subprocess.run([PROCESSING, "cli", "--sketch=" + sketch, "--output=" + os.path.join(folder, "build"), "--force", "--run"],
                       env={**os.environ, "PAINTER_SCRIPT": path}, capture_output=True, text=True, timeout=900)
    new = sorted(set(os.listdir(saved)) - before) if os.path.isdir(saved) else []
    if not new:
        print(p.stdout[-3000:], p.stderr[-3000:])
        return None
    return os.path.join(saved, new[-1])


def chroma(rgb):
    rgb = rgb.astype(float)
    return rgb.max(2) - rgb.min(2)


# how the rules came out, in words
def check(recipe, folder):
    s, name = recipe.s, os.path.basename(folder)
    solid = np.zeros((s.h, s.w))
    layers = []
    for n in ("1", "2", "3", "4", "5", "A", "B"):
        a = np.array(Image.open(os.path.join(folder, f"{name}-layer{n}.png")).convert("RGBA"))[:, :, 3]
        layers.append(f"{n} {100 * (a > 40).mean():.0f}%")
        solid = np.maximum(solid, a)
    img = np.array(Image.open(os.path.join(folder, name + ".png")).convert("RGB"))
    bare = (solid < 20) & s.background
    c = chroma(img)
    lines = ["layers covered:  " + ",  ".join(layers),
             f"background left bare:  {100 * bare.sum() / s.background.sum():.0f}%",
             f"colour (0 - 255):  grey part {np.median(c[recipe.grey_mask & ~recipe.feature_mask]):.0f},  vivid part {np.percentile(c[recipe.vivid_mask], 75):.0f},  whole picture {np.median(c):.0f}",
             "tools:  " + ", ".join(t for t in TOOLS if t in recipe.used)]
    return lines


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-n", type=int, default=3)
    ap.add_argument("--seed", type=int)
    ap.add_argument("--face", default="leoTest")
    ap.add_argument("--sketch", default=os.path.dirname(HERE))
    ap.add_argument("--look", choices=sorted(LOOKS), help="paint in Rick's style, in this look")
    a = ap.parse_args()
    sketch = os.path.abspath(a.sketch)
    maps = os.path.join(os.path.dirname(sketch), "maps")
    sitter = Sitter(maps, a.face)
    first = a.seed if a.seed is not None else random.randrange(100000)
    for k in range(a.n):
        seed = first + k * 7919 if k else first
        t0 = time.time()
        recipe = Styled(seed, sitter, a.look, maps) if a.look else Recipe(seed, sitter)
        script = recipe.cook()
        print(f"\nportrait {k + 1} of {a.n}, seed {seed}")
        for n in recipe.notes: print("   " + n)
        folder = run(script, sketch)
        if folder is None:
            print("   it didn't paint")
            continue
        report = check_styled(recipe, folder) if a.look else check(recipe, folder)
        for l in report: print("   " + l)
        with open(os.path.join(folder, os.path.basename(folder) + "-recipe.txt"), "w") as f:
            f.write(f"seed {seed}\n\n" + "\n".join(recipe.notes) + "\n\n" + "\n".join(report) + "\n")
        print(f"   {folder}   ({time.time() - t0:.0f} seconds)")


if __name__ == "__main__":
    main()
