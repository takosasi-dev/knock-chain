# 弾(撃つ敵とボスの扇撃ち): 予兆の色の玉にとげ 6 本(回転対称。ui/room_view.gd が回して描く)。1 コマ。
# 玉の半径は当たりの円(balance の BULLET_R = 9 px)より少し小さく、輪郭とともに当たりの円に重なる。とげの先は当たりの 1.3 倍ほど。
import math

import _parts as K
from palette import PALETTE as P

CORE = 0.16  # m(画面の 8 px。輪郭を足して約 9.4 px)


def build(kit):
    pp = K.Puppet(kit)
    pp.part("ball", "core", (CORE, CORE * 0.6, CORE), (0, 0, 0), P["warn"])
    for i in range(6):
        a = math.tau * i / 6 + math.pi / 6
        # 錐の先は +Z。Y 軸回りに (90° - a) 回すと、先が XZ の面で a の向きを指す
        pp.part("cone", f"spike{i}", (0.05, 0.1), (math.cos(a) * 0.12, 0.0, math.sin(a) * 0.12), K.dark(P["warn"], 0.7),
                rot=(0, 90 - math.degrees(a), 0))
    pp.part("ball", "shine", (0.05, 0.02, 0.04), (-0.05, -0.12, 0.06), P["eye_white"], line=None)
    pp.pose(1)
    return {"size_px": (56, 56), "center_m": (0.0, 0.0), "pivot_m": (0.0, 0.0),
            "animations": {"fly": {"start": 1, "end": 1, "step": 2, "loop": False}}}
