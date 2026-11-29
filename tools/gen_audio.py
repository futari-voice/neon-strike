# -*- coding: utf-8 -*-
# BGMと効果音をプログラムで合成する（numpy + scipy）→ WAV / OGG
import numpy as np, os, subprocess, wave
from scipy import signal

SR = 44100
OUT = "/home/claude/game/audio"
os.makedirs(OUT + "/sfx", exist_ok=True)
os.makedirs(OUT + "/music", exist_ok=True)
rng = np.random.default_rng(42)


# ============================================================ 基本の道具
def t_(dur):
    return np.arange(int(SR * dur)) / SR


def noise(dur):
    return rng.uniform(-1, 1, int(SR * dur))


def env_exp(dur, tau, attack=0.001):
    t = t_(dur)
    e = np.exp(-t / tau)
    a = int(SR * attack)
    if a > 0:
        e[:a] *= np.linspace(0, 1, a)
    return e


def adsr(n, a, d, s, r, sus_len=None):
    a, d, r = int(a * SR), int(d * SR), int(r * SR)
    if sus_len is None:
        sus_len = max(0, n - a - d - r)
    e = np.concatenate([np.linspace(0, 1, max(a, 1)), np.linspace(1, s, max(d, 1)), np.full(sus_len, s), np.linspace(s, 0, max(r, 1))])
    if len(e) < n:
        e = np.pad(e, (0, n - len(e)))
    return e[:n]


def filt(x, kind, f, order=2):
    if kind == "bp":
        sos = signal.butter(order, [max(20, f[0]), min(SR / 2 - 100, f[1])], btype="band", fs=SR, output="sos")
    else:
        sos = signal.butter(order, min(max(20, f), SR / 2 - 100), btype=kind, fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def sine(freq, dur, phase=0.0):
    t = t_(dur)
    if np.ndim(freq) == 0:
        return np.sin(2 * np.pi * freq * t + phase)
    ph = 2 * np.pi * np.cumsum(freq[: len(t)]) / SR
    return np.sin(ph + phase)


def saw(freq, dur):
    t = t_(dur)
    if np.ndim(freq) == 0:
        p = (freq * t) % 1.0
    else:
        p = np.cumsum(freq[: len(t)]) / SR % 1.0
    return 2 * p - 1


def square(freq, dur, pw=0.5):
    t = t_(dur)
    return np.where((freq * t) % 1.0 < pw, 1.0, -1.0)


def reverb_ir(dur, decay, lp=6000, stereo=False):
    n = int(SR * dur)
    ch = []
    for _ in range(2 if stereo else 1):
        ir = rng.normal(0, 1, n) * np.exp(-np.arange(n) / SR / decay)
        ir = filt(ir, "low", lp)
        ir[: int(0.01 * SR)] *= np.linspace(0, 1, int(0.01 * SR))
        ch.append(ir / np.sqrt(np.sum(ir ** 2)))
    return ch


def reverb(x, dur=1.2, decay=0.35, mix=0.25, lp=6000):
    ir = reverb_ir(dur, decay, lp)[0]
    wet = signal.fftconvolve(x, ir)[: len(x) + len(ir) - 1]
    out = np.zeros(len(wet))
    out[: len(x)] += x
    return out * (1 - mix * 0.3) + wet * mix


def mix(*xs):
    n = max(len(x) for x in xs)
    out = np.zeros(n)
    for x in xs:
        out[: len(x)] += x
    return out


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def softclip(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def fade_out(x, sec=0.01):
    n = min(len(x), int(sec * SR))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def mixat(dst, src, pos_sec, gain=1.0):
    i = int(pos_sec * SR)
    if i >= len(dst):
        return dst
    n = min(len(src), len(dst) - i)
    dst[i:i + n] += src[:n] * gain
    return dst


def write_wav(path, x, stereo=False):
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(2 if stereo else 1)
        w.setsampwidth(2)
        w.setframerate(SR)
        if stereo:
            w.writeframes(np.stack([data[0], data[1]], axis=1).tobytes())
        else:
            w.writeframes(data.tobytes())


def sfx(name, x, peak=0.89):
    x = fade_out(norm(x, peak), 0.005)
    write_wav(f"{OUT}/sfx/{name}.wav", x)


def music(name, L, R, q=5):
    tmp = f"/tmp/{name}.wav"
    m = max(np.max(np.abs(L)), np.max(np.abs(R))) + 1e-9
    write_wav(tmp, np.stack([L / m * 0.9, R / m * 0.9]), stereo=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), f"{OUT}/music/{name}.ogg"], check=True)


