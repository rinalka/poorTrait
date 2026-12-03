"""A portrait in the manner of Van Gogh's 1889 self-portrait, painted by painter2DA.

    python vangogh.py --face jdb1A              make maps/jdb1A-VG, then paint it
    python vangogh.py --face jdb1A --prep-only  only make the maps (look at maps/jdb1A-VG/*.png)
    python vangogh.py --face nm1A               another sitter (each needs an entry in SITTERS)

The painter's brush walks along the direction field it builds from normal.png, and picks its paint up from
photo.png. So nothing in the painter changes: a new map folder, <face>-VG, gets
  - normal.png: not the surface's slope but a designed flow - swirls in the background that bend round the
    figure, strands down the beard and hair, the face and hat stroked round their form, the shirt along its edges
  - photo.png: the photo recoloured to his palette (turquoise and cerulean ground, ochre and green flesh,
    blue clothes) and streaked along that flow, so each stroke picks up two or three colours side by side
  - the other maps copied as they are
and then a script (the Auto tab) paints it in passes, big strokes to small, with a Prussian blue outline last.

Needs numpy, Pillow and OpenCV (the map maker's .venv has them).
"""
import argparse, json, math, os, shutil, sys
import numpy as np
import cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import portrait as P


# ------------------------------------------------------------------------------------------- regions

# Each sitter's regions: which objects (objects.png) and parts (parts.png) make up each one. The map maker
# numbers objects differently for every photo, so a new sitter needs an entry here (look at
# objects_preview.png and parts_preview.png). "face_obj_above" / "arms_obj_below": an object that's face
# above 55% of the way down and arms below it. "thing": something held (painted in THING's colours, round
# its form); "plant": a patch of the background painted green, its strands fanning up from the pot.
FACE_PARTS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 17]
SITTERS = {
    "jdb1A": dict(beard_obj=[15], hair_parts=[13], hair_obj=[31], hat_parts=[14], hat_obj=[10, 21], glasses_obj=[8],
                  shirt_obj=[2], shirt_parts=[18], arms_obj=[13, 19, 39], arms_obj_below=[1], face_obj_above=[1],
                  hair="BEARD", shirt="SHIRT"),
    "nm1A": dict(hair_parts=[13], hair_obj=[4], face_obj=[6], shirt_obj=[2, 1, 13], shirt_parts=[18],
                 arms_obj=[8], thing_obj=[7, 11], plant_obj=[5, 12], hair="BLONDE", shirt="COAT", skin_contrast=1.1,
                 skin="SKIN_WARM"),
}
REGIONS = ("beard", "hair", "hat", "glasses", "shirt", "face", "arms", "thing")


def regions(src, cfg):
    """Masks at the photo's size: the regions above, the plant, eyes, brows, lips, mouth, figure, background."""
    photo = np.array(Image.open(os.path.join(src, "photo.png")).convert("RGB"))
    H, W = photo.shape[:2]
    up = lambda a: cv2.resize(a.astype(np.uint8), (W, H), interpolation=cv2.INTER_NEAREST)
    parts = np.array(Image.open(os.path.join(src, "parts.png")).convert("L"))
    obj = np.array(Image.open(os.path.join(src, "objects.png")).convert("L"))
    h = parts.shape[0]
    yy = np.mgrid[0:parts.shape[0], 0:parts.shape[1]][0]
    get = lambda n, kind: np.isin(obj if kind == "obj" else parts, cfg.get(f"{n}_{kind}", []))

    r = {n: get(n, "obj") | get(n, "parts") for n in REGIONS + ("plant",)}
    r["face"] |= np.isin(parts, FACE_PARTS)
    r["face"] |= get("face", "obj_above") & (yy <= 0.55 * h)
    r["arms"] |= get("arms", "obj_below") & (yy > 0.55 * h)
    # who wins where they overlap: the first named keeps it
    taken = np.zeros_like(r["face"])
    for n in ("thing", "beard", "glasses", "shirt", "arms", "face", "hat", "hair"):
        r[n] &= ~taken
        taken |= r[n]
    r["eyes"] = np.isin(parts, [4, 5])
    r["brows"] = np.isin(parts, [6, 7])
    r["lips"] = np.isin(parts, [11, 12])
    r["mouth"] = np.isin(parts, [10, 11, 12])
    r["lip_a"] = parts == 11
    r["lip_b"] = parts == 12
    m = {k: up(v) > 0 for k, v in r.items()}
    figure = np.zeros((H, W), bool)
    for n in REGIONS:
        figure |= m[n]
    figure = cv2.morphologyEx(figure.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8)) > 0
    m["figure"] = figure
    m["background"] = ~figure
    m["plant"] &= ~figure
    return photo, m


