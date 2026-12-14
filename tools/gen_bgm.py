"""BGM 5 曲(タイトルとメニューの曲 title と、区域 1〜4 に 1 曲ずつ。FR-30)を合成して assets/bgm/title.wav・area<N>.wav に書く。標準ライブラリだけ・乱数は種を固定(何度回しても同じバイト列)。
16bit PCM・モノラル・44100 Hz。WAV に smpl の塊で繰り返しの頭と終わりを書く(Godot の取り込みが読んで繰り返す)。WAV は git に入れない(tools/gd.py が無ければ作る)。
1 周ぴったりに音を置いて尾は頭へ回し、響きは 2 周つないで掛けて後ろの 1 周を取る。最後に頭と尻を数 ms だけ 0 へ寄せる(継ぎ目で振幅が飛ばない)。
写し元: parry-duel の tools/gen_bgm.py(コミット df8197f)。音色(撥弦・持続音・太鼓)と響き・EQ・継ぎ目の作り方を写し、ogg・試聴ページ・合図の帯域の削りは外した。
    python tools/gen_bgm.py            5 曲を書く
    python tools/gen_bgm.py --check    作り直して、今のファイルとバイト列が同じかを見る(書かない)
"""

import hashlib
import math
import random
import struct
import sys
from pathlib import Path

from gen_sfx import RATE, TAU, burst, hiss, lowpass, mix, norm, reverb, silence, thump, tone

OUT = Path(__file__).resolve().parents[1] / "assets" / "bgm"
PEAK_DB = -6.0  # 最大振幅(dBFS)。曲の大きさはゲームの側(balance.gd の BGM_VOLUME_DB)で下げる
SEAM_FADE = int(0.004 * RATE)  # 頭と尻を 0 へ寄せる長さ(サンプル)
SIZE = 4096  # 波形表の長さ


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def rms(buf):
    return math.sqrt(sum(s * s for s in buf) / len(buf)) or 1e-12


def put(dst, src, at, gain=1.0):
    """src を dst の at サンプル目から足す。1 周の終わりを越えた分は頭へ回す(ループの継ぎ目で音が切れない)。"""
    n = len(dst)
    at %= n
    i = 0
    while i < len(src):
        k = min(len(src) - i, n - at)
        dst[at:at + k] = [d + s * gain for d, s in zip(dst[at:at + k], src[i:i + k])]
        i += k
        at = 0


# ---- 音色 -------------------------------------------------------------------------------------------

_cache = {}


def table(amps):
    """1 周期の波形(amps[k-1] が k 倍音の大きさ)。補間のために頭の 1 点を尻に足しておく。"""
    key = ("table", amps)
    if key not in _cache:
        t = norm([sum(a * math.sin(TAU * k * j / SIZE) for k, a in enumerate(amps, 1)) for j in range(SIZE)])
        _cache[key] = t + t[:1]
    return _cache[key]


def bowed(amps, m, dur, attack, release, cents=(-7, 0, 6)):
    """弦の合奏のような持続音。少しずらした数本を重ねてうならせる。dur 秒の後、release 秒で消える。"""
    key = ("bowed", amps, m, round(dur, 4), attack, release, cents)
    if key in _cache:
        return _cache[key]
    tab = table(amps)
    n = int((dur + release) * RATE)
    out = [0.0] * n
    rng = random.Random(m * 131 + len(cents))
    for c in cents:
        inc = SIZE * hz(m) * 2 ** (c / 1200) / RATE
        p = rng.random() * SIZE
        for i in range(n):
            j = int(p)
            a = tab[j]
            out[i] += a + (tab[j + 1] - a) * (p - j)
            p += inc
            if p >= SIZE:
                p -= SIZE
    k = 1 / len(cents)
    a, d = max(1, int(attack * RATE)), int(dur * RATE)
    for i in range(n):
        if i < a:
            e = 0.5 - 0.5 * math.cos(math.pi * i / a)
        elif i < d:
            e = 1.0
        else:
            e = 0.5 + 0.5 * math.cos(math.pi * (i - d) / (n - d))
        out[i] *= e * k
    _cache[key] = out
    return out


