"""Baut Wahrzeichen, Bäume, Berge und Straßenmöbel als GLB. Aufruf: python models.py [name,...]
Blender-Achsen: z oben, Straße verläuft entlang y. Maße in Metern."""
import bpy, sys, os, math
import numpy as np
from math import sin, cos, pi

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models")


class B:
    def __init__(s): s.v, s.f, s.m, s.uv, s.n, s.col, s.mats = [], [], [], [], [], [], []

    def mat(s, n):
        if n not in s.mats: s.mats.append(n)
        return s.mats.index(n)

    def face(s, pts, mat, uv=None, n=None, col=None):
        i = len(s.v); s.v += [tuple(map(float, p)) for p in pts]; s.f.append(list(range(i, i + len(pts)))); s.m.append(s.mat(mat))
        if uv is None:
            p = np.array(pts, float); nn = np.cross(p[1] - p[0], p[2] - p[0])
            if len(pts) > 3 and np.linalg.norm(nn) < 1e-9: nn = np.cross(p[2] - p[0], p[3] - p[0])
            a = np.abs(nn)
            if a[2] > a[0] and a[2] > a[1]: uv = p[:, :2]
            elif a[0] > a[1]: uv = p[:, 1:]
            else: uv = p[:, [0, 2]]
        s.uv += [tuple(map(float, u)) for u in uv]
        s.n += n if n is not None else [None] * len(pts)
        s.col += col if col is not None else [None] * len(pts)

    def box(s, c, d, mat, rz=0, top=None, taper=1.0):
        x, y, z = c; a, b, h = d[0] / 2, d[1] / 2, d[2]
        R = lambda p, q: (x + p * cos(rz) - q * sin(rz), y + p * sin(rz) + q * cos(rz))
        lo = [(*R(p, q), z) for p, q in ((-a, -b), (a, -b), (a, b), (-a, b))]
        hi = [(*R(p * taper, q * taper), z + h) for p, q in ((-a, -b), (a, -b), (a, b), (-a, b))]
        for i in range(4):
            j = (i + 1) % 4; L = math.dist(lo[i], lo[j])
            s.face([lo[i], lo[j], hi[j], hi[i]], mat, [(0, z), (L, z), (L, z + h), (0, z + h)])
        if taper > 0: s.face(hi, top or mat)
        s.face(lo[::-1], mat)

    def lathe(s, prof, n, mat, c=(0, 0, 0), phase=0., us=1., mats=None):
        for k in range(len(prof) - 1):
            (r0, z0), (r1, z1) = prof[k], prof[k + 1]
            for i in range(n):
                a, b = 2 * pi * i / n + phase, 2 * pi * (i + 1) / n + phase
                p = [(c[0] + r * cos(t), c[1] + r * sin(t), c[2] + z) for r, z, t in ((r0, z0, a), (r0, z0, b), (r1, z1, b), (r1, z1, a))]
                R = max(r0, r1)
                uv = [(a * R * us, z0), (b * R * us, z0), (b * R * us, z1), (a * R * us, z1)]
                m = mats[k] if mats else mat
                if r0 < 1e-4: p, uv = [p[0], p[2], p[3]], [uv[0], uv[2], uv[3]]
                elif r1 < 1e-4: p, uv = p[:3], uv[:3]
                s.face(p, m, uv)

    def tube(s, p0, p1, r0, r1, mat, n=8, v0=0):
        p0, p1 = np.array(p0, float), np.array(p1, float); d = p1 - p0; L = np.linalg.norm(d); d /= L
        u = np.cross(d, (0, 0, 1) if abs(d[2]) < .9 else (1, 0, 0)); u /= np.linalg.norm(u); w = np.cross(d, u)
        for i in range(n):
            a, b = 2 * pi * i / n, 2 * pi * (i + 1) / n
            e = lambda t: u * cos(t) + w * sin(t)
            s.face([p0 + e(a) * r0, p0 + e(b) * r0, p1 + e(b) * r1, p1 + e(a) * r1][::-1], mat,
                   [(i / n * 2, v0), ((i + 1) / n * 2, v0), ((i + 1) / n * 2, v0 + L / 2), (i / n * 2, v0 + L / 2)][::-1])

    def ell(s, c, r, mat, n=10, m=7):
        for j in range(m):
            for i in range(n):
                P = lambda i, j: (c[0] + r[0] * sin(pi * j / m) * cos(2 * pi * i / n), c[1] + r[1] * sin(pi * j / m) * sin(2 * pi * i / n), c[2] - r[2] * cos(pi * j / m))
                q = [P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)]
                s.face(q[1:] if j == 0 else q[:3] if j == m - 1 else q, mat)

    def grid(s, P, U, mat, flip=False, col=None):
        for i in range(len(P) - 1):
            for j in range(len(P[0]) - 1):
                ix = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                if flip: ix = ix[::-1]
                s.face([P[a][b] for a, b in ix], mat, [U[a][b] for a, b in ix], col=[col[a][b] for a, b in ix] if col is not None else None)

    def obj(s, name, smooth=40, weld=True):
        me = bpy.data.meshes.new(name); me.from_pydata(s.v, [], s.f)
        for m in s.mats: me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        me.polygons.foreach_set("material_index", s.m)
        u = me.uv_layers.new(name="UVMap"); li = [v for p in me.polygons for v in p.vertices]
        u.data.foreach_set("uv", np.array([s.uv[i] for i in li], np.float32).ravel())
        if s.col[0] is not None:
            c = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
            c.data.foreach_set("color", np.array([(*s.col[i], 1) for i in li], np.float32).ravel())
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        if s.n[0] is not None:
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.normals_split_custom_set([s.n[i] or (0, 0, 1) for i in li])
        elif weld:
            bpy.context.view_layer.objects.active = o; o.select_set(True)
            w = o.modifiers.new("w", "WELD"); w.merge_threshold = .0005; bpy.ops.object.modifier_apply(modifier="w")
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(smooth))
        return o


