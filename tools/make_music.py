# -*- coding: utf-8 -*-
# NEON STRIKE の BGM：楽譜（ノート）を書いて、本物の楽器を録音した音源（GeneralUser GS）で鳴らし、ミックスする
import sys, numpy as np, soundfile as sf, pyloudnorm as pyln, tinysoundfont as tsf
from pedalboard import (Pedalboard, HighpassFilter, LowpassFilter, PeakFilter, LowShelfFilter, HighShelfFilter,
                        Compressor, Reverb, Delay, Chorus, Distortion, Gain, LadderFilter)

SR = 44100
SF2 = "/home/claude/dl/mrbumpy409_GeneralUser-GS/GeneralUser-GS.sf2"
OUT = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/work/aud/out_music"
WHICH = sys.argv[2:] or ["battle", "menu", "win", "lose"]
import os; os.makedirs(OUT, exist_ok=True)

NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7,
        "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def n(s):
    # "D4" → 62
    name, octv = (s[:2], s[2:]) if len(s) > 2 and s[1] in "#b" else (s[:1], s[1:])
    return 12 * (int(octv) + 1) + NOTE[name]


class Part:
    def __init__(self, bank, preset, drums=False, seed=1, jit=0.004, vj=7):
        self.bank, self.preset, self.drums = bank, preset, drums
        self.ev = []
        self.rng = np.random.default_rng(seed)
        self.jit, self.vj = jit, vj

    def add(self, t, dur, key, vel):
        # 人がひいたような、ちょっとしたズレと強さのゆらぎ
        t = max(0.0, t + self.rng.normal(0, self.jit))
        vel = int(np.clip(vel + self.rng.normal(0, self.vj), 8, 127))
        self.ev.append((t, max(0.02, dur), key, vel))


def render(part, length, bend=0):
    syn = tsf.Synth(samplerate=SR)
    sfid = syn.sfload(SF2)
    syn.program_select(0, sfid, part.bank, part.preset, part.drums)
    if bend:
        syn.pitchbend(0, 8192 + bend)
    evs = []
    for t, d, k, v in part.ev:
        evs.append((int(t * SR), 1, k, v))
        evs.append((int((t + d) * SR), 0, k, 0))
    evs.sort(key=lambda e: (e[0], e[1]))
    total = int(length * SR)
    out = np.zeros((total, 2), np.float32)
    pos = 0
    for s, on, k, v in evs + [(total, -1, 0, 0)]:
        s = min(s, total)
        if s > pos:
            buf = np.frombuffer(syn.generate(s - pos), dtype=np.float32).reshape(-1, 2)
            out[pos:s] = buf
            pos = s
        if on == 1:
            syn.noteon(0, k, v)
        elif on == 0:
            syn.noteoff(0, k)
    return out


def fxs(x, *plugins):
    return Pedalboard(list(plugins))(x.T.astype(np.float32).copy(), SR).T


def pan(x, p, width=1.0):
    # p: -1(左)〜+1(右)
    m = x.mean(1)
    l, r = np.cos((p + 1) * np.pi / 4), np.sin((p + 1) * np.pi / 4)
    return np.stack([m * l * 1.41, m * r * 1.41], 1)


def duck(length, times, depth=0.5, rel=0.18):
    # キックに合わせて音量をへこませる（サイドチェイン）
    g = np.ones(int(length * SR), np.float32)
    k = np.arange(int(rel * 3 * SR)) / SR
    shape = 1 - depth * np.exp(-k / rel * 2.2)
    shape[: int(0.004 * SR)] = np.linspace(1, shape[int(0.004 * SR)], int(0.004 * SR))
    for t in times:
        a = int(t * SR)
        if a >= len(g):
            continue
        n_ = min(len(shape), len(g) - a)
        g[a:a + n_] = np.minimum(g[a:a + n_], shape[:n_])
    return g[:, None]


