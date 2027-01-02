"""Baut den Hubschrauber als GLB. Aufruf: python heli.py
Blender-Achsen: Nase zeigt nach +y, z oben. Maße in Metern."""
import bpy, sys, os
import numpy as np
from math import sin, cos, pi, radians
from scipy.interpolate import PchipInterpolator as Pchip
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from models import B, reset, export

S = np.array([  # y, z der Gürtellinie, halbe Breite, Höhe darüber, Höhe darunter
    (-7.0, 1.98, .11, .14, .12), (-5.5, 1.88, .165, .20, .18), (-3.4, 1.75, .25, .34, .26), (-2.7, 1.64, .42, .58, .40), (-2.0, 1.50, .70, .88, .62),
    (-1.2, 1.38, .93, 1.07, .80), (-.4, 1.34, 1.0, 1.13, .86), (.6, 1.33, 1.0, 1.14, .87), (1.4, 1.31, .97, 1.08, .83), (1.9, 1.27, .90, .95, .76),
    (2.4, 1.19, .78, .70, .62), (2.8, 1.11, .58, .42, .44), (3.04, 1.06, .34, .21, .25), (3.15, 1.04, .03, .02, .02)])
F = [Pchip(S[:, 0], S[:, i]) for i in range(1, 5)]
Y = sorted(set([*np.linspace(-7, -2.7, 14), *np.linspace(-2.4, 3.15, 30).round(3), -.95, .12, .28, 1.22, 1.38, 2.62, 3.12]))
T = [0, 2.2, 10, 20, 30, 40, 48, 56, 64, 72, 80, 88, 93, 99, 106, 115, 124, 134, 145, 157, 168, 180]


def pt(y, t, s, grow=0.0):
    zc, w, hu, hd = (f(y) for f in F)
    a = radians(t); e = 2 / 2.55
    c, q = cos(a), sin(a)
    return (s * (w + grow) * abs(q) ** e, y, zc + ((hu if c > 0 else hd) + grow) * np.sign(c) * abs(c) ** e)


def mat(y, t):
    if 1.38 <= y < 2.62 and 2.2 <= t < 80: return "m_glass"
    if .28 <= y < 1.22 and 40 <= t < 88: return "m_glass"
    if -.95 <= y < .12 and 40 <= t < 88: return "m_glass"
    if 2.0 <= y < 2.8 and 115 <= t < 145: return "m_glass"
    if 93 <= t < 99: return "m_accent"
    return "m_paint" if t < 93 else "m_white"


