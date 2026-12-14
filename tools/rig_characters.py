#!/usr/bin/env python3
"""
BATTLEFIELD: FIVE FLAGS -- подготовка моделей персонажей для Godot 4.

Для каждого GLB из assets/characters скрипт:
  1. нормализует модель (солдат: рост 1.8 м, ступни на y=0, лицом к +Z);
  2. упрощает сетку кластеризацией вершин (~1.5 млн треугольников -> десятки тысяч);
  3. добавляет скелет с именами костей из ТЗ (в Godot станет Skeleton3D);
  4. считает веса вершин (JOINTS_0 / WEIGHTS_0) и inverse bind matrices;
  5. сохраняет результат в assets/characters/rigged/<имя>.glb

Запуск из корня репозитория:
    python3 tools/rig_characters.py

Нужен numpy. В Termux:  pkg install python-numpy
Исходные файлы не меняются.
"""

import argparse
import json
import os
import struct

import numpy as np

BODY_HEIGHT = 1.8            # метры, рост солдата
ARMS_SCALE = 0.6             # масштаб модели рук (вид от первого лица)
BODY_TARGET_VERTS = 9000     # после упрощения, для мобильного GPU
ARMS_TARGET_VERTS = 7000

# Центр модели по X/Z и уровень ступней по Y в исходных координатах.
# Получено анализом срезов white_soldier.glb / yellow_soldier.glb (y: -0.5..0.5).
BODY_CENTER = (-0.02, -0.5, 0.04)

# name, parent, dx (от центра, в исходных ед.), высота (доля роста), dz
BODY_LAYOUT = [
    ("Root", None, 0.00, 0.00, 0.00),
    ("Hips", "Root", 0.00, 0.50, 0.00),
    ("Spine", "Hips", 0.00, 0.58, 0.00),
    ("Spine1", "Spine", 0.00, 0.65, 0.00),
    ("Chest", "Spine1", 0.00, 0.73, 0.00),
    ("Neck", "Chest", 0.00, 0.82, 0.00),
    ("Head", "Neck", 0.00, 0.85, 0.01),
    ("LeftShoulder", "Chest", 0.08, 0.76, 0.00),
    ("LeftUpperArm", "LeftShoulder", 0.12, 0.73, 0.00),
    ("LeftLowerArm", "LeftUpperArm", 0.13, 0.56, 0.03),
    ("LeftHand", "LeftLowerArm", 0.12, 0.45, 0.06),
    ("RightShoulder", "Chest", -0.08, 0.76, 0.00),
    ("RightUpperArm", "RightShoulder", -0.13, 0.73, 0.00),
    ("RightLowerArm", "RightUpperArm", -0.14, 0.56, 0.03),
    ("RightHand", "RightLowerArm", -0.13, 0.45, 0.06),
    ("LeftUpperLeg", "Hips", 0.05, 0.48, 0.00),
    ("LeftLowerLeg", "LeftUpperLeg", 0.05, 0.26, 0.00),
    ("LeftFoot", "LeftLowerLeg", 0.05, 0.06, -0.02),
    ("LeftToe", "LeftFoot", 0.05, 0.02, 0.14),
    ("RightUpperLeg", "Hips", -0.05, 0.48, 0.00),
    ("RightLowerLeg", "RightUpperLeg", -0.05, 0.26, 0.00),
    ("RightFoot", "RightLowerLeg", -0.05, 0.06, -0.02),
    ("RightToe", "RightFoot", -0.05, 0.02, 0.14),
]

ARMS_NAMES = [
    ("ArmsRoot", None),
    ("ArmsSpine", "ArmsRoot"),
    ("LeftShoulder", "ArmsSpine"),
    ("LeftUpperArm", "LeftShoulder"),
    ("LeftLowerArm", "LeftUpperArm"),
    ("LeftHand", "LeftLowerArm"),
    ("RightShoulder", "ArmsSpine"),
    ("RightUpperArm", "RightShoulder"),
    ("RightLowerArm", "RightUpperArm"),
    ("RightHand", "RightLowerArm"),
]