def sweep(x, t0, t1, f0, f1, res=0.2):
    # t0〜t1 秒のあいだ、ローパスをだんだん開く
    y = x.copy()
    lf = LadderFilter(LadderFilter.Mode.LPF24, cutoff_hz=f0, resonance=res)
    a, b = int(t0 * SR), int(t1 * SR)
    hop = 512
    for i in range(a, b, hop):
        c = f0 * (f1 / f0) ** ((i - a) / max(1, b - a))
        lf.cutoff_hz = float(c)
        j = min(b, i + hop)
        y[i:j] = lf(x[i:j].T.copy(), SR, reset=False).T
    return y


def master(mix, target=-11.0, length=None, loop=True):
    if loop and length:
        # 曲の終わりからはみ出した残響を頭にもどして、つなぎ目なくループさせる
        n_ = int(length * SR)
        body, tail = mix[:n_].copy(), mix[n_:]
        body[: len(tail)] += tail[: n_]
        mix = body
    mix = fxs(mix, HighpassFilter(25), Compressor(-16, 2.2, 15, 150), LowShelfFilter(80, 1.0), HighShelfFilter(9000, 1.5))
    meter = pyln.Meter(SR)
    g = 10 ** ((target - meter.integrated_loudness(mix)) / 20)
    for _ in range(4):
        y = 0.89 * np.tanh(mix * g / 0.89)   # やさしいリミッター（ソフトクリップ）
        l2 = meter.integrated_loudness(y)
        g *= 10 ** ((target - l2) / 20)
    mix = y
    return mix, l2


def write(name, x):
    p = f"{OUT}/{name}.wav"
    sf.write(p, x, SR, subtype="PCM_16")
    os.system(f"ffmpeg -v error -y -i {p} -c:a libvorbis -q:a 6 {OUT}/{name}.ogg")
    print(name, f"{len(x) / SR:.1f}s")


# ---------------------------------------------------------------- ドラムの書き方
KICK, SNARE, SIDE, HAT, PHAT, OHAT, CRASH, RIDE, BELL, CHINA, SPLASH = 36, 38, 37, 42, 44, 46, 49, 51, 53, 52, 55
TOM = {"F": 41, "L": 43, "M": 47, "H": 50}


def groove(dr, t0, spb, pat, vel=100, dur=0.12):
    # pat: {key: "x..x" 16分×16}
    for key, s in pat.items():
        for i, ch in enumerate(s):
            if ch == ".":
                continue
            v = {"x": vel, "X": min(127, vel + 18), "o": int(vel * 0.55), "g": int(vel * 0.35)}[ch]
            dr.add(t0 + i * spb / 4, dur, key, v)


