"""Erzeugt alle Texturen des Spiels aus freien ambientCG-Materialien (CC0).

Aufruf: python textures.py <ordner-mit-ambientcg-1K-JPG> [nur=pbr,sky,leaf,facade,banner]
"""
import glob, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage as ndi

SRC = sys.argv[1]
ONLY = sys.argv[2].split(",") if len(sys.argv) > 2 else ["pbr", "sky", "leaf", "facade", "banner"]
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
TEX = os.path.join(ROOT, "tex")
rng = np.random.default_rng(7)


def src(name, kind):
    f = glob.glob(f"{SRC}/{name}_*_{kind}.jpg")
    return f[0] if f else None


def load(name, kind, size=1024, mode="RGB"):
    f = src(name, kind)
    return None if f is None else np.asarray(Image.open(f).convert(mode).resize((size, size), Image.LANCZOS), np.float32) / 255


def save(a, name, q=90):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    im.save(f"{TEX}/{name}", quality=q) if name.endswith("jpg") else im.save(f"{TEX}/{name}", optimize=True)


def pack_orm(name, out, size):
    r = load(name, "Roughness", size, "L")
    ao = load(name, "AmbientOcclusion", size, "L")
    m = load(name, "Metalness", size, "L")
    one = np.ones((size, size), np.float32)
    save(np.dstack([ao if ao is not None else one, r if r is not None else one * .8, m if m is not None else one * 0]), out + "_r.jpg")


PBR = {  # Zielname: (ambientCG-Name, Größe)
    "asphalt": ("Asphalt025C", 1024), "paving_grey": ("PavingStones128", 1024), "cobble": ("PavingStones070", 1024),
    "paving_sand": ("PavingStones130", 512), "grass": ("Grass004", 1024), "soil": ("Ground079S", 512),
    "concrete": ("Concrete034", 1024), "concrete_dark": ("Concrete044A", 512), "marble": ("Marble012", 1024),
    "stone": ("Concrete046", 512), "sandstone": ("Bricks093", 1024), "plaster": ("Plaster001", 512),
    "roof_slate": ("RoofingTiles013A", 512), "roof_red": ("RoofingTiles014A", 512), "bark_plane": ("Bark009", 512),
    "bark": ("Bark012", 512), "rock": ("Rock030", 1024), "metal": ("Metal032", 512), "gravel": ("Gravel040", 512),
}


def do_pbr():
    for out, (name, size) in PBR.items():
        save(load(name, "Color", size), out + "_c.jpg")
        save(load(name, "NormalGL", size), out + "_n.jpg")
        pack_orm(name, out, size)
    a = load("Fence003", "Opacity", 512, "L")
    save(np.dstack([load("Fence003", "Color", 512), a]), "fence_c.png")


# ---------------------------------------------------------------- Himmel
def fbm(h, w, beta, seed):
    """Nahtloses 1/f-Rauschen."""
    r = np.random.default_rng(seed)
    f = np.fft.rfft2(r.standard_normal((h, w)))
    k = np.hypot(np.fft.fftfreq(h)[:, None] * h, np.fft.rfftfreq(w)[None] * w)
    k[0, 0] = 1
    n = np.fft.irfft2(f / k ** beta, (h, w))
    return (n - n.mean()) / n.std()


def sky_from_photo(name, out, grade, ground):
    """Foto-Panorama hochskalieren und mit feinen Wolkendetails anreichern."""
    W, H = 4096, 2048
    im = Image.open(glob.glob(f"{SRC}/{name}_1K-TONEMAPPED.jpg")[0]).convert("RGB")
    a = np.asarray(im, np.float32)[:254] / 255
    a = np.stack([ndi.zoom(np.pad(a[..., c], ((0, 0), (8, 8)), "wrap"), (1024 / 254, 4), order=3)[:, 32:-32] for c in range(3)], -1)
    warp = 5.0
    yy, xx = np.mgrid[0:1024, 0:W].astype(np.float32)
    dx, dy = fbm(1024, W, 1.35, 1) * warp, fbm(1024, W, 1.35, 2) * warp
    a = np.stack([ndi.map_coordinates(a[..., c], [np.clip(yy + dy, 0, 1023), (xx + dx) % W], order=1, mode="nearest") for c in range(3)], -1)
    soft = ndi.gaussian_filter(a, (9, 9, 0), mode=("nearest", "wrap", "nearest"))
    lum = a.mean(-1, keepdims=True)
    cloud = np.clip(np.abs(a - soft).mean(-1, keepdims=True) * 9, 0, 1)
    a = np.clip(soft + (a - soft) * 1.55 + cloud * fbm(1024, W, 1.0, 3)[..., None] * .022 * lum, 0, 1)
    a = grade(a, np.linspace(1, 0, 1024)[:, None, None])
    full = np.empty((H, W, 3), np.float32)
    full[:1024] = a
    hor = a[-24:].mean(0, keepdims=True)
    hor = ndi.gaussian_filter(hor, (0, 60, 0), mode="wrap")
    t = np.clip(np.linspace(0, 6, 1024), 0, 1)[:, None, None]
    full[1024:] = hor * (1 - t) + np.array(ground) * t
    Image.fromarray((np.clip(full, 0, 1) * 255).astype(np.uint8)).save(f"{ROOT}/sky/{out}.jpg", quality=90)


