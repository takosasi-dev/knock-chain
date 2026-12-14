# 軽い敵(light): 緑の丸い体に小さな拳と足。近づいて殴る。体の球の半径 = 当たりの円(balance の ENEMY_RADIUS)。右(+X)を向く。
# 動き: 待機・歩く・構え(予兆: 後ろへ反って拳を振りかぶり、体が予兆の色)・殴る・浮いた(見開く)・飛んでいる(手足を投げ出して目をつぶる)・倒れた(潰れて X の目と星)。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup", "attack", "float", "fly", "down"]


def build(kit):
    col = P["light"]
    pp, R = K.creature(kit, NAMES, 26.0, col)
    for side, y, k in (("f", 0.3, 0.7), ("n", -0.3, 0.88)):
        pp.group(f"fist_{side}", (0.48, y, -0.1), "body")
        pp.part("ball", f"fist_{side}_b", (0.15, 0.14, 0.14), (0.48, y, -0.1), K.dark(col, k), f"fist_{side}")
        pp.part("ball", f"foot_{side}", (0.17, 0.12, 0.08), (0.06 if side == "n" else -0.06, y * 0.6, -R + 0.08), K.dark(col, k * 0.8), "root")

    # 待機: 小さく弾む
    for f, dz, sq in ((1, 0, 1.0), (5, -0.02, 0.96), (9, 0, 1.0)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "scale": (2 - sq, 1, sq)}, "fist_n": {"off": (0, 0, dz)}})
    # 歩く: 足を交互に出し、拳を逆に振る
    for f, s, dz in ((11, 1, 0.02), (13, 0, -0.01), (15, -1, 0.02), (17, 0, -0.01), (19, 1, 0.02)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "rot": (0, 6, 0)}, "foot_n": {"off": (0.12 * s, 0, 0.04 * abs(s))},
                    "foot_f": {"off": (-0.12 * s, 0, 0.04 * abs(s))}, "fist_n": {"off": (-0.08 * s, 0, 0)}, "fist_f": {"off": (0.08 * s, 0, 0)}})
    # 構え(予兆): 後ろへ反って、手前の拳を後ろ上へ振りかぶる。体は予兆の色
    for f, k in ((21, 1.0), (23, 1.06), (25, 1.0), (27, 1.06), (29, 1.0)):
        pp.pose(f, {"body": {"rot": (0, -14 * k, 0), "scale": (1.06, 1, 0.94)}, "fist_n": {"off": (-0.6 * k, 0, 0.36 * k)},
                    "fist_f": {"off": (-0.1, 0, 0.12)}, "foot_n": {"off": (0.1, 0, 0)}, "foot_f": {"off": (-0.12, 0, 0)}})
    # 殴る: 前へ乗り出して拳を前に突き出す(当たりは balance の LIGHT_PUNCH: 中心から 36 px 前)
    for f, k in ((31, 1.0), (33, 1.0), (35, 0.9), (37, 1.0)):
        pp.pose(f, {"body": {"rot": (0, 16 * k, 0), "off": (0.04, 0, -0.02)}, "fist_n": {"off": (0.26 * k, 0, 0.08)},
                    "fist_f": {"off": (-0.2, 0, 0.06)}, "foot_n": {"off": (0.14, 0, 0)}, "foot_f": {"off": (-0.16, 0, 0)}})
    # 浮いた: 両手を上げて見開く・足がぶら下がる
    for f, dz in ((41, 0), (43, 0.04), (45, 0)):
        pp.pose(f, {"fist_n": {"off": (-0.26, 0, 0.5 + dz)}, "fist_f": {"off": (-0.32, 0, 0.44 + dz)},
                    "foot_n": {"off": (0.02, 0, -0.06 - dz)}, "foot_f": {"off": (-0.02, 0, -0.04 - dz)}})
    # 飛んでいる: 手足を投げ出してばたつく(立っている時と輪郭が違う)・目をつぶる。回すのは画面の側
    for f, k in ((51, 1.0), (55, -1.0), (59, 1.0)):
        pp.pose(f, {"body": {"scale": (0.96, 1, 0.96)}, "fist_n": {"off": (-0.5, 0, 0.52 + 0.08 * k)}, "fist_f": {"off": (-0.95, 0, 0.3 - 0.08 * k)},
                    "foot_n": {"off": (-0.2, 0, -0.08 - 0.06 * k)}, "foot_f": {"off": (-0.42, 0, 0.06 + 0.06 * k)}})
    # 倒れた: 潰れて X の目、頭の上を星が回る
    for f, turn in ((61, 0), (69, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.18, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "fist_n": {"off": (0.04, 0, -0.26)}, "fist_f": {"off": (-0.5, 0, -0.26)},
                    "foot_n": {"off": (0.18, 0, 0.02)}, "foot_f": {"off": (-0.2, 0, 0.02)}})
    pp.finish()
    return K.info(NAMES, (192, 192))