# ------------------------------------------------------------------------------------------- the flow

def unit(dx, dy):
    l = np.hypot(dx, dy) + 1e-9
    return dx / l, dy / l


def doubled(dx, dy, w=1.0):
    """A direction with no front or back, as (cos 2a, sin 2a) - so directions can be averaged."""
    dx, dy = unit(dx, dy)
    a = 2 * np.arctan2(dy, dx)
    return np.cos(a) * w, np.sin(a) * w


def flow(m, normal, rnd, H, W):
    """The direction strokes go at every pixel of the photo, as unit (dx, dy)."""
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    fig = m["figure"].astype(np.uint8)
    dist_out = cv2.distanceTransform(1 - fig, cv2.DIST_L2, 5)          # how far outside the figure
    dist_in = cv2.distanceTransform(fig, cv2.DIST_L2, 5)               # how far inside it

    # the background: a stream function of swirls, plus the figure's distance so it bends round it.
    # Strokes go along its contour lines (at right angles to its slope)
    psi = np.zeros((H, W), np.float32)
    phi = np.zeros((H, W), np.float32)            # the swirls without their turn: its slope winds them in or out
    s = W / 1000
    centres = []
    tries = 0
    while len(centres) < 10 and tries < 4000:
        tries += 1
        cx, cy = rnd.uniform(0, W), rnd.uniform(0, H)
        if dist_out[int(cy), int(cx)] < 70 * s: continue
        if m["plant"][int(cy), int(cx)]: continue                     # no swirl's eye on the plant
        if any(math.hypot(cx - a, cy - b) < 290 * s for a, b, _ in centres): continue
        centres.append((cx, cy, rnd.uniform(75, 125) * s))
    for cx, cy, r in centres:
        sign = rnd.choice((-1, 1))
        g = r * 1.6 * np.exp(-((xx - cx) ** 2 + (yy - cy) ** 2) / (2 * r * r))
        psi += sign * g
        phi += rnd.choice((-1, 1)) * g
    # a long wave running up the picture, so between the swirls it flows rather than stands
    psi += 22 * s * np.sin(xx / (170 * s) + 0.6 * np.sin(yy / (230 * s))) + 0.12 * yy
    # round the figure: contours of the distance from it, strong close in, fading out
    halo = np.exp(-dist_out / (90 * s))
    psi = psi * (1 - 0.85 * halo) + dist_out * 0.9 * halo
    psi = cv2.GaussianBlur(psi, (0, 0), 3 * s)
    phi = cv2.GaussianBlur(phi * (1 - halo), (0, 0), 3 * s)
    gy, gx = np.gradient(psi)
    py_, px_ = np.gradient(phi)
    bg = doubled(-gy + 0.5 * px_, gx + 0.5 * py_)

    # the face and hat: round their form - the real normals turned a quarter
    nx = (normal[:, :, 0] / 255.0 * 2 - 1)
    ny = -(normal[:, :, 1] / 255.0 * 2 - 1)
    nx = cv2.GaussianBlur(nx, (0, 0), 6 * s)
    ny = cv2.GaussianBlur(ny, (0, 0), 6 * s)
    form = doubled(-ny, nx)
    tilt = np.clip(np.hypot(nx, ny) / 0.25, 0, 1)            # how clearly the surface turns away here
    down = doubled(0.35 * np.sin(xx / (60 * s)), np.ones_like(xx))
    form = (form[0] * tilt + down[0] * (1 - tilt), form[1] * tilt + down[1] * (1 - tilt))

    # beard and hair: strands falling away from a point above the mouth / the crown
    def radial(mask, ox, oy):
        return doubled(xx - ox, yy - oy)
    by, bx = np.where(m["beard"])
    mouth_x, mouth_y = (bx.mean(), by.min()) if len(bx) else (W / 2, H / 3)
    beard = radial(m["beard"], mouth_x, mouth_y - 60 * s)
    hy_, hx_ = np.where(m["hat"])
    ry, rx = np.where(m["hair"])
    if len(hx_): crown = (hx_.mean(), hy_.mean())
    elif len(rx): crown = (rx.mean(), ry.min() - 0.6 * (ry.max() - ry.min()))
    else: crown = (W / 2, H / 5)
    hair = radial(m["hair"], *crown)

    # shirt and arms: along their edges, the middles drifting down in long curves
    din = cv2.GaussianBlur(dist_in, (0, 0), 8 * s)
    gy, gx = np.gradient(din)
    edge = doubled(-gy, gx)
    drift = doubled(np.sin(xx / (120 * s)) * 0.5, np.ones_like(xx))
    near = np.clip(1 - dist_in / (60 * s), 0, 1)
    shirt = (edge[0] * near + drift[0] * (1 - near) * 0.6, edge[1] * near + drift[1] * (1 - near) * 0.6)

    # the plant: a bush, its strands fanning up and out from the pot
    py2, px2 = np.where(m["plant"])
    plant = radial(m["plant"], px2.mean(), py2.max()) if len(px2) else bg

    c2 = np.zeros((H, W), np.float32)
    s2 = np.zeros((H, W), np.float32)
    for f, mask in ((bg, m["background"]), (form, m["face"] | m["hat"] | m["glasses"] | m["thing"]), (beard, m["beard"]),
                    (hair, m["hair"]), (shirt, m["shirt"] | m["arms"]), (plant, m["plant"])):
        c2[mask] = f[0][mask]
        s2[mask] = f[1][mask]
    # soften where two regions meet
    c2 = cv2.GaussianBlur(c2, (0, 0), 4 * s)
    s2 = cv2.GaussianBlur(s2, (0, 0), 4 * s)
    a = np.arctan2(s2, c2) / 2
    return np.cos(a), np.sin(a), psi