def reset(): bpy.ops.wm.read_factory_settings(use_empty=True)


def export(name):
    n = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_materials="EXPORT", export_vertex_color="ACTIVE" if name in ("alborz", "wienerwald") else "NONE")
    print("##", name, n, os.path.getsize(f"{OUT}/{name}.glb") // 1024, "KB")


def azadi():
    zs = np.array([0, 1, 2.5, 4, 6, 8, 10, 12, 14, 16, 18, 20, 21.5, 24, 28, 32, 36, 40, 43, 45.])
    A = np.interp(zs, [0, 2, 4, 7, 10, 16, 22, 28, 36, 42, 45], [32, 27.6, 24.4, 20.6, 17.9, 14.5, 12.8, 11.9, 11.4, 11.9, 12.6])
    D = np.interp(zs, [0, 2, 4, 7, 10, 16, 22, 28, 36, 42, 45], [21, 18.4, 16.4, 14, 12.3, 10, 8.8, 8, 7.5, 7.9, 8.4])
    W = np.interp(zs, [0, 6, 10, 14, 17, 19, 20.5, 21.5], [11.2, 10.9, 10.1, 8.3, 6.1, 3.9, 1.8, 0])
    b = B(); na = int(np.where(zs == 21.5)[0][0])
    K = 25
    for sy in (-1, 1):
        for sx in (-1, 1):
            P, U = [], []
            for i, z in enumerate(zs):
                w = W[i] if i <= na else 0
                row, ru = [], []
                for k in range(K):
                    t = k / (K - 1); x = w + (A[i] - w) * t
                    pl = .32 * abs(sin(t * pi * 6)) * (1 if 0 < k < K - 1 else 0)
                    row.append((sx * x, sy * (D[i] - .45 + pl), z)); ru.append((x, z))
                P.append(row); U.append(ru)
            b.grid(P, U, "marble", flip=(sx * sy > 0))
    for sx in (-1, 1):
        P, U, Q, V = [], [], [], []
        for i, z in enumerate(zs):
            row, ru = [], []
            for k in range(25):
                t = k / 24; y = (D[i] - .45) * (2 * t - 1)
                pl = .30 * abs(sin(t * pi * 6)); ar = .9 * max(0, 1 - ((2 * t - 1) * 2.6) ** 2) * np.interp(z, [0, 14, 24, 30], [1, 1, .6, 0])
                row.append((sx * (A[i] + (pl if 0 < k < 24 else 0) - ar * 1.6), y, z)); ru.append((y, z))
            P.append(row); U.append(ru)
        b.grid(P, U, "marble", flip=sx < 0)
        for i in range(na + 1):  # Gewölbe innen: gerippte Türkis-Kacheln
            Q.append([(sx * (W[i] + .28 * (k % 2)), (D[i] - .45) * (2 * k / 20 - 1), zs[i]) for k in range(21)])
            V.append([((D[i]) * (2 * k / 20 - 1), zs[i]) for k in range(21)])
        b.grid(Q, V, "marble", flip=sx > 0)
    for i in range(na):  # Türkis-Bänder entlang der Bogenkante
        for sx in (-1, 1):
            for sy in (-1, 1):
                y0, y1 = sy * (D[i] + .02), sy * (D[i + 1] + .02)
                q = [(sx * W[i], y0, zs[i]), (sx * (W[i] + .9), y0, zs[i]), (sx * (W[i + 1] + .9), y1, zs[i + 1]), (sx * W[i + 1], y1, zs[i + 1])]
                b.face(q if sx * sy < 0 else q[::-1], "turquoise")
    a, d = A[-1], D[-1]
    b.box((0, 0, 45), (2 * a, 2 * d, .5), "marble")
    for i in range(14):
        for sy in (-1, 1): b.box((-a + 1.0 + i * (2 * a - 2) / 13, sy * (d - .5), 45.5), (.9, .9, 1.7), "marble")
    for i in range(9):
        for sx in (-1, 1): b.box((sx * (a - .5), -d + 1.2 + i * (2 * d - 2.4) / 8, 45.5), (.9, .9, 1.7), "marble")
    b.box((0, 0, 45.5), (2 * a - 4, 2 * d - 4, 2.6), "marble")
    for sy in (-1, 1):  # Fensterschlitze mit Türkis
        for i in range(9):
            x = -8 + i * 2
            b.box((x, sy * 7.45, 32), (.55, .6, 7.5), "turquoise")
    b.obj("azadi", 35); export("azadi")


def milad():
    b = B()
    b.lathe([(33, 0), (33, 9), (30, 9.5), (30, 10)], 48, "concrete"); b.lathe([(30, 10), (0, 12)], 48, "concrete")
    b.lathe([(14, 0), (11.5, 60), (9.5, 150), (8.6, 262)], 8, "concrete", phase=pi / 8)
    for i in range(8):
        a = 2 * pi * i / 8 + pi / 8
        b.tube((15 * cos(a), 15 * sin(a), 0), (9 * cos(a), 9 * sin(a), 262), 1.5, .9, "concrete", 6)
    p = [(8.6, 255), (11, 262), (24, 282), (24.5, 284), (24.5, 288), (27.5, 289), (27.5, 293), (29.5, 294), (29.5, 298), (30, 299), (30, 303), (27, 304), (27, 308), (22, 309), (22, 312), (12, 318), (5, 320), (4, 326)]
    m = ["concrete", "glass", "white", "glass", "white", "glass", "white", "glass", "white", "glass", "white", "glass", "white", "glass", "white", "white", "white"]
    b.lathe(p, 48, "", mats=m)
    z = 320
    for r, h, c in ((2.6, 30, "white"), (2.0, 28, "red"), (1.5, 24, "white"), (1.0, 20, "red"), (.5, 14, "white")):
        b.lathe([(r, z), (r * .9, z + h)], 12, c); z += h
    b.obj("milad", 30); export("milad")


def fernsehturm():
    b = B()
    for i in range(10):
        a = i * 2 * pi / 10; b.box((34 * cos(a), 34 * sin(a), 0), (16, 9, 7), "glass", rz=a, top="white")
    b.lathe([(16, 0), (11, 8), (8.6, 20), (7.6, 50), (6.4, 110), (4.9, 180), (4.5, 200)], 32, "concrete")
    N, M = 32, 20
    R = 16.5
    for j in range(M):  # Edelstahlkugel mit Pyramidenfacetten
        for i in range(N):
            P = lambda i, j, r=R: (r * sin(pi * j / M) * cos(2 * pi * i / N), r * sin(pi * j / M) * sin(2 * pi * i / N), 212 - r * cos(pi * j / M))
            q = [P(i, j), P(i + 1, j), P(i + 1, j + 1), P(i, j + 1)]
            band = j in (9, 10)
            if 0 < j < M - 1 and not band:
                c = P(i + .5, j + .5, R * 1.035)
                for k in range(4): b.face([q[k], q[(k + 1) % 4], c], "steel")
            elif 0 < j < M - 1: b.face(q, "glass")
    b.lathe([(5, 226), (5, 232), (3.5, 233), (3.5, 250)], 20, "white"); z = 250
    for k in range(10):
        r = 2.6 - k * .22; b.lathe([(r, z), (r * .97, z + 11.8)], 12, "red" if k % 2 == 0 else "white"); z += 11.8
    b.obj("fernsehturm", 20); export("fernsehturm")


def gothic(b, x, y, z, w, h, ax, sgn, mat="window", d=.25):
    """Spitzbogenfenster auf einer Wand; ax='x' Wand zeigt nach ±x"""
    pts = [(-w / 2, 0), (w / 2, 0), (w / 2, h - w), (w * .36, h - w * .45), (0, h), (-w * .36, h - w * .45), (-w / 2, h - w)]
    f = (lambda u, v, o: (x + sgn * o, y + u, z + v)) if ax == "x" else (lambda u, v, o: (x + u, y + sgn * o, z + v))
    q = [f(u, v, .06) for u, v in pts]; fl = (sgn > 0) != (ax == "x")
    b.face(q[::-1] if fl else q, mat)
    for i in range(len(pts)):
        u0, v0 = pts[i]; u1, v1 = pts[(i + 1) % len(pts)]
        b.tube(f(u0, v0, .1), f(u1, v1, .1), d, d, "stone", 4)
    for u in ((-w / 6, w / 6) if w > 2 else (0,)): b.tube(f(u, 0, .1), f(u, h - w * .6, .1), .12, .12, "stone", 4)


def pinnacle(b, x, y, z, w, h):
    b.box((x, y, z), (w, w, h * .45), "stone"); b.box((x, y, z + h * .45), (w * 1.25, w * 1.25, h * .05), "stone")
    b.box((x, y, z + h * .5), (w, w, h * .5), "stone", taper=0.02)


def stephansdom():
    b = B(); L, Wd, H, T = 74, 36, 24, 56
    b.box((0, 0, 0), (Wd, L, H), "stone")
    y0, y1 = -L / 2, L / 2
    for sx in (-1, 1):
        q = [(sx * (Wd / 2 + .6), y0, H), (sx * (Wd / 2 + .6), y1, H), (0, y1, T), (0, y0, T)]
        u = [(0, 0), (L / 20, 0), (L / 20, 1), (0, 1)]
        b.face(q if sx > 0 else q[::-1], "zigzag", u if sx > 0 else u[::-1])
    for y, s in ((y0, -1), (y1, 1)):
        q = [(-Wd / 2, y, H), (Wd / 2, y, H), (0, y, T)]; b.face(q if s < 0 else q[::-1], "stone"); gothic(b, 0, y, 27, 5, 15, "y", s)
    n = 8
    for sx in (-1, 1):
        for i in range(n + 1):
            y = y0 + i * L / n
            b.box((sx * (Wd / 2 + 1.1), y, 0), (2.6, 2, H - 3), "stone"); pinnacle(b, sx * (Wd / 2 + 1.1), y, H - 3, 1.7, 13)
            if i < n:
                gothic(b, sx * Wd / 2, y + L / n / 2, 6, 4.4, 15, "x", sx)
                yy = y + L / n / 2; X = sx * (Wd / 2 + .3)  # Wimperge
                q = [(X, yy - 3.4, H - .5), (X, yy + 3.4, H - .5), (X, yy, H + 9)]
                b.face(q if sx > 0 else q[::-1], "stone"); b.face((q if sx < 0 else q[::-1]), "stone"); gothic(b, X, yy, H + .5, 2, 5, "x", sx)
    # Südturm
    tx, ty = Wd / 2 + 8, 6
    lv = [(0, 17), (18, 15.5), (36, 13.6), (54, 11.4), (70, 9)]
    for (z0, w0), (z1, w1) in zip(lv, lv[1:]):
        b.box((tx, ty, z0), (w0, w0, z1 - z0), "stone", taper=w1 / w0); b.box((tx, ty, z1 - .8), (w1 + 1, w1 + 1, .9), "stone")
        for s in (-1, 1):
            for o in (-.22, .22):
                wm = (w0 + w1) / 2
                gothic(b, tx + s * wm / 2 + s * .3, ty + o * wm, z0 + 3, wm * .2, (z1 - z0) * .75, "x", s); gothic(b, tx + o * wm, ty + s * wm / 2 + s * .3, z0 + 3, wm * .2, (z1 - z0) * .75, "y", s)
            for t in (-1, 1): pinnacle(b, tx + s * w0 * .5, ty + t * w0 * .5, z0, 2.6 - z0 * .012, (z1 - z0) * 1.35)
    b.lathe([(5.6, 70), (4.4, 84), (2.7, 104), (1.2, 124), (.25, 134), (.9, 134.6), (0, 137)], 8, "stone", (tx, ty, 0), pi / 8)
    for k in range(8):
        a = k * pi / 4 + pi / 8; pinnacle(b, tx + 5.6 * cos(a), ty + 5.6 * sin(a), 68, 1.3, 17)
        for zz in range(74, 126, 5):
            r = np.interp(zz, [70, 84, 104, 124], [5.6, 4.4, 2.7, 1.2]) + .25; b.box((tx + r * cos(a), ty + r * sin(a), zz), (.55, .55, .9), "stone", rz=a)
    # Heidentürme (Westfront)
    for sx in (-1, 1):
        x, y = sx * 12, y0 - 3
        b.box((x, y, 0), (9, 9, 30), "stone"); b.lathe([(4.8, 30), (4.5, 50), (5, 50.5), (0, 66)], 8, "stone", (x, y, 0), pi / 8)
        for z in (12, 22): gothic(b, x, y - 4.5, z, 2, 6, "y", -1)
        for k in range(8): a = k * pi / 4; gothic(b, x + 4.3 * cos(a), y + 4.3 * sin(a), 38, 1.2, 7, "x" if k % 4 == 0 else "y", 1 if cos(a) + sin(a) > 0 else -1)
    gothic(b, 0, y0, 1, 7, 13, "y", -1)
    b.obj("stephansdom", 30); export("stephansdom")


def riesenrad():
    b = B(); R, H = 30, 34.5
    for s in (-1, 1):
        for t in (-1, 1): b.tube((t * 17, s * 7, 0), (t * .6, s * 3.2, H), .55, .4, "redsteel", 6)
        for z in (9, 18, 26):
            k = 17 - (16.4) * z / H; yy = 7 - 3.8 * z / H; b.tube((-k, s * yy, z), (k, s * yy, z), .22, .22, "redsteel", 5)
    b.box((0, 0, 0), (44, 18, 1), "concrete"); b.box((0, -13, 0), (30, 8, 5), "plaster", top="roof")
    b.obj("Frame", 30)
    w = B(); n = 30
    for s in (-1, 1):
        for r in (R, R - 2.6):
            for i in range(n):
                a, c = 2 * pi * i / n, 2 * pi * (i + 1) / n; w.tube((r * cos(a), s * 1.9, r * sin(a)), (r * cos(c), s * 1.9, r * sin(c)), .2, .2, "redsteel", 5)
        for i in range(n):
            a = 2 * pi * i / n; w.tube((0, s * 2.6, 0), (R * cos(a), s * 1.9, R * sin(a)), .05, .05, "cable", 4)
            c = a + pi / n; w.tube((R * cos(a), s * 1.9, R * sin(a)), ((R - 2.6) * cos(c), s * 1.9, (R - 2.6) * sin(c)), .1, .1, "redsteel", 4)
    for i in range(n): a = 2 * pi * i / n; w.tube((R * cos(a), -1.9, R * sin(a)), (R * cos(a), 1.9, R * sin(a)), .13, .13, "redsteel", 4)
    w.tube((0, -3.6, 0), (0, 3.6, 0), 1.1, 1.1, "redsteel", 12)
    o = w.obj("Wheel", 30); o.location = (0, 0, H)
    c = B(); c.box((0, 0, -3.3), (4.4, 2.6, 2.5), "cabin", top="roof"); c.box((0, 0, -.8), (4.8, 3.0, .7), "roof", taper=.45)
    for s in (-1, 1): c.box((0, s * 1.32, -2.2), (3.9, .05, 1.1), "window")
    o = c.obj("Cabin", 30); o.location = (0, 0, 0)
    export("riesenrad")


def brandenburg():
    b = B(); xs = (-22.5, -15.2, -8.3, 8.3, 15.2, 22.5); H = 15.5
    for x in xs:
        for y in (-4.4, 4.4):
            b.box((x, y, 0), (2.9, 2.9, .5), "sandstone")
            pr = [(1.25, .5), (1.25, .8), (1.08, 1.0), (1.02, 6), (.90, H - 1.2), (.90, H - .9), (1.2, H - .5)]
            for k in range(len(pr) - 1):  # Kanneluren
                (r0, z0), (r1, z1) = pr[k], pr[k + 1]; n = 40
                fl = lambda r, i, z: r * (1 - (.055 if i % 2 and 1 < z < H - 1 else 0))
                for i in range(n):
                    A, C = 2 * pi * i / n, 2 * pi * (i + 1) / n
                    b.face([(x + fl(r0, i, z0) * cos(A), y + fl(r0, i, z0) * sin(A), z0), (x + fl(r0, i + 1, z0) * cos(C), y + fl(r0, i + 1, z0) * sin(C), z0),
                            (x + fl(r1, i + 1, z1) * cos(C), y + fl(r1, i + 1, z1) * sin(C), z1), (x + fl(r1, i, z1) * cos(A), y + fl(r1, i, z1) * sin(A), z1)], "sandstone",
                           [(A, z0), (C, z0), (C, z1), (A, z1)])
            b.box((x, y, H - .5), (2.7, 2.7, .5), "sandstone")
        b.box((x, 0, 0), (1.3, 7, H), "sandstone")
    b.box((0, 0, H), (50, 12.4, 2.2), "sandstone"); b.box((0, 0, H + 2.2), (51.4, 13.8, .5), "sandstone")
    for i in range(30):  # Triglyphen
        for s in (-1, 1):
            for o in (-.3, 0, .3): b.box((-24.2 + i * 48.4 / 29 + o, s * 6.25, H + .95), (.18, .2, 1.2), "sandstone")
    for s in (-1, 1): b.box((0, s * 7.1, H + 2.7), (52, .5, .35), "sandstone")
    b.box((0, 0, H + 2.7), (49, 11.6, 1.1), "sandstone"); b.box((0, 0, H + 3.8), (37, 10, 2.9), "sandstone"); b.box((0, 0, H + 6.7), (38, 11, .5), "sandstone")
    b.box((0, 0, H + 7.2), (13, 8.5, 1.4), "sandstone")
    for s in (-1, 1): b.box((0, s * 5.05, H + 4.3), (15, .15, 1.9), "sandstone")
    z = H + 8.6
    for i, x in enumerate((-3.1, -1.05, 1.05, 3.1)):  # Quadriga
        b.ell((x, -1.9, z + 2.15), (.5, 1.45, .62), "bronze"); b.tube((x, -3.0, z + 2.4), (x, -3.8, z + 3.9), .42, .24, "bronze"); b.ell((x, -4.15, z + 3.85), (.2, .55, .25), "bronze", 8, 5)
        for lx in (-.28, .28):
            b.tube((x + lx, -.9, z + 1.8), (x + lx, -.6, z), .2, .1, "bronze", 6); b.tube((x + lx, -2.9, z + 1.9), (x + lx, -3.3 - .3 * (lx > 0), z + .2 * (lx > 0)), .17, .09, "bronze", 6)
        b.tube((x, -.5, z + 2.4), (x, .1, z + 1.3), .15, .05, "bronze", 5)
    b.box((0, 1.6, z + .8), (2.6, 2.0, 1.2), "bronze")
    for s in (-1, 1): b.tube((s * 1.45, 1.6, z + .85), (s * 1.65, 1.6, z + .85), .85, .85, "bronze", 14)
    b.lathe([(.75, 1.9), (.5, 3.4), (.55, 4.2), (.2, 4.7), (.3, 5.0), (.28, 5.3), (0, 5.5)], 12, "bronze", (0, 1.6, z))
    for s in (-1, 1):
        q = [(s * .2, 1.9, z + 4.4), (s * 2.1, 2.4, z + 5.9), (s * 2.2, 2.5, z + 4.6), (s * .9, 2.1, z + 3.0)]; b.face(q, "bronze"); b.face(q[::-1], "bronze")
    b.tube((.9, 1.2, z + 2), (.9, 1.2, z + 7), .07, .07, "bronze", 6); b.ell((.9, 1.2, z + 7.2), (.6, .1, .6), "bronze", 10, 6)
    for s in (-1, 1):  # Torhäuser
        b.box((s * 34, 0, 0), (14, 15, 9), "sandstone"); b.box((s * 34, 0, 9), (15.5, 16.5, .8), "sandstone")
        for k in (-1, 1):
            q = [(s * 34 - 7.75, k * 8.25, 9.8), (s * 34 + 7.75, k * 8.25, 9.8), (s * 34, k * 8.25, 12.6)]; b.face(q if k < 0 else q[::-1], "sandstone")
            r = [(s * 34 + k * 7.75, -8.25, 9.8), (s * 34 + k * 7.75, 8.25, 9.8), (s * 34, 8.25, 12.6), (s * 34, -8.25, 12.6)]; b.face(r if k > 0 else r[::-1], "roof")
        for i in range(5):
            for k in (-1, 1): b.lathe([(.6, 0), (.5, 8.5), (.7, 9)], 16, "sandstone", (s * 34 - 6 + i * 3, k * 8, 0))
    b.obj("brandenburg", 30); export("brandenburg")


def tree(name, seed, H, spread, leaf, bark, ncards, size):
    r = np.random.default_rng(seed); b = B(); tips = []

    def br(p, d, L, rad, depth, v):
        p = np.array(p, float); seg = 4 if depth == 0 else 3
        for i in range(seg):
            q = p + d * L / seg; r1 = rad * (1 - .55 * (i + 1) / seg)
            if ncards > 100 or depth < 2: b.tube(p, q, rad * (1 - .55 * i / seg), r1, bark, (9 if depth == 0 else 5) if ncards > 100 else 4 - depth, v + i * L / seg / 2)
            if (depth == 0 and i >= 1) or (0 < depth < 2 and i >= 1):
                for _ in range(3 if depth == 0 else 2):
                    a = r.uniform(0, 2 * pi); up = r.uniform(.45, 1.0); nd = np.array([cos(a) * spread, sin(a) * spread, up]); nd /= np.linalg.norm(nd)
                    br(q, nd, L * r.uniform(.42, .6), r1 * .6, depth + 1, 0)
            if depth >= 1: tips.append(q)
            p = q; d = d + r.normal(0, .09, 3); d[2] += .05; d /= np.linalg.norm(d)
        tips.append(p)
    br((0, 0, -.2), np.array([0, 0, 1.]), H * .62, H * .030, 0, 0)
    o1 = b.obj("Trunk", 60); T = np.array(tips); c = T.mean(0); c[2] -= H * .1
    l = B()
    for k in range(ncards):
        t = T[r.integers(len(T))] + r.normal(0, size * .22, 3); s = size * r.uniform(.75, 1.2)
        d = t - c; d /= np.linalg.norm(d) + 1e-6; up = d * .6 + r.normal(0, .45, 3) + (0, 0, .25); up /= np.linalg.norm(up)
        e = np.cross(up, r.normal(0, 1, 3)); e /= np.linalg.norm(e)
        q = [t - e * s / 2 - up * s * .4, t + e * s / 2 - up * s * .4, t + e * s / 2 + up * s * .6, t - e * s / 2 + up * s * .6]
        ns = []
        for v in q: m = v - c; m = m / (np.linalg.norm(m) + 1e-6) + (0, 0, .25); ns.append(tuple(m / np.linalg.norm(m)))
        l.face(q, leaf, [(0, 0), (1, 0), (1, 1), (0, 1)], ns)
    l.obj("Leaves"); export(name)


def trees():
    for nm, seed, H, sp, lf, bk in (("tree_plane", 4, 13, .95, "leaf_plane", "bark_plane"), ("tree_plane2", 11, 11, .85, "leaf_plane", "bark_plane"), ("tree_oak", 21, 10.5, 1.0, "leaf_oak", "bark")):
        reset(); tree(nm, seed, H, sp, lf, bk, 210, 2.9)
        reset(); tree(nm + "_lo", seed, H, sp, lf, bk, 46, 5.2)


def mountains(name, seed, h, snow, rocky):
    r = np.random.default_rng(seed); N, M = 340, 46
    def ridged(u, v):
        t = np.zeros_like(u); a, f = 1., 1.; rr = np.random.default_rng(seed)
        for o in range(7):
            g = rr.random((64, 64)); x, y = u * f * 3.4 % 64, v * f * 3.4 % 64; i, j = x.astype(int), y.astype(int); fx, fy = x - i, y - j
            fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy); i1, j1 = (i + 1) % 64, (j + 1) % 64
            n = (g[i, j] * (1 - fx) + g[i1, j] * fx) * (1 - fy) + (g[i, j1] * (1 - fx) + g[i1, j1] * fx) * fy
            t += a * (1 - abs(2 * n - 1)) ** (1.25 if rocky else 1); a *= .43; f *= 2.03
        return t / 1.9
    A = np.linspace(-1.25, 1.25, N); D = np.linspace(0, 1, M); u, v = np.meshgrid(A * 3, D * 1.4, indexing="ij")
    z = ridged(u + 9, v + 3) * (np.clip(D * 1.25, 0, 1) ** 1.25)[None] * (np.cos(A / 1.25 * pi / 2) ** .35)[:, None]
    z = z / z.max() * h * (1.0)
    dist = 1700 + D * 1500; X = np.sin(A)[:, None] * dist; Y = np.cos(A)[:, None] * dist
    gz = np.hypot(*np.gradient(z)); nz = r.random(z.shape)
    rock, dry, sn = np.array((.27, .235, .205)), np.array((.36, .30, .22)), np.array((.86, .89, .94))
    if not rocky: rock, dry = np.array((.075, .12, .045)), np.array((.10, .155, .055))
    k = np.clip((z / h - .25) * 2.5 + (nz - .5) * .3, 0, 1)[..., None]; c = dry * (1 - k) + rock * k
    if snow:
        s = np.clip((z / h - .58) * 7 - gz / gz.mean() * .55 + (nz - .5) * .8 + .4, 0, 1)[..., None]; c = c * (1 - s) + sn * s
    c = c * (.85 + .3 * nz[..., None])
    b = B(); P = np.dstack([X, Y, z - 12]); b.grid(P.tolist(), (np.dstack([X, Y]) / 90).tolist(), "mountain", flip=False, col=c.tolist())
    b.obj(name, 180); export(name)