# ============================================================ 効果音
def metal_ring(dur, freqs, tau):
    out = np.zeros(int(SR * dur))
    for f, a in freqs:
        out += a * sine(f, dur) * env_exp(dur, tau)
    return out


def gunshot(body_lp, body_tau, thump_f, thump_tau, crack, tail_dur, tail_mix, echo=0.0, dur=None, seed=0):
    global rng
    rng = np.random.default_rng(seed)
    dur = dur or (tail_dur + 0.2)
    n = int(SR * dur)
    x = np.zeros(n)
    # 1) パンッという立ち上がり
    c = filt(noise(0.006), "high", 2500) * crack
    x = mixat(x, c, 0)
    # 2) 爆発の本体
    b = filt(noise(0.5), "bp", (180, body_lp)) * env_exp(0.5, body_tau, 0.0008)
    x = mixat(x, b, 0.001, 1.0)
    # 3) おなかにひびく低い音
    tf = np.linspace(thump_f * 1.8, thump_f, int(SR * 0.3))
    th = sine(tf, 0.3) * env_exp(0.3, thump_tau, 0.001)
    x = mixat(x, th, 0.0, 1.2)
    # 4) 金属のメカ音
    x = mixat(x, metal_ring(0.15, [(2900, 0.15), (4100, 0.1), (5300, 0.06)], 0.03), 0.004)
    x = softclip(x * 1.4, 2.0)
    # 5) 街にひびく残響
    ir = reverb_ir(tail_dur, tail_dur / 4, 3500)[0]
    wet = signal.fftconvolve(x, ir)[:n]
    x = x + wet * tail_mix
    if echo > 0:
        for k, d in enumerate([0.23, 0.47]):
            e = filt(np.roll(x, int(d * SR)), "low", 1800) * echo * (0.6 ** k)
            e[: int(d * SR)] = 0
            x = x + e
    return x