def do_sky():
    os.makedirs(f"{ROOT}/sky", exist_ok=True)

    def day(a, h):
        l = a.mean(-1, keepdims=True)
        a = l + (a - l) * 1.18
        return a ** .86 * np.array([1.0, 1.0, 1.02])

    def sunset(a, h):
        l = a.mean(-1, keepdims=True)
        a = l + (a - l) * 1.35
        return a ** .88 * np.array([1.08, .98, .95])
    sky_from_photo("DaySkyHDRI046B", "day", day, (.30, .29, .27))
    sky_from_photo("EveningSkyHDRI022B", "sunset", sunset, (.16, .13, .13))
    # Nacht: Stadtglühen am Horizont, Sterne, dünne Wolken
    W, H = 4096, 2048
    h = np.linspace(1, 0, 1024)[:, None]
    top, mid, glow = np.array([.010, .016, .038]), np.array([.030, .040, .080]), np.array([.30, .17, .085])
    a = top + (mid - top) * (1 - h[..., None]) ** 2 + glow * np.exp(-h[..., None] * 9)
    c = np.clip(fbm(1024, W, 1.7, 5) * .5 + .1, 0, 1)[..., None]
    a = np.repeat(a, W, 1) if a.shape[1] == 1 else a
    a = a + c * (np.array([.030, .028, .034]) + glow * .28 * np.exp(-h[..., None] * 4))
    st = np.zeros((1024, W), np.float32)
    n = 2600
    sy, sx = (np.arccos(rng.random(n)) / (np.pi / 2) * 1023).astype(int), rng.integers(0, W, n)
    st[sy, sx] = rng.random(n) ** 5 * 5 + .25
    st = ndi.gaussian_filter(st, .7)
    a = a + st[..., None] * (1 - c) * np.clip(h * 2.5 - .25, 0, 1)[..., None]
    full = np.empty((H, W, 3))
    full[:1024] = a
    t = np.clip(np.linspace(0, 6, 1024), 0, 1)[:, None, None]
    full[1024:] = a[-1:] * (1 - t) + np.array([.02, .02, .025]) * t
    Image.fromarray((np.clip(full, 0, 1) * 255).astype(np.uint8)).save(f"{ROOT}/sky/night.jpg", quality=93)


