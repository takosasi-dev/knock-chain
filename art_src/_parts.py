# 敵・ボス・部屋の台本が使う共通の部品(render.py は _ で始まる物を描かない)。骨は使わず、部品を空の物(empty)の木にぶら下げて鍵を打つ。
# 敵とボスは「体の円の中心 = 足元の点(pivot)= 原点」で組み、体の球の半径を当たりの円の半径(px)/ 50 m にそろえる(絵は当たりに合わせる)。
# 動きごとの目(開く・つぶる・X・見開く)と体の色(普段・予兆)は、物を 2 つ作って hide_render の鍵で見せ分ける。
import math

import bmesh
import bpy
from mathutils import Vector

from palette import PALETTE as P

PX_PER_SCREEN_M = 50.0  # 画面の 1 m = 50 px(render.py は 2 倍の 100 px で描く)


def m_of(px):
    """画面の px(当たりの半径など)を m にする。"""
    return px / PX_PER_SCREEN_M


def dark(hexcol, k=0.78):
    h = hexcol.lstrip("#")
    return "#" + "".join(f"{round(int(h[i:i + 2], 16) * k):02X}" for i in (0, 2, 4))


def blend(a, b, t):
    ha, hb = a.lstrip("#"), b.lstrip("#")
    return "#" + "".join(f"{round(int(ha[i:i + 2], 16) * (1 - t) + int(hb[i:i + 2], 16) * t):02X}" for i in (0, 2, 4))


class Puppet:
    """部品の木。group は空の物、part は形。位置は世界の (x, y, z) で渡す(木の親からの位置に直して置く)。
    pose(frame, {名前: {"off": (dx, dy, dz), "rot": (度 x, y, z), "scale": (sx, sy, sz)}}) で、全部の物に鍵を打つ(書かない物は休みの形)。
    show(名前, [(始め, 終わり), ...]) の範囲の外では描かない(hide_render の鍵。pose のたびに打つ)。"""

    def __init__(self, kit):
        self.kit = kit
        self.objs = {}
        self.world = {}
        self.rest = {}
        self.ranges = {}
        self.linear = set()
        self.group("root", (0, 0, 0), None)

    def _place(self, name, obj, loc, parent):
        base = self.world[parent] if parent else (0.0, 0.0, 0.0)
        obj.location = (loc[0] - base[0], loc[1] - base[1], loc[2] - base[2])
        if parent:
            obj.parent = self.objs[parent]
        obj.rotation_mode = "XYZ"
        self.objs[name] = obj
        self.world[name] = tuple(loc)
        self.rest[name] = (tuple(obj.location), tuple(obj.rotation_euler), tuple(obj.scale))
        return obj

    def group(self, name, loc, parent="root"):
        e = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(e)
        return self._place(name, e, loc, parent)

    def part(self, kind, name, size, loc, col, parent="root", line=P["line"], rot=(0, 0, 0)):
        """kind: render.py の shape の ball・box・cyl に、cone(size = (根元の半径, 長さ)。先は +Z)を足した物。"""
        if kind == "cone":
            obj = self._cone(name, size, col, line)
            obj.rotation_euler = [math.radians(a) for a in rot]
        else:
            obj = self.kit.shape(kind, name, size, (0, 0, 0), col, line=line, rot=rot)
        return self._place(name, obj, loc, parent)

    def _cone(self, name, size, col, line):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=size[0], radius2=0.0, depth=size[1])
        bmesh.ops.translate(bm, vec=Vector((0, 0, size[1] / 2)), verts=bm.verts)  # 根元を原点に
        bm.to_mesh(me)
        bm.free()
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        for p in obj.data.polygons:
            p.use_smooth = True
        obj.data.materials.append(self.kit.toon(col))
        if line:
            self.kit.outline(obj, line)
        return obj

    def show(self, name, ranges):
        self.ranges[name] = list(ranges)

    def pose(self, frame, spec=None):
        spec = spec or {}
        for name, obj in self.objs.items():
            loc0, rot0, sc0 = self.rest[name]
            s = spec.get(name, {})
            off = s.get("off", (0, 0, 0))
            obj.location = (loc0[0] + off[0], loc0[1] + off[1], loc0[2] + off[2])
            rot = s.get("rot")
            obj.rotation_euler = [math.radians(a) for a in rot] if rot is not None else rot0
            obj.scale = s.get("scale", sc0)
            obj.keyframe_insert("location", frame=frame)
            obj.keyframe_insert("rotation_euler", frame=frame)
            obj.keyframe_insert("scale", frame=frame)
            if name in self.ranges:
                obj.hide_render = not any(a <= frame <= b for a, b in self.ranges[name])
                obj.keyframe_insert("hide_render", frame=frame)

    def finish(self):
        """linear に入れた物の鍵を直線でつなぐ(回り続ける星など)。hide_render は段のまま。"""
        for name in self.linear:
            ad = self.objs[name].animation_data
            if ad and ad.action:
                for fc in ad.action.fcurves:
                    if fc.data_path != "hide_render":
                        for kp in fc.keyframe_points:
                            kp.interpolation = "LINEAR"


