"""効果音 17 こを合成して assets/sfx/<名前>.wav に書く。標準ライブラリだけ・乱数は種を固定(何度回しても同じバイト列)。
16bit PCM・モノラル・44100 Hz。Phase 5 で作り込んだ(頭の粒・下支えの低音・きらめきの重ね、湧く・盾で受ける・ぶつかる・抜けたの音を足した)。
最大振幅は音ごとに -2 dBFS 以下(割れない。tests/test_sfx.gd が見る)。音程の揺らしは鳴らす側(audio/sfx.gd)。
上の部品(silence〜thump)は tools/gen_bgm.py も使う。変えると曲も変わるので、足す時は新しい部品にする。
写し元: parry-duel の tools/gen_sfx.py(コミット df8197f)。合成の部品(tone・hiss・thump・reverb など)を写し、音はこのゲームの物にした。
    python tools/gen_sfx.py
"""

import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets" / "sfx"
RATE = 44100
TAU = 2 * math.pi
RELEASE = int(0.003 * RATE)
HEAD_FADE = int(0.0005 * RATE)
TAIL_FADE = int(0.006 * RATE)


def silence(dur):
    return [0.0] * int(dur * RATE)


def tone(buf, at, dur, f0, f1=None, gain=1.0, decay=0.0, attack=0.0, bend=1.0):
    """正弦波 1 本を buf に足す。f0→f1 へ指数で滑り、exp(-decay*t) で消える。"""
    f1 = f1 or f0
    start = int(at * RATE)
    n = min(int(dur * RATE), len(buf) - start)
    phase = 0.0
    for i in range(n):
        t = i / RATE
        e = gain * math.exp(-decay * t) * min(1.0, (n - i) / RELEASE)
        if t < attack:
            e *= t / attack
        buf[start + i] += e * math.sin(phase)
        phase += TAU * f0 * (f1 / f0) ** ((i / n) ** bend) / RATE


def hiss(rng, buf, at, dur, f0, f1, q, gain=1.0, decay=0.0, mode=1):
    """帯域を f0→f1 へ動かしたノイズを buf に足す(状態変数フィルター)。mode: 0 低域・1 帯域・2 高域。"""
    start = int(at * RATE)
    n = min(int(dur * RATE), len(buf) - start)
    low = band = 0.0
    for i in range(n):
        x = i / n
        t = i / RATE
        f = 2 * math.sin(math.pi * min(f0 * (f1 / f0) ** x, 7000.0) / RATE)
        damp = min(1.0 / q, 2.0 / f - 0.5 * f - 0.05)
        high = rng.random() * 2 - 1 - low - damp * band
        band += f * high
        low += f * band
        e = math.exp(-decay * t) * min(1.0, (n - i) / RELEASE)
        buf[start + i] += gain * e * (low, band, high)[mode]


def norm(buf):
    peak = max(abs(s) for s in buf) or 1.0
    for i in range(len(buf)):
        buf[i] /= peak
    return buf


def drive(buf, amount):
    for i in range(len(buf)):
        buf[i] = math.tanh(buf[i] * amount)
    return buf


def mix(dst, src, at=0.0, gain=1.0):
    start = int(at * RATE)
    for i in range(min(len(src), len(dst) - start)):
        dst[start + i] += src[i] * gain


def burst(seed, dur, f0, f1, q, decay, mode=1):
    buf = silence(dur)
    hiss(random.Random(seed), buf, 0, dur, f0, f1, q, decay=decay, mode=mode)
    return norm(buf)


def lowpass(buf, fc, passes=2):
    a = 1 - math.exp(-TAU * fc / RATE)
    for _ in range(passes):
        y = 0.0
        for i in range(len(buf)):
            y += a * (buf[i] - y)
            buf[i] = y
    return buf