# ================================================================ バトル曲
def battle():
    bpm = 140
    spb = 60 / bpm
    bar = 4 * spb
    BARS = 42
    L = BARS * bar
    T = lambda b, beat=0.0: (b * 4 + beat) * spb

    dr = Part(128, 16, True, seed=3, jit=0.003, vj=6)       # Power キット
    gtL = Part(0, 30, seed=11, jit=0.006, vj=8)             # ディストーションギター（左）
    gtR = Part(0, 30, seed=12, jit=0.006, vj=8)             # 同じフレーズをもう一回（右）
    bs = Part(0, 34, seed=13, jit=0.004, vj=6)              # ピックベース
    sb = Part(0, 39, seed=14, jit=0.002, vj=4)              # シンセベース（低いところを支える）
    pad = Part(0, 50, seed=15, jit=0.01, vj=4)              # シンセストリングス
    arp = Part(0, 81, seed=16, jit=0.002, vj=10)            # ノコギリ波のアルペジオ
    lead = Part(0, 81, seed=17, jit=0.005, vj=6)            # メロディ
    lead2 = Part(0, 62, seed=18, jit=0.006, vj=6)           # メロディを1オクターブ下でブラス
    fx = Part(0, 119, seed=19)                              # リバースシンバル
    kicks = []

    # 和音（ルート, 種類）
    V = ["Dm", "Bb", "F", "C"]
    C1 = ["Bb", "C", "Dm", "Dm", "Gm", "Bb", "C", "A"]
    BR = ["Dm", "Bb", "Gm", "A"]
    ROOT = {"Dm": "D", "Bb": "Bb", "F": "F", "C": "C", "Gm": "G", "A": "A"}
    TONES = {"Dm": ["D", "F", "A"], "Bb": ["Bb", "D", "F"], "F": ["F", "A", "C"], "C": ["C", "E", "G"],
             "Gm": ["G", "Bb", "D"], "A": ["A", "C#", "E"]}

    def chord_at(b):
        if b < 4: return "Dm"
        if b < 12: return V[(b - 4) % 4]
        if b < 20: return C1[b - 12]
        if b < 24: return BR[b - 20]
        if b < 32: return V[(b - 24) % 4]
        if b < 40: return C1[b - 32]
        return "Dm"

    def power(root, low=True):
        # パワーコード（ルート＋5度＋オクターブ）。ギターの低い音域
        r = n(root + "2")
        while r < n("D2"): r += 12
        while r > n("C#3"): r -= 12
        return [r, r + 7, r + 12]

    # ---------------- ドラム
    verse = {KICK: "x..x..x.x.x..x..", SNARE: "....x.......x...", HAT: "x.x.x.x.x.x.x.x."}
    verse2 = {KICK: "x..x..x.x.x...xx", SNARE: "....x.......x..o", HAT: "x.x.x.x.x.x.x.x."}
    chor = {KICK: "x.x.x.x.x.x.x.x.", SNARE: "....x.......x...", RIDE: "x.x.x.x.x.x.x.x."}
    chor2 = {KICK: "x.xxx.x.x.xxx.x.", SNARE: "....x.......x.o.", RIDE: "x.x.x.x.x.x.x.x."}
    half = {KICK: "x.....x...x.....", SNARE: "........x.......", OHAT: "x...x...x...x..."}
    for b in range(BARS):
        t0 = T(b)
        sec = "intro" if b < 4 else "verse" if b < 12 or 24 <= b < 32 else "chorus" if b < 20 or 32 <= b < 40 else "break" if b < 24 else "outro"
        last = (b in (3, 11, 19, 23, 31, 39, 41))
        if sec == "intro":
            if b >= 2:
                groove(dr, t0, spb, {KICK: "x...x...x...x..."}, 92)
            if b == 3:
                groove(dr, t0, spb, {SNARE: "........xoxoXxXx"}, 80)
                fx.add(t0 + 0.3, bar, n("C4"), 100)
            continue
        if sec == "break":
            groove(dr, t0, spb, half, 96)
            if b == 23:
                groove(dr, t0, spb, {SNARE: "x.x.x.x.xxxxXXXX", KICK: "x...x...x...x..."}, 84)
            continue
        if sec == "outro":
            groove(dr, t0, spb, verse, 100)
            if b == 41:
                groove(dr, t0, spb, {TOM["H"]: "........xx......", TOM["M"]: "..........xx....", TOM["F"]: "............xxxx"}, 104)
            continue
        pat = (verse if b % 2 == 0 else verse2) if sec == "verse" else (chor if b % 2 == 0 else chor2)
        if last and sec != "intro":
            pat = dict(pat)
            pat[SNARE] = pat[SNARE][:8] + "x.xoXxXx"
            pat[TOM["F"]] = "............x.x."
            pat.pop(HAT, None); pat.pop(RIDE, None)
            pat[HAT if sec == "verse" else RIDE] = "x.x.x.x.x.x....."
        groove(dr, t0, spb, pat, 104 if sec == "chorus" else 98)
        # 区切りのシンバル
        if b in (4, 12, 24, 32) or (sec == "chorus" and b % 4 == 0):
            dr.add(t0, 1.0, CRASH, 112)
        if sec == "chorus" and b % 2 == 1:
            dr.add(T(b, 3.5), 0.5, CHINA, 80)
        for i, ch in enumerate(pat.get(KICK, "")):
            if ch != ".":
                kicks.append(t0 + i * spb / 4)
    for b in range(2, 4):
        for i in range(4):
            kicks.append(T(b, i))
    for b in range(20, 24):
        for i, ch in enumerate(half[KICK]):
            if ch != ".":
                kicks.append(T(b) + i * spb / 4)

    # ---------------- ギター（低いDを刻みながら、和音のルートでアクセント）
    riff_v = "X.xx.xX.xx.xX.x."    # X=和音 x=刻み
    riff_c = "X.x.X.x.X.xxX.x."
    for b in range(4, 42):
        ch = chord_at(b)
        sec = "verse" if b < 12 or 24 <= b < 32 else "chorus" if b < 20 or 32 <= b < 40 else "break" if b < 24 else "outro"
        pc = power(ROOT[ch])
        for g in (gtL, gtR):
            if sec == "break":
                # 白玉（のばす）
                for k in pc:
                    g.add(T(b), bar * 0.95, k, 92)
                continue
            riff = riff_v if sec in ("verse", "outro") else riff_c
            for i, c in enumerate(riff):
                if c == ".":
                    continue
                t = T(b) + i * spb / 4
                if c == "X":
                    for k in pc:
                        g.add(t, spb / 4 * 0.9, k, 104)
                else:
                    low = n("D2") if ROOT[ch] == "D" or sec != "chorus" else pc[0]
                    g.add(t, spb / 4 * 0.55, low, 86)
                    g.add(t, spb / 4 * 0.55, low + 7, 70)

    # ---------------- ベース
    for b in range(4, 42):
        ch = chord_at(b)
        r = n(ROOT[ch] + "1")
        while r < n("D1"): r += 12
        while r > n("C2"): r -= 12
        sec = "break" if 20 <= b < 24 else "x"
        if sec == "break":
            bs.add(T(b), spb * 1.8, r, 100); bs.add(T(b, 2.5), spb * 1.4, r, 90)
            sb.add(T(b), bar * 0.95, r, 96)
            continue
        for i in range(8):
            oct_ = 12 if i in (3, 7) and b >= 12 else 0
            bs.add(T(b, i * 0.5), spb * 0.42, r + oct_, 104 if i % 2 == 0 else 90)
        sb.add(T(b), bar * 0.98, r, 90)

    # ---------------- パッド（和音をのばす）
    for b in range(0, 42):
        ch = chord_at(b)
        tones = [n(x + "4") for x in TONES[ch]]
        tones = [t - 12 if t > n("A4") else t for t in tones]
        for k in sorted(tones):
            pad.add(T(b), bar * 0.99, k, 70 if b >= 4 else 58)
        r3 = n(ROOT[ch] + "3")
        pad.add(T(b), bar * 0.99, r3 + 12 if r3 < n("D3") else r3, 60)

    # ---------------- アルペジオ（16分）
    for b in range(0, 42):
        if 20 <= b < 22:
            continue
        ch = chord_at(b)
        tones = sorted([n(x + "5") - (12 if n(x + "5") > n("C6") else 0) for x in TONES[ch]])
        seq = [tones[0], tones[1], tones[2], tones[1] + 12 if b % 8 >= 4 else tones[0] + 12]
        for i in range(16):
            v = 78 if i % 4 == 0 else 58
            arp.add(T(b) + i * spb / 4, spb / 4 * 0.5, seq[i % 4] - 12, v)

    # ---------------- メロディ（サビ）
    MEL = [  # (拍, 長さ, 音)  8小節ぶん
        [(0, 1.5, "D5"), (1.5, 0.5, "C5"), (2, 1, "Bb4"), (3, 1, "A4")],
        [(0, 1, "G4"), (1, 0.5, "A4"), (1.5, 0.5, "Bb4"), (2, 1.5, "C5"), (3.5, 0.5, "E5")],
        [(0, 1.5, "F5"), (1.5, 0.5, "E5"), (2, 1, "D5"), (3, 1, "A4")],
        [(0, 2.5, "D5"), (2.5, 0.5, "C5"), (3, 0.5, "D5"), (3.5, 0.5, "E5")],
        [(0, 1.5, "F5"), (1.5, 0.5, "E5"), (2, 1, "D5"), (3, 1, "Bb4")],
        [(0, 1.5, "D5"), (1.5, 0.5, "C5"), (2, 1, "D5"), (3, 1, "F5")],
        [(0, 1.5, "E5"), (1.5, 0.5, "D5"), (2, 1, "C5"), (3, 1, "G4")],
        [(0, 1.5, "C#5"), (1.5, 0.5, "D5"), (2, 2, "E5")],
    ]
    for start, up in ((12, 0), (32, 12)):
        for i, notes in enumerate(MEL):
            for beat, d, s in notes:
                k = n(s)
                lead.add(T(start + i, beat), d * spb * 0.92, k + (up if up and i >= 4 else 0), 100)
                lead2.add(T(start + i, beat), d * spb * 0.92, k - 12, 84)
    # 2番目のAメロ：短い合いの手（ブラス）
    HOOK = [(2.5, 0.5, "A4"), (3, 0.5, "C5"), (3.5, 0.5, "D5")]
    for b in range(25, 32, 2):
        for beat, d, s in HOOK:
            lead2.add(T(b, beat), d * spb * 0.8, n(s), 92)

    # ---------------- 音にする
    tail = 3.0
    LL = L + tail
    S = {}
    S["dr"] = render(dr, LL)
    S["gtL"] = render(gtL, LL, bend=-30)
    S["gtR"] = render(gtR, LL, bend=+30)
    S["bs"] = render(bs, LL)
    S["sb"] = render(sb, LL)
    S["pad"] = render(pad, LL)
    S["arp"] = render(arp, LL)
    S["lead"] = render(lead, LL)
    S["lead2"] = render(lead2, LL)
    S["fx"] = render(fx, LL)
    return mixdown_battle(S, LL, L, spb, kicks)


