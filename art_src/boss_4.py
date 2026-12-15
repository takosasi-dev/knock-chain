# 区域 4 のボス 宙の大王(boss_4): 紫の大きな丸い体に大きな羽 2 枚と小さな冠。宙に浮き(足は無い)、扇撃ちと落下。体の球の半径 = 当たりの円。右(+X)を向く。
# 待機・歩く = 羽ばたく。構え(予兆)は体が予兆の色に寄り、攻撃ごとに形が違う: 扇撃ちは体の前下に玉 3 つが扇にふくらむ、落下は羽を高く掲げて体を引き上げる。
# 攻撃(落下)は羽をたたんで真下へ。被弾は目をつぶってのけぞる。
import _parts as K
from palette import PALETTE as P

NAMES = ["idle", "walk", "windup_volley", "windup_drop", "attack", "down", "hurt"]  # 構えは balance の BOSS.boss_4.pattern の攻撃ごと


def build(kit):
    col = P["boss_4"]
    pp, R = K.creature(kit, NAMES, 56.0, col, warn=0.55, halo_at=1.35, eye_z=0.12)
    for side, y, k in (("f", 0.5, 0.8), ("n", -0.5, 1.0)):
        pp.group(f"wing_{side}", (-0.4, y, 0.5), "body")
        pp.part("ball", f"wing_{side}_b", (0.62, 0.08, 0.42), (-0.85, y * 1.5, 1.15), K.dark(P["wing"], k), f"wing_{side}", rot=(0, -35, 0))
        pp.part("ball", f"wing_{side}_tip", (0.36, 0.08, 0.26), (-1.3, y * 1.6, 1.55), K.dark(col, k * 0.9), f"wing_{side}", rot=(0, -50, 0))
    pp.group("crown", (0.1, 0, R * 0.9), "body")
    pp.part("cyl", "crown_band", (0.3, 0.18), (0.1, 0, R * 0.96), P["crown"], "crown")
    for i, (x, y) in enumerate(((0.32, -0.1), (0.1, -0.3), (-0.14, -0.1))):
        pp.part("cone", f"crown_tip_{i}", (0.07, 0.2), (x, y, R * 0.96 + 0.06), P["crown"], "crown")
    pp.part("cone", "tail", (0.14, 0.5), (-R * 0.85, 0.0, -R * 0.35), K.dark(col, 0.8), "body", rot=(0, -125, 0))
    K.fan(pp, "body", (R + 0.1, 0, -0.2), aim_deg=-30.0, reach=0.6)  # 扇撃ちの構え: 体の前下(下にいる自分の方)に玉が扇に並ぶ

    def flap(f, up, extra=None):
        spec = {"wing_n": {"rot": (-up, 0, 0)}, "wing_f": {"rot": (up, 0, 0)}}
        spec.update(extra or {})
        pp.pose(f, spec)

    for f, up, dz in ((1, 25, 0.0), (3, -5, 0.06), (5, -25, 0.08), (7, 5, 0.02), (9, 25, 0.0)):
        flap(f, up, {"body": {"off": (0, 0, dz)}})
    for f, up, dz in ((11, 30, 0.0), (13, -10, 0.06), (15, -30, 0.08), (17, 10, 0.02), (19, 30, 0.0)):
        flap(f, up, {"body": {"off": (0, 0, dz), "rot": (0, 8, 0)}})
    # 落下の構え(予兆): 羽を頭の上高くへ掲げ、体を引き上げる(真下へ落ちて踏みつける合図)
    for f, k in ((111, 1.0), (113, 1.06), (115, 1.0), (117, 1.06), (119, 1.0)):
        flap(f, 55 * k, {"body": {"off": (0, 0, 0.12), "scale": (0.95, 1, 1.08)}, "wing_n": {"rot": (-55 * k, 25, 0)},
                         "wing_f": {"rot": (55 * k, 25, 0)}})
    # 扇撃ちの構え(予兆): 羽ばたきながら、体の前下に予兆の色の玉 3 つが扇にふくらむ
    for f, up, g in ((101, 20, 0.6), (103, -10, 0.85), (105, -25, 1.0), (107, 5, 1.15), (109, 20, 0.6)):
        flap(f, up, {"fan": {"scale": (g, g, g)}, "body": {"rot": (0, 10, 0)}})
    for f, s in ((31, 1), (33, -1), (35, 1), (37, 1)):
        flap(f, -60, {"body": {"scale": (0.94, 1, 1.08)}, "wing_n": {"rot": (60, -30 + 4 * s, 0)}, "wing_f": {"rot": (-60, -30 + 4 * s, 0)}})
    for f, turn in ((61, 0), (69, 360), (70, 360)):
        flap(f, -50, {"root": {"off": (0, 0, -R * 0.2), "scale": (1.16, 1, 0.8)}, "halo": {"rot": (0, 0, turn)},
                      "crown": {"off": (-0.8, 0, -0.4), "rot": (0, -70, 0)}})
    # 被弾: 目をつぶってのけぞり、体が潰れて震え、冠がずれ、羽がばらばらにばたつく
    for f, s in ((71, 1), (73, -1), (75, 1), (77, -1), (79, 1)):
        pp.pose(f, {"body": {"off": (-0.04 + 0.04 * s, 0, -0.05), "rot": (0, -10, 0), "scale": (1.1, 1, 0.88)},
                    "crown": {"off": (-0.25, 0, 0.15), "rot": (0, -28, 0)},
                    "wing_n": {"rot": (-45 + 15 * s, 20, 0)}, "wing_f": {"rot": (5 - 15 * s, 10, 0)}})
    pp.finish()
    return K.info(NAMES, (448, 448))