# Кости, которые не участвуют в деформации (корни).
NON_DEFORM = {"Root", "ArmsRoot"}

# Ширина влияния каждой кости (метры). Торсовые кости широкие, потому что
# торс шире любой одной кости; конечности узкие, чтобы сгибы были чёткими.
SIGMA = {
    "Hips": 0.20, "Spine": 0.20, "Spine1": 0.20, "Chest": 0.20, "Neck": 0.10, "Head": 0.14,
    "LeftShoulder": 0.12, "LeftUpperArm": 0.11, "LeftLowerArm": 0.10, "LeftHand": 0.08,
    "RightShoulder": 0.12, "RightUpperArm": 0.11, "RightLowerArm": 0.10, "RightHand": 0.08,
    "LeftUpperLeg": 0.12, "LeftLowerLeg": 0.10, "LeftFoot": 0.07, "LeftToe": 0.05,
    "RightUpperLeg": 0.12, "RightLowerLeg": 0.10, "RightFoot": 0.07, "RightToe": 0.05,
    "ArmsSpine": 0.10, "ArmsRoot": 0.10,
}

COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16,
        5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# ---------- чтение GLB ----------

def read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, version, _ = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2:
        raise SystemExit(f"{path}: это не GLB 2.0")
    off = 12
    jlen, _ = struct.unpack_from("<II", data, off)
    off += 8
    gltf = json.loads(data[off:off + jlen].decode("utf-8"))
    off += jlen
    blen, _ = struct.unpack_from("<II", data, off)
    off += 8
    return gltf, data[off:off + blen]


def read_accessor(gltf, bin_data, index):
    acc = gltf["accessors"][index]
    view = gltf["bufferViews"][acc["bufferView"]]
    dtype = COMP[acc["componentType"]]
    ncomp = NCOMP[acc["type"]]
    if view.get("byteStride") not in (None, 0):
        if view["byteStride"] != np.dtype(dtype).itemsize * ncomp:
            raise SystemExit("чередующиеся буферы (byteStride) не поддерживаются")
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    arr = np.frombuffer(bin_data, dtype=dtype, count=acc["count"] * ncomp, offset=start).copy()
    return arr.reshape(acc["count"], ncomp) if ncomp > 1 else arr


# ---------- упрощение сетки ----------

def cluster_ids(p, cell, mn):
    q = np.floor((p - mn) / cell).astype(np.int64)
    dims = q.max(axis=0) + 1
    key = q[:, 0] + dims[0] * (q[:, 1] + dims[1] * q[:, 2])
    _, inv = np.unique(key, return_inverse=True)
    return inv.reshape(-1)


def decimate(p, n, uv, idx, target):
    """Кластеризация вершин по сетке: подбираем самый мелкий размер ячейки,
    при котором вершин не больше target. Позиции и нормали усредняются,
    UV берётся у одной вершины кластера."""
    mn, mx = p.min(axis=0), p.max(axis=0)
    lo, hi = 1e-4, float((mx - mn).max()) + 1e-3
    best = None
    for _ in range(26):
        mid = 0.5 * (lo + hi)
        inv = cluster_ids(p, mid, mn)
        if inv.max() + 1 > target:
            lo = mid
        else:
            hi = mid
            best = inv
    if best is None:
        best = cluster_ids(p, hi, mn)
    inv = best
    k = int(inv.max()) + 1
    cnt = np.bincount(inv, minlength=k).astype(np.float64)
    newp = np.column_stack([np.bincount(inv, weights=p[:, i], minlength=k) for i in range(3)]) / cnt[:, None]
    newn = np.column_stack([np.bincount(inv, weights=n[:, i], minlength=k) for i in range(3)])
    newn /= np.linalg.norm(newn, axis=1, keepdims=True) + 1e-12
    _, first = np.unique(inv, return_index=True)
    newuv = uv[first]
    tri = inv[idx].reshape(-1, 3)
    ok = (tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])
    return newp, newn, newuv, tri[ok].reshape(-1)


