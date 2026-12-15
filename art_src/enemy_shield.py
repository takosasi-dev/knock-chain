# 盾の敵(shield): 青い丸い体の前(+X)に白い大きな盾。盾の前から来た物は跳ね返す。攻撃しない(構え・攻撃の動きは無い)。右(+X)を向く。
# 盾は少し手前へ向けて、真横の画でも面が見えるようにする(前がどちらかが一目で分かる)。倒れると盾を落とす。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "float", "fly", "down"]


def build(kit):
    col = P["shield"]
    pp, R = K.creature(kit, NAMES, 28.0, col)
    pp.group("shield", (0.6, -0.12, 0.0), "body")
    pp.part("box", "plate", (0.1, 0.62, 1.14), (0.62, -0.12, 0.0), P["plate"], "shield", rot=(0, 0, -28))
    pp.part("ball", "boss", (0.06, 0.13, 0.13), (0.66, -0.24, 0.02), P["metal"], "shield", rot=(0, 0, -28))  # 盾の真ん中の鋲
    for side, y, k in (("f", 0.3, 0.7), ("n", -0.3, 0.88)):
        pp.part("ball", f"foot_{side}", (0.17, 0.12, 0.08), (0.06 if side == "n" else -0.06, y * 0.6, -R + 0.08), K.dark(col, k * 0.8), "root")

    for f, dz in ((1, 0), (5, -0.02), (9, 0)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "scale": (1.0 + abs(dz), 1, 1.0 - abs(dz))}})
    for f, s, dz in ((11, 1, 0.02), (13, 0, -0.01), (15, -1, 0.02), (17, 0, -0.01), (19, 1, 0.02)):
        pp.pose(f, {"body": {"off": (0, 0, dz)}, "foot_n": {"off": (0.12 * s, 0, 0.04 * abs(s))}, "foot_f": {"off": (-0.12 * s, 0, 0.04 * abs(s))},
                    "shield": {"off": (0, 0, 0.02 * s)}})
    for f, dz in ((41, 0), (43, 0.04), (45, 0)):
        pp.pose(f, {"shield": {"off": (-0.06, 0, 0.12 + dz), "rot": (0, -12, 0)}, "foot_n": {"off": (0.02, 0, -0.06 - dz)},
                    "foot_f": {"off": (-0.02, 0, -0.04 - dz)}})
    for f, k in ((51, 1.0), (55, -1.0), (59, 1.0)):
        pp.pose(f, {"shield": {"off": (-0.2, 0, 0.3), "rot": (0, -30 + 8 * k, 0)}, "foot_n": {"off": (-0.2, 0, -0.08 - 0.06 * k)},
                    "foot_f": {"off": (-0.42, 0, 0.06 + 0.06 * k)}})
    for f, turn in ((61, 0), (69, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.18, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "shield": {"off": (-0.45, 0, -0.36), "rot": (0, 70, 0)}, "foot_n": {"off": (0.18, 0, 0.02)}, "foot_f": {"off": (-0.2, 0, 0.02)}})  # 落とした盾がコマの右の縁で切れない所へ(0.5.1)
    pp.finish()
    return K.info(NAMES, (192, 192))
