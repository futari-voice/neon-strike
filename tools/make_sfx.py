# -*- coding: utf-8 -*-
# NEON STRIKE 効果音づくり：CC0 の本物の録音（Freesound / Kenney）を切って・重ねて・整える
import os, sys, numpy as np, soundfile as sf
from scipy.signal import resample, resample_poly
from fractions import Fraction
from pedalboard import (Pedalboard, HighpassFilter, LowpassFilter, PeakFilter, LowShelfFilter,
                        HighShelfFilter, Compressor, Distortion, Reverb, Delay, Gain)

SR = 44100
SRC = "/home/claude/work/aud/src"
K = "/home/claude/dl/Calinou_kenney-interface-sounds/addons/kenney_interface_sounds"
U = "/home/claude/dl/Calinou_kenney-ui-audio/addons/kenney_ui_audio"
OUT = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/work/aud/out_sfx"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def load(path):
    if not path.startswith("/"):
        path = f"{SRC}/{path}.wav"
    x, sr = sf.read(path, dtype="float32")
    if x.ndim > 1:
        x = x.mean(1)
    if sr != SR:
        x = resample(x, int(len(x) * SR / sr)).astype(np.float32)
    return fades(x, 0.0, 0.02)  # 終わりをなめらかに（プチッと鳴らない）


def seg(x, t0, t1=None, fi=0.002, fo=0.01):
    a = int(t0 * SR)
    b = len(x) if t1 is None else min(len(x), int(t1 * SR))
    y = x[a:b].copy()
    return fades(y, fi, fo)


def fades(y, fi=0.002, fo=0.01):
    y = y.copy()
    ni, no = min(len(y), int(fi * SR)), min(len(y), int(fo * SR))
    if ni > 0:
        y[:ni] *= np.linspace(0, 1, ni)
    if no > 0:
        y[-no:] *= np.linspace(1, 0, no) ** 2
    return y


def speed(x, r):
    # r > 1 で高く・短く（テープの早回し）
    f = Fraction(1.0 / r).limit_denominator(400)
    return resample_poly(x, f.numerator, f.denominator).astype(np.float32)


def fx(x, *plugins):
    return Pedalboard(list(plugins))(x.astype(np.float32), SR)


def mix(length, *parts):
    # parts: (signal, start_sec, gain)
    y = np.zeros(int(length * SR), np.float32)
    for s, t, g in parts:
        a = int(t * SR)
        if a >= len(y):
            continue
        n = min(len(s), len(y) - a)
        y[a:a + n] += s[:n] * g
    return y


def trim_start(x, th_db=-45):
    th = 10 ** (th_db / 20) * np.abs(x).max()
    i = int(np.argmax(np.abs(x) > th))
    return x[max(0, i - 16):]


def fit(x, length, fo=0.03):
    n = int(length * SR)
    if len(x) < n:
        x = np.concatenate([x, np.zeros(n - len(x), np.float32)])
    return fades(x[:n], 0.0, fo)


def peak(x, db):
    x = x - np.mean(x)
    m = np.abs(x).max() + 1e-9
    return (x / m * 10 ** (db / 20)).astype(np.float32)


def save(name, x, length=None, db=-1.0, fo=0.03):
    x = fx(x, HighpassFilter(28))
    if length:
        x = fit(x, length, fo)
    else:
        x = fades(x, 0.0, fo)
    x = peak(x, db)
    sf.write(f"{OUT}/{name}.wav", x, SR, subtype="PCM_16")


def tail(x, room=0.55, wet=0.25, lp=6000, pre=0.0):
    # 屋外っぽいひびき（短い反射＋残響）
    w = fx(x, Delay(delay_seconds=0.09 + pre, feedback=0.25, mix=1.0), LowpassFilter(lp),
           Reverb(room_size=room, damping=0.6, wet_level=1.0, dry_level=0.0, width=0.0))
    return x + w * wet


# ------------------------------------------------------------ 素材
ak = load("gun_ak47_shot"); awp = load("gun_awp_shot"); de = load("gun_deagle_shot")
tom = load("gun_tommy_shot"); expl = load("gun_explosion")
akr = load("gun_ak47_reload"); awr = load("gun_awp_reload"); der = load("gun_deagle_reload")
click = load("gun_ak47_click"); throw = load("gun_grenade_throw")
walk = load("fps_walking"); wchg = load("fps_weapon_change"); land0 = load("fps_land")
jmp = [load("fps_jump_a"), load("fps_jump_b"), load("fps_jump_c")]
brk = load("plat_break"); fall = load("plat_fall")