# ---------- скелет ----------

def body_joints(s):
    out = []
    for name, parent, dx, f, dz in BODY_LAYOUT:
        out.append((name, parent, np.array([dx * s, f * BODY_HEIGHT, dz * s])))
    return out


def arms_joints(p):
    """Две руки: делим меш на два кластера (k-means по 3D), каждая рука
    получает ось по главной компоненте кластера (PCA). Корень руки -- конец
    оси, который ниже на экране."""
    sub = p[::4]
    c = np.array([sub[sub[:, 0] < 0].mean(axis=0), sub[sub[:, 0] >= 0].mean(axis=0)])
    for _ in range(20):
        d = ((sub[:, None, :] - c[None, :, :]) ** 2).sum(axis=2)
        lab = d.argmin(axis=1)
        c = np.array([sub[lab == 0].mean(axis=0), sub[lab == 1].mean(axis=0)])
    chains = []
    for k in (0, 1):
        q = sub[lab == k]
        m = q.mean(axis=0)
        w, v = np.linalg.eigh(np.cov((q - m).T))
        axis = v[:, -1]
        t = (q - m) @ axis
        a, b = m + axis * t.min(), m + axis * t.max()
        if a[1] > b[1]:
            a, b = b, a
        chains.append((a, b))
    chains.sort(key=lambda ab: -ab[0][0])   # больший X -> левая рука
    (la, lb), (ra, rb) = chains
    spine = 0.5 * (la + ra)

    def chain(a, b):
        return [a, a + 0.33 * (b - a), a + 0.66 * (b - a), b]

    lp, rp = chain(la, lb), chain(ra, rb)
    pos = {
        "ArmsRoot": np.zeros(3),
        "ArmsSpine": spine,
        "LeftShoulder": lp[0], "LeftUpperArm": lp[1], "LeftLowerArm": lp[2], "LeftHand": lp[3],
        "RightShoulder": rp[0], "RightUpperArm": rp[1], "RightLowerArm": rp[2], "RightHand": rp[3],
    }
    return [(name, parent, pos[name]) for name, parent in ARMS_NAMES]


# ---------- веса ----------

def skin_weights(p, joints):
    names = [j[0] for j in joints]
    children = {n: [] for n in names}
    for name, parent, _ in joints:
        if parent:
            children[parent].append(name)
    pos_of = {name: pos for name, _, pos in joints}
    parent_of = {name: parent for name, parent, _ in joints}

    segs, sig = [], []
    for name, _, pj in joints:
        if children[name]:
            tail = pos_of[children[name][0]]
        elif parent_of[name]:
            tail = pj + (pj - pos_of[parent_of[name]]) * 0.8
        else:
            tail = pj + np.array([0.0, 0.1, 0.0])
        segs.append((pj, tail))
        sig.append(SIGMA.get(name, 0.10))

    N, B = len(p), len(joints)
    D = np.empty((N, B))
    for i, (a, b) in enumerate(segs):
        ab = b - a
        t = np.clip((p - a) @ ab / (ab @ ab + 1e-12), 0.0, 1.0)
        D[:, i] = np.linalg.norm(p - (a + t[:, None] * ab), axis=1)
    sig = np.array(sig)
    logw = -(D / sig[None, :]) ** 2
    allowed = np.array([n not in NON_DEFORM for n in names])
    logw[:, ~allowed] = -np.inf
    logw -= logw.max(axis=1, keepdims=True)
    W = np.exp(logw)
    top = np.argsort(-W, axis=1)[:, :4]
    tw = np.take_along_axis(W, top, axis=1)
    tw /= tw.sum(axis=1, keepdims=True)
    return top, tw


