# 区域 1 のボス ずしん親方(boss_1): 赤い大きな丸い体に金の冠、太い足。地響き(跳んで着地)と突進。体の球の半径 = 当たりの円(balance の BOSS)。右(+X)を向く。
# 構え(予兆)はしゃがんで両腕を振り上げ、体が予兆の色に寄る。攻撃(跳ぶ・突進)は前のめりで腕を後ろへ。倒れると冠が落ちる。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup", "attack", "down"]


def build(kit):
    col = P["boss_1"]
    pp, R = K.creature(kit, NAMES, 64.0, col, warn=0.55, halo_at=1.35, eye_z=0.2)
    pp.group("crown", (0, 0, R * 0.9), "body")
    pp.part("cyl", "crown_band", (0.5, 0.26), (0, 0, R * 0.96), P["crown"], "crown")
    for i, (x, y) in enumerate(((0.36, -0.24), (0.0, -0.42), (-0.36, -0.24), (0.3, 0.3), (-0.3, 0.3))):
        pp.part("cone", f"crown_tip_{i}", (0.1, 0.3), (x, y, R * 0.96 + 0.1), P["crown"], "crown")
    pp.part("ball", "crown_gem", (0.07, 0.06, 0.07), (0.1, -0.5, R * 0.96), P["warn"], "crown")
    for side, y, k in (("f", 0.5, 0.7), ("n", -0.5, 0.9)):
        pp.group(f"leg_{side}", (0.3 if side == "n" else -0.3, y, -R + 0.2))
        pp.part("box", f"foot_{side}", (0.5, 0.34, 0.26), (0.38 if side == "n" else -0.22, y, -R + 0.13), K.dark(col, k * 0.75), f"leg_{side}")
        pp.group(f"arm_{side}", (0.5, y * 1.6, 0.0), "body")
        pp.part("ball", f"arm_{side}_b", (0.28, 0.26, 0.26), (0.92, y * 1.6, -0.2), K.dark(col, k), f"arm_{side}")

    for f, dz in ((1, 0), (5, -0.04), (9, 0)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "scale": (1.0 + abs(dz) * 0.5, 1, 1.0 - abs(dz) * 0.5)}})
    for f, s, dz in ((11, 1, 0.05), (13, 0, -0.03), (15, -1, 0.05), (17, 0, -0.03), (19, 1, 0.05)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "rot": (0, 4 * s, 0)}, "leg_n": {"off": (0.22 * s, 0, 0.1 * abs(s))},
                    "leg_f": {"off": (-0.22 * s, 0, 0.1 * abs(s))}, "arm_n": {"off": (-0.12 * s, 0, 0)}, "arm_f": {"off": (0.12 * s, 0, 0)}})
    # 構え(予兆): しゃがんで両腕を頭の上へ
    for f, k in ((21, 1.0), (23, 1.05), (25, 1.0), (27, 1.05), (29, 1.0)):
        pp.pose(f, {"body": {"off": (0, 0, -0.1 * k), "scale": (1.08, 1, 0.88)}, "arm_n": {"off": (-0.7, 0, 1.25 * k)},
                    "arm_f": {"off": (-0.8, 0, 1.15 * k)}, "leg_n": {"off": (0.12, 0, 0)}, "leg_f": {"off": (-0.12, 0, 0)}})
    # 攻撃(跳ぶ・突進): 前のめりで腕を後ろへ、足をそろえる
    for f, s in ((31, 1), (33, -1), (35, 1), (37, 1)):
        pp.pose(f, {"body": {"rot": (0, 16, 0)}, "arm_n": {"off": (-1.1, 0, 0.2 + 0.05 * s)}, "arm_f": {"off": (-1.2, 0, 0.1 - 0.05 * s)},
                    "leg_n": {"off": (0.1, 0, 0.12)}, "leg_f": {"off": (0.0, 0, 0.12)}})
    for f, turn in ((61, 0), (69, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.16, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "crown": {"off": (-0.9, 0, -0.5), "rot": (0, -60, 0)}, "arm_n": {"off": (0.1, 0, -0.5)}, "arm_f": {"off": (-1.4, 0, -0.5)},
                    "leg_n": {"off": (0.3, 0, 0.05)}, "leg_f": {"off": (-0.3, 0, 0.05)}})
    pp.finish()
    return K.info(NAMES, (448, 448))
