# 自分(殴る人)の形・骨・動き(待機・走る・殴る・跳ぶ・避ける)。render.py が build(kit) を呼ぶ。右(+X)を向く。左向きは Godot の flip_h。
# 部品は丸と角の丸い箱で、骨に親子付けする(重みは使わない)。手前(-Y)の手足は明るく、奥(+Y)の手足は少し暗い色。
from palette import PALETTE as P

NEAR, FAR = -0.2, 0.2  # 手前と奥の手足の奥行き(m)

BONES = [
    ("hips", None, (0, 0.92), (0, 1.02), 0),
    ("spine", "hips", (0, 1.02), (0, 1.42), 0),
    ("head", "spine", (0, 1.46), (0, 1.72), 0),
    ("arm_n", "spine", (0, 1.38), (0, 1.12), NEAR),
    ("fore_n", "arm_n", (0, 1.12), (0, 0.88), NEAR),
    ("arm_f", "spine", (0, 1.38), (0, 1.12), FAR),
    ("fore_f", "arm_f", (0, 1.12), (0, 0.88), FAR),
    ("thigh_n", "hips", (0, 0.92), (0, 0.5), NEAR / 2),
    ("shin_n", "thigh_n", (0, 0.5), (0, 0.1), NEAR / 2),
    ("thigh_f", "hips", (0, 0.92), (0, 0.5), FAR / 2),
    ("shin_f", "thigh_f", (0, 0.5), (0, 0.1), FAR / 2),
]


def _dark(hexcol, k=0.78):
    h = hexcol.lstrip("#")
    return "#" + "".join(f"{round(int(h[i:i + 2], 16) * k):02X}" for i in (0, 2, 4))


