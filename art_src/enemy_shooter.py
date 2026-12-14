# 撃つ敵(shooter): 橙の丸い体の前に筒。離れて、構えてから弾を撃つ。右(+X)を向く。
# 構え(予兆)は体を後ろへ引き、筒の口に予兆の色の玉がふくらむ(体も予兆の色)。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup", "float", "fly", "down"]


def build(kit):
    col = P["shooter"]
    pp, R = K.creature(kit, NAMES, 26.0, col)
    pp.group("gun", (0.36, -0.16, -0.06), "body")
    pp.part("cyl", "barrel", (0.12, 0.5), (0.62, -0.16, -0.06), K.dark(P["metal"], 0.7), "gun", rot=(0, 90, 0))
    pp.part("cyl", "muzzle", (0.15, 0.08), (0.86, -0.16, -0.06), K.dark(P["metal"], 0.55), "gun", rot=(0, 90, 0))
    pp.part("ball", "glow", (0.13, 0.13, 0.13), (0.96, -0.2, -0.06), P["warn"], "gun", line=P["line"])
    pp.show("glow", [K.ANIMS["windup"]])
    for side, y, k in (("f", 0.3, 0.7), ("n", -0.3, 0.88)):
        pp.part("ball", f"foot_{side}", (0.17, 0.12, 0.08), (0.06 if side == "n" else -0.06, y * 0.6, -R + 0.08), K.dark(col, k * 0.8), "root")

    for f, dz in ((1, 0), (5, -0.02), (9, 0)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "scale": (1.0 + abs(dz), 1, 1.0 - abs(dz))}})
    for f, s, dz in ((11, 1, 0.02), (13, 0, -0.01), (15, -1, 0.02), (17, 0, -0.01), (19, 1, 0.02)):
        pp.pose(f, {"body": {"off": (0, 0, dz), "rot": (0, -4, 0)}, "foot_n": {"off": (0.12 * s, 0, 0.04 * abs(s))},
                    "foot_f": {"off": (-0.12 * s, 0, 0.04 * abs(s))}})
    # 構え(予兆): 後ろへ引き、筒の口の玉がふくらむ
    for f, g in ((21, 0.6), (23, 0.9), (25, 1.15), (27, 1.35), (29, 0.6)):
        pp.pose(f, {"body": {"off": (-0.05, 0, 0), "rot": (0, -10, 0), "scale": (1.04, 1, 0.96)}, "glow": {"scale": (g, g, g)},
                    "foot_n": {"off": (0.08, 0, 0)}, "foot_f": {"off": (-0.1, 0, 0)}})
    for f, dz in ((41, 0), (43, 0.04), (45, 0)):
        pp.pose(f, {"gun": {"rot": (0, -30, 0)}, "foot_n": {"off": (0.02, 0, -0.06 - dz)}, "foot_f": {"off": (-0.02, 0, -0.04 - dz)}})
    for f, k in ((51, 1.0), (55, -1.0), (59, 1.0)):
        pp.pose(f, {"gun": {"rot": (0, -60 + 10 * k, 0), "off": (-0.1, 0, 0.1)}, "foot_n": {"off": (-0.2, 0, -0.08 - 0.06 * k)},
                    "foot_f": {"off": (-0.42, 0, 0.06 + 0.06 * k)}})
    for f, turn in ((61, 0), (69, 360)):
        pp.pose(f, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.18, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                    "gun": {"rot": (0, 50, 0), "off": (0, 0, -0.1)}, "foot_n": {"off": (0.18, 0, 0.02)}, "foot_f": {"off": (-0.2, 0, 0.02)}})
    pp.finish()
    return K.info(NAMES, (240, 240))