def lic(dx, dy, noise, steps=14, step=2.0):
    """Line integral convolution: the noise smeared along the flow - streaks that run with the strokes."""
    H, W = noise.shape
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    acc = noise.copy()
    n = 1
    for way in (1, -1):
        px, py = xx.copy(), yy.copy()
        hx, hy = dx * way, dy * way
        for _ in range(steps):
            ix = np.clip(px.astype(int), 0, W - 1)
            iy = np.clip(py.astype(int), 0, H - 1)
            tx, ty = dx[iy, ix], dy[iy, ix]
            flip = tx * hx + ty * hy < 0
            tx = np.where(flip, -tx, tx)
            ty = np.where(flip, -ty, ty)
            hx, hy = tx, ty
            px += tx * step
            py += ty * step
            acc += cv2.remap(noise, px, py, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
            n += 1
    return acc / n


# ------------------------------------------------------------------------------------------- the palette

def ramp(t, stops):
    """t (0 - 1) through a list of (position, (r, g, b))."""
    t = np.clip(t, 0, 1)
    pos = np.array([p for p, _ in stops])
    out = np.zeros(t.shape + (3,), np.float32)
    for c in range(3):
        out[..., c] = np.interp(t, pos, [col[c] for _, col in stops])
    return out


def stretch(L, mask, lo=3, hi=97):
    a, b = np.percentile(L[mask], [lo, hi]) if mask.any() else (0, 1)
    return np.clip((L - a) / max(b - a, 1e-3), 0, 1)


GROUND = [(0.00, (62, 112, 182)), (0.22, (96, 158, 212)), (0.42, (138, 196, 214)), (0.58, (172, 216, 222)),
          (0.72, (122, 186, 190)), (0.86, (204, 228, 230)), (1.00, (88, 140, 200))]
SKIN = [(0.00, (78, 98, 62)), (0.25, (138, 140, 72)), (0.50, (204, 160, 86)), (0.72, (226, 186, 118)),
        (0.88, (240, 214, 150)), (1.00, (248, 232, 184))]
BEARD = [(0.00, (70, 82, 128)), (0.30, (150, 150, 150)), (0.60, (214, 200, 170)), (0.85, (240, 232, 206)),
         (1.00, (250, 246, 230))]
HAT = [(0.00, (60, 70, 50)), (0.35, (128, 104, 50)), (0.65, (196, 140, 58)), (1.00, (236, 200, 120))]
SHIRT = [(0.00, (28, 46, 112)), (0.28, (60, 98, 164)), (0.55, (104, 156, 190)), (0.80, (150, 196, 196)),
         (1.00, (206, 228, 218))]
BLONDE = [(0.00, (92, 84, 44)), (0.30, (166, 128, 52)), (0.60, (220, 176, 86)), (0.85, (240, 214, 140)),
          (1.00, (248, 236, 192))]
COAT = [(0.00, (18, 30, 70)), (0.30, (32, 60, 104)), (0.60, (52, 98, 124)), (0.85, (90, 140, 142)),
        (1.00, (150, 188, 178))]
THING = [(0.00, (118, 62, 24)), (0.35, (204, 128, 40)), (0.70, (240, 186, 70)), (1.00, (252, 240, 196))]
PLANT = [(0.00, (26, 58, 52)), (0.40, (56, 108, 72)), (0.75, (108, 158, 82)), (1.00, (172, 198, 112))]
SKIN_WARM = [(0.00, (120, 96, 66)), (0.25, (176, 138, 82)), (0.50, (218, 166, 104)), (0.72, (234, 190, 136)),
             (0.88, (244, 214, 168)), (1.00, (250, 234, 200))]
PRUSSIAN = (24, 40, 96)
RAMPS = dict(SKIN=SKIN, SKIN_WARM=SKIN_WARM, BEARD=BEARD, BLONDE=BLONDE, SHIRT=SHIRT, COAT=COAT)


def recolour(photo, m, dx, dy, psi, rnd, cfg):
    H, W = m["figure"].shape
    L = cv2.cvtColor(photo, cv2.COLOR_RGB2GRAY).astype(np.float32) / 255
    L = cv2.GaussianBlur(L, (0, 0), 1.5)
    gen = np.random.default_rng(rnd.randrange(1 << 30))
    # streaks: coarse noise smeared along the flow (so neighbouring strokes differ) and fine (so one stroke does)
    cell = max(10, round(10 * W / 1000))
    coarse = cv2.resize(gen.random((H // cell, W // cell)).astype(np.float32), (W, H), interpolation=cv2.INTER_NEAREST)
    fine = gen.random((H, W)).astype(np.float32)
    streak = lic(dx, dy, 0.6 * coarse + 0.4 * fine, steps=16, step=2.5 * W / 1000)
    streak = (streak - streak.mean()) / (streak.std() + 1e-6)

    out = np.zeros((H, W, 3), np.float32)
    # the ground: bands along the swirls, broken by the streaks
    t = (psi / (26 * W / 1000) + 0.55 * streak) % 1.0
    out[m["background"]] = ramp(t, GROUND)[m["background"]]
    if m["plant"].any():
        out[m["plant"]] = ramp((0.6 * t + 0.5 * stretch(L, m["plant"])) % 1.0, PLANT)[m["plant"]]

    def paint(mask, stops, accents, contrast=1.0, wiggle=0.12):
        if not mask.any(): return
        t = stretch(L, mask) ** contrast + wiggle * streak
        c = ramp(t, stops)
        # accents: where the streaks peak, a stroke of another colour
        for col, share in accents:
            cut = np.percentile(streak[mask], 100 * (1 - share))
            hit = mask & (streak > cut) if share > 0 else None
            if hit is not None:
                c[hit] = 0.35 * c[hit] + 0.65 * np.array(col, np.float32)
            streak[:] = np.roll(streak, 37, axis=1)       # the next accent somewhere else
        out[mask] = c[mask]

    skin = RAMPS[cfg.get("skin", "SKIN")]
    paint(m["face"], skin, [((140, 168, 84), 0.16), ((226, 124, 78), 0.12), ((112, 150, 170), 0.07), ((246, 226, 150), 0.08)], cfg.get("skin_contrast", 1.45), 0.09)
    paint(m["arms"], skin, [((214, 120, 80), 0.12), ((150, 172, 92), 0.08)], 0.9)
    paint(m["beard"], BEARD, [((214, 118, 52), 0.14), ((228, 186, 92), 0.10), ((110, 150, 190), 0.08)], 1.1, 0.16)
    paint(m["hair"], RAMPS[cfg.get("hair", "BEARD")], [((206, 106, 46), 0.18), ((228, 186, 92), 0.12), ((150, 160, 84), 0.08)], 1.0, 0.16)
    paint(m["hat"], HAT, [((150, 160, 90), 0.10), ((214, 120, 52), 0.10)], 1.0)
    paint(m["thing"], THING, [((250, 246, 226), 0.10), ((214, 104, 40), 0.10)], 1.0, 0.1)
    paint(m["shirt"], RAMPS[cfg.get("shirt", "SHIRT")], [((130, 130, 196), 0.10), ((120, 184, 150), 0.10), ((214, 226, 220), 0.06)], 1.0, 0.1)
    out[m["glasses"]] = np.array((34, 52, 104), np.float32) + 30 * streak[m["glasses"], None].clip(-1, 1)
    # the eyes: a pale white, a green-blue iris in its darker half, a Prussian pupil and upper lid
    eye = cv2.dilate(m["eyes"].astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    if eye.any():
        le = L[eye]
        out[eye] = (214, 222, 198)
        iris = eye & (L < np.percentile(le, 50))
        out[iris] = (64, 138, 150)
        out[eye & (L < np.percentile(le, 14))] = PRUSSIAN
        lid = (cv2.dilate(eye.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0) & ~eye
        above = np.roll(eye, 4, axis=0)
        out[lid & above] = PRUSSIAN
    out[m["brows"]] = 0.4 * out[m["brows"]] + 0.6 * np.array((168, 116, 62), np.float32)
    out[m["lips"]] = 0.5 * out[m["lips"]] + 0.5 * np.array((200, 104, 92), np.float32)
    inside = m["mouth"] & ~m["lips"]
    out[inside] = (96, 46, 56)
    # where the lips meet: a dark line, so a closed smile shows
    k = np.ones((max(3, round(W / 300)),) * 2, np.uint8)
    seam = (cv2.dilate(m["lip_a"].astype(np.uint8), k) > 0) & (cv2.dilate(m["lip_b"].astype(np.uint8), k) > 0)
    out[seam] = 0.25 * out[seam] + 0.75 * np.array((92, 40, 52), np.float32)

    # Prussian blue along the edges between the big shapes - for strokes there to pick up
    lab = np.zeros((H, W), np.uint8)
    for i, n in enumerate(("background",) + REGIONS, 1):
        lab[m[n]] = i
    e = (cv2.Canny(lab * 30, 1, 1) > 0).astype(np.uint8)
    e = cv2.dilate(e, np.ones((3, 3), np.uint8)) > 0
    out[e] = 0.3 * out[e] + 0.7 * np.array(PRUSSIAN, np.float32)
    # and the darkest creases of the face (eyes, nostrils, mouth) in it too
    dark = (L < np.percentile(L[m["face"]], 6)) & (m["face"] | m["beard"]) if m["face"].any() else np.zeros_like(e)
    out[dark] = 0.4 * out[dark] + 0.6 * np.array(PRUSSIAN, np.float32)
    return np.clip(out, 0, 255).astype(np.uint8)


def prep(maps, face, seed, cfg):
    import random
    rnd = random.Random(seed)
    src, dst = os.path.join(maps, face), os.path.join(maps, face + "-VG")
    os.makedirs(dst, exist_ok=True)
    for f in os.listdir(src):
        if f not in ("photo.png", "normal.png") and os.path.isfile(os.path.join(src, f)):
            shutil.copy2(os.path.join(src, f), dst)
    photo, m = regions(src, cfg)
    H, W = photo.shape[:2]
    nimg = np.array(Image.open(os.path.join(src, "normal.png")).convert("RGB")).astype(np.float32)
    normal = cv2.resize(nimg, (W, H), interpolation=cv2.INTER_LINEAR)
    dx, dy, psi = flow(m, normal, rnd, H, W)
    # the field as a normal map, at the normal map's size: a tilt of 0.5 (full strength) in the direction
    nh, nw = nimg.shape[:2]
    sdx = cv2.resize(dx.astype(np.float32), (nw, nh), interpolation=cv2.INTER_AREA)
    sdy = cv2.resize(dy.astype(np.float32), (nw, nh), interpolation=cv2.INTER_AREA)
    sdx, sdy = unit(sdx, sdy)
    n = np.zeros((nh, nw, 3), np.uint8)
    n[..., 0] = np.clip((1 + 0.5 * sdx) / 2 * 255, 0, 255)
    n[..., 1] = np.clip((1 - 0.5 * sdy) / 2 * 255, 0, 255)
    n[..., 2] = 200
    Image.fromarray(n).save(os.path.join(dst, "normal.png"))
    Image.fromarray(recolour(photo, m, dx, dy, psi, rnd, cfg)).save(os.path.join(dst, "photo.png"))
    # the drawing, for LINES' darkest creases (which read the light map): white, with dark lines along the
    # edges of the big shapes and through the face's darkest creases
    L = cv2.GaussianBlur(cv2.cvtColor(photo, cv2.COLOR_RGB2GRAY), (0, 0), 2)
    lab = np.zeros((H, W), np.uint8)
    for i, n in enumerate(("background", "face", "hat", "shirt", "arms", "glasses", "thing"), 1):
        lab[m[n]] = i * 30
    lab[m["beard"] | m["hair"]] = 2 * 30
    lines = cv2.Canny(lab, 1, 1) > 0
    fm = m["face"]
    if fm.any():
        lines |= (L < np.percentile(L[fm], 5)) & cv2.erode(fm.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
    sc = max(1, round(W / 1000))
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5 * sc, 5 * sc))
    band = cv2.dilate(lines.astype(np.uint8), k)
    light = 1 - cv2.GaussianBlur(band.astype(np.float32), (0, 0), 2.5 * W / 1000)
    light = light / light.max()
    Image.fromarray((light * 255).astype(np.uint8)).save(os.path.join(dst, "light_shaded.png"))
    darkest = round(100 * (light < 0.5).mean() * 0.7, 2)
    # a look at the field
    view = np.full((H, W, 3), 255, np.uint8)
    for y in range(8, H, 16):
        for x in range(8, W, 16):
            ex, ey = dx[y, x] * 7, dy[y, x] * 7
            cv2.line(view, (int(x - ex), int(y - ey)), (int(x + ex), int(y + ey)), (40, 60, 120), 1, cv2.LINE_AA)
    Image.fromarray(view).save(os.path.join(dst, "field_preview.png"))
    return face + "-VG", darkest


# ------------------------------------------------------------------------------------------- the painting

class VG(P.Recipe):
    """Big strokes to small, all along the flow, each carrying two colours side by side; then the outline."""

    def __init__(self, seed, sitter, base, maps, darkest, cfg):
        super().__init__(seed, sitter)
        self.cfg = cfg
        self.sc = sitter.w / 1000                 # strokes sized for a photo 1000 wide
        self.maps, self.darkest = os.path.join(maps, sitter.name), darkest
        self.setup = dict(base)
        self.setup.update({"face": sitter.name, "smoothing": 0, "pace": 1, "lightShine": 0.12, "lightHeight": 45, "lightMatte": 0.75,
                           "recolourOn": 0})
        for i in range(7):
            self.setup.update({f"layerImpasto{i}": 0.3, f"boxShadow{i}": 0.25, f"boxRim{i}": 0, f"layerGap{i}": 0,
                               f"layerSeeThrough{i}": 0, f"layerBlend{i}": 0, f"layerOn{i}": 1, f"lightHeight{i}": 45,
                               f"shadowColour{i}": P.signed(0x182860)})

    def strokes(self, name, layer, frames, size, width, per, **more):
        s = dict(inArea=P.ALL, areaClip=1, size=size, width=width, perFrame=per, follow=1.0, follow_by=0, curving=1.0,
                 carry=P.TWO, pickup=P.PHOTO, startAt=P.ANY, opacity=1.0, opacity_by=0, washes=0, thickness=0.22,
                 taper=0.55, ragged=0.25, around=1, size_by=0, accentChance=0, jitterH=0.015, jitterS=0.05, jitterB=0.05,
                 autoOn=0, mix=0.5, blend=0)
        s.update(more)
        s["size"] = round(size * self.sc, 1)
        s["perFrame"] = min(400, round(per * self.sc * self.sc))
        self.paint(name, "brush", layer, frames, **s)

    # IN AREA objects / parts: a spot inside each of these objects (objects.png) or parts (parts.png)
    def area(self, objects=(), parts=()):
        def spots(f, ids):
            img = np.array(Image.open(os.path.join(self.maps, f)).convert("L"))
            h, w = img.shape
            out = []
            for k in ids:
                y, x = np.where(img == k)
                if not len(x): continue
                i = np.argmin((x - x.mean()) ** 2 + (y - y.mean()) ** 2)
                out += [round((x[i] + 0.5) / w, 5), round((y[i] + 0.5) / h, 5)]
            return out
        self.wait({"areaBlobs": [], "areaTris": [], "areaParts": spots("parts.png", parts),
                   "areaObjects": spots("objects.png", objects)}, 16)

    def cook(self):
        self.setup.update({"accentHue_lo": 222, "accentHue_hi": 234, "accentSat_lo": 70, "accentSat_hi": 88,
                           "accentBri_lo": 26, "accentBri_hi": 42})
        self.wait(frames=30)
        # the whole picture, big to small
        self.strokes("ground", P.B, 120, 120, 0.30, 80)
        self.strokes("body", P.A, 180, 80, 0.24, 80)
        self.strokes("strokes", 0, 220, 55, 0.22, 80)
        # the figure again, inside its own edge, so the ground doesn't run over it
        c = self.cfg
        ids = lambda *ks: sorted({i for k in ks for i in c.get(k, [])})
        self.area(objects=ids(*[n + "_obj" for n in REGIONS], "arms_obj_below", "face_obj_above"))
        self.strokes("figure", 1, 200, 44, 0.24, 60, inArea=P.OBJECTS)
        # each part of the head (and whatever's held) inside its own edge, smaller
        if ids("hat_obj", "glasses_obj"):
            self.area(objects=ids("hat_obj", "glasses_obj"))
            self.strokes("hat", 2, 90, 32, 0.26, 40, inArea=P.OBJECTS)
        if ids("thing_obj"):
            self.area(objects=ids("thing_obj"))
            self.strokes("thing", 2, 90, 24, 0.28, 30, inArea=P.OBJECTS)
        self.area(parts=FACE_PARTS)
        self.strokes("face", 2, 170, 16, 0.32, 30, inArea=P.PARTS)
        if ids("beard_obj"):
            self.area(objects=ids("beard_obj"))
            self.strokes("beard", 2, 110, 26, 0.24, 30, inArea=P.OBJECTS)
        self.area(parts=ids("hair_parts"))
        self.strokes("hair", 2, 90, 30, 0.22, 30, inArea=P.PARTS)
        # the eyes, brows and mouth in short dabs, let out a little past their edges
        self.area(parts=[4, 5, 6, 7, 10, 11, 12])
        self.strokes("features", 3, 70, 9, 0.42, 5, inArea=P.PARTS, areaClip=0, taper=0.3, follow=0.35, curving=0.2,
                     carry=P.ONE)
        self.area(parts=[4, 5])
        self.strokes("eyes", 3, 50, 6, 0.5, 3, inArea=P.PARTS, areaClip=0, taper=0.2, follow=0.2, curving=0, carry=P.ONE)
        # the Prussian blue drawing: LINES' darkest creases, through the contour map put in light_shaded.png
        self.paint("drawing", "line", 4, 180, inArea=P.ALL, kind=1, rate=4, length=round(140 * self.sc), width=round(2.6 * self.sc, 1), darkest=self.darkest,
                   lift=0.7, startAt=P.ANY, pickup=P.RANDOM, contrast=0, opacity=0.85, thickness=0.12, broken=0.45,
                   accentChance=0, jitterH=0.01, jitterS=0.05, jitterB=0.05)
        self.wait(frames=4)
        return {"setup": self.setup, "stages": self.stages}


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--face", default="jdb1A")
    ap.add_argument("--seed", type=int, default=1889)
    ap.add_argument("--prep-only", action="store_true")
    ap.add_argument("--sketch", default=os.path.dirname(HERE))
    a = ap.parse_args()
    sketch = os.path.abspath(a.sketch)
    maps = os.path.join(os.path.dirname(sketch), "maps")
    if a.face not in SITTERS:
        sys.exit(f"no regions for {a.face} - add an entry to SITTERS (see objects_preview.png)")
    cfg = SITTERS[a.face]
    name, darkest = prep(maps, a.face, a.seed, cfg)
    print("maps made:", os.path.join(maps, name))
    if a.prep_only: sys.exit()
    base = os.path.join(sketch, "saved", a.face + "-A", a.face + "-A.json")
    base = json.load(open(base)) if os.path.exists(base) else {}
    recipe = VG(a.seed, P.Sitter(maps, name), base, maps, darkest, cfg)
    folder = P.run(recipe.cook(), sketch)
    print("painted:", folder)