def mixdown_battle(S, LL, L, spb, kicks):
    dk = duck(LL, kicks, 0.55, 0.16)
    dk2 = duck(LL, kicks, 0.25, 0.12)
    d = fxs(S["dr"], HighpassFilter(30), PeakFilter(60, 3, 0.9), PeakFilter(400, -3, 1.0), PeakFilter(4500, 2, 0.8),
            Compressor(-20, 3.5, 6, 120), Gain(4))
    d = d + fxs(d, Reverb(0.25, 0.6, 1.0, 0.0, 1.0), HighpassFilter(300)) * 0.12
    gch = [HighpassFilter(95), PeakFilter(420, -3.5, 1.0), PeakFilter(2800, 1.5, 1.0), LowpassFilter(8500), Compressor(-18, 3, 10, 100)]
    gl = fxs(pan(S["gtL"], -0.85), *gch)
    gr = fxs(pan(S["gtR"], 0.85), *gch)
    b = fxs(pan(S["bs"], 0), HighpassFilter(35), PeakFilter(800, 2, 1.0), Compressor(-20, 4, 5, 80), Distortion(6), LowpassFilter(4000))
    sb = fxs(pan(S["sb"], 0), HighpassFilter(30), LowpassFilter(180)) * dk2
    pd = fxs(S["pad"], HighpassFilter(220), Chorus(0.5, 0.3, 7, 0.2, 0.5), Reverb(0.8, 0.5, 0.5, 0.6, 1.0)) * dk
    ap = fxs(pan(S["arp"], 0.2), HighpassFilter(350), LowpassFilter(6500), Delay(spb * 0.75, 0.35, 0.3),
             Reverb(0.6, 0.6, 0.3, 0.8, 1.0)) * dk
    ap = sweep(ap, 0, 4 * 4 * spb, 400, 7000)
    pd = sweep(pd, 0, 4 * 4 * spb, 600, 12000)
    ld = fxs(pan(S["lead"], 0.0), HighpassFilter(250), Chorus(0.8, 0.25, 7, 0.15, 0.4), Delay(spb * 0.75, 0.3, 0.22),
             Reverb(0.6, 0.5, 0.28, 0.85, 1.0))
    l2 = fxs(pan(S["lead2"], -0.15), HighpassFilter(160), Reverb(0.5, 0.5, 0.2, 0.9, 1.0))
    fxr = fxs(S["fx"], HighpassFilter(400), Reverb(0.7, 0.5, 0.3, 0.8, 1.0))
    mix = (d * 1.0 + gl * 0.62 + gr * 0.62 + b * 0.55 + sb * 0.45 + pd * 0.42 + ap * 0.32 + ld * 0.5 + l2 * 0.3 + fxr * 0.35)
    out, lu = master(mix, -11.0, L)
    print("battle LUFS", round(lu, 1))
    return out


