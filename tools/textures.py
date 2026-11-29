"""リアルよりのもよう（テクスチャ）を作る：色(_a) / でこぼこ(_n) / ざらざら(_r)
くりかえしてもつなぎ目が出ない（タイル）。使い方: python3 tools/textures.py game/textures
"""
import sys, os
import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "game/textures"
os.makedirs(OUT, exist_ok=True)
N = 512


def noise(beta, seed, n=N):
    """1/f^beta の つなぎ目のないノイズ（0〜1）"""
    rng = np.random.default_rng(seed)
    kx = np.fft.fftfreq(n)[:, None]
    ky = np.fft.fftfreq(n)[None, :]
    k = np.sqrt(kx ** 2 + ky ** 2)
    k[0, 0] = 1.0
    amp = 1.0 / k ** beta
    amp[0, 0] = 0.0
    f = amp * np.exp(1j * rng.uniform(0, 2 * np.pi, (n, n)))
    img = np.real(np.fft.ifft2(f))
    return (img - img.min()) / (img.max() - img.min() + 1e-9)


def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h)
    l = np.sqrt(dx * dx + dy * dy + nz * nz)
    n = np.stack([-dx / l, dy / l, nz / l], -1)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(name, albedo, height, rough, nstrength):
    a = np.clip(albedo, 0, 1)
    rough = np.broadcast_to(np.asarray(rough, dtype=float), height.shape)
    Image.fromarray((a * 255).astype(np.uint8)).save(f"{OUT}/{name}_a.png")
    Image.fromarray(normal(height, nstrength)).save(f"{OUT}/{name}_n.png")
    Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8), "L").save(f"{OUT}/{name}_r.png")
    print("saved", name)


def rgb(g, c):
    return np.stack([g * c[0], g * c[1], g * c[2]], -1)


yy, xx = np.mgrid[0:N, 0:N] / N

# コンクリート（明るめ・色はマテリアルでつける）
big, mid, fine = noise(1.6, 1), noise(1.1, 2), noise(0.4, 3)
stain = noise(1.9, 4)
g = 0.62 + (mid - 0.5) * 0.18 + (fine - 0.5) * 0.12 - np.clip(stain - 0.6, 0, 1) * 0.5
pits = (noise(0.2, 5) > 0.93) * 0.25
g = g - pits
save("concrete", rgb(g, (1, 1, 1)), fine * 0.6 + mid * 0.4 - pits, 0.82 + (fine - 0.5) * 0.2, 2.5)

# アスファルト（つぶつぶ＋水たまり）
grain = noise(0.15, 11)
speck = (grain > 0.78) * 0.35
puddle = np.clip((noise(2.0, 12) - 0.55) * 6, 0, 1)
g = 0.2 + (noise(1.2, 13) - 0.5) * 0.08 + speck * 0.5 - puddle * 0.06
save("asphalt", rgb(g, (1, 1, 1.03)), grain * 0.7 - puddle * 0.5, 0.85 - puddle * 0.75 - speck * 0.2, 3.0)

# 波板の鉄（コンテナ）：たてのでこぼこ＋さび・よごれ
ridge = 0.5 + 0.5 * np.sin(xx * 2 * np.pi * 10)
ridge = np.clip(ridge * 1.6 - 0.3, 0, 1)
streak = noise(1.4, 21)[:, :1].repeat(N, 1).T * 0.6 + noise(1.0, 22) * 0.4
rust = np.clip((noise(1.5, 23) - 0.62) * 5, 0, 1)
scratch = (noise(0.3, 24) > 0.9) * 0.15
g = 0.78 + (ridge - 0.5) * 0.12 - (streak - 0.5) * 0.2 + scratch
alb = rgb(g, (1, 1, 1)) * (1 - rust[..., None] * 0.6) + rust[..., None] * np.array([0.45, 0.22, 0.1])
save("metal", alb, ridge + noise(0.6, 25) * 0.1, 0.55 + rust * 0.35 - scratch, 6.0)

