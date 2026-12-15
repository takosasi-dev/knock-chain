# 部屋の扉(1 コマずつ: shut = 閉じた・open = 開いた)。扉の当たり(balance の DOOR_W x DOOR_H = 64 x 112 px)をちょうど埋める 2 倍の絵。
# 閉じた扉は暗い板に鉄の横木 2 本と錠、開いた扉は板が左右に開いて奥が明るい(色だけでなく形で分かる)。ui/room_view.gd が扉の四角に引き伸ばさずに描く。
import _parts as K
from palette import PALETTE as P

W, H = 1.28, 2.24  # 扉の四角(m。画面の 64 x 112 px)
SHUT = "#4A4258"  # ui/kit.gd の C_DOOR_SHUT
OPEN = "#F4D23C"  # ui/kit.gd の C_DOOR_OPEN
FRAME = "#2A2530"


def build(kit):
    pp = K.Puppet(kit)
    # 枠(どちらも同じ)
    for side in (-1, 1):
        pp.part("box", f"post{side}", (0.16, 0.4, H - 0.04), (side * (W / 2 - 0.1), 0.0, H / 2), FRAME)
    pp.part("box", "lintel", (W - 0.04, 0.4, 0.2), (0, 0.0, H - 0.12), FRAME)
    # 閉じた扉: 板・鉄の横木 2 本・錠
    pp.part("box", "panel", (W - 0.36, 0.2, H - 0.26), (0, 0.1, (H - 0.22) / 2), SHUT)
    for i, z in enumerate((0.55, 1.45)):
        pp.part("box", f"bar{i}", (W - 0.3, 0.12, 0.14), (0, -0.05, z), P["metal"])
    pp.part("box", "lock", (0.22, 0.12, 0.24), (0, -0.12, 1.0), K.dark(P["metal"], 0.6))
    pp.part("ball", "keyhole", (0.04, 0.03, 0.06), (0, -0.19, 1.0), P["line"], line=None)
    # 開いた扉: 明るい奥と、左右へ開いて縁だけ見える板
    pp.part("box", "light", (W - 0.36, 0.1, H - 0.26), (0, 0.25, (H - 0.22) / 2), OPEN, line=None)
    for side in (-1, 1):
        pp.part("box", f"leaf{side}", (0.14, 0.3, H - 0.3), (side * (W / 2 - 0.27), -0.1, (H - 0.26) / 2), SHUT)
    shut = ["panel", "bar0", "bar1", "lock", "keyhole"]
    opened = ["light", "leaf-1", "leaf1"]
    for n in shut:
        pp.show(n, [(1, 1)])
    for n in opened:
        pp.show(n, [(3, 3)])
    pp.pose(1)
    pp.pose(3)
    return {"size_px": (128, 224), "center_m": (0.0, H / 2), "pivot_m": (0.0, 0.0),
            "animations": {"shut": {"start": 1, "end": 1, "step": 2, "loop": False},
                           "open": {"start": 3, "end": 3, "step": 2, "loop": False}}}