# ---------------------------------------------------------------- Blätter
def do_leaf():
    for name, out, grade, cells in (("LeafSet024", "leaf_plane", (.80, .86, .62), 3), ("LeafSet016", "leaf_oak", (.62, .74, .52), 3)):
        col = Image.open(src(name, "Color")).convert("RGB")
        op = Image.open(src(name, "Opacity")).convert("L")
        lab, n = ndi.label(ndi.binary_opening(np.asarray(op) > 128, iterations=3))
        boxes = [b for b in ndi.find_objects(lab) if (b[0].stop - b[0].start) > 120]
        leaves = []
        for b in boxes:
            im = col.crop((b[1].start, b[0].start, b[1].stop, b[0].stop)).convert("RGBA")
            im.putalpha(op.crop((b[1].start, b[0].start, b[1].stop, b[0].stop)))
            leaves.append(im)
        S = 1024
        can = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(can)
        r = np.random.default_rng(3)
        twigs = []

        def twig(x, y, ang, ln, w, depth):
            px, py = x, y
            for i in range(8):
                nx, ny = px + np.cos(ang) * ln / 8, py - np.sin(ang) * ln / 8
                d.line((px, py, nx, ny), fill=(74, 60, 44, 255), width=max(1, int(w * (1 - i / 10))))
                twigs.append((nx, ny, ang))
                if depth and i > 0:
                    for s in (-1, 1):
                        if r.random() < .8:
                            twig(nx, ny, ang + s * r.uniform(.5, 1.0), ln * .42 * (1 - i / 14), w * .5, depth - 1)
                px, py = nx, ny
                ang += r.uniform(-.12, .12)
        twig(S / 2, S - 20, np.pi / 2, S * .78, 11, 2)
        order = r.permutation(len(twigs))
        for k, i in enumerate(order):
            x, y, ang = twigs[i]
            lf = leaves[r.integers(len(leaves))]
            s = r.uniform(58, 98)
            sh = .42 + .62 * k / len(order)
            lf = lf.resize((int(s * lf.width / lf.height), int(s)), Image.LANCZOS)
            a = np.asarray(lf, np.float32).copy()
            a[..., :3] *= np.array(grade) * sh * r.uniform(.85, 1.15)
            lf = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
            lf = lf.rotate(np.degrees(ang) - 90 + r.uniform(-75, 75), expand=True, resample=Image.BICUBIC)
            can.alpha_composite(lf, (int(np.clip(x - lf.width / 2, 0, S - lf.width)), int(np.clip(y - lf.height / 2, 0, S - lf.height))))
        a = np.asarray(can, np.float32) / 255
        al = a[..., 3]
        rgb = a[..., :3].copy()
        idx = ndi.distance_transform_edt(al < .5, return_indices=True)[1]
        rgb = np.where((al < .5)[..., None], rgb[idx[0], idx[1]], rgb)  # Farbe in Randpixel ausdehnen
        save(np.dstack([rgb, al]), out + ".png")


# ---------------------------------------------------------------- Fassaden
PX = 160  # Pixel je Meter beim Zeichnen (2x Supersampling)