# ================================================================ メニュー曲
def menu():
    bpm = 96
    spb = 60 / bpm
    bar = 4 * spb
    BARS = 30
    L = BARS * bar
    T = lambda b, beat=0.0: (b * 4 + beat) * spb

    dr = Part(128, 25, True, seed=21, jit=0.003, vj=8)      # 808/909
    ep = Part(8, 4, seed=22, jit=0.008, vj=8)               # コーラスのかかったエレピ
    bs = Part(0, 38, seed=23, jit=0.003, vj=5)              # シンセベース
    pad = Part(0, 89, seed=24, jit=0.01, vj=4)              # ウォームパッド
    bell = Part(0, 98, seed=25, jit=0.004, vj=8)            # クリスタル（ベル）
    pl = Part(0, 81, seed=26, jit=0.004, vj=6)              # やわらかいリード（オクターブ下でうっすら）
    kicks = []
    PROG = [("F", ["F3", "A3", "C4", "E4"]), ("G", ["G3", "B3", "D4", "E4"]), ("Em", ["E3", "G3", "B3", "D4"]),
            ("Am", ["A3", "C4", "E4", "B4"])]
    ROOTS = {"F": "F1", "G": "G1", "Em": "E1", "Am": "A1"}

    def sec(b):
        return "intro" if b < 2 else "A" if b < 10 else "B" if b < 18 else "C" if b < 22 else "A2"

    for b in range(BARS):
        s = sec(b)
        name, ch = PROG[b % 4]
        t0 = T(b)
        # エレピ：シンコペーションで和音
        rhythm = [(0, 1.4), (1.5, 0.9), (2.75, 1.1)] if s != "intro" else [(0, 3.9)]
        for beat, d in rhythm:
            for k in ch:
                ep.add(t0 + beat * spb, d * spb, n(k) + 12, 74 if beat == 0 else 64)
        # パッド
        for k in ch[:3]:
            pad.add(t0, bar * 0.99, n(k) + 12, 62)
        # ベース
        if s != "intro":
            r = n(ROOTS[name])
            if r < n("E1"): r += 12
            for beat, d, o, v in [(0, 0.9, 0, 100), (1.5, 0.4, 12, 80), (2, 0.9, 0, 94), (3.5, 0.4, 12, 78)]:
                bs.add(t0 + beat * spb, d * spb, r + o, v)
        # ドラム
        if s in ("A", "B", "A2"):
            pat = {KICK: "x......xx.x.....", SNARE: "....x.......x...", HAT: "x.ox.ox.x.ox.oxo"}
            if s == "B":
                pat[HAT] = "xoxoxoxoxoxoxoxo"
            if b % 4 == 3:
                pat[SNARE] = "....x.......x.oo"
            groove(dr, t0, spb, pat, 92)
            for i, c in enumerate(pat[KICK]):
                if c != ".":
                    kicks.append(t0 + i * spb / 4)
            if b in (2, 10, 22):
                dr.add(t0, 1.0, CRASH, 90)
        elif s == "C":
            groove(dr, t0, spb, {HAT: "x.x.x.x.x.x.x.x."}, 70)
            if b == 21:
                groove(dr, t0, spb, {SNARE: "........x.x.xxxx"}, 70)
    # ベルのメロディ（Bセクション）
    MEL = [[(0, 1, "E5"), (1, 0.5, "C5"), (1.5, 1, "A4"), (3, 0.5, "C5"), (3.5, 0.5, "D5")],
           [(0, 1.5, "D5"), (1.5, 0.5, "B4"), (2, 2, "G4")],
           [(0, 1, "G5"), (1, 0.5, "E5"), (1.5, 1.5, "B4"), (3, 0.5, "D5"), (3.5, 0.5, "E5")],
           [(0, 3, "C5"), (3, 0.5, "B4"), (3.5, 0.5, "A4")]]
    for rep in range(2):
        for i, notes in enumerate(MEL):
            b = 10 + rep * 4 + i
            for beat, d, s in notes:
                bell.add(T(b, beat), d * spb, n(s), 88)
                if rep == 1:
                    pl.add(T(b, beat), d * spb * 0.9, n(s) - 12, 70)
    # A2 にも少しだけ
    for i, notes in enumerate(MEL):
        for beat, d, s in notes:
            bell.add(T(26 + i, beat), d * spb, n(s) + 12, 62)

    tail = 4.0
    LL = L + tail
    S = {k: render(p, LL) for k, p in dict(dr=dr, ep=ep, bs=bs, pad=pad, bell=bell, pl=pl).items()}
    dk = duck(LL, kicks, 0.45, 0.2)
    d = fxs(S["dr"], HighpassFilter(30), Compressor(-18, 3, 8, 120), Reverb(0.35, 0.6, 0.15, 0.9, 1.0))
    e = fxs(S["ep"], HighpassFilter(150), Chorus(0.6, 0.3, 7, 0.2, 0.5), Delay(spb * 0.75, 0.3, 0.2), Reverb(0.6, 0.5, 0.25, 0.8, 1.0)) * dk
    b = fxs(pan(S["bs"], 0), HighpassFilter(30), LowpassFilter(1500), Compressor(-20, 4, 5, 80)) * duck(LL, kicks, 0.3, 0.12)
    p = fxs(S["pad"], HighpassFilter(250), Reverb(0.85, 0.5, 0.5, 0.6, 1.0)) * dk
    bl = fxs(pan(S["bell"], 0.25), HighpassFilter(400), Delay(spb * 0.75, 0.4, 0.35), Reverb(0.7, 0.5, 0.35, 0.8, 1.0))
    ll = fxs(pan(S["pl"], -0.25), HighpassFilter(200), LowpassFilter(3000), Reverb(0.6, 0.5, 0.3, 0.8, 1.0))
    mix = d * 0.9 + e * 0.55 + b * 0.75 + p * 0.45 + bl * 0.4 + ll * 0.25
    mix = sweep(mix, 0, 2 * bar, 500, 16000, 0.1)
    out, lu = master(mix, -12.0, L)
    print("menu LUFS", round(lu, 1))
    return out