def pluck(m, dur, decay, bright, variant=0):
    """弦をはじく音(Karplus-Strong)。decay 秒で −60 dB。bright は最初のノイズを丸める Hz。dur 秒の後は 0.05 秒で消す。"""
    key = ("pluck", m, round(dur, 4), decay, bright, variant)
    if key in _cache:
        return _cache[key]
    period = RATE / hz(m)
    size = int(period - 0.6)
    frac = period - 0.5 - size
    c = (1 - frac) / (1 + frac)
    rng = random.Random(m * 977 + variant)
    line = lowpass([rng.random() * 2 - 1 for _ in range(size)], bright, 2)
    mean = sum(line) / size
    line = [x - mean for x in line]
    g = 0.001 ** (period / (decay * RATE))
    n = int((dur + 0.05) * RATE)
    out = [0.0] * n
    idx = 0
    prev = ax = ay = 0.0
    for i in range(n):
        x = line[idx]
        out[i] = x
        y = g * 0.5 * (x + prev)
        prev = x
        ay = c * (y - ay) + ax
        ax = y
        line[idx] = ay
        idx += 1
        if idx == size:
            idx = 0
    r = int(0.05 * RATE)
    for i in range(n - r, n):
        out[i] *= 0.5 + 0.5 * math.cos(math.pi * (i - (n - r)) / r)
    out = norm(out)
    _cache[key] = out
    return out


def drum(seed, dur, f0, f1, decay, modes, skin, amount):
    """膜の太鼓。音程の落ちる胴 + 円い膜の整数倍でない倍音 + 打った所のノイズ + 小さな部屋の響き。"""
    out = silence(dur)
    mix(out, thump(dur, f0, f1, decay, amount))
    for ratio, gain, dec in modes:
        tone(out, 0, dur, f0 * ratio, f1 * ratio, gain=gain, decay=dec, bend=0.45)
    mix(out, burst(seed, 0.04, skin, skin * 0.5, 0.8, 70, mode=0), gain=0.3)
    out = lowpass(out, 3000, 1)
    return norm(reverb(norm(out), 0.2, size=0.7, damp=0.45, wet=0.15))


def snare(seed):
    """小太鼓: 短い胴の音 + 帯域のノイズ。"""
    out = silence(0.22)
    tone(out, 0, 0.22, 200, 170, gain=0.7, decay=22)
    mix(out, burst(seed, 0.22, 2600, 1500, 0.7, 14, mode=1), gain=0.9)
    return norm(reverb(norm(out), 0.1, size=0.6, damp=0.5, wet=0.15))


def shaker(seed):
    """高い所だけのノイズの粒。拍を刻む。"""
    out = silence(0.06)
    hiss(random.Random(seed), out, 0, 0.06, 7000, 6500, 1.2, decay=30, mode=2)
    return norm(out)


# ---- 仕上げ(響き・EQ) ---------------------------------------------------------------------------------

def hall(buf, size, damp, wet, predelay=0.02):
    """広い部屋の響き(櫛形 8 本 + 全域通過 4 本)。同じ長さで返す。wet は響きの RMS を元の RMS の何倍にするか。"""
    n = len(buf)
    pd = int(predelay * RATE)
    x = [0.0] * pd + buf[:n - pd]
    acc = [0.0] * n
    for d in (1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617):
        line = [0.0] * d
        idx = 0
        store = 0.0
        for i in range(n):
            y = line[idx]
            store = y * (1 - damp) + store * damp
            line[idx] = x[i] + store * size
            idx += 1
            if idx == d:
                idx = 0
            acc[i] += y
    for d in (556, 441, 341, 225):
        line = [0.0] * d
        idx = 0
        for i in range(n):
            b = line[idx]
            v = acc[i]
            line[idx] = v + b * 0.5
            acc[i] = b - v
            idx += 1
            if idx == d:
                idx = 0
    k = wet * rms(buf) / rms(acc)
    return [a + b * k for a, b in zip(buf, acc)]


def biquad(buf, b0, b1, b2, a1, a2):
    out = [0.0] * len(buf)
    x1 = x2 = y1 = y2 = 0.0
    for i, x in enumerate(buf):
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        out[i] = y
    return out


def filt(buf, kind, f, q=0.7071):
    """RBJ の式の 2 次フィルター(lp・hp)。"""
    w = TAU * f / RATE
    cs, al = math.cos(w), math.sin(w) / (2 * q)
    if kind == "lp":
        b = ((1 - cs) / 2, 1 - cs, (1 - cs) / 2)
    else:
        b = ((1 + cs) / 2, -(1 + cs), (1 + cs) / 2)
    den = (1 + al, -2 * cs, 1 - al)
    return biquad(buf, b[0] / den[0], b[1] / den[0], b[2] / den[0], den[1] / den[0], den[2] / den[0])