def reverb(buf, tail, size=0.7, damp=0.4, wet=0.2):
    """小さな部屋の響き(櫛形 4 本 + 全域通過 2 本)。尻に tail 秒を足し、そこで静かに消す。"""
    n = len(buf) + int(tail * RATE)
    dry = buf + [0.0] * (n - len(buf))
    out = [0.0] * n
    for d in (1116, 1188, 1277, 1356):
        line = [0.0] * d
        idx = 0
        store = 0.0
        for i in range(n):
            y = line[idx]
            store = y * (1 - damp) + store * damp
            line[idx] = dry[i] + store * size
            idx = (idx + 1) % d
            out[i] += y
    for d in (556, 441):
        line = [0.0] * d
        idx = 0
        for i in range(n):
            b = line[idx]
            x = out[i]
            line[idx] = x + b * 0.5
            out[i] = b - x
            idx = (idx + 1) % d
    k = wet * max(abs(s) for s in dry) / max(abs(s) for s in out)
    m = len(buf)
    for i in range(n):
        fade = 1.0 if i < m else 0.5 + 0.5 * math.cos(math.pi * (i - m) / (n - m))
        out[i] = (dry[i] + out[i] * k) * fade
    return out


def thump(dur, f0, f1, decay, amount=2.2):
    """低い胴(f0→f1 へ落ちる正弦 + 2 倍音)をつぶして倍音を足す。"""
    body = silence(dur)
    tone(body, 0, dur, f0, f1, decay=decay, bend=0.45)
    tone(body, 0, dur * 0.6, f0 * 2, f1 * 2, gain=0.5, decay=decay * 1.5, bend=0.45)
    return drive(norm(body), amount)


def crackle(seed, dur, density, decay):
    """はじける粒(ランダムな時刻の短いクリック)。爆発の破片・倒れた時のきらめきに重ねる。"""
    rng = random.Random(seed)
    out = silence(dur)
    n = len(out)
    for _ in range(int(density * dur)):
        at = int(rng.random() ** 1.6 * n)  # 頭に寄せる
        amp = (rng.random() * 0.6 + 0.4) * math.exp(-decay * at / RATE) * (1 if rng.random() < 0.5 else -1)
        for k in range(min(40, n - at)):
            out[at + k] += amp * math.exp(-k / 6.0) * (1 if k % 2 == 0 else -0.6)
    return norm(out)


def click(seed, gain=1.0):
    """打った瞬間の短い「カッ」(2〜5 kHz のノイズ 8 ms)。重い音の頭に重ねて輪郭を立てる。"""
    return [s * gain for s in burst(seed, 0.008, 5000, 2500, 1.1, 400, mode=1)]


def tap():
    # 弱打の「ペチッ」: 頭の粒 + 軽い胴。浮かせるだけの軽さ(音程の揺らしは audio/sfx.gd が鳴らすたびに替える)
    out = silence(0.12)
    mix(out, click(12), gain=0.5)
    mix(out, burst(11, 0.015, 2200, 1500, 1.0, 260), gain=0.6)
    mix(out, thump(0.08, 260, 160, 40, 1.6), gain=0.6)
    return lowpass(out, 6000)


def smash():
    # 溜め打ちの「ドゴッ」: 頭の粒 + 低い胴 + 中域の割れ + 下支えの低音 + 響き。溜めの段が上がるほど低く鳴らす(room_view)
    out = silence(0.38)
    mix(out, click(22), gain=0.7)
    mix(out, thump(0.3, 110, 45, 12, 2.6), gain=0.9)
    mix(out, burst(21, 0.05, 1800, 600, 0.9, 80), gain=0.75)
    tone(out, 0, 0.32, 58, 44, gain=0.45, decay=9)
    lowpass(out, 6500)
    return reverb(out, 0.18, size=0.65, damp=0.45, wet=0.18)


def chain():
    # 敵同士が当たる「ボコッ」+ 上の澄んだ音。連鎖の段ごとに音程を上げて鳴らす(FR-11。揺らさない)ので、真ん中の高さに置く
    out = silence(0.2)
    mix(out, click(32), gain=0.4)
    mix(out, thump(0.14, 200, 120, 22, 2.0), gain=0.8)
    mix(out, burst(31, 0.02, 2600, 1800, 1.2, 220), gain=0.45)
    tone(out, 0, 0.16, 660, 640, gain=0.35, decay=22)
    tone(out, 0.01, 0.14, 1320, 1290, gain=0.14, decay=28)
    return lowpass(out, 7000)


def bonk():
    # 飛んでいる敵どうし・敵が敵に当たった「ゴツッ」。小さく短く(連鎖の音より後ろ)
    out = silence(0.1)
    mix(out, thump(0.09, 300, 180, 40, 1.8), gain=0.8)
    mix(out, burst(41, 0.01, 3000, 2000, 1.2, 300), gain=0.4)
    return lowpass(out, 5000)