class Facade:
    def __init__(s, w, h, wall, tint, scale, rough=.85):
        s.W, s.Hh = int(round(w * PX / 2) * 2), int(round(h * PX / 2) * 2)
        s.w, s.hm = w, h
        c = load(wall, "Color")
        d = load(wall, "Displacement", mode="L")
        yy, xx = np.mgrid[0:s.Hh, 0:s.W]
        # ganzzahlige Wiederholungen -> nahtlos
        nx, ny = max(1, round(w / scale)), max(1, round(h / scale))
        v, u = (yy * ny * 1024 // s.Hh) % 1024, (xx * nx * 1024 // s.W) % 1024
        t = c[v, u]
        m = t.mean((0, 1))
        s.alb = (t / m - 1) * .75 * np.array(tint) + np.array(tint)
        s.H = (d[v, u] - .5) * .02
        g = fbm(s.Hh, s.W, 1.6, 9)[..., None]
        s.alb *= 1 + g * .035
        s.R = np.full((s.Hh, s.W), rough, np.float32)
        s.M = np.zeros((s.Hh, s.W), np.float32)
        s.E = np.zeros((s.Hh, s.W, 3), np.float32)
        s.r = np.random.default_rng(int(sum(tint) * 1000))

    def sl(s, x0, y0, x1, y1):
        f = lambda v, m: int(np.clip(round(v * PX), 0, m))
        return slice(f(s.hm - y1, s.Hh), f(s.hm - y0, s.Hh)), slice(f(x0, s.W), f(x1, s.W))

    def rect(s, x0, y0, x1, y1, h=None, col=None, r=None, m=None, add=None, mul=None):
        q = s.sl(x0, y0, x1, y1)
        if h is not None: s.H[q] = h
        if add is not None: s.H[q] += add
        if col is not None: s.alb[q] = np.array(col) * (1 + (s.alb[q].mean(-1, keepdims=True) / max(s.alb[q].mean(), 1e-3) - 1) * .15)
        if mul is not None: s.alb[q] *= mul
        if r is not None: s.R[q] = r
        if m is not None: s.M[q] = m

    def poly(s, pts, h, col=None):
        im = Image.new("L", (s.W, s.Hh), 0)
        ImageDraw.Draw(im).polygon([(x * PX, (s.hm - y) * PX) for x, y in pts], fill=255)
        q = np.asarray(im) > 0
        s.H[q] = h
        if col is not None: s.alb[q] = col

    def glass(s, x0, y0, x1, y1, depth, p_lit=.62):
        q = s.sl(x0, y0, x1, y1)
        hh, ww = s.H[q].shape
        if hh < 4 or ww < 4: return
        s.H[q] = depth
        y, x = np.mgrid[0:hh, 0:ww]
        y, x = y / hh, x / ww
        base = s.r.uniform(.035, .075)
        g = np.ones((hh, ww, 1)) * base * np.array([.85, 1.0, 1.15]) * (1.4 - .7 * y[..., None])
        emi = np.zeros((hh, ww, 3))
        lit = s.r.random() < p_lit
        warm = np.array([1.0, .72, .40]) if s.r.random() < .75 else np.array([.85, .92, 1.0])
        room = (.55 + .45 * np.exp(-((x - s.r.uniform(.2, .8)) ** 2 * 5 + (y - .2) ** 2 * 3)))[..., None]
        k = s.r.random()
        cur = np.zeros((hh, ww))
        if k < .55:  # seitliche Vorhänge
            e = s.r.uniform(.14, .34)
            cur = ((x < e) | (x > 1 - e)) * (.75 + .25 * np.sin(x * ww / PX * 2 * np.pi * 9))
        elif k < .75:  # Rollo
            cur = (y < s.r.uniform(.25, .8)) * (.8 + .2 * np.sin(y * hh / PX * 2 * np.pi * 18))
        cc = np.array(s.r.choice([[.50, .48, .43], [.42, .36, .28], [.55, .55, .56]]))
        g = g * (1 - cur[..., None]) + cur[..., None] * cc * .55
        if lit: emi = warm * room * (.35 + .65 * (1 - cur[..., None] * .55)) * s.r.uniform(.5, 1)
        s.alb[q], s.E[q], s.R[q], s.M[q] = g, emi, .06, .0

    def window(s, x0, y0, w, h, frame, depth=-.16, mull=1, trans=.0, fw=.07, p_lit=.62):
        x1, y1 = x0 + w, y0 + h
        s.rect(x0, y0, x1, y1, h=depth + .05, col=frame, r=.45)
        cw = (w - fw * (mull + 2 - 1)) / mull - fw * 0
        cw = (w - fw * (mull + 1)) / mull
        yt = y1 - fw - trans if trans else y1 - fw
        st = s.r.bit_generator.state
        for i in range(mull):
            a = x0 + fw + i * (cw + fw)
            if i: s.r.bit_generator.state = st  # gleiche Lichtstimmung je Fenster
            s.glass(a, y0 + fw, a + cw, yt - (fw if trans else 0), depth, p_lit)
            if trans:
                s.r.bit_generator.state = st
                s.glass(a, yt, a + cw, y1 - fw, depth, p_lit)
        s.r.random(7)

    def railing(s, x0, x1, y0, h, col, hh=.12):
        s.rect(x0, y0 + h - .05, x1, y0 + h, h=hh, col=col, r=.4, m=.5)
        s.rect(x0, y0, x1, y0 + .05, h=hh, col=col, r=.4, m=.5)
        for x in np.arange(x0, x1, .13):
            s.rect(x, y0, x + .03, y0 + h, h=hh, col=col, r=.4, m=.5)

    def save(s, name, size, dirt=.25):
        H = s.H
        b = ndi.gaussian_filter(H, PX * .10, mode="wrap") * .6 + ndi.gaussian_filter(H, PX * .35, mode="wrap") * .4
        ao = np.clip(1 - np.clip(b - H, 0, 1) * 4.2, .25, 1)
        # Regenschlieren unter Vorsprüngen
        st = ndi.gaussian_filter1d(np.clip(np.roll(H, int(PX * .1), 0) - H, 0, .3), PX * .5, axis=0, mode="wrap")
        alb = s.alb * (1 - np.clip(st * 5, 0, .5) * dirt)[..., None] * (ao[..., None] ** .6)
        gx = np.gradient(H, axis=1) * PX
        gy = np.gradient(H, axis=0) * PX
        n = np.dstack([-gx * .5, gy * .5, np.ones_like(H)])
        n /= np.linalg.norm(n, axis=-1, keepdims=True)

        def out(a, suf, mode="RGB"):
            im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize(size, Image.LANCZOS)
            im.save(f"{TEX}/{name}_{suf}.jpg", quality=91)
        out(alb, "c"); out(n * .5 + .5, "n"); out(np.dstack([ao, s.R, s.M]), "r"); out(s.E, "e")


def upper(name, style, wall, tint, scale, frame, **k):
    """4 Achsen x 4 Geschosse, kachelbar. 12.8 m x 13.2 m"""
    bw, fh = 3.2, 3.3
    f = Facade(bw * 4, fh * 4, wall, tint, scale)
    trim = np.array(k.get("trim", np.array(tint) * 1.12))
    for j in range(4):
        y = j * fh
        if style == "gruender":
            f.rect(0, y + fh - .22, 12.8, y + fh - .06, h=.10, col=trim)
            f.rect(0, y + fh - .28, 12.8, y + fh - .22, h=.05, col=trim)
        if style == "altbau":
            f.rect(0, y + fh - .14, 12.8, y + fh - .04, h=.05, col=trim)
        if style == "platte":
            f.rect(0, y, 12.8, y + .03, h=-.05, mul=.45)
        for i in range(4):
            x = i * bw
            if style == "gruender":
                w, h = 1.25, 2.05
                a, b = x + (bw - w) / 2, y + .62
                f.rect(a - .22, b - .05, a + w + .22, b + h + .18, h=.07, col=trim)
                f.rect(a - .34, b - .2, a + w + .34, b - .05, h=.15, col=trim)
                for s_ in (a - .24, a + w + .08): f.rect(s_, b - .42, s_ + .16, b - .2, h=.10, col=trim)
                if (j + k.get("ped", 0)) % 2 == 0:
                    f.rect(a - .36, b + h + .16, a + w + .36, b + h + .24, h=.18, col=trim)
                    f.poly([(a - .36, b + h + .24), (a + w + .36, b + h + .24), (a + w / 2, b + h + .52)], .14, trim)
                    f.poly([(a - .12, b + h + .27), (a + w + .12, b + h + .27), (a + w / 2, b + h + .44)], .06, trim * .92)
                else:
                    f.rect(a - .36, b + h + .18, a + w + .36, b + h + .32, h=.18, col=trim)
                f.window(a, b, w, h, frame, mull=2, trans=.55)
                for yy in np.arange(y + .1, y + fh - .3, .42): pass
                f.rect(x, y, x + .22, y + fh - .28, h=.045, col=trim * .97)
                f.rect(x + bw - .22, y, x + bw, y + fh - .28, h=.045, col=trim * .97)
            elif style == "altbau":
                w, h = 1.3, 1.95
                a, b = x + (bw - w) / 2, y + .72
                f.rect(a - .14, b - .04, a + w + .14, b + h + .14, h=.05, col=trim)
                f.rect(a - .22, b - .14, a + w + .22, b - .02, h=.12, col=trim)
                if i in (1, 2) and j % 2 == 0:
                    f.window(a, y + .18, w, h + .54, frame, mull=2, trans=.5)
                    f.rect(x + .35, y + .02, x + bw - .35, y + .18, h=.5, col=trim * .9)
                    f.railing(x + .35, x + bw - .35, y + .18, .95, (.05, .05, .055), .5)
                else:
                    f.window(a, b, w, h, frame, mull=2, trans=.5)
            elif style == "platte":
                f.rect(x, y, x + .03, y + fh, h=-.05, mul=.45)
                if i in (0, 3):
                    f.rect(x + .12, y + .1, x + bw - .12, y + fh - .12, h=-.9, col=np.array(tint) * .5)
                    f.window(x + .5, y + .15, bw - 1.0, 2.35, frame, depth=-1.0, mull=2)
                    f.rect(x + .1, y + .1, x + bw - .1, y + 1.1, h=.08, col=k["accent"], r=.6)
                    f.rect(x + .1, y + 1.08, x + bw - .1, y + 1.16, h=.11, col=(.4, .4, .4), r=.4)
                else:
                    f.window(x + .55, y + .9, bw - 1.1, 1.55, frame, mull=3 if i == 1 else 2)
                    f.rect(x + .5, y + .82, x + bw - .5, y + .9, h=.06, col=(.5, .5, .5))
            elif style == "teh_stone":
                f.rect(x, y + .0, x + bw, y + .30, h=.06, col=trim)
                if i in (1, 2):
                    f.rect(x + .1, y + .3, x + bw - .1, y + fh - .1, h=-.9, col=np.array(tint) * .55)
                    f.window(x + .35, y + .32, bw - .7, 2.5, frame, depth=-1.0, mull=2)
                    f.rect(x + .0, y + .0, x + bw, y + .30, h=.35, col=trim)
                    f.railing(x + .02, x + bw - .02, y + .3, .9, (.16, .14, .12), .33)
                else:
                    f.window(x + .6, y + .95, bw - 1.2, 1.7, frame, mull=2)
                    f.rect(x + .5, y + .85, x + bw - .5, y + .95, h=.1, col=trim)
            elif style == "teh_brick":
                if i % 2 == 0:
                    f.window(x + .45, y + .9, bw - .9, 1.7, frame, mull=3)
                    f.rect(x + .4, y + .8, x + bw - .4, y + .9, h=.08, col=trim)
                    f.rect(x + .4, y + 2.6, x + bw - .4, y + 2.75, h=.08, col=trim)
                else:
                    f.window(x + 1.0, y + .9, bw - 2.0, 1.7, frame, mull=2)
                    if (i + j) % 3 == 0:  # Kühlgerät
                        f.rect(x + 1.1, y + .15, x + 2.0, y + .75, h=.35, col=(.62, .62, .60), r=.5)
                        for yy in np.arange(y + .2, y + .7, .07): f.rect(x + 1.15, yy, x + 1.95, yy + .025, h=.3, col=(.3, .3, .3))
                f.rect(x, y + fh - .32, x + bw, y + fh - .02, h=.05, col=trim)
            elif style == "glass":
                f.window(x + .04, y + .55, bw - .08, fh - .62, frame, depth=-.08, mull=2, fw=.06, p_lit=.6)
                f.rect(x, y, x + bw, y + .5, h=.04, col=trim, r=.35, m=.3)
    f.save(name, (1024, 1024))


def ground(name, wall, tint, scale, trim, names, seed, arch=False):
    """Erdgeschosszone mit Läden: 25.6 m x 4.4 m"""
    f = Facade(25.6, 4.4, wall, tint, scale)
    f.r = np.random.default_rng(seed)
    trim = np.array(trim)
    f.rect(0, 4.05, 25.6, 4.4, h=.22, col=trim)
    f.rect(0, 0, 25.6, .45, h=.06, col=trim * .6)
    font = ImageFont.truetype(f"{ROOT}/fonts/BarlowSemiCondensed-Bold.ttf", int(.52 * PX))
    awn = [(.45, .07, .06), (.06, .22, .14), (.07, .13, .28), (.42, .30, .12), (.12, .12, .13)]
    for i in range(4):
        x = i * 6.4
        for xx in (x + .0, x + 6.0): f.rect(xx, .45, xx + .4, 4.05, h=.10, col=trim)
        door = i % 2
        a, b = x + .55, x + 5.85
        f.rect(a, .1, b, 3.05, h=-.3, col=(.06, .06, .065), r=.4, m=.3)
        for w0, w1 in ((a + .08, a + 1.9), (a + 2.0, a + 3.3), (a + 3.4, b - .08)):
            isdoor = abs(w0 - a - 2.0) < .01
            f.glass(w0, .15 if isdoor else .5, w1, 2.98, -.34, .92)
            if not isdoor and f.r.random() < .8:  # Auslage
                for xx in np.arange(w0 + .15, w1 - .3, .35):
                    hh = f.r.uniform(.3, .95)
                    c = f.r.uniform(.1, .55, 3)
                    q = f.sl(xx, .55, xx + .24, .55 + hh)
                    f.alb[q] = f.alb[q] * .4 + c * .5
                    f.E[q] = f.E[q] * (.3 + c)
        q = f.sl(a, 3.12, b, 3.85)
        col = np.array(awn[f.r.integers(len(awn))])
        f.rect(a, 3.12, b, 3.85, h=.14, col=col, r=.5)
        im = Image.new("L", (q[1].stop - q[1].start, q[0].stop - q[0].start), 0)
        ImageDraw.Draw(im).text((im.width / 2, im.height / 2), names[i], font=font, fill=255, anchor="mm")
        t = np.asarray(im, np.float32)[..., None] / 255
        f.alb[q] = f.alb[q] * (1 - t) + t * np.array([.92, .90, .84])
        f.E[q] = t * np.array([1, .86, .62]) * .9
    f.save(name, (2048, 352))


def do_facade():
    white, dark, brown = (.78, .77, .74), (.07, .07, .075), (.20, .13, .08)
    upper("teh_a", "teh_stone", "Travertine009", (.66, .58, .46), 3.2, dark, trim=(.72, .66, .55))
    upper("teh_b", "teh_brick", "Bricks010", (.58, .46, .33), 2.6, white, trim=(.66, .60, .50))
    upper("teh_c", "glass", "Concrete034", (.52, .52, .50), 4, (.16, .17, .18), trim=(.60, .57, .51))
    upper("vie_a", "gruender", "Plaster001", (.68, .58, .40), 3.2, white, trim=(.76, .70, .56))
    upper("vie_b", "gruender", "Plaster001", (.62, .60, .55), 3.2, white, trim=(.74, .72, .67), ped=1)
    upper("vie_c", "altbau", "Plaster001", (.60, .50, .40), 3.2, white, trim=(.72, .66, .56))
    upper("ber_a", "altbau", "Plaster001", (.58, .55, .47), 3.2, white, trim=(.70, .68, .62))
    upper("ber_b", "platte", "Concrete034", (.52, .52, .50), 3.2, white, accent=(.44, .27, .14))
    upper("ber_c", "glass", "Concrete034", (.42, .44, .46), 4, (.10, .11, .12), trim=(.34, .36, .38))
    ground("teh_g", "Travertine009", (.56, .50, .41), 3.2, (.62, .56, .46), ["CAFÉ ALBORZ", "SAFRAN & MEHR", "TEPPICH-GALERIE", "BUCHLADEN"], 4)
    ground("vie_g", "Plaster001", (.50, .46, .38), 3.2, (.66, .61, .52), ["KAFFEEHAUS", "KONDITOREI", "MUSIKHAUS", "BLUMEN"], 5)
    ground("ber_g", "Plaster001", (.44, .43, .41), 3.2, (.56, .54, .50), ["SPÄTI", "BÄCKEREI", "FAHRRADLADEN", "KINO"], 6)


# ---------------------------------------------------------------- Hochhäuser und Landeplatz
def do_noise():
    a = fbm(512, 512, 1.3, 21); save(np.clip(a * .18 + .5, 0, 1), "noise.png")


def do_tower():
    """Glasfassade: 8 Achsen x 8 Geschosse, kachelbar. 12.8 m x 28.8 m"""
    for name, glass, mull, band, seed in (("tow_a", (.36, .50, .58), (.50, .52, .54), (.14, .20, .25), 3), ("tow_b", (.46, .41, .34), (.24, .22, .20), (.15, .135, .12), 8), ("tow_c", (.34, .52, .50), (.72, .72, .70), (.45, .46, .46), 15)):
        r = np.random.default_rng(seed)
        W, H = 1024, 2048
        c = np.zeros((H, W, 3)) + glass
        R, M, h, e = np.full((H, W), .06), np.full((H, W), .92), np.zeros((H, W)), np.zeros((H, W, 3))
        for j in range(8):
            for i in range(8):
                q = (slice(j * 256, j * 256 + 256), slice(i * 128, i * 128 + 128))
                yy, xx = np.mgrid[0:256, 0:128] / np.array([256., 128.])[:, None, None]
                c[q] *= r.uniform(.72, 1.25)
                if r.random() < .3: c[q][int(r.uniform(40, 150)):] *= 1.0
                blind = r.uniform(.1, .7) if r.random() < .35 else 0
                bl = (yy < blind)[..., None]
                c[q] = np.where(bl, np.array([.34, .34, .33]) * (.9 + .1 * np.sin(yy * 400))[..., None], c[q])
                M[q] = np.where(bl[..., 0], .2, M[q])
                h[q] += (xx - .5) * r.uniform(-.006, .006) + (yy - .5) * r.uniform(-.006, .006)
                if r.random() < .5:
                    col = np.array([1., .78, .5]) if r.random() < .6 else np.array([.8, .9, 1.])
                    e[q] = col * (r.uniform(.25, .9) * (.5 + .5 * np.exp(-(yy - .15) ** 2 * 6)) * np.where(bl[..., 0], .5, 1))[..., None]
            b = slice(j * 256 + 200, j * 256 + 256)  # Brüstungsband
            c[b] = band; e[b] = 0; R[b] = .22; M[b] = .6; h[b] = .0
            for y0, y1, d in ((196, 204, .05), (252, 256, .03), (0, 4, .03)):
                s_ = slice(j * 256 + y0, j * 256 + y1); c[s_] = mull; e[s_] = 0; R[s_] = .35; M[s_] = .7; h[s_] = d
        for i in range(8):
            w = 9 if i % 2 == 0 else 4
            for a, b_ in ((i * 128, i * 128 + w), (i * 128 + 128 - 3, i * 128 + 128)):
                c[:, a:b_] = mull; e[:, a:b_] = 0; R[:, a:b_] = .35; M[:, a:b_] = .7; h[:, a:b_] = .10 if i % 2 == 0 else .05
        gx, gy = np.gradient(h, axis=1) * 80, np.gradient(h, axis=0) * 71
        n = np.dstack([-gx * .5, gy * .5, np.ones_like(h)]); n /= np.linalg.norm(n, axis=-1, keepdims=True)
        ao = np.clip(1 - (ndi.gaussian_filter(h, 6, mode="wrap") - h).clip(0) * 9, .4, 1)
        save(c, name + "_c.jpg"); save(n * .5 + .5, name + "_n.jpg"); save(np.dstack([ao, R, M]), name + "_r.jpg"); save(e, name + "_e.jpg")
    # Landeplatz 20 x 20 m auf fotografiertem Beton
    S = 1024
    a = load("Concrete034", "Color", 512); a = np.tile(a, (2, 2, 1)) * .55
    im = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0)); d = ImageDraw.Draw(im); m = S
    d.ellipse((m - 940, m - 940, m + 940, m + 940), fill=(28, 74, 92, 235))
    d.ellipse((m - 940, m - 940, m + 940, m + 940), outline=(236, 236, 230, 255), width=44)
    d.ellipse((m - 620, m - 620, m + 620, m + 620), outline=(240, 184, 20, 255), width=34)
    im = np.asarray(im.resize((S, S), Image.LANCZOS), np.float32) / 255
    wear = np.clip(.97 - np.clip(fbm(S, S, 1.1, 4) - 1.0, 0, 1) * .5, 0, 1)[..., None]
    k = im[..., 3:] * wear
    save(a * (1 - k) + im[..., :3] * k * (.8 + a / a.mean() * .2), "pad.jpg", 92)