body = fx(de, LowpassFilter(220), Gain(6))            # 低い「ドン」
crack = fx(awp[: int(0.05 * SR)], HighpassFilter(2500))  # するどい「パン」

# ------------------------------------------------------------ 銃（自分）
for i, (r, eq) in enumerate([(1.0, 0.0), (0.965, 1.5), (1.035, -1.0)]):
    s = speed(ak, r)
    s = fx(s, PeakFilter(180, eq + 3.0, 0.8), PeakFilter(3200, -2.0, 1.0), Compressor(-14, 3, 1, 80))
    s = mix(0.7, (s, 0, 1.0), (speed(body, r)[: int(0.18 * SR)], 0, 0.55),
            (fx(click[: int(0.06 * SR)], HighpassFilter(1500)), 0.004, 0.25))
    s = tail(s, room=0.45, wet=0.22, lp=5200)
    save(f"ar_shot_{i}", s, 0.7, -0.8, 0.15)

# ショットガン：Desert Eagle（太い）＋AK（低くした破裂）＋AWP の頭（するどさ）
sg = mix(1.4, (speed(de, 0.78), 0, 0.9), (speed(ak, 0.72), 0, 0.8), (crack, 0, 0.6),
         (fx(speed(body, 0.7), Gain(2)), 0, 0.7))
sg = fx(sg, LowShelfFilter(90, 5, 0.7), PeakFilter(2500, -3, 0.8), Distortion(4), Compressor(-12, 4, 1, 120))
sg = tail(sg, room=0.6, wet=0.3, lp=4500)
save("shotgun_shot", sg, 1.4, -1.0, 0.4)

# スナイパー：AWP ＋ 低音 ＋ 遠くまで返ってくるこだま
sn = mix(2.4, (speed(awp, 0.93), 0, 1.0), (speed(body, 0.85), 0, 0.6), (crack, 0, 0.35))
sn = fx(sn, LowShelfFilter(100, 4, 0.7), Compressor(-12, 3, 1, 150))
echo = fx(sn, LowpassFilter(2600), Delay(delay_seconds=0.32, feedback=0.42, mix=1.0),
          Reverb(room_size=0.85, damping=0.55, wet_level=1.0, dry_level=0.0, width=0.0))
sn = sn + echo * 0.35
save("sniper_shot", sn, 2.4, -1.0, 0.8)

# ------------------------------------------------------------ 銃（てき）：ちがう銃声＋遠めのひびき
for i, r in enumerate([1.0, 0.95, 1.05]):
    s = fx(speed(tom, r), HighpassFilter(120), LowpassFilter(7500), PeakFilter(250, 3, 0.8))
    s = mix(0.9, (s, 0, 1.0), (speed(body, r)[: int(0.15 * SR)], 0, 0.3))
    s = tail(s, room=0.6, wet=0.4, lp=3500, pre=0.03)
    save(f"bot_shot_{i}", s, 0.9, -3.0, 0.3)
save("bot_shotgun", tail(fx(sg, LowpassFilter(6000)), room=0.7, wet=0.35, lp=3000, pre=0.03), 1.3, -3.0, 0.4)
save("bot_sniper", tail(fx(sn, LowpassFilter(5500)), room=0.8, wet=0.3, lp=2500, pre=0.04), 2.3, -3.0, 0.8)

# ------------------------------------------------------------ リロード（ゲームのリロード時間に合わせて並べる）
# AR 2.0秒：マガジンを抜く → 入れる → コッキング
ar_r = mix(2.0, (seg(akr, 0.0, 0.45), 0.0, 1.0), (seg(akr, 0.70, 1.25), 0.48, 1.0), (seg(akr, 1.58, 2.30), 1.18, 1.0))
save("ar_reload", fx(ar_r, HighpassFilter(150), PeakFilter(2500, 2, 1.0)), 2.0, -2.0, 0.1)