def gen_sfx():
    for i in range(3):
        sfx(f"ar_shot_{i}", gunshot(5200, 0.045, 85, 0.06, 0.9, 0.9, 0.35, dur=0.7, seed=10 + i))
    sfx("shotgun_shot", gunshot(3200, 0.11, 60, 0.12, 1.0, 1.4, 0.45, echo=0.25, dur=1.4, seed=21))
    sfx("sniper_shot", gunshot(4500, 0.09, 55, 0.15, 1.2, 2.2, 0.55, echo=0.45, dur=2.4, seed=31))
    for i in range(3):
        d = gunshot(4200, 0.05, 80, 0.06, 0.7, 1.0, 0.5, dur=0.9, seed=40 + i)
        sfx(f"bot_shot_{i}", filt(d, "low", 3200), 0.7)
    d = gunshot(3000, 0.1, 60, 0.12, 0.8, 1.4, 0.5, dur=1.3, seed=50)
    sfx("bot_shotgun", filt(d, "low", 2600), 0.75)
    d = gunshot(4000, 0.09, 55, 0.15, 1.0, 2.2, 0.6, echo=0.4, dur=2.3, seed=51)
    sfx("bot_sniper", filt(d, "low", 3000), 0.8)

    # ナイフ：シュッ
    n = noise(0.28)
    f = np.linspace(900, 4500, len(n))
    sw = np.zeros(len(n))
    for k in range(0, len(n), 512):
        sw[k:k + 512] = filt(n[k:k + 512], "bp", (f[k] * 0.6, f[k] * 1.4))
    sfx("knife_swing", sw * np.sin(np.linspace(0, np.pi, len(n))) ** 2, 0.7)
    sfx("knife_hit", mix(filt(noise(0.12), "bp", (200, 2500)) * env_exp(0.12, 0.025), metal_ring(0.3, [(1800, 0.5), (2650, 0.35), (4100, 0.2)], 0.07)), 0.85)

    # リロードの部品
    def click(seed, f1=2200, f2=3800, tau=0.012, body=0.5):
        global rng
        rng = np.random.default_rng(seed)
        x = filt(noise(0.06), "bp", (800, 7000)) * env_exp(0.06, tau) * body
        return mix(x, metal_ring(0.08, [(f1, 0.35), (f2, 0.2)], tau * 1.6))

    def slide(dur, f0, f1, seed):
        global rng
        rng = np.random.default_rng(seed)
        n = noise(dur)
        out = np.zeros(len(n))
        fs = np.linspace(f0, f1, len(n))
        for k in range(0, len(n), 512):
            out[k:k + 512] = filt(n[k:k + 512], "bp", (fs[k] * 0.7, fs[k] * 1.3))
        return out * np.sin(np.linspace(0, np.pi, len(n))) * 0.5

    x = np.zeros(int(SR * 2.0))
    x = mixat(x, click(1, 1900, 3100, body=0.8), 0.15)            # マガジンを外す
    x = mixat(x, slide(0.18, 1200, 600, 2), 0.2)
    x = mixat(x, slide(0.25, 600, 1400, 3), 0.95)                  # 入れる
    x = mixat(x, click(4, 2400, 3600, body=1.0), 1.22)
    x = mixat(x, click(5, 2000, 3300), 1.55)                       # チャージングハンドル
    x = mixat(x, slide(0.12, 1500, 2500, 6), 1.58)
    x = mixat(x, click(7, 2600, 4200, body=0.9), 1.72)
    sfx("ar_reload", reverb(x, 0.4, 0.08, 0.15)[: len(x)], 0.75)

    pump = np.zeros(int(SR * 0.45))
    pump = mixat(pump, slide(0.12, 900, 500, 8), 0.0)
    pump = mixat(pump, click(9, 1500, 2600, body=1.0), 0.11)
    pump = mixat(pump, slide(0.12, 500, 1100, 10), 0.2)
    pump = mixat(pump, click(11, 1800, 3000, body=1.0), 0.31)
    sfx("shotgun_pump", pump, 0.75)
    x = np.zeros(int(SR * 2.4))
    for k in range(4):
        x = mixat(x, slide(0.1, 700, 1300, 20 + k), 0.1 + k * 0.42)
        x = mixat(x, click(30 + k, 1400, 2300, body=0.8), 0.2 + k * 0.42)
    x = mixat(x, pump, 1.95)
    sfx("shotgun_reload", x, 0.75)

    bolt = np.zeros(int(SR * 0.7))
    bolt = mixat(bolt, click(40, 1700, 2900), 0.0)
    bolt = mixat(bolt, slide(0.15, 1300, 700, 41), 0.05)
    bolt = mixat(bolt, click(42, 2100, 3400, body=0.9), 0.2)
    bolt = mixat(bolt, slide(0.15, 700, 1400, 43), 0.32)
    bolt = mixat(bolt, click(44, 2500, 3900, body=1.0), 0.48)
    sfx("sniper_bolt", bolt, 0.75)
    x = np.zeros(int(SR * 2.8))
    x = mixat(x, bolt[: int(0.3 * SR)], 0.1)
    x = mixat(x, click(45, 1900, 3100, body=0.8), 0.7)
    x = mixat(x, slide(0.25, 600, 1300, 46), 1.4)
    x = mixat(x, click(47, 2300, 3600, body=1.0), 1.68)
    x = mixat(x, bolt[int(0.3 * SR):], 2.1)
    sfx("sniper_reload", x, 0.75)

    sfx("empty", click(50, 3000, 4500, tau=0.006, body=0.4), 0.5)
    sw2 = np.zeros(int(SR * 0.35))
    sw2 = mixat(sw2, slide(0.18, 400, 1200, 51) * 0.6, 0.0)
    sw2 = mixat(sw2, click(52, 2000, 3200, body=0.7), 0.17)
    sfx("switch", sw2, 0.6)

    # 足音・ジャンプ・着地
    for i in range(4):
        rng_local = np.random.default_rng(60 + i)
        th = sine(np.linspace(110, 60, int(SR * 0.08)), 0.08) * env_exp(0.08, 0.02)
        gr = filt(rng_local.uniform(-1, 1, int(SR * 0.09)), "bp", (300, 2200 + 300 * i)) * env_exp(0.09, 0.018)
        sfx(f"step_{i}", mix(th * 0.8, gr * 0.7), 0.55)
    sfx("jump", filt(noise(0.15), "bp", (300, 1500)) * env_exp(0.15, 0.04) * 0.5, 0.4)
    land = sine(np.linspace(120, 45, int(SR * 0.18)), 0.18) * env_exp(0.18, 0.05) + filt(noise(0.18), "low", 1200) * env_exp(0.18, 0.03)
    sfx("land", land, 0.6)

    # 弾がかすめる音
    for i in range(3):
        d = 0.3
        n = noise(d)
        fs = np.linspace(4500 + i * 500, 1200, len(n))
        out = np.zeros(len(n))
        for k in range(0, len(n), 256):
            out[k:k + 256] = filt(n[k:k + 256], "bp", (fs[k] * 0.75, fs[k] * 1.25))
        e = np.exp(-((np.linspace(0, 1, len(n)) - 0.3) ** 2) / 0.02)
        cr = np.zeros(len(n))
        cr = mixat(cr, filt(noise(0.004), "high", 3000), 0.09)
        sfx(f"whiz_{i}", out * e + cr * 0.8, 0.8)
    # 弾が当たった音（コンクリート・跳弾）
    for i in range(3):
        x = filt(noise(0.12), "bp", (400, 5000)) * env_exp(0.12, 0.015)
        if i == 2:
            x = mix(x, sine(np.linspace(3200, 1500, int(SR * 0.35)), 0.35) * env_exp(0.35, 0.09) * 0.35)
        sfx(f"impact_{i}", x, 0.5)

    # ヒット・ヘッドショット・たおした
    def bell(f, dur, tau):
        return (sine(f, dur) + 0.5 * sine(f * 2.76, dur) * env_exp(dur, tau * 0.5) + 0.25 * sine(f * 5.4, dur) * env_exp(dur, tau * 0.3)) * env_exp(dur, tau, 0.001)
    sfx("hit", mix(bell(1900, 0.08, 0.02) * 0.6, filt(noise(0.02), "high", 4000) * 0.2), 0.45)
    x = np.zeros(int(SR * 0.4))
    x = mixat(x, bell(2600, 0.35, 0.08), 0.0)
    x = mixat(x, bell(3900, 0.3, 0.07), 0.06)
    sfx("head", x, 0.6)
    x = np.zeros(int(SR * 0.6))
    for k, f in enumerate([1046.5, 1318.5, 1568.0, 2093.0]):
        x = mixat(x, bell(f, 0.4, 0.09), k * 0.055)
    sfx("kill", reverb(x, 0.6, 0.12, 0.2)[: len(x)], 0.6)

    # ダメージ・やられた
    hu = sine(np.linspace(140, 70, int(SR * 0.2)), 0.2) * env_exp(0.2, 0.06) + filt(noise(0.2), "bp", (150, 1500)) * env_exp(0.2, 0.03)
    sfx("hurt", softclip(hu * 1.5, 2), 0.7)
    d = 1.2
    f = np.geomspace(700, 60, int(SR * d))
    pd = square(1, d) * 0
    pd = np.sign(sine(f, d)) * 0.4 + sine(f * 0.5, d) * 0.6
    pd = np.round(pd * 6) / 6
    sfx("death", filt(pd, "low", 3000) * np.linspace(1, 0, len(pd)) ** 1.5, 0.6)
    d = 0.9
    f = np.geomspace(900, 90, int(SR * d))
    bd = np.round((sine(f, d) * 0.7 + 0.3 * np.sign(sine(f * 1.5, d))) * 5) / 5
    sp = filt(noise(d), "high", 3000) * env_exp(d, 0.08) * 0.4
    sfx("bot_death", filt(bd, "low", 3500) * np.linspace(1, 0, len(bd)) + sp, 0.7)

    # UI・カウントダウン
    def pluck(f, dur=0.08):
        return (sine(f, dur) + 0.4 * sine(f * 2, dur)) * env_exp(dur, 0.018)
    sfx("ui_click", mix(pluck(1250), filt(noise(0.01), "high", 5000) * 0.1), 0.45)
    x = np.zeros(int(SR * 0.22))
    x = mixat(x, pluck(880, 0.12), 0)
    x = mixat(x, pluck(1320, 0.12), 0.07)
    sfx("ui_select", x, 0.5)
    sfx("beep", (sine(880, 0.18) + 0.3 * sine(1760, 0.18)) * adsr(int(0.18 * SR), 0.005, 0.05, 0.7, 0.05), 0.55)
    go = sum(sine(f, 0.6) for f in (880, 1108.7, 1318.5, 1760)) * adsr(int(0.6 * SR), 0.005, 0.1, 0.6, 0.3)
    sfx("go", reverb(go, 0.8, 0.2, 0.25)[: int(0.9 * SR)], 0.6)
    sfx("spawn", filt(noise(0.5), "bp", (500, 3000)) * np.sin(np.linspace(0, np.pi, int(0.5 * SR))) * 0.5 + sine(np.linspace(300, 900, int(SR * 0.5)), 0.5) * np.sin(np.linspace(0, np.pi, int(0.5 * SR))) * 0.3, 0.5)


