"""Erzeugt alle Geräusche und die Musik synthetisch. Aufruf: python audio.py"""
import os, subprocess
import numpy as np
from scipy import signal as sg
from scipy.io import wavfile
SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
r = np.random.default_rng(1)


def wav(x, n, g=.9):
    x = x / (np.abs(x).max() + 1e-9) * g; wavfile.write(f"{OUT}/{n}.wav", SR, (x * 32767).astype(np.int16))


def loopnoise(n, lo, hi, tilt=1.):
    f = np.fft.rfftfreq(n, 1 / SR); a = np.where((f > lo) & (f < hi), 1 / np.maximum(f, 20) ** tilt, 0)
    return np.fft.irfft(a * np.exp(2j * np.pi * r.random(len(f))), n)


def engine(rpm, name, bright):
    n = SR * 2; t = np.arange(n) / SR; cyc = round(rpm / 120 * 2) / 2  # 4-Takt-Zyklen je Sekunde
    x = np.zeros(n); N = int(cyc * 2); cl = n / N
    for c in range(N):  # einzelne Zündungen, leicht ungleichmäßig, 8 Zylinder
        for k in range(8):
            p = (c + k / 8) * cl + [0, 3, -5, 2, 4, -3, 1, -2][k] * cl / 900; a = [1, .82, .93, .76, 1, .86, .9, .8][k]
            L = int(cl / 8 * 2.4); e = np.arange(L) / SR
            pulse = a * np.exp(-e * (190 + bright * 500)) * np.sin(2 * np.pi * (78 + bright * 95) * e + .2) + a * .35 * r.standard_normal(L) * np.exp(-e * 900)
            np.add.at(x, (int(p) + np.arange(L)) % n, pulse)
    X = np.fft.rfft(x); f = np.fft.rfftfreq(n, 1 / SR)
    res = sum(g / (1 + ((f - c) / w) ** 2) for c, w, g in ((95, 45, 1.3), (210, 80, 1.), (430, 130, .8), (900, 300, .5 * (1 + bright)), (2100, 700, .28 * bright), (3600, 1200, .12 * bright)))
    x = np.fft.irfft(X * res, n); x /= np.abs(x).max(); x = np.tanh(x * 2.6) + loopnoise(n, 300, 5000, .6) / 1e0 * 0
    X = np.fft.rfft(x); X[f < 35] = 0; X *= 1 / (1 + (f / (3200 + 4000 * bright)) ** 4); wav(np.fft.irfft(X, n), name, .8)


engine(1800, "engine_low", .15); engine(4200, "engine_mid", .55); engine(7000, "engine_high", 1.)
n = SR * 2; t = np.arange(n) / SR
wav(loopnoise(n, 60, 2500, .9) * (1 + .25 * np.sin(2 * np.pi * t)), "wind", .7)
wav(loopnoise(n, 30, 900, .7), "road", .7)
sq = np.zeros(n)
for f0, a in ((820, 1), (1130, .7), (1610, .45), (2240, .2)):
    fm = loopnoise(n, .5, 30, .6); fm /= np.abs(fm).max(); ph = np.cumsum(f0 * (1 + .05 * fm)) / SR; ph *= round(ph[-1]) / ph[-1]; sq += a * sg.sawtooth(2 * np.pi * ph, .5)
ns = loopnoise(n, 700, 5000, .3); wav(sq * .5 + ns / np.abs(ns).max() * 1.6, "skid", .7)
T = lambda s: np.arange(int(SR * s)) / SR
e = T(.9); no = r.standard_normal(len(e)); x = sg.lfilter(*sg.butter(2, 900 / (SR / 2)), no) * np.exp(-e * 9) * 3 + np.sin(2 * np.pi * 62 * np.exp(-e * 3) * e) * np.exp(-e * 8) * 1.3
for f0 in (523, 811, 1370, 2210): x += .12 * np.sin(2 * np.pi * f0 * e) * np.exp(-e * 14)
wav(np.tanh(x * 1.5), "crash")
e = T(1.5); no = r.standard_normal(len(e)); b = np.zeros(len(e)); lp = 0; fc = 300 + 3800 * np.minimum(1, e * 2.2) * np.exp(-e * .9)
for i in range(len(e)): k = 1 - np.exp(-2 * np.pi * fc[i] / SR); lp += k * (no[i] - lp); b[i] = lp
wav((b * 1.4 + .3 * sg.sawtooth(2 * np.pi * np.cumsum(70 + 160 * np.minimum(1, e * 1.5)) / SR) * .6) * np.minimum(1, e * 12) * np.minimum(1, (1.5 - e) * 2.5), "boost")
for nm, f0, d in (("beep", 440, .35), ("go", 880, .9)):
    e = T(d); wav((np.sin(2 * np.pi * f0 * e) + .3 * np.sin(4 * np.pi * f0 * e)) * np.minimum(1, e * 200) * np.minimum(1, (d - e) * 14), nm, .6)
e = T(.07); wav(np.sin(2 * np.pi * 1500 * e) * np.exp(-e * 70), "click", .5)


def notes(fs, d, step): 
    x = np.zeros(int(SR * (step * len(fs) + d)))
    for i, f0 in enumerate(fs): e = T(d); k = int(SR * step * i); x[k:k + len(e)] += (np.sin(2 * np.pi * f0 * e) + .4 * np.sin(4 * np.pi * f0 * e)) * np.exp(-e * 7)
    return x
wav(notes([659, 784, 988, 1319], .5, .08), "correct", .6); wav(notes([311, 233], .5, .16), "wrong", .6)