# スナイパー 2.8秒
sn_r = mix(2.8, (seg(awr, 0.20, 3.05), 0.0, 1.0))
save("sniper_reload", fx(sn_r, HighpassFilter(150)), 2.8, -2.0, 0.1)
# うったあとのボルト操作
save("sniper_bolt", fx(speed(seg(awr, 1.88, 2.66), 1.07), HighpassFilter(200)), 0.7, -3.0, 0.05)

# ショットガン：ポンプ（AK のコッキングを少し低く）
pump = speed(seg(akr, 1.62, 2.18), 0.92)
save("shotgun_pump", fx(pump, HighpassFilter(120), LowShelfFilter(300, 3, 0.7)), 0.6, -3.0, 0.05)
# ショットガン リロード 2.4秒：弾を3発こめる → ポンプ
shell = [seg(der, 2.20, 2.48), seg(der, 3.28, 3.52)]
parts = [(speed(shell[i % 2], [0.9, 0.84, 0.95][i]), 0.15 + i * 0.5, 0.9) for i in range(3)]
parts.append((pump, 1.78, 1.0))
save("shotgun_reload", fx(mix(2.4, *parts), HighpassFilter(150)), 2.4, -2.0, 0.1)

# 弾切れのカチッ
save("empty", fx(seg(click, 0.0, 0.12), HighpassFilter(600)), 0.12, -5.0, 0.03)
# 武器もちかえ
save("switch", fx(seg(wchg, 0.0, 0.4), HighpassFilter(150)), 0.38, -3.0, 0.04)

# ------------------------------------------------------------ ナイフ
whoosh = fx(seg(throw, 0.04, 0.55, 0.03, 0.08), HighpassFilter(300))
save("knife_swing", fx(speed(whoosh, 1.7), PeakFilter(3000, 3, 0.7)), 0.3, -4.0, 0.05)
thud = fx(fades(speed(body, 1.4)[: int(0.14 * SR)], 0.0, 0.06), LowpassFilter(400))
crunch = fx(fades(speed(brk, 0.8)[: int(0.11 * SR)], 0.001, 0.05), LowpassFilter(3500), HighpassFilter(200))
stab = mix(0.3, (thud, 0, 1.0), (crunch, 0.003, 0.6), (speed(whoosh, 2.2)[int(0.08 * SR):], 0, 0.2))
save("knife_hit", fx(stab, Compressor(-15, 3)), 0.3, -2.0, 0.08)

# ------------------------------------------------------------ 足音・ジャンプ・着地
on = [0.07, 0.47, 0.82, 1.28, 1.71, 2.09, 2.50, 2.93]
steps = []
for t in on:
    a = int((t - 0.03) * SR)
    w = walk[max(0, a): a + int(0.25 * SR)]
    i = int(np.argmax(np.abs(w) > 0.3 * np.abs(w).max()))
    steps.append(w[max(0, i - 40): max(0, i - 40) + int(0.16 * SR)])
steps.sort(key=lambda s: -np.abs(s).max())
for i in range(4):
    s = fx(steps[i], HighpassFilter(70), LowShelfFilter(220, 4, 0.7), HighShelfFilter(6000, -3))
    save(f"step_{i}", s, 0.16, -4.0, 0.06)
save("jump", fx(seg(jmp[0], 0.0, 0.3), HighpassFilter(150)), 0.28, -8.0, 0.08)
ld = mix(0.3, (speed(steps[0], 0.8), 0, 1.0), (speed(steps[1], 0.9), 0.012, 0.8), (fx(speed(body, 1.6), LowpassFilter(200)), 0, 0.25))
save("land", fx(ld, LowShelfFilter(180, 5, 0.7), Compressor(-15, 3)), 0.3, -3.0, 0.1)

# ------------------------------------------------------------ 弾がかすめる・着弾
for i, r in enumerate([2.3, 2.0, 2.6]):
    w = fx(speed(whoosh, r), HighpassFilter(1200), LowpassFilter(7000))
    c = fx(ak[: int(0.03 * SR)], HighpassFilter(3500))
    save(f"whiz_{i}", mix(0.3, (c, 0, 0.25), (w, 0.01, 1.0)), 0.3, -4.0, 0.06)