def street():
    b = B()  # Laterne: Ausleger zeigt nach +x
    b.lathe([(.16, 0), (.16, .9), (.085, 1.1), (.055, 8.6)], 8, "pole"); p = (0, 0, 8.6)
    for q in ((.5, 0, 9.15), (1.4, 0, 9.4), (2.5, 0, 9.45)): b.tube(p, q, .05, .045, "pole", 6); p = q
    b.box((2.75, 0, 9.38), (.9, .3, .12), "pole"); b.box((2.78, 0, 9.35), (.75, .24, .04), "lamp"); b.obj("lamp", 40); export("lamp")
    reset(); b = B(); W, H = 10.6, 7.2  # Startbrücke
    def truss(p, q, s=.55):
        p, q = np.array(p, float), np.array(q, float); d = q - p; L = np.linalg.norm(d); d /= L
        u = np.array([0, 1., 0]); w = np.cross(d, u); C = [(a * u + e * w) * s / 2 for a, e in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for c in C: b.tube(p + c, q + c, .05, .05, "metal", 6)
        n = int(L / s)
        for i in range(n):
            for k in range(4): b.tube(p + C[k] + d * L * i / n, p + C[(k + 1) % 4] + d * L * (i + 1) / n, .022, .022, "metal", 4)
    for s in (-1, 1): truss((s * W, 0, 0), (s * W, 0, H + .9)); b.box((s * W, 0, 0), (1.4, 1.4, .5), "concrete")
    truss((-W, 0, H), (W, 0, H)); truss((-W, 0, H + 1.5), (W, 0, H + 1.5))
    for s in (-1, 1):
        q = [(-8, s * .42, H - .2), (8, s * .42, H - .2), (8, s * .42, H + 1.8), (-8, s * .42, H + 1.8)]
        b.face(q if s < 0 else q[::-1], "startpanel", [(0, 0), (1, 0), (1, 1), (0, 1)] if s < 0 else [(1, 1), (0, 1), (0, 0), (1, 0)])
    b.box((0, 0, H - .2), (16, .8, 2), "black"); b.obj("gantry", 40); export("gantry")


ALL = dict(azadi=azadi, milad=milad, fernsehturm=fernsehturm, stephansdom=stephansdom, riesenrad=riesenrad, brandenburg=brandenburg, trees=trees, street=street,
           alborz=lambda: mountains("alborz", 5, 760, True, True), wienerwald=lambda: mountains("wienerwald", 8, 230, False, False))
if __name__ == "__main__":
    for k in (sys.argv[1].split(",") if len(sys.argv) > 1 else ALL):
        reset(); ALL[k]()