# ============================================================ 音楽
def note_hz(n):
    # n: MIDI番号
    return 440.0 * 2 ** ((n - 69) / 12)


NOTES = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def nm(s):
    # "A3" → MIDI
    name, octv = s[:-1], int(s[-1])
    return 12 * (octv + 1) + NOTES[name]


def supersaw(freq, dur, voices=7, detune=0.012, lp=3000, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros(int(SR * dur))
    for v in range(voices):
        d = 1 + detune * (v - (voices - 1) / 2) / ((voices - 1) / 2)
        t = t_(dur)
        out += 2 * ((freq * d * t + r.random()) % 1.0) - 1
    return filt(out / voices, "low", lp)


def kick(dur=0.45):
    f = 45 + 110 * np.exp(-t_(dur) / 0.03)
    k = sine(f, dur) * env_exp(dur, 0.16, 0.001)
    k[: int(0.003 * SR)] += filt(noise(0.003), "high", 2000) * 0.6
    return softclip(k * 1.3, 1.5)


def snare(dur=0.3):
    return mix(filt(noise(dur), "bp", (900, 8000)) * env_exp(dur, 0.06) * 0.8, sine(190, dur) * env_exp(dur, 0.05) * 0.5)


def hat(dur=0.06, open_=False):
    d = 0.25 if open_ else dur
    return filt(noise(d), "high", 7000) * env_exp(d, 0.08 if open_ else 0.015) * 0.5


def clap(dur=0.25):
    x = np.zeros(int(SR * dur))
    for k in range(3):
        x = mixat(x, filt(noise(0.02), "bp", (1000, 6000)) * env_exp(0.02, 0.006), k * 0.011)
    x = mixat(x, filt(noise(0.2), "bp", (1000, 5000)) * env_exp(0.2, 0.05), 0.033)
    return x


class Track:
    def __init__(self, bpm, bars):
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self.bars = bars
        self.length = bars * 4 * self.beat
        n = int(SR * (self.length + 4.0))
        self.L = np.zeros(n)
        self.R = np.zeros(n)
        self.duck = np.ones(n)
        self.dry_buses = {}

    def at(self, bar, beat):
        return (bar * 4 + beat) * self.beat

    def add(self, x, sec, gain=1.0, pan=0.0, duck=False, bus=None):
        l = gain * np.sqrt(0.5 * (1 - pan))
        r = gain * np.sqrt(0.5 * (1 + pan))
        if bus is not None:
            if bus not in self.dry_buses:
                self.dry_buses[bus] = [np.zeros(len(self.L)), np.zeros(len(self.R)), duck]
            b = self.dry_buses[bus]
            mixat(b[0], x, sec, l)
            mixat(b[1], x, sec, r)
            return
        mixat(self.L, x, sec, l)
        mixat(self.R, x, sec, r)

    def sidechain(self, sec, depth=0.6, rel=0.22):
        i = int(sec * SR)
        n = int(rel * SR)
        if i >= len(self.duck):
            return
        m = min(n, len(self.duck) - i)
        curve = 1 - depth * (1 - np.linspace(0, 1, n) ** 0.6)
        self.duck[i:i + m] = np.minimum(self.duck[i:i + m], curve[:m])

    def mixdown(self, reverb_send=None):
        for name, (bl, br, duck) in self.dry_buses.items():
            if duck:
                bl = bl * self.duck
                br = br * self.duck
            send = (reverb_send or {}).get(name, 0.0)
            if send > 0:
                irl, irr = reverb_ir(2.5, 0.8, 5000, stereo=True)
                wl = signal.fftconvolve(bl, irl)[: len(bl)]
                wr = signal.fftconvolve(br, irr)[: len(br)]
                bl = bl + wl * send
                br = br + wr * send
            self.L += bl
            self.R += br
        # ループのつなぎ目：はみ出した残響を先頭にもどす
        n = int(SR * self.length)
        L = self.L[:n].copy()
        R = self.R[:n].copy()
        tail = len(self.L) - n
        L[:tail] += self.L[n:]
        R[:tail] += self.R[n:]
        L = softclip(L / (np.max(np.abs(L)) + 1e-9) * 1.2, 1.2)
        R = softclip(R / (np.max(np.abs(R)) + 1e-9) * 1.2, 1.2)
        return L, R


def synth_note(kind, midi, dur, seed=0):
    f = note_hz(midi)
    n = int(SR * dur)
    if kind == "bass":
        x = filt(saw(f, dur) * 0.7 + square(f / 2, dur) * 0.3, "low", 900)
        return x * adsr(n, 0.004, 0.08, 0.7, 0.03)
    if kind == "pluck":
        x = filt(saw(f, dur) + saw(f * 1.006, dur), "low", 2400)
        return x * env_exp(dur, 0.12, 0.002) * 0.5
    if kind == "pad":
        x = supersaw(f, dur, 7, 0.01, 2200, seed)
        return x * adsr(n, 0.35, 0.3, 0.8, 0.6)
    if kind == "lead":
        vib = f * (1 + 0.006 * np.sin(2 * np.pi * 5.5 * t_(dur)) * np.clip(t_(dur) * 3, 0, 1))
        x = filt(saw(vib, dur) * 0.6 + square(f, dur, 0.3) * 0.4, "low", 3800)
        return x * adsr(n, 0.01, 0.15, 0.75, 0.12)
    if kind == "brass":
        x = supersaw(f, dur, 5, 0.006, 2600, seed)
        return x * adsr(n, 0.02, 0.2, 0.8, 0.25)
    return sine(f, dur) * env_exp(dur, 0.3)


def chord_notes(root, minor=True):
    return [root, root + (3 if minor else 4), root + 7]


def gen_menu():
    # ゆったりシンセウェーブ（Am - F - C - G）
    tr = Track(92, 16)
    prog = [(nm("A2"), True), (nm("F2"), False), (nm("C3"), False), (nm("G2"), False)]
    for bar in range(16):
        root, minor = prog[(bar // 2) % 4]
        if bar % 2 == 0:
            for k, n in enumerate(chord_notes(root + 12, minor) + [root + 24]):
                tr.add(synth_note("pad", n, tr.beat * 8 + 0.6, seed=bar * 10 + k), tr.at(bar, 0), 0.18, pan=(k - 1.5) * 0.35, duck=True, bus="pad")
        for s in range(8):
            n = root if s % 2 == 0 else root + 12
            tr.add(synth_note("bass", n, tr.beat * 0.45), tr.at(bar, s * 0.5), 0.5, duck=True, bus="bass")
        arp = chord_notes(root + 24, minor) + [root + 31]
        if bar >= 4:
            for s in range(16):
                n = arp[(s * 3 + bar) % 4]
                tr.add(synth_note("pluck", n, tr.beat * 0.3), tr.at(bar, s * 0.25), 0.16, pan=0.4 if s % 2 else -0.4, bus="arp")
        for b in range(4):
            if bar >= 2:
                tr.add(kick(), tr.at(bar, b), 0.9)
                tr.sidechain(tr.at(bar, b), 0.55)
            if bar >= 4 and b in (1, 3):
                tr.add(snare(), tr.at(bar, b), 0.45, bus="drumverb")
            if bar >= 2:
                tr.add(hat(), tr.at(bar, b + 0.5), 0.35, pan=0.3)
    melody = [("E5", 0, 1.5), ("D5", 1.5, 0.5), ("C5", 2, 1), ("A4", 3, 1), ("C5", 4, 1.5), ("D5", 5.5, 0.5), ("E5", 6, 2),
              ("G5", 8, 1.5), ("E5", 9.5, 0.5), ("D5", 10, 1), ("C5", 11, 1), ("D5", 12, 3), ("B4", 15, 1)]
    for rep in (8, 12):
        for nn, b, d in melody:
            tr.add(synth_note("lead", nm(nn), d * tr.beat * 0.95), tr.at(rep, b), 0.2, bus="lead")
    L, R = tr.mixdown({"pad": 0.5, "lead": 0.45, "arp": 0.35, "drumverb": 0.3})
    music("bgm_menu", L, R)


def gen_battle():
    # はげしいダークシンセ（Em - C - D - Bm）128BPM
    tr = Track(128, 32)
    prog = [nm("E2"), nm("C2"), nm("D2"), nm("B1")]
    minors = [True, False, False, True]
    for bar in range(32):
        ci = (bar // 2) % 4
        root, minor = prog[ci], minors[ci]
        section = bar // 8  # 0:イントロ 1:A 2:B（ドロップ） 3:A'
        if bar % 2 == 0 and section != 0:
            for k, n in enumerate(chord_notes(root + 24, minor)):
                tr.add(synth_note("pad", n, tr.beat * 8 + 0.4, seed=bar * 7 + k), tr.at(bar, 0), 0.13, pan=(k - 1) * 0.5, duck=True, bus="pad")
        # 16分のベース
        for s in range(16):
            n = root + (12 if s % 4 == 2 else 0)
            g = 0.45 if section else 0.3
            tr.add(synth_note("bass", n, tr.beat * 0.22), tr.at(bar, s * 0.25), g, duck=True, bus="bass")
        # アルペジオ
        if section >= 1:
            arp = chord_notes(root + 36, minor) + [root + 43]
            for s in range(16):
                tr.add(synth_note("pluck", arp[(s + bar) % 4], tr.beat * 0.22), tr.at(bar, s * 0.25), 0.12, pan=0.5 if s % 2 else -0.5, bus="arp")
        # ドラム
        for b in range(4):
            tr.add(kick(), tr.at(bar, b), 1.0)
            tr.sidechain(tr.at(bar, b), 0.65, 0.18)
            if (section >= 1 or bar >= 4) and b in (1, 3):
                tr.add(mix(snare() * 0.8, clap() * 0.6), tr.at(bar, b), 0.55, bus="drumverb")
            tr.add(hat(), tr.at(bar, b + 0.5), 0.35, pan=0.3)
            if section >= 1:
                tr.add(hat(0.04), tr.at(bar, b + 0.25), 0.18, pan=-0.3)
                tr.add(hat(0.04), tr.at(bar, b + 0.75), 0.18, pan=-0.3)
        if bar % 8 == 7:
            for k in range(4):
                tr.add(snare(), tr.at(bar, 3 + k * 0.25), 0.3 + k * 0.08, bus="drumverb")
        if bar % 8 == 0 and bar > 0:
            tr.add(filt(noise(2.0), "high", 4000) * env_exp(2.0, 0.6), tr.at(bar, 0), 0.25, bus="drumverb")
    lead = [("B4", 0, 0.75), ("B4", 0.75, 0.75), ("D5", 1.5, 0.5), ("E5", 2, 1.5), ("G5", 3.5, 0.5),
            ("F#5", 4, 1), ("E5", 5, 1), ("D5", 6, 1.5), ("B4", 7.5, 0.5),
            ("C5", 8, 0.75), ("C5", 8.75, 0.75), ("E5", 9.5, 0.5), ("G5", 10, 1.5), ("A5", 11.5, 0.5),
            ("F#5", 12, 1.5), ("D5", 13.5, 0.5), ("E5", 14, 2)]
    for rep in (16, 20, 24, 28):
        for nn, b, d in lead:
            tr.add(synth_note("lead", nm(nn), d * tr.beat * 0.92), tr.at(rep, b), 0.2, bus="lead")
            if rep >= 24:
                tr.add(synth_note("lead", nm(nn) - 12, d * tr.beat * 0.92), tr.at(rep, b), 0.1, bus="lead")
    L, R = tr.mixdown({"pad": 0.45, "lead": 0.4, "arp": 0.3, "drumverb": 0.25})
    music("bgm_battle", L, R)


def gen_jingles():
    beat = 60 / 120
    for name, seq, final in (
        ("jingle_win", [("C4", 0, 0.5), ("E4", 0.5, 0.5), ("G4", 1, 0.5), ("C5", 1.5, 1.0), ("A#4", 2.5, 0.5), ("C5", 3, 3.0)], [nm("C4"), nm("E4"), nm("G4"), nm("C5")]),
        ("jingle_lose", [("E4", 0, 0.75), ("D#4", 0.75, 0.75), ("D4", 1.5, 0.75), ("C#4", 2.25, 3.0)], [nm("A2"), nm("C#4"), nm("E3")])):
        dur = 7.0
        L = np.zeros(int(SR * dur))
        R = np.zeros(int(SR * dur))
        for nn, b, d in seq:
            x = synth_note("brass", nm(nn), d * beat * 0.95, seed=3)
            mixat(L, x, b * beat, 0.5)
            mixat(R, x, b * beat + 0.012, 0.5)
            x2 = synth_note("brass", nm(nn) - 12, d * beat * 0.95, seed=4)
            mixat(L, x2, b * beat, 0.25)
            mixat(R, x2, b * beat, 0.25)
        endb = seq[-1][1]
        for n in final:
            x = synth_note("pad", n + 12, 3.2, seed=n)
            mixat(L, x, endb * beat, 0.25)
            mixat(R, x, endb * beat, 0.25)
        if name == "jingle_win":
            for b in (0, 1, 1.5, 3):
                mixat(L, kick(), b * beat, 0.7)
                mixat(R, kick(), b * beat, 0.7)
            mixat(L, filt(noise(2.5), "high", 5000) * env_exp(2.5, 0.8), 3 * beat, 0.3)
            mixat(R, filt(noise(2.5), "high", 5000) * env_exp(2.5, 0.8), 3 * beat, 0.3)
        irl, irr = reverb_ir(2.0, 0.6, 5000, stereo=True)
        L = L + signal.fftconvolve(L, irl)[: len(L)] * 0.35
        R = R + signal.fftconvolve(R, irr)[: len(R)] * 0.35
        L = fade_out(L, 1.0)
        R = fade_out(R, 1.0)
        music(name, L, R)


def gen_ambience():
    # 雨と街のざわめき（ループ）
    dur = 24.0
    n = int(SR * dur)
    rain_l = filt(rng.normal(0, 1, n), "bp", (400, 9000)) * 0.25
    rain_r = filt(rng.normal(0, 1, n), "bp", (400, 9000)) * 0.25
    for _ in range(900):
        d = filt(noise(0.03), "bp", (1500, 6000)) * env_exp(0.03, 0.006) * rng.uniform(0.2, 0.9)
        p = rng.uniform(0, dur - 0.05)
        if rng.random() < 0.5:
            mixat(rain_l, d, p)
        else:
            mixat(rain_r, d, p)
    hum = (sine(55, dur) * 0.5 + sine(110.3, dur) * 0.25 + filt(rng.normal(0, 1, n), "low", 180) * 0.6) * 0.5
    L = rain_l + hum
    R = rain_r + hum
    # つなぎ目をなめらかに
    x = int(SR * 2.0)
    fade = np.linspace(0, 1, x)
    L[:x] = L[:x] * fade + L[-x:] * (1 - fade)
    R[:x] = R[:x] * fade + R[-x:] * (1 - fade)
    music("ambience_city", L[:-x], R[:-x], q=3)


if __name__ == "__main__":
    import sys
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("all", "sfx"):
        gen_sfx()
    if what in ("all", "music"):
        gen_menu()
        gen_battle()
        gen_jingles()
        gen_ambience()
    print("done")