for i, (r, n) in enumerate([(1.35, 0.12), (1.15, 0.12), (0.95, 0.35)]):
    b = fx(speed(brk, r), HighpassFilter(250))
    c = fx(speed(click[: int(0.04 * SR)], 1.3), HighpassFilter(1000))
    save(f"impact_{i}", mix(n, (c, 0, 0.6), (b, 0.002, 1.0)), n, -4.0, 0.04 if n < 0.2 else 0.12)

# ------------------------------------------------------------ ダメージ・たおれる
hurt = mix(0.25, (fx(speed(de, 0.55), LowpassFilter(900)), 0, 1.0), (fx(seg(jmp[1], 0.0, 0.2), HighpassFilter(300)), 0.01, 0.6))
save("hurt", fx(hurt, Compressor(-15, 3)), 0.22, -3.0, 0.08)
dth = mix(1.2, (fx(speed(de, 0.45), LowpassFilter(700)), 0, 1.0),
          (fx(expl, LowpassFilter(400)), 0.02, 0.45), (fx(speed(wchg, 0.75), HighpassFilter(200)), 0.25, 0.35))
save("death", fx(dth, LowShelfFilter(120, 4, 0.7), Compressor(-14, 3)), 1.2, -2.0, 0.5)
bd = mix(0.9, (fx(speed(wchg, 0.8), HighpassFilter(150)), 0.0, 0.6), (fx(speed(body, 1.3)[: int(0.15 * SR)], LowpassFilter(350)), 0.32, 1.0),
         (speed(steps[0], 0.7), 0.33, 0.9), (speed(steps[2], 0.75), 0.45, 0.6))
save("bot_death", fx(bd, LowShelfFilter(160, 4, 0.7)), 0.9, -3.0, 0.2)

# ------------------------------------------------------------ ヒットマーカー・キル
tick = load(f"{K}/click_001.wav"); ping = load(f"{K}/glass_002.wav"); ping2 = load(f"{K}/glass_001.wav")
bong = load(f"{K}/bong_001.wav"); conf = load(f"{K}/confirmation_003.wav")
save("hit", fx(seg(tick, 0, 0.06), HighpassFilter(1200)), 0.08, -6.0, 0.02)
save("head", mix(0.4, (fx(seg(tick, 0, 0.06), HighpassFilter(1200)), 0, 0.7), (speed(ping, 1.12), 0.004, 0.8),
                 (fx(speed(ping2, 1.5), LowpassFilter(6000)), 0.004, 0.35)), 0.4, -4.0, 0.15)
kill = mix(0.6, (fx(speed(body, 1.3), LowpassFilter(300)), 0, 0.8), (speed(bong, 0.85), 0, 0.6),
           (speed(ping2, 1.25), 0.005, 0.7), (fx(seg(tick, 0, 0.06), HighpassFilter(1200)), 0, 0.5))
save("kill", fx(kill, Compressor(-16, 3), Reverb(0.3, 0.6, 0.12, 0.9)), 0.6, -4.0, 0.2)

# ------------------------------------------------------------ メニュー・試合の合図
save("ui_click", fx(trim_start(load(f"{U}/click1.wav")), HighpassFilter(300)), 0.08, -7.0, 0.02)
save("ui_select", fx(trim_start(load(f"{U}/switch3.wav")), HighpassFilter(200)), 0.22, -6.0, 0.08)
save("beep", fx(speed(ping, 0.85), Reverb(0.2, 0.7, 0.1, 0.9)), 0.18, -6.0, 0.06)
go = mix(0.9, (fx(speed(conf, 0.9), LowpassFilter(7000)), 0, 0.7), (fx(speed(body, 0.9), LowpassFilter(250)), 0, 0.8),
         (fx(speed(whoosh, 0.8), HighpassFilter(400)), 0, 0.35))
save("go", fx(go, Reverb(0.4, 0.6, 0.15, 0.9)), 0.9, -3.0, 0.3)
rise = fx(whoosh[::-1].copy(), HighpassFilter(500))
sp = mix(0.5, (speed(rise, 1.2), 0, 0.8), (fx(seg(wchg, 0.25, 0.4), HighpassFilter(200)), 0.3, 0.7))
save("spawn", sp, 0.5, -4.0, 0.08)
print("done", len(os.listdir(OUT)))