# ================================================================ 勝ち・負けの短い曲
def win():
    bpm = 120
    spb = 60 / bpm
    T = lambda beat: beat * spb
    br = Part(0, 61, seed=31, jit=0.004, vj=5)    # ブラス
    st = Part(0, 48, seed=32, jit=0.006, vj=5)    # ストリングス
    dr = Part(128, 48, True, seed=33, jit=0.002)  # オーケストラ打楽器
    tp = Part(0, 56, seed=34, jit=0.004, vj=4)    # トランペット
    hits = [(0, 0.4, ["Bb2", "F3", "Bb3", "D4", "F4"]), (0.75, 0.4, ["Bb2", "F3", "Bb3", "D4", "F4"]),
            (1.5, 0.45, ["C3", "G3", "C4", "E4", "G4"]), (2, 6, ["D3", "A3", "D4", "F#4", "A4"])]
    for beat, d, ks in hits:
        for k in ks:
            br.add(T(beat), T(d), n(k), 112 if beat < 2 else 104)
            st.add(T(beat), T(d), n(k) + 12, 96)
        dr.add(T(beat), 0.5, KICK, 120)
        dr.add(T(beat), 2.0, CRASH, 110 if beat == 2 else 90)
    for i in range(8):
        dr.add(T(1.0 + i * 0.125), 0.1, SNARE, 60 + i * 7)
    for beat, d, s in [(2, 0.5, "A4"), (2.5, 0.5, "D5"), (3, 0.5, "F#5"), (3.5, 4, "A5")]:
        tp.add(T(beat), T(d), n(s), 108)
    L = T(8) + 1.5
    S = {k: render(p, L) for k, p in dict(br=br, st=st, dr=dr, tp=tp).items()}
    mix = (fxs(S["br"], HighpassFilter(80), Reverb(0.7, 0.5, 0.3, 0.8, 1.0)) * 0.6 +
           fxs(S["st"], HighpassFilter(150), Reverb(0.8, 0.5, 0.35, 0.7, 1.0)) * 0.45 +
           fxs(S["dr"], Reverb(0.6, 0.5, 0.25, 0.9, 1.0)) * 0.8 +
           fxs(pan(S["tp"], 0.15), HighpassFilter(200), Reverb(0.7, 0.5, 0.3, 0.8, 1.0)) * 0.5)
    n_ = len(mix)
    mix[-int(1.2 * SR):] *= np.linspace(1, 0, int(1.2 * SR))[:, None] ** 2
    out, lu = master(mix, -14.0, loop=False)
    print("win LUFS", round(lu, 1))
    return out


