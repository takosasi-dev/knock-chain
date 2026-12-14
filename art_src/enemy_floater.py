# 浮遊の敵(floater): 薄紫の丸い体に背中の羽 2 枚。宙に浮いて漂う(重力が無い)。攻撃しない。足は無い。右(+X)を向く。
# 待機 = 羽ばたいて漂う。飛ばされると羽をたたんで目をつぶる。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "float", "fly", "down"]


def build(kit):
    col = P["floater"]
    pp, R = K.creature(kit, NAMES, 24.0, col)
    for side, y, k in (("f", 0.26, 0.82), ("n", -0.26, 1.0)):
        pp.group(f"wing_{side}", (-0.18, y, 0.26), "body")
        pp.part("ball", f"wing_{side}_b", (0.26, 0.05, 0.2), (-0.36, y * 1.4, 0.5), K.dark(P["wing"], k), f"wing_{side}", rot=(0, -30, 0))
    pp.part("cone", "tail", (0.07, 0.2), (-0.42, 0.0, -0.2), K.dark(col, 0.85), "body", rot=(0, -120, 0))

    def flap(f, up, extra=None):
        spec = {"wing_n": {"rot": (-up, 0, 0)}, "wing_f": {"rot": (up, 0, 0)}}
        spec.update(extra or {})
        pp.pose(f, spec)

    for f, up, dz in ((1, 30, 0.0), (3, -10, 0.03), (5, -30, 0.04), (7, 10, 0.01), (9, 30, 0.0)):
        flap(f, up, {"body": {"off": (0, 0, dz)}})
    for f, up in ((41, 40), (43, -20), (45, 40)):
        flap(f, up)
    for f, k in ((51, 1.0), (55, -1.0), (59, 1.0)):
        flap(f, 60 + 10 * k, {"body": {"scale": (0.96, 1, 0.96)}})
    for f, turn in ((61, 0), (69, 360)):
        flap(f, -40, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.18, 1, 0.8)}, "halo": {"rot": (0, 0, turn)}})
    pp.finish()
    return K.info(NAMES, (192, 192))