# 木の板（木箱）
plank = (yy * 4) % 1.0
gap = (plank < 0.03) * 1.0
grain = noise(1.0, 31)
grain = np.roll(grain, 0, 0)
wood_line = 0.5 + 0.5 * np.sin((xx * 3 + noise(1.6, 32) * 2.0) * 2 * np.pi * 6)
board = np.floor(yy * 4) / 4
tone = 0.85 + (np.sin(board * 37.0) * 0.5 + 0.5) * 0.15
g = (0.7 + (wood_line - 0.5) * 0.18 + (grain - 0.5) * 0.15) * tone * (1 - gap * 0.7)
save("wood", rgb(g, (0.62, 0.45, 0.27)), wood_line * 0.3 - gap, 0.8 + gap * 0.1, 3.5)

# 布（土のう）
weave = (np.sin(xx * 2 * np.pi * 96) * np.sin(yy * 2 * np.pi * 96)) * 0.5 + 0.5
g = 0.75 + (weave - 0.5) * 0.12 + (noise(1.3, 41) - 0.5) * 0.25 - np.clip(noise(1.8, 42) - 0.65, 0, 1) * 0.8
save("cloth", rgb(g, (0.72, 0.64, 0.46)), weave * 0.5 + noise(1.3, 41) * 0.5, 0.92 + (weave - 0.5) * 0.05, 2.0)

# 雪
soft = noise(1.8, 51)
g = 0.9 + (soft - 0.5) * 0.08 + (noise(0.5, 52) - 0.5) * 0.04
alb = rgb(g, (0.95, 0.97, 1.0))
save("snow", alb, soft * 0.8 + noise(0.5, 52) * 0.2, 0.72 + (noise(0.4, 53) - 0.5) * 0.2, 2.0)

# レンガの砂岩（遺跡）
rows = 8
r = yy * rows
row = np.floor(r)
off = (row % 2) * 0.5
cols = (xx * 4 + off / 1.0) % 1.0
mortar = ((r % 1.0) < 0.07) | (cols < 0.035)
brick_id = np.floor(xx * 4 + off) + row * 7
tone = 0.88 + ((np.sin(brick_id * 12.9898) * 43758.5453) % 1.0) * 0.18
chip = noise(0.9, 61)
g = (0.78 + (chip - 0.5) * 0.2) * tone
g = np.where(mortar, 0.55 + (noise(0.5, 62) - 0.5) * 0.1, g)
h = np.where(mortar, 0.0, 0.6 + chip * 0.4)
save("bricks", rgb(g, (0.86, 0.66, 0.44)), h, np.where(mortar, 0.95, 0.85), 4.0)

# 砂（風のもよう）
warp = noise(1.7, 71)
rip = 0.5 + 0.5 * np.sin((yy + warp * 0.35) * 2 * np.pi * 14)
g = 0.82 + (rip - 0.5) * 0.06 + (noise(0.3, 72) - 0.5) * 0.12
save("sand", rgb(g, (0.88, 0.72, 0.5)), rip * 0.6 + noise(0.3, 72) * 0.4, 0.95, 2.5)

# 岩
rk = noise(1.3, 81) * 0.6 + noise(0.7, 82) * 0.4
g = 0.6 + (rk - 0.5) * 0.45
save("rock", rgb(g, (1, 1, 1)), rk, 0.88 + (rk - 0.5) * 0.1, 5.0)

# ビルのかべ（ネオンシティ）
panel = ((xx * 4) % 1.0 < 0.012) | ((yy * 4) % 1.0 < 0.012)
g = 0.6 + (noise(1.2, 91) - 0.5) * 0.15 - panel * 0.25 - np.clip(noise(1.9, 92) - 0.6, 0, 1) * 0.4
save("panel", rgb(g, (1, 1, 1)), np.where(panel, 0.0, 0.7) + noise(0.5, 93) * 0.3, 0.75 + panel * 0.1, 3.0)