def hull():
    b = B()
    for s in (-1, 1):
        for i in range(len(Y) - 1):
            for j in range(len(T) - 1):
                y0, y1, t0, t1 = Y[i], Y[i + 1], T[j], T[j + 1]
                q = [pt(y0, t0, s), pt(y1, t0, s), pt(y1, t1, s), pt(y0, t1, s)]
                b.face(q if s > 0 else q[::-1], mat((y0 + y1) / 2, (t0 + t1) / 2))
    b.obj("Hull", 50)
    b = B()
    # Triebwerkshaube
    C = np.array([(1.25, .05, .02), (.9, .34, .16), (.4, .50, .33), (-.4, .56, .44), (-1.3, .52, .40), (-2.1, .38, .26), (-2.7, .16, .10)])[::-1]
    fw, fh = Pchip(C[:, 0], C[:, 1]), Pchip(C[:, 0], C[:, 2]); ys = np.linspace(-2.7, 1.25, 22); ta = np.linspace(-95, 95, 21)
    top = lambda y: float(F[0](y) + F[2](y)) - .12
    P = [[(fw(y) * sin(radians(t)), y, top(y) + .12 + (fh(y)) * (cos(radians(t)) * 1.0) - .0) for t in ta] for y in ys]
    b.grid(P, [[(0, 0)] * 21] * 22, "m_paint")
    for s in (-1, 1):
        b.tube((s * .40, -1.3, 2.62), (s * .62, -2.15, 2.68), .15, .17, "m_chrome", 14)
        b.tube((s * .405, -1.35, 2.62), (s * .605, -2.10, 2.677), .13, .14, "m_black", 14)
        b.box((s * .50, .15, 2.55), (.12, .5, .2), "m_black")
    b.lathe([(.20, 2.75), (.15, 2.95), (.085, 3.0), (.085, 3.36)], 16, "m_trim", (0, -.35, 0))
    # Kufen
    for s in (-1, 1):
        x = s * 1.12
        pts = [(x, 2.25, .36), (x, 2.05, .16), (x, 1.75, .06), (x, -1.75, .06)]
        for p, q in zip(pts, pts[1:]): b.tube(p, q, .05, .05, "m_trim", 10)
        b.ell((x, -1.75, .06), (.05, .05, .05), "m_trim")
        for y in (1.05, -1.0):
            arc = [(s * (.45 + .67 * sin(u * pi / 2)), y, .08 + .5 * cos(u * pi / 2)) for u in np.linspace(0, 1, 6)]
            for p, q in zip(arc, arc[1:]): b.tube(p, q, .04, .04, "m_trim", 8)
    # Leitwerk: Höhenflosse mit Endscheiben, Seitenflosse
    b.box((0, -5.7, 1.93), (2.5, .5, .05), "m_paint")
    for s in (-1, 1): b.box((s * 1.25, -5.75, 1.62), (.05, .75, .72), "m_accent", taper=.92)
    def fin(y0, z0, y1, z1, c0, c1, th=.07):
        a = [(-th, y0 - c0 / 2, z0), (-th, y0 + c0 / 2, z0), (-th * .5, y1 + c1 / 2, z1), (-th * .5, y1 - c1 / 2, z1)]; c = [(-x, y, z) for x, y, z in a]
        m = "m_accent"
        for q in ([a[0], a[3], a[2], a[1]], [c[0], c[1], c[2], c[3]], [a[1], a[2], c[2], c[1]], [a[0], c[0], c[3], a[3]], [a[3], c[3], c[2], a[2]], [a[0], a[1], c[1], c[0]]): b.face(q, m)
    fin(-6.75, 1.95, -7.45, 3.35, 1.1, .6); fin(-6.8, 1.95, -7.15, 1.2, .8, .4)
    # Innenraum
    b.box((0, 2.05, .95), (1.1, .5, .45), "m_black"); b.box((0, 0, .62), (1.5, 3.2, .08), "m_black")
    for s in (-1, 1):
        for y in (.95, -.3):
            b.box((s * .42, y, .75), (.5, .5, .32), "m_interior"); b.box((s * .42, y - .28, 1.0), (.5, .14, .8), "m_interior"); b.box((s * .42, y - .28, 1.82), (.28, .1, .2), "m_interior")
    b.ell((1.27, -5.45, 1.98), (.05, .07, .05), "m_green"); b.ell((-1.27, -5.45, 1.98), (.05, .07, .05), "m_red")
    b.ell((0, -7.5, 3.36), (.06, .06, .06), "m_beacon"); b.ell((0, 2.3, .55), (.13, .16, .1), "m_headlight")
    b.obj("Parts", 35)


def blade(b, a, r0, r1, c, mat, tip, z=0.0, droop=.14, tw=.10, n=9):
    d, e = np.array((cos(a), sin(a), 0)), np.array((-sin(a), cos(a), 0))
    R = np.linspace(r0, r1, n); up = np.array((0, 0, 1.))
    sec = [(-.5, 0), (-.2, .07), (.25, .075), (.5, 0), (.25, -.03), (-.2, -.03)]
    ring = []
    for r in R:
        k = (r - r0) / (r1 - r0); t = tw * (1 - k)
        ring.append([d * r + (e * cos(t) + up * sin(t)) * u * c + up * (v * c + z - droop * k * k) for u, v in sec])
    for i in range(n - 1):
        m = tip if i >= n - 2 else mat
        for j in range(6):
            b.face([ring[i][j], ring[i + 1][j], ring[i + 1][(j + 1) % 6], ring[i][(j + 1) % 6]][::-1], m)
    b.face(ring[-1][::-1], tip)


def rotors():
    b = B()
    for k in range(4):
        a = k * pi / 2 + .3; blade(b, a, .75, 5.1, .30, "m_blade", "m_tip")
        b.tube((0, 0, 0), (cos(a) * .85, sin(a) * .85, 0), .07, .05, "m_chrome", 8)
    b.lathe([(0, -.1), (.2, -.1), (.22, .03), (.15, .13), (0, .16)], 18, "m_trim")
    o = b.obj("Rotor", 40); o.location = (0, -.35, 3.36)
    b = B()
    for k in range(4): blade(b, k * pi / 2, .1, .92, .15, "m_blade", "m_tip", droop=0, n=5)
    b.lathe([(0, -.08), (.08, -.08), (.08, .08), (0, .08)], 10, "m_chrome")
    o = b.obj("TailRotor", 40); o.rotation_euler = (0, pi / 2, 0); o.location = (.24, -7.2, 2.62)


reset(); hull(); rotors(); export("heli")
