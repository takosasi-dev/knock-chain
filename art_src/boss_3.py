# 区域 3 のボス 盾の殿様(boss_3): 藍色の大きな丸い体に鉄の兜と金の鍬形、前(+X)に大きな盾。前から当てた敵は盾で受ける。突進と扇撃ち。右(+X)を向く。
# 盾は少し手前へ向けて面を見せる(どちらが前か一目で分かる)。構え(予兆)は体が予兆の色に寄り、攻撃ごとに形が違う: 突進は低く前のめりで盾を突き出し
# 後ろ足で床をかく、扇撃ちは背を伸ばして盾の上に玉 3 つが扇にふくらむ。突進は盾を前に突き出す。被弾は目をつぶってのけぞる。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup_rush", "windup_volley", "attack", "down", "hurt"]  # 構えは balance の BOSS.boss_3.pattern の攻撃ごと


def build(kit):
    col = P["boss_3"]
    pp, R = K.creature(kit, NAMES, 62.0, col, warn=0.55, halo_at=1.4, eye_z=0.0)
    pp.group("helmet", (0, 0, R * 0.4), "body")
    pp.part("ball", "kabuto", (R * 1.04, R * 1.0, R * 0.62), (-0.04, 0, R * 0.42), P["metal"], "helmet")
    pp.part("box", "brim", (R * 2.1, R * 1.95, 0.1), (-0.04, 0, R * 0.2), K.dark(P["metal"], 0.75), "helmet")
    for side, y in (("f", 0.14), ("n", -0.14)):
        pp.part("cone", f"crest_{side}", (0.08, 0.6), (0.5, y, R * 0.82), P["crown"], "helmet", rot=(-14 if side == "n" else 14, 22, 0))
    pp.group("shield", (R + 0.1, -0.3, -0.05), "body")
    pp.part("box", "plate", (0.16, 1.0, 2.3), (R + 0.12, -0.3, -0.05), P["plate"], "shield", rot=(0, 0, -26))
    pp.part("ball", "plate_mark", (0.08, 0.28, 0.28), (R + 0.2, -0.48, 0.05), P["crown"], "shield", rot=(0, 0, -26))
    K.fan(pp, "body", (R, 0, R * 0.9), aim_deg=0.0, reach=0.6)  # 扇撃ちの構え: 盾の上に予兆の色の玉が扇に並ぶ
    for side, y, k in (("f", 0.5, 0.7), ("n", -0.5, 0.9)):
        pp.group(f"leg_{side}", (0.28 if side == "n" else -0.28, y, -R + 0.2))
        pp.part("box", f"foot_{side}", (0.48, 0.32, 0.24), (0.34 if side == "n" else -0.22, y, -R + 0.12), K.dark(col, k * 0.75), f"leg_{side}")

    for f, dz in ((1, 0), (5, -0.04), (9, 0)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "scale": (1.0 + abs(dz) * 0.5, 1, 1.0 - abs(dz) * 0.5)}})
    for f, s, dz in ((11, 1, 0.05), (13, 0, -0.03), (15, -1, 0.05), (17, 0, -0.03), (19, 1, 0.05)):
        pp.pose(f, {"body": {"off": (0, 0, dz)}, "leg_n": {"off": (0.2 * s, 0, 0.1 * abs(s))}, "leg_f": {"off": (-0.2 * s, 0, 0.1 * abs(s))},
                    "shield": {"off": (0, 0, 0.03 * s)}})
    # 突進の構え(予兆): 体を後ろへ引いて低く前のめり、盾を前へ低く突き出し、後ろ足で床をかく(どのボスでも同じ形)
    for f, s in ((91, 1), (93, -1), (95, 1), (97, -1), (99, 1)):
        pp.pose(f, {"body": {"off": (-0.2, 0, -0.1), "rot": (0, 26, 0), "scale": (1.12, 1, 0.9)}, "shield": {"off": (0.3, 0, -0.1)},
                    "leg_n": {"off": (0.25, 0, 0)}, "leg_f": {"off": (-0.45 + 0.15 * s, 0, 0.06 + 0.06 * s)}})
    # 扇撃ちの構え(予兆): 背を伸ばして盾を下げ、盾の上に予兆の色の玉 3 つが扇にふくらむ
    for f, g in ((101, 0.6), (103, 0.85), (105, 1.0), (107, 1.15), (109, 0.6)):
        pp.pose(f, {"body": {"off": (0, 0, 0.04), "scale": (0.96, 1, 1.06)}, "shield": {"off": (0.05, 0, -0.35)}, "fan": {"scale": (g, g, g)}})
    for f, s in ((31, 1), (33, -1), (35, 1), (37, 1)):
        pp.pose(f, {"body": {"rot": (0, 18, 0)}, "shield": {"off": (0.22, 0, 0.0)}, "leg_n": {"off": (0.3 * s, 0, 0.1)},
                    "leg_f": {"off": (-0.3 * s, 0, 0.1)}})
    for f, turn in ((61, 0), (69, 360), (70, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.16, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "shield": {"off": (-0.7, 0, -0.65), "rot": (0, 80, 0)}, "helmet": {"off": (-0.2, 0, -0.1), "rot": (0, -20, 0)},
                    "leg_n": {"off": (0.3, 0, 0.05)}, "leg_f": {"off": (-0.3, 0, 0.05)}})
    # 被弾: 目をつぶってのけぞり、体が潰れて震え、兜が後ろへずれ、盾が前へ泳ぐ
    for f, s in ((71, 1), (73, -1), (75, 1), (77, -1), (79, 1)):
        pp.pose(f, {"body": {"off": (-0.1 + 0.05 * s, 0, -0.05), "rot": (0, -18, 0), "scale": (1.1, 1, 0.88)},
                    "helmet": {"off": (-0.25, 0, 0.15), "rot": (0, -22, 0)}, "shield": {"off": (0.15, 0, 0.1 + 0.04 * s), "rot": (0, 14, 0)},
                    "leg_n": {"off": (0.12, 0, 0.06)}, "leg_f": {"off": (-0.1, 0, 0)}})
    pp.finish()
    return K.info(NAMES, (448, 448))