def quantize_weights(tw):
    w8 = np.floor(tw * 255).astype(np.int64)
    diff = 255 - w8.sum(axis=1)
    w8[np.arange(len(w8)), np.argmax(tw, axis=1)] += diff
    return w8.astype(np.uint8)


# ---------- запись GLB ----------

class BinBuilder:
    def __init__(self):
        self.data = bytearray()
        self.views = []
        self.accessors = []

    def view(self, raw):
        self.data += b"\0" * ((-len(self.data)) % 4)
        offset = len(self.data)
        self.data += raw
        self.views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(raw)})
        return len(self.views) - 1

    def accessor(self, view, ctype, count, atype, minmax=None, normalized=False):
        a = {"bufferView": view, "componentType": ctype, "count": count, "type": atype}
        if minmax is not None:
            a["min"], a["max"] = minmax
        if normalized:
            a["normalized"] = True
        self.accessors.append(a)
        return len(self.accessors) - 1


def write_glb(path, gltf_src, bin_src, p, n, uv, tri, top, w8, joints, mesh_name):
    b = BinBuilder()
    images = []
    for im in gltf_src.get("images", []):
        sv = gltf_src["bufferViews"][im["bufferView"]]
        o = sv.get("byteOffset", 0)
        new_im = dict(im)
        new_im["bufferView"] = b.view(bin_src[o:o + sv["byteLength"]])
        images.append(new_im)

    p32 = p.astype(np.float32)
    a_pos = b.accessor(b.view(p32.tobytes()), 5126, len(p32), "VEC3",
                       minmax=(p32.min(axis=0).tolist(), p32.max(axis=0).tolist()))
    a_nrm = b.accessor(b.view(n.astype(np.float32).tobytes()), 5126, len(n), "VEC3")
    a_uv = b.accessor(b.view(uv.astype(np.float32).tobytes()), 5126, len(uv), "VEC2")

    if len(p) < 65535:
        idx_bytes, idx_ctype = tri.astype(np.uint16).tobytes(), 5123
    else:
        idx_bytes, idx_ctype = tri.astype(np.uint32).tobytes(), 5125
    a_idx = b.accessor(b.view(idx_bytes), idx_ctype, len(tri), "SCALAR")

    a_jnt = b.accessor(b.view(top.astype(np.uint8).tobytes()), 5121, len(top), "VEC4")
    a_wgt = b.accessor(b.view(w8.tobytes()), 5121, len(w8), "VEC4", normalized=True)

    ibm = np.zeros((len(joints), 16), dtype=np.float32)
    for k, (_, _, g) in enumerate(joints):
        m = np.eye(4, dtype=np.float32)
        m[:3, 3] = -g
        ibm[k] = m.T.reshape(16)           # glTF хранит матрицы по столбцам
    a_ibm = b.accessor(b.view(ibm.tobytes()), 5126, len(joints), "MAT4")

    names = [j[0] for j in joints]
    index = {nm: i for i, nm in enumerate(names)}
    kids = {nm: [] for nm in names}
    for nm, parent, _ in joints:
        if parent:
            kids[parent].append(nm)
    base = 2                                   # 0 = корень сцены, 1 = меш
    nodes = [{"name": "Character", "children": [1, base]},
             {"name": mesh_name, "mesh": 0, "skin": 0}]
    for nm, parent, g in joints:
        t = g if parent is None else g - joints[index[parent]][2]
        node = {"name": nm, "translation": [float(v) for v in t]}
        if kids[nm]:
            node["children"] = [base + index[c] for c in kids[nm]]
        nodes.append(node)

    skin = {"joints": list(range(base, base + len(joints))),
            "skeleton": base, "inverseBindMatrices": a_ibm}
    mesh = {"name": mesh_name, "primitives": [{
        "attributes": {"POSITION": a_pos, "NORMAL": a_nrm, "TEXCOORD_0": a_uv,
                       "JOINTS_0": a_jnt, "WEIGHTS_0": a_wgt},
        "indices": a_idx, "material": 0, "mode": 4}]}

    gltf = {
        "asset": {"version": "2.0", "generator": "BATTLEFIELD FIVE FLAGS rig_characters.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": nodes,
        "meshes": [mesh],
        "skins": [skin],
        "materials": gltf_src.get("materials", []),
        "textures": gltf_src.get("textures", []),
        "images": images,
        "accessors": b.accessors,
        "bufferViews": b.views,
        "buffers": [{"byteLength": len(b.data)}],
    }
    if "samplers" in gltf_src:
        gltf["samplers"] = gltf_src["samplers"]

    js = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    js += b" " * ((-len(js)) % 4)
    binary = bytes(b.data) + b"\0" * ((-len(b.data)) % 4)
    total = 12 + 8 + len(js) + 8 + len(binary)
    out = struct.pack("<4sII", b"glTF", 2, total)
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(binary), 0x004E4942) + binary
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(out)