def music(name, bpm, root, scale, prog, seed, swing=0.):
    rr = np.random.default_rng(seed); st = 60 / bpm / 4; bars = 16; N = int(round(SR * st * 16 * bars)); L, R = np.zeros(N), np.zeros(N)
    hz = lambda d, o=0: root * 2 ** (((scale[d % len(scale)]) + 12 * (d // len(scale) + o)) / 12)

    def put(x, pos, g=1., pan=0.):
        i = (int(pos * SR) + np.arange(len(x))) % N; np.add.at(L, i, x * g * (1 - max(0, pan))); np.add.at(R, i, x * g * (1 + min(0, pan)))
    e = T(.32); kick = np.sin(2 * np.pi * (46 * e + 9 * (1 - np.exp(-e * 32)))) * np.exp(-e * 9) + .2 * np.exp(-e * 400)
    e = T(.24); sn = sg.lfilter(*sg.butter(2, [900 / (SR / 2), 9000 / (SR / 2)], "band"), r.standard_normal(len(e))) * np.exp(-e * 17) + .5 * np.sin(2 * np.pi * 185 * e) * np.exp(-e * 24)
    e = T(.06); hh = sg.lfilter(*sg.butter(2, 7500 / (SR / 2), "high"), r.standard_normal(len(e))) * np.exp(-e * 70)
    e = T(.25); ho = sg.lfilter(*sg.butter(2, 7000 / (SR / 2), "high"), r.standard_normal(len(e))) * np.exp(-e * 14)

    def syn(f0, d, cut, det=.006, dec=3.):
        e = T(d); x = sum(sg.sawtooth(2 * np.pi * f0 * (1 + k * det) * e + k) for k in (-1, 0, 1)) / 3
        return sg.lfilter(*sg.butter(2, min(.95, cut / (SR / 2))), x) * np.exp(-e * dec) * np.minimum(1, e * 300) * np.minimum(1, (d - e) * 60)
    mel = [[(rr.integers(4, 12)) if rr.random() < .5 else None for _ in range(16)] for _ in range(2)]
    side = np.ones(N)
    for bar in range(bars):
        c = prog[bar % len(prog)]; full = bar >= 4
        for s in range(16):
            p = (bar * 16 + s + (swing if s % 2 else 0)) * st
            if s % 4 == 0 and (full or bar % 4 != 3 or s < 8):
                put(kick, p, .95); i = int(p * SR); m = int(.2 * SR); q = (i + np.arange(m)) % N; side[q] = np.minimum(side[q], .35 + .65 * np.arange(m) / m)
            if s in (4, 12): put(sn, p, .42)
            put(hh, p, .16 + .1 * (s % 4 == 2), .3 if s % 2 else -.3)
            if s % 4 == 2 and full: put(ho, p, .13)
            if s % 2 == 0 or s in (3, 11): put(syn(hz(c, -1 if s % 8 != 6 else 0), st * 1.7, 420 + 260 * (bar % 4)), p, .50)
            m = mel[(bar // 2) % 2][s]
            if bar >= 4 and m is not None: x = syn(hz(c + m, 1), st * 2.5, 2600, .004, 7); put(x, p, .17, -.4); put(x, p + st * 3, .07, .6); put(x, p + st * 6, .035, -.6)
        if bar % 2 == 0 or True:
            for k, d in enumerate((0, 2, 4)):
                e = T(st * 16); x = sum(sg.sawtooth(2 * np.pi * hz(c + d, 1) * (1 + z) * e) for z in (-.004, .005)); x = sg.lfilter(*sg.butter(2, (700 + 90 * bar) / (SR / 2)), x) * np.minimum(1, e * 8) * np.minimum(1, (e[-1] - e) * 20)
                put(x, bar * 16 * st, .085, (k - 1) * .6)
    L *= .4 + .6 * side; R *= .4 + .6 * side; x = np.stack([L, R], 1); x = np.tanh(x / np.abs(x).max() * 1.9) * .85
    wavfile.write(f"/tmp/{name}.wav", SR, (x * 32767).astype(np.int16)); subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f"/tmp/{name}.wav", "-c:a", "libvorbis", "-q:a", "3", f"{OUT}/{name}.ogg"], check=True)


music("music_tehran", 124, 73.42, [0, 1, 4, 5, 7, 8, 10], [0, 0, 1, 0, 3, 1, 0, 0], 3)
music("music_vienna", 116, 65.41, [0, 2, 3, 5, 7, 8, 11], [0, 5, 3, 4], 5, .18)
music("music_berlin", 130, 55.0, [0, 2, 3, 5, 7, 8, 10], [0, 0, 5, 6], 9)

# ---------------------------------------------------------------- Hubschrauber
def heli():
    n = SR * 2; t = np.arange(n) / SR; x = np.zeros(n); N = 52  # 26 Blattschläge je Sekunde
    for k in range(N):
        p = int(k * n / N); L = int(SR * .05); e = np.arange(L) / SR; a = [1, .9, .96, .86][k % 4]
        s = a * np.exp(-e * 85) * (np.sin(2 * np.pi * 62 * e) + .5 * np.sin(2 * np.pi * 118 * e + .5)) + a * .25 * r.standard_normal(L) * np.exp(-((e - .008) / .007) ** 2)
        np.add.at(x, (p + np.arange(L)) % n, s)
    x /= np.abs(x).max()
    air = loopnoise(n, 120, 3000, .8); air /= np.abs(air).max(); x = x + air * (.35 + .25 * np.cos(2 * np.pi * 26 * t))
    x += .035 * np.sin(2 * np.pi * 2310 * t) + .02 * np.sin(2 * np.pi * 3466 * t) + .05 * np.sin(2 * np.pi * 693 * t)
    wav(np.tanh(x * 1.3), "heli", .8)


heli()