def build(kit):
    rig = kit.Rig(BONES)
    s = kit.shape
    # 胴と頭
    rig.attach(s("box", "pelvis", (0.36, 0.34, 0.2), (0, 0, 0.95), P["pants"]), "hips")
    rig.attach(s("box", "torso", (0.4, 0.38, 0.46), (0.01, 0, 1.22), P["shirt"]), "spine")
    rig.attach(s("ball", "head", (0.19, 0.18, 0.19), (0.02, 0, 1.6), P["skin"]), "head")
    rig.attach(s("ball", "hair", (0.2, 0.19, 0.12), (-0.02, 0, 1.71), P["hair"]), "head")
    rig.attach(s("ball", "eye", (0.025, 0.02, 0.045), (0.17, -0.07, 1.62), P["eye"], line=None), "head")
    # 手足(奥を先に。手前ほど明るい)
    for side, y in (("f", FAR), ("n", NEAR)):
        shirt = P["shirt"] if side == "n" else _dark(P["shirt"])
        pants = P["pants"] if side == "n" else _dark(P["pants"])
        glove = P["glove"] if side == "n" else _dark(P["glove"])
        rig.attach(s("box", f"uarm_{side}", (0.13, 0.13, 0.28), (0, y, 1.25), shirt), f"arm_{side}")
        rig.attach(s("box", f"farm_{side}", (0.11, 0.11, 0.2), (0, y, 1.01), P["skin"] if side == "n" else _dark(P["skin"])), f"fore_{side}")
        rig.attach(s("ball", f"glove_{side}", (0.12, 0.11, 0.11), (0.02, y, 0.86), glove), f"fore_{side}")
        rig.attach(s("box", f"thigh_{side}", (0.17, 0.16, 0.4), (0, y / 2, 0.72), pants), f"thigh_{side}")
        rig.attach(s("box", f"shin_{side}", (0.14, 0.14, 0.36), (0, y / 2, 0.3), pants), f"shin_{side}")
        rig.attach(s("box", f"shoe_{side}", (0.26, 0.16, 0.12), (0.06, y / 2, 0.06), P["shoe"]), f"shin_{side}")

    # 待機(1〜24): 構えて小さく上下
    for f, bob in ((1, 0.0), (7, -0.025), (13, 0.0), (19, -0.025), (25, 0.0)):
        rig.pose(f, {"spine": 8, "head": -6, "arm_n": 25, "fore_n": 95, "arm_f": 40, "fore_f": 100,
                     "thigh_n": 18, "shin_n": -22, "thigh_f": -12, "shin_f": -10}, offset=(0, bob - 0.03))
    # 走る(31〜46): 2 歩で 1 周
    stride = [
        (31, 30, -45, -25, -5, 0.0, -40, 50),
        (35, 5, -90, -5, -40, 0.04, -10, 10),
        (39, -30, -5, 30, -45, 0.0, 50, -40),
        (43, -5, -40, 5, -90, 0.04, 10, -10),
        (47, 30, -45, -25, -5, 0.0, -40, 50),
    ]
    for f, tn, sn, tf, sf, up, an, af in stride:
        rig.pose(f, {"spine": 14, "head": -10, "thigh_n": tn, "shin_n": sn, "thigh_f": tf, "shin_f": sf,
                     "arm_n": an, "fore_n": 80, "arm_f": af, "fore_f": 80}, offset=(0, up - 0.02))
    # 殴る(51〜68): 溜め → 打ち込み(57 に印 hit)→ 戻る
    base = {"thigh_n": 25, "shin_n": -30, "thigh_f": -20, "shin_f": -5}
    rig.pose(51, {**base, "spine": 8, "arm_n": 25, "fore_n": 95, "arm_f": 40, "fore_f": 100}, offset=(0, -0.03))
    rig.pose(55, {**base, "spine": -8, "head": 4, "arm_n": -35, "fore_n": 120, "arm_f": 30, "fore_f": 90}, offset=(-0.06, -0.06))
    rig.pose(57, {**base, "spine": 22, "head": -12, "arm_n": 92, "fore_n": 4, "arm_f": -20, "fore_f": 70,
                  "thigh_n": 40, "shin_n": -15}, offset=(0.12, -0.08))
    rig.pose(61, {**base, "spine": 20, "head": -10, "arm_n": 88, "fore_n": 8, "arm_f": -15, "fore_f": 75,
                  "thigh_n": 38, "shin_n": -18}, offset=(0.1, -0.07))
    for f in (69, 70):  # 70 は 69 と同じ形: 後ろの動きの鍵が 61〜69 の曲がり方を変えない(殴るの絵を 0.5.0 のまま保つ)
        rig.pose(f, {**base, "spine": 8, "arm_n": 25, "fore_n": 95, "arm_f": 40, "fore_f": 100}, offset=(0, -0.03))
    # 跳ぶ(71 = 上がる: 膝を抱えて腕を振り上げる / 73 = 落ちる: 脚を伸ばして腕を広げる)。画面は上下の速さでコマを選んで止める
    rig.pose(71, {"spine": 6, "head": -4, "thigh_n": 75, "shin_n": -100, "thigh_f": 20, "shin_f": -70,
                  "arm_n": 150, "fore_n": 25, "arm_f": 120, "fore_f": 35}, offset=(0, 0.06))
    rig.pose(73, {"spine": 2, "head": 4, "thigh_n": 25, "shin_n": -12, "thigh_f": -18, "shin_f": -22,
                  "arm_n": 105, "fore_n": 30, "arm_f": 70, "fore_f": 45}, offset=(0, 0.0))
    # 避ける(81〜86): 低く前へ踏み込み、腕を後ろへ流す(無敵の間)
    for f, k in ((81, 0.6), (83, 1.0), (85, 1.0), (87, 1.0)):
        rig.pose(f, {"spine": 45 * k, "head": -35 * k, "thigh_n": 70 * k, "shin_n": -85 * k, "thigh_f": -40 * k, "shin_f": -25 * k,
                     "arm_n": -50 * k, "fore_n": 25, "arm_f": -65 * k, "fore_f": 20}, offset=(0.06 * k, -0.2 * k))

    return {
        "size_px": (256, 256),
        "center_m": (0.2, 0.98),  # 画の中心。足元(0, 0)は下から 30 px ほど
        "pivot_m": (0.0, 0.0),
        "animations": {
            "idle": {"start": 1, "end": 24, "step": 2, "loop": True},
            "run": {"start": 31, "end": 46, "step": 2, "loop": True},
            "hit": {"start": 51, "end": 68, "step": 2, "loop": False, "marks": {"hit": 57}},
            "jump": {"start": 71, "end": 74, "step": 2, "loop": False},
            "dodge": {"start": 81, "end": 86, "step": 2, "loop": False},
        },
    }