# ---------- основной конвейер ----------

def rig_file(src, dst, kind):
    print(f"== {os.path.basename(src)}  ({kind})")
    gltf, bin_data = read_glb(src)
    prims = gltf["meshes"][0]["primitives"]
    if len(prims) != 1:
        raise SystemExit("ожидается один примитив в меше")
    prim = prims[0]
    at = prim["attributes"]
    pos = read_accessor(gltf, bin_data, at["POSITION"]).astype(np.float64)
    nrm = read_accessor(gltf, bin_data, at["NORMAL"]).astype(np.float64)
    uv = read_accessor(gltf, bin_data, at["TEXCOORD_0"]).astype(np.float32)
    idx = read_accessor(gltf, bin_data, prim["indices"]).astype(np.int64)
    print(f"   исходно: вершин {len(pos)}, треугольников {len(idx) // 3}")

    if kind == "body":
        s = BODY_HEIGHT / (pos[:, 1].max() - pos[:, 1].min())
        cx, ymin, cz = BODY_CENTER
        p = np.empty_like(pos)
        p[:, 0] = (pos[:, 0] - cx) * s
        p[:, 1] = (pos[:, 1] - ymin) * s
        p[:, 2] = (pos[:, 2] - cz) * s
        target = BODY_TARGET_VERTS
    else:
        center = 0.5 * (pos.min(axis=0) + pos.max(axis=0))
        p = (pos - center) * ARMS_SCALE
        target = ARMS_TARGET_VERTS

    p, nrm, uv, tri = decimate(p, nrm, uv, idx, target)
    print(f"   после упрощения: вершин {len(p)}, треугольников {len(tri) // 3}")

    joints = body_joints(s) if kind == "body" else arms_joints(p)
    top, tw = skin_weights(p, joints)
    w8 = quantize_weights(tw)

    write_glb(dst, gltf, bin_data, p, nrm, uv, tri, top, w8, joints,
              "Body" if kind == "body" else "PlayerArms")
    print(f"   записано: {dst}  ({os.path.getsize(dst) // (1024 * 1024)} МБ), костей {len(joints)}")


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    ap = argparse.ArgumentParser(description="Риггинг моделей персонажей FIVE FLAGS")
    ap.add_argument("--src", default=os.path.join(root, "assets", "characters"))
    ap.add_argument("--out", default=os.path.join(root, "assets", "characters", "rigged"))
    args = ap.parse_args()

    jobs = [("white_soldier", "body"), ("yellow_soldier", "body"), ("player_arms", "arms")]
    for name, kind in jobs:
        src = os.path.join(args.src, name + ".glb")
        if not os.path.exists(src):
            print(f"!! нет файла {src} -- пропускаю")
            continue
        rig_file(src, os.path.join(args.out, name + ".glb"), kind)
    print("готово")


if __name__ == "__main__":
    main()
