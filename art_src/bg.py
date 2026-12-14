# 部屋の奥の背景(区域ごとに 1 枚。FR-29)。1280x720 を 1 倍で描き、部屋の床・壁(solids)と敵の後ろに敷く(カメラは動かない = 視差の層は無い)。
# 遊びの物より暗く・彩度を下げ、輪郭を描かない(前の物の輪郭と見分けやすく)。区域ごとの物は hide_render の鍵で 1 コマずつ見せ分ける。
# 区域 1 はじまり(木の稽古場)・2 段(夕暮れの段々の街)・3 爆発(赤い石切り場の坑道)・4 混ざり(夜の城)。座標は m(1 m = 100 px、左下が原点)。
import _parts as K

W, H = 12.8, 7.2
FRAMES = {"a1": 1, "a2": 3, "a3": 5, "a4": 7}


def build(kit):
    pp = K.Puppet(kit)
    made = {a: [] for a in FRAMES}

    def put(area, kind, name, size, loc, col, rot=(0, 0, 0)):
        n = f"{area}_{name}"
        pp.part(kind, n, size, loc, col, line=None, rot=rot)
        made[area].append(n)

    # 区域 1: 板の壁・梁と柱・高い窓・木箱
    put("a1", "box", "wall", (W + 2, 0.2, H + 2), (W / 2, 9.0, H / 2), "#30262A")
    for i in range(17):
        put("a1", "box", f"plank{i}", (0.72, 0.1, H), (0.4 + i * 0.8, 8.8, H / 2), "#3A2E2E" if i % 2 else "#352A2B")
    for x in (0.7, 6.4, 12.1):
        put("a1", "box", f"pillar{x}", (0.5, 0.4, H + 1), (x, 7.5, H / 2), "#261E20")
    put("a1", "box", "beam", (W + 2, 0.4, 0.42), (W / 2, 7.3, 6.3), "#261E20")
    for i, x in enumerate((2.4, 4.4, 8.4, 10.4)):
        put("a1", "box", f"win{i}", (1.1, 0.1, 0.9), (x, 8.6, 5.2), "#3F4A5C")
        put("a1", "box", f"winbar{i}", (0.08, 0.05, 0.9), (x, 8.5, 5.2), "#261E20")
    for i, (x, z, s) in enumerate(((1.6, 1.3, 1.0), (2.7, 1.2, 0.8), (2.1, 2.2, 0.8), (11.0, 1.3, 1.0), (10.0, 1.2, 0.8))):
        put("a1", "box", f"crate{i}", (s, 0.8, s), (x, 7.0, z), "#3E3029")
    # 区域 2: 夕暮れの空・遠い段々の街並み・近い段の崖・雲
    put("a2", "box", "sky", (W + 2, 0.2, H + 2), (W / 2, 9.5, H / 2), "#2B2F42")
    put("a2", "box", "glow", (W + 2, 0.1, 1.6), (W / 2, 9.3, 2.4), "#3A3446")
    for i, (x, w, h) in enumerate(((0.6, 1.6, 3.4), (2.0, 1.3, 4.4), (3.4, 1.8, 3.0), (5.2, 1.4, 5.0), (6.8, 2.0, 3.8), (8.6, 1.5, 4.6),
                                   (10.2, 1.9, 3.2), (12.0, 1.6, 4.2))):
        put("a2", "box", f"far{i}", (w, 0.3, h), (x, 9.0, h / 2), "#262A3A")
    for i in range(6):
        put("a2", "box", f"step{i}", (1.5, 0.3, 0.6 + i * 0.55), (0.75 + i * 1.5, 8.0, (0.6 + i * 0.55) / 2), "#2F3447")
        put("a2", "box", f"stepr{i}", (1.5, 0.3, 0.6 + i * 0.55), (W - 0.75 - i * 1.5, 8.0, (0.6 + i * 0.55) / 2), "#2F3447")
    for i, (x, z) in enumerate(((2.6, 6.2), (7.6, 6.6), (10.8, 5.9))):
        put("a2", "ball", f"cloud{i}", (1.1, 0.3, 0.28), (x, 9.1, z), "#363A50")
    # 区域 3: 赤い岩の壁・岩の層・坑道の木枠・樽・石の山
    put("a3", "box", "rock", (W + 2, 0.2, H + 2), (W / 2, 9.0, H / 2), "#33221F")
    for i, z in enumerate((1.6, 3.1, 4.7, 6.2)):
        put("a3", "box", f"band{i}", (W + 2, 0.1, 0.5), (W / 2, 8.8, z), "#3B2824" if i % 2 else "#2E1F1C")
    for x in (3.0, 9.8):
        put("a3", "box", f"post{x}l", (0.3, 0.3, 5.2), (x - 1.2, 7.8, 2.6), "#2A1D19")
        put("a3", "box", f"post{x}r", (0.3, 0.3, 5.2), (x + 1.2, 7.8, 2.6), "#2A1D19")
        put("a3", "box", f"lintel{x}", (2.9, 0.3, 0.3), (x, 7.8, 5.2), "#2A1D19")
        put("a3", "box", f"hole{x}", (2.1, 0.1, 4.6), (x, 8.6, 2.6), "#1F1514")
    for i, (x, z) in enumerate(((5.6, 1.25), (6.3, 1.25), (5.95, 1.95), (12.0, 1.25))):
        put("a3", "cyl", f"barrel{i}", (0.32, 0.72), (x, 7.0, z), "#432A23")
    for i, (x, s) in enumerate(((0.6, 0.9), (1.4, 0.6), (7.6, 0.7), (8.3, 0.5), (11.4, 0.6))):
        put("a3", "ball", f"stone{i}", (s, 0.5, s * 0.7), (x, 7.2, 0.8), "#2C1E1B")
    # 区域 4: 夜空・月・城の壁と狭間・塔・旗
    put("a4", "box", "night", (W + 2, 0.2, H + 2), (W / 2, 9.5, H / 2), "#1E1A2C")
    put("a4", "ball", "moon", (0.7, 0.1, 0.7), (10.4, 9.3, 5.9), "#5A5674")
    put("a4", "box", "wall", (W + 2, 0.3, 3.4), (W / 2, 8.6, 1.7), "#2A2440")
    for i in range(14):
        put("a4", "box", f"merlon{i}", (0.5, 0.3, 0.5), (0.3 + i * 0.95, 8.6, 3.6), "#2A2440")
    for i, x in enumerate((1.8, 6.4, 11.0)):
        put("a4", "box", f"tower{i}", (1.4, 0.4, 5.4), (x, 8.3, 2.7), "#30294A")
        put("a4", "cone", f"roof{i}", (0.95, 1.2), (x, 8.3, 5.4), "#3A2D52")
        put("a4", "box", f"banner{i}", (0.5, 0.1, 1.2), (x, 8.0, 3.4), "#3E2848")
        put("a4", "box", f"slit{i}", (0.16, 0.1, 0.6), (x, 8.05, 4.5), "#4A4060")

    for area, f in FRAMES.items():
        for n in made[area]:
            pp.show(n, [(f, f)])
    for f in FRAMES.values():
        pp.pose(f)
    return {
        "size_px": (1280, 720),
        "center_m": (W / 2, H / 2),
        "pivot_m": (0.0, H),  # 左上(Godot の原点)
        "scale": 1.0,
        "animations": {a: {"start": f, "end": f, "step": 1, "loop": False} for a, f in FRAMES.items()},
    }