# ---------------------------------------------------------------- Werbebanden (eigene Fantasiemarken)
def do_banner():
    W, H = 2048, 128
    F = lambda s, b="BoldItalic": ImageFont.truetype(f"{ROOT}/fonts/BarlowSemiCondensed-{b}.ttf", s)
    im = Image.new("RGB", (W, H * 4))
    d = ImageDraw.Draw(im)
    rows = [((196, 22, 28), "white", "HAUPTSTADT-RACER"), ((240, 240, 238), (20, 22, 26), "TEHERAN  ·  WIEN  ·  BERLIN"),
            ((12, 16, 24), (255, 178, 20), "RECHEN-TURBO"), ((10, 88, 190), "white", "GRAND PRIX DER HAUPTSTÄDTE")]
    for i, (bg, fg, t) in enumerate(rows):
        d.rectangle((0, i * H, W, i * H + H), fill=bg)
        n = 3 if len(t) < 18 else 2
        for k in range(n):
            x = W / n * (k + .5)
            d.text((x, i * H + H / 2), t, font=F(66), fill=fg, anchor="mm")
            xx = W / n * k
            d.polygon([(xx - 22, i * H + H), (xx + 6, i * H), (xx + 22, i * H), (xx - 6, i * H + H)], fill=fg)
    im.save(f"{TEX}/banner.png")
    im = Image.new("RGB", (1024, 128), (8, 9, 12))
    d = ImageDraw.Draw(im)
    for x in range(0, 1024, 32):
        for y in (0, 1): d.rectangle((x + (y * 16), y * 14, x + 15 + y * 16, y * 14 + 13), fill="white")
        for y in (0, 1): d.rectangle((x + (y * 16), 100 + y * 14, x + 15 + y * 16, 114 + y * 14), fill="white")
    d.text((512, 64), "START  ·  ZIEL", font=F(76, "Bold"), fill=(255, 190, 40), anchor="mm")
    im.save(f"{TEX}/start.png")


if __name__ == "__main__":
    os.makedirs(TEX, exist_ok=True)
    for k in ONLY: globals()["do_" + k]()