def bounce():
    # 壁や床で跳ねる「トン」。小さく
    out = silence(0.09)
    mix(out, thump(0.07, 160, 110, 45, 1.4))
    mix(out, burst(51, 0.006, 1800, 1200, 1.0, 400, mode=0), gain=0.3)
    return lowpass(out, 3200)


def pop():
    # 倒れて目を回す「ポワン」: 上がって下がる音 + 頭の上の星のきらめき
    out = silence(0.36)
    tone(out, 0, 0.3, 520, 260, gain=0.8, decay=9, bend=0.7)
    tone(out, 0, 0.3, 1040, 520, gain=0.25, decay=12, bend=0.7)
    for k, f in enumerate((2349.0, 2794.0, 3136.0)):
        tone(out, 0.06 + 0.05 * k, 0.12, f, gain=0.12, decay=30, attack=0.002)
    return lowpass(out, 6000)


def chain_end():
    # 連鎖の合計の「ジャーン」: 低い胴の支え + 4 音の和音 + 少しずらしたきらめき + 高い所のさらさら
    out = silence(0.75)
    mix(out, thump(0.3, 130, 65, 9, 1.8), gain=0.35)
    for f, gain in [(523.25, 1.0), (659.25, 0.8), (783.99, 0.7), (1046.5, 0.4)]:
        tone(out, 0, 0.75, f, gain=gain, decay=4, attack=0.004)
        tone(out, 0, 0.75, f * 1.003, gain=gain * 0.3, decay=4.5, attack=0.004)  # わずかにずらしてうならせる
    glint = silence(0.4)
    for f in (2093.0, 2637.0, 3136.0):
        tone(glint, 0, 0.4, f, gain=0.5, decay=9, attack=0.01)
    mix(out, norm(glint), at=0.05, gain=0.15)
    mix(out, burst(61, 0.5, 9000, 6000, 0.8, 7, mode=2), gain=0.05)
    lowpass(out, 8000)
    return reverb(out, 0.3, size=0.72, damp=0.4, wet=0.22)


def door():
    # 扉が開く「ガコン」+ きしみ
    out = silence(0.34)
    mix(out, thump(0.2, 90, 60, 14, 2.2), gain=0.8)
    mix(out, burst(71, 0.06, 900, 500, 0.8, 50, mode=0), gain=0.6)
    tone(out, 0.08, 0.2, 392, gain=0.3, decay=14)
    tone(out, 0.12, 0.2, 700, 560, gain=0.12, decay=10, bend=0.5)
    return lowpass(out, 4500)


def block():
    # 盾・重い敵に跳ね返された「カキン」: 金属っぽい高い音 2 本 + 頭の粒
    out = silence(0.24)
    mix(out, click(82), gain=0.5)
    tone(out, 0, 0.22, 1480, 1420, gain=0.7, decay=18)
    tone(out, 0, 0.18, 2210, 2150, gain=0.4, decay=24)
    tone(out, 0, 0.2, 3350, 3300, gain=0.12, decay=30)
    mix(out, burst(81, 0.012, 4000, 3000, 1.5, 300), gain=0.5)
    return lowpass(out, 9000)


def guard():
    # ボスが盾で受けた「ガィン」: 盾の跳ね返しより低く長い金属の音 + 胴
    out = silence(0.42)
    mix(out, thump(0.2, 140, 90, 18, 2.0), gain=0.6)
    for f, g, dec in ((740.0, 0.6, 9), (1110.0, 0.4, 12), (1665.0, 0.25, 16), (2220.0, 0.12, 20)):
        tone(out, 0, 0.42, f, f * 0.985, gain=g, decay=dec)
    mix(out, click(91), gain=0.6)
    lowpass(out, 7000)
    return reverb(out, 0.16, size=0.6, damp=0.5, wet=0.15)


def boom():
    # 爆発の「ドカン」: 低い胴 + 長いノイズ + はじける破片 + 響き
    out = silence(0.65)
    mix(out, click(93), gain=0.6)
    mix(out, thump(0.45, 80, 30, 7, 3.0), gain=0.9)
    mix(out, burst(91, 0.5, 1600, 200, 0.7, 7, mode=0), gain=0.9)
    mix(out, crackle(92, 0.4, 90, 6), at=0.03, gain=0.18)
    lowpass(out, 5500)
    return reverb(out, 0.25, size=0.7, damp=0.5, wet=0.2)