def lose():
    bpm = 72
    spb = 60 / bpm
    T = lambda beat: beat * spb
    pn = Part(0, 0, seed=41, jit=0.01, vj=6)      # ピアノ
    st = Part(0, 49, seed=42, jit=0.01, vj=4)     # ゆっくりストリングス
    pad = Part(0, 89, seed=43)
    tim = Part(0, 47, seed=44)                    # ティンパニ
    prog = [(0, ["D3", "A3", "D4", "F4"]), (2, ["Bb2", "F3", "Bb3", "D4"]), (4, ["G2", "D3", "G3", "Bb3"]),
            (6, ["A2", "E3", "A3", "C#4"])]
    for beat, ks in prog:
        for k in ks:
            st.add(T(beat), T(2.05), n(k), 78)
            pad.add(T(beat), T(2.05), n(k) + 12, 52)
    for k in ["D2", "A2", "D3", "F3"]:
        st.add(T(8), T(3), n(k), 74)
        pad.add(T(8), T(3), n(k) + 12, 50)
    for beat, d, s in [(0, 1, "A4"), (1, 1, "F4"), (2, 1, "D5"), (3, 1, "F4"), (4, 1, "D4"), (5, 1, "Bb3"),
                       (6, 0.5, "C#4"), (6.5, 0.5, "E4"), (7, 1, "A3"), (8, 3, "D4")]:
        pn.add(T(beat), T(d) * 1.2, n(s), 72)
    tim.add(0, 2.0, n("D2"), 100)
    tim.add(T(8), 2.0, n("D2"), 80)
    L = T(11) + 1.0
    S = {k: render(p, L) for k, p in dict(pn=pn, st=st, pad=pad, tim=tim).items()}
    mix = (fxs(pan(S["pn"], 0.1), HighpassFilter(80), Reverb(0.8, 0.5, 0.35, 0.8, 1.0)) * 0.7 +
           fxs(S["st"], HighpassFilter(60), Reverb(0.85, 0.5, 0.4, 0.7, 1.0)) * 0.5 +
           fxs(S["pad"], HighpassFilter(200), Reverb(0.9, 0.5, 0.5, 0.6, 1.0)) * 0.35 +
           fxs(S["tim"], Reverb(0.7, 0.5, 0.3, 0.8, 1.0)) * 0.6)
    mix[-int(1.5 * SR):] *= np.linspace(1, 0, int(1.5 * SR))[:, None] ** 2
    out, lu = master(mix, -15.0, loop=False)
    print("lose LUFS", round(lu, 1))
    return out


if "battle" in WHICH: write("bgm_battle", battle())
if "menu" in WHICH: write("bgm_menu", menu())
if "win" in WHICH: write("jingle_win", win())
if "lose" in WHICH: write("jingle_lose", lose())
