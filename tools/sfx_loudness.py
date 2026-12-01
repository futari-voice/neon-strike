# 新しい効果音の「聞こえる大きさ」を、いままでのゲームのバランスに合わせる
import sys, glob, os, numpy as np, soundfile as sf
from pedalboard import Pedalboard, HighpassFilter, HighShelfFilter, Compressor, Gain
SR = 44100
kw = Pedalboard([HighpassFilter(80), HighShelfFilter(1500, 4.0)])
def loud(x):
    y = kw(x.astype(np.float32), SR)
    w = int(0.1 * SR); h = w // 4
    r = [np.sqrt(np.mean(y[i:i + w] ** 2)) for i in range(0, max(1, len(y) - w + 1), h)] or [np.sqrt(np.mean(y ** 2))]
    return 20 * np.log10(max(r) + 1e-9)
OLD = "/home/claude/work/aud/old_audio/sfx"
ADJ = { "ar_reload": -2, "sniper_reload": -2, "shotgun_reload": -2}
for f in sorted(glob.glob(sys.argv[1] + "/*.wav")):
    n = os.path.basename(f)[:-4]
    x, _ = sf.read(f, dtype="float32"); o, _ = sf.read(f"{OLD}/{n}.wav", dtype="float32")
    if o.ndim > 1: o = o.mean(1)
    g = float(np.clip(loud(o) - loud(x) + ADJ.get(n, 0), -20, 12))
    pk = 20 * np.log10(np.abs(x).max())
    y = Pedalboard([Gain(g), Compressor(threshold_db=-4, ratio=12, attack_ms=0.3, release_ms=60)])(x, SR)
    m = np.abs(y).max()
    if m > 0.89: y = y * (0.89 / m)
    tgt = loud(o) + ADJ.get(n, 0)
    if "shot" in n or n in ("hurt", "death", "knife_hit"):
        # 銃声はぎゅっと詰めて（少し歪ませて）迫力を出す
        for _ in range(12):
            if loud(y) >= tgt - 0.7: break
            y = np.tanh(y / 0.89 * 1.25) / np.tanh(1.25) * 0.89
    if np.abs(y).max() > 0.89: y = y * (0.89 / np.abs(y).max())
    if loud(y) > tgt + 0.5: y = y * 10 ** ((tgt - loud(y)) / 20)
    sf.write(f, y, SR, subtype="PCM_16")
    print(f"{n:16s} gain {g:+5.1f}  now {loud(y):6.1f} old {loud(o):6.1f}")
