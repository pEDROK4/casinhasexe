#!/usr/bin/env python3
"""Gera os modelos de models/ (móveis que não são mais caixas).

    python3 tools/make_models.py PASTA_DOS_KITS [item ...]
PASTA_DOS_KITS tem os kits do Kenney (https://kenney.nl, licença CC0), como o kenney_furniture-kit.

Cada models/ITEM.json tem o nome do item no catálogo e troca as caixas dele (ver Models.mesh_parts):
  parts: [{"c": cor, "kind": "", "lamp" (a parte que é a luz), "glow" (acende junto) ou "water", "v": vértices, "n": normais,
           "size": bytes de cada um descomprimido}]
Três vértices por triângulo, float32 comprimido (gzip) em base64, em tiles: origem no centro da base, frente em +z.
A cor é "#rrggbb" (fixa; "#rrggbbaa" vira vidro), "main" (a da variação) ou "accent#rrggbb" (a de
detalhe da variação, com a que vale quando ela não tem), com um tom opcional: "main:-0.2" escurece
e "main:0.2" clareia. Partes da mesma cor e tipo viram uma só.
"""
import base64
import gzip
import json
import os
import struct
import sys

import numpy as np
from PIL import Image

KITS = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models")


# ---------- modelos do Kenney ----------

def glb(path):
    """{material: (vértices, normais, cor)}, já na posição final, 3 vértices por triângulo. Nos kits
    com paleta em imagem, cada quadro dela ("c0r2" = coluna 0, linha 2) conta como um material."""
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j, data = json.loads(b[20:20 + n]), b[28 + n:]
    size = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    kind = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}

    def read(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        t, k = np.dtype(kind[a["componentType"]]), size[a["type"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", t.itemsize * k)
        raw = np.ndarray((a["count"], k), t, data, off, (step, t.itemsize))
        return raw.copy()

    out = {}
    pal = None
    if j.get("images"):
        pal = np.asarray(Image.open(os.path.join(os.path.dirname(path), j["images"][0]["uri"])).convert("RGB"))

    def walk(i, m):
        node = j["nodes"][i]
        if "matrix" in node:
            m = m @ np.array(node["matrix"], float).reshape(4, 4).T
        else:
            x, y, z, w = node.get("rotation", (0, 0, 0, 1))
            r = np.eye(4)
            r[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                         [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
            r[:3, :3] *= np.array(node.get("scale", (1, 1, 1)))
            r[:3, 3] = node.get("translation", (0, 0, 0))
            m = m @ r
        if "mesh" in node:
            for p in j["meshes"][node["mesh"]]["primitives"]:
                idx = read(p["indices"])[:, 0]
                v = read(p["attributes"]["POSITION"])[idx] @ m[:3, :3].T + m[:3, 3]
                nn = read(p["attributes"]["NORMAL"])[idx] @ np.linalg.inv(m[:3, :3])
                if pal is None:
                    out.setdefault(j["materials"][p["material"]]["name"], []).append((v, nn, np.zeros_like(v)))
                    continue
                uv = read(p["attributes"]["TEXCOORD_0"])[idx].reshape(-1, 3, 2).mean(1)
                x, y = (np.clip(uv[:, k] % 1 * 512, 0, 511).astype(int) for k in (0, 1))
                for cell in sorted(set(zip(x // 64, y // 128))):
                    t = np.repeat((x // 64 == cell[0]) & (y // 128 == cell[1]), 3)
                    rgb = np.repeat(pal[y, x].astype(float), 3, 0)
                    out.setdefault("c%dr%d" % cell, []).append((v[t], nn[t], rgb[t]))
        for c in node.get("children", []):
            walk(c, m)

    for i in j["scenes"][j.get("scene", 0)]["nodes"]:
        walk(i, np.eye(4))
    return {k: tuple(np.concatenate(a) for a in zip(*v)) for k, v in out.items()}


def obj(path):
    """Modelo OBJ (Quaternius): {material: (vértices, normais, cor)}, como glb(). A cor vem do Kd do
    .mtl, que o Blender grava linear: volta para sRGB."""
    kd, mat = {}, None
    for line in open(path[:-4] + ".mtl"):
        w = line.split()
        if w and w[0] == "newmtl":
            mat = w[1]
        elif w and w[0] == "Kd":
            lin = np.array([float(x) for x in w[1:4]])
            kd[mat] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055) * 255
    vs, ns, out, mat = [], [], {}, None
    for line in open(path):
        w = line.split()
        if not w:
            continue
        if w[0] == "v":
            vs.append([float(x) for x in w[1:4]])
        elif w[0] == "vn":
            ns.append([float(x) for x in w[1:4]])
        elif w[0] == "usemtl":
            mat = w[1]
        elif w[0] == "f":
            idx = [x.split("/") for x in w[1:]]
            pv = [np.array(vs[int(i[0]) - 1]) for i in idx]
            face = np.cross(pv[1] - pv[0], pv[2] - pv[0])
            face = face / (np.linalg.norm(face) + 1e-12)
            pn = [np.array(ns[int(i[2]) - 1]) if len(i) > 2 and i[2] else face for i in idx]
            lst = out.setdefault(mat, ([], []))
            for k in range(1, len(pv) - 1):  # leque
                lst[0].extend([pv[0], pv[k], pv[k + 1]])
                lst[1].extend([pn[0], pn[k], pn[k + 1]])
    res = {}
    for m, (v, n) in out.items():
        v, n = np.array(v), np.array(n)
        res[m] = (v, n, np.tile(kd.get(m, np.array([200.0, 200, 200])), (len(v), 1)))
    return res


GLASS = "#bfe0ee66"
COLORS = {  # materiais do furniture-kit
    "wood": "main", "woodDark": "main:-0.25", "carpet": "main", "carpetBlue": "main", "carpetDarker": "main:-0.2",
    "metal": "#d5dbe0", "metalLight": "#eef1f3", "metalMedium": "#98a3ad", "metalDark": "#4b525b",
    "carpetWhite": "#f6f3ec", "_defaultMat": "#f1eee6", "glass": GLASS, "plant": "#5aa87c", "lamp": "main", "fur": "#9a6b45"}
_glbs = {}
QUAT = "quaternius"  # Ultimate House Interior Pack (https://quaternius.com, CC0), em OBJ


def kit(name, size, at=(0, 0, 0), colors={}, turn=0, pack="furniture-kit", keep=None, top=None, lamp=None, mirror=False):
    """Modelo do kit, com a base centrada em `at`. size = (largura, altura, profundidade) final.
    O que sobra de largura e profundidade estica só o meio (pés e braços não engordam).
    keep = escala dos detalhes em x e z; se não vier, é a mesma da altura ("fit" = estica tudo por igual).
    top = altura em que o tampo tem de ficar (no lugar da altura total). lamp = material que acende.
    mirror = espelha direita e esquerda."""
    if pack == QUAT:
        top_dir = [d for d in os.listdir(KITS) if d.startswith("Ultimate House Interior")][0]
        inner = [d for d in os.listdir(f"{KITS}/{top_dir}") if os.path.isdir(f"{KITS}/{top_dir}/{d}")][0]
        path = f"{KITS}/{top_dir}/{inner}/OBJ/{name}.obj"
        model = _glbs.get(path) or obj(path)
    else:
        folder = "GLTF format" if pack == "furniture-kit" else "GLB format"
        path = f"{KITS}/{[d for d in os.listdir(KITS) if d.startswith('kenney_' + pack)][0]}/Models/{folder}/{name}.glb"
        model = _glbs.setdefault(path, None) or glb(path)
    _glbs[path] = model
    allv = np.concatenate([m[0] for m in model.values()])
    lo, hi = allv.min(0), allv.max(0)
    mid = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])
    if top:  # o tampo é a face virada para cima mais alta entre as grandes
        levels = {}
        for m in model.values():
            v, n = m[0].reshape(-1, 3, 3), m[1].reshape(-1, 3, 3)
            for t in v[(n[:, 0, 1] > 0.9)]:
                y = round(float(t[:, 1].mean()), 2)
                levels[y] = levels.get(y, 0) + np.linalg.norm(np.cross(t[1] - t[0], t[2] - t[0])) / 2
        area = (hi[0] - lo[0]) * (hi[2] - lo[2])
        surf = max(y for y, a in levels.items() if a > area * 0.2) - lo[1]
        size = (size[0], (hi[1] - lo[1]) * top / surf, size[2])
    if turn % 180:
        size = (size[2], size[1], size[0])
    full = np.array(size) / (hi - lo)
    s = full.copy() if keep == "fit" else np.array([keep or full[1], full[1], keep or full[1]])
    extra = np.array(size) - (hi - lo) * s
    for a in (0, 2):
        if extra[a] < 0:  # encolher pelo meio viraria o modelo do avesso
            s[a], extra[a] = full[a], 0
    extra[1] = 0
    t = np.radians(turn)
    rot = np.array([[np.cos(t), 0, np.sin(t)], [0, 1, 0], [-np.sin(t), 0, np.cos(t)]])
    out = []
    for m, (v, n, rgb) in model.items():
        c = colors.get(m) or (COLORS[m] if pack == "furniture-kit" else "#%02x%02x%02x" % tuple(rgb.mean(0).round().astype(int)))
        if c == "#000000":  # quadro vazio da paleta = vidro
            c = GLASS
        v = (v - mid) * s
        v += np.where(np.abs(v) > 1e-3, np.sign(v), 0) * extra / 2
        n = n / s
        if mirror:
            v, n = ((a * (-1, 1, 1)).reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) for a in (v, n))
        out.append((c, v @ rot.T + np.array(at), n @ rot.T, "lamp" if m == lamp else ""))
    return out


# ---------- peças feitas aqui, no mesmo estilo ----------

def rbox(color, at, size, r=0.03, taper=0.0):
    """Caixa de cantos arredondados. at = centro da base; taper = quanto afina em cima (0 a 1)."""
    half = np.array(size, float) / 2
    r = min(r, *(half * 0.999))
    a = np.radians([0, 90])  # um chanfro só: as normais suaves fazem parecer redondo
    # direção do canto em cada passo, do lado negativo para o positivo
    steps = [(-1, np.sin(t)) for t in a[::-1]] + [(1, np.sin(t)) for t in a]
    tris = []
    for ax in range(3):
        u, w = (ax + 1) % 3, (ax + 2) % 3
        for side in (-1, 1):
            def point(i, k):
                (su, pu), (sw, pw) = steps[i], steps[k]
                d = np.zeros(3)
                d[u], d[w] = su * np.tan(np.arcsin(pu) / 2 if pu < 1 else np.pi / 4), sw * np.tan(np.arcsin(pw) / 2 if pw < 1 else np.pi / 4)
                d[ax] = side
                d /= np.linalg.norm(d)
                c = np.zeros(3)
                c[u], c[w], c[ax] = su * (half[u] - r), sw * (half[w] - r), side * (half[ax] - r)
                return c + d * r, d
            for i in range(len(steps) - 1):
                for k in range(len(steps) - 1):
                    q = [point(i, k), point(i + 1, k), point(i + 1, k + 1), point(i, k + 1)]
                    if side < 0:
                        q.reverse()
                    tris += [q[0], q[1], q[2], q[0], q[2], q[3]]
    v, n = np.array([t[0] for t in tris]), np.array([t[1] for t in tris])
    k = 1 - taper * (v[:, 1:2] / half[1] + 1) / 2
    v = np.concatenate([v[:, :1] * k, v[:, 1:2] + half[1], v[:, 2:] * k], 1)
    return [(color, v + np.array(at), n)]


def lathe(color, at, profile, sides=10, axis="y"):
    """Peça torneada: profile = [(raio, altura), ...] de baixo para cima. axis "x" ou "z" = deitada."""
    tris = []
    ang = np.arange(sides + 1) / sides * 2 * np.pi
    for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
        slope = np.array([y1 - y0, r0 - r1])
        slope = slope / (np.linalg.norm(slope) + 1e-9)
        for a, b in zip(ang, ang[1:]):
            def p(r, y, t):
                return (np.array([r * np.sin(t), y, r * np.cos(t)]), np.array([slope[0] * np.sin(t), slope[1], slope[0] * np.cos(t)]))
            q = [p(r0, y0, a), p(r0, y0, b), p(r1, y1, b), p(r1, y1, a)]
            tris += [q[0], q[1], q[2], q[0], q[2], q[3]]
    v, n = np.array([t[0] for t in tris]), np.array([t[1] for t in tris])
    if axis == "x":
        v, n = v[:, [1, 2, 0]], n[:, [1, 2, 0]]
    if axis == "z":
        v, n = v[:, [2, 0, 1]], n[:, [2, 0, 1]]
    return [(color, v + np.array(at), n)]


def ball(color, at, r, sides=8, squash=1.0):
    """Bolinha; at = centro."""
    a = np.radians([-90, -45, 0, 45, 90])
    return lathe(color, at, [(r * np.cos(t), r * np.sin(t) * squash) for t in a], sides)


def blob(color, at, size, yaw=0.0, pitch=0.0, sides=7):
    """Bolota de size (x, y, z), girada; folhas e frutas compridas são isto bem esticado. at = centro."""
    c, v, n = ball(color, (0, 0, 0), 0.5, sides)[0]
    y, q = np.radians(yaw), np.radians(pitch)
    rot = np.array([[np.cos(y), 0, np.sin(y)], [0, 1, 0], [-np.sin(y), 0, np.cos(y)]]) @ np.array([[1, 0, 0], [0, np.cos(q), -np.sin(q)], [0, np.sin(q), np.cos(q)]])
    return [(c, (v * size) @ rot.T + np.array(at), (n / np.array(size)) @ rot.T)]


def leaves(color, at, n, length, width, pitch, turn=0.0, thick=0.03):
    """Folhas compridas em volta de um ponto, subindo `pitch` graus (negativo = caídas)."""
    p = []
    for k in range(n):
        a, q = turn + k * 360 / n, np.radians(pitch)
        d = np.array([np.sin(np.radians(a)) * np.cos(q), np.sin(q), np.cos(np.radians(a)) * np.cos(q)])
        p += blob(color, np.array(at) + d * length / 2, (width, thick, length), a, -pitch, 6)
    return p


def tag(pieces, kind="", group=""):
    """kind = tipo da parte; group = separa partes de mesma cor (ex.: o que fica no teto e o que desce no fio)."""
    return [(p[0], p[1], p[2], kind or (p[3] if len(p) > 3 else ""), group) for p in pieces]


def save(name, *groups):
    parts = {}
    for g in groups:
        for p in g:
            v, n = p[1], p[2] / np.linalg.norm(p[2], axis=1, keepdims=True).clip(1e-9)
            area = np.linalg.norm(np.cross(v[1::3] - v[::3], v[2::3] - v[::3]), axis=1) > 1e-9
            ok = np.repeat(area, 3)
            parts.setdefault((p[0],) + (tuple(p[3:5]) + ("", ""))[:2], []).append((v[ok], n[ok]))
    out, tris = [], 0
    for (color, kind, _), l in parts.items():
        v, n = (np.concatenate(a).reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3) for a in zip(*l))  # a Godot vê a frente no sentido horário
        tris += len(v) // 3
        out.append({"c": color, "kind": kind, "size": v.size * 4, **{k: base64.b64encode(gzip.compress(a.astype("<f4").tobytes(), 9, mtime=0)).decode() for k, a in (("v", v.round(4)), ("n", n.round(3)))}})
    with open(f"{OUT}/{name}.json", "w") as f:
        json.dump({"parts": out}, f, indent=1)
    allv = np.concatenate([p[1] for g in groups for p in g])
    print(name, tris, "triângulos", np.round(allv.min(0), 2), np.round(allv.max(0), 2))


# ---------- itens ----------

LEG = "#b9804c"
WOOD = "#b98350"
DARK = "#33353c"
STEEL = "#cfd6dc"
WHITE = "#f4f2ec"
POT = "#d08455"
GREEN = "#5aa87c"
BOOKS = {"carpetDarker": "#c9564a", "carpetWhite": "#efe8da", "plant": GREEN, "metal": "#5b86bd"}
CLAY = {"wood": POT, "woodDark": "#5a3d2b"}
FOOD, XMAS, ARCADE, FOREST, PARK, SKATE, DUNGEON, PEOPLE = "food-kit", "holiday-kit", "mini-arcade", "mini-forest", "coaster-kit", "mini-skate", "mini-dungeon", "mini-characters"
STONE = "accent#8a9099"  # tampo das bancadas
ALL = {}


def item(f):
    """O nome da função é o id do item; ela devolve as peças."""
    ALL[f.__name__] = f
    return f


def simple(name, *args, **kw):
    ALL[name] = lambda: kit(*args, **kw)


def wall(d):
    """Posição de um item de parede de profundidade d: encostado na parede."""
    return (0, 0, -0.12 + d / 2)


def books(x, y, z, w=0.36, h=0.28):
    return kit("books", (w, h, 0.26), (x, y, z), BOOKS)


def plant(x, y, z, n=1, pot=POT, h=0.32):
    return kit(f"plantSmall{n}", (h * 0.68, h, h * 0.68), (x, y, z), {"wood": pot})


# sala
simple("sofa", "loungeSofa", (1.98, 0.86, 0.88), colors={"wood": LEG})
simple("sofa3", "loungeSofa", (2.96, 0.86, 0.88), colors={"wood": LEG})
simple("sofa_l", "loungeSofaLong", (2.96, 0.86, 1.86), colors={"wood": LEG}, keep="fit")
simple("poltrona", "loungeChair", (0.94, 0.86, 0.86), colors={"wood": LEG})
simple("poltrona_moderna", "loungeDesignChair", (0.96, 0.76, 0.84), colors={"metal": DARK})
simple("poltrona_reclinavel", "loungeChairRelax", (0.92, 1.0, 0.98), colors={"wood": LEG, "metal": DARK})
simple("puff", "loungeSofaOttoman", (0.64, 0.41, 0.64), colors={"wood": LEG})
simple("mesa", "table", (1.96, 0, 1.96), top=0.76)
simple("mesa_jantar", "table", (3.9, 0, 1.4), top=0.76)
simple("mesa_centro", "tableCoffee", (1.8, 0, 0.8), top=0.41)
simple("mesa_lateral", "tableCoffeeSquare", (0.46, 0, 0.46), top=0.52, keep=1.3)
simple("aparador", "sideTableDrawers", (1.9, 0, 0.46), top=0.775)
simple("cadeira", "chairCushion", (0.54, 0.96, 0.54), colors={"carpet": "main:0.35"}, keep=2.4)
simple("rack", "cabinetTelevisionDoors", (2.0, 0, 0.66), top=0.64)
simple("luminaria", "lampRoundFloor", (0.4, 1.47, 0.46), colors={"metal": DARK}, keep=2.7, lamp="lamp")
simple("abajur", "lampRoundTable", (0.32, 0.53, 0.36), colors={"metal": "#e2d3b8"}, keep=2.1, lamp="lamp")
simple("tapete", "rugRounded", (2.9, 0.025, 1.9), (0, 0.045, 0), {"carpetDarker": "main:0.3"}, keep=1.85)
simple("tapete_redondo", "rugRound", (1.9, 0.025, 1.9), (0, 0.045, 0), {"carpetDarker": "main:0.3"}, keep=2.06)
simple("planta", "pottedPlant", (0.52, 1.06, 0.6), colors=CLAY | {"plant": "main"})
simple("som_torre", "speaker", (0.36, 1.1, 0.36), keep="fit", colors={"metalMedium": "#5b6470"})
simple("cabideiro", "coatRackStanding", (0.46, 1.47, 0.46))
simple("tv_mesa", "televisionModern", (0.94, 0.64, 0.2), colors={"metalDark": "main", "metal": "#4a7f9c"})
simple("vaso_pequeno", "plantSmall1", (0.28, 0.41, 0.28), colors=CLAY | {"plant": "main"})


@item
def tv():
    return kit("cabinetTelevision", (0.96, 0, 0.5), colors={"wood": "#a8794a"}, top=0.47) + \
        kit("televisionModern", (0.9, 0.6, 0.16), (0, 0.47, -0.02), {"metalDark": "main", "metal": "#4a7f9c"})


@item
def livros():
    return kit("books", (0.2, 0.19, 0.2), (-0.11, 0, 0), BOOKS) + kit("books", (0.2, 0.17, 0.2), (0.1, 0, 0), BOOKS | {"carpetDarker": "#d9a441", "plant": "#7d6bb0"})


@item
def estante():
    back = -0.47 + 0.28
    low, mid, high = 0.131, 0.581, 1.03  # tampo de cada prateleira
    p = kit("bookcaseClosedWide", (1.96, 1.48, 0.56), (0, 0, back), keep=1.9)
    for x, y in ((-0.7, low), (-0.32, low), (0.66, mid), (0.28, mid), (-0.66, high), (0.1, high)):
        p += books(x, y, back + 0.06)
    p += plant(-0.55, mid, back + 0.05) + plant(0.62, high, back + 0.05, 3, "#e9dfcc")
    return p + rbox("#d9b27c", (0.45, low, back + 0.05), (0.62, 0.24, 0.34), 0.04)  # cesto


def flat_tv(w, h):
    return rbox("main", (0, 0, -0.085), (w, h, 0.07), 0.02) + rbox("#4a7f9c", (0, 0.035, -0.05), (w - 0.07, h - 0.07, 0.016), 0.005)


ALL["tv_parede"] = lambda: flat_tv(1.46, 0.6)
ALL["tv_parede_grande"] = lambda: flat_tv(2.4, 0.84)


@item
def quadro():
    p = rbox(WOOD, (0, 0, -0.095), (0.8, 0.5, 0.05), 0.02) + rbox("main", (0, 0.05, -0.068), (0.7, 0.4, 0.012), 0.004)
    p += rbox("#f7d774", (0.18, 0.3, -0.06), (0.09, 0.09, 0.008), 0.004)
    return p + rbox("#5f9a63", (0, 0.05, -0.06), (0.7, 0.12, 0.008), 0.004) + rbox("#7db779", (-0.17, 0.12, -0.058), (0.36, 0.09, 0.008), 0.004)


@item
def prateleira():
    p = rbox("main", (0, 0, 0), (0.94, 0.05, 0.24), 0.015)
    return p + books(-0.28, 0.05, 0.0, 0.3, 0.24) + books(0.0, 0.05, 0.0, 0.24, 0.2) + plant(0.32, 0.05, 0.0, 2, h=0.3)


@item
def relogio():
    p = lathe("main", (0, 0.13, -0.12), [(0, 0), (0.15, 0), (0.15, 0.035), (0.13, 0.05), (0, 0.05)], 16, "z")
    p += lathe(WHITE, (0, 0.13, -0.0695), [(0.125, 0), (0, 0.006)], 16, "z")
    return p + rbox(DARK, (0, 0.13, -0.063), (0.012, 0.09, 0.006), 0.002) + rbox(DARK, (0.03, 0.124, -0.063), (0.07, 0.012, 0.006), 0.002)


@item
def som():
    p = []
    for x in (-0.36, 0.36):
        p += kit("speakerSmall", (0.26, 0.6, 0.3), (x, 0, 0), {"metalMedium": "#6a7380"}, keep="fit")
    p += rbox("main:0.12", (0, 0, 0), (0.42, 0.2, 0.32), 0.03) + rbox("main:0.2", (0, 0.21, 0), (0.42, 0.16, 0.32), 0.03)
    p += rbox("#7fd0e8", (-0.06, 0.26, 0.155), (0.2, 0.06, 0.012), 0.004)
    for x in (0.11, 0.16):
        p += lathe(STEEL, (x, 0.29, 0.155), [(0, 0), (0.02, 0), (0.02, 0.02), (0, 0.02)], 8, "z")
    return p + rbox("#5b6470", (0, 0.05, 0.155), (0.34, 0.08, 0.01), 0.004)


@item
def arandela():
    p = rbox("#c9a35a", (0, 0, -0.105), (0.12, 0.2, 0.03), 0.01) + rbox("#c9a35a", (0, 0.03, -0.06), (0.03, 0.03, 0.1), 0.01)
    return p + lathe("#c9a35a", (0, 0.02, 0), [(0, 0), (0.04, 0), (0.03, 0.04)], 10) + tag(lathe("main", (0, 0.05, 0), [(0.06, 0), (0.1, 0.16), (0.085, 0.16), (0, 0.06)], 12), "lamp")


@item
def lareira():
    """Feita aqui: boca funda com lenha e fogo, moldura e consolo de madeira."""
    soot, wood = "#3a3230", "#a0683c"
    p = []
    for x in (-0.72, 0.72):
        p += rbox("main", (x, 0.06, -0.12), (0.52, 0.86, 0.66), 0.05)
        p += rbox("main:0.18", (x * 0.72, 0.06, 0.2), (0.16, 0.62, 0.1), 0.03)   # moldura
    p += rbox("main", (0, 0.62, -0.12), (1.2, 0.3, 0.66), 0.05)
    p += rbox("main:0.18", (0, 0.6, 0.2), (1.22, 0.14, 0.11), 0.03)
    p += rbox(soot, (0, 0.06, -0.38), (1.1, 0.62, 0.08), 0.01)                  # fundo
    p += rbox(soot, (0, 0.05, -0.1), (1.0, 0.03, 0.56), 0.01)
    p += rbox("main:-0.22", (0, 0, -0.02), (1.96, 0.08, 0.94), 0.03)             # soleira
    p += rbox(wood, (0, 0.92, -0.07), (2.0, 0.1, 0.82), 0.04)                     # consolo
    p += rbox("main", (0, 1.0, -0.24), (1.24, 0.5, 0.42), 0.05)                   # chaminé
    p += rbox("main:0.18", (0, 1.46, -0.22), (1.36, 0.1, 0.5), 0.04)
    for y, z, l in ((0.1, 0.06, 0.62), (0.1, -0.1, 0.56), (0.2, -0.02, 0.5)):   # lenha
        p += lathe("#7a4d2e", (-l / 2, y + 0.04, z), [(0, 0), (0.06, 0), (0.06, l), (0, l)], 8, "x")
    for x, h, r in ((-0.84, 0.16, 0.03), (-0.74, 0.1, 0.03)):                    # velas
        p += lathe("#f6efe0", (x, 1.01, 0.1), [(r, 0), (r, h), (0, h)], 8)
    fire = []
    for x, h, r in ((0, 0.4, 0.13), (-0.17, 0.28, 0.09), (0.17, 0.3, 0.1)):
        fire += lathe("#ff9a3a", (x, 0.2, -0.02), [(0, 0), (r, h * 0.28), (r * 0.62, h * 0.62), (0, h)], 8)
    return p + tag(fire, "lamp") + plant(0.8, 1.01, 0.02, 2, h=0.26)


simple("escada_larga", "stairs", (1.9, 1.6, 3.0), turn=90)
simple("escada_moderna", "stairsOpenSingle", (0.9, 1.6, 3.0), turn=90, colors={"metal": DARK})

# quarto
BED = {"wood": "accent#b98350", "metal": "#d5dbe0"}
simple("cama", "bedSingle", (1.0, 0.74, 2.0), colors=BED, keep=1.75)
simple("cama_casal", "bedDouble", (2.0, 0.78, 2.0), colors=BED, keep=1.78)
simple("beliche", "bedBunk", (1.0, 1.5, 2.0), colors=BED, keep=1.75)
simple("criado", "cabinetBedDrawer", (0.64, 0, 0.6), top=0.5)
simple("escrivaninha", "desk", (1.96, 0, 0.88), top=0.75)
simple("notebook", "laptop", (0.42, 0.28, 0.38), colors={"metalDark": "main", "metal": "#8fd0e8"})


@item
def guarda_roupa():
    return kit("bookcaseClosedDoors", (1.0, 1.53, 0.84), (-0.5, 0, 0), keep=1.8) + kit("bookcaseClosedDoors", (1.0, 1.53, 0.84), (0.5, 0, 0), keep=1.8)


@item
def comoda():
    p = rbox("main", (0, 0.06, 0), (1.94, 0.74, 0.72), 0.03) + rbox("main:0.08", (0, 0.785, 0), (2.0, 0.06, 0.78), 0.025)
    for x in (-0.48, 0.48):
        for y in (0.1, 0.33, 0.56):
            p += rbox("main:0.12", (x, y, 0.365), (0.88, 0.2, 0.03), 0.012) + ball("#e8d9b4", (x, y + 0.1, 0.39), 0.025)
    for x in (-0.86, 0.86):
        for z in (-0.28, 0.28):
            p += rbox("main:-0.25", (x, 0, z), (0.1, 0.08, 0.1), 0.015)
    return p


@item
def cama_dossel():
    p = kit("bedDouble", (1.96, 0.78, 1.96), colors=BED, keep=1.75)
    wood = BED["wood"]
    for x in (-0.97, 0.97):
        for z in (-0.95, 0.95):
            p += rbox(wood, (x, 0, z), (0.09, 1.52, 0.09), 0.02) + ball(wood, (x, 1.54, z), 0.05)
    for s in (-1, 1):
        p += rbox(wood, (s * 0.97, 1.42, 0), (0.06, 0.07, 1.9), 0.02) + rbox(wood, (0, 1.42, s * 0.95), (1.94, 0.07, 0.06), 0.02)
    for x in (-0.93, 0.93):  # cortinas presas na cabeceira
        p += rbox("main:0.45", (x, 0.1, -0.8), (0.1, 1.36, 0.26), 0.045)
    return p + rbox("main:0.45", (0, 1.49, 0), (1.9, 0.03, 1.86), 0.012)


@item
def cama_redonda():
    p = lathe("main:-0.25", (0, 0.03, 0), [(0.9, 0), (0.95, 0.05), (0.95, 0.2), (0.9, 0.24)], 28)
    p += lathe(WHITE, (0, 0.22, 0), [(0.88, 0), (0.92, 0.05), (0.92, 0.14), (0.86, 0.19), (0, 0.19)], 28)
    p += lathe("main", (0, 0.24, 0), [(0.94, 0.0), (0.945, 0.13), (0.88, 0.19), (0.45, 0.2), (0, 0.2)], 28)
    for x in (-0.3, 0.3):
        p += rbox(WHITE, (x, 0.42, -0.55), (0.5, 0.15, 0.3), 0.06)
    return p


@item
def berco():
    p = rbox("main", (0, 0.3, 0), (0.82, 0.16, 0.56), 0.05) + rbox(WHITE, (-0.26, 0.44, 0), (0.22, 0.08, 0.38), 0.035)
    for x in (-0.43, 0.43):
        for z in (-0.3, 0.3):
            p += rbox("#f1e6d2", (x, 0, z), (0.06, 0.86, 0.06), 0.02)
        p += rbox("#f1e6d2", (x, 0.28, 0), (0.04, 0.52, 0.56), 0.015)
    for z in (-0.3, 0.3):
        for y in (0.24, 0.78):
            p += rbox("#f1e6d2", (0, y, z), (0.82, 0.05, 0.045), 0.015)
        for k in range(7):
            p += rbox("#f1e6d2", (-0.33 + k * 0.11, 0.27, z), (0.03, 0.53, 0.03), 0.008)
    return p


@item
def penteadeira():
    p = kit("sideTableDrawers", (1.8, 0, 0.6), top=0.76)
    p += rbox("main", (0, 0.76, -0.25), (0.9, 0.78, 0.06), 0.03) + rbox("#cfe6f0", (0, 0.82, -0.216), (0.78, 0.66, 0.012), 0.005)
    p += lathe("#e79ab0", (-0.6, 0.76, 0), [(0.05, 0), (0.05, 0.09), (0.02, 0.11), (0.02, 0.15), (0, 0.15)], 8)
    return p + lathe("#f2d88a", (-0.45, 0.76, 0.05), [(0.04, 0), (0.04, 0.06), (0, 0.07)], 8)


@item
def computador():
    p = kit("computerScreen", (0.56, 0.4, 0.15), (0, 0, -0.14), {"metalDark": "main", "metal": "#4a7f9c"})
    return p + kit("computerKeyboard", (0.42, 0.03, 0.15), (-0.04, 0, 0.06), {"metalDark": "main"}) + kit("computerMouse", (0.07, 0.03, 0.1), (0.26, 0, 0.07), {"metalDark": "main"})


@item
def caixa_brinquedos():
    p = rbox("main", (0, 0.02, 0), (0.68, 0.32, 0.42), 0.04) + rbox("main:0.25", (0, 0.3, 0), (0.7, 0.05, 0.44), 0.02)
    p += ball("#e8604c", (-0.18, 0.4, 0.04), 0.12) + ball("#f3c44a", (0.2, 0.38, -0.06), 0.09)
    p += rbox("#8bc48a", (0.03, 0.33, 0.07), (0.15, 0.15, 0.15), 0.02)
    return p + kit("nutcracker", (0.16, 0.3, 0.14), (0.02, 0.34, -0.1), pack=XMAS)


# banheiro
simple("vaso", "toilet", (0.56, 0.88, 0.84), keep=1.75)
simple("pia_banheiro", "bathroomSink", (0.64, 0.96, 0.5), (0, 0, -0.1), keep=1.75)
simple("box", "shower", (0.98, 1.51, 0.98), colors={"metal": "#b6c0c8"})
simple("lavadora", "washer", (0.88, 0.9, 0.86), colors={"metalLight": "main", "glass": "#7fb0c8"}, keep="fit")
simple("espelho", "bathroomMirror", (0.46, 0.7, 0.2), wall(0.2), {"wood": WOOD, "glass": "#cfe6f0"})
simple("armario_espelho", "bathroomCabinet", (0.72, 0.7, 0.18), wall(0.18), {"wood": "main", "metal": "#cfe6f0"})
simple("lixeira", "trashcan", (0.23, 0.36, 0.24), colors={"metal": "main", "metalDark": "main:-0.3"})
simple("tapete_banheiro", "rugDoormat", (0.92, 0.025, 0.46), (0, 0.045, 0))


@item
def banheira():
    p = kit("bathtub", (1.98, 0.6, 0.9), keep=1.5)
    return p + tag(rbox("main", (0.0, 0.41, 0), (1.52, 0.02, 0.6), 0.008), "water")


@item
def gabinete_banheiro():
    p = []
    for x in (-0.5, 0.5):
        p += kit("bathroomCabinetDrawer", (1.0, 1.0, 0.6), (x, 0, -0.2), keep=1.7, top=0.84)
    return p


@item
def espelho_grande():
    return rbox(WOOD, (0, 0, -0.1), (0.9, 1.4, 0.04), 0.018) + rbox("#cfe6f0", (0, 0.05, -0.08), (0.8, 1.3, 0.012), 0.005)


@item
def cesto_roupa():
    p = lathe("main", (0, 0, 0), [(0.16, 0), (0.2, 0.06), (0.21, 0.46), (0.19, 0.48)], 12) + lathe("main:-0.2", (0, 0.4, 0), [(0.215, 0), (0.215, 0.05)], 12)
    return p + lathe(WHITE, (0, 0.44, 0), [(0.19, 0), (0.17, 0.08), (0.08, 0.13), (0, 0.12)], 8) + rbox("#e79ab0", (0.08, 0.48, 0.06), (0.16, 0.08, 0.14), 0.03)


@item
def toalheiro():
    p = []
    for x in (-0.33, 0.33):
        p += rbox(STEEL, (x, 0.42, -0.08), (0.04, 0.05, 0.1), 0.015)
    p += lathe(STEEL, (-0.33, 0.445, -0.045), [(0.014, 0), (0.014, 0.66)], 6, "x")
    return p + rbox("main", (-0.1, 0.08, -0.045), (0.34, 0.38, 0.05), 0.02) + rbox("main:0.4", (-0.1, 0.16, -0.045), (0.345, 0.05, 0.054), 0.01) + rbox("main:0.4", (0.2, 0.2, -0.045), (0.2, 0.26, 0.045), 0.02)


# cozinha
KIT = {"metal": STONE, "woodDark": "main:-0.25"}
APPL = {"metalLight": "main", "metal": "#b9c2ca"}
simple("geladeira", "kitchenFridge", (0.92, 1.5, 0.88), colors=APPL | {"glass": "#9fc4d4"}, keep=1.7)
simple("balcao", "kitchenCabinet", (1.0, 0, 0.96), colors=KIT, top=0.845)
simple("armario", "bookcaseClosedDoors", (1.0, 1.52, 0.74), (0, 0, -0.12), keep=1.8)
ALL["armario_parede"] = lambda: kit("kitchenCabinetUpper", (0.49, 0.56, 0.46), (-0.245, 0, -0.02), mirror=True) + kit("kitchenCabinetUpper", (0.49, 0.56, 0.46), (0.245, 0, -0.02))
simple("micro_ondas", "kitchenMicrowave", (0.68, 0.36, 0.44), colors={"carpetWhite": "main", "metalMedium": "main:-0.12", "glass": "#5d7f8f"})
simple("cafeteira", "kitchenCoffeeMachine", (0.32, 0.38, 0.4), colors={"metalMedium": "main"})
simple("torradeira", "toaster", (0.34, 0.24, 0.18), colors={"metalMedium": "main:-0.25", "metal": "main"})
simple("liquidificador", "kitchenBlender", (0.18, 0.36, 0.16), colors={"metalMedium": "main"})
simple("banqueta", "stoolBar", (0.42, 0.68, 0.38), colors={"wood": WOOD})


@item
def fogao():
    return kit("kitchenStove", (0.96, 0, 0.92), colors={"wood": "main", "metal": "main:0.15", "glass": "#5d7f8f"}, top=0.88)


@item
def pia():
    return kit("kitchenSink", (1.0, 0.98, 0.96), (-0.5, 0, 0), KIT, keep=2.0) + kit("kitchenCabinet", (1.0, 0, 0.96), (0.5, 0, 0), KIT, top=0.845)


@item
def ilha():
    p = []
    for x in (-1, 0, 1):
        p += kit("kitchenBar", (1.0, 0.8, 0.9), (x, 0, 0), KIT | {"metal": "main"})
    return p + rbox(STONE, (0, 0.8, 0), (3.0, 0.08, 1.0), 0.03)


@item
def lava_loucas():
    p = rbox("main", (0, 0.06, 0), (0.96, 0.72, 0.86), 0.03) + rbox(DARK, (0, 0, -0.02), (0.88, 0.08, 0.78), 0.01)
    p += rbox("main:0.12", (0, 0.1, 0.42), (0.88, 0.5, 0.05), 0.02) + rbox("#59636d", (0, 0.64, 0.42), (0.88, 0.1, 0.04), 0.015)
    p += rbox(STEEL, (0, 0.55, 0.46), (0.6, 0.03, 0.03), 0.012) + ball("#7fe0a0", (0.36, 0.69, 0.44), 0.012)
    return p + rbox("#8a9099", (0, 0.785, 0), (1.0, 0.06, 0.94), 0.025)


@item
def cooktop():
    p = rbox("main", (0, 0, 0), (0.72, 0.035, 0.48), 0.015)
    for x, z in ((-0.2, -0.11), (0.08, -0.11), (-0.2, 0.11), (0.08, 0.11)):
        p += lathe("#59636d", (x, 0.035, z), [(0.09, 0), (0.09, 0.012), (0.06, 0.014), (0.06, 0.004), (0, 0.004)], 12)
    for z in (-0.12, 0, 0.12):
        p += lathe(STEEL, (0.29, 0.035, z), [(0.025, 0), (0.022, 0.025), (0, 0.025)], 8)
    return p


@item
def fruteira():
    p = kit("bowl", (0.42, 0.14, 0.42), pack=FOOD, colors={"c7r3": "main"})
    for n, x, z, w in (("apple", -0.08, 0.05, 0.14), ("orange", 0.08, 0.06, 0.14), ("pear", 0.0, -0.09, 0.13), ("lemon", 0.1, -0.06, 0.12)):
        p += kit(n, (w, w * 1.1, w), (x, 0.08, z), pack=FOOD)
    return p + kit("banana", (0.26, 0.08, 0.12), (-0.02, 0.18, 0.0), pack=FOOD)


# externa e jardim
def tree(size, fruit=None, r=0.07, name="tree", n=16):
    p = kit(name, size, pack=PARK, colors={"c1r2": "main"})
    crown = max(p, key=lambda q: q[1][:, 1].max())
    leaf = crown[1][crown[1][:, 1] > size[1] * 0.33]  # sem as folhinhas do pé
    lo, hi = leaf.min(0), leaf.max(0)
    if fruit:
        mid, half = (lo + hi) / 2, (hi - lo) / 2
        g = np.random.default_rng(3)
        for k in range(n):
            t, y = k * 2.4, -0.62 + 1.2 * ((k + 0.5) / n)
            d = np.array([np.sqrt(1 - y * y) * np.cos(t), y, np.sqrt(1 - y * y) * np.sin(t)])
            best = max(leaf, key=lambda v: np.dot((v - mid) / half, d))  # encosta na copa
            p += ball(fruit, mid + (best - mid) * 0.97, r * g.uniform(0.85, 1.1), 7)
    return p


ALL["arvore"] = lambda: tree((1.8, 2.8, 1.8))
ALL["laranjeira"] = lambda: tree((1.8, 2.6, 1.8), "#f39a2e", 0.085)
ALL["macieira"] = lambda: tree((1.86, 2.8, 1.86), "#e0483c", 0.08)
ALL["limoeiro"] = lambda: tree((1.64, 2.4, 1.64), "#f2d648", 0.07)
ALL["mangueira"] = lambda: tree((1.86, 3.1, 1.86), "#f0a23c", 0.1)


@item
def mesa_piquenique():
    p = []
    for z in (-0.3, -0.1, 0.1, 0.3):
        p += rbox("main", (0, 0.72, z), (1.94, 0.06, 0.185), 0.02)
    for s in (-1, 1):
        for z in (0.68, 0.86):
            p += rbox("main", (0, 0.4, s * z), (1.94, 0.055, 0.165), 0.02)
        p += rbox("main:-0.22", (s * 0.66, 0.34, 0), (0.08, 0.07, 1.86), 0.02) + rbox("main:-0.22", (s * 0.66, 0.66, 0), (0.08, 0.07, 0.74), 0.02)
        for t in (-1, 1):  # pés abertos
            c, v, n = rbox("main:-0.22", (0, 0, 0), (0.08, 0.76, 0.09), 0.02)[0]
            lean = -t * 0.52
            p += [(c, v + np.outer(v[:, 1], (0, 0, lean)) + (s * 0.6, 0, t * 0.62), n - np.outer(n[:, 2] * lean, (0, 1, 0)))]
    return p



simple("banco_jardim", "bench", (1.8, 0.86, 0.6), pack=XMAS, colors={"c1r2": "main", "c7r3": "#59636d"})
simple("pedras", "rocks-low", (0.86, 0.36, 0.8), pack=FOREST, colors={"c0r3": "main"})
simple("poste", "lantern", (0.42, 2.75, 0.42), pack=XMAS, colors={"c5r3": "#3c414c"}, lamp="c6r2")

# lazer, bar, restaurante
simple("fliperama", "arcade-machine", (0.72, 1.48, 0.76), pack=ARCADE)
simple("caixa_registradora", "cash-register", (0.42, 0.31, 0.36), pack=ARCADE)
simple("banqueta_bar", "stoolBarSquare", (0.4, 0.93, 0.4), colors={"wood": "#7a5236"})
simple("barril_chope", "barrel", (0.46, 0.56, 0.46), pack=DUNGEON)
simple("cadeira_bistro", "chairModernFrameCushion", (0.5, 0.9, 0.5), colors={"metal": DARK}, keep=2.2)
simple("pizza_servida", "pizza", (0.42, 0.05, 0.42), pack=FOOD)


@item
def balcao_bar():
    p = []
    for x in (-1, 0, 1):
        p += kit("kitchenBar", (1.0, 0.9, 0.8), (x, 0, 0), {"metal": "main", "woodDark": "main:-0.25"})
    p += rbox("accent#3b2a1e", (0, 0.89, 0), (3.0, 0.09, 1.0), 0.035)
    return p + lathe("#d4b24a", (-1.42, 0.16, 0.47), [(0.022, 0), (0.022, 2.84)], 8, "x")


def bottles(x0, x1, y, z):
    p = []
    for k, x in enumerate(np.arange(x0, x1, 0.13)):
        p += kit(("wine-red", "wine-white", "bottle-oil", "soda-bottle")[k * 7 % 4], (0.09, 0.3, 0.09), (x, y, z), pack=FOOD)
    return p


@item
def prateleira_bar():
    back = -0.14
    p = kit("bookcaseClosedWide", (2.0, 1.56, 0.6), (0, 0, back), keep=1.9)
    return p + bottles(-0.82, 0.86, 0.138, back + 0.06) + bottles(-0.76, 0.8, 0.612, back + 0.06) + bottles(-0.82, 0.4, 1.086, back + 0.06) + \
        kit("glass-wine", (0.1, 0.22, 0.1), (0.6, 1.086, back + 0.06), pack=FOOD) + kit("glass-wine", (0.1, 0.22, 0.1), (0.76, 1.086, back + 0.06), pack=FOOD)


@item
def mesa_bistro():
    return lathe("main", (0, 0.8, 0), [(0, 0), (0.33, 0), (0.35, 0.02), (0.35, 0.045), (0.33, 0.06), (0, 0.06)], 20) + \
        lathe("#4b525b", (0, 0, 0), [(0.24, 0), (0.22, 0.03), (0.05, 0.06), (0.035, 0.1), (0.035, 0.76), (0.1, 0.8)], 12)


@item
def drinks():
    return kit("cocktail", (0.15, 0.2, 0.12), (-0.13, 0, 0), pack=FOOD) + kit("soda-glass", (0.12, 0.18, 0.12), (0.02, 0, 0), pack=FOOD) + kit("glass-wine", (0.09, 0.19, 0.09), (0.16, 0, 0), pack=FOOD)


@item
def mesa_restaurante():
    return kit("tableCloth", (0.9, 0, 0.9), colors={"wood": WOOD}, top=0.755, keep=1.9)


@item
def mesa_redonda():
    p = lathe("main", (0, 0.1, 0), [(0.88, 0), (0.85, 0.3), (0.85, 0.62), (0.82, 0.66), (0, 0.66)], 24)
    return p + lathe("accent#c0504d", (0, 0.758, 0), [(0.42, 0), (0.4, 0.008), (0, 0.008)], 20) + lathe("#4b525b", (0, 0, 0), [(0.4, 0), (0.36, 0.05), (0.06, 0.12)], 14)


@item
def prato_comida():
    p = kit("plate-dinner", (0.26, 0.08, 0.26), (0, 0, 0), pack=FOOD)
    return p + kit("utensil-fork", (0.03, 0.012, 0.2), (-0.17, 0, 0), pack=FOOD) + kit("utensil-knife", (0.03, 0.012, 0.2), (0.17, 0, 0), pack=FOOD)


@item
def arranjo_mesa():
    return lathe("#e9dfcc", (0, 0, 0), [(0.04, 0), (0.055, 0.05), (0.035, 0.09)], 10) + ball("main", (-0.03, 0.14, 0.01), 0.035) + ball("#f3c44a", (0.035, 0.13, 0.015), 0.03) + ball("#f6f3ec", (0.0, 0.15, -0.035), 0.032) + ball(GREEN, (0, 0.1, 0), 0.05, squash=0.7)


@item
def fogao_industrial():
    p = []
    for x in (-0.5, 0.5):
        p += kit("kitchenStove", (1.0, 0, 0.9), (x, 0, 0), {"wood": "main", "metal": "main:0.1", "carpetWhite": "main:0.1", "glass": "#5d7f8f"}, top=0.88)
    return p


@item
def bancada_inox():
    return kit("tableCoffee", (1.98, 0, 0.86), colors={"wood": "main"}, top=0.86, keep=1.7)


simple("coifa_inox", "hoodLarge", (1.96, 0.8, 0.48), colors={"metalDark": "main", "_defaultMat": "main:-0.2"})

# escritório e escola
simple("mesa_escritorio", "desk", (2.0, 0, 0.86), top=0.75)
simple("mesa_professor", "desk", (2.0, 0, 0.9), top=0.75)
simple("mesa_escritorio_l", "deskCorner", (2.0, 0, 1.96), top=0.75, mirror=True)
simple("mesa_reuniao", "table", (3.9, 0, 1.5), top=0.75)
simple("cadeira_escritorio", "chairDesk", (0.68, 1.07, 0.66), colors={"metalMedium": "#4b525b"})
simple("luminaria_mesa", "lampSquareTable", (0.14, 0.31, 0.14), colors={"metal": "main"}, lamp="lamp")
ALL["luminaria_mesa"] = lambda: kit("lampSquareTable", (0.15, 0.31, 0.15), colors={"metal": "main", "lamp": "#f4e3b1"}, lamp="lamp")


@item
def armario_pastas():
    back = -0.16
    p = kit("bookcaseClosedWide", (1.98, 1.46, 0.56), (0, 0, back), keep=1.9)
    colors = ("#c9564a", "#5b86bd", "#d9a441", "#5aa87c", "#59636d")
    k = 0
    for y in (0.13, 0.574, 1.018):
        for x in np.arange(-0.8, 0.82, 0.1):
            k += 1
            if k % 9 not in (4, 5):
                p += rbox(colors[k * 3 % 5], (x, y, back + 0.06), (0.085, 0.3, 0.3), 0.012)
    return p


@item
def arquivo():
    p = rbox("main", (0, 0.02, -0.04), (0.62, 0.98, 0.7), 0.03)
    for y in (0.06, 0.37, 0.68):
        p += rbox("main:0.12", (0, y, 0.3), (0.54, 0.28, 0.04), 0.015) + rbox(STEEL, (0, y + 0.17, 0.33), (0.18, 0.025, 0.025), 0.01) + rbox(WHITE, (0, y + 0.21, 0.318), (0.12, 0.045, 0.01), 0.003)
    return p


@item
def estante_infantil():
    p = []
    for x in (-0.5, 0.5):
        p += kit("cabinetTelevision", (1.0, 0, 0.5), (x, 0, 0), {"wood": "main"}, top=0.62, keep=1.2)
    return p


@item
def mochila():
    p = rbox("main", (0, 0, 0), (0.3, 0.38, 0.14), 0.05) + rbox("main:-0.15", (0, 0.03, 0.07), (0.22, 0.16, 0.05), 0.02)
    return p + rbox("main:0.3", (0, 0.24, 0.066), (0.2, 0.03, 0.02), 0.008) + rbox("main:-0.3", (0, 0.36, 0), (0.1, 0.045, 0.04), 0.015)


# plantas, piscina e luzes: redondas no lugar das caixas
SOIL = "#6b4a35"


@item
def arbusto():
    p = []
    for x, y, z, d, t in ((0, 0.3, 0, 0.8, "main"), (0.2, 0.5, 0.12, 0.5, "main:0.12"), (-0.2, 0.46, -0.12, 0.5, "main:-0.08"), (-0.16, 0.4, 0.2, 0.42, "main:0.06")):
        p += blob(t, (x, max(y, d * 0.38), z), (d, d * 0.76, d), 20)
    for x, y, z in ((0.36, 0.42, 0.14), (-0.36, 0.34, 0.04), (0.06, 0.48, 0.34), (-0.18, 0.62, 0.2), (0.2, 0.72, 0.02), (0.1, 0.5, -0.34)):
        p += ball("#f48fb1", (x, y, z), 0.04, 6)
    return p


@item
def jabuticabeira():
    p = tree((1.8, 2.7, 1.8))
    for k in range(14):  # a fruta nasce no tronco
        a = k * 2.4
        p += ball("#3a2440", (0.15 * np.sin(a), 0.12 + k * 0.035, 0.15 * np.cos(a)), 0.045, 6)
    return p


def palm(trunk, h, color, fronds, length):
    p = []
    for k in range(6):
        y = h * k / 6
        p += lathe(trunk if k % 2 else trunk_tone(trunk), (0.05 * k / 6, y, 0), [(0.14 - k * 0.008, 0), (0.115 - k * 0.008, h / 6)], 8)
    top = (0.05, h, 0)
    return p + leaves(color, top, fronds, length, 0.3, -14, 0) + leaves("#74b85f", (0.05, h + 0.04, 0), fronds - 1, length * 0.85, 0.26, 18, 24)


def trunk_tone(c):
    return "#" + "".join("%02x" % int(int(c[i:i + 2], 16) * 0.88) for i in (1, 3, 5))


@item
def coqueiro():
    p = palm("#a27c57", 2.05, "main", 7, 1.0)
    for x, z in ((0.17, 0.08), (-0.06, 0.13), (0.06, -0.14)):
        p += ball("#7a5336", (x, 1.96, z), 0.09, 7)
    return p


@item
def bananeira():
    p = palm("#7fa65a", 1.65, "main", 6, 1.0)
    for k in range(5):
        p += blob("#f3cf3f", (0.2 + 0.045 * np.sin(k * 1.3), 1.4 - k * 0.045, 0.1 + 0.05 * np.cos(k * 1.3)), (0.06, 0.18, 0.06), k * 70, 18, 6)
    return p


@item
def abacaxizeiro():
    return leaves("main", (0, 0.06, 0), 7, 0.4, 0.1, 28) + leaves("#79b55e", (0, 0.08, 0), 5, 0.36, 0.09, 52, 20) + kit("pineapple", (0.22, 0.5, 0.22), (0, 0.2, 0), pack=FOOD)


@item
def morangueiro():
    p = rbox(SOIL, (0, 0, 0), (0.9, 0.12, 0.9), 0.05)
    for x in (-0.22, 0.22):
        for z in (-0.22, 0.22):
            p += leaves("main", (x, 0.1, z), 5, 0.2, 0.12, 32, x * 100, 0.04) + kit("strawberry", (0.1, 0.14, 0.1), (x + 0.09, 0.1, z + 0.12), pack=FOOD)
    return p


@item
def tomateiro():
    p = rbox(SOIL, (0, 0, 0), (0.46, 0.1, 0.46), 0.04) + lathe("#b98350", (0, 0, 0), [(0.02, 0), (0.02, 1.35), (0, 1.36)], 6)
    for k, (y, d) in enumerate(((0.3, 0.5), (0.58, 0.48), (0.84, 0.4), (1.06, 0.3))):
        p += blob(("main", "main:0.08")[k % 2], (0.03 * (-1) ** k, y, 0), (d, 0.34, d), k * 30)
    for k in range(7):
        a, y = k * 2.4, 0.25 + k * 0.11
        p += ball("#e5523f", (0.22 * np.sin(a) * (1.1 - k * 0.05), y, 0.22 * np.cos(a) * (1.1 - k * 0.05)), 0.055, 7)
    return p


@item
def pimenteira():
    p = rbox(SOIL, (0, 0, 0), (0.44, 0.1, 0.44), 0.04) + lathe("#8a6a46", (0, 0.05, 0), [(0.03, 0), (0.025, 0.2)], 6)
    p += blob("main", (0, 0.38, 0), (0.54, 0.38, 0.54), 10) + blob("main:0.12", (0.05, 0.58, 0.02), (0.36, 0.3, 0.36), 40)
    for k in range(7):
        a = k * 2.4
        rr, y = (0.26, 0.34) if k < 5 else (0.16, 0.6)
        p += blob("#e53b30", (rr * np.sin(a), y + 0.03 * (k % 3), rr * np.cos(a)), (0.05, 0.15, 0.05), k * 50, 12, 6)
    return p


@item
def guarda_sol():
    p = lathe("#9aa0a6", (0, 0, 0), [(0.2, 0), (0.2, 0.05), (0.1, 0.1), (0, 0.1)], 12) + lathe("#efe8da", (0, 0.05, 0), [(0.025, 0), (0.025, 1.5)], 8)
    sides = 16
    for k in range(sides):  # gomos alternando as cores, com a beirada caída
        a, b = (2 * np.pi * (k + d) / sides for d in (0, 1))
        ring = [(1.22, 1.22), (1.2, 1.32), (0.66, 1.5), (0.0, 1.62)]
        tri = []
        for (r0, y0), (r1, y1) in zip(ring, ring[1:]):
            q = [np.array([r0 * np.sin(a), y0, r0 * np.cos(a)]), np.array([r0 * np.sin(b), y0, r0 * np.cos(b)]), np.array([r1 * np.sin(b), y1, r1 * np.cos(b)]), np.array([r1 * np.sin(a), y1, r1 * np.cos(a)])]
            tri += [q[0], q[1], q[2], q[0], q[2], q[3]]
        v = np.array(tri)
        n = np.repeat(np.cross(v[1::3] - v[::3], v[2::3] - v[::3]), 3, 0)
        low = (v - (0, 0.02, 0)).reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3)  # o lado de baixo
        p += [("main" if k // 2 % 2 else WHITE, np.concatenate([v, low]), np.concatenate([n, -n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3)]))]
    return p + ball("#efe8da", (0, 1.63, 0), 0.035)


@item
def boia_anel():
    p, sides = [], 16
    for k in range(sides):
        tri, nor = [], []
        for j in range(6):
            q = []
            for (i, m) in ((k, j), (k + 1, j), (k + 1, j + 1), (k, j + 1)):
                a, t = 2 * np.pi * i / sides, 2 * np.pi * m / 6
                d = np.array([np.cos(t) * np.sin(a), np.sin(t), np.cos(t) * np.cos(a)])
                q.append((np.array([0.31 * np.sin(a), 0.1, 0.31 * np.cos(a)]) + d * 0.1, d))
            for o in (0, 1, 2, 0, 2, 3):
                tri.append(q[o][0])
                nor.append(q[o][1])
        p.append(("main" if k // 2 % 2 else WHITE, np.array(tri), np.array(nor)))
    return p


@item
def bola_futebol():
    c = np.array([0, 0.1, 0])
    p = ball("main", c, 0.1, 12)
    g = (1 + 5 ** 0.5) / 2
    for d in [(0, s, t * g) for s in (-1, 1) for t in (-1, 1)] + [(s, t * g, 0) for s in (-1, 1) for t in (-1, 1)] + [(t * g, 0, s) for s in (-1, 1) for t in (-1, 1)]:
        d = np.array(d) / np.linalg.norm(d)
        p += ball(DARK, c + d * 0.073, 0.031, 6)
    return p


def canopy(hang):
    """Base no teto e fio, separados: ao descer a luminária, a base fica e o fio estica."""
    return tag(lathe(DARK, (0, hang, 0), [(0, 0), (0.06, 0), (0.07, 0.03)], 10), group="teto")


def cord(y, hang, color=DARK):
    return tag(lathe(color, (0, y, 0), [(0.009, 0), (0.009, hang - y)], 6), group="fio")


def bulb(y, r, color="#fff0d0"):
    return tag(ball(color, (0, y, 0), r, 8), "lamp")


@item
def pendente():
    shade = lathe("main", (0, 0.07, 0), [(0.2, 0.0), (0.22, 0.0), (0.21, 0.07), (0.13, 0.16), (0.04, 0.2), (0, 0.2)], 16)
    inner = lathe(WHITE, (0, 0.07, 0), [(0, 0.15), (0.12, 0.13), (0.2, 0)][::1], 16)
    return bulb(0.08, 0.065) + shade + inner + lathe("#d4b24a", (0, 0.265, 0), [(0.035, 0), (0.025, 0.05), (0, 0.05)], 8) + cord(0.3, 0.52) + canopy(0.52)


@item
def pendente_palha():
    p = bulb(0.12, 0.075)
    for k, (a, b, y) in enumerate(((0.35, 0.3, 0.02), (0.31, 0.24, 0.1), (0.25, 0.16, 0.18), (0.17, 0.05, 0.26))):
        p += lathe(("main", "main:0.14")[k % 2], (0, y, 0), [(a - 0.02, 0), (a, 0), (b, 0.09), (b - 0.02, 0.09), (a - 0.02, 0)], 18)
    return p + cord(0.34, 0.56) + canopy(0.56)


@item
def lanterna_papel():
    p = []
    ring = [(0.1, 0.0), (0.2, 0.05), (0.28, 0.14), (0.3, 0.25), (0.28, 0.36), (0.2, 0.45), (0.1, 0.5)]
    p += tag(lathe("main", (0, 0.01, 0), ring, 16), "lamp")
    for rr, y in ((0.1, 0.0), (0.1, 0.5)):
        p += lathe("#8a6a46", (0, y, 0), [(0, 0), (rr, 0), (rr, 0.02), (0, 0.02)], 12)
    return p + cord(0.52, 0.62) + canopy(0.62)


@item
def lampada_fio():
    return bulb(0.075, 0.06, "#ffe2a8") + lathe("main", (0, 0.12, 0), [(0.03, 0), (0.03, 0.07), (0, 0.08)], 8) + cord(0.19, 0.4) + canopy(0.4)


@item
def plafon():
    return tag(lathe("main", (0, 0.01, 0), [(0, 0), (0.12, 0.005), (0.19, 0.03), (0.21, 0.07)], 18), "lamp") + lathe("#c9ced4", (0, 0.07, 0), [(0.215, 0), (0.22, 0.03), (0, 0.03)], 18)


@item
def globo_discoteca():
    c = np.array([0, 0.18, 0])
    p = tag(ball("main", c, 0.17, 12), "lamp")
    colors = ("#ff6fbf", "#58c8f0", "#f7dc5a", "#7be08a", "#ffffff")
    for k in range(34):
        y = 1 - 2 * (k + 0.5) / 34
        d = np.array([np.sqrt(1 - y * y) * np.sin(k * 2.4), y, np.sqrt(1 - y * y) * np.cos(k * 2.4)])
        p += tag(ball(colors[k % 5], c + d * 0.15, 0.022, 5), "glow")
    return p + cord(0.34, 0.46) + canopy(0.46)


@item
def ventilador():
    p = lathe("#9aa3ad", (0, 0, 0), [(0.2, 0), (0.19, 0.03), (0.04, 0.06), (0.02, 0.1), (0.02, 0.86), (0, 0.86)], 12)
    p += lathe("#9aa3ad", (0, 0.95, -0.13), [(0, 0), (0.06, 0.01), (0.07, 0.12), (0.05, 0.16)], 10, "z")
    p += lathe("main", (0, 0.95, 0.0), [(0.2, 0), (0.22, 0.02), (0.22, 0.07), (0.2, 0.09), (0.195, 0.09), (0.195, 0)], 18, "z")
    for k in range(3):
        a = np.radians(k * 120)
        c, v, n = rbox("#6f8fb0", (0, 0.02, 0.04), (0.11, 0.16, 0.012), 0.004)[0]
        rot = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
        p += [(c, v @ rot.T + (0, 0.95, 0), n @ rot.T)]
    p += lathe("main", (0, 0.95, 0.03), [(0.04, 0), (0.04, 0.06), (0, 0.065)], 8, "z")
    for k in range(4):  # grade
        a = np.radians(k * 45)
        c, v, n = rbox("main", (0, -0.2, 0.085), (0.008, 0.4, 0.008), 0.002)[0]
        rot = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
        p += [(c, v @ rot.T + (0, 0.95, 0), n @ rot.T)]
    return p


# ---------- itens que o jogo não tinha ----------

# sala
simple("tv_antiga", "televisionVintage", (0.62, 0.42, 0.4), colors={"metalDark": "#5d7f8f"})
simple("radio_antigo", "radio", (0.46, 0.34, 0.16))
simple("trofeu_urso", "bear", (0.6, 0.64, 0.4), (0, 0, -0.05), {"wood": WOOD, "fur": "main"})
simple("estante_aberta", "bookcaseOpen", (0.9, 1.5, 0.5), (0, 0, -0.2), keep=1.7)
simple("estante_baixa", "bookcaseOpenLow", (0.94, 0, 0.5), (0, 0, -0.2), top=0.62)
simple("mesa_vidro", "tableGlass", (1.96, 0, 0.96), colors={"metal": "main"}, top=0.76)
simple("mesa_centro_vidro", "tableCoffeeGlass", (1.5, 0, 0.8), colors={"metal": "main"}, top=0.41)
simple("mesa_rustica", "tableCross", (1.96, 0, 1.1), top=0.76)
simple("mesa_hexagonal", "tableRound", (1.8, 0, 1.8), top=0.76)
simple("banco_estofado", "benchCushion", (1.0, 0.92, 0.5), colors={"wood": WOOD})
simple("banco_pe_cama", "benchCushionLow", (1.5, 0.44, 0.5), colors={"wood": WOOD, "_defaultMat": "main"})
simple("cadeira_redonda", "chairRounded", (0.54, 0.92, 0.54), keep=2.4)
simple("sofa_canto", "loungeSofaCorner", (1.98, 0.86, 1.98), colors={"wood": LEG})
simple("sofa_moderno", "loungeDesignSofa", (2.0, 0.76, 0.86), colors={"metal": DARK})
simple("luminaria_coluna", "lampSquareFloor", (0.26, 1.4, 0.26), colors={"metal": DARK}, lamp="lamp")
simple("caixa_papelao", "cardboardBoxClosed", (0.46, 0.46, 0.46), colors={"wood": "#d3a572", "woodDark": "#b98a58"})
simple("caixa_aberta", "cardboardBoxOpen", (0.72, 0.5, 0.46), colors={"wood": "#d3a572", "woodDark": "#b98a58"})
simple("tapete_retangular", "rugRectangle", (2.9, 0.025, 1.9), (0, 0.045, 0), {"carpetDarker": "main:0.3"}, keep=1.85)
simple("cabideiro_parede", "coatRack", (0.96, 0.44, 0.23), wall(0.23))


@item
def pendente_cubo():
    p = kit("lampSquareCeiling", (0.3, 0.6, 0.3), colors={"lamp": "main", "metal": "#4b525b"}, keep=2.5)
    body = [q for q in p if q[0] == "main"]
    v = np.concatenate([q[1] for q in body])
    return tag(rbox("main", (0, 0, 0), (0.3, float(v[:, 1].max() - v[:, 1].min()), 0.3), 0.03), "lamp") + \
        tag(rbox(DARK, (0, 0.28, 0), (0.02, 0.3, 0.02), 0.004), group="fio") + tag(rbox(DARK, (0, 0.57, 0), (0.14, 0.03, 0.14), 0.01), group="teto")


# quarto
simple("criado_pes", "cabinetBedDrawerTable", (0.64, 0, 0.6), top=0.5)
simple("mala", "item-luggage-upright", (0.4, 0.68, 0.22), turn=90, pack=PEOPLE, colors={"c0r1": "main"})

# banheiro
simple("pia_quadrada", "bathroomSinkSquare", (0.8, 0.96, 0.56), (0, 0, -0.16), keep=1.7)
simple("box_redondo", "showerRound", (0.98, 1.51, 0.98))
simple("secadora", "dryer", (0.88, 0.9, 0.86), colors={"metalLight": "main"})
simple("lava_seca", "washerDryerStacked", (0.88, 1.56, 0.86), colors={"metalLight": "main", "glass": "#7fb0c8"}, keep="fit")
simple("vaso_moderno", "toiletSquare", (0.56, 0.84, 0.86), keep=1.75)

# cozinha
simple("geladeira_duplex", "kitchenFridgeLarge", (1.36, 1.54, 0.9), colors=APPL, keep=1.7)
simple("geladeira_embutida", "kitchenFridgeBuiltIn", (1.0, 1.54, 0.96), colors={"metalLight": "#b9c2ca", "glass": "#9fc4d4"}, keep=1.8)
simple("frigobar", "kitchenFridgeSmall", (0.84, 0, 0.8), colors=APPL | {"glass": "#9fc4d4"}, top=0.96, keep=1.7)
simple("fogao_eletrico", "kitchenStoveElectric", (0.96, 0, 0.92), colors={"wood": "main", "metal": "main:0.15", "glass": "#5d7f8f"}, top=0.88)
simple("coifa_moderna", "hoodModern", (0.96, 0.8, 0.48), colors={"metalMedium": "main", "_defaultMat": "main:-0.2"})
simple("balcao_gaveta", "kitchenCabinetDrawer", (1.0, 0, 0.96), colors=KIT, top=0.845)
simple("balcao_canto", "kitchenCabinetCornerInner", (1.0, 0, 1.0), colors=KIT, top=0.845)
simple("balcao_curvo", "kitchenCabinetCornerRound", (1.0, 0, 1.0), colors=KIT, top=0.845)
simple("armario_parede_baixo", "kitchenCabinetUpperLow", (0.98, 0.4, 0.46), (0, 0, -0.02))
simple("prateleira_canto", "kitchenCabinetUpperCorner", (0.48, 0.56, 0.48))
FOODS = {  # item: (modelo, largura, altura, profundidade)
    "bolo_aniversario": ("cake-birthday", 0.4, 0.26, 0.4), "torta": ("pie", 0.36, 0.1, 0.36), "hamburguer": ("burger-cheese", 0.18, 0.16, 0.18),
    "batata_frita": ("fries", 0.15, 0.22, 0.12), "melancia": ("watermelon", 0.28, 0.28, 0.28), "abobora": ("pumpkin-basic", 0.36, 0.28, 0.36),
    "panela": ("pot-stew", 0.36, 0.2, 0.28), "frigideira": ("frying-pan", 0.28, 0.06, 0.46), "facas": ("knife-block", 0.14, 0.28, 0.2),
    "cafe": ("cup-coffee", 0.16, 0.12, 0.13), "sorvete": ("sundae", 0.14, 0.26, 0.14), "salada": ("salad", 0.34, 0.14, 0.34), "peru": ("turkey", 0.42, 0.22, 0.34)}
for _id, (_m, *_s) in FOODS.items():
    simple(_id, _m, tuple(_s), pack=FOOD)


@item
def rosquinhas():
    p = kit("plate", (0.4, 0.035, 0.4), pack=FOOD)
    for n, x, y, z in (("donut-sprinkles", -0.09, 0.03, 0.04), ("donut-chocolate", 0.09, 0.03, 0.05), ("donut", 0.0, 0.03, -0.1), ("donut-sprinkles", 0.0, 0.08, 0.01)):
        p += kit(n, (0.16, 0.055, 0.16), (x, y, z), pack=FOOD)
    return p


@item
def tabua_queijos():
    p = kit("cutting-board", (0.46, 0.03, 0.22), pack=FOOD)
    p += kit("cheese", (0.15, 0.07, 0.15), (-0.12, 0.03, 0), pack=FOOD) + kit("loaf-baguette", (0.1, 0.07, 0.19), (0.13, 0.03, 0), pack=FOOD)
    return p + kit("grapes", (0.09, 0.07, 0.1), (0.0, 0.03, 0.02), pack=FOOD)


# jardim e lazer
simple("pinheiro", "tree-high", (1.5, 3.0, 1.5), pack=FOREST)
simple("canteiro_flores", "flowers", (0.86, 0.3, 0.8), pack=PARK)
simple("lixeira_praca", "trash", (0.46, 0.8, 0.46), pack=PARK)
simple("barraca", "tent", (1.9, 1.4, 1.9), pack=FOREST, colors={"c7r2": "main"})
simple("alvo_arco", "target", (0.8, 1.2, 0.6), pack=FOREST)
simple("barril", "barrel", (0.6, 0.72, 0.6), pack=DUNGEON)
simple("skate", "skateboard", (0.2, 0.1, 0.56), pack=SKATE)
simple("patinete", "scooter", (0.36, 0.72, 0.8), pack=SKATE)
simple("mesa_ar", "air-hockey", (1.0, 0.8, 1.7), pack=ARCADE, keep=None)
simple("pinball", "pinball", (0.74, 1.4, 1.1), pack=ARCADE)
simple("maquina_garra", "claw-machine", (0.94, 1.5, 0.94), pack=ARCADE)
simple("maquina_refri", "vending-machine", (0.94, 1.52, 0.8), pack=ARCADE)
simple("maquina_danca", "dance-machine", (0.98, 1.5, 1.4), pack=ARCADE)
simple("basquete_arcade", "basketball-game", (0.96, 1.5, 1.5), pack=ARCADE)

# natal
simple("arvore_natal", "tree-decorated", (1.0, 1.56, 1.0), pack=XMAS, colors={"c2r3": "#f6c945", "c3r2": "#e0604a"})
simple("boneco_neve", "snowman-hat", (0.8, 1.1, 0.6), pack=XMAS)
simple("guirlanda", "wreath-decorated", (0.48, 0.48, 0.16), wall(0.16), pack=XMAS)
simple("quebra_nozes", "nutcracker", (0.2, 0.42, 0.2), pack=XMAS)
simple("rena", "reindeer", (0.46, 0.8, 0.8), pack=XMAS)
simple("treno", "sled-long", (0.66, 0.46, 1.3), pack=XMAS)


@item
def meias_natal():
    p = rbox(WOOD, (0, 0.36, -0.08), (0.94, 0.05, 0.08), 0.02)
    for n, x in (("sock-red", -0.3), ("sock-green", 0.0), ("sock-red-cane", 0.3)):
        p += kit(n, (0.2, 0.38, 0.09), (x, 0, -0.065), pack=XMAS)
    return p


@item
def presentes():
    return kit("present-a-cube", (0.4, 0.44, 0.4), (-0.2, 0, -0.1), pack=XMAS) + kit("present-b-rectangle", (0.46, 0.26, 0.34), (0.2, 0, 0.16), pack=XMAS) + \
        kit("present-b-round", (0.28, 0.3, 0.28), (0.24, 0, -0.22), pack=XMAS)


@item
def pisca_pisca():
    """Cordão de luzes: o fio cai em arco e as lâmpadas acendem à noite."""
    p = []
    n = 12
    pts = [(-0.95 + 1.9 * k / n, 0.2 - 0.15 * (1 - (2 * k / n - 1) ** 2), -0.09) for k in range(n + 1)]
    colors = ("#ff5a4d", "#ffd24a", "#58d68d", "#5aa9ff")
    for k, (a, b) in enumerate(zip(pts, pts[1:])):
        w = b[0] - a[0]
        c, v, nor = lathe("#2f5a3c", (-w / 2, 0, 0), [(0.008, 0), (0.008, w)], 6, "x")[0]
        p += [(c, v + np.outer(v[:, 0], (0, (b[1] - a[1]) / w, 0)) + ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, a[2]), nor)]  # inclinado
        bulb = ball(colors[k % 4] if k % 4 != 1 or k == 5 else "#ff9ad0", ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - 0.035, a[2]), 0.03, 6, 1.3)
        p += tag(bulb, "lamp" if k == 5 else "glow")
    return p


# ---------- veículos (car-kit) ----------

CARS = "car-kit"
CAR_GLASS = "#7fb0cc"   # vidros opacos: o carro também roda na rua, onde não há lista de vidro
HEADLIGHT = "#fff3c4"   # a cor que a rua reconhece como farol (acende à noite)


def car(name, body, size):
    """Carro do kit, com a carroceria na cor da variação. Frente em +z, como no catálogo."""
    return kit(name, size, pack=CARS, colors={body: "main", "c0r3": CAR_GLASS, "c1r3": HEADLIGHT})


simple("carro", "sedan", (1.8, 1.3, 3.0), pack=CARS, colors={"c6r1": "main", "c0r3": CAR_GLASS, "c1r3": HEADLIGHT})
ALL["hatch"] = lambda: car("hatchback-sports", "c3r1", (1.7, 1.2, 2.8))
ALL["suv"] = lambda: car("suv", "c3r1", (1.85, 1.45, 3.0))
ALL["picape"] = lambda: car("truck", "c3r1", (1.8, 1.4, 3.0))
ALL["van"] = lambda: car("van", "c7r1", (1.85, 1.5, 3.0))
ALL["esportivo"] = lambda: car("sedan-sports", "c6r1", (1.75, 1.1, 2.9))



# ---------- tubos e aros (bichos e bicicletas) ----------

def _wind(v, n):
    """Acerta o sentido dos triângulos para o mesmo dos feitos por lathe (a frente para fora)."""
    v = v.reshape(-1, 3, 3).copy()
    face = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    flip = (face * n.reshape(-1, 3, 3).mean(1)).sum(1) * _WIND > 0
    v[flip] = v[flip][:, ::-1]
    nn = n.reshape(-1, 3, 3).copy()
    nn[flip] = nn[flip][:, ::-1]
    return v.reshape(-1, 3), nn.reshape(-1, 3)


def _probe_wind():
    c, v, n = lathe("#000000", (0, 0, 0), [(1, 0), (1, 1)], 6)[0]
    v = v.reshape(-1, 3, 3)
    face = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    ok = np.linalg.norm(face, axis=1) > 1e-9
    return -np.sign((face[ok] * n.reshape(-1, 3, 3).mean(1)[ok]).sum(1).mean())


_WIND = _probe_wind()  # -1 ou 1: o sentido "para fora" da lathe


def _basis(d):
    """Base com o eixo y em d (para deitar uma peça de lathe na direção d)."""
    d = d / np.linalg.norm(d)
    h = np.array([1.0, 0, 0]) if abs(d[0]) < 0.9 else np.array([0, 0, 1.0])
    e1 = h - d * h.dot(d)
    e1 /= np.linalg.norm(e1)
    return np.column_stack([e1, d, np.cross(e1, d)])


def tube(color, a, b, r, r2=None, sides=8):
    """Tubo fechado de a até b (raio r em a, r2 em b)."""
    a, b = np.array(a, float), np.array(b, float)
    length = np.linalg.norm(b - a)
    r2 = r if r2 is None else r2
    c, v, n = lathe(color, (0, 0, 0), [(0, 0), (r, 0), (r2, length), (0, length)], sides)[0]
    m = _basis(b - a)
    return [(c, v @ m.T + a, n @ m.T)]


def path(color, pts, r, r_end=None, sides=8):
    """Tubos seguidos por pontos (rabo, guidão), com bolinhas nas juntas; o raio vai de r a r_end."""
    r_end = r if r_end is None else r_end
    k = len(pts) - 1
    rs = [r + (r_end - r) * i / k for i in range(k + 1)]
    p = []
    for i in range(k):
        p += tube(color, pts[i], pts[i + 1], rs[i], rs[i + 1], sides)
        if 0 < i:
            p += ball(color, pts[i], rs[i], sides)
    return p


def ring(color, center, R, r, seg=20, sides=6, axis="x"):
    """Aro (pneu): anel de raio R e espessura r, em pé, com o eixo em x (rodas que andam em z)."""
    u = np.arange(seg + 1) / seg * 2 * np.pi
    w = np.arange(sides + 1) / sides * 2 * np.pi
    ax = {"x": np.array([1.0, 0, 0]), "z": np.array([0, 0, 1.0]), "y": np.array([0, 1.0, 0])}[axis]
    e1, e2 = {"x": ((0, 1, 0), (0, 0, 1)), "z": ((1, 0, 0), (0, 1, 0)), "y": ((1, 0, 0), (0, 0, 1))}[axis]
    e1, e2 = np.array(e1, float), np.array(e2, float)
    vs, ns = [], []
    for i in range(seg):
        for j in range(sides):
            q = []
            for (a, b) in ((u[i], w[j]), (u[i + 1], w[j]), (u[i + 1], w[j + 1]), (u[i], w[j + 1])):
                out = np.sin(a) * e1 + np.cos(a) * e2
                nn = np.cos(b) * out + np.sin(b) * ax
                q.append((np.array(center) + R * out + r * nn, nn))
            for t in (q[0], q[1], q[2], q[0], q[2], q[3]):
                vs.append(t[0])
                ns.append(t[1])
    v, n = _wind(np.array(vs), np.array(ns))
    return [(color, v, n)]


def wheel(center, R, tire, tire_r, rim, spokes=0, hub_r=0.02):
    """Roda em pé andando em z: pneu, aro, raios e cubo."""
    x, y, z = center
    p = ring(tire, center, R - tire_r, tire_r, 22, 6)
    p += ring(rim, center, R - tire_r * 2.1, tire_r * 0.45, 22, 5)
    for k in range(spokes):
        a = k * np.pi / spokes
        d = np.array([0, np.sin(a), np.cos(a)]) * (R - tire_r * 2.3)
        p += tube(rim, np.array(center) - d, np.array(center) + d, 0.0035, sides=4)
    p += tube(rim, (x - hub_r * 1.6, y, z), (x + hub_r * 1.6, y, z), hub_r, sides=8)
    return p


# ---------- bichos (feitos aqui) ----------
# Cores: "main" = pelagem; "accent" = a de detalhe da variação (sem ela, a principal).
# acc_light só aparece quando a de detalhe é mais clara (peito, patas, focinho brancos);
# acc_dark só quando é mais escura (manchas, listras). Ver Models._build.

EYE = "#1c1c1e"
NOSE = "#2b2b2e"


def pblob(color, at, size, yaw=0.0, pitch=0.0, sides=11):
    """Bolota mais redonda, para os bichos."""
    return blob(color, at, size, yaw, pitch, sides)


@item
def cachorro():
    """Cachorro de porte médio, em pé, olhando para +z (0,5 x 1)."""
    m = "main"
    p = pblob(m, (0, 0.37, -0.02), (0.25, 0.23, 0.5))                       # tronco
    p += pblob(m, (0, 0.39, 0.16), (0.24, 0.26, 0.24))                     # peito
    for sx in (-1, 1):
        for sz, top in ((1, 0.36), (-1, 0.36)):
            hip = (0.075 * sx, top, 0.16 * sz - 0.02)
            knee = (0.08 * sx, 0.18, 0.16 * sz - 0.02 + (-0.02 if sz < 0 else 0.0))
            paw = (0.08 * sx, 0.035, 0.16 * sz)
            p += path("main:-0.06", [hip, knee, paw], 0.05, 0.034, 8)
            p += pblob("main:-0.06", (0.08 * sx, 0.022, 0.16 * sz + 0.015), (0.065, 0.045, 0.08))   # pata
            p += tag(pblob("accent", (0.08 * sx, 0.024, 0.16 * sz + 0.016), (0.07, 0.05, 0.085)), "acc_light")
    p += tube(m, (0, 0.42, 0.2), (0, 0.55, 0.29), 0.075, 0.065)            # pescoço
    p += pblob(m, (0, 0.6, 0.31), (0.2, 0.18, 0.19))                       # cabeça
    p += pblob("main:0.08", (0, 0.555, 0.42), (0.11, 0.095, 0.14))          # focinho
    p += tag(pblob("accent", (0, 0.545, 0.425), (0.115, 0.08, 0.14)), "acc_light")
    p += tag(pblob("accent", (0, 0.4, 0.27), (0.15, 0.17, 0.05)), "acc_light")    # peito branco
    p += ball(NOSE, (0, 0.575, 0.49), 0.024, 6, 0.8)                       # nariz
    p += pblob("#8a3a3a", (0, 0.515, 0.455), (0.05, 0.012, 0.05))           # boca
    for sx in (-1, 1):
        p += ball(EYE, (0.048 * sx, 0.63, 0.39), 0.017, 6)
        p += ball("#ffffff", (0.052 * sx, 0.636, 0.402), 0.005, 4)            # brilho no olho
        p += pblob("main:-0.28", (0.1 * sx, 0.59, 0.29), (0.035, 0.15, 0.085), 0, 8)   # orelha caída
    p += path(m, [(0, 0.44, -0.25), (0, 0.52, -0.31), (0, 0.6, -0.33)], 0.028, 0.014, 6)   # rabo
    for x, y, z, w in ((0.06, 0.48, -0.1, 0.1), (-0.05, 0.475, 0.06, 0.08), (0.0, 0.47, -0.2, 0.07)):   # manchas
        p += tag(pblob("accent", (x, y, z), (w, 0.03, w * 1.2)), "acc_dark")
    for sx, z, w in ((1, 0.02, 0.1), (-1, -0.12, 0.09), (1, -0.18, 0.07)):
        p += tag(pblob("accent", (0.118 * sx, 0.36, z), (0.03, w * 0.9, w * 1.2)), "acc_dark")
    p += tag(pblob("accent", (0.06, 0.66, 0.36), (0.07, 0.07, 0.07)), "acc_dark")   # mancha no olho
    return p


@item
def gato():
    """Gato em pé, rabo para cima (0,5 x 0,75)."""
    m = "main"
    low = 0.045  # pernas mais curtas: o corpo todo desce isto
    p = pblob(m, (0, 0.21, -0.01), (0.16, 0.15, 0.36))
    p += pblob(m, (0, 0.22, 0.1), (0.15, 0.16, 0.16))
    for sx in (-1, 1):
        for sz in (1, -1):
            hip = (0.05 * sx, 0.2 - low, 0.12 * sz - 0.01)
            paw = (0.052 * sx, 0.025, 0.12 * sz)
            p += path(m, [hip, paw], 0.028, 0.022, 7)
            p += pblob(m, (0.052 * sx, 0.016, 0.12 * sz + 0.01), (0.04, 0.032, 0.05))
            p += tag(pblob("accent", (0.052 * sx, 0.018, 0.12 * sz + 0.011), (0.044, 0.036, 0.055)), "acc_light")
    p += pblob(m, (0, 0.32, 0.2), (0.15, 0.13, 0.13))                      # cabeça
    p += pblob("main:0.1", (0, 0.3, 0.26), (0.07, 0.05, 0.04))             # focinho
    p += tag(pblob("accent", (0, 0.295, 0.262), (0.075, 0.055, 0.045)), "acc_light")
    p += tag(pblob("accent", (0, 0.22, 0.175), (0.09, 0.11, 0.035)), "acc_light")    # peito
    p += ball("#e89aa5", (0, 0.31, 0.283), 0.01, 5, 0.7)                   # nariz
    for sx in (-1, 1):
        p += pblob("#8fbf4a", (0.033 * sx, 0.335, 0.262), (0.026, 0.022, 0.01))      # olho verde
        p += pblob(EYE, (0.033 * sx, 0.335, 0.266), (0.008, 0.02, 0.006))            # pupila
        p += lathe(m, (0.045 * sx, 0.365, 0.19), [(0.03, 0), (0.0, 0.06)], 4)       # orelha
        p += lathe("#e89aa5", (0.045 * sx, 0.368, 0.196), [(0.017, 0), (0.0, 0.042)], 4)
        p += tag(lathe("accent", (0.045 * sx, 0.366, 0.19), [(0.031, 0), (0.0, 0.062)], 4), "acc_dark")
        for k in (-1, 1):                                                   # bigodes
            p += tube("#f4f1ea", (0.03 * sx, 0.297 + 0.006 * k, 0.27), (0.1 * sx, 0.305 + 0.018 * k, 0.26), 0.002, sides=3)
    p += path(m, [(0, 0.24, -0.18), (0, 0.28, -0.24), (0, 0.38, -0.26), (0.015, 0.47, -0.23), (0.03, 0.5, -0.19)], 0.02, 0.014, 6)
    p += tag(path("accent", [(0.015, 0.47, -0.23), (0.03, 0.5, -0.19)], 0.016, 0.015, 6), "acc_dark")   # ponta do rabo
    for z in (-0.13, -0.05, 0.03):                                         # listras do tigrado
        p += tag(pblob("accent", (0, 0.278, z), (0.13, 0.03, 0.035)), "acc_dark")
    for sx in (-1, 1):
        for z in (-0.1, 0.0):
            p += tag(pblob("accent", (0.074 * sx, 0.22, z), (0.02, 0.1, 0.03)), "acc_dark")
    p += tag(pblob("accent", (0, 0.375, 0.2), (0.06, 0.02, 0.05)), "acc_dark")   # M na testa
    return [(q[0], q[1] - np.where(q[1][:, 1:2] > 0.06, (0, low, 0), (0, 0, 0)), *q[2:]) for q in p]


@item
def calopsita():
    """Calopsita no poleiro (em cima de móveis, 0,25 x 0,25): topete, bochecha laranja e rabo comprido."""
    m = "main"
    p = []
    for sx in (-1, 1):
        p += path("#b8a8a0", [(0.02 * sx, 0.055, 0.0), (0.022 * sx, 0.012, 0.012)], 0.006, 0.005, 4)
        p += pblob("#b8a8a0", (0.022 * sx, 0.006, 0.02), (0.02, 0.01, 0.03))
    p += pblob(m, (0, 0.11, -0.005), (0.085, 0.13, 0.09), 0, -18)            # corpo
    p += pblob("main:0.15", (0, 0.1, 0.025), (0.065, 0.09, 0.05), 0, -15)     # peito
    for sx in (-1, 1):
        p += pblob("main:-0.12", (0.04 * sx, 0.115, -0.025), (0.022, 0.1, 0.11), 0, -28)   # asa
        p += pblob("#f4f1ea", (0.05 * sx, 0.13, -0.005), (0.01, 0.035, 0.06), 0, -28)     # faixa branca
    p += path("main:-0.08", [(0, 0.085, -0.04), (0, 0.05, -0.12), (0, 0.025, -0.19)], 0.022, 0.007, 6)   # rabo comprido
    p += ball("accent#f4e27a", (0, 0.192, 0.018), 0.043, 8)                 # cabeça
    for k, (y, z, pitch, ln) in enumerate(((0.245, 0.01, -25, 0.07), (0.25, -0.005, -40, 0.075), (0.24, -0.02, -55, 0.06))):
        p += pblob("accent#f4e27a", (0, y, z), (0.012 - k * 0.002, ln, 0.018), 0, pitch)    # topete
    for sx in (-1, 1):
        p += pblob("#f08a3c", (0.036 * sx, 0.178, 0.042), (0.012, 0.024, 0.024))   # bochecha
        p += ball(EYE, (0.034 * sx, 0.2, 0.038), 0.0075, 5)
    p += pblob("#9a9290", (0, 0.176, 0.064), (0.02, 0.022, 0.026), 0, 20)      # bico
    return [(q[0], q[1] + (0, 0, 0.055), *q[2:]) for q in p]  # o rabo é comprido: centra o pássaro todo


# ---------- bicicleta e moto (feitas aqui) ----------

@item
def bicicleta():
    """Bicicleta de passeio, frente em +z (0,25 x 0,75): o quadro na cor da variação."""
    c, dark, steel = "main", "#1e1f22", "#c9cfd5"
    p = []
    for z in (-0.25, 0.25):
        p += wheel((0, 0.17, z), 0.17, dark, 0.016, steel, spokes=8, hub_r=0.012)
    rear, bb, st, ht, hb, front = (0, 0.17, -0.25), (0, 0.14, -0.03), (0, 0.39, -0.09), (0, 0.4, 0.17), (0, 0.32, 0.19), (0, 0.17, 0.25)
    p += tube(c, bb, st, 0.013) + tube(c, st, ht, 0.012) + tube(c, bb, hb, 0.015) + tube(c, hb, ht, 0.016)
    for sx in (-1, 1):
        p += tube(c, (0.022 * sx, *rear[1:]), (0.012 * sx, *bb[1:]), 0.008)     # correntes
        p += tube(c, (0.022 * sx, *rear[1:]), (0.008 * sx, 0.37, -0.085), 0.007)
        p += tube(steel, (0.02 * sx, *hb[1:]), (0.022 * sx, *front[1:]), 0.008)  # garfo
    p += ball(c, st, 0.014, 6) + ball(c, hb, 0.016, 6) + ball(c, ht, 0.016, 6)
    p += ring(steel, (0.03, 0.14, -0.03), 0.045, 0.006, 16, 4)               # coroa
    p += tube(steel, (-0.04, 0.14, -0.03), (0.04, 0.14, -0.03), 0.01)
    for sx, dz, dy in ((1, 0.055, -0.035), (-1, -0.055, 0.035)):             # pedivela e pedal
        end = (0.045 * sx, 0.14 + dy, -0.03 + dz)
        p += tube(steel, (0.045 * sx, 0.14, -0.03), end, 0.006)
        p += rbox(dark, (0.06 * sx, end[1] - 0.008, end[2]), (0.04, 0.016, 0.03), 0.005)
    p += tube(steel, (0, 0.37, -0.085), (0, 0.45, -0.105), 0.008)            # canote
    p += rbox(dark, (0, 0.45, -0.105), (0.055, 0.03, 0.12), 0.012, 0.2)       # selim
    p += path(steel, [ht, (0, 0.46, 0.15), (0, 0.47, 0.13)], 0.009)          # mesa
    p += path(steel, [(-0.11, 0.47, 0.1), (-0.07, 0.475, 0.13), (0.07, 0.475, 0.13), (0.11, 0.47, 0.1)], 0.008)   # guidão
    for sx in (-1, 1):
        p += tube(dark, (0.08 * sx, 0.473, 0.118), (0.115 * sx, 0.47, 0.095), 0.011)   # manoplas
    p += blob("#fff3c4", (0, 0.36, 0.215), (0.035, 0.03, 0.02))              # farolzinho
    k = 0.89  # desenhada em tamanho cheio; encolhe para caber em 0,75 (o ciclista da rua senta a 0,43)
    return [(q[0], q[1] * k, *q[2:]) for q in p]


@item
def moto():
    """Moto urbana, frente em +z (0,5 x 1): tanque e rabeta na cor da variação."""
    c, dark, steel, black = "main", "#26282c", "#c9cfd5", "#151517"
    p = []
    for z in (-0.36, 0.36):
        p += wheel((0, 0.17, z), 0.17, black, 0.045, steel, spokes=0, hub_r=0.025)
        p += lathe("#8a9099", (0, 0.17, z), [(0, -0.012), (0.075, -0.012), (0.075, 0.012), (0, 0.012)], 12, "x")  # disco
    p += rbox("#9aa1a8", (0, 0.1, -0.01), (0.15, 0.17, 0.24), 0.03)           # motor
    p += rbox("#6e757c", (0, 0.2, 0.05), (0.12, 0.08, 0.1), 0.02)
    p += tube(dark, (0, 0.3, -0.12), (0, 0.45, 0.25), 0.025) + tube(dark, (0, 0.12, 0.13), (0, 0.42, 0.25), 0.022)   # quadro
    for sx in (-1, 1):
        p += tube(steel, (0.06 * sx, 0.6, 0.28), (0.06 * sx, 0.17, 0.37), 0.017)    # garfo
        p += tube(dark, (0.05 * sx, 0.32, -0.08), (0.05 * sx, 0.17, -0.36), 0.015)  # balança
        p += tube("#d4a53a", (0.06 * sx, 0.45, -0.2), (0.05 * sx, 0.24, -0.3), 0.014)   # amortecedor
    p += blob(c, (0, 0.46, 0.1), (0.21, 0.14, 0.3))                         # tanque
    p += blob("main:0.15", (0, 0.5, 0.12), (0.1, 0.05, 0.18))
    p += rbox(black, (0, 0.46, -0.16), (0.18, 0.07, 0.32), 0.03)              # banco
    p += rbox(c, (0, 0.44, -0.37), (0.15, 0.08, 0.16), 0.03, 0.15)            # rabeta
    p += rbox("#b02020", (0, 0.45, -0.455), (0.09, 0.035, 0.02), 0.008)       # lanterna
    p += rbox(c, (0, 0.33, 0.37), (0.1, 0.03, 0.24), 0.012)                   # para-lama da frente
    p += path(dark, [(-0.22, 0.66, 0.24), (-0.1, 0.65, 0.27), (0.1, 0.65, 0.27), (0.22, 0.66, 0.24)], 0.012)   # guidão
    for sx in (-1, 1):
        p += tube(black, (0.17 * sx, 0.658, 0.252), (0.235 * sx, 0.662, 0.235), 0.017)
        p += tube(dark, (0.12 * sx, 0.66, 0.26), (0.15 * sx, 0.76, 0.24), 0.005)
        p += blob(dark, (0.155 * sx, 0.77, 0.24), (0.05, 0.035, 0.012))       # retrovisor
    p += tag(lathe("#fff3c4", (0, 0.57, 0.36), [(0, 0), (0.055, 0), (0.06, 0.03), (0, 0.035)], 10, "z"), "")   # farol
    p += lathe(dark, (0, 0.57, 0.34), [(0.035, 0), (0.06, 0.03)], 10, "z")
    p += tube(steel, (0.1, 0.12, 0.02), (0.11, 0.24, -0.42), 0.025, 0.03)     # escapamento
    return p



# ---------- Quaternius (Ultimate House Interior Pack) ----------
# Colunas: o modelo tem a altura de um andar (1,6) e o jogo estica até a altura da parede.

MARBLE = {"Marble": "main"}
simple("coluna_redonda", "Column_Round2", (0.25, 1.6, 0.25), pack=QUAT, colors=MARBLE)
simple("coluna_classica", "Column_Round3", (0.5, 1.6, 0.5), pack=QUAT, colors=MARBLE)
simple("coluna", "Column_SquareBig", (0.25, 1.6, 0.25), pack=QUAT, colors=MARBLE)


@item
def lustre():
    """Lustre de braços com cúpulas (1 x 1), pendurado: base no teto e fio separados (desce com 9/0)."""
    p = kit("Light_Chandelier", (0.86, 0.55, 0.86), pack=QUAT, colors={"Grey": "main", "Light": "#fff0d0"}, lamp="Light", keep="fit")
    return p + cord(0.53, 0.66, "main:-0.2") + canopy(0.66)



CURTAIN = {"Couch_Blue": "main", "LightMetal": "#5b5f66"}
simple("cortina", "Curtains_Single", (1.0, 1.5, 0.2), wall(0.2), pack=QUAT, colors=CURTAIN, keep="fit")
simple("cortina_dupla", "Curtains_Double", (2.0, 1.5, 0.2), wall(0.2), pack=QUAT, colors=CURTAIN, keep="fit")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, f in ALL.items():
        if len(sys.argv) < 3 or name in sys.argv[2:]:
            save(name, f())
