# 街の環境音：遠くの車のゴーッという音（海の音をこもらせる）＋ときどき遠くを飛ぶヘリ
import numpy as np, soundfile as sf, os, sys
sys.argv = [sys.argv[0], "/tmp/amb_out"]
exec(open("/home/claude/work/aud/music.py").read().split("# ---------------------------------------------------------------- ドラムの書き方")[0])
L = 22.0
sea = Part(0, 122, seed=1, jit=0, vj=0); heli = Part(0, 125, seed=2, jit=0, vj=0); wind = Part(0, 122, seed=3, jit=0, vj=0)
for t in np.arange(-2, L + 2, 4.0):
    sea.add(max(0, t), 5.0, n("C4"), 100); wind.add(max(0, t + 2), 5.0, n("G4"), 90)
heli.add(4.0, 9.0, n("C3"), 90)
LL = L + 3
a = fxs(render(sea, LL), LowpassFilter(500), HighpassFilter(40))
w = fxs(render(wind, LL), LowpassFilter(1200), HighpassFilter(200))
h = fxs(render(heli, LL), LowpassFilter(900), Reverb(0.9, 0.6, 0.6, 0.4, 1.0))
env = np.interp(np.arange(len(h)) / SR, [0, 4, 8, 13, 17, LL], [0, 0, 1, 1, 0, 0])[:, None]
mix = a * 1.0 + w * 0.35 + h * env * 0.25
out, lu = master(mix, -13.0, L)
sf.write("/tmp/amb.wav", out, SR, subtype="PCM_16")
os.system("ffmpeg -v error -y -i /tmp/amb.wav -c:a libvorbis -q:a 4 /home/claude/work/aud/out_music/ambience_city.ogg")
print("amb", lu)
