# 床・壁・段(部屋の solids)に敷く 1 枚の模様(区域ごとに 1 コマ。FR-29)。128x128 を 2 倍で描き、画面では 64 px で並べる(ui/room_view.gd)。
# 継ぎ目が出ないよう、1 周(1.28 m)の外へはみ出す物は反対の側にも同じ物を置く。輪郭は描かない(背景と同じく、前の物の輪郭と見分ける)。
# 区域 1 木の板・2 青い石の積み・3 赤い土と小石・4 紫の城のれんが。前の敵より暗く、奥の背景より明るい。
import _parts as K

T = 1.28
FRAMES = {"a1": 1, "a2": 3, "a3": 5, "a4": 7}


def build(kit):
    pp = K.Puppet(kit)
    made = {a: [] for a in FRAMES}

    def put(area, kind, name, size, loc, col, rot=(0, 0, 0)):
        for dx in (-T, 0.0, T):  # 1 周の外へはみ出しても継ぎ目でつながる
            for dz in (-T, 0.0, T):
                n = f"{area}_{name}_{dx:+.0f}{dz:+.0f}"
                pp.part(kind, n, size, (loc[0] + dx, loc[1], loc[2] + dz), col, line=None, rot=rot)
                made[area].append(n)

    # 区域 1: 横に長い板 2 段(段ごとに継ぎ目をずらす)と釘
    put("a1", "box", "gap", (T, 0.2, T), (T / 2, 1.0, T / 2), "#2A211C")
    for row, z in enumerate((0.32, 0.96)):
        for i in range(2):
            x = (i + 0.5 * row) * T / 2 + T / 4
            put("a1", "box", f"plank{row}{i}", (T / 2 - 0.04, 0.2, 0.6), (x, 0.6, z), "#56432F" if (row + i) % 2 else "#4E3C2B")
            put("a1", "ball", f"nail{row}{i}", (0.03, 0.03, 0.03), (x - T / 4 + 0.1, 0.4, z), "#2A211C")
    # 区域 2: 青い石の積み(段ごとに半分ずらす)
    put("a2", "box", "mortar", (T, 0.2, T), (T / 2, 1.0, T / 2), "#262A38")
    for row, z in enumerate((0.32, 0.96)):
        for i in range(2):
            x = (i + 0.5 * row) * T / 2 + T / 4
            put("a2", "box", f"stone{row}{i}", (T / 2 - 0.06, 0.25, 0.58), (x, 0.6, z), "#4A5266" if (row + i) % 2 else "#444C60")
    # 区域 3: 赤い土に小石
    put("a3", "box", "dirt", (T, 0.2, T), (T / 2, 1.0, T / 2), "#4E332B")
    for i, (x, z, s) in enumerate(((0.2, 0.25, 0.12), (0.7, 0.4, 0.16), (1.05, 0.15, 0.1), (0.4, 0.85, 0.14), (0.95, 0.95, 0.12),
                                   (0.15, 1.1, 0.09), (0.62, 1.15, 0.08))):
        put("a3", "ball", f"pebble{i}", (s * 1.2, 0.1, s), (x, 0.6, z), "#5E3F34" if i % 2 else "#3E2822")
    # 区域 4: 紫のれんが(1 段に 2 つ、段ごとにずらす)
    put("a4", "box", "mortar", (T, 0.2, T), (T / 2, 1.0, T / 2), "#231C33")
    for row, z in enumerate((0.16, 0.48, 0.8, 1.12)):
        for i in range(2):
            x = (i + 0.5 * (row % 2)) * T / 2 + T / 4
            put("a4", "box", f"brick{row}{i}", (T / 2 - 0.05, 0.25, 0.27), (x, 0.6, z), "#463A5E" if (row + i) % 2 else "#40355A")

    for area, f in FRAMES.items():
        for n in made[area]:
            pp.show(n, [(f, f)])
    for f in FRAMES.values():
        pp.pose(f)
    return {
        "size_px": (128, 128),
        "center_m": (T / 2, T / 2),
        "pivot_m": (0.0, T),  # 左上
        "animations": {a: {"start": f, "end": f, "step": 1, "loop": False} for a, f in FRAMES.items()},
    }
