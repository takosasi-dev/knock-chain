# 重い敵(heavy): 茶色の大きな丸い体に前向きの角 2 本と太い脚。ゆっくり近づき、構えてから突進する。体の球の半径 = 当たりの円。右(+X)を向く。
# 構え(予兆)は頭を下げて角を前へ向け、後ろ脚で地面をかく(体は予兆の色)。突進は前のめりで脚を前後に開く。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup", "attack", "float", "fly", "down"]


def build(kit):
    col = P["heavy"]
    pp, R = K.creature(kit, NAMES, 36.0, col, halo_at=1.3)
    pp.part("ball", "snout", (0.17, 0.22, 0.14), (0.64, -0.14, -0.14), K.dark(col, 0.85), "body")
    for side, y in (("f", 0.24), ("n", -0.24)):
        pp.part("cone", f"horn_{side}", (0.1, 0.36), (0.36 if side == "n" else 0.12, y, 0.52 if side == "n" else 0.6), P["horn"], "body", rot=(0, 34, 0))
        k = 0.7 if side == "f" else 0.9
        pp.group(f"leg_{side}", (0.2 if side == "n" else -0.2, y * 1.25, -0.5))
        pp.part("box", f"leg_{side}_b", (0.26, 0.2, 0.24), (0.2 if side == "n" else -0.2, y * 1.25, -0.6), K.dark(col, k * 0.8), f"leg_{side}")
        pp.group(f"arm_{side}", (0.4, y * 1.9, -0.2), "body")
        pp.part("ball", f"arm_{side}_b", (0.14, 0.13, 0.13), (0.52, y * 1.9, -0.26), K.dark(col, k), f"arm_{side}")

    for f, dz in ((1, 0), (5, -0.025), (9, 0)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "scale": (1.0 + abs(dz), 1, 1.0 - abs(dz))}})
    for f, s, dz in ((11, 1, 0.02), (13, 0, -0.015), (15, -1, 0.02), (17, 0, -0.015), (19, 1, 0.02)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "rot": (0, 4, 0)}, "leg_n": {"off": (0.1 * s, 0, 0.05 * abs(s))},
                    "leg_f": {"off": (-0.1 * s, 0, 0.05 * abs(s))}, "arm_n": {"off": (-0.06 * s, 0, 0)}, "arm_f": {"off": (0.06 * s, 0, 0)}})
    # 構え(予兆): しゃがんで頭を下げ、角を前へ。後ろ脚で地面をかく
    for f, s in ((21, 1), (23, -1), (25, 1), (27, -1), (29, 1)):
        pp.pose(f, {"body": {"rot": (0, 20, 0), "off": (0, 0, -0.06), "scale": (1.06, 1, 0.92)},
                    "leg_f": {"off": (-0.16 - 0.08 * s, 0, 0.04 + 0.04 * s)}, "leg_n": {"off": (0.08, 0, 0)},
                    "arm_n": {"off": (-0.1, 0, 0.06)}, "arm_f": {"off": (-0.14, 0, 0.06)}})
    # 突進: 前のめりで脚を前後に開く
    for f, s in ((31, 1), (33, -1), (35, 1), (37, 1)):
        pp.pose(f, {"body": {"rot": (0, 28, 0), "off": (0.04, 0, -0.04)}, "leg_n": {"off": (0.22 * s, 0, 0.06)},
                    "leg_f": {"off": (-0.22 * s, 0, 0.06)}, "arm_n": {"off": (-0.2, 0, 0.1)}, "arm_f": {"off": (-0.24, 0, 0.1)}})
    for f, dz in ((41, 0), (43, 0.04), (45, 0)):
        pp.pose(f, {"arm_n": {"off": (-0.3, 0, 0.5 + dz)}, "arm_f": {"off": (-0.36, 0, 0.46 + dz)},
                    "leg_n": {"off": (0.04, 0, -0.06 - dz)}, "leg_f": {"off": (-0.04, 0, -0.06 - dz)}})
    for f, k in ((51, 1.0), (55, -1.0), (59, 1.0)):
        pp.pose(f, {"body": {"scale": (0.97, 1, 0.97)}, "arm_n": {"off": (-1.22, 0, 0.82 + 0.08 * k)}, "arm_f": {"off": (-1.3, 0, 0.5 - 0.08 * k)},
                    "leg_n": {"off": (-0.78, 0, -0.02 - 0.06 * k)}, "leg_f": {"off": (-0.45, 0, 0.3 + 0.06 * k)}})
    for f, turn in ((61, 0), (69, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.18, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "arm_n": {"off": (0.06, 0, -0.3)}, "arm_f": {"off": (-0.6, 0, -0.3)},
                    "leg_n": {"off": (0.2, 0, 0.04)}, "leg_f": {"off": (-0.2, 0, 0.04)}})
    pp.finish()
    return K.info(NAMES, (240, 240))