def face_dirs(turn_deg=55.0, spread_deg=18.0):
    """顔の向き: +X(前)を手前(-Y)へ turn_deg 回した向きの左右 spread_deg に目を置く(真横の画でも両目が見える)。"""
    return [math.radians(-turn_deg + spread_deg), math.radians(-turn_deg - spread_deg)]


def eyes(pp, parent, center, R, z=0.15, size=0.17, sets=("open", "shut", "x", "wide"), elev=None):
    """球(中心 center・半径 R)の前の面に両目を置く。sets の種類ごとに物を作り、名前は eye_<種類>_<0|1>_<部品>。
    open: 白目と黒目 / shut: 「> <」につぶる(飛んでいる)/ x: X(倒れた)/ wide: 見開く(浮いた)。返り値は {種類: [名前...]}。"""
    out = {k: [] for k in sets}
    zc = z * R
    for i, a in enumerate(face_dirs()):
        horiz = math.sqrt(max(R * R - zc * zc, 0.0))
        nx, ny = math.cos(a), math.sin(a)
        surf = (center[0] + nx * horiz, center[1] + ny * horiz, center[2] + zc)
        deg = math.degrees(a)
        if "open" in sets:
            n = f"eye_open_{i}_w"
            pp.part("ball", n, (0.05 * R, size * R, size * 1.15 * R), surf, P["eye_white"], parent, rot=(0, 0, deg))
            m = f"eye_open_{i}_p"
            pupil = (surf[0] + nx * 0.05 * R + 0.03 * R, surf[1] + ny * 0.05 * R, surf[2])
            pp.part("ball", m, (0.04 * R, size * 0.5 * R, size * 0.6 * R), pupil, P["line"], parent, line=None, rot=(0, 0, deg))
            out["open"] += [n, m]
        if "wide" in sets:
            n = f"eye_wide_{i}_w"
            pp.part("ball", n, (0.05 * R, size * 1.3 * R, size * 1.5 * R), surf, P["eye_white"], parent, rot=(0, 0, deg))
            m = f"eye_wide_{i}_p"
            pupil = (surf[0] + nx * 0.05 * R, surf[1] + ny * 0.05 * R, surf[2])
            pp.part("ball", m, (0.035 * R, size * 0.3 * R, size * 0.3 * R), pupil, P["line"], parent, line=None, rot=(0, 0, deg))
            out["wide"] += [n, m]
        if "shut" in sets:  # 「>」「<」: 2 本の棒を目の内側の端で合わせる
            for k, tilt in ((0, 28), (1, -28)):
                n = f"eye_shut_{i}_{k}"
                at = (surf[0] + nx * 0.02 * R, surf[1] + ny * 0.02 * R, surf[2] + (0.06 if k == 0 else -0.06) * R)
                pp.part("box", n, (0.05 * R, size * 1.3 * R, 0.06 * R), at, P["line"], parent, line=None, rot=(tilt if i == 0 else -tilt, 0, deg))
                out["shut"].append(n)
        if "x" in sets:
            for k, tilt in ((0, 45), (1, -45)):
                n = f"eye_x_{i}_{k}"
                at = (surf[0] + nx * 0.02 * R, surf[1] + ny * 0.02 * R, surf[2])
                pp.part("box", n, (0.05 * R, size * 1.5 * R, 0.07 * R), at, P["line"], parent, line=None, rot=(tilt, 0, deg))
                out["x"].append(n)
    return out


def halo(pp, parent, at, R, count=3, color=None):
    """倒れた時に頭の上を回る星(小さな球)。名前は halo と halo_<i>。回すのは halo の rot の z。"""
    pp.group("halo_tilt", at, parent)  # 輪を手前へ倒す(真横から見ても輪に見える)
    pp.objs["halo_tilt"].rotation_euler = (-1.1, 0, 0)
    pp.rest["halo_tilt"] = (pp.rest["halo_tilt"][0], (-1.1, 0, 0), pp.rest["halo_tilt"][2])
    pp.group("halo", at, "halo_tilt")
    pp.linear.add("halo")
    names = []
    for i in range(count):
        a = math.tau * i / count
        n = f"halo_{i}"
        pp.part("ball", n, (0.09 * R, 0.09 * R, 0.09 * R), (at[0] + math.cos(a) * 0.55 * R, at[1] + math.sin(a) * 0.55 * R, at[2]),
                color or P["fuse"], "halo")
        names.append(n)
    return names


