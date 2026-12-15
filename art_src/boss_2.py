# 区域 2 のボス つぶて大筒(boss_2): 青緑の大きな丸い体の頭に、前上へ向いた鉄の筒。扇撃ちと地響き。体の球の半径 = 当たりの円。右(+X)を向く。
# 構え(予兆)は体が予兆の色に寄り、攻撃ごとに形が違う: 扇撃ちは筒の口の先に玉 3 つが扇にふくらむ、地響きはしゃがんで両腕を振り上げる。
# 攻撃(跳ぶ)は足をたたんで腕を上げる。被弾は目をつぶってのけぞる。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup_volley", "windup_stomp", "attack", "down", "hurt"]  # 構えは balance の BOSS.boss_2.pattern の攻撃ごと


def build(kit):
    col = P["boss_2"]
    pp, R = K.creature(kit, NAMES, 60.0, col, warn=0.55, halo_at=1.35, eye_z=0.05)
    pp.group("cannon", (0.1, 0, R * 0.7), "body")
    pp.part("ball", "cannon_base", (0.5, 0.46, 0.32), (0.05, 0, R * 0.86), K.dark(P["metal"], 0.8), "cannon")
    pp.part("cyl", "barrel", (0.24, 0.95), (0.42, 0, R * 0.86 + 0.38), P["metal"], "cannon", rot=(0, 45, 0))
    pp.part("cyl", "muzzle", (0.3, 0.14), (0.76, 0, R * 0.86 + 0.72), K.dark(P["metal"], 0.7), "cannon", rot=(0, 45, 0))
    K.fan(pp, "cannon", (0.84, 0, R * 0.86 + 0.8), aim_deg=-45.0)  # 扇撃ちの構え: 筒の口の先に予兆の色の玉が扇に並ぶ
    for side, y, k in (("f", 0.46, 0.7), ("n", -0.46, 0.9)):
        pp.group(f"leg_{side}", (0.28 if side == "n" else -0.28, y, -R + 0.2))
        pp.part("box", f"foot_{side}", (0.46, 0.32, 0.24), (0.34 if side == "n" else -0.22, y, -R + 0.12), K.dark(col, k * 0.75), f"leg_{side}")
        pp.group(f"arm_{side}", (0.5, y * 1.6, -0.1), "body")
        pp.part("ball", f"arm_{side}_b", (0.26, 0.24, 0.24), (0.86, y * 1.6, -0.3), K.dark(col, k), f"arm_{side}")

    for f, dz in ((1, 0), (5, -0.04), (9, 0)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "scale": (1.0 + abs(dz) * 0.5, 1, 1.0 - abs(dz) * 0.5)}})
    for f, s, dz in ((11, 1, 0.05), (13, 0, -0.03), (15, -1, 0.05), (17, 0, -0.03), (19, 1, 0.05)):
        pp.pose(f, {"body": {"off": (0, 0, dz)}, "leg_n": {"off": (0.2 * s, 0, 0.1 * abs(s))}, "leg_f": {"off": (-0.2 * s, 0, 0.1 * abs(s))},
                    "arm_n": {"off": (-0.1 * s, 0, 0)}, "arm_f": {"off": (0.1 * s, 0, 0)}, "cannon": {"rot": (0, 3 * s, 0)}})
    # 扇撃ちの構え(予兆): 立ったまま筒を構え、口の先の玉 3 つがふくらむ(しゃがまない = 地響きと違う)
    for f, g in ((101, 0.6), (103, 0.85), (105, 1.0), (107, 1.15), (109, 0.6)):
        pp.pose(f, {"body": {"off": (0, 0, 0.04)}, "fan": {"scale": (g, g, g)}, "cannon": {"rot": (0, -8, 0)},
                    "arm_n": {"off": (-0.3, 0, 0.4)}, "arm_f": {"off": (-0.4, 0, 0.35)}})
    # 地響きの構え(予兆): 深くしゃがみ、両腕を頭の上高くへ、足を広げる(どのボスでも同じ形)
    for f, k in ((81, 1.0), (83, 1.06), (85, 1.0), (87, 1.06), (89, 1.0)):
        pp.pose(f, {"body": {"off": (0, 0, -0.14 * k), "scale": (1.12, 1, 0.84)}, "arm_n": {"off": (-0.5, 0, 2.3 * k)},
                    "arm_f": {"off": (-1.3, 0, 2.2 * k)}, "leg_n": {"off": (0.3, 0, 0)}, "leg_f": {"off": (-0.3, 0, 0)}})
    for f, s in ((31, 1), (33, -1), (35, 1), (37, 1)):
        pp.pose(f, {"arm_n": {"off": (-0.5, 0, 0.9 + 0.06 * s)}, "arm_f": {"off": (-0.6, 0, 0.8 - 0.06 * s)},
                    "leg_n": {"off": (-0.05, 0, 0.18)}, "leg_f": {"off": (0.05, 0, 0.18)}, "cannon": {"rot": (0, 10, 0)}})
    for f, turn in ((61, 0), (69, 360), (70, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.16, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "cannon": {"rot": (0, 70, 0), "off": (0.1, 0, -0.2)}, "arm_n": {"off": (0.1, 0, -0.5)}, "arm_f": {"off": (-1.4, 0, -0.5)},
                    "leg_n": {"off": (0.3, 0, 0.05)}, "leg_f": {"off": (-0.3, 0, 0.05)}})
    # 被弾: 目をつぶってのけぞり、体が潰れて震え、筒が後ろへ傾き、両腕が跳ね上がる
    for f, s in ((71, 1), (73, -1), (75, 1), (77, -1), (79, 1)):
        pp.pose(f, {"body": {"off": (-0.1 + 0.05 * s, 0, -0.05), "rot": (0, -18, 0), "scale": (1.1, 1, 0.88)},
                    "cannon": {"rot": (0, -30, 0), "off": (-0.15, 0, 0.05)}, "arm_n": {"off": (-0.5, 0, 0.9 + 0.08 * s)},
                    "arm_f": {"off": (-0.6, 0, 0.8 - 0.08 * s)}, "leg_n": {"off": (0.12, 0, 0.06)}, "leg_f": {"off": (-0.1, 0, 0)}})
    pp.finish()
    return K.info(NAMES, (448, 448))