def hurt():
    # 自分が当たった「ドスッ」+ 下がる音
    out = silence(0.3)
    mix(out, click(101), gain=0.4)
    mix(out, thump(0.16, 180, 90, 25, 2.4), gain=0.8)
    tone(out, 0.02, 0.26, 440, 220, gain=0.5, decay=10, bend=0.6)
    return lowpass(out, 4500)


def shot():
    # 弾を撃つ「ポシュッ」: 下がる音 + 短い息のノイズ
    out = silence(0.18)
    tone(out, 0, 0.16, 1200, 500, gain=0.8, decay=18, bend=0.5)
    mix(out, burst(111, 0.05, 3000, 900, 0.8, 60, mode=1), gain=0.3)
    return lowpass(out, 6000)


def warn():
    # 予兆(構え)の「キュッ」: 短く高い 2 音
    out = silence(0.16)
    tone(out, 0, 0.06, 1760, gain=0.6, decay=30, attack=0.003)
    tone(out, 0.07, 0.08, 2093, gain=0.6, decay=30, attack=0.003)
    return lowpass(out, 7000)


def spawn():
    # 雑魚が湧いた「ポフッ」: 上がる柔らかい音 + 息のノイズ
    out = silence(0.24)
    tone(out, 0, 0.2, 300, 620, gain=0.6, decay=10, attack=0.01, bend=0.6)
    mix(out, burst(121, 0.15, 1200, 2400, 0.7, 18, mode=1), gain=0.3)
    return lowpass(out, 5000)


def clear():
    # 部屋を抜けた「タタッタン」: 上がる 3 音と和音
    out = silence(0.7)
    for k, f in enumerate((659.25, 783.99, 1046.5)):
        tone(out, 0.07 * k, 0.12, f, gain=0.6, decay=14, attack=0.003)
    for f, g in ((1046.5, 0.6), (1318.5, 0.45), (1568.0, 0.35)):
        tone(out, 0.22, 0.48, f, gain=g, decay=5, attack=0.004)
    lowpass(out, 8000)
    return reverb(out, 0.2, size=0.7, damp=0.4, wet=0.2)


def fail():
    # 失敗の「ブー」: 低く下がる 2 音
    out = silence(0.6)
    tone(out, 0, 0.26, 330, gain=0.6, decay=4, attack=0.01)
    tone(out, 0.28, 0.32, 262, 247, gain=0.6, decay=4, attack=0.01)
    return lowpass(out, 3000)


# (名前, 作り方, 最大振幅 dBFS)。同じ時に重なりやすい物(粒・跳ね・倒れる)は小さく、大盛り(連鎖の合計・爆発・溜め打ち)を前に
SOUNDS = [
    ("tap", tap, -9), ("smash", smash, -2), ("chain", chain, -4), ("bonk", bonk, -15), ("bounce", bounce, -14),
    ("pop", pop, -10), ("chain_end", chain_end, -3), ("door", door, -6), ("block", block, -8), ("guard", guard, -6),
    ("boom", boom, -2), ("hurt", hurt, -5), ("shot", shot, -12), ("warn", warn, -12), ("spawn", spawn, -12),
    ("clear", clear, -6), ("fail", fail, -8),
]


def finish(buf, peak_db):
    """頭と尻を短くフェードしてから、最大振幅を peak_db に合わせて 16bit にする。"""
    n = len(buf)
    faded = [s * min(1.0, i / HEAD_FADE, (n - 1 - i) / TAIL_FADE) for i, s in enumerate(buf)]
    scale = 10 ** (peak_db / 20) * 32767 / max(abs(s) for s in faded)
    return struct.pack("<%dh" % n, *(round(s * scale) for s in faded))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make, peak_db in SOUNDS:
        data = finish(make(), peak_db)
        with wave.open(str(OUT / (name + ".wav")), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(data)
        print("%-10s %4d ms  %5.1f dBFS" % (name, len(data) * 500 // RATE, peak_db))


if __name__ == "__main__":
    main()