# 動きの鍵の範囲(Blender のコマ。描き出しは 2 コマ送り)。敵の台本はこの中から使う物を選ぶ。
ANIMS = {
    "idle": (1, 9),
    "walk": (11, 19),
    "windup": (21, 29),
    "attack": (31, 37),
    "float": (41, 45),
    "fly": (51, 59),
    "down": (61, 69),
    # ボスだけ(0.5.1): 被弾(光を切っても分かる姿)と、攻撃ごとの構え(予兆。windup_<攻撃>)。69 の後ろに鍵を足すので、ボスの台本は 70 に 69 と同じ形を打つ
    "hurt": (71, 79),
    "windup_stomp": (81, 89),
    "windup_rush": (91, 99),
    "windup_volley": (101, 109),
    "windup_drop": (111, 119),
}


def is_windup(name):
    """予兆の構え(windup と windup_<攻撃>)。予兆の色の体を見せる動き。"""
    return name.startswith("windup")


def anim_table(names, loops=None):
    """render.py に渡す動きの表(end は鍵の最後の 1 つ前 = 繰り返しの頭と同じコマを描かない)。"""
    out = {}
    for n in names:
        a, b = ANIMS[n]
        out[n] = {"start": a, "end": b - 1, "step": 2, "loop": True if loops is None else n in loops}
    return out


def ranges_except(names, skip):
    """names の動きのうち skip に無い物の範囲(普段の目・普段の体を見せる範囲)。"""
    return [ANIMS[n] for n in names if n not in skip]


def creature(kit, names, r_px, col, warn=0.75, squash=0.95, halo_at=1.1, eye_z=0.15, belly=True):
    """丸い体の生き物の土台: 体(普段と予兆の色の 2 つ。group "body" の下)・お腹・目 4 種・倒れた時の星と、動きごとの見せ分け。
    返り値は (Puppet, R(m))。予兆の色の体は構え(windup・windup_<攻撃>)の間だけ、目は 開く(待機・歩く・構え・攻撃)・見開く(浮いた)・
    つぶる(飛んでいる・被弾)・X(倒れた)。"""
    R = m_of(r_px)
    pp = Puppet(kit)
    warns = [n for n in names if is_windup(n)]
    pp.group("body", (0, 0, 0))
    pp.part("ball", "body_n", (R, R * squash, R), (0, 0, 0), col, "body")
    pp.show("body_n", ranges_except(names, warns))
    if warns:
        pp.part("ball", "body_w", (R, R * squash, R), (0, 0, 0), blend(col, P["warn"], warn), "body")
        pp.show("body_w", [ANIMS[n] for n in warns])
    if belly:
        pp.part("ball", "belly", (R * 0.45, R * 0.12, R * 0.42), (R * 0.2, -R * 0.86 * squash, -R * 0.36), blend(col, P["eye_white"], 0.45), "body", line=None)
        pp.show("belly", ranges_except(names, warns))
    ey = eyes(pp, "body", (0, 0, 0), R, z=eye_z)
    for n in ey["open"]:
        pp.show(n, [ANIMS[a] for a in names if a in ("idle", "walk", "attack") or is_windup(a)])
    for kind, anims in (("wide", ["float"]), ("shut", ["fly", "hurt"]), ("x", ["down"])):
        for n in ey[kind]:
            pp.show(n, [ANIMS[a] for a in anims])
    for n in halo(pp, "root", (0, 0, R * halo_at), R):
        pp.show(n, [ANIMS["down"]])
    return pp, R


def fan(pp, parent, at, aim_deg=0.0, spread=24.0, reach=0.7, size=0.13):
    """扇撃ちの構え(windup_volley)の合図: 予兆の色の玉 3 つを at から前(aim_deg、+ は上)へ扇に並べる。group "fan" の scale でふくらませる。
    どのボスでも扇撃ちの前はこの形(弾の色の玉が扇に並ぶ)。"""
    pp.group("fan", at, parent)
    for i in (-1, 0, 1):
        a = math.radians(aim_deg + spread * i)
        n = f"fan_{i + 1}"
        pp.part("ball", n, (size, size, size), (at[0] + math.cos(a) * reach, at[1] - 0.2, at[2] + math.sin(a) * reach), P["warn"], "fan")
        pp.show(n, [ANIMS["windup_volley"]])


def info(names, size_px):
    """敵の台本の build が返す表(足元の点 = 体の円の中心 = 原点)。"""
    return {"size_px": size_px, "center_m": (0.0, 0.0), "pivot_m": (0.0, 0.0), "animations": anim_table(names)}
