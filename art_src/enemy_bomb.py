# 爆発する敵(bomb): 黒っぽい丸い体の上に導火線と火花。うろつき、近づくと点滅して(予兆)爆発する。飛んで当たっても爆発する。右(+X)を向く。
# 構え(予兆)は体が予兆の色と普段の色を交互に(1 秒に 3 回まで)、火花が大きくなり、体が膨らむ。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup", "float", "fly", "down"]
BLINK = (21, 24)  # 構えのうち予兆の色を見せる半分(21・23 のコマ。25・27 は普段の色)


def build(kit):
    col = P["bomb"]
    pp, R = K.creature(kit, NAMES, 24.0, col, warn=0.85)
    a, b = K.ANIMS["windup"]
    pp.show("body_n", K.ranges_except(NAMES, ["windup"]) + [(BLINK[1] + 1, b)])
    pp.show("body_w", [BLINK])
    pp.show("belly", K.ranges_except(NAMES, ["windup"]) + [(BLINK[1] + 1, b)])
    pp.group("fuse", (0.06, 0, R * 0.92), "body")
    pp.part("cyl", "fuse_b", (0.035, 0.24), (0.12, 0, R * 0.92 + 0.1), K.blend(P["horn"], col, 0.4), "fuse", rot=(0, 24, 0))
    pp.group("spark", (0.17, 0, R * 0.92 + 0.22), "fuse")
    pp.part("ball", "spark_b", (0.08, 0.08, 0.08), (0.17, 0, R * 0.92 + 0.22), P["fuse"], "spark", line=None)
    pp.part("ball", "spark_w", (0.06, 0.06, 0.06), (0.17, -0.02, R * 0.92 + 0.22), P["warn"], "spark", line=None)
    pp.show("spark_b", K.ranges_except(NAMES, ["down"]))
    pp.show("spark_w", K.ranges_except(NAMES, ["down"]))
    for side, y, k in (("f", 0.26, 0.7), ("n", -0.26, 0.9)):
        pp.part("ball", f"foot_{side}", (0.14, 0.1, 0.07), (0.05 if side == "n" else -0.05, y * 0.6, -R + 0.07), K.dark(col, k * 0.8), "root")

    for f, s in ((1, 1.0), (3, 0.7), (5, 1.1), (7, 0.8), (9, 1.0)):
        pp.pose(f, {"spark": {"scale": (s, s, s)}, "body": {"off": (0, 0, -0.01 * (s - 1))}})
    for f, s, dz in ((11, 1, 0.02), (13, 0, -0.01), (15, -1, 0.02), (17, 0, -0.01), (19, 1, 0.02)):
        pp.pose(f, {"body": {"off": (0, 0, dz)}, "foot_n": {"off": (0.1 * s, 0, 0.03 * abs(s))}, "foot_f": {"off": (-0.1 * s, 0, 0.03 * abs(s))},
                    "spark": {"scale": (1 + 0.2 * s, 1 + 0.2 * s, 1 + 0.2 * s)}})
    # 構え(予兆): 膨らんで火花が大きくなる。色は BLINK の半分だけ予兆の色
    for f, k in ((21, 1.1), (23, 1.14), (25, 1.1), (27, 1.14), (29, 1.1)):
        pp.pose(f, {"body": {"scale": (k, 1, k)}, "spark": {"scale": (1.8 * k, 1.8 * k, 1.8 * k)},  # 火花がコマの上の縁で切れない大きさ(0.5.1)
                    "foot_n": {"off": (0.06, 0, 0)}, "foot_f": {"off": (-0.06, 0, 0)}})
    for f, dz in ((41, 0), (43, 0.04), (45, 0)):
        pp.pose(f, {"foot_n": {"off": (0.02, 0, -0.05 - dz)}, "foot_f": {"off": (-0.02, 0, -0.04 - dz)}, "fuse": {"rot": (0, -20, 0)}})
    for f, k in ((51, 1.0), (55, -1.0), (59, 1.0)):
        pp.pose(f, {"foot_n": {"off": (-0.2, 0, -0.06 - 0.05 * k)}, "foot_f": {"off": (-0.36, 0, 0.06 + 0.05 * k)},
                    "fuse": {"rot": (0, -50 + 10 * k, 0)}, "spark": {"scale": (1.6, 1.6, 1.6)}})
    for f, turn in ((61, 0), (69, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.18, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "fuse": {"rot": (0, 60, 0)}, "foot_n": {"off": (0.16, 0, 0.02)}, "foot_f": {"off": (-0.16, 0, 0.02)}})
    pp.finish()
    return K.info(NAMES, (192, 192))