def master(dry, size, damp, wet, top, extra=None):
    """1 周の dry に響きと EQ を掛ける。2 周つないで掛け、後ろの 1 周を取る(響きの尾と EQ の状態が頭に回った形になる)。
    extra(高い所だけの粒)は低域通過を通さずに後から足す。"""
    n = len(dry)
    x = hall(dry + dry, size, damp, wet)
    x = filt(x, "hp", 35)
    x = filt(filt(x, "lp", top), "lp", top)
    out = x[n:]
    if extra is not None:
        out = [a + b for a, b in zip(out, extra)]
    return out


# ---- 曲の部品 ------------------------------------------------------------------------------------------

def lines(chords, cap):
    """和音の並び [(拍, 長さ, [音...])] を、声部ごとの音符 [(拍, 長さ, 音)] にする。同じ音が続けば cap 拍までつなぐ。"""
    out = []
    for v in range(len(chords[0][2])):
        cur = None
        for at, length, notes in chords:
            m = notes[v]
            if cur and cur[2] == m and cur[1] + length <= cap:
                cur[1] += length
            else:
                if cur:
                    out.append(tuple(cur))
                cur = [at, length, m]
        out.append(tuple(cur))
    return out


class Song:
    """1 周の箱。bars 小節(4/4)・bpm。音は at(拍)で置く。"""

    def __init__(self, bpm, bars, seed):
        self.beat = 60 / bpm
        self.bars = bars
        self.n = int(round(bars * 4 * self.beat * RATE))
        self.out = [0.0] * self.n
        self.high = [0.0] * self.n  # 高い粒(低域通過を通さない)
        self.rng = random.Random(seed)

    def at(self, beat, jitter=0.003):
        return int((beat * self.beat + self.rng.uniform(-jitter, jitter)) * RATE)

    def drums(self, kit, pattern, from_bar=0, fill=None):
        """pattern: {楽器: [16 分の位置, ...]}(1 小節)。fill は最後の小節の差し替え。"""
        for bar in range(from_bar, self.bars):
            pat = fill if fill is not None and bar == self.bars - 1 else pattern
            for name, slots in pat.items():
                sounds, gain = kit[name]
                for slot in slots:
                    v = 1.0 if slot % 4 == 0 else 0.8
                    dst = self.high if name == "hat" else self.out
                    put(dst, sounds[self.rng.randrange(len(sounds))], self.at(bar * 4 + slot / 4, 0.002), gain * v * self.rng.uniform(0.9, 1.0))

    def bass(self, roots, slots, gain, decay=0.5, octave_slots=()):
        """1 小節ごとの根音 roots を、16 分の位置 slots ではじく(octave_slots は 1 オクターブ上)。"""
        for bar, r in enumerate(roots):
            for slot in slots:
                m = r + (12 if slot in octave_slots else 0)
                put(self.out, pluck(m, 0.2, decay, 1300, self.rng.randrange(3)), self.at(bar * 4 + slot / 4), gain * self.rng.uniform(0.9, 1.0))

    def pad(self, chords, amps, gain, attack=0.4, release=0.8):
        """1 小節ごとの和音 chords を持続音で。"""
        for a, length, m in lines([(i * 4, 4, c) for i, c in enumerate(chords)], 8):
            put(self.out, bowed(amps, m, length * self.beat, attack, release), self.at(a, 0), gain)

    def arp(self, chords, order, step, gain, bright=2600, from_bar=0):
        """和音を order(和音の何番目か。12 足すと 1 オクターブ上)の順に step 拍ごとにはじく。"""
        per = int(round(4 / step))
        for bar in range(from_bar, len(chords)):
            c = chords[bar]
            for k in range(per):
                o = order[k % len(order)]
                m = c[o % 12 % len(c)] + 12 * (o // 12)
                put(self.out, pluck(m, 0.5, 0.9, bright, self.rng.randrange(3)), self.at(bar * 4 + k * step), gain * (1.0 if k == 0 else 0.8))

    def melody(self, notes, voice, gain, start=0):
        """notes: [(拍, 長さ, 音), ...]。voice: "pluck" か 倍音の表(持続音)。"""
        for a, length, m in notes:
            if voice == "pluck":
                put(self.out, pluck(m, max(0.4, length * self.beat + 0.3), 1.6, 3200, self.rng.randrange(3)), self.at(start + a), gain)
            else:
                put(self.out, bowed(voice, m, length * self.beat, 0.04, 0.25), self.at(start + a, 0), gain)

    def finish(self, size=0.8, damp=0.4, wet=0.3, top=6000):
        return master(self.out, size, damp, wet, top, extra=self.high)


def kit(seed, kick_f, punch):
    """太鼓の組: 大太鼓・小太鼓・粒。"""
    return {
        "kick": ([drum(seed + i, 0.45, kick_f, kick_f * 0.5, 9.0, [(1.59, 0.2, 24)], 600, punch) for i in range(2)], 0.9),
        "snare": ([snare(seed + 10 + i) for i in range(2)], 0.45),
        "hat": ([shaker(seed + 20 + i) for i in range(3)], 0.09),
    }


STRINGS = tuple(1.0 / k for k in range(1, 16))
SOFT = tuple(1.0 / k ** 1.6 for k in range(1, 12))
REED = tuple((1.0 / k if k % 2 else 0.35 / k) for k in range(1, 12))


# ---- 曲 ----------------------------------------------------------------------------------------------

def area1():
    """区域 1(はじまりの区域)。128 BPM・ハ長調・16 小節。はずむ撥弦の低音と分散和音、後半 8 小節は撥弦の歌。明るく軽い。"""
    s = Song(128, 16, 101)
    chords = [[60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 62]] * 4
    roots = [36, 33, 29, 31] * 4
    s.drums(kit(110, 120, 1.8), {"kick": [0, 8, 10], "snare": [4, 12], "hat": [0, 2, 4, 6, 8, 10, 12, 14]},
            fill={"kick": [0, 8, 10], "snare": [4, 12, 13, 14, 15], "hat": [0, 2, 4, 6, 8, 10]})
    s.bass(roots, [0, 3, 6, 8, 11, 14], 0.42, octave_slots=(6, 14))
    s.pad(chords, SOFT, 0.16)
    s.arp(chords, [0, 1, 2, 13, 14, 13, 2, 1], 0.5, 0.18)
    tune = [(0, 1, 72), (1, 1, 74), (2, 2, 76), (4, 1, 72), (5, 1, 69), (6, 2, 72), (8, 1.5, 77), (9.5, 0.5, 76), (10, 1, 74),
            (11, 1, 72), (12, 3, 74), (16, 1, 72), (17, 1, 74), (18, 2, 76), (20, 1, 79), (21, 1, 77), (22, 2, 76),
            (24, 1.5, 77), (25.5, 0.5, 76), (26, 1, 74), (27, 1, 71), (28, 4, 72)]
    s.melody(tune, "pluck", 0.42, start=32)
    return s.finish(0.75, 0.45, 0.25, 6500)


def area2():
    """区域 2(段の区域)。136 BPM・ニのドリア・16 小節。上がっていく分散和音と、裏で跳ねる大太鼓。後半は持続音の歌。"""
    s = Song(136, 16, 202)
    chords = [[50, 53, 57, 60], [55, 59, 62, 65], [50, 53, 57, 60], [55, 59, 62, 65],
              [58, 62, 65, 69], [60, 64, 67, 70], [50, 53, 57, 60], [57, 61, 64, 67]] * 2
    roots = [38, 43, 38, 43, 34, 36, 38, 33] * 2
    s.drums(kit(210, 105, 2.0), {"kick": [0, 6, 10], "snare": [4, 12], "hat": [2, 6, 10, 14]},
            fill={"kick": [0, 6, 10, 14], "snare": [4, 12, 14, 15], "hat": [2, 6]})
    s.bass(roots, [0, 6, 10, 12], 0.42, decay=0.6, octave_slots=(12,))
    s.pad([c[:3] for c in chords], STRINGS, 0.12, attack=0.6)
    s.arp(chords, [0, 1, 2, 3, 12, 13, 14, 15], 0.25, 0.12, bright=2200)
    tune = [(0, 2, 69), (2, 1, 72), (3, 1, 74), (4, 3, 74), (7, 1, 72), (8, 2, 70), (10, 2, 69), (12, 4, 67),
            (16, 2, 69), (18, 1, 72), (19, 1, 74), (20, 2, 77), (22, 2, 76), (24, 2, 74), (26, 2, 72), (28, 4, 73)]
    s.melody(tune, REED, 0.2, start=32)
    return s.finish(0.8, 0.4, 0.3, 6000)


def area3():
    """区域 3(爆発の区域)。148 BPM・ホ短調・16 小節。太い太鼓の 3+3+2 と 16 分の低音で急かす。後半は低い持続音の歌。"""
    s = Song(148, 16, 303)
    chords = [[52, 55, 59], [48, 52, 55], [50, 54, 57], [47, 51, 54]] * 4
    roots = [40, 36, 38, 35] * 4
    heavy = kit(310, 90, 2.6)
    heavy["tom"] = ([drum(330 + i, 0.6, 150, 90, 7.0, [(1.59, 0.3, 18)], 900, 1.5) for i in range(2)], 0.5)
    s.drums(heavy, {"kick": [0, 6, 12], "snare": [4, 12], "hat": list(range(0, 16, 2)), "tom": [14]},
            fill={"kick": [0, 6], "snare": [4], "tom": [8, 10, 12, 13, 14, 15], "hat": [0, 2, 4, 6]})
    s.bass(roots, list(range(16)), 0.3, decay=0.3, octave_slots=(10, 14))
    s.pad(chords, STRINGS, 0.12, attack=0.2)
    tune = [(0, 1.5, 64), (1.5, 0.5, 66), (2, 2, 67), (4, 1, 71), (5, 1, 69), (6, 2, 67), (8, 1.5, 66), (9.5, 0.5, 64),
            (10, 2, 62), (12, 4, 63), (16, 1.5, 64), (17.5, 0.5, 66), (18, 2, 67), (20, 2, 72), (22, 2, 71), (24, 2, 69),
            (26, 2, 66), (28, 4, 64)]
    s.melody(tune, STRINGS, 0.22, start=32)
    s.melody([(a, ln, m - 12) for a, ln, m in tune], STRINGS, 0.1, start=32)
    return s.finish(0.78, 0.45, 0.25, 5500)


def area4():
    """区域 4(混ざりの区域・最後)。156 BPM・イ短調(和声的)・16 小節。四つ打ちの大太鼓・弦のトレモロ・持続音の歌と 1 オクターブ下。"""
    s = Song(156, 16, 404)
    chords = [[57, 60, 64], [53, 57, 60], [55, 59, 62], [52, 56, 59], [57, 60, 64], [53, 57, 60], [50, 53, 57], [52, 56, 59]] * 2
    roots = [45, 41, 43, 40, 45, 41, 38, 40] * 2
    s.drums(kit(410, 100, 2.4), {"kick": [0, 4, 8, 12], "snare": [4, 12], "hat": list(range(16))},
            fill={"kick": [0, 4, 8], "snare": [4, 10, 11, 12, 13, 14, 15], "hat": list(range(8))})
    s.bass(roots, [0, 2, 4, 6, 8, 10, 12, 14], 0.34, decay=0.35, octave_slots=(2, 6, 10, 14))
    # 弦のトレモロ(16 分で揺らす)。1 小節ごとに音を置くので、揺れは小節の頭でそろう
    for bar, c in enumerate(chords):
        for m in c:
            note = bowed(STRINGS, m + 12, 4 * s.beat, 0.05, 0.2)
            rate = 4 / s.beat  # 16 分
            note = [x * (1 - 0.6 * (0.5 + 0.5 * math.cos(TAU * rate * i / RATE))) for i, x in enumerate(note)]
            put(s.out, note, s.at(bar * 4, 0), 0.05)
    tune = [(0, 2, 69), (2, 1, 71), (3, 1, 72), (4, 2, 76), (6, 2, 72), (8, 1, 74), (9, 1, 72), (10, 1, 71), (11, 1, 69),
            (12, 4, 68), (16, 2, 69), (18, 1, 71), (19, 1, 72), (20, 2, 77), (22, 2, 76), (24, 1, 74), (25, 1, 72),
            (26, 2, 71), (28, 4, 69)]
    for octave, gain in ((0, 0.22), (-12, 0.12)):
        s.melody([(a, ln, m + octave) for a, ln, m in tune], STRINGS, gain, start=0)
        s.melody([(a, ln, m + octave) for a, ln, m in tune], STRINGS, gain, start=32)
    return s.finish(0.82, 0.4, 0.3, 6000)


def title():
    """タイトルとメニュー(タイトル・区域選択・設定)の曲。104 BPM・ヘ長調・16 小節。軽い太鼓と撥弦の分散和音、柔らかい持続音の歌。
    区域の曲より静かで遅く、部屋に入ると区域の曲に替わる。"""
    s = Song(104, 16, 505)
    chords = [[53, 57, 60], [50, 53, 57], [58, 62, 65], [48, 52, 55, 58]] * 4
    roots = [41, 38, 34, 36] * 4
    s.drums(kit(510, 110, 1.4), {"kick": [0, 10], "hat": [4, 12]},
            fill={"kick": [0, 10], "hat": [4, 12, 14, 15]})
    s.bass(roots, [0, 6, 10], 0.36, decay=0.7, octave_slots=(10,))
    s.pad([c[:3] for c in chords], SOFT, 0.14, attack=0.8, release=1.2)
    s.arp(chords, [0, 1, 2, 12, 2, 1], 0.5, 0.14, bright=2000, from_bar=4)
    tune = [(0, 2, 72), (2, 1, 69), (3, 1, 70), (4, 3, 74), (7, 1, 72), (8, 2, 70), (10, 2, 69), (12, 4, 67),
            (16, 2, 72), (18, 1, 69), (19, 1, 70), (20, 2, 74), (22, 2, 77), (24, 2, 76), (26, 2, 74), (28, 4, 72)]
    s.melody(tune, SOFT, 0.2, start=32)
    return s.finish(0.85, 0.5, 0.32, 5000)


TRACKS = [("title", title), ("area1", area1), ("area2", area2), ("area3", area3), ("area4", area4)]


# ---- 書き出し -------------------------------------------------------------------------------------------

def to_wav(loop):
    """最大振幅を PEAK_DB に合わせ、頭と尻を SEAM_FADE だけ 0 へ寄せて、smpl(頭から尻まで繰り返す)つきの WAV のバイト列にする。"""
    n = len(loop)
    scale = 10 ** (PEAK_DB / 20) * 32767 / max(abs(s) for s in loop)
    pcm = []
    for i, s in enumerate(loop):
        k = min(1.0, i / SEAM_FADE, (n - 1 - i) / SEAM_FADE)
        pcm.append(max(-32767, min(32767, round(s * scale * k))))
    data = struct.pack("<%dh" % n, *pcm)
    fmt = struct.pack("<HHIIHH", 1, 1, RATE, RATE * 2, 2, 16)
    # smpl: 製造元・製品・周期(ns)・MIDI の音・音程の端数・SMPTE 2 つ・繰り返しの数・付けたしの長さ、続いて繰り返し 1 つ
    # (識別子・種類 0 = 前へ・頭・終わり(最後に鳴らすサンプル)・端数・回数 0 = いつまでも)
    smpl = struct.pack("<9I", 0, 0, 1000000000 // RATE, 60, 0, 0, 0, 1, 0) + struct.pack("<6I", 0, 0, 0, n - 1, 0, 0)
    body = b"WAVE" + b"fmt " + struct.pack("<I", len(fmt)) + fmt + b"data" + struct.pack("<I", len(data)) + data \
        + b"smpl" + struct.pack("<I", len(smpl)) + smpl
    return b"RIFF" + struct.pack("<I", len(body)) + body


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")  # Windows のコンソールの文字コードで落ちないように
    check = "--check" in sys.argv
    OUT.mkdir(parents=True, exist_ok=True)
    same = True
    for name, make in TRACKS:
        blob = to_wav(make())
        path = OUT / (name + ".wav")
        digest = hashlib.sha256(blob).hexdigest()[:16]
        secs = (len(blob) - 44 - 68) / 2 / RATE
        if check:
            old = path.read_bytes() if path.exists() else b""
            same = same and old == blob
            print("%-6s %.2f 秒  %s  %s" % (name, secs, digest, "同じ" if old == blob else "違う"))
        else:
            path.write_bytes(blob)
            print("%-6s %.2f 秒  %d バイト  %s" % (name, secs, len(blob), digest))
    if check:
        print("BGM_SAME" if same else "BGM_DIFFERENT")
        return 0 if same else 1
    print("BGM_OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
