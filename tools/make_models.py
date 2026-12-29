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


# Cores dos kits trocadas na hora de salvar: o tronco das árvores do Kenney é salmão e, com a
# luz quente da tarde, parecia rosa. Fica marrom de madeira.
RECOLOR = {"#d17c57": "#7a5638", "#d7825b": "#80593a"}


def save(name, *groups):
    groups = [[(RECOLOR.get(p[0], p[0]),) + tuple(p[1:]) for p in g] for g in groups]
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
ALL["pia_banheiro"] = lambda: thin_faucet("bathroomSink", (0.64, 0.96, 0.5), (0, 0, -0.1), {}, 1.75, ("metalLight", "carpetWhite"), 0.1, 0.15)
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


def thin_faucet(name, size, at, colors, keep, faucet_mats, reach, h):
    """Modelo de pia do kit com os detalhes ampliados, mas sem a torneira dele (que engordaria junto):
    no lugar, a torneira fina, onde ficava a original."""
    sink = kit(name, size, at, colors | {m: "TORNEIRA" for m in faucet_mats}, keep=keep)
    old = np.concatenate([q[1] for q in sink if q[0] == "TORNEIRA"])
    lo, hi = old.min(0), old.max(0)
    return [q for q in sink if q[0] != "TORNEIRA"] + faucet((lo[0] + hi[0]) / 2, lo[2] + 0.03, lo[1], reach=reach, h=h)


@item
def pia():
    """Pia de cozinha: cuba do kit, torneira fina de bica alta, e o armário do lado."""
    p = thin_faucet("kitchenSink", (1.0, 0.98, 0.96), (-0.5, 0, 0), KIT, 2.0, ("metalLight", "_defaultMat"), 0.17, 0.26)
    return p + kit("kitchenCabinet", (1.0, 0, 0.96), (0.5, 0, 0), KIT, top=0.845)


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
ALL["pia_quadrada"] = lambda: thin_faucet("bathroomSinkSquare", (0.8, 0.96, 0.56), (0, 0, -0.16), {}, 1.7, ("metalLight",), 0.11, 0.16)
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



# ---------- redondos que eram quadrados ----------

def capsule(color, a, b, r, sides=10):
    """Tubo com as pontas redondas (gomos de boia, pés)."""
    return tube(color, a, b, r, sides=sides) + ball(color, a, r, sides) + ball(color, b, r, sides)


def turn_y(pieces, deg, pivot=(0, 0, 0)):
    """Gira peças em volta do eixo y (graus), passando por pivot."""
    t = np.radians(deg)
    m = np.array([[np.cos(t), 0, np.sin(t)], [0, 1, 0], [-np.sin(t), 0, np.cos(t)]])
    pv = np.array(pivot, float)
    return [(q[0], (q[1] - pv) @ m.T + pv, q[2] @ m.T, *q[3:]) for q in pieces]


def tilt(pieces, deg, axis="z", pivot=(0, 0, 0)):
    """Inclina peças em volta do eixo x ou z (graus), passando por pivot."""
    t = np.radians(deg)
    c, s_ = np.cos(t), np.sin(t)
    m = np.array([[c, -s_, 0], [s_, c, 0], [0, 0, 1]]) if axis == "z" else np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])
    pv = np.array(pivot, float)
    return [(q[0], (q[1] - pv) @ m.T + pv, q[2] @ m.T, *q[3:]) for q in pieces]


def hang_cord(x, y, hang, color=DARK, r=0.009):
    """Fio de uma luminária pendurada em x (vai junto quando ela desce)."""
    return tag(tube(color, (x, y, 0), (x, hang, 0), r, sides=6), group="fio")


@item
def spot_teto():
    """Spot embutido: aro branco rente ao teto e a lente acesa."""
    return tag(lathe("#fff4dc", (0, 0.012, 0), [(0, 0), (0.055, 0), (0.06, 0.012), (0, 0.012)], 14), "lamp") + \
        lathe("#f4f1ea", (0, 0.012, 0), [(0.058, 0), (0.1, 0.008), (0.105, 0.02), (0.1, 0.028), (0, 0.028)], 16) + \
        lathe("#c9ced4", (0, 0.024, 0), [(0.06, 0), (0.05, 0.004)], 14)


@item
def trilho_spots():
    """Trilho com três spots redondos virados para baixo; o do meio é a luz de verdade."""
    p = tag(rbox("main", (0, 0.2, 0), (1.46, 0.035, 0.055), 0.012), group="teto")
    for k, x in enumerate((-0.5, 0.0, 0.5)):
        p += rbox("main", (x, 0.18, 0), (0.05, 0.022, 0.05), 0.01)
        p += tube("main", (x, 0.18, 0), (x, 0.15, 0.0), 0.01, sides=6)
        head = lathe("main", (0, 0, 0), [(0, 0.14), (0.04, 0.14), (0.052, 0.1), (0.052, 0.025), (0.046, 0.02)], 12)
        head += tag(lathe("#fff0d0", (0, 0.02, 0), [(0, 0), (0.046, 0)], 12), "lamp" if k == 1 else "glow")   # lente
        p += [(q[0], q[1] + (x, 0, 0), *q[2:]) for q in tilt(head, 12, "x", (0, 0.15, 0))]
    return p


@item
def pendente_trio():
    """Três cúpulas em fila numa base comprida; cada uma no seu fio (descem juntas com 9/0)."""
    p = tag(rbox(DARK, (0, 0.5, 0), (1.3, 0.035, 0.1), 0.015), group="teto")
    for k, x in enumerate((-0.5, 0.0, 0.5)):
        shade = lathe("main", (x, 0.06, 0), [(0.15, 0), (0.16, 0), (0.15, 0.05), (0.1, 0.13), (0.04, 0.16), (0, 0.16)], 16)
        inner = lathe(WHITE, (x, 0.06, 0), [(0, 0.12), (0.09, 0.1), (0.145, 0)], 16)
        p += shade + inner + tag(ball("#fff0d0", (x, 0.065, 0), 0.05, 8), "lamp" if k == 1 else "glow")
        p += lathe("#d4b24a", (x, 0.215, 0), [(0.03, 0), (0.022, 0.04), (0, 0.04)], 8)
        p += hang_cord(x, 0.25, 0.5)
    return p


@item
def lustre_moderno():
    """Dois anéis de LED, um acima do outro, presos por cabos finos (1 x 1)."""
    p = []
    for R, y, key in ((0.42, 0.07, "lamp"), (0.25, 0.27, "glow")):
        p += ring("main", (0, y + 0.022, 0), R, 0.028, 40, 6, "y")
        p += tag(ring("#fff2dc", (0, y, 0), R, 0.017, 40, 5, "y"), key)
        for k in range(3):
            a = np.radians(k * 120 + (0 if key == "lamp" else 60))
            q = (R * np.sin(a), y + 0.04, R * np.cos(a))
            p += tube("#b8c0c8", q, (q[0] * 0.15, 0.585, q[2] * 0.15), 0.004, sides=4)
    p += tag(lathe("main", (0, 0.6, 0), [(0, 0), (0.09, 0), (0.1, 0.035), (0, 0.035)], 16), group="teto")
    return p


@item
def lustre_roda():
    """Roda de carroça com lampiões na borda, pendurada por correntes (1,25 x 1,25)."""
    wood, dark = "main", DARK
    y = 0.2
    p = ring(wood, (0, y, 0), 0.5, 0.045, 32, 6, "y")
    p += lathe("main:-0.2", (0, y - 0.05, 0), [(0, 0), (0.07, 0), (0.08, 0.05), (0.07, 0.1), (0, 0.1)], 10)   # cubo
    for k in range(8):
        a = np.radians(k * 45 + 22.5)
        p += tube("main:-0.12", (0.06 * np.sin(a), y, 0.06 * np.cos(a)), (0.47 * np.sin(a), y, 0.47 * np.cos(a)), 0.018, sides=6)
    for k in range(4):
        a = np.radians(k * 90 + 45)
        cx, cz = 0.5 * np.sin(a), 0.5 * np.cos(a)
        p += lathe(dark, (cx, y + 0.04, cz), [(0, 0), (0.05, 0), (0.05, 0.015), (0, 0.015)], 8)
        p += tag(lathe("#ffd98a", (cx, y + 0.055, cz), [(0, 0), (0.033, 0), (0.038, 0.06), (0.03, 0.1), (0, 0.1)], 8), "glow")
        p += lathe(dark, (cx, y + 0.155, cz), [(0.042, 0), (0.02, 0.04), (0, 0.045)], 8)
        p += tube(dark, (cx, y + 0.03, cz), (0.02 * np.sin(a), 0.5, 0.02 * np.cos(a)), 0.006, sides=4)   # corrente
    p += tag(ball("#ffd98a", (0, 0.1, 0), 0.055, 8), "lamp")
    p += tube(dark, (0, 0.14, 0), (0, y - 0.05, 0), 0.012, sides=6)
    p += tube(dark, (0, 0.5, 0), (0, 0.58, 0), 0.014, sides=6)
    p += tag(lathe(dark, (0, 0.58, 0), [(0, 0), (0.07, 0), (0.08, 0.03), (0, 0.03)], 10), group="teto")
    return p


@item
def ventilador_teto():
    """Ventilador de 4 pás com a luz em cúpula embaixo (1,5 x 1,5)."""
    steel = "#c9cfd5"
    p = tag(lathe("#fff4dc", (0, 0.02, 0), [(0, 0), (0.07, 0.005), (0.11, 0.035), (0.12, 0.07)], 16), "lamp")
    p += lathe(steel, (0, 0.09, 0), [(0.125, 0), (0.12, 0.01)], 16)
    p += lathe(steel, (0, 0.1, 0), [(0, 0), (0.13, 0), (0.14, 0.05), (0.12, 0.1), (0.05, 0.13), (0, 0.13)], 18)   # motor
    for k in range(4):
        blade = tube(steel, (0.1, 0.16, 0), (0.24, 0.155, 0), 0.012, sides=5)
        blade += pblob("main", (0.48, 0.155, 0), (0.52, 0.016, 0.15), 0, 0, 12)
        p += turn_y(blade, k * 90 + 10)
    p += tube(steel, (0, 0.23, 0), (0, 0.33, 0), 0.02, sides=8)
    p += tag(lathe(steel, (0, 0.33, 0), [(0, 0), (0.06, 0), (0.08, 0.035), (0, 0.035)], 12), group="teto")
    return p


@item
def globo():
    """Globo terrestre de mesa, inclinado no eixo, com meridiano dourado."""
    gold, c = "#d4b24a", (0, 0.2, 0)
    p = lathe("#8a5a2b", (0, 0, 0), [(0, 0), (0.06, 0), (0.06, 0.015), (0.04, 0.03), (0, 0.03)], 14)
    p += tube(gold, (0, 0.03, 0), (0, 0.1, 0), 0.008, sides=6)
    lat = np.radians(np.linspace(-90, 90, 19))
    sphere = lathe("#4f8fd0", (0, 0, 0), [(0.085 * np.cos(t), 0.085 * np.sin(t)) for t in lat], 24)   # esfera lisa
    rng = np.random.default_rng(7)
    for k in range(22):  # continentes: manchas achatadas coladas na superfície
        d = rng.normal(size=3) * (1, 0.6, 1)
        d /= np.linalg.norm(d)
        w = 0.035 + rng.random() * 0.03
        yaw = np.degrees(np.arctan2(d[0], d[2]))
        pitch = -np.degrees(np.arcsin(d[1]))
        sphere += pblob(("#7cb342", "#8bbf52", "#d8c27a")[k % 3], d * 0.081, (w, w * 0.8, 0.014), yaw, pitch, 8)
    sphere += tube(gold, (0, -0.105, 0), (0, 0.105, 0), 0.005, sides=5)
    sphere += ring(gold, (0, 0, 0), 0.098, 0.006, 32, 4, "x")
    return p + [(q[0], q[1] + c, *q[2:]) for q in tilt(sphere, 23.5)]


@item
def fonte():
    """Chafariz redondo de três bacias, com a água caindo em cortina (2 x 2)."""
    stone, light = "main", "main:0.1"
    fall = "#b8e6ff80"
    p = lathe("main:-0.2", (0, 0, 0), [(0, 0), (0.92, 0), (0.92, 0.1), (0, 0.1)], 28)
    p += lathe(stone, (0, 0, 0), [(0.98, 0), (0.98, 0.4), (0.86, 0.4), (0.86, 0.1)], 28)          # mureta
    p += lathe(light, (0, 0.4, 0), [(0.84, 0), (1.0, 0), (1.0, 0.04), (0.84, 0.04)], 28)          # borda
    p += tag(lathe("#4fb3e8", (0, 0.3, 0), [(0, 0), (0.87, 0), (0.87, 0.015), (0, 0.015)], 28), "water")
    p += lathe(stone, (0, 0.1, 0), [(0.14, 0), (0.1, 0.1), (0.09, 0.6), (0.13, 0.72), (0, 0.72)], 12)   # coluna
    p += lathe(stone, (0, 0.82, 0), [(0, 0), (0.12, 0), (0.38, 0.08), (0.42, 0.13), (0.37, 0.13), (0.12, 0.05), (0, 0.05)], 20)  # bacia
    p += tag(lathe("#4fb3e8", (0, 0.935, 0), [(0, 0), (0.37, 0), (0.37, 0.01), (0, 0.01)], 20), "water")
    p += lathe(stone, (0, 0.95, 0), [(0.07, 0), (0.05, 0.12), (0.05, 0.22), (0.08, 0.27), (0, 0.27)], 10)
    p += lathe(stone, (0, 1.2, 0), [(0, 0), (0.06, 0), (0.18, 0.05), (0.2, 0.09), (0.17, 0.09), (0.06, 0.03), (0, 0.03)], 16)
    p += tag(lathe("#4fb3e8", (0, 1.285, 0), [(0, 0), (0.17, 0), (0.17, 0.008), (0, 0.008)], 16), "water")
    p += lathe(stone, (0, 1.29, 0), [(0.03, 0), (0.025, 0.08), (0.045, 0.12), (0, 0.15)], 8)          # pináculo
    p += tag(lathe(fall, (0, 1.42, 0), [(0.02, 0), (0.06, 0.05), (0.1, 0.03), (0.14, -0.05)], 12), "water_glass")   # esguicho
    p += tag(lathe(fall, (0, 0.31, 0), [(0.46, 0), (0.43, 0.3), (0.42, 0.62)], 24), "water_glass")  # cortina de baixo
    p += tag(lathe(fall, (0, 0.95, 0), [(0.22, 0), (0.205, 0.2), (0.2, 0.3)], 16), "water_glass")    # cortina do meio
    return p


@item
def gnomo():
    """Gnomo de jardim: gorro vermelho, barba branca e cinto com fivela (0,5 x 0,5)."""
    skin, beard, hat = "#f2c9a0", "#f4f1ea", "#d32f2f"
    p = []
    for sx in (-1, 1):
        p += pblob("#4a3426", (0.05 * sx, 0.03, 0.025), (0.07, 0.06, 0.11))                 # botas
        p += pblob("main", (0.11 * sx, 0.17, 0.02), (0.05, 0.12, 0.05), 0, -20)             # braços
        p += ball(skin, (0.115 * sx, 0.115, 0.05), 0.025, 6)                                 # mãos
    p += lathe("main", (0, 0.05, 0), [(0, 0), (0.09, 0), (0.1, 0.07), (0.085, 0.16), (0.05, 0.2), (0, 0.2)], 14)   # corpo
    p += ring(DARK, (0, 0.12, 0), 0.093, 0.012, 20, 4, "y")                                  # cinto
    p += rbox("#d4b24a", (0, 0.105, 0.098), (0.035, 0.03, 0.01), 0.004)
    p += ball(skin, (0, 0.28, 0), 0.065, 12)                                                 # cabeça
    p += ball("#e8a07a", (0, 0.275, 0.065), 0.018, 6)                                        # nariz
    for sx in (-1, 1):
        p += ball(EYE, (0.025 * sx, 0.295, 0.057), 0.008, 5)
    p += lathe(beard, (0, 0.17, 0.045), [(0, 0), (0.03, 0.02), (0.055, 0.07), (0.06, 0.1), (0, 0.1)], 12)   # barba (cone para baixo)
    cone = lathe(hat, (0, 0, 0), [(0, 0), (0.075, 0), (0.06, 0.06), (0.035, 0.13), (0.012, 0.19), (0, 0.2)], 12)
    p += [(q[0], q[1] + (0, 0.31, -0.005), *q[2:]) for q in tilt(cone, -12, "x")]
    p += ring(hat, (0, 0.315, -0.005), 0.07, 0.012, 20, 4, "y")
    return p


@item
def flamingo_jardim():
    """Flamingo de plástico espetado no jardim, numa perna só (0,5 x 0,5)."""
    leg, c = "#3a3a3a", "main"
    p = tube(leg, (0, 0, 0), (0, 0.38, -0.01), 0.008, sides=5)
    p += path(leg, [(0, 0.33, -0.01), (0.03, 0.27, 0.04), (0.02, 0.33, 0.07)], 0.007, sides=5)   # a perna dobrada
    p += pblob(c, (0, 0.44, -0.02), (0.13, 0.13, 0.27), 0, 12)                                     # corpo
    p += pblob("main:-0.12", (0, 0.47, -0.17), (0.08, 0.06, 0.1), 0, 25)                          # rabo
    for sx in (-1, 1):
        p += pblob("main:0.08", (0.06 * sx, 0.46, -0.03), (0.03, 0.08, 0.18), 0, 10)             # asas
    p += path(c, [(0, 0.47, 0.09), (0, 0.56, 0.13), (0, 0.63, 0.1), (0, 0.69, 0.11), (0, 0.73, 0.15)], 0.022, 0.018, 8)   # pescoço em S
    p += ball(c, (0, 0.74, 0.16), 0.035, 10)
    p += path("#f4f1ea", [(0, 0.735, 0.19), (0, 0.725, 0.22)], 0.014, 0.011, 6)                   # bico
    p += path(DARK, [(0, 0.725, 0.22), (0, 0.705, 0.235)], 0.011, 0.004, 6)
    for sx in (-1, 1):
        p += ball(EYE, (0.03 * sx, 0.752, 0.17), 0.006, 4)
    return p


@item
def boia_flamingo():
    """Boia de flamingo: anel gordo, asas, pescoço atrás e a cabeça olhando para a frente (1 x 1)."""
    c = "main"
    p = ring(c, (0, 0.11, 0.04), 0.27, 0.11, 32, 10, "y")
    for sx in (-1, 1):
        p += pblob("main:0.18", (0.33 * sx, 0.2, 0.02), (0.08, 0.1, 0.36), 0, -8)                  # asas
    p += pblob("main:-0.08", (0, 0.2, 0.38), (0.22, 0.12, 0.12), 0, -20)                          # rabo
    p += path(c, [(0, 0.15, -0.26), (0, 0.4, -0.3), (0, 0.6, -0.24), (0, 0.76, -0.2)], 0.075, 0.06, 12)   # pescoço
    p += pblob("main:0.08", (0, 0.82, -0.14), (0.15, 0.15, 0.2))                                  # cabeça
    p += path("#f4f1ea", [(0, 0.8, -0.04), (0, 0.78, 0.04)], 0.045, 0.035, 10)                     # bico
    p += path("#2b2b2b", [(0, 0.78, 0.04), (0, 0.73, 0.08)], 0.035, 0.012, 10)
    for sx in (-1, 1):
        p += ball("#ffffff", (0.07 * sx, 0.85, -0.13), 0.022, 8)
        p += ball("#1c1c1e", (0.085 * sx, 0.852, -0.12), 0.011, 6)
    return p


@item
def boia_colchao():
    """Colchão inflável de gomos, com travesseiro mais claro na cabeceira (-z) (1 x 2)."""
    p = []
    zs = np.linspace(-0.45, 0.82, 8)
    for k, z in enumerate(zs):
        p += capsule("main" if k % 2 else "main:-0.08", (-0.34, 0.08, z), (0.34, 0.08, z), 0.08, 12)
    p += capsule("main:0.35", (-0.32, 0.11, -0.72), (0.32, 0.11, -0.72), 0.11, 12)
    p += rbox("main:-0.15", (0, 0.0, 0.18), (0.8, 0.04, 1.55), 0.02)
    return p



# ---------- caixas simples (12 triângulos), para peças repetidas como tijolos ----------

def box(color, center, size):
    """Caixa reta: centro e tamanho. Barata: tijolos, degraus, ripas."""
    c, h = np.array(center, float), np.array(size, float) / 2
    vs, ns = [], []
    for ax in range(3):
        u, w = (ax + 1) % 3, (ax + 2) % 3
        for sd in (-1, 1):
            q = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                v = np.zeros(3)
                v[ax], v[u], v[w] = sd, a, b
                q.append(c + v * h)
            n = np.zeros(3)
            n[ax] = sd
            for t in (q[0], q[1], q[2], q[0], q[2], q[3]):
                vs.append(t)
                ns.append(n)
    v, n = _wind(np.array(vs), np.array(ns))
    return [(color, v, n)]


def scaled(pieces, k, pivot=(0, 0, 0)):
    """Estica peças por k = (x, y, z) em volta de pivot (as normais acompanham)."""
    k, pv = np.array(k, float), np.array(pivot, float)
    return [(q[0], (q[1] - pv) * k + pv, q[2] / k, *q[3:]) for q in pieces]


# ---------- banheiro ----------

CHROME = "#d5dbe0"


def faucet(x, z, y, reach=0.1, h=0.16, r=0.011):
    """Torneira fina de bica curva (cromada), com a alavanca em cima. Base em (x, y, z), bica para +z."""
    p = lathe(CHROME, (x, y, z), [(0, 0), (0.025, 0), (0.024, 0.02), (0.014, 0.03)], 12)
    p += path(CHROME, [(x, y + 0.02, z), (x, y + h, z), (x, y + h + 0.03, z + reach * 0.45), (x, y + h - 0.01, z + reach)], r, sides=8)
    p += tube(CHROME, (x, y + h * 0.7, z), (x, y + h * 0.8, z - 0.06), 0.007, sides=6)   # alavanca
    return p


@item
def gabinete_banheiro():
    """Gabinete de 2 tiles com UMA cuba oval de apoio no meio, torneira fina, portas e gavetas."""
    wood, top, white = "main", "#f2efe8", "#f7f8f9"
    p = box("#3a2e24", (0, 0.04, -0.2), (1.84, 0.08, 0.52))                            # rodapé recuado
    p += rbox(wood, (0, 0.08, -0.2), (1.94, 0.7, 0.58), 0.012)                           # corpo
    p += rbox(top, (0, 0.78, -0.2), (1.98, 0.06, 0.62), 0.01)                            # tampo
    fz = 0.095  # frente do corpo
    for x in (-0.66, 0.66):                                                              # portas
        p += rbox("main:0.08", (x, 0.12, fz), (0.6, 0.62, 0.02), 0.006)
        p += tube(CHROME, (x - 0.24 * np.sign(x), 0.56, fz + 0.025), (x - 0.24 * np.sign(x), 0.68, fz + 0.025), 0.007, sides=6)
    for y in (0.12, 0.44):                                                               # gavetas do meio
        p += rbox("main:0.08", (0, y, fz), (0.66, 0.3, 0.02), 0.006)
        p += tube(CHROME, (-0.1, y + 0.22, fz + 0.025), (0.1, y + 0.22, fz + 0.025), 0.007, sides=6)
    # perfil na ordem base -> lado de fora -> borda -> lado de dentro -> fundo (as faces ficam viradas certo)
    bowl = lathe(white, (0, 0, 0), [(0, 0), (0.14, 0), (0.2, 0.03), (0.215, 0.115), (0.205, 0.125), (0.19, 0.11), (0.15, 0.045), (0, 0.035)], 24)
    bowl += lathe("#9aa3ad", (0, 0.036, 0), [(0, 0), (0.022, 0), (0.022, 0.004), (0, 0.004)], 10)   # ralo
    p += scaled([(q[0], q[1] + (0, 0.84, -0.17), *q[2:]) for q in bowl], (1.2, 1, 0.85), (0, 0.84, -0.17))
    p += faucet(0, -0.42, 0.84, reach=0.13, h=0.2)
    return p


# ---------- escadas com corrimão ----------
# Feitas na altura de um andar (1,6); o jogo estica até a altura da parede.
LEVEL = 1.6
RAIL_H = 0.55     # corrimão acima do degrau
STAIR_BODY = "#ece6da"   # massa clara por baixo; os degraus são da cor da variação


def baluster(at, h, r=0.016, color=DARK):
    return tube(color, at, (at[0], at[1] + h, at[2]), r, sides=6)


def newel(at, h, color="main:-0.2"):
    """Pilar do começo/fim do corrimão, torneado, com bola em cima."""
    x, y, z = at
    return lathe(color, (x, y, z), [(0.04, 0), (0.04, 0.06), (0.03, 0.09), (0.03, h - 0.05), (0.038, h - 0.03), (0, h - 0.03)], 8) + \
        ball(color, (x, y + h, z), 0.035, 8)


def flight(a, b, w, h0, h1, n, rails=(-1, 1), body=STAIR_BODY):
    """Lance reto de a até b (x, z do chão), subindo de h0 a h1 em n degraus, com massa até o chão,
    pisos com bocel, espelhos e corrimão nos lados `rails` (-1 esquerda, 1 direita de quem sobe)."""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    ln = np.linalg.norm(d)
    u = d / ln                       # para onde sobe
    side = np.array([u[1], -u[0]])   # direita de quem sobe... no plano x, z
    step = ln / n
    p = []
    tops = []
    for k in range(n):
        hk = h0 + (h1 - h0) * (k + 1) / n
        m = a + u * step * (k + 0.5)
        along_x = abs(u[0]) > 0.5
        sz = (step, hk, w) if along_x else (w, hk, step)
        p += box(body, (m[0], hk / 2, m[1]), sz)
        nose = m - u * 0.012
        tsz = (step + 0.02, 0.035, w + 0.02) if along_x else (w + 0.02, 0.035, step + 0.02)
        p += rbox("main", (nose[0], hk - 0.005, nose[1]), tsz, 0.012)                      # piso com bocel
        tops.append((m, hk))
    for sgn in rails:
        off = side * sgn * (w / 2 - 0.05)
        posts = []
        for k, (m, hk) in enumerate(tops):
            q = m + off
            p += baluster((q[0], hk + 0.03, q[1]), RAIL_H - 0.03)
            posts.append((q[0], hk + RAIL_H, q[1]))
        s0 = a + off + u * step * 0.1
        s1 = tops[-1][0] + off + u * step * 0.4
        if h0 == 0:  # pilar no pé da escada
            p += newel((s0[0], 0, s0[1]), RAIL_H + (h1 - h0) / n + 0.1)
        first = (s0[0], h0 + (h1 - h0) / n + RAIL_H + 0.05, s0[1])
        last = (s1[0], h1 + RAIL_H + 0.01, s1[1])
        p += tube("main:-0.2", first, last, 0.025, sides=8)                                    # corrimão
    return p


def landing(center, size, h, body=STAIR_BODY):
    x, z = center
    return box(body, (x, h / 2, z), (size[0], h, size[1])) + rbox("main", (x, h - 0.005, z), (size[0] + 0.02, 0.035, size[1] + 0.02), 0.012)


def landing_rail(pts, h):
    """Guarda-corpo em volta do patamar, pelos pontos (x, z)."""
    p = []
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        n = max(2, int(np.hypot(x1 - x0, z1 - z0) / 0.16))
        for k in range(n + 1):
            t = k / n
            p += baluster((x0 + (x1 - x0) * t, h + 0.03, z0 + (z1 - z0) * t), RAIL_H - 0.03)
        p += tube("main:-0.2", (x0, h + RAIL_H + 0.01, z0), (x1, h + RAIL_H + 0.01, z1), 0.025, sides=8)
    p += newel((pts[0][0], h, pts[0][1]), RAIL_H + 0.06) + newel((pts[-1][0], h, pts[-1][1]), RAIL_H + 0.06)
    return p


@item
def escada():
    """1 x 3: sobe da frente (+z) para trás, corrimão dos dois lados."""
    return flight((0, 1.5), (0, -1.5), 0.92, 0, LEVEL, 10)


@item
def escada_l():
    """2 x 2: sobe pela esquerda, patamar no fundo e vira para a direita."""
    H = LEVEL
    p = flight((-0.5, 1.0), (-0.5, 0.0), 0.92, 0, H * 0.45, 5, rails=(-1, 1))
    p += landing((-0.5, -0.5), (0.96, 0.96), H * 0.5)
    p += flight((0.0, -0.5), (1.0, -0.5), 0.92, H * 0.5, H, 5, rails=(1,))
    p += landing_rail([(-0.96, 0.0), (-0.96, -0.96), (0.0, -0.96)], H * 0.5)
    return p


@item
def escada_u():
    """2 x 3: sobe pela esquerda até o patamar do fundo e volta pela direita."""
    H = LEVEL
    p = flight((-0.5, 1.5), (-0.5, -0.5), 0.92, 0, H * 0.47, 6, rails=(-1,))
    p += landing((0, -1.0), (1.96, 0.96), H * 0.5)
    p += flight((0.5, -0.5), (0.5, 1.5), 0.92, H * 0.5, H, 6, rails=(-1,))
    p += landing_rail([(-0.96, -0.5), (-0.96, -1.46), (0.96, -1.46), (0.96, -0.5)], H * 0.5)
    return p


def wedge(color, r0, r1, a0, a1, y, t, seg=4):
    """Degrau em fatia (de r0 a r1, ângulos a0..a1 em radianos), espessura t, em cima em y."""
    angs = np.linspace(a0, a1, seg + 1)
    outer = [(r1 * np.sin(a), r1 * np.cos(a)) for a in angs]
    inner = [(r0 * np.sin(a), r0 * np.cos(a)) for a in angs[::-1]]
    poly = outer + inner
    vs, ns = [], []
    for yy, ny in ((y, 1), (y - t, -1)):            # tampa e fundo (leque a partir do 1º ponto interno)
        c = np.array([np.mean([q[0] for q in poly]), yy, np.mean([q[1] for q in poly])])
        for (x0, z0), (x1, z1) in zip(poly, poly[1:] + poly[:1]):
            for v in (c, (x0, yy, z0), (x1, yy, z1)):
                vs.append(v)
                ns.append((0, ny, 0))
    for (x0, z0), (x1, z1) in zip(poly, poly[1:] + poly[:1]):   # lados
        n = np.array([z1 - z0, 0, -(x1 - x0)])
        n /= np.linalg.norm(n) + 1e-12
        c = np.array([np.mean([q[0] for q in poly]), 0, np.mean([q[1] for q in poly])])
        if n.dot(np.array([(x0 + x1) / 2, 0, (z0 + z1) / 2]) - c) < 0:
            n = -n
        q = [(x0, y, z0), (x1, y, z1), (x1, y - t, z1), (x0, y - t, z0)]
        for v in (q[0], q[1], q[2], q[0], q[2], q[3]):
            vs.append(v)
            ns.append(n)
    v, n = _wind(np.array(vs, float), np.array(ns, float))
    return [(color, v, n)]


@item
def escada_caracol():
    """2 x 2: degraus em fatia em volta do mastro, guarda-corpo e corrimão em espiral."""
    H, n = LEVEL, 12
    p = lathe("main:-0.25", (0, 0, 0), [(0.07, 0), (0.06, 0.04), (0.06, H + 0.55), (0.075, H + 0.6), (0, H + 0.6)], 10)   # mastro
    p += lathe("main:-0.25", (0, 0, 0), [(0, 0), (0.18, 0), (0.18, 0.03), (0, 0.03)], 12)       # base
    rail = []
    for k in range(n):
        a0 = 2 * np.pi * k / n
        a1 = a0 + 2 * np.pi / n * 1.04
        hk = (k + 1) * H / n
        p += wedge("main" if k % 2 == 0 else "main:0.06", 0.06, 0.94, a0, a1, hk, 0.04)
        for f in (0.25, 0.75):
            a = a0 + (a1 - a0) * f
            q = (0.9 * np.sin(a), hk, 0.9 * np.cos(a))
            p += baluster(q, RAIL_H, 0.012)
            rail.append((q[0], hk + RAIL_H + (H / n) * (f - 0.5), q[2]))
    p += path("main:-0.25", rail, 0.022, sides=6)                                                  # corrimão em espiral
    return p


# ---------- área gourmet ----------
BRICK_ROWS = 0.077    # altura de uma fiada (tijolo + rejunte)
BRICK_W = 0.21
MORTAR = "#d8cfc2"
GRANITE = "accent#6a6f78"
WOOD_DOOR = "#8a5a2b"


def brickwork(x0, x1, y0, y1, z, face="z", depth_at=0.0, hole=None):
    """Tijolos à vista numa face: em z (frente, de x0 a x1) ou em x (lado, de x0 a x1 = z0..z1, na
    posição depth_at). Fiadas desencontradas, com tons levemente diferentes."""
    p = []
    rows = int((y1 - y0) / BRICK_ROWS)
    tones = ("main", "main:-0.07", "main:0.05", "main:-0.03")
    k = 0
    for r in range(rows):
        y = y0 + BRICK_ROWS * (r + 0.5)
        x = x0 - (BRICK_W / 2 if r % 2 else 0)
        while x < x1 - 0.01:
            a, b = max(x, x0) + 0.006, min(x + BRICK_W, x1) - 0.006
            in_hole = hole is not None and a < hole[1] and b > hole[0] and y + BRICK_ROWS / 2 > hole[2] and y - BRICK_ROWS / 2 < hole[3]
            if b - a > 0.02 and not in_hole:
                tone = tones[(k * 7 + r * 3) % 4]
                if face == "z":
                    p += box(tone, ((a + b) / 2, y, z), (b - a, BRICK_ROWS - 0.012, 0.03))
                else:
                    p += box(tone, (depth_at, y, (a + b) / 2), (0.03, BRICK_ROWS - 0.012, b - a))
            x += BRICK_W
            k += 1
    return p


def brick_counter(w, top=0.84, back=-0.25, front=0.45, hole=None, hole_depth=0.3):
    """Bancada de tijolo (largura w, de back a front em z) com tampo de granito na cor de detalhe.
    hole = (x0, x1, y0, y1): vão na frente (frigobar), com hole_depth de fundo."""
    h = top - 0.04
    d = front - back
    zc = (front + back) / 2
    if hole is None:
        p = box(MORTAR, (0, h / 2, zc), (w - 0.02, h, d - 0.02))                          # rejunte por baixo
    else:
        x0, x1, y0, y1 = hole
        zb = front - hole_depth                                                          # fundo do vão
        p = box(MORTAR, (0, h / 2, (back + zb) / 2), (w - 0.02, h, zb - back))
        fd, fz = front - zb - 0.01, (zb + front - 0.01) / 2
        for bx0, bx1, by0, by1 in ((-w / 2 + 0.01, x0, 0, h), (x1, w / 2 - 0.01, 0, h), (x0, x1, 0, y0), (x0, x1, y1, h)):
            if bx1 - bx0 > 0.001 and by1 - by0 > 0.001:
                p += box(MORTAR, ((bx0 + bx1) / 2, (by0 + by1) / 2, fz), (bx1 - bx0, by1 - by0, fd))
    p += brickwork(-w / 2, w / 2, 0, h, front - 0.015, hole=hole)
    for sx in (-1, 1):
        p += brickwork(back, front, 0, h, None, face="x", depth_at=sx * (w / 2 - 0.015))
    p += rbox(GRANITE, (0, h, zc + 0.02), (w + 0.04, 0.04, d + 0.06), 0.008)
    return p


def wood_door(x, w, h, z=0.47, y0=0.1):
    """Portinha de ripas de madeira com puxador."""
    p = rbox(WOOD_DOOR, (x, y0, z - 0.012), (w, h, 0.025), 0.006)
    for k in range(4):
        p += box("#6f4722", (x - w / 2 + w * (k + 0.5) / 4 + w / 8, y0 + h / 2, z + 0.002), (0.008, h - 0.04, 0.006))
    p += tube(DARK, (x + w * 0.36, y0 + h * 0.55, z + 0.02), (x + w * 0.36, y0 + h * 0.8, z + 0.02), 0.008, sides=6)
    return p


@item
def bancada_gourmet():
    return brick_counter(0.95) + wood_door(0, 0.6, 0.5)


@item
def bancada_gourmet_dupla():
    p = brick_counter(1.95) + wood_door(-0.48, 0.7, 0.5) + wood_door(0.48, 0.7, 0.5)
    p += rbox("#b9824f", (0.45, 0.84, 0.05), (0.42, 0.03, 0.28), 0.01)                        # tábua de corte
    p += box("#c9cfd5", (0.42, 0.875, 0.02), (0.18, 0.004, 0.025)) + rbox(DARK, (0.56, 0.872, 0.02), (0.09, 0.012, 0.022), 0.004)   # faca
    return p


@item
def pia_gourmet():
    p = brick_counter(1.95) + wood_door(-0.48, 0.7, 0.5) + wood_door(0.48, 0.7, 0.5)
    p += rbox("#c4ccd4", (-0.4, 0.835, 0.1), (0.72, 0.012, 0.5), 0.01)                        # borda da cuba
    p += rbox("#7d858e", (-0.4, 0.842, 0.1), (0.6, 0.006, 0.38), 0.03)                        # fundo (parece fundo)
    p += lathe("#4b525b", (-0.4, 0.846, 0.1), [(0, 0), (0.025, 0), (0, 0.002)], 8)           # ralo
    # torneira gourmet: alta, de bica em arco, com a mola na ducha
    p += lathe(CHROME, (-0.4, 0.84, -0.18), [(0, 0), (0.03, 0), (0.026, 0.03), (0.016, 0.04)], 12)
    p += path(CHROME, [(-0.4, 0.86, -0.18), (-0.4, 1.2, -0.18), (-0.4, 1.3, -0.1), (-0.4, 1.28, 0.0), (-0.4, 1.12, 0.06)], 0.015, sides=8)
    for k in range(10):
        p += ring(DARK, (-0.4, 0.9 + k * 0.026, -0.18), 0.024, 0.005, 10, 4, "y")            # mola
    p += lathe(CHROME, (-0.4, 1.05, 0.06), [(0, 0), (0.025, 0), (0.022, 0.07), (0.016, 0.08)], 10)   # ducha
    p += tube(CHROME, (-0.4, 0.96, -0.18), (-0.33, 1.0, -0.18), 0.007, sides=6)
    return p


@item
def frigobar_gourmet():
    """Frigobar de porta de vidro embutido num vão da bancada, com latas e garrafas aparecendo."""
    x0, x1, y0, y1 = -0.36, 0.36, 0.08, 0.74
    p = brick_counter(0.95, hole=(x0, x1, y0, y1), hole_depth=0.32)
    zb, fz = 0.45 - 0.32, 0.45
    steel, inside = "#cfd6dd", "#3a4a58"
    p += box(inside, (0, (y0 + y1) / 2, zb + 0.005), (x1 - x0, y1 - y0, 0.01))                  # fundo
    for sx in (-1, 1):                                                                            # laterais
        p += box(steel, (sx * (x1 - 0.005), (y0 + y1) / 2, (zb + fz) / 2), (0.01, y1 - y0, fz - zb))
    for yy in (y0 + 0.005, y1 - 0.005):
        p += box(steel, (0, yy, (zb + fz) / 2), (x1 - x0, 0.01, fz - zb))
    p += box("#9aa3ad", (0, 0.4, (zb + fz) / 2), (x1 - x0 - 0.02, 0.012, fz - zb - 0.02))        # prateleira
    cans = ("#c0392b", "#f1c40f", "#27ae60", "#2e86c1", "#e67e22")
    for k, c in enumerate(cans):
        x = -0.24 + k * 0.12
        for zz in (0.22, 0.34):
            p += lathe(c, (x, y0 + 0.01, zz), [(0, 0), (0.03, 0), (0.03, 0.11), (0.024, 0.12), (0, 0.12)], 8)
        g = "#3f6b2a" if k % 2 else "#7a4a22"
        p += lathe(g, (x, 0.406, 0.3), [(0, 0), (0.03, 0), (0.03, 0.15), (0.013, 0.21), (0.011, 0.27), (0, 0.27)], 8)
    p += rbox(steel, (0, y0 - 0.02, fz + 0.005), (x1 - x0 + 0.06, 0.03, 0.03), 0.006)            # moldura
    p += rbox(steel, (0, y1 - 0.01, fz + 0.005), (x1 - x0 + 0.06, 0.03, 0.03), 0.006)
    for sx in (-1, 1):
        p += rbox(steel, (sx * (x1 + 0.015), y0 - 0.02, fz + 0.005), (0.03, y1 - y0 + 0.04, 0.03), 0.006)
    p += box("#bfe0ee40", (0, (y0 + y1) / 2, fz + 0.01), (x1 - x0, y1 - y0, 0.008))              # vidro
    p += tube("#8a929c", (0.3, 0.25, fz + 0.04), (0.3, 0.6, fz + 0.04), 0.012, sides=6)        # puxador
    return p


@item
def forno_pizza():
    """Forno a lenha: base de tijolo, cúpula redonda, boca em arco com o fogo aceso e chaminé."""
    p = tag(pblob("#ff9a3a", (0, 0.92, 0.12), (0.26, 0.08, 0.12)), "lamp")                    # fogo (a luz)
    p += brick_counter(0.95)
    dome = lathe("main", (0, 0, 0), [(0.42 * np.cos(t), 0.4 * np.sin(t)) for t in np.radians(np.linspace(0, 90, 8))], 18)
    p += [(q[0], q[1] + (0, 0.84, 0.0), *q[2:]) for q in dome]
    p += [(q[0], q[1] + (0, 0.84, 0.0), *q[2:]) for q in ring("main:-0.08", (0, 0.0, 0), 0.42, 0.03, 24, 5, "y")]
    arch = ring("main:-0.25", (0, 0, 0), 0.17, 0.045, 16, 6, "z")
    cut = [(c, v[np.repeat(v.reshape(-1, 3, 3)[:, :, 1].min(1) > -0.01, 3)], n[np.repeat(v.reshape(-1, 3, 3)[:, :, 1].min(1) > -0.01, 3)]) for c, v, n in arch]
    p += [(c, v + (0, 0.86, 0.39), n) for c, v, n in cut]                                       # arco da boca
    half = lathe("#1d1d1d", (0, 0, 0), [(0, -0.005), (0.15, -0.005), (0.15, 0.005), (0, 0.005)], 16, "z")
    half = [(c, v[np.repeat(v.reshape(-1, 3, 3)[:, :, 1].min(1) > -0.001, 3)], n[np.repeat(v.reshape(-1, 3, 3)[:, :, 1].min(1) > -0.001, 3)]) for c, v, n in half]
    p += [(c, v + (0, 0.86, 0.385), n) for c, v, n in half]
    p += lathe("main:-0.2", (0, 1.15, -0.12), [(0.09, 0), (0.08, 0.5), (0.1, 0.5), (0.1, 0.56), (0, 0.56)], 8)   # chaminé
    p += rbox("#8a5a2b", (0.33, 0.86, 0.1), (0.05, 0.02, 0.4), 0.008)                         # pá de pizza
    p += lathe("#c9a574", (0.33, 0.86, 0.36), [(0, 0), (0.1, 0), (0.1, 0.012), (0, 0.012)], 12)
    return p


def grill(x, w, z0=-0.2, z1=0.35, y=0.95):
    """Grelha de varetas, carvão em brasa e linguiças."""
    p = []
    for k in range(int(w / 0.045)):
        xx = x - w / 2 + 0.02 + k * 0.045
        p += tube("#3a3a3a", (xx, y, z0), (xx, y, z1), 0.005, sides=4)
    for zz in (z0, z1):
        p += tube("#3a3a3a", (x - w / 2, y, zz), (x + w / 2, y, zz), 0.008, sides=4)
    rng = np.random.default_rng(3)
    for k in range(14):
        cx, cz = x + (rng.random() - 0.5) * (w - 0.1), z0 + 0.05 + rng.random() * (z1 - z0 - 0.1)
        p += tag(pblob("#e8572a" if k % 3 else "#ffb340", (cx, 0.865, cz), (0.07, 0.035, 0.06), rng.random() * 90, sides=6), "glow")
    for k, (dx, dz) in enumerate(((-0.12, 0.05), (0.0, 0.12), (0.12, 0.0))):
        p += capsule("#8e3b2a", (x + dx - 0.08, y + 0.02, z0 + 0.25 + dz), (x + dx + 0.08, y + 0.02, z0 + 0.25 + dz), 0.022, 8)
    return p


def bbq_tower(x, w):
    """Laterais e fundo de tijolo acima da bancada, coifa em pirâmide e chaminé."""
    p = box("#3a3a3a", (x, 0.86, 0.08), (w - 0.1, 0.03, 0.6))                                 # fundo do braseiro
    p += brickwork(x - w / 2, x + w / 2, 0.84, 1.3, -0.24)                                       # fundo
    for sx in (-1, 1):
        p += box(MORTAR, (x + sx * (w / 2 - 0.04), 1.07, 0.08), (0.08, 0.46, 0.64))
        p += brickwork(-0.2, 0.4, 0.84, 1.3, None, face="x", depth_at=x + sx * (w / 2 - 0.005))
    p += box(MORTAR, (x, 1.07, -0.24), (w, 0.46, 0.06))
    # coifa: pirâmide de 4 lados (lathe de 4 lados girada 45°), achatada na profundidade
    hood = turn_y(lathe("main:-0.12", (0, 0, 0), [(0.7, 0), (0.7, 0.06), (0.22, 0.34), (0, 0.34)], 4), 45)
    hood = scaled(hood, (w / 0.99, 1, 0.66 / 0.99))
    p += [(q[0], q[1] + (x, 1.3, 0.05), *q[2:]) for q in hood]
    p += box("main:-0.12", (x, 1.95, -0.08), (0.34, 0.9, 0.3))                                   # chaminé
    p += rbox("main:-0.3", (x, 2.4, -0.08), (0.42, 0.05, 0.38), 0.01)
    return p


@item
def churrasqueira():
    return brick_counter(0.95) + bbq_tower(0, 0.95) + grill(0, 0.7) + wood_door(0, 0.6, 0.5)


@item
def churrasqueira_grande():
    p = brick_counter(1.95) + bbq_tower(-0.48, 0.95) + grill(-0.48, 0.7)
    p += wood_door(-0.48, 0.7, 0.5) + wood_door(0.48, 0.7, 0.5)
    p += rbox("#b9824f", (0.5, 0.84, 0.05), (0.46, 0.03, 0.3), 0.01)                          # tábua
    p += rbox("#c4ccd4", (0.5, 0.875, 0.05), (0.3, 0.01, 0.2), 0.01)                          # travessa
    return p


# ---------- passo 4: sala, banheiro, lazer, bichos, área externa e jardim ----------

def moved(pieces, d):
    d = np.array(d, float)
    return [(q[0], q[1] + d, *q[2:]) for q in pieces]


def _tone(hexc, t):
    c = np.array([int(hexc[i:i + 2], 16) for i in (1, 3, 5)]) / 255
    c = c + (1 - c) * t if t >= 0 else c * (1 + t)
    return "#" + "".join("%02x" % int(round(x * 255)) for x in np.clip(c, 0, 1))


def fixed_colors(pieces, main, accent=None):
    """Troca "main"/"accent" por cores fixas (o bicho da gaiola não muda com a cor da gaiola)."""
    out = []
    for q in pieces:
        c = q[0]
        if c.startswith("main"):
            c = _tone(main, float(c[5:]) if ":" in c else 0.0)
        elif c.startswith("accent"):
            c = accent or (c[6:] if c.startswith("accent#") else main)
        out.append((c, *q[1:]))
    return out


def keep_above(pieces, y, eps=1e-3):
    """Só os triângulos acima de y (meio cilindro, arco de porta)."""
    out = []
    for q in pieces:
        v, n = q[1].reshape(-1, 3, 3), q[2].reshape(-1, 3, 3)
        m = v[:, :, 1].min(1) >= y - eps
        out.append((q[0], v[m].reshape(-1, 3), n[m].reshape(-1, 3), *q[3:]))
    return out


def extrude(color, poly, z0, z1):
    """Prisma: polígono convexo [(x, y)] no plano xy, de z0 a z1 (frontões, cunhas)."""
    poly = [np.array(q, float) for q in poly]
    c = np.mean(poly, 0)
    vs, ns = [], []
    ring_ = list(zip(poly, poly[1:] + poly[:1]))
    for z, nz in ((z0, -1), (z1, 1)):
        for a, b in ring_:
            for q in (c, a, b):
                vs.append((q[0], q[1], z))
                ns.append((0, 0, nz))
    for a, b in ring_:
        e = b - a
        n = np.array([e[1], -e[0], 0.0])
        n /= np.linalg.norm(n) + 1e-12
        if n[:2].dot((a + b) / 2 - c) < 0:
            n = -n
        for q, z in ((a, z0), (b, z0), (b, z1), (a, z0), (b, z1), (a, z1)):
            vs.append((q[0], q[1], z))
            ns.append(n)
    v, n = _wind(np.array(vs, float), np.array(ns, float))
    return [(color, v, n)]


def plank(color, x, a, b, w, t, r=0.0):
    """Tábua inclinada de a = (y, z) até b, largura w em x e espessura t."""
    (y0, z0), (y1, z1) = a, b
    ln = np.hypot(y1 - y0, z1 - z0)
    deg = np.degrees(np.arctan2(y0 - y1, z1 - z0))
    p = rbox(color, (0, -t / 2, 0), (w, t, ln + t), r) if r else box(color, (0, 0, 0), (w, t, ln + t))
    return moved(tilt(p, deg, "x"), (x, (y0 + y1) / 2, (z0 + z1) / 2))


def disc(color, at, r, t, axis="y", sides=16):
    """Disco (cilindro baixo) começando em at, de espessura t no eixo."""
    return lathe(color, at, [(0, 0), (r, 0), (r, t), (0, t)], sides, axis)


# ---------- sala ----------

@item
def piano():
    """Piano de armário (2 x 1): teclado na frente, estante com partitura, pedais, castiçal e banqueta."""
    m, keys, black, gold = "main", "#f6f4ee", "#1a1a1c", "#c9a23a"
    p = rbox("main:-0.3", (0, 0, -0.24), (1.94, 0.08, 0.42), 0.01)
    p += rbox(m, (0, 0.08, -0.24), (1.96, 0.98, 0.44), 0.02)
    p += rbox("main:0.08", (0, 1.06, -0.24), (2.0, 0.04, 0.48), 0.012)              # tampa
    p += rbox("main:0.06", (0, 0.16, -0.02), (1.5, 0.38, 0.02), 0.01)                # almofadas da frente
    p += rbox("main:0.06", (0, 0.84, -0.02), (1.6, 0.18, 0.02), 0.01)
    for sx in (-1, 1):
        p += rbox(m, (0.93 * sx, 0.6, 0.1), (0.1, 0.16, 0.36), 0.015)                # braços do teclado
        p += lathe(m, (0.9 * sx, 0.08, 0.21), [(0.03, 0), (0.035, 0.05), (0.045, 0.3), (0.03, 0.48), (0.04, 0.52), (0, 0.52)], 10)
        p += rbox("main:-0.2", (0.9 * sx, 0, 0.2), (0.1, 0.08, 0.14), 0.01)
    p += rbox(m, (0, 0.6, 0.1), (1.78, 0.08, 0.36), 0.01)                            # base do teclado
    p += rbox(m, (0, 0.68, -0.0), (1.72, 0.1, 0.07), 0.01)                           # tampa do teclado (aberta)
    kw = 1.64 / 52
    for i in range(52):
        x = -0.82 + kw * (i + 0.5)
        p += box(keys, (x, 0.695, 0.16), (kw - 0.003, 0.03, 0.22))
        if i % 7 in (0, 1, 3, 4, 5) and i < 51:
            p += box(black, (x + kw / 2, 0.72, 0.11), (kw * 0.55, 0.03, 0.13))
    desk = rbox("main:-0.1", (0, 0, 0), (0.8, 0.26, 0.03), 0.008)                     # estante
    desk += box(keys, (-0.15, 0.14, 0.02), (0.26, 0.2, 0.004)) + box("#ece8dc", (0.13, 0.14, 0.02), (0.26, 0.2, 0.004))
    for k in range(5):
        for x in (-0.15, 0.13):
            desk += box("#8a8a8a", (x, 0.08 + k * 0.025, 0.023), (0.2, 0.003, 0.002))
    p += moved(tilt(desk, -12, "x"), (0, 0.8, -0.01))
    for x in (-0.06, 0, 0.06):                                                        # pedais
        p += tube(gold, (x, 0.1, 0.17), (x, 0.09, 0.27), 0.012, sides=6)
    p += lathe(gold, (0.7, 1.1, -0.24), [(0.05, 0), (0.05, 0.01), (0.012, 0.03), (0.012, 0.12), (0.03, 0.14), (0, 0.14)], 10)   # castiçal
    p += lathe("#f4f1ea", (0.7, 1.24, -0.24), [(0, 0), (0.016, 0), (0.016, 0.1), (0, 0.1)], 8)
    p += tag(pblob("#ffcc66", (0.7, 1.36, -0.24), (0.018, 0.035, 0.018)), "glow")
    p += moved(turn_y(lathe("#6b3e26", (0, 0, 0), [(0.08, 0), (0.08, 0.02), (0.02, 0.22), (0, 0.22)], 4), 45), (-0.6, 1.1, -0.24))   # metrônomo
    p += tube(gold, (-0.6, 1.14, -0.17), (-0.57, 1.3, -0.17), 0.004, sides=4)
    p += rbox("#3a2a2a", (0, 0.44, 0.36), (0.8, 0.06, 0.26), 0.02)                    # banqueta
    for sx in (-1, 1):
        for sz in (-1, 1):
            p += lathe(m, (0.34 * sx, 0, 0.36 + 0.09 * sz), [(0.02, 0), (0.025, 0.2), (0.02, 0.44), (0, 0.44)], 8)
    p += rbox(m, (0, 0.38, 0.36), (0.76, 0.06, 0.22), 0.01)
    return p


def fish(color, at, d=1, s=1.0):
    """Peixinho de lado (d = 1 olha para +x)."""
    x, y, z = at
    p = pblob(color, at, (0.11 * s, 0.06 * s, 0.035 * s))
    p += blob(color, (x - d * 0.07 * s, y, z), (0.04 * s, 0.065 * s, 0.01), sides=6)
    p += blob(color, (x - d * 0.01 * s, y + 0.032 * s, z), (0.045 * s, 0.025 * s, 0.008), sides=5)
    for sz in (-1, 1):
        p += ball(EYE, (x + d * 0.033 * s, y + 0.008 * s, z + sz * 0.016 * s), 0.007 * s, 5)
    return p


def seaweed(color, x, z, h, y0, seed):
    rng = np.random.default_rng(seed)
    pts = [(x + 0.03 * np.sin(k * 1.3 + seed), y0 + h * k / 5, z + 0.01 * np.cos(k + seed)) for k in range(6)]
    p = path(color, pts, 0.012, 0.004, 5)
    for k in range(1, 5):
        px, py, pz = pts[k]
        p += blob(color, (px + 0.025 * (-1) ** k, py, pz), (0.05, 0.02, 0.012), 0, 0, 5)
    return p


@item
def aquario():
    """Aquário de 2 x 1 num móvel: cascalho, pedras, baú, algas, peixinhos e tampa com luz."""
    m, dark, steel = "main", "#2b2d33", "#cfd6dc"
    p = rbox("main:-0.4", (0, 0, 0), (1.8, 0.06, 0.58), 0.005)
    p += rbox(m, (0, 0.02, 0), (1.84, 0.58, 0.62), 0.015)
    p += rbox("main:0.08", (0, 0.58, 0), (1.9, 0.04, 0.66), 0.01)
    for sx in (-1, 1):
        p += rbox("main:-0.08", (0.45 * sx, 0.08, 0.31), (0.86, 0.46, 0.02), 0.008)
        p += tube(steel, (0.07 * sx, 0.24, 0.335), (0.07 * sx, 0.44, 0.335), 0.008, sides=6)
    y0, y1 = 0.62, 1.22
    p += box(dark, (0, y0 + 0.015, 0), (1.8, 0.03, 0.6))
    for sx in (-1, 1):
        for sz in (-1, 1):
            p += box(dark, (0.885 * sx, (y0 + y1) / 2, 0.285 * sz), (0.03, y1 - y0, 0.03))
    p += box("#d8c39a", (0, y0 + 0.055, 0), (1.74, 0.05, 0.54))                       # cascalho
    rng = np.random.default_rng(5)
    for k in range(40):
        p += blob(("#e6d3ab", "#c9b088", "#b59a74", "#efe3c8")[k % 4], (rng.uniform(-0.82, 0.82), y0 + 0.08, rng.uniform(-0.24, 0.24)),
                  (0.04, 0.02, 0.035), rng.random() * 180, sides=5)
    p += pblob("#8e9399", (0.5, y0 + 0.12, -0.1), (0.26, 0.16, 0.18), 20)               # pedras
    p += pblob("#7d8187", (0.66, y0 + 0.1, 0.04), (0.14, 0.1, 0.12), -30)
    p += rbox("#7a4a2a", (-0.4, y0 + 0.07, 0.02), (0.22, 0.1, 0.14), 0.01)               # baú
    p += keep_above(lathe("#8a5a32", (-0.51, y0 + 0.17, 0.02), [(0, 0), (0.07, 0), (0.07, 0.22), (0, 0.22)], 12, "x"), y0 + 0.17)
    p += box("#c9a23a", (-0.4, y0 + 0.17, 0.092), (0.03, 0.05, 0.008))
    for k, (x, z, h, c) in enumerate(((-0.75, -0.15, 0.42, "#3f9a4a"), (-0.66, -0.2, 0.3, "#4caf50"), (0.75, -0.18, 0.46, "#2e7d32"),
                                      (0.2, -0.2, 0.28, "#4caf50"), (-0.1, -0.22, 0.36, "#3f9a4a"), (0.4, -0.22, 0.22, "#66bb6a"))):
        p += seaweed(c, x, z, h, y0 + 0.07, k + 3)
    for c, at, d in (("#ff8a3d", (-0.2, 0.95, 0.05), 1), ("#f4d03f", (0.3, 1.02, -0.05), -1), ("#4fc3f7", (0.0, 0.84, 0.1), 1),
                     ("#e53935", (-0.55, 1.06, -0.02), -1)):
        p += fish(c, at, d)
    for k in range(7):                                                                  # bolhas
        p += ball("#e8f8ffaa", (-0.66 + 0.01 * np.sin(k * 2), y0 + 0.18 + k * 0.07, 0.15), 0.008 + 0.002 * (k % 3), 5)
    p += tag(box("#5fb4e044", (0, (y0 + 0.08 + 1.17) / 2, 0), (1.74, 1.17 - y0 - 0.08, 0.54)), "water_glass")
    p += rbox(dark, (0, 1.215, 0), (1.82, 0.05, 0.62), 0.01)                           # tampa (1,265)
    p += tag(box("#e8f8ff", (0, 1.21, 0), (1.6, 0.01, 0.3)), "glow")
    return p


@item
def relogio_pendulo():
    """Relógio de chão (0,5 x 0,5): porta de vidro com pêndulo e pesos, mostrador com moldura dourada."""
    m, gold, glass = "main", "#c9a23a", "#d8eef844"
    p = rbox("main:-0.15", (0, 0, 0), (0.44, 0.16, 0.36), 0.012)
    p += rbox(m, (0, 0.16, 0), (0.36, 0.88, 0.3), 0.01)
    p += rbox("main:-0.1", (0, 0.14, 0), (0.4, 0.04, 0.34), 0.008)
    fz = 0.15
    p += box("#2a2015", (0, 0.61, fz - 0.002), (0.24, 0.72, 0.004))
    for sx in (-1, 1):
        p += rbox("main:0.1", (0.13 * sx, 0.24, fz), (0.03, 0.74, 0.02), 0.005)
    for yy in (0.23, 0.95):
        p += rbox("main:0.1", (0, yy, fz), (0.29, 0.03, 0.02), 0.005)
    p += tube(gold, (0, 0.98, 0.1), (0, 0.5, 0.1), 0.006, sides=6)                       # pêndulo
    p += disc(gold, (0, 0.46, 0.09), 0.06, 0.02, "z")
    for x in (-0.07, 0.07):                                                              # pesos
        p += tube("#8a7a50", (x, 0.98, 0.07), (x, 0.74, 0.07), 0.002, sides=4)
        p += lathe(gold, (x, 0.6, 0.07), [(0, 0), (0.022, 0), (0.022, 0.14), (0.01, 0.15), (0, 0.15)], 8)
    p += box(glass, (0, 0.61, fz + 0.012), (0.24, 0.72, 0.004))
    p += rbox(m, (0, 1.04, 0), (0.42, 0.34, 0.34), 0.012)                               # capela
    for sx in (-1, 1):
        p += lathe(gold, (0.19 * sx, 1.05, 0.15), [(0.015, 0), (0.012, 0.03), (0.012, 0.3), (0.016, 0.32), (0, 0.32)], 6)
    p += disc("#f4f1ea", (0, 1.21, 0.17), 0.12, 0.008, "z", 24)                          # mostrador
    p += ring(gold, (0, 1.21, 0.178), 0.122, 0.009, 24, 5, "z")
    for k in range(12):
        a = k * np.pi / 6
        p += box("#2b2b2e", (0.1 * np.sin(a), 1.21 + 0.1 * np.cos(a), 0.18), (0.01, 0.01, 0.004))
    p += tube("#2b2b2e", (0, 1.21, 0.182), (-0.05, 1.24, 0.182), 0.004, sides=4)
    p += tube("#2b2b2e", (0, 1.21, 0.182), (0.0, 1.295, 0.182), 0.003, sides=4)
    p += rbox("main:-0.15", (0, 1.38, 0), (0.46, 0.05, 0.38), 0.01)
    p += extrude("main:-0.15", [(0.2 * np.cos(t), 1.43 + 0.08 * np.sin(t)) for t in np.linspace(0, np.pi, 10)], -0.15, 0.15)
    for x in (-0.2, 0.2):
        p += ball(gold, (x, 1.46, 0.14), 0.02, 6)
    p += lathe(gold, (0, 1.5, 0.0), [(0.025, 0), (0.025, 0.02), (0.012, 0.05), (0, 0.08)], 8)
    return p


def chess_piece(kind, color, x, z, y):
    base = [(0, 0), (0.017, 0), (0.017, 0.006), (0.01, 0.013)]
    if kind == "p":
        return lathe(color, (x, y, z), base + [(0.006, 0.03), (0.011, 0.032), (0, 0.034)], 8) + ball(color, (x, y + 0.042, z), 0.01, 6)
    if kind == "r":
        return lathe(color, (x, y, z), base + [(0.011, 0.045), (0.015, 0.047), (0.015, 0.058), (0, 0.058)], 8)
    if kind == "n":
        p = lathe(color, (x, y, z), base + [(0.011, 0.02), (0, 0.02)], 8)
        d = 1 if color == "#f6f4ee" else -1
        return p + pblob(color, (x, y + 0.04, z), (0.022, 0.045, 0.028), 0, 25 * d, 7) + pblob(color, (x, y + 0.055, z + 0.015 * -d), (0.018, 0.02, 0.03), 0, 0, 6)
    tall = {"b": 0.045, "q": 0.058, "k": 0.064}[kind]
    p = lathe(color, (x, y, z), base + [(0.007, tall), (0.013, tall + 0.006), (0.009, tall + 0.01), (0, tall + 0.01)], 8)
    if kind == "b":
        p += pblob(color, (x, y + tall + 0.022, z), (0.022, 0.032, 0.022), sides=7)
    elif kind == "q":
        p += ball(color, (x, y + tall + 0.018, z), 0.012, 6)
    else:
        p += box(color, (x, y + tall + 0.025, z), (0.008, 0.03, 0.008)) + box(color, (x, y + tall + 0.03, z), (0.024, 0.008, 0.008))
    return p


@item
def mesa_xadrez():
    """Mesinha de pé torneado com tabuleiro e as 32 peças."""
    m = "main"
    p = lathe("main:-0.3", (0, 0, 0), [(0, 0), (0.24, 0), (0.24, 0.03), (0.1, 0.07), (0.05, 0.12), (0.045, 0.45), (0.07, 0.52), (0.05, 0.59), (0, 0.59)], 14)
    p += rbox(m, (0, 0.59, 0), (0.76, 0.04, 0.76), 0.012)
    p += box("#6b4a2b", (0, 0.632, 0), (0.62, 0.004, 0.62))
    for i in range(8):
        for j in range(8):
            if (i + j) % 2 == 0:
                p += box("#efe4cf", (-0.245 + i * 0.07, 0.6345, -0.245 + j * 0.07), (0.07, 0.003, 0.07))
    back = "rnbqkbnr"
    y = 0.636
    for side, color in ((1, "#f6f4ee"), (-1, "#2b2b2e")):
        for i in range(8):
            x = -0.245 + i * 0.07
            p += chess_piece(back[i], color, x, 0.245 * side, y)
            p += chess_piece("p", color, x, 0.175 * side, y)
    return p


@item
def canto_alemao():
    """Canto alemão (2 x 2): banco em L com assento e encosto estofados (cor de detalhe) e a mesa."""
    m, cush = "main", "accent#c0504d"
    p = rbox(m, (0, 0, -0.75), (2.0, 0.4, 0.5), 0.015)
    p += rbox(m, (-0.75, 0, 0.25), (0.5, 0.4, 1.5), 0.015)
    p += box("main:-0.25", (0, 0.03, -0.5), (1.96, 0.06, 0.02)) + box("main:-0.25", (-0.5, 0.03, 0.25), (0.02, 0.06, 1.46))
    p += rbox(m, (0, 0.4, -0.96), (2.0, 0.6, 0.08), 0.012)                                # encostos
    p += rbox(m, (-0.96, 0.4, 0.04), (0.08, 0.6, 1.92), 0.012)
    p += rbox("main:0.1", (0, 0.99, -0.96), (2.04, 0.04, 0.12), 0.01)
    p += rbox("main:0.1", (-0.96, 0.99, 0.04), (0.12, 0.04, 1.96), 0.01)
    p += rbox(cush, (0.04, 0.4, -0.74), (1.88, 0.09, 0.46), 0.04)                         # assentos
    p += rbox(cush, (-0.74, 0.4, 0.27), (0.46, 0.09, 1.42), 0.04)
    for k in range(4):                                                                      # encostos estofados
        p += rbox("accent", (-0.6 + k * 0.46, 0.52, -0.88), (0.44, 0.4, 0.09), 0.04)
    for k in range(3):
        p += rbox("accent", (-0.88, 0.52, -0.25 + k * 0.48), (0.09, 0.4, 0.46), 0.04)
    p += rbox(m, (0.35, 0.705, 0.35), (1.25, 0.06, 1.25), 0.015)                          # mesa (0,765)
    p += rbox("main:-0.1", (0.35, 0.62, 0.35), (1.1, 0.09, 1.1), 0.01)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p += lathe("main:-0.25", (0.35 + 0.5 * sx, 0, 0.35 + 0.5 * sz),
                       [(0.03, 0), (0.035, 0.05), (0.025, 0.12), (0.04, 0.35), (0.03, 0.6), (0.04, 0.62), (0.04, 0.71), (0, 0.71)], 8)
    p += box("#f4f1ea", (0.35, 0.767, 0.35), (0.55, 0.004, 0.55))                          # toalhinha
    p += lathe("#f2f2f2", (0.35, 0.769, 0.35), [(0, 0), (0.07, 0), (0.08, 0.03), (0.09, 0.035), (0.07, 0.035), (0.06, 0.008), (0, 0.008)], 14)   # fruteira
    for k, c in enumerate(("#e53935", "#fdd835", "#ff9800")):
        p += ball(c, (0.35 + 0.035 * np.cos(k * 2.1), 0.81, 0.35 + 0.035 * np.sin(k * 2.1)), 0.03, 7)
    return p


@item
def coluna_madeira():
    """Pilar de madeira de seção quadrada, com sapata de pedra, anéis e capitel."""
    m = "main"
    p = rbox("#6b6f75", (0, 0, 0), (0.24, 0.08, 0.24), 0.01)
    p += rbox(m, (0, 0.08, 0), (0.17, 1.44, 0.17), 0.012)
    for y in (0.14, 1.38):
        p += rbox("main:-0.15", (0, y, 0), (0.19, 0.04, 0.19), 0.008)
    p += rbox("main:-0.2", (0, 1.52, 0), (0.23, 0.08, 0.23), 0.012)
    for sx in (-1, 1):                                                                       # veios
        p += box("main:-0.1", (0.0855 * sx, 0.8, 0.03), (0.002, 1.1, 0.006))
        p += box("main:-0.1", (0.03, 0.75, 0.0855 * sx), (0.006, 1.0, 0.002))
    return p


# ---------- banheiro ----------

@item
def banheira_vitoriana():
    """Banheira vitoriana oval de pés de garra (2 x 1): por fora na cor da variação, branca por dentro, com espuma."""
    k = (1.9, 1, 0.85)
    gold, white = "#c9a23a", "#f4f6f8"
    shell = lathe("main", (0, 0, 0), [(0, 0.14), (0.36, 0.14), (0.42, 0.3), (0.45, 0.6), (0.47, 0.64)], 28)
    shell += lathe(white, (0, 0, 0), [(0.47, 0.64), (0.476, 0.66), (0.455, 0.67), (0.44, 0.655)], 28)
    shell += lathe(white, (0, 0, 0), [(0.44, 0.655), (0.41, 0.6), (0.38, 0.3), (0.3, 0.2), (0, 0.19)], 28)
    shell += tag(disc("#8fd3ff", (0, 0.5, 0), 0.404, 0.01, sides=28), "water")
    p = scaled(shell, k)
    rng = np.random.default_rng(2)
    for i in range(14):                                                                       # espuma
        a, r = rng.random() * 2 * np.pi, np.sqrt(rng.random()) * 0.33
        p += pblob("#ffffff", (np.cos(a) * r * 1.9, 0.52, np.sin(a) * r * 0.85), np.array((0.12, 0.06, 0.1)) * (0.6 + rng.random() * 0.6), sides=7)
    for sx in (-1, 1):                                                                        # pés de garra
        for sz in (-1, 1):
            x, z = 0.6 * sx, 0.2 * sz
            p += path(gold, [(x * 1.1, 0.03, z * 1.25), (x * 1.05, 0.12, z * 1.15), (x, 0.26, z)], 0.035, 0.05, 8)
            p += ball(gold, (x * 1.1, 0.035, z * 1.25), 0.045, 8)
            for t in (-1, 0, 1):
                p += ball(gold, (x * 1.1 + 0.035 * sx, 0.02, z * 1.25 + t * 0.03), 0.02, 6)
    x = -0.8                                                                                  # torneira de banheira antiga
    p += path(gold, [(x - 0.06, 0.62, 0), (x - 0.06, 0.84, 0), (x, 0.9, 0), (x + 0.07, 0.86, 0), (x + 0.08, 0.8, 0)], 0.016, 0.014, 8)
    for sz in (-1, 1):
        p += tube(gold, (x - 0.06, 0.76, 0), (x - 0.06, 0.76, 0.06 * sz), 0.01, sides=6)
        p += tube(gold, (x - 0.08, 0.79, 0.06 * sz), (x - 0.04, 0.79, 0.06 * sz), 0.008, sides=4) + tube(gold, (x - 0.06, 0.79, 0.04 * sz), (x - 0.06, 0.79, 0.08 * sz), 0.008, sides=4)
    return p


@item
def chuveiro():
    """Chuveiro de parede: registro redondo, cano, braço e ducha redonda grande, e a saboneteira."""
    c = "main"
    back = -0.125
    p = disc(c, (0, 0.3, back), 0.075, 0.012, "z", 18)                                       # espelho do registro
    p += disc("main:-0.12", (0, 0.3, back + 0.012), 0.03, 0.035, "z", 12)
    p += tube(c, (0, 0.3, back + 0.04), (0.07, 0.32, back + 0.05), 0.011, sides=6)             # alavanca
    p += tube(c, (0, 0.32, back + 0.025), (0, 0.95, back + 0.025), 0.016, sides=10)             # cano
    p += disc(c, (0, 0.95, back), 0.03, 0.015, "z", 10)
    p += path(c, [(0, 0.95, back + 0.02), (0, 0.97, back + 0.1), (0, 0.93, 0.04)], 0.014, sides=8)   # braço
    p += lathe(c, (0, 0.86, 0.04), [(0, 0), (0.1, 0), (0.1, 0.012), (0.06, 0.04), (0.02, 0.06), (0, 0.07)], 24)   # ducha
    p += disc("main:-0.35", (0, 0.857, 0.04), 0.085, 0.004, sides=24)
    for i in range(18):                                                                       # furinhos
        a, r = i * 2.4, 0.02 + (i % 3) * 0.022
        p += box("#55595f", (r * np.cos(a), 0.855, 0.04 + r * np.sin(a)), (0.008, 0.003, 0.008))
    p += rbox(c, (0.17, 0.39, back + 0.035), (0.13, 0.02, 0.07), 0.006)                       # saboneteira
    p += box(c, (0.17, 0.4, back + 0.005), (0.1, 0.03, 0.01))
    p += pblob("#f8bbd0", (0.17, 0.425, back + 0.04), (0.08, 0.035, 0.05), sides=8)
    return p


# ---------- lazer ----------

@item
def sinuca():
    """Mesa de sinuca (3 x 2): pés torneados, feltro na cor da variação, caçapas, bolas e taco."""
    wood, felt = "#6b3e26", "main"
    p = []
    for sx in (-1, 1):
        for sz in (-1, 1):
            p += lathe(wood, (1.25 * sx, 0, 0.75 * sz), [(0.08, 0), (0.08, 0.04), (0.06, 0.08), (0.09, 0.22), (0.07, 0.4), (0.09, 0.5), (0, 0.5)], 10)
    p += rbox(wood, (0, 0.48, 0), (2.8, 0.2, 1.8), 0.03)
    p += rbox(felt, (0, 0.66, 0), (2.64, 0.04, 1.64), 0.01)                                 # mesa (0,70)
    for sz in (-1, 1):
        p += rbox("#5a3320", (0, 0.66, 0.86 * sz), (2.92, 0.1, 0.2), 0.03)
        p += rbox("main:-0.12", (0, 0.7, 0.785 * sz), (2.5, 0.035, 0.05), 0.012)              # tabelas
    for sx in (-1, 1):
        p += rbox("#5a3320", (1.36 * sx, 0.66, 0), (0.2, 0.1, 1.72), 0.03)
        p += rbox("main:-0.12", (1.285 * sx, 0.7, 0), (0.05, 0.035, 1.42), 0.012)
    for px, pz in ((-1.3, -0.8), (0, -0.82), (1.3, -0.8), (-1.3, 0.8), (0, 0.82), (1.3, 0.8)):
        p += lathe("#111113", (px, 0.7, pz), [(0, 0.062), (0.06, 0.062), (0.06, 0.066), (0, 0.066)], 12)
        p += ring("#c9a23a", (px, 0.765, pz), 0.065, 0.008, 14, 4, "y")
    for sz in (-1, 1):                                                                        # marcas de madrepérola
        for k in (-2, -1, 1, 2):
            p += box("#f4f1ea", (k * 0.32, 0.762, 0.88 * sz), (0.025, 0.004, 0.025))
    colors = ["#f4d03f", "#1e5aa8", "#c0392b", "#6c3483", "#e67e22", "#1e8449", "#7b241c", "#111113", "#f7dc6f", "#5d8fd6", "#e57373", "#a569bd", "#f0b27a", "#58d68d", "#b0544a"]
    bi = 0
    for row in range(5):
        for k in range(row + 1):
            p += ball(colors[bi], (0.55 + row * 0.05, 0.728, (k - row / 2) * 0.058), 0.028, 8)
            bi += 1
    p += ball("#fbfaf6", (-0.6, 0.728, 0.05), 0.028, 8)
    p += tube("#d8b48a", (-1.1, 0.73, 0.4), (0.15, 0.725, 0.22), 0.007, 0.012, 8)              # taco
    p += tube("#2a1a12", (-1.1, 0.73, 0.4), (-0.7, 0.729, 0.343), 0.0125, 0.012, 8)
    p += box("#2e86c1", (1.0, 0.775, 0.86), (0.03, 0.025, 0.03))                              # giz
    return p


@item
def hidromassagem():
    """Hidromassagem quadrada (2 x 2): saia de ripas de madeira, casco branco, bancos, encostos e jatos."""
    wood, white = "#8a6a46", "#f4f6f8"
    p = []
    for sz in (-1, 1):
        p += rbox(wood, (0, 0, 0.97 * sz), (2.0, 0.6, 0.06), 0.01)
        p += rbox(wood, (0.97 * sz, 0, 0), (0.06, 0.6, 1.88), 0.01)
        for k in range(19):
            t = -0.9 + k * 0.1
            p += box("#6b5034", (t, 0.3, 1.0 * sz), (0.008, 0.56, 0.006))
            p += box("#6b5034", (1.0 * sz, 0.3, t), (0.006, 0.56, 0.008))
    for sz in (-1, 1):                                                                         # casco
        p += rbox(white, (0, 0, 0.83 * sz), (1.98, 0.7, 0.3), 0.04)
        p += rbox(white, (0.83 * sz, 0, 0), (0.3, 0.7, 1.4), 0.04)
    p += box(white, (0, 0.08, 0), (1.4, 0.16, 1.4))
    for sz in (-1, 1):
        p += rbox(white, (0, 0.16, 0.58 * sz), (1.36, 0.2, 0.22), 0.04)
    p += tag(rbox("main", (0, 0.53, 0), (1.4, 0.02, 1.4), 0.005), "water")
    for sx in (-1, 1):                                                                         # encostos nos cantos
        for sz in (-1, 1):
            p += rbox("#5b6068", (0.8 * sx, 0.7, 0.8 * sz), (0.26, 0.05, 0.26), 0.025)
    for k in (-0.4, 0, 0.4):                                                                    # jatos
        for sz in (-1, 1):
            p += tag(ball("#bfefff", (k, 0.4, 0.69 * sz), 0.022, 6), "glow")
    p += rbox("#2b2d33", (0.0, 0.7, 0.83), (0.3, 0.02, 0.1), 0.008)                             # painel
    for k in (-0.08, 0, 0.08):
        p += tag(disc("#5ec8f0", (k, 0.72, 0.83), 0.015, 0.004, sides=8), "glow")
    return p


@item
def ofuro():
    """Ofurô redondo de aduelas de madeira com dois aros de metal (1,5 x 1,5)."""
    p = []
    n = 28
    for k in range(n):
        p += turn_y(box(("#a77b4d", "#9a6f43", "#b2855a")[k % 3], (0, 0.41, 0.68), (0.156, 0.82, 0.06)), 360 * k / n)
    for y in (0.16, 0.64):
        p += ring("#3a3a3a", (0, y, 0), 0.715, 0.012, 40, 4, "y")
    p += lathe("#b98a5a", (0, 0, 0), [(0.65, 0.82), (0.65, 0.1), (0, 0.1)], 28)                 # dentro
    p += lathe("#c39466", (0, 0, 0), [(0.712, 0.82), (0.648, 0.82)], 28)                         # borda
    p += tag(disc("main", (0, 0.64, 0), 0.65, 0.01, sides=28), "water")
    p += lathe("#a77b4d", (0.42, 0.82, -0.42), [(0, 0), (0.07, 0), (0.08, 0.1), (0.06, 0.1), (0.055, 0.015), (0, 0.015)], 10)  # baldinho
    p += tube("#8a5a2b", (0.42, 0.88, -0.42), (0.3, 0.95, -0.3), 0.008, sides=4)
    return p


@item
def esteira():
    """Esteira de corrida (1 x 2): lona preta, laterais, motor e painel atrás com a tela acesa."""
    c, dark = "main", "#2b2d33"
    p = rbox(dark, (0, 0.02, 0.12), (0.68, 0.12, 1.66), 0.04)
    p += box("#1c1c1e", (0, 0.145, 0.15), (0.5, 0.01, 1.5))                                    # lona
    for sx in (-1, 1):
        p += rbox(c, (0.3 * sx, 0.12, 0.15), (0.08, 0.04, 1.5), 0.012)
        p += rbox("#55595f", (0.28 * sx, 0, 0.88), (0.06, 0.04, 0.06), 0.01)                   # pezinho
        p += path(c, [(0.3 * sx, 0.18, -0.6), (0.31 * sx, 0.7, -0.68), (0.32 * sx, 1.0, -0.72)], 0.025, sides=8)  # coluna
        p += path(c, [(0.32 * sx, 0.95, -0.72), (0.33 * sx, 0.97, -0.4), (0.3 * sx, 0.95, -0.32)], 0.018, sides=8)  # corrimão
        p += tube("#1c1c1e", (0.33 * sx, 0.97, -0.62), (0.33 * sx, 0.97, -0.42), 0.022, sides=8)    # pegador
    p += rbox(c, (0, 0, -0.72), (0.74, 0.24, 0.3), 0.05)                                       # motor
    con = rbox(c, (0, -0.08, 0), (0.7, 0.16, 0.16), 0.03)                                       # painel
    con += tag(box("#6fd0ff", (0, 0.0, 0.082), (0.28, 0.08, 0.004)), "glow")
    for k in range(4):
        con += disc(("#e53935", "#43a047", "#fdd835", "#1e88e5")[k], (-0.27 + k * 0.03 + (0.42 if k > 1 else 0), -0.03, 0.08), 0.01, 0.006, "z", 8)
    p += moved(tilt(con, -25, "x"), (0, 1.05, -0.7))
    p += lathe("#4fc3f7", (0.24, 1.04, -0.62), [(0, 0), (0.025, 0), (0.025, 0.12), (0.012, 0.14), (0, 0.15)], 8)  # garrafinha
    return p


@item
def musculacao():
    """Banco de supino (1 x 2) com suporte, barra com anilhas e halteres no chão."""
    c, dark, steel, black = "main", "#2b2d33", "#c9cfd5", "#1c1c1e"
    p = rbox(c, (0, 0.38, 0.2), (0.3, 0.08, 1.1), 0.03)
    for z in (-0.2, 0.62):
        p += tube(dark, (0, 0.06, z), (0, 0.38, z), 0.03, sides=6)
        p += rbox(dark, (0, 0, z), (0.5, 0.06, 0.06), 0.02)
    p += tube(dark, (0, 0.2, -0.2), (0, 0.2, 0.62), 0.025, sides=6)
    for sx in (-1, 1):
        p += tube(dark, (0.35 * sx, 0.0, -0.45), (0.35 * sx, 1.02, -0.45), 0.03, sides=6)        # suporte
        p += path(dark, [(0.35 * sx, 0.86, -0.45), (0.35 * sx, 0.86, -0.36), (0.35 * sx, 0.92, -0.34)], 0.015, sides=6)
    p += rbox(dark, (0, 0, -0.45), (0.8, 0.04, 0.3), 0.01)
    p += tube(steel, (-0.49, 0.9, -0.4), (0.49, 0.9, -0.4), 0.013, sides=8)                     # barra
    for sx in (-1, 1):
        p += disc(black, (0.38 * sx - 0.02, 0.9, -0.4), 0.15, 0.04, "x", 18)
        p += disc("#e53935", (0.33 * sx - 0.02, 0.9, -0.4), 0.11, 0.04, "x", 16)
        p += disc(steel, (0.43 * sx - 0.015, 0.9, -0.4), 0.025, 0.03, "x", 8)
    for z in (0.7, 0.86):                                                                        # halteres
        p += tube(steel, (0.22, 0.05, z), (0.42, 0.05, z), 0.012, sides=6)
        for x in (0.25, 0.39):
            p += lathe(black, (x - 0.02, 0.05, z), [(0, 0), (0.05, 0), (0.05, 0.04), (0, 0.04)], 6, "x")
    return p


@item
def videogame():
    """Console de mesa com luz azul e um controle ao lado."""
    p = rbox("#1c1c1e", (0, 0, -0.07), (0.3, 0.07, 0.2), 0.015)
    p += rbox("#f4f6f8", (0, 0.07, -0.07), (0.3, 0.012, 0.2), 0.006)
    p += tag(box("#2e86c1", (0, 0.04, 0.032), (0.24, 0.005, 0.004)), "glow")
    p += box("#2b2b2e", (0.1, 0.03, 0.031), (0.03, 0.01, 0.004))
    pad = "#2b2b2e"
    z = 0.15
    p += pblob(pad, (0, 0.022, z), (0.13, 0.035, 0.07), sides=9)
    for sx in (-1, 1):
        p += pblob(pad, (0.055 * sx, 0.018, z + 0.035), (0.05, 0.035, 0.08), 20 * sx, sides=8)
        p += lathe("#55595f", (0.025 * sx, 0.035, z + 0.015), [(0, 0), (0.012, 0), (0.01, 0.01), (0, 0.012)], 8)   # analógicos
    for k, c in enumerate(("#43a047", "#e53935", "#1e88e5", "#fdd835")):
        a = k * np.pi / 2
        p += ball(c, (0.045 + 0.012 * np.cos(a), 0.037, z - 0.008 + 0.012 * np.sin(a)), 0.006, 5)
    p += box("#55595f", (-0.045, 0.037, z - 0.008), (0.025, 0.004, 0.008)) + box("#55595f", (-0.045, 0.037, z - 0.008), (0.008, 0.004, 0.025))
    return p


@item
def cavalete():
    """Cavalete de pintura com uma paisagem pela metade, paleta e pincéis."""
    wood = "#a8794a"
    p = []
    for sx in (-1, 1):
        p += tube(wood, (0.28 * sx, 0, 0.2), (0.06 * sx, 1.5, -0.02), 0.02, sides=6)
    p += tube(wood, (0, 0, -0.38), (0, 1.38, -0.04), 0.02, sides=6)
    p += tube(wood, (-0.22, 0.48, 0.15), (0.22, 0.48, 0.15), 0.018, sides=6)
    p += rbox(wood, (0, 0.5, 0.15), (0.64, 0.03, 0.1), 0.008)                                  # apoio da tela
    canvas = rbox("main", (0, 0, 0), (0.64, 0.7, 0.03), 0.006)
    canvas += box("#8ec5e8", (0, 0.5, 0.017), (0.58, 0.36, 0.004))
    canvas += box("#7cb342", (-0.06, 0.18, 0.018), (0.46, 0.24, 0.004))
    canvas += box("#5d9632", (0.12, 0.26, 0.019), (0.2, 0.1, 0.004))
    canvas += disc("#f1c40f", (0.17, 0.56, 0.018), 0.05, 0.004, "z", 12)
    canvas += pblob("#ffffff", (-0.12, 0.58, 0.019), (0.14, 0.05, 0.006), sides=6)
    p += moved(tilt(canvas, -8, "x"), (0, 0.53, 0.14))
    p += rbox(wood, (0, 1.24, 0.08), (0.2, 0.04, 0.05), 0.008)                                  # trava de cima
    pal = pblob("#d8b48a", (0, 0, 0), (0.2, 0.012, 0.14), sides=9)
    for k, c in enumerate(("#e53935", "#1e88e5", "#fdd835", "#43a047", "#ffffff")):
        pal += ball(c, (-0.06 + k * 0.03, 0.006, 0.03 * np.sin(k)), 0.012, 5, 0.4)
    p += moved(pal, (-0.16, 0.53, 0.16))
    for k, c in enumerate(("#6b4a2b", "#3e6fb0")):
        p += tube(c, (0.1 + k * 0.05, 0.535, 0.13), (0.22 + k * 0.05, 0.535, 0.18), 0.005, sides=5)
    return p


@item
def telescopio():
    """Telescópio branco no tripé, com buscadora, ocular e protetor de orvalho."""
    dark = "#2b2d33"
    p = []
    top = (0, 0.82, 0)
    for a in (0, 120, 240):
        t = np.radians(a)
        foot = (0.3 * np.sin(t), 0, 0.3 * np.cos(t) - 0.05)
        p += tube(dark, foot, top, 0.016, sides=6)
        p += tube("#55595f", (foot[0] * 0.55, 0.38, foot[2] * 0.55), (0, 0.38, -0.02), 0.006, sides=4)
    p += disc("#55595f", (0, 0.37, -0.02), 0.08, 0.015, sides=10)
    p += rbox(dark, (0, 0.8, 0), (0.12, 0.08, 0.12), 0.02)
    p += tube(dark, (0, 0.88, 0), (0, 0.98, 0), 0.03, sides=8)
    a, b = np.array((-0.36, 0.86, 0)), np.array((0.36, 1.12, 0))
    p += tube("main", a, b, 0.07, 0.08, 14)
    d = (b - a) / np.linalg.norm(b - a)
    p += tube(dark, b - d * 0.04, b + d * 0.12, 0.09, 0.09, 14)                                  # protetor
    p += tube("#8fd3ff", b - d * 0.02, b - d * 0.015, 0.075, sides=14)
    for t in (0.35, 0.55):
        c = a + (b - a) * t
        p += tube(dark, c - d * 0.02, c + d * 0.02, 0.083, sides=14)                             # anéis
    p += tube(dark, a + d * 0.12 + (0, 0.07, 0), a + d * 0.06 + (0, 0.16, 0), 0.015, sides=6)     # ocular
    p += tube("#55595f", a + d * 0.3 + (0, 0.1, 0.03), a + d * 0.55 + (0, 0.1, 0.03), 0.015, sides=6)   # buscadora
    p += tube(dark, a - d * 0.04, a, 0.05, sides=10)
    return p


@item
def casa_bonecas():
    """Casa de bonecas de dois andares: telhado de duas águas, janelas, porta, floreira e chaminé."""
    walls, frame = "#f3e0b0", "#ffffff"
    p = rbox("#7cb342", (0, 0, 0), (0.84, 0.04, 0.64), 0.012)
    p += rbox(walls, (0, 0.04, -0.04), (0.7, 0.56, 0.42), 0.008)
    p += extrude(walls, [(-0.35, 0.6), (0.35, 0.6), (0, 0.84)], -0.25, 0.17)                    # frontão
    for sx in (-1, 1):                                                                           # telhado
        sl = rbox("main", (0, 0, 0), (0.46, 0.03, 0.5), 0.006)
        sl = tilt(sl, -34 * sx, "z")
        p += moved(sl, (0.19 * sx, 0.705, -0.04))
    p += rbox("main:-0.15", (0, 0.84, -0.04), (0.05, 0.03, 0.52), 0.01)
    p += rbox("#c98d6a", (0.2, 0.72, -0.12), (0.07, 0.2, 0.07), 0.006)                            # chaminé
    fz = 0.17
    for x, y in ((-0.18, 0.38), (0.18, 0.38), (0.2, 0.1), (0, 0.62)):                            # janelas
        p += box(frame, (x, y + 0.06, fz + 0.004), (0.13, 0.13, 0.006))
        p += box("#8fd3ff", (x, y + 0.06, fz + 0.008), (0.1, 0.1, 0.004))
        p += box(frame, (x, y + 0.06, fz + 0.011), (0.1, 0.01, 0.003)) + box(frame, (x, y + 0.06, fz + 0.011), (0.01, 0.1, 0.003))
    p += box("#d8cfc2", (0, 0.34, fz + 0.003), (0.72, 0.02, 0.008))                               # cinta entre andares
    p += rbox("#8a5a2b", (-0.15, 0.04, fz), (0.12, 0.22, 0.012), 0.004)                           # porta
    p += ball("#c9a23a", (-0.11, 0.15, fz + 0.012), 0.006, 5)
    p += rbox("#8a5a2b", (0.2, 0.06, fz + 0.02), (0.15, 0.03, 0.04), 0.004)                       # floreira
    for k in range(5):
        p += ball(("#e53935", "#fdd835", "#e91e63")[k % 3], (0.15 + k * 0.025, 0.1, fz + 0.025), 0.013, 5)
    return p


@item
def pole_dance():
    """Barra de pole dance cromada, com base e fixação no teto."""
    s = "#d6d9dd"
    p = lathe(s, (0, 0, 0), [(0, 0), (0.22, 0), (0.22, 0.015), (0.06, 0.04), (0.035, 0.07), (0, 0.07)], 24)
    p += tube(s, (0, 0.05, 0), (0, 2.58, 0), 0.022, sides=14)
    p += lathe(s, (0, 2.52, 0), [(0, 0), (0.035, 0), (0.06, 0.04), (0.15, 0.065), (0.15, 0.08), (0, 0.08)], 18)
    return p


@item
def balanco():
    """Balanço de duas cadeirinhas (3 x 1): cavaletes em A, travessa, correntes e assentos coloridos."""
    c, steel = "main", "#c9cfd5"
    p = tube(c, (-1.46, 1.62, 0), (1.46, 1.62, 0), 0.045, sides=10)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p += tube(c, (1.38 * sx, 0, 0.44 * sz), (1.38 * sx, 1.62, 0), 0.04, sides=8)
            p += disc("#2b2d33", (1.38 * sx, 0, 0.44 * sz), 0.05, 0.02, sides=8)
        p += tube(c, (1.38 * sx, 0.55, -0.3), (1.38 * sx, 0.55, 0.3), 0.025, sides=6)
        p += ball(c, (1.46 * sx, 1.62, 0), 0.05, 8)
    for x0, col in ((-0.6, "#e53935"), (0.6, "#fdd835")):
        for sx in (-1, 1):
            x = x0 + 0.19 * sx
            p += ring(steel, (x, 1.6, 0), 0.03, 0.006, 10, 4, "x")
            for k in range(12):                                                                  # corrente
                y = 1.55 - k * 0.085
                p += ring(steel, (x, y, 0), 0.03, 0.005, 8, 3, "x" if k % 2 else "z")
        p += rbox(col, (x0, 0.5, 0), (0.46, 0.04, 0.2), 0.015)
        p += rbox(col, (x0, 0.42, 0), (0.44, 0.08, 0.04), 0.01)
    return p


@item
def escorregador():
    """Escorregador (1 x 3): escada atrás, plataforma com corrimão e a rampa em curva até o chão."""
    c, steel = "main", "#c9cfd5"
    p = []
    for sx in (-1, 1):
        p += tube(steel, (0.25 * sx, 0, -1.4), (0.26 * sx, 1.1, -1.25), 0.025, sides=8)        # escada
        p += tube(steel, (0.27 * sx, 0, -0.82), (0.27 * sx, 1.1, -0.82), 0.025, sides=8)
        p += path(steel, [(0.26 * sx, 1.1, -1.25), (0.27 * sx, 1.42, -1.2), (0.27 * sx, 1.42, -0.86), (0.27 * sx, 1.1, -0.82)], 0.02, sides=8)
    for k in range(4):
        t = (k + 1) / 5
        p += tube(steel, (-0.25, 1.1 * t, -1.4 + 0.15 * t), (0.25, 1.1 * t, -1.4 + 0.15 * t), 0.018, sides=6)
    p += rbox("main:-0.15", (0, 1.06, -1.04), (0.6, 0.05, 0.46), 0.015)                         # plataforma
    pts = [(1.1, -0.8)]
    for k in range(1, 13):
        t = k / 12
        y = 1.1 - 0.98 * (3 * t * t - 2 * t * t * t)                                             # curva suave
        pts.append((max(y, 0.12), -0.8 + 2.25 * t))
    pts.append((0.12, 1.44))
    for a, b in zip(pts, pts[1:]):
        p += plank(c, 0, a, b, 0.5, 0.03)
        for sx in (-1, 1):
            p += plank("main:-0.15", 0.255 * sx, (a[0] + 0.06, a[1]), (b[0] + 0.06, b[1]), 0.03, 0.14)
    p += tube(steel, (-0.2, 0, 1.3), (-0.2, 0.1, 1.3), 0.02, sides=6) + tube(steel, (0.2, 0, 1.3), (0.2, 0.1, 1.3), 0.02, sides=6)
    return p


# ---------- bichos ----------

def gable_house(w, d, wall_h, roof_h, wall, roof, z0=0.0, eave=0.06):
    """Corpo de casinha com frontões e telhado de duas águas (casinha de cachorro, ninho)."""
    p = rbox(wall, (0, 0, z0), (w, wall_h, d), 0.01)
    p += extrude(wall, [(-w / 2, wall_h - 0.001), (w / 2, wall_h - 0.001), (0, wall_h + roof_h)], z0 - d / 2, z0 + d / 2)
    ang = np.degrees(np.arctan2(roof_h, w / 2))
    ln = np.hypot(w / 2, roof_h) + 0.08
    for sx in (-1, 1):
        sl = tilt(rbox(roof, (0, 0, 0), (ln, 0.035, d + eave * 2), 0.008), -ang * sx, "z")
        p += moved(sl, (w / 4 * sx + 0.02 * sx, wall_h + roof_h / 2 - 0.005, z0))
    p += rbox(roof, (0, wall_h + roof_h - 0.01, z0), (0.05, 0.04, d + eave * 2 + 0.01), 0.012)
    return p


@item
def casinha_cachorro():
    """Casinha de cachorro de ripas, telhado de duas águas, porta em arco, plaquinha e potinho."""
    m = "main"
    p = rbox("#5a4636", (0, 0, 0), (0.84, 0.05, 0.84), 0.01)
    p += moved(gable_house(0.78, 0.78, 0.5, 0.28, m, "#7a3b2a"), (0, 0.05, 0))
    for k in range(5):                                                                         # ripas
        y = 0.13 + k * 0.1
        for sx in (-1, 1):
            p += box("main:-0.12", (0.392 * sx, y, 0), (0.004, 0.008, 0.76))
            p += box("main:-0.12", (0.29 * sx, y, 0.392), (0.2, 0.008, 0.004))
    door = box("#1d1d1d", (0, 0.22, 0.392), (0.3, 0.32, 0.01))
    door += keep_above(disc("#1d1d1d", (0, 0.38, 0.388), 0.15, 0.01, "z", 20), 0.38)
    p += door
    p += keep_above(ring("main:-0.2", (0, 0.38, 0.396), 0.16, 0.015, 20, 4, "z"), 0.37)          # batente
    for sx in (-1, 1):
        p += box("main:-0.2", (0.16 * sx, 0.215, 0.396), (0.03, 0.33, 0.012))
    p += rbox("#f3e0b0", (0, 0.6, 0.39), (0.22, 0.07, 0.012), 0.005)                           # plaquinha
    p += box("#6b3e26", (0, 0.635, 0.398), (0.14, 0.01, 0.003))
    p += lathe("#d32f2f", (0.34, 0, 0.42), [(0, 0), (0.06, 0), (0.075, 0.045), (0.07, 0.05), (0.055, 0.012), (0, 0.012)], 14)   # potinho
    p += disc("#8a5a2b", (0.34, 0.03, 0.42), 0.058, 0.006, sides=12)
    return p


@item
def pote_racao():
    """Dois potes num tapetinho: ração (vermelho) e água (azul)."""
    p = rbox("#f3e0b0", (0, 0, 0), (0.48, 0.01, 0.22), 0.008)
    for x, c in ((-0.12, "#d32f2f"), (0.12, "#2e86c1")):
        p += lathe(c, (x, 0.01, 0), [(0, 0), (0.07, 0), (0.095, 0.06), (0.09, 0.066), (0.072, 0.018), (0, 0.018)], 16)
    rng = np.random.default_rng(4)
    for k in range(18):
        a, r = rng.random() * 6.3, np.sqrt(rng.random()) * 0.06
        p += ball(("#8a5a2b", "#a0693a", "#6b4426")[k % 3], (-0.12 + r * np.cos(a), 0.05, r * np.sin(a)), 0.012, 5)
    p += tag(disc("#8fd3ff", (0.12, 0.05, 0), 0.08, 0.005, sides=16), "water")
    return p


@item
def brinquedo_cachorro():
    """Ossinho de brinquedo e uma bolinha de tênis."""
    bone = "#f3e0b0"
    b = capsule(bone, (-0.11, 0.025, 0), (0.11, 0.025, 0), 0.022, 8)
    for sx in (-1, 1):
        for sz in (-1, 1):
            b += ball(bone, (0.13 * sx, 0.03, 0.03 * sz), 0.03, 8)
    p = turn_y(b, 15)
    p += ball("#cddc39", (0.17, 0.035, -0.06), 0.035, 10)
    p += ring("#ffffff", (0.17, 0.035, -0.06), 0.034, 0.003, 16, 3, "x")
    return p


def cage(r, h, color, perch_y=None):
    """Gaiola redonda de cúpula: bandeja, grades, anéis, argola em cima e poleiro."""
    p = lathe("main:-0.15", (0, 0, 0), [(0, 0), (r + 0.02, 0), (r + 0.02, 0.05), (0, 0.05)], 20)
    n = 22
    top = 0.05 + h
    for k in range(n):
        a = 2 * np.pi * k / n
        c, s = np.cos(a), np.sin(a)
        pts = [(r * c, 0.05, r * s), (r * c, top, r * s)] + [(r * np.cos(t) * c, top + r * 0.55 * np.sin(t), r * np.cos(t) * s) for t in np.radians((30, 60, 85))]
        p += path(color, pts, 0.0035, sides=4)
    for y in (0.08, 0.05 + h * 0.5, top):
        p += ring(color, (0, y, 0), r, 0.005, 24, 4, "y")
    p += ring(color, (0, top + r * 0.55 + 0.03, 0), 0.03, 0.005, 12, 4, "z")
    py = perch_y or 0.05 + h * 0.4
    p += tube("#a8794a", (-r * 0.95, py, 0), (r * 0.95, py, 0), 0.008, sides=6)
    p += lathe("#e53935", (r * 0.75, py + 0.01, r * 0.45), [(0, 0), (0.03, 0), (0.035, 0.04), (0, 0.04)], 8)   # potinho
    return p, py


def caged_bird(y, scale):
    """Calopsita cinza de cabeça amarela, sentada num poleiro na altura y."""
    return moved(scaled(fixed_colors(calopsita(), "#9aa0a8", "#f4e27a"), (scale,) * 3), (0, y - 0.004, -0.04 * scale))


@item
def gaiola_calopsita():
    """Gaiola de cúpula num pedestal (0,75 x 0,75), com a calopsita no poleiro."""
    dark = "#2b2b2e"
    p = lathe(dark, (0, 0, 0), [(0, 0), (0.26, 0), (0.26, 0.02), (0.06, 0.05), (0, 0.05)], 18)
    p += tube(dark, (0, 0.04, 0), (0, 0.82, 0), 0.022, sides=8)
    p += lathe(dark, (0, 0.78, 0), [(0.03, 0), (0.12, 0.04), (0, 0.04)], 12)
    c, py = cage(0.26, 0.5, "main")
    p += moved(c, (0, 0.82, 0))
    p += caged_bird(0.82 + py, 0.85)
    return p


@item
def gaiola_mesa():
    """Gaiolinha de cúpula para pôr em cima de móveis, com a calopsita."""
    c, py = cage(0.18, 0.32, "main")
    return c + caged_bird(py, 0.7)


@item
def poleiro_calopsita():
    """Poleiro em T de madeira com potinhos, brinquedo pendurado e a calopsita (cores da variação)."""
    wood = "#a8794a"
    p = rbox("#8a5a2b", (0, 0, 0), (0.42, 0.05, 0.42), 0.012)
    p += box("#e6d7b8", (0, 0.052, 0), (0.38, 0.006, 0.38))
    p += tube(wood, (0, 0.05, 0), (0, 0.95, 0), 0.02, sides=8)
    p += tube(wood, (-0.23, 0.95, 0), (0.23, 0.95, 0), 0.016, sides=8)
    for sx, c in ((-1, "#e53935"), (1, "#2e86c1")):
        p += lathe(c, (0.21 * sx, 0.96, 0), [(0, 0), (0.03, 0), (0.038, 0.045), (0.034, 0.045), (0.026, 0.008), (0, 0.008)], 10)
    p += tube("#8a8a8a", (0.12, 0.94, 0), (0.12, 0.8, 0), 0.002, sides=4)                      # brinquedo
    p += ball("#f1c40f", (0.12, 0.78, 0), 0.025, 6) + ball("#e53935", (0.12, 0.735, 0), 0.02, 6) + ball("#43a047", (0.12, 0.7, 0), 0.016, 6)
    p += moved(calopsita(), (-0.06, 0.966, -0.04))
    return p


@item
def ninho_calopsita():
    """Caixinha de ninho de parede com a calopsita espiando pelo buraco."""
    m = "main"
    p = moved(gable_house(0.28, 0.2, 0.3, 0.09, m, "main:-0.2", eave=0.03), (0, 0, -0.02))
    p += disc("#1d1d1d", (0, 0.19, 0.08), 0.048, 0.006, "z", 16)
    p += tube("main:-0.25", (0, 0.1, 0.08), (0, 0.1, 0.15), 0.008, sides=6)                      # poleirinho
    head = ball("#f4e27a", (0, 0.2, 0.02), 0.04, 9)
    for sx in (-1, 1):
        head += pblob("#f08a3c", (0.03 * sx, 0.188, 0.045), (0.012, 0.022, 0.02))
        head += ball(EYE, (0.027 * sx, 0.205, 0.05), 0.007, 5)
    head += pblob("#9a9290", (0, 0.186, 0.063), (0.018, 0.02, 0.022), 0, 20)
    for k, (y, z, pitch) in enumerate(((0.245, 0.015, -25), (0.25, 0.0, -40))):
        head += pblob("#f4e27a", (0, y, z), (0.01, 0.06, 0.016), 0, pitch)
    return p + moved(head, (0, 0, 0.07))


@item
def alpiste():
    """Pacote de alpiste com rótulo e um potinho de sementes."""
    p = rbox("#f1c40f", (-0.03, 0, -0.02), (0.1, 0.15, 0.06), 0.01, 0.1)
    p += rbox("#f1c40f", (-0.03, 0.15, -0.02), (0.1, 0.02, 0.02), 0.005)
    p += box("#2e86c1", (-0.03, 0.08, 0.011), (0.07, 0.06, 0.003))
    p += ball("#f4e27a", (-0.03, 0.08, 0.014), 0.012, 5, 0.3)
    p += lathe("#e53935", (0.06, 0, 0.05), [(0, 0), (0.03, 0), (0.04, 0.03), (0.035, 0.03), (0.025, 0.006), (0, 0.006)], 10)
    for k in range(10):
        a = k * 2.4
        p += ball("#d9c27a", (0.06 + 0.018 * np.cos(a) * (k % 3) / 2, 0.026, 0.05 + 0.018 * np.sin(a) * (k % 3) / 2), 0.006, 4)
    return p


# ---------- área externa ----------

def net(color, a, b, c, nu, nv, r=0.004):
    """Rede de fios num quadrilátero a, b (lado de cima), c (canto de baixo de b): nu x nv vãos."""
    a, b, c = (np.array(q, float) for q in (a, b, c))
    d = a + (c - b)
    p = []
    for i in range(nu + 1):
        t = i / nu
        p += box_between(color, a + (b - a) * t, d + (c - d) * t, r)
    for j in range(nv + 1):
        t = j / nv
        p += box_between(color, a + (d - a) * t, b + (c - b) * t, r)
    return p


def box_between(color, a, b, r):
    """Fio fino e barato (caixa de 12 triângulos) de a até b."""
    a, b = np.array(a, float), np.array(b, float)
    ln = np.linalg.norm(b - a)
    c, v, n = box(color, (0, ln / 2, 0), (r * 2, ln, r * 2))[0]
    m = _basis(b - a)
    return [(c, v @ m.T + a, n @ m.T)]


@item
def gol():
    """Gol (3 x 1): traves brancas redondas na frente e a rede de fios atrás, dos lados e em cima."""
    w = "#f4f6f8"
    p = []
    for sx in (-1, 1):
        p += tube(w, (1.45 * sx, 0, 0.4), (1.45 * sx, 1.2, 0.4), 0.045, sides=10)
        p += path(w, [(1.45 * sx, 1.2, 0.38), (1.45 * sx, 1.18, -0.1), (1.45 * sx, 0.0, -0.46)], 0.018, sides=6)
        p += tube(w, (1.45 * sx, 0.01, 0.4), (1.45 * sx, 0.01, -0.46), 0.015, sides=6)
    p += tube(w, (-1.495, 1.2, 0.4), (1.495, 1.2, 0.4), 0.045, sides=10)
    p += tube(w, (-1.45, 0.01, -0.46), (1.45, 0.01, -0.46), 0.015, sides=6)
    netc = "#e2e2e2"
    p += net(netc, (-1.45, 1.2, 0.38), (1.45, 1.2, 0.38), (1.45, 1.18, -0.1), 24, 4)              # teto
    p += net(netc, (-1.45, 1.18, -0.1), (1.45, 1.18, -0.1), (1.45, 0.0, -0.46), 24, 10)            # fundo
    for sx in (-1, 1):
        x = 1.45 * sx
        for j in range(1, 10):
            y = 1.18 * j / 10
            zb = -0.1 - 0.36 * (1 - j / 10)
            p += box_between(netc, (x, y, 0.4), (x, y, zb), 0.004)
        for i in range(1, 4):
            z = 0.4 - 0.5 * i / 4
            p += box_between(netc, (x, 0, z - 0.36 * (1 - i / 4) * 0), (x, 1.19, z), 0.004)
    p += ball("#f4f6f8", (0.6, 0.11, 0.25), 0.11, 10)                                            # bola
    for k in range(5):
        a = k * 2 * np.pi / 5
        p += pblob("#1c1c1e", (0.6 + 0.1 * np.cos(a), 0.15, 0.25 + 0.1 * np.sin(a)), (0.05, 0.03, 0.05), sides=5)
    return p


@item
def cesta_basquete():
    """Cesta de basquete: base com peso, poste, tabela branca com quadrado, aro laranja e rede."""
    gray, white, orange = "#7d8590", "#f4f6f8", "#e67e22"
    p = rbox("#2b2b2e", (0, 0, -0.3), (0.5, 0.22, 0.42), 0.04)
    p += tube(gray, (0, 0.2, -0.36), (0, 2.72, -0.36), 0.05, sides=10)
    p += path(gray, [(0, 2.45, -0.36), (0, 2.6, -0.1), (0, 2.6, 0.02)], 0.03, sides=8)
    p += tube(gray, (0, 2.85, -0.36), (0, 2.85, 0.02), 0.03, sides=8)
    p += rbox(white, (0, 2.4, 0.05), (0.92, 0.62, 0.04), 0.012)
    for (cx, cy, w, h) in ((0, 2.53, 0.3, 0.012), (0, 2.75, 0.3, 0.012), (-0.144, 2.53, 0.012, 0.23), (0.144, 2.53, 0.012, 0.23)):
        p += box("#d32f2f", (cx, cy + h / 2, 0.072), (w, h, 0.004))
    for (cx, cy, w, h) in ((0, 2.4, 0.92, 0.02), (0, 3.0, 0.92, 0.02), (-0.45, 2.4, 0.02, 0.62), (0.45, 2.4, 0.02, 0.62)):
        p += box("#d32f2f", (cx, cy + h / 2, 0.071), (w, h, 0.004))
    p += box(orange, (0, 2.5, 0.09), (0.12, 0.06, 0.03))
    p += ring(orange, (0, 2.53, 0.26), 0.16, 0.009, 24, 5, "y")
    for k in range(12):                                                                          # rede
        a, b = k * 2 * np.pi / 12, (k + 1.5) * 2 * np.pi / 12
        p += box_between(white, (0.16 * np.cos(a), 2.52, 0.26 + 0.16 * np.sin(a)), (0.1 * np.cos(b), 2.3, 0.26 + 0.1 * np.sin(b)), 0.003)
        p += box_between(white, (0.16 * np.cos(b), 2.52, 0.26 + 0.16 * np.sin(b)), (0.1 * np.cos(a), 2.3, 0.26 + 0.1 * np.sin(a)), 0.003)
    p += ring(white, (0, 2.3, 0.26), 0.1, 0.004, 16, 3, "y")
    p += ball(orange, (0.3, 0.12, 0.3), 0.12, 10)                                                # bola
    p += ring("#1c1c1e", (0.3, 0.12, 0.3), 0.12, 0.004, 20, 3, "x") + ring("#1c1c1e", (0.3, 0.12, 0.3), 0.12, 0.004, 20, 3, "y")
    return p


@item
def rede_volei():
    """Rede de vôlei (6 x 1): postes, rede de malha com faixa branca e cabos esticados até o chão."""
    gray, white = "#7d8590", "#f4f6f8"
    p = []
    for sx in (-1, 1):
        p += tube(gray, (2.9 * sx, 0, 0), (2.9 * sx, 2.45, 0), 0.045, sides=10)
        p += ball(gray, (2.9 * sx, 2.45, 0), 0.05, 8)
        p += disc("#55595f", (2.9 * sx, 0, 0), 0.1, 0.03, sides=10)
        for sz in (-1, 1):
            p += box_between(white, (2.9 * sx, 2.38, 0), (2.96 * sx, 0, 0.46 * sz), 0.004)
    p += net("#2b2b2b", (-2.85, 2.34, 0), (2.85, 2.34, 0), (2.85, 1.58, 0), 57, 8, 0.004)
    p += box(white, (0, 2.36, 0), (5.72, 0.06, 0.02))
    p += box(white, (0, 1.56, 0), (5.72, 0.025, 0.012))
    for sx in (-1, 1):
        p += box(white, (2.86 * sx, 1.96, 0), (0.025, 0.8, 0.012))
    return p


@item
def espreguicadeira():
    """Espreguiçadeira de madeira (1 x 2): ripas, encosto inclinado, rodinhas, almofada, travesseiro e toalha."""
    wood = "#b88a56"
    p = []
    for sx in (-1, 1):
        p += rbox(wood, (0.33 * sx, 0.2, 0.15), (0.05, 0.05, 1.6), 0.012)                   # longarinas
        p += rbox(wood, (0.33 * sx, 0, 0.82), (0.05, 0.22, 0.05), 0.01)                      # pés
        p += disc("#2b2b2e", (0.36 * sx, 0.07, -0.6), 0.07, 0.03, "x", 12)                   # rodinhas
        p += rbox(wood, (0.33 * sx, 0.02, -0.6), (0.04, 0.18, 0.05), 0.01)
    for k in range(9):
        p += rbox(wood, (0, 0.23, -0.15 + k * 0.13), (0.68, 0.025, 0.1), 0.008)               # ripas
    back = []
    for k in range(5):
        back += rbox(wood, (0, 0, -k * 0.11), (0.62, 0.025, 0.09), 0.008)
    back += rbox("main:-0.08", (0, 0.025, -0.24), (0.58, 0.07, 0.52), 0.03)                   # almofada do encosto
    back += rbox("#ffffff", (0, 0.09, -0.42), (0.4, 0.07, 0.14), 0.03)                        # travesseiro
    p += moved(tilt(back, 38, "x"), (0, 0.26, -0.16))
    p += rbox("main", (0, 0.255, 0.4), (0.58, 0.07, 1.06), 0.03)                              # almofada
    for k in range(3):
        p += box("main:-0.1", (0, 0.326, 0.05 + k * 0.33), (0.56, 0.004, 0.01))
    p += capsule("#4fc3f7", (-0.2, 0.37, 0.78), (0.2, 0.37, 0.78), 0.04, 10)                  # toalha enrolada
    p += ring("#ffffff", (-0.12, 0.37, 0.78), 0.042, 0.006, 12, 3, "x") + ring("#ffffff", (0.12, 0.37, 0.78), 0.042, 0.006, 12, 3, "x")
    return p


def shirt(color, x, y, z, w=0.3, h=0.36):
    p = rbox(color, (x, y - h, z), (w, h, 0.012), 0.004)
    for sx in (-1, 1):
        p += moved(tilt(rbox(color, (0, -0.14, 0), (0.09, 0.14, 0.012), 0.004), 35 * sx, "z"), (x + (w / 2 - 0.02) * sx, y - 0.01, z))
    return p


@item
def varal():
    """Varal (3 x 1): dois postes em T, quatro fios, camisetas, toalhas, meias e prendedores."""
    steel, line = "#9aa3ad", "#f4f6f8"
    p = []
    for sx in (-1, 1):
        p += tube(steel, (1.4 * sx, 0, 0), (1.4 * sx, 1.62, 0), 0.03, sides=8)
        p += tube(steel, (1.4 * sx, 1.6, -0.3), (1.4 * sx, 1.6, 0.3), 0.022, sides=6)
        p += disc("#55595f", (1.4 * sx, 0, 0), 0.08, 0.03, sides=8)
    for z in (-0.25, -0.08, 0.08, 0.25):
        p += box_between(line, (-1.4, 1.6, z), (1.4, 1.58, z), 0.003)
    pegs = []
    for x, c in ((-0.9, "#e53935"), (-0.3, "#2e86c1"), (0.3, "#f1c40f")):
        p += shirt(c, x, 1.59, 0.08)
        pegs += [(x - 0.1, 0.08), (x + 0.1, 0.08)]
    for x, c, w in ((-0.6, "#f48fb1", 0.5), (0.55, "#ecf0f1", 0.5)):                          # toalhas
        p += rbox(c, (x, 1.59 - 0.56, -0.08), (w, 0.56, 0.012), 0.004)
        p += box("main", (x, 1.1, -0.073), (w - 0.02, 0.03, 0.004))
        pegs += [(x - w / 2 + 0.05, -0.08), (x + w / 2 - 0.05, -0.08)]
    for k, c in enumerate(("#27ae60", "#8e44ad", "#27ae60", "#8e44ad")):                      # meias
        x = 0.85 + k * 0.12
        p += rbox(c, (x, 1.59 - 0.2, 0.25), (0.06, 0.2, 0.01), 0.004)
        p += rbox(c, (x + 0.025, 1.39, 0.25), (0.1, 0.05, 0.01), 0.004)
        pegs.append((x, 0.25))
    for x, z in pegs:
        p += box(("#e53935", "#43a047", "#1e88e5")[int(abs(x) * 10) % 3], (x, 1.6, z), (0.012, 0.05, 0.02))
    return p


@item
def caixa_correio():
    """Caixa de correio americana num poste: corpo de cúpula, portinha, bandeirinha e número."""
    m = "main"
    p = rbox("#6b4a2b", (0, 0, 0), (0.09, 0.94, 0.09), 0.01)
    p += rbox("#6b4a2b", (0, 0.88, 0), (0.24, 0.06, 0.42), 0.01)
    p += rbox(m, (0, 0.94, 0), (0.32, 0.16, 0.5), 0.01)
    p += keep_above(lathe(m, (0, 1.1, -0.25), [(0, 0), (0.16, 0), (0.16, 0.5), (0, 0.5)], 20, "z"), 1.1)
    door = rbox("main:-0.15", (0, 0.94, 0.25), (0.33, 0.16, 0.02), 0.006)
    door += keep_above(disc("main:-0.15", (0, 1.1, 0.25), 0.165, 0.02, "z", 20), 1.1)
    p += door
    p += tube("#c9cfd5", (0, 1.06, 0.27), (0, 1.06, 0.3), 0.012, sides=6)                       # puxador
    p += tube("#f1c40f", (0.17, 1.05, -0.05), (0.17, 1.32, -0.05), 0.01, sides=6)               # bandeirinha
    p += box("#f1c40f", (0.17, 1.29, 0.02), (0.012, 0.07, 0.12))
    p += disc("#c9cfd5", (0.16, 1.05, -0.05), 0.02, 0.01, "x", 8)
    p += box("#f4f1ea", (-0.162, 1.0, 0), (0.004, 0.06, 0.16))                                  # número
    for k in range(3):
        p += box("#2b2b2e", (-0.165, 1.0, -0.045 + k * 0.045), (0.003, 0.04, 0.02))
    return p


@item
def escada_piscina():
    """Escada de piscina inox: corrimãos curvos, degraus antiderrapantes e flanges no deque."""
    c = "main"
    p = []
    for sx in (-1, 1):
        x = 0.3 * sx
        p += path(c, [(x, 0.0, -0.38), (x, 0.74, -0.38), (x, 0.88, -0.3), (x, 0.88, -0.02), (x, 0.74, 0.12), (x, 0.0, 0.16)], 0.025, sides=10)
        p += disc("main:0.1", (x, 0, -0.38), 0.05, 0.015, sides=12)
    for y in (0.05, 0.25, 0.45):
        p += rbox("main:-0.25", (0, y - 0.02, 0.14), (0.58, 0.04, 0.14), 0.012)
        for k in range(4):
            p += box("#3a3d44", (0, y + 0.021, 0.09 + k * 0.032), (0.52, 0.003, 0.012))
    return p


@item
def cachoeira_piscina():
    """Cachoeira de pedras na borda da piscina: a água cai do bico de pedra em curva até a espuma."""
    p = []
    rng = np.random.default_rng(8)
    for k, (x, y, z, s) in enumerate(((0, 0.5, -0.3, 0.55), (-0.32, 0.25, -0.15, 0.36), (0.34, 0.3, -0.12, 0.4), (-0.25, 0.7, -0.32, 0.36),
                                      (0.25, 0.75, -0.3, 0.34), (0.0, 0.9, -0.35, 0.36), (-0.38, 0.1, 0.15, 0.2), (0.38, 0.12, 0.18, 0.22))):
        tone = ("#8e9399", "#7d8187", "#9aa0a6", "#868b91")[k % 4]
        p += pblob(tone, (x, y, z + 0.06), (s, s * 0.9 * (0.8 + rng.random() * 0.3), s * 0.75), rng.uniform(-15, 15), sides=9)
    p += rbox("#7d8187", (0, 0.98, -0.05), (0.44, 0.06, 0.34), 0.025)                            # bico
    pts = [(1.0, 0.1)]
    for k in range(1, 9):
        t = k / 8
        pts.append((1.0 - 0.95 * t * t, 0.1 + 0.18 * t))
    for a, b in zip(pts, pts[1:]):
        p += tag(plank("#b8e6ff90", 0, a, b, 0.38, 0.02), "water_glass")
    for k in range(9):                                                                           # espuma
        p += pblob("#f4fbff", (-0.18 + k * 0.045, 0.05, 0.3 + 0.03 * np.sin(k * 2)), (0.09, 0.06, 0.08), sides=6)
    for x, z in ((-0.3, -0.05), (0.32, 0.0)):                                                    # plantinhas
        p += leaves("#3f8f3a", (x, 0.45, z), 5, 0.18, 0.05, 35, k * 20)
    return p


@item
def carro_antigo():
    """Carro antigo arredondado (2 x 3), frente em +z: para-lamas saltados, faixa branca nos pneus e cromados."""
    c, glass, chrome, black = "main", CAR_GLASS, "#e0e4e8", "#1c1c1e"
    p = rbox(c, (0, 0.3, 0), (1.44, 0.44, 2.7), 0.18)                                             # corpo
    p += rbox(c, (0, 0.56, 0.78), (1.16, 0.18, 1.06), 0.1)                                         # capô
    p += rbox(c, (0, 0.56, -0.98), (1.16, 0.14, 0.74), 0.1)                                        # porta-malas
    for sx in (-1, 1):
        for sz in (-1, 1):
            p += pblob(c, (0.66 * sx, 0.46, 0.93 * sz), (0.36, 0.46, 1.0), sides=12)              # para-lamas
            p += wheel((0.72 * sx, 0.32, 0.93 * sz), 0.32, black, 0.075, chrome, hub_r=0.05)
            p += ring("#f4f4f0", (0.75 * sx, 0.32, 0.93 * sz), 0.2, 0.03, 20, 4)               # faixa branca
            p += disc(chrome, (0.77 if sx > 0 else -0.79, 0.32, 0.93 * sz), 0.12, 0.02, "x", 14)    # calota
        p += rbox("#2b2b2e", (0.74 * sx, 0.24, 0), (0.12, 0.04, 0.9), 0.015)                     # estribo
        p += tube(chrome, (0.722 * sx, 0.55, -0.4), (0.722 * sx, 0.55, 0.4), 0.012, sides=6)      # friso
        p += lathe(HEADLIGHT, (0.62 * sx, 0.68, 1.3), [(0, 0), (0.08, 0), (0.08, 0.03), (0, 0.05)], 14, "z")   # faróis
        p += ring(chrome, (0.62 * sx, 0.68, 1.31), 0.085, 0.014, 16, 4, "z")
        p += rbox("#b02020", (0.6 * sx, 0.5, -1.38), (0.08, 0.12, 0.03), 0.01)                    # lanternas
    p += rbox(glass, (0, 0.72, -0.22), (1.26, 0.32, 1.3), 0.14, 0.22)                              # cabine
    p += rbox(c, (0, 1.0, -0.25), (1.06, 0.08, 1.02), 0.04, 0.05)                                  # teto
    for x, z in ((-0.56, 0.36), (0.56, 0.36), (-0.6, -0.25), (0.6, -0.25), (-0.56, -0.82), (0.56, -0.82)):   # colunas
        p += rbox(c, (x * 0.97, 0.72, z), (0.06, 0.32, 0.07), 0.015)
    p += rbox(chrome, (0, 0.38, 1.36), (0.5, 0.24, 0.04), 0.03)                                    # grade
    for k in range(7):
        p += box("#55595f", (-0.18 + k * 0.06, 0.5, 1.383), (0.015, 0.18, 0.006))
    for z in (1.38, -1.38):                                                                        # para-choques
        p += capsule(chrome, (-0.74, 0.3, z), (0.74, 0.3, z), 0.05, 10)
    p += pblob(chrome, (0, 0.67, 1.26), (0.04, 0.05, 0.12), sides=7)                               # enfeite do capô
    return p


# ---------- jardim ----------

def wall_leaves(colors, n, x0, x1, y0, y1, seed, size=(0.07, 0.06), dense_top=False, z=(-0.115, -0.06)):
    rng = np.random.default_rng(seed)
    p = []
    for k in range(n):
        t = rng.random()
        t = np.sqrt(t) if dense_top else t
        s = 0.7 + rng.random() * 0.6
        at = (x0 + rng.random() * (x1 - x0), y0 + t * (y1 - y0), z[0] + rng.random() * (z[1] - z[0]))
        p += blob(colors[k % len(colors)], at, (size[0] * s, size[1] * s, 0.012), rng.uniform(-35, 35), rng.uniform(-40, 40), 5)
    return p


def vines(n, x0, x1, top, seed, color="#5a4a2a"):
    rng = np.random.default_rng(seed)
    p = []
    for k in range(n):
        x = x0 + (x1 - x0) * (k + 0.5) / n
        pts = [(x + 0.08 * np.sin(j * 1.7 + seed + k), 0.04 + top * j / 6, -0.11) for j in range(7)]
        p += path(color, pts, 0.01, 0.004, 5)
    return p


@item
def hera():
    """Hera subindo pela parede: galhos e folhinhas em tons da cor da variação."""
    p = rbox("#5b4636", (0, 0, -0.07), (0.92, 0.06, 0.1), 0.01)
    p += vines(4, -0.45, 0.45, 1.45, 11)
    p += wall_leaves(["main", "main:0.12", "main:-0.12", "main:0.22"], 190, -0.47, 0.47, 0.06, 1.55, 11, (0.1, 0.085))
    return p


@item
def buganvilia():
    """Primavera (buganvília) na parede: galhos, folhas e cachos de flores na cor da variação, mais cheios em cima."""
    green = ["#3f8f3a", "#4e9d45", "#357a31"]
    p = rbox("#5b4636", (0, 0, -0.07), (0.92, 0.06, 0.1), 0.01)
    p += vines(3, -0.45, 0.45, 1.4, 37)
    p += wall_leaves(green, 110, -0.47, 0.47, 0.06, 1.45, 37, (0.09, 0.075))
    rng = np.random.default_rng(70)
    for k in range(26):
        x, y = rng.uniform(-0.45, 0.45), 0.5 + np.sqrt(rng.random()) * 0.95
        z = -0.06 + rng.random() * 0.02
        for j in range(3):
            a = j * 2.1 + k
            p += blob("main" if j % 2 else "main:0.2", (x + 0.03 * np.cos(a), y + 0.03 * np.sin(a), z), (0.05, 0.05, 0.015), rng.uniform(-30, 30), rng.uniform(-30, 30), 5)
    return p


@item
def trepadeira_vaso():
    """Trepadeira num vaso de barro com treliça em leque."""
    pot, wood = "#b5654a", "#a8794a"
    p = lathe(pot, (0, 0, 0), [(0, 0), (0.12, 0), (0.16, 0.22), (0.18, 0.24), (0.18, 0.28), (0.16, 0.28), (0.15, 0.24), (0, 0.24)], 16)
    p += disc("#4a3426", (0, 0.24, 0), 0.155, 0.02, sides=16)
    for a in (-30, -12, 0, 12, 30):                                                              # treliça em leque
        t = np.radians(a)
        p += tube(wood, (0.02 * np.sin(t), 0.24, -0.06), (0.24 * np.sin(t), 1.4, -0.1), 0.01, sides=5)
    for y in (0.6, 0.95, 1.25):
        w = 0.07 + (y - 0.24) * 0.17
        p += tube(wood, (-w, y, -0.08 - 0.03 * (y - 0.24)), (w, y, -0.08 - 0.03 * (y - 0.24)), 0.008, sides=5)
    p += moved(vines(3, -0.12, 0.12, 1.15, 5, "#4a6a2a"), (0, 0.22, 0.03))
    p += wall_leaves(["main", "main:0.12", "main:-0.12", "main:0.22"], 60, -0.2, 0.2, 0.3, 1.38, 5, (0.08, 0.07), z=(-0.12, 0.0))
    return p


def cannabis_leaf(color, at, yaw, pitch, s):
    """Folha palmada de 7 folíolos, saindo de at."""
    p = []
    for a in (-75, -50, -25, 0, 25, 50, 75):                     # folíolos em leque, no plano xy
        ln = s * (1.0 - abs(a) / 120)
        p += tilt(blob(color, (0, ln / 2, 0), (0.045 * s / 0.4, ln, 0.008), 0, 0, 5), -a, "z")
    p = tilt(p, 90 - pitch, "x")                                 # deita a folha, pontas para +z
    return moved(turn_y(p, yaw), at)


def cannabis(h, seed):
    rng = np.random.default_rng(seed)
    p = path("#4a7a2a", [(0, 0.02, 0), (0.01, h * 0.5, 0), (0, h, 0)], 0.022, 0.01, 6)
    tiers = 6
    for t in range(tiers):
        y = 0.18 * h + t * (h * 0.78) / tiers
        s = 0.37 * (1 - t / tiers * 0.65)
        for k in range(3):
            yaw = t * 60 + k * 120 + rng.uniform(-15, 15)
            d = np.array((np.sin(np.radians(yaw)), 0, np.cos(np.radians(yaw))))
            p += tube("#4a7a2a", (0, y, 0), tuple(d * s * 0.5 + (0, y + 0.04, 0)), 0.006, sides=4)
            p += cannabis_leaf(("#3f8f3a", "#357a31", "#4caf50")[(t + k) % 3], tuple(d * s * 0.5 + (0, y + 0.04, 0)), yaw, 25, s)
            p += pblob("#8bc34a", tuple(d * s * 0.3 + (0, y + 0.06, 0)), (0.05, 0.08, 0.05), sides=6)
    p += pblob("#8bc34a", (0, h + 0.04, 0), (0.07, 0.16, 0.07), sides=7)
    for k in range(10):
        a = k * 2.4
        p += ball("#e8a24a", (0.03 * np.cos(a), h + (k % 5) * 0.025, 0.03 * np.sin(a)), 0.006, 4)
    return p


@item
def pe_maconha():
    """Pé de cannabis no chão de terra: folhas palmadas em andares e os topos com flores."""
    p = lathe(SOIL, (0, 0, 0), [(0, 0), (0.3, 0), (0.2, 0.05), (0, 0.07)], 14)
    return p + cannabis(1.25, 3)


@item
def estufa():
    """Estufa de cultivo: barraca preta prateada por dentro, aberta na frente, luz roxa e uma planta no vaso."""
    black, silver, pole = "#2b2b2b", "#c7ccd2", "#55595f"
    p = []
    for sx in (-1, 1):
        p += box(black, (0.445 * sx, 0.9, 0), (0.012, 1.8, 0.9))
        p += box(silver, (0.435 * sx, 0.9, 0), (0.006, 1.78, 0.88))
    p += box(black, (0, 0.9, -0.445), (0.9, 1.8, 0.012)) + box(silver, (0, 0.9, -0.435), (0.88, 1.78, 0.006))
    p += box(black, (0, 1.8, 0), (0.9, 0.012, 0.9)) + box(silver, (0, 1.79, 0), (0.88, 0.006, 0.88))
    p += box(silver, (0, 0.006, 0), (0.88, 0.012, 0.88))
    for sx in (-1, 1):                                                                           # moldura
        p += box(pole, (0.44 * sx, 0.9, 0.44), (0.025, 1.8, 0.025))
    p += box(pole, (0, 1.79, 0.44), (0.9, 0.025, 0.025))
    p += capsule(black, (-0.42, 1.68, 0.45), (0.42, 1.68, 0.45), 0.05, 10)                        # porta enrolada
    for sx in (-1, 1):
        p += box(black, (0.38 * sx, 0.9, 0.45), (0.1, 1.8, 0.01))
        p += box("#55595f", (0.33 * sx, 0.9, 0.455), (0.008, 1.7, 0.006))                           # zíper
    for x in (-0.18, 0.18):
        p += tube("#2b2b2b", (x, 1.79, 0), (x, 1.6, 0), 0.003, sides=4)
    p += rbox("#1c1c1e", (0, 1.56, 0), (0.5, 0.04, 0.5), 0.01)                                     # luz
    p += tag(box("#c77dff", (0, 1.555, 0), (0.44, 0.006, 0.44)), "glow")
    p += lathe("#1c1c1e", (0, 0, 0), [(0, 0.012), (0.13, 0.012), (0.16, 0.26), (0, 0.26)], 12)     # vaso
    p += disc(SOIL, (0, 0.25, 0), 0.155, 0.015, sides=12)
    p += moved(scaled(cannabis(1.25, 9), (0.75, 0.85, 0.75)), (0, 0.26, 0))
    p += rbox("#f4f6f8", (0.32, 1.2, -0.38), (0.12, 0.12, 0.05), 0.02)                             # ventiladorzinho
    p += disc("#d0d4d8", (0.32, 1.26, -0.33), 0.06, 0.02, "z", 12)
    return p


# ---------- natureza e peças dos cenários prontos ----------

@item
def cerejeira():
    """Cerejeira florida: a árvore do kit em rosa, com pétalas caídas em volta do pé."""
    p = tree((1.8, 2.6, 1.8))
    low = [q for q in p if q[0] == "main"]                  # tira as folhinhas rosa do pé do tronco
    p = [q for q in p if q[0] != "main"] + keep_above(low, 0.8)
    rng = np.random.default_rng(12)
    for k in range(26):
        a, r = rng.random() * 2 * np.pi, 0.25 + rng.random() * 0.62
        p += blob("main:0.25" if k % 2 else "main", (r * np.cos(a), 0.008, r * np.sin(a)), (0.07, 0.01, 0.05), rng.random() * 180, sides=5)
    return p


@item
def salgueiro():
    """Salgueiro-chorão: tronco torto, copa larga e galhos compridos caindo como cortina."""
    bark = "#6b5440"
    p = path(bark, [(0, 0, 0), (0.05, 0.6, 0.02), (-0.04, 1.2, 0.0), (0.02, 1.7, -0.03)], 0.14, 0.08, 8)
    for a in (40, 160, 280):
        t = np.radians(a)
        p += path(bark, [(0, 0.1, 0), (0.3 * np.cos(t), 0.07, 0.3 * np.sin(t)), (0.45 * np.cos(t), 0.03, 0.45 * np.sin(t))], 0.07, 0.03, 6)  # raízes
    p += pblob("main", (0, 2.05, 0), (1.7, 0.75, 1.7), sides=11)
    p += pblob("main:0.1", (0.2, 2.25, -0.1), (1.0, 0.55, 1.0), sides=9)
    rng = np.random.default_rng(6)
    for k in range(46):                                                                      # galhos caindo
        a = 2 * np.pi * k / 46 + rng.random() * 0.1
        r = 0.72 + rng.random() * 0.12
        top = (r * np.cos(a), 1.95 + rng.random() * 0.15, r * np.sin(a))
        ln = 0.9 + rng.random() * 0.7
        bot = (top[0] * 1.08, top[1] - ln, top[2] * 1.08)
        p += tube(("main", "main:-0.1", "main:0.12")[k % 3], top, bot, 0.035, 0.012, 4)
    return p


@item
def girassol():
    """Três girassóis de alturas diferentes, folhas largas, pétalas amarelas e miolo marrom."""
    p = []
    for x, z, h, turn in ((-0.07, 0.03, 1.15, 10), (0.08, -0.05, 0.95, -20), (0.0, 0.08, 0.75, 30)):
        p += path("#4a7a2a", [(x, 0, z), (x + 0.02, h * 0.5, z), (x, h, z + 0.03)], 0.016, 0.012, 6)
        for y, sd in ((h * 0.35, 1), (h * 0.6, -1)):
            p += blob("#4f9a3a", (x + 0.08 * sd, y, z), (0.16, 0.02, 0.1), 0, -15 * sd, 6)
        head = disc("#6b3e1e", (0, 0, 0), 0.06, 0.03, "z", 14)
        for k in range(14):
            a = 2 * np.pi * k / 14
            head += tilt(blob("main", (0, 0.085, 0.012), (0.035, 0.06, 0.01), 0, 0, 5), np.degrees(a), "z")
        head = tilt(head, -20, "x")
        p += moved(turn_y(head, turn), (x, h + 0.02, z + 0.04))
    return p


@item
def lavanda():
    """Moita de lavanda: folhinhas cinza-esverdeadas e muitas espigas roxas."""
    p = []
    rng = np.random.default_rng(9)
    p += pblob("#7f9a7a", (0, 0.14, 0), (0.7, 0.3, 0.7), sides=9)
    for k in range(40):
        a, r = rng.random() * 2 * np.pi, np.sqrt(rng.random()) * 0.32
        x, z = r * np.cos(a), r * np.sin(a)
        top = (x * 1.3, 0.48 + rng.random() * 0.16, z * 1.3)
        p += tube("#6f8a5f", (x, 0.2, z), top, 0.006, sides=4)
        p += blob(("main", "main:-0.12", "main:0.12")[k % 3], top, (0.035, 0.12, 0.035), sides=5)
    return p


@item
def juncos():
    """Touceira de juncos de beira d'água, com taboas marrons."""
    p = []
    rng = np.random.default_rng(4)
    for k in range(26):
        a, r = rng.random() * 2 * np.pi, np.sqrt(rng.random()) * 0.3
        x, z = r * np.cos(a), r * np.sin(a)
        h = 0.7 + rng.random() * 0.6
        lean = (x * 0.35 + rng.uniform(-0.08, 0.08), z * 0.35 + rng.uniform(-0.08, 0.08))
        p += tube(("main", "main:-0.1", "main:0.15")[k % 3], (x, 0, z), (x + lean[0], h, z + lean[1]), 0.016, 0.004, 4)
        if k % 4 == 0:
            p += capsule("#6b3e1e", (x + lean[0] * 0.8, h * 0.8, z + lean[1] * 0.8), (x + lean[0] * 0.9, h * 0.92, z + lean[1] * 0.9), 0.025, 6)
    return p


@item
def vitoria_regia():
    """Folhas redondas de vitória-régia com a borda levantada e uma flor."""
    p = []
    for x, z, r in ((-0.15, -0.1, 0.26), (0.22, 0.12, 0.2), (-0.1, 0.28, 0.14), (0.25, -0.25, 0.12)):
        leaf = lathe("main", (0, 0, 0), [(0, 0.0), (r, 0.0), (r + 0.01, 0.035), (r - 0.005, 0.035), (r - 0.01, 0.012), (0, 0.012)], 18)
        leaf += box("main:-0.2", (r * 0.5, 0.013, 0), (r, 0.004, 0.012))                    # corte da folha
        p += moved(turn_y(leaf, x * 400), (x, 0.0, z))
    fl = []
    for ring_, (n, ln, up) in enumerate(((8, 0.07, 30), (6, 0.05, 55))):
        for k in range(n):
            a = 360 * k / n + ring_ * 20
            fl += turn_y(tilt(blob("#f8bbd0" if ring_ == 0 else "#ffffff", (0, ln / 2, 0), (0.035, ln, 0.012), 0, 0, 5), -(90 - up), "x"), a)
    fl += ball("#f4d03f", (0, 0.02, 0), 0.02, 6)
    p += moved(fl, (0.22, 0.03, 0.12))
    return p


@item
def cogumelos():
    """Tufo de cogumelos: dois vermelhos de pintas brancas e uns marronzinhos."""
    p = []
    for x, z, h, r, cap in ((-0.06, 0.02, 0.16, 0.08, "main"), (0.07, -0.04, 0.11, 0.06, "main"), (0.02, 0.09, 0.07, 0.04, "#a0693a"),
                            (-0.1, -0.08, 0.06, 0.035, "#a0693a"), (0.12, 0.08, 0.05, 0.03, "#c99a6a")):
        p += lathe("#f4efe2", (x, 0, z), [(0, 0), (r * 0.4, 0), (r * 0.3, h * 0.6), (r * 0.35, h), (0, h)], 8)
        p += lathe(cap, (x, h * 0.9, z), [(0, 0), (r, 0), (r * 0.9, r * 0.45), (r * 0.5, r * 0.8), (0, r * 0.9)], 12)
        if cap == "main":
            for k in range(6):
                a = k * 2.4
                p += ball("#ffffff", (x + r * 0.62 * np.cos(a), h * 0.9 + r * 0.5, z + r * 0.62 * np.sin(a)), r * 0.13, 5, 0.5)
    p += pblob("#5f8f4a", (0, 0.01, 0), (0.36, 0.03, 0.3), sides=7)                            # musgo
    return p


@item
def folhas_secas():
    """Monte de folhas secas varridas: montinho baixo e folhas soltas por cima e em volta (1 x 1)."""
    g = np.random.default_rng(7)
    cols = ["#c65a2e", "#d98a32", "#dcae3c", "#a8592d", "#8f4a2a"]
    p = pblob("#9a5a2a", (0, 0.11, 0), (0.78, 0.22, 0.66), sides=11)
    p += pblob("#b8692e", (0.06, 0.17, -0.03), (0.5, 0.18, 0.42), sides=9)
    for k in range(40):
        a, r = g.uniform(0, 2 * np.pi), np.sqrt(g.uniform(0, 1))
        x, z = np.cos(a) * r * 0.36, np.sin(a) * r * 0.3
        y = 0.13 + 0.09 * (1 - r * r)
        p += blob(cols[k % 5], (x, y, z), (0.09, 0.012, 0.06), g.uniform(0, 360), g.uniform(-25, 25), 5)
    for k in range(10):                                                                      # soltas no chão
        a, r = g.uniform(0, 2 * np.pi), g.uniform(0.36, 0.42)
        p += blob(cols[k % 5], (np.cos(a) * r, 0.008, np.sin(a) * r), (0.09, 0.012, 0.06), g.uniform(0, 360), 0, 5)
    return p


@item
def cacto():
    """Cacto de braços (saguaro) com flores rosadas, num montinho de areia."""
    p = lathe("#d9c08a", (0, 0, 0), [(0, 0), (0.3, 0), (0.2, 0.05), (0, 0.07)], 12)
    p += capsule("main", (0, 0.13, 0), (0, 1.25, 0), 0.12, 10)
    for sx, y0, up in ((-1, 0.45, 0.95), (1, 0.65, 1.05)):
        p += path("main", [(0, y0, 0), (0.26 * sx, y0, 0), (0.28 * sx, up, 0)], 0.075, sides=8)
        p += ball("main", (0.28 * sx, up, 0), 0.075, 8)
        p += ball("#f06292", (0.28 * sx, up + 0.08, 0), 0.04, 6)
    for k in range(10):                                                                     # espinhos (riscos)
        a = k * 2 * np.pi / 10
        p += box("main:0.25", (0.122 * np.cos(a), 0.65, 0.122 * np.sin(a)), (0.01, 1.0, 0.01))
    p += ball("#f06292", (0.03, 1.36, 0), 0.045, 6) + ball("#fdd835", (-0.04, 1.34, 0.03), 0.035, 6)
    return p


@item
def pier():
    """Píer de tábuas (2 x 4) sobre estacas, com cunhos de amarrar e uma escadinha na ponta."""
    wood = "main"
    p = []
    for k in range(26):
        z = -1.92 + k * 0.152
        p += rbox(("main", "main:-0.06", "main:0.05")[k % 3], (0, 0.26, z), (1.9, 0.04, 0.14), 0.01)
    for sx in (-1, 1):
        p += rbox("main:-0.2", (0.9 * sx, 0.2, 0), (0.1, 0.07, 3.96), 0.01)
        for z in (-1.85, -0.6, 0.6, 1.85):
            p += lathe("main:-0.3", (0.88 * sx, 0, z), [(0, 0), (0.07, 0), (0.07, 0.4), (0.06, 0.42), (0, 0.42)], 8)
    for z in (-1.0, 1.0):
        p += box("#3a3a3a", (0.75, 0.3, z), (0.04, 0.04, 0.2)) + box("#3a3a3a", (0.75, 0.31, z), (0.12, 0.03, 0.04))
    for k in range(3):                                                                       # escadinha
        p += rbox("main:-0.1", (0, 0.18 - k * 0.09, 1.97), (0.5, 0.03, 0.06), 0.008)
    return p


@item
def barquinho():
    """Barco a remo de madeira (1 x 2), com bancos e dois remos."""
    hull = lathe("main", (0, 0, 0), [(0, 0.02), (0.3, 0.02), (0.44, 0.18), (0.48, 0.34)], 18)
    hull += lathe("main:-0.25", (0, 0, 0), [(0.48, 0.34), (0.5, 0.36), (0.46, 0.37), (0.44, 0.33)], 18)
    hull += lathe("main:-0.12", (0, 0, 0), [(0.44, 0.33), (0.4, 0.18), (0.28, 0.06), (0, 0.05)], 18)
    p = scaled(hull, (0.85, 1, 1.9))   # o casco é redondo de raio 0,5: estica para 0,85 x 1,9
    for z in (-0.35, 0.3):
        p += rbox("main:0.1", (0, 0.24, z), (0.72, 0.04, 0.16), 0.01)
    for sx in (-1, 1):
        p += tube("#c9a574", (0.2 * sx, 0.3, -0.1), (0.42 * sx, 0.36, 0.6), 0.014, sides=6)
        p += rbox("#c9a574", (0.44 * sx, 0.33, 0.7), (0.08, 0.02, 0.24), 0.008)
    return p


def stone_blocks(color, x0, x1, y0, y1, z, d, rng, missing=0.0):
    """Blocos de pedra desencontrados de x0 a x1 (fiadas de 0,3), alguns faltando no alto."""
    p = []
    rows = int((y1 - y0) / 0.3)
    for r in range(rows):
        y = y0 + r * 0.3
        x = x0 - (0.25 if r % 2 else 0)
        while x < x1 - 0.02:
            a, b = max(x, x0), min(x + 0.5, x1)
            if b - a > 0.05 and rng.random() > missing * (r / max(rows - 1, 1)):
                tone = ("main", "main:-0.08", "main:0.06", "main:-0.04")[int(rng.random() * 4)]
                p += rbox(tone, ((a + b) / 2, y, z), (b - a - 0.02, 0.28, d), 0.03)
            x += 0.5
    return p


def ivy_on(x0, x1, y0, y1, z, rng, n):
    p = []
    for k in range(n):
        p += blob(("#3f8f3a", "#4e9d45", "#357a31")[k % 3], (rng.uniform(x0, x1), y0 + (y1 - y0) * rng.random() ** 1.5, z + rng.uniform(-0.02, 0.02)),
                  (0.09, 0.08, 0.02), rng.uniform(-30, 30), rng.uniform(-30, 30), 5)
    return p


@item
def arco_ruina():
    """Arco de pedra antigo, meio quebrado, com hera subindo (3 x 1)."""
    rng = np.random.default_rng(21)
    p = []
    for sx in (-1, 1):                                                                       # pilares
        p += stone_blocks("main", 1.05 * sx - 0.3, 1.05 * sx + 0.3, 0, 2.1 if sx < 0 else 1.5, 0, 0.6, rng)
    for k in range(9):                                                                       # aduelas do arco (falta um pedaço)
        if k in (6, 7):
            continue
        a = np.pi - k * np.pi / 8
        c = (0.75 * np.cos(a), 2.1 + 0.75 * np.sin(a))
        b = rbox("main:-0.05" if k % 2 else "main", (0, -0.15, 0), (0.32, 0.3, 0.6), 0.03)
        p += moved(tilt(b, np.degrees(a) - 90, "z"), (c[0], c[1], 0))
    for k in range(5):                                                                       # pedras caídas
        p += rbox("main:-0.08", (rng.uniform(0.3, 1.3), 0, rng.uniform(-0.3, 0.3)), (0.4, 0.22, 0.3), 0.04)
    p += ivy_on(-1.35, -0.75, 0.1, 2.3, 0.31, rng, 40) + ivy_on(0.75, 1.35, 0.1, 1.5, 0.31, rng, 22)
    p += ivy_on(-1.35, -0.75, 0.1, 1.8, -0.31, rng, 20)
    return p


@item
def muro_ruina():
    """Pedaço de muro de pedra caído, com hera e blocos no chão (3 x 1)."""
    rng = np.random.default_rng(33)
    p = []
    for k, (x0, x1, top) in enumerate(((-1.45, -0.5, 1.8), (-0.5, 0.4, 1.2), (0.4, 1.45, 0.6))):
        p += stone_blocks("main", x0, x1, 0, top, 0, 0.45, rng, missing=0.5)
    for k in range(7):
        p += rbox(("main", "main:-0.08")[k % 2], (rng.uniform(-0.2, 1.4), 0, rng.uniform(0.15, 0.3) * (1 if k % 2 else -1)), (0.42, 0.25, 0.28), 0.04)
    p += ivy_on(-1.45, 0.2, 0.05, 1.7, 0.24, rng, 46) + ivy_on(-1.45, -0.6, 0.05, 1.6, -0.24, rng, 16)
    return p


@item
def lanterna_pedra():
    """Lanterna de pedra japonesa (tōrō): base, haste, caixa de luz acesa e telhadinho curvo."""
    p = lathe("main", (0, 0, 0), [(0, 0), (0.28, 0), (0.28, 0.08), (0.18, 0.12), (0, 0.12)], 6)
    p += lathe("main", (0, 0.12, 0), [(0.09, 0), (0.08, 0.5), (0, 0.5)], 8)
    p += lathe("main:0.05", (0, 0.6, 0), [(0, 0), (0.2, 0), (0.2, 0.06), (0, 0.06)], 6)
    p += rbox("main", (0, 0.66, 0), (0.26, 0.26, 0.26), 0.02)
    p += tag(box("#ffd98a", (0, 0.79, 0), (0.28, 0.12, 0.12)), "glow") + tag(box("#ffd98a", (0, 0.79, 0), (0.12, 0.12, 0.28)), "glow")
    p += lathe("main:-0.05", (0, 0.92, 0), [(0, 0), (0.34, 0), (0.36, 0.03), (0.2, 0.12), (0.06, 0.18), (0, 0.18)], 6)
    p += ball("main", (0, 1.12, 0), 0.05, 6)
    return p


@item
def moinho():
    """Moinho de vento de torre redonda (3 x 3): telhado cônico, porta, janelinhas e quatro pás."""
    p = lathe("main", (0, 0, 0), [(1.0, 0), (0.95, 0.2), (0.72, 3.4), (0, 3.4)], 16)
    p += lathe("#7a3b2a", (0, 3.35, 0), [(0, 0), (0.86, 0), (0.86, 0.06), (0.1, 1.1), (0, 1.15)], 16)
    p += rbox("#6b4a2b", (0, 0, 0.92), (0.5, 0.95, 0.12), 0.02)
    for y in (1.4, 2.4):
        p += box("#2b3a4a", (0, y, 0.84 - (y - 1.4) * 0.07), (0.25, 0.32, 0.06))
    hub = (0, 3.0, 0.82)
    p += disc("#5a3d2b", hub, 0.12, 0.12, "z", 10)
    for k in range(4):
        blade = rbox("#e8dcc4", (0, 0.25, 0), (0.42, 1.55, 0.03), 0.01)
        for j in range(5):
            blade += box("#8a6a46", (0, 0.35 + j * 0.3, 0.018), (0.42, 0.02, 0.01))
        blade += box("#8a6a46", (0, 1.02, 0.018), (0.02, 1.55, 0.01))
        p += moved(tilt(blade, 45 + k * 90, "z"), (hub[0], hub[1], hub[2] + 0.13))
    return p


@item
def poste_antigo():
    """Poste antigo de ferro: base torneada, haste fina e lanterna de quatro vidros acesa."""
    iron = "main"
    p = lathe(iron, (0, 0, 0), [(0, 0), (0.16, 0), (0.16, 0.08), (0.1, 0.16), (0.07, 0.45), (0.045, 0.5), (0, 0.5)], 10)
    p += tube(iron, (0, 0.5, 0), (0, 2.5, 0), 0.04, 0.035, 10)
    p += ring(iron, (0, 1.2, 0), 0.05, 0.012, 12, 4, "y") + ring(iron, (0, 2.2, 0), 0.045, 0.012, 12, 4, "y")
    p += lathe(iron, (0, 2.5, 0), [(0, 0), (0.1, 0), (0.12, 0.04), (0, 0.04)], 8)
    p += tag(lathe("#ffe2a8", (0, 2.54, 0), [(0, 0), (0.1, 0), (0.13, 0.32), (0, 0.32)], 4), "glow")
    for k in range(4):
        a = np.radians(45 + k * 90)
        p += tube(iron, (0.1 * np.cos(a), 2.54, 0.1 * np.sin(a)), (0.13 * np.cos(a), 2.86, 0.13 * np.sin(a)), 0.012, sides=4)
    p += lathe(iron, (0, 2.86, 0), [(0, 0), (0.17, 0), (0.06, 0.14), (0, 0.2)], 8)
    p += ball(iron, (0, 3.08, 0), 0.03, 6)
    return p


@item
def barraca_cafe():
    """Quiosque de café (2 x 2): balcão de madeira, toldo listrado, máquina de café, xícaras e plaquinha."""
    wood = "#8a5a2b"
    p = rbox(wood, (0, 0, 0.2), (1.7, 1.0, 0.7), 0.02)
    p += rbox("#f4f1ea", (0, 1.0, 0.2), (1.8, 0.05, 0.8), 0.01)
    for k in range(6):
        p += box("#6f4722", (-0.75 + k * 0.3, 0.5, 0.556), (0.02, 0.92, 0.01))
    for sx in (-1, 1):
        p += tube(wood, (0.85 * sx, 0, -0.15), (0.85 * sx, 2.1, -0.15), 0.035, sides=6)
        p += tube(wood, (0.85 * sx, 1.0, 0.5), (0.85 * sx, 1.95, 0.75), 0.025, sides=6)
    for k in range(8):                                                                        # toldo
        x = -0.875 + k * 0.25
        st = rbox("main" if k % 2 == 0 else "#f4f1ea", (0, 0, 0), (0.25, 0.04, 1.2), 0.005)
        p += moved(tilt(st, 18, "x"), (x, 2.0, 0.28))
    p += rbox("#55595f", (-0.45, 1.05, 0.05), (0.4, 0.42, 0.32), 0.04)                         # máquina
    p += tube("#cfd6dc", (-0.45, 1.2, 0.22), (-0.45, 1.12, 0.26), 0.02, sides=6)
    for x in (0.1, 0.3, 0.5):
        p += lathe("#ffffff", (x, 1.05, 0.3), [(0, 0), (0.035, 0), (0.045, 0.06), (0, 0.06)], 8)
    p += rbox("#2b2b2e", (0.6, 0, 0.85), (0.4, 0.6, 0.04), 0.01)                               # plaquinha
    p += box("#f4f1ea", (0.6, 0.42, 0.874), (0.3, 0.06, 0.004)) + box("#f4f1ea", (0.6, 0.3, 0.874), (0.24, 0.03, 0.004))
    return p


@item
def rocha():
    """Rocha grande facetada, de três blocos encostados, com musgo e líquen por cima (2 x 2)."""
    p = pblob("main", (0, 0.54, 0), (1.5, 1.0, 1.25), 20, sides=7)
    p += pblob("main:-0.08", (0.4, 0.36, 0.25), (0.8, 0.66, 0.7), -30, sides=6)
    p += pblob("main:0.06", (-0.45, 0.3, -0.2), (0.7, 0.55, 0.6), 50, sides=6)
    rng = np.random.default_rng(15)
    for k in range(12):
        a, r = rng.random() * 2 * np.pi, rng.random() * 0.4
        p += pblob(("#5f8f4a", "#6f9f55", "#8fae6a")[k % 3], (r * np.cos(a) * 1.2, 0.9 + 0.08 * (1 - r), r * np.sin(a)), (0.32, 0.07, 0.26), rng.random() * 180, sides=6)
    for k in range(5):
        p += ball("#d8d0a8", (rng.uniform(-0.5, 0.5), 0.62 + rng.random() * 0.2, 0.55), 0.04, 5, 0.3)  # líquen
    return p


@item
def tronco():
    """Tronco caído coberto de musgo, com cogumelinhos (2 x 1)."""
    bark = "main"
    p = lathe(bark, (-0.85, 0.2, 0), [(0, 0), (0.2, 0), (0.2, 1.7), (0, 1.7)], 10, "x")
    p += disc("#c9a574", (-0.86, 0.2, 0), 0.17, 0.02, "x", 10)
    p += ring("#a0784e", (-0.85, 0.2, 0), 0.1, 0.012, 12, 3, "x")
    p += disc("#c9a574", (0.85, 0.2, 0), 0.17, 0.02, "x", 10)
    p += path(bark, [(0.2, 0.3, 0.1), (0.35, 0.55, 0.2), (0.4, 0.7, 0.18)], 0.05, 0.03, 6)          # galho
    rng = np.random.default_rng(8)
    for k in range(12):
        x = rng.uniform(-0.75, 0.75)
        p += pblob(("#5f8f4a", "#6f9f55")[k % 2], (x, 0.37, rng.uniform(-0.08, 0.08)), (0.25, 0.06, 0.2), sides=6)
    for x in (-0.4, -0.3, 0.5):
        p += lathe("#f4efe2", (x, 0.18, 0.19), [(0, 0), (0.012, 0), (0.01, 0.05), (0, 0.05)], 6)
        p += lathe("#c99a6a", (x, 0.22, 0.19), [(0, 0), (0.035, 0), (0.02, 0.02), (0, 0.025)], 8)
    return p


# ---------- miudezas do chão e pontos de interesse dos cenários ----------

@item
def capim():
    """Tufo de capim: folhas finas e compridas, umas mais claras que as outras (bem leve, para espalhar aos montes)."""
    rng = np.random.default_rng(3)
    p = []
    for k in range(11):
        a = 2 * np.pi * k / 11 + rng.uniform(-0.2, 0.2)
        r0 = rng.uniform(0.0, 0.06)
        h = rng.uniform(0.22, 0.42)
        lean = rng.uniform(0.06, 0.16)
        base = (r0 * np.cos(a), 0, r0 * np.sin(a))
        tip = ((r0 + lean) * np.cos(a), h, (r0 + lean) * np.sin(a))
        p += tube(("main", "main:-0.1", "main:0.12")[k % 3], base, tip, 0.018, 0.002, 3)
    return p


@item
def samambaia():
    """Samambaia de mato: folhas compridas abertas em roda, as de dentro mais em pé."""
    p = leaves("main", (0, 0.04, 0), 8, 0.46, 0.13, 22, 0, 0.02)
    p += leaves("main:0.1", (0, 0.05, 0), 6, 0.36, 0.11, 48, 30, 0.02)
    p += leaves("main:-0.1", (0, 0.05, 0), 3, 0.22, 0.07, 70, 10, 0.02)
    return p


@item
def flores_campo():
    """Florzinhas do campo misturadas no meio do mato: brancas, amarelas, lilás e azuis."""
    rng = np.random.default_rng(11)
    p = []
    cols = ["#ffffff", "#f4d03f", "#b39ddb", "#7fa7e0", "#ffffff", "#f8bbd0"]
    for k in range(16):
        a, r = rng.random() * 2 * np.pi, np.sqrt(rng.random()) * 0.24
        x, z = r * np.cos(a), r * np.sin(a)
        h = rng.uniform(0.14, 0.32)
        top = (x + rng.uniform(-0.03, 0.03), h, z + rng.uniform(-0.03, 0.03))
        p += box_between("#5a8f3a", (x, 0, z), top, 0.006)
        p += ball(cols[k % len(cols)], top, rng.uniform(0.022, 0.032), 5, 0.6)
    for k in range(7):
        a = 2 * np.pi * k / 7
        p += tube("main", (0.1 * np.cos(a), 0, 0.1 * np.sin(a)), (0.2 * np.cos(a), 0.16, 0.2 * np.sin(a)), 0.016, 0.002, 3)
    return p


@item
def ponte_madeira():
    """Pontezinha de madeira em arco (2 x 4) para cruzar um riacho, com corrimão dos dois lados."""
    p = []
    lift = lambda z: 0.06 + 0.42 * np.cos(np.pi * z / 4.2)
    for k in range(25):                                                               # tábuas
        z = -1.86 + k * 0.155
        y = lift(z)
        a, b = (lift(z - 0.07), z - 0.07), (lift(z + 0.07), z + 0.07)
        p += plank(("main", "main:-0.07", "main:0.05")[k % 3], 0, (a[0] + 0.02, a[1]), (b[0] + 0.02, b[1]), 1.2, 0.05)
    zs = np.linspace(-1.95, 1.95, 9)
    for sx in (-1, 1):
        p += path("main:-0.2", [(0.56 * sx, lift(z) - 0.06, z) for z in zs], 0.05, sides=6)   # vigas
        top = [(0.66 * sx, lift(z) + 0.62, z) for z in np.linspace(-1.7, 1.7, 7)]
        p += path("main:-0.1", top, 0.035, sides=6)
        for (x, y, z) in top[::2]:
            p += tube("main:-0.15", (x, lift(z) - 0.02, z), (x, y + 0.04, z), 0.045, sides=6)
    for sz in (-1, 1):                                                                # pedras das cabeceiras
        p += rbox("#9a968c", (0, 0, 1.85 * sz), (1.4, 0.1, 0.28), 0.04)
    return p


@item
def cabana():
    """Cabana de lenhador (5 x 4): paredes de toras, varandinha, janelas com floreira e chaminé de pedra."""
    log = "main"
    p = rbox("#8e8a80", (0, 0, -0.35), (3.8, 0.2, 2.6), 0.03)                          # alicerce de pedra
    p += gable_house(3.6, 2.4, 2.1, 1.3, "main:-0.25", "#6b3f2a", z0=-0.35, eave=0.35)
    for k in range(8):                                                                 # toras
        y = 0.32 + k * 0.245
        tone = ("main", "main:-0.06", "main:0.05")[k % 3]
        for z in (0.87, -1.57):
            p += tube(tone, (-1.92, y, z), (1.92, y, z), 0.12, sides=7)
        for x in (-1.82, 1.82):
            p += tube(tone, (x, y + 0.12, -1.67), (x, y + 0.12, 0.97), 0.12, sides=7)
    p += rbox("#4a2f1e", (0.55, 0.2, 1.0), (0.8, 1.55, 0.08), 0.02)                    # porta
    p += ball("#d4a84a", (0.85, 0.95, 1.05), 0.035, 6)
    for x, z, side in ((-0.95, 1.0, False), (0, -1.7, False), (1.95, -0.4, True), (-1.95, -0.4, True)):
        win = rbox("#5a3a24", (0, 0.95, 0), (0.78, 0.68, 0.06), 0.01) + box("#2b3a4a", (0, 1.29, 0.02), (0.6, 0.5, 0.04))
        win += box("#5a3a24", (0, 1.29, 0.045), (0.04, 0.5, 0.02)) + box("#5a3a24", (0, 1.29, 0.045), (0.6, 0.04, 0.02))
        if not side and z > 0:
            win += rbox("#7a4a2a", (0, 0.78, 0.12), (0.8, 0.16, 0.22), 0.01)
            for j in range(6):
                win += ball(("#e85d75", "#f4d03f", "#ffffff")[j % 3], (-0.3 + j * 0.12, 0.98, 0.12), 0.05, 5)
        if side:
            win = turn_y(win, 90 if x > 0 else -90)
        elif z < 0:
            win = turn_y(win, 180)
        p += moved(win, (x, 0, z))
    p += rbox("#8a6a46", (0, 0, 1.3), (3.6, 0.14, 0.8), 0.01)                           # varanda
    for sx in (-1, 1):
        p += tube("#6b4a2b", (1.7 * sx, 0.14, 1.62), (1.7 * sx, 1.95, 1.62), 0.07, sides=6)
    p += plank("#6b3f2a", 0, (2.12, 0.95), (1.86, 1.8), 3.9, 0.06)
    p += rbox("#6b4a2b", (-1.0, 0.14, 1.32), (1.1, 0.06, 0.32), 0.01)                   # banco
    for sx in (-1, 1):
        p += box("#6b4a2b", (-1.0 + 0.45 * sx, 0.3, 1.32), (0.06, 0.32, 0.28))
    for k in range(16):                                                                 # chaminé de pedra
        y = k * 0.25
        w = 0.62 if k < 9 else 0.46
        p += rbox(("#9a968c", "#8a867c", "#a8a49a")[k % 3], (2.12, y, -0.45), (w * (1.0 if k % 2 else 0.94), 0.24, w * (0.94 if k % 2 else 1.0)), 0.03)
    p += rbox("#6f6b62", (2.12, 4.0, -0.45), (0.52, 0.08, 0.52), 0.02)
    return p


@item
def lenha():
    """Pilha de lenha (2 x 1) entre dois esteios, com um telhadinho de tábua."""
    p = []
    for row, n in enumerate((8, 7, 7, 6, 5)):
        y = 0.1 + row * 0.17
        x0 = -(n - 1) * 0.105
        for k in range(n):
            x = x0 + k * 0.21 + (0.04 if row % 2 else 0)
            tone = ("main", "main:-0.08", "main:0.06")[(k + row) % 3]
            p += tube(tone, (x, y, -0.32), (x, y, 0.32), 0.09, sides=7)
            p += disc("#d8b27a", (x, y, 0.32), 0.075, 0.015, "z", 7)
    for sx in (-1, 1):
        p += tube("#5a3d2b", (0.9 * sx, 0, 0), (0.9 * sx, 1.15, 0), 0.05, sides=6)
    p += plank("#6b4a2b", 0, (1.2, -0.42), (1.08, 0.46), 2.0, 0.04)
    return p


@item
def toco_machado():
    """Toco de rachar lenha com o machado cravado e umas achas pelo chão."""
    p = lathe("main", (0, 0, 0), [(0, 0), (0.3, 0), (0.25, 0.06), (0.22, 0.4), (0, 0.4)], 10)
    p += disc("#d8b27a", (0, 0.4, 0), 0.21, 0.012, "y", 10)
    p += ring("#a0784e", (0, 0.41, 0), 0.12, 0.008, 12, 3, "y")
    head = rbox("#6f7377", (0, -0.05, 0), (0.05, 0.16, 0.2), 0.01)
    handle = tube("#a87a48", (0, 0.05, -0.06), (0, 0.45, -0.32), 0.022, sides=6)
    p += moved(head + handle, (0.05, 0.4, 0.0))
    for x, z, yaw in ((-0.3, 0.25, 30), (0.32, 0.2, -50), (-0.22, -0.3, 80)):     # achas
        p += moved(turn_y(extrude("#c9a574", [(-0.06, 0.0), (0.06, 0.0), (0.0, 0.1)], -0.18, 0.18), yaw), (x, 0, z))
    return p


@item
def poco():
    """Poço de pedra (2 x 2) com telhadinho, manivela e balde."""
    p = lathe("main", (0, 0, 0), [(0, 0), (0.78, 0), (0.78, 0.72), (0.6, 0.72), (0.6, 0.12), (0, 0.12)], 14)
    for k in range(3):
        p += ring("main:-0.15", (0, 0.22 + k * 0.22, 0), 0.785, 0.012, 14, 3, "y")
    p += disc("#2f5f7a", (0, 0.3, 0), 0.59, 0.02, "y", 14)
    for sx in (-1, 1):
        p += rbox("#6b4a2b", (0.68 * sx, 0.6, 0), (0.1, 1.3, 0.1), 0.01)
    p += tube("#5a3d2b", (-0.72, 1.4, 0), (0.78, 1.4, 0), 0.04, sides=6)               # manivela
    p += tube("#5a3d2b", (0.78, 1.4, 0), (0.78, 1.25, 0.12), 0.02, sides=5)
    p += tube("#d8c49a", (0, 1.38, 0), (0, 0.95, 0), 0.008, sides=4)
    p += lathe("#8a6a46", (0, 0.78, 0), [(0, 0), (0.1, 0), (0.13, 0.18), (0, 0.18)], 8)
    p += ring("#3a3a3a", (0, 0.95, 0), 0.12, 0.008, 10, 3, "y")
    for sx in (-1, 1):                                                                 # telhado
        sl = tilt(rbox("#7a3b2a", (0, 0, 0), (0.95, 0.04, 1.5), 0.01), -32 * sx, "z")
        p += moved(sl, (0.4 * sx, 1.82, 0))
    p += rbox("#5a2b1e", (0, 2.08, 0), (0.08, 0.06, 1.52), 0.01)
    return p


@item
def placa_trilha():
    """Placa de trilha: um poste com três setas de madeira apontando para lados diferentes."""
    p = tube("main:-0.2", (0, 0, 0), (0, 1.55, 0), 0.05, sides=6)
    p += lathe("main:-0.25", (0, 1.55, 0), [(0, 0), (0.07, 0), (0, 0.1)], 6)
    for y, yaw, ln in ((1.35, 20, 0.38), (1.1, 140, 0.36), (0.85, -100, 0.34)):
        arrow = extrude(("main", "main:0.08", "main:-0.05")[int(y * 10) % 3], [(0.04, -0.08), (ln, -0.08), (ln + 0.1, 0.0), (ln, 0.08), (0.04, 0.08)], -0.02, 0.02)
        arrow += box("#f4ead4", (ln * 0.5, 0.0, 0.024), (ln * 0.6, 0.02, 0.004))
        p += moved(turn_y(arrow, yaw), (0, y, 0))
    return p


@item
def fardos_feno():
    """Fardos de feno (2 x 2): um rolo deitado e dois fardos quadrados empilhados."""
    p = lathe("main", (-0.35, 0.5, -0.3), [(0, -0.5), (0.5, -0.5), (0.5, 0.5), (0, 0.5)], 14, "x")
    p += ring("main:-0.12", (-0.85, 0.5, -0.3), 0.32, 0.012, 14, 3, "x") + ring("main:-0.12", (-0.85, 0.5, -0.3), 0.18, 0.012, 12, 3, "x")
    p += ring("main:-0.12", (0.15, 0.5, -0.3), 0.32, 0.012, 14, 3, "x")
    p += rbox("main:0.05", (0.45, 0.0, 0.45), (0.9, 0.42, 0.5), 0.04)
    p += rbox("main:-0.04", (0.4, 0.42, 0.42), (0.85, 0.4, 0.48), 0.04)
    for y in (0.0, 0.42):
        for dx in (-0.2, 0.2):
            p += box("#8a6a3a", (0.43 + dx, y + 0.2, 0.45), (0.02, 0.43, 0.52))
    return p


@item
def espantalho():
    """Espantalho de palha: camisa xadrez, chapéu de palha, cabeça de saco e palha saindo das mangas."""
    p = tube("#6b4a2b", (0, 0, 0), (0, 1.75, 0), 0.04, sides=6)
    p += tube("#6b4a2b", (-0.4, 1.35, 0), (0.4, 1.35, 0), 0.03, sides=6)
    p += rbox("main", (0, 0.85, 0), (0.5, 0.62, 0.26), 0.06)                            # camisa
    p += rbox("main", (0, 1.25, 0), (0.76, 0.2, 0.22), 0.05)
    for x in (-0.12, 0.12):
        p += box("main:-0.2", (x, 1.15, 0.135), (0.03, 0.62, 0.01))
    p += box("main:-0.2", (0, 1.05, 0.135), (0.5, 0.03, 0.01)) + box("main:-0.2", (0, 1.3, 0.115), (0.76, 0.03, 0.01))
    p += rbox("#4a5f7a", (0, 0.45, 0), (0.42, 0.42, 0.22), 0.04)                         # calça
    p += ball("#d8c49a", (0, 1.58, 0), 0.17, 8)                                          # cabeça de saco
    for x in (-0.06, 0.06):
        p += box("#3a3a3a", (x, 1.62, 0.16), (0.035, 0.035, 0.01))
    p += box("#3a3a3a", (0, 1.52, 0.162), (0.1, 0.012, 0.01))
    p += lathe("#e2c06a", (0, 1.68, 0), [(0, 0), (0.33, 0), (0.33, 0.02), (0.15, 0.04), (0.13, 0.2), (0, 0.21)], 10)
    for sx in (-1, 1):
        for k in range(4):
            a = np.radians(-30 + k * 20)
            p += tube("#e2c06a", (0.38 * sx, 1.26, 0), (0.38 * sx + 0.1 * sx * np.cos(a), 1.26 + 0.1 * np.sin(a), 0.03 * k - 0.04), 0.012, 0.004, 3)
    return p


@item
def cesta_macas():
    """Cesta de vime cheia de maçãs, com umas caídas do lado."""
    p = lathe("main", (0, 0, 0), [(0, 0), (0.15, 0), (0.19, 0.18), (0.17, 0.18), (0.13, 0.02), (0, 0.02)], 12)
    for k in range(3):
        p += ring("main:-0.15", (0, 0.05 + k * 0.05, 0), 0.165 + k * 0.012, 0.008, 12, 3, "y")
    p += ring("main:-0.1", (0, 0.18, 0), 0.18, 0.015, 14, 4, "y")
    rng = np.random.default_rng(2)
    for k in range(7):
        a, r = k * 0.9, 0.08 if k else 0.0
        p += ball(("#c0392b", "#d9483b", "#a93226")[k % 3], (r * np.cos(a), 0.18 + (0.03 if not k else 0), r * np.sin(a)), 0.055, 7)
    for x, z in ((0.22, 0.1), (-0.12, 0.22)):
        p += ball("#c0392b", (x, 0.055, z), 0.055, 7)
    return p


@item
def cerca_rustica():
    """Cerca rústica de troncos (3 x 1): três moirões e duas travessas tortinhas por vão."""
    p = []
    xs = (-1.45, 0.0, 1.45)
    for i, x in enumerate(xs):
        p += tube("main:-0.12", (x, 0, 0), (x + 0.02, 0.95, 0.01), 0.07, 0.06, 7)
    for a, b in zip(xs, xs[1:]):
        for y, dy in ((0.4, 0.05), (0.78, -0.04)):
            p += tube("main", (a, y, 0.06), (b, y + dy, 0.06), 0.045, sides=6)
    return p


# ---------- helpers extra (V2 low-poly) ----------

def _rot_y(pieces, deg, pivot=(0, 0, 0)):
    """Gira peças em volta do eixo y (graus), passando por pivot."""
    t = np.radians(deg)
    c, s_ = np.cos(t), np.sin(t)
    m = np.array([[c, 0, s_], [0, 1, 0], [-s_, 0, c]])
    pv = np.array(pivot, float)
    return [(q[0], (q[1] - pv) @ m.T + pv, q[2] @ m.T, *q[3:]) for q in pieces]


def _extrude_x(color, poly_yz, x0, x1):
    """Extruda um polígono convexo [(y, z)] no eixo x, de x0 a x1."""
    poly = [np.array(q, float) for q in poly_yz]
    c = np.mean(poly, 0)
    vs, ns = [], []
    pairs = list(zip(poly, poly[1:] + poly[:1]))
    for x, nx in ((x0, -1), (x1, 1)):
        for a, b in pairs:
            for q in (c, a, b):
                vs.append((x, q[0], q[1]))
                ns.append((nx, 0, 0))
    for a, b in pairs:
        e = b - a
        n2 = np.array([e[1], -e[0]], float)
        n2 /= np.linalg.norm(n2) + 1e-12
        if n2.dot((a + b) / 2.0 - c) < 0:
            n2 = -n2
        q = [(x0, a[0], a[1]), (x1, a[0], a[1]), (x1, b[0], b[1]), (x0, b[0], b[1])]
        for idx in (0, 1, 2, 0, 2, 3):
            vs.append(q[idx])
            ns.append((0, n2[0], n2[1]))
    return [(color, np.array(vs, float), np.array(ns, float))]


def _curved_strip_x(color, pts_yz, x0, x1):
    """Folha curva fina ao longo de [(y, z)], de x0 a x1 (vidro frontal de vitrine)."""
    vs, ns = [], []
    pts = [np.array(q, float) for q in pts_yz]
    norms = []
    for i in range(len(pts)):
        p_prev, p_next = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
        t = p_next - p_prev
        n2 = np.array([t[1], -t[0]], float)
        n2 /= np.linalg.norm(n2) + 1e-12
        if n2[1] < -0.2 and n2[0] < 0:
            n2 = -n2
        norms.append(n2)
    for (a, na), (b, nb) in zip(zip(pts, norms), zip(pts[1:], norms[1:])):
        q = [(x0, a[0], a[1]), (x1, a[0], a[1]), (x1, b[0], b[1]), (x0, b[0], b[1])]
        qn = [(0, na[0], na[1]), (0, na[0], na[1]), (0, nb[0], nb[1]), (0, nb[0], nb[1])]
        for idx in (0, 1, 2, 0, 2, 3):
            vs.append(q[idx])
            ns.append(qn[idx])
    return [(color, np.array(vs, float), np.array(ns, float))]


# ---------- V2 low-poly: bar, restaurante, lojas, escola, escritório e diversos ----------

@item
def vitrine_doces():
    """Vitrine de doces low-poly (2 x 1): base limpa, vidro curvo e doces de leitura clara."""
    gold, dsteel = "#d4ad5a", "#8b949e"
    p = rbox("#2d3036", (0, 0, 0), (1.92, 0.08, 0.72), 0.015)
    p += rbox("main", (0, 0.07, 0), (1.96, 0.62, 0.78), 0.03)
    for k in range(3):
        p += rbox("main:-0.14", (-0.6 + k * 0.6, 0.16, 0.382), (0.5, 0.44, 0.03), 0.012)
    p += rbox("#f4f1ea", (0, 0.69, 0), (2.0, 0.06, 0.84), 0.018)
    for sx in (-0.68, 0.68):
        p += tube(STEEL, (sx, 0.75, -0.14), (sx, 1.02, -0.14), 0.018, sides=6)
    p += box("#d9eeff70", (0, 1.02, -0.06), (1.78, 0.02, 0.38))
    # Bolos e croissants (prateleira de baixo)
    p += disc("#f4f1ea", (-0.58, 0.75, 0.04), 0.18, 0.035, "y", 10)
    p += disc("#f6b4c8", (-0.58, 0.785, 0.04), 0.15, 0.13, "y", 10)
    p += disc("#f4f1ea", (-0.58, 0.905, 0.04), 0.156, 0.03, "y", 10)
    p += disc(gold, (0.0, 0.75, 0.04), 0.17, 0.03, "y", 10)
    p += disc("#5c3824", (0.0, 0.78, 0.04), 0.145, 0.12, "y", 10)
    p += disc("#3d2215", (0.0, 0.895, 0.04), 0.15, 0.028, "y", 10)
    p += rbox(dsteel, (0.58, 0.75, 0.04), (0.46, 0.025, 0.32), 0.008)
    for cx, cz, yw in ((-0.11, -0.02, 18), (0.1, 0.04, -14)):
        p += blob("#d99a4a", (0.58 + cx, 0.80, 0.04 + cz), (0.16, 0.06, 0.09), yaw=yw, sides=6)
    # Cupcakes e torta (prateleira de cima)
    for i, fc in enumerate(("#f8bbd0", "#fff3c4", "#a5d6a7")):
        cx = -0.58 + i * 0.24
        p += lathe("#d8a878", (cx, 1.03, -0.06), [(0, 0), (0.05, 0), (0.065, 0.065), (0, 0.065)], 7)
        p += blob(fc, (cx, 1.115, -0.06), (0.13, 0.075, 0.13), sides=7)
    p += disc("#d4a15e", (0.48, 1.03, -0.06), 0.14, 0.06, "y", 10)
    p += disc("#f6d956", (0.48, 1.085, -0.06), 0.12, 0.018, "y", 10)
    # Vidro curvo de 5 segmentos
    arc = [(0.75, 0.37), (0.95, 0.33), (1.13, 0.24), (1.26, 0.11), (1.31, -0.06), (1.31, -0.37)]
    p += rbox(STEEL, (0, 1.305, -0.22), (1.96, 0.04, 0.32), 0.01)
    side_poly = [(0.75, -0.37)] + arc
    for sx in (-1, 1):
        gx = 0.945 * sx
        p += _extrude_x(GLASS, side_poly, gx - 0.012, gx + 0.012)
        for a, b in zip(arc, arc[1:]):
            p += tube(dsteel, (gx, a[0], a[1]), (gx, b[0], b[1]), 0.016, sides=5)
    p += _curved_strip_x(GLASS, arc, -0.94, 0.94)
    return p


@item
def chopeira():
    """Chopeira low-poly (0,5 x 0,25, em cima de móveis): torre em T, 2 torneiras e copo."""
    gold, dsteel, dark = "#d4ad5a", "#8b949e", "#2d3036"
    p = rbox(dark, (0, 0, 0.03), (0.42, 0.032, 0.16), 0.008)
    p += rbox(dsteel, (0, 0.03, 0.035), (0.35, 0.01, 0.11), 0.004)
    p += lathe(gold, (0, 0.025, -0.045), [(0, 0), (0.072, 0), (0.056, 0.03), (0, 0.03)], 8)
    p += lathe(STEEL, (0, 0.055, -0.045), [(0, 0), (0.048, 0), (0.052, 0.28), (0, 0.28)], 8)
    p += tube(STEEL, (-0.15, 0.305, -0.045), (0.15, 0.305, -0.045), 0.042, sides=8)
    for sx in (-1, 1):
        p += disc(gold, (0.15 * sx, 0.305, -0.045), 0.042, 0.022 * sx, "x", 8)
    p += disc(gold, (0, 0.305, 0.0), 0.042, 0.01, "z", 8)
    p += disc("main", (0, 0.305, 0.008), 0.032, 0.008, "z", 8)
    for sx, hcol in ((-1, "main"), (1, dark)):
        fx = 0.095 * sx
        p += tube(gold, (fx, 0.295, 0.0), (fx, 0.295, 0.048), 0.013, sides=6)
        p += tube(gold, (fx, 0.295, 0.045), (fx, 0.24, 0.068), 0.011, 0.008, sides=6)
        h = lathe(hcol, (0, 0, 0), [(0, 0), (0.01, 0), (0.019, 0.095), (0.014, 0.115), (0, 0.115)], 6)
        p += moved(tilt(h, -10, "x"), (fx, 0.32, 0.032))
    p += lathe("#d99326", (-0.095, 0.038, 0.068), [(0, 0), (0.025, 0), (0.032, 0.09), (0, 0.09)], 8)
    p += lathe("#f8f5ee", (-0.095, 0.125, 0.068), [(0, 0), (0.033, 0), (0.028, 0.026), (0, 0.026)], 8)
    return p


@item
def carrinho_sorvete():
    """Carrinho de sorvete low-poly (2 x 1): faixa main, rodas de 4 raios e guarda-sol listrado."""
    gold, dsteel, dark, white = "#d4ad5a", "#8b949e", "#2d3036", "#f4f1ea"
    p = rbox(white, (0, 0.28, 0), (1.34, 0.56, 0.72), 0.045)
    p += rbox("main", (0, 0.44, 0), (1.36, 0.2, 0.74), 0.02)
    p += rbox(STEEL, (0, 0.83, 0), (1.42, 0.055, 0.8), 0.02)
    for sx in (-1, 1):
        p += rbox("#dfe5ea", (-0.22 + sx * 0.22, 0.885, -0.08), (0.36, 0.03, 0.42), 0.01)
    p += box(GLASS, (-0.08, 0.99, 0.24), (0.96, 0.22, 0.22))
    for k, gc in enumerate(("#f6a6b8", "#a9d6a0", "#f7e4b2")):
        p += blob(gc, (-0.34 + k * 0.26, 0.94, 0.24), (0.19, 0.1, 0.14), sides=6)
    for k, sc in enumerate(("#f6a6b8", "#f7e4b2")):
        cz = 0.04 + k * 0.13
        p += lathe("#d9a35a", (0.54, 0.885, cz), [(0, 0), (0.012, 0), (0.045, 0.115), (0, 0.115)], 6)
        p += ball(sc, (0.54, 1.015, cz), 0.044, 6)
    for sz in (-1, 1):
        cx, cy, cz, R = -0.26, 0.24, 0.39 * sz, 0.24
        p += ring(dark, (cx, cy, cz), R, 0.034, 12, 6, "z")
        p += disc(gold, (cx, cy, cz - 0.025), 0.055, 0.05, "z", 8)
        for k in range(4):
            a = k * np.pi / 2.0
            p += tube(white, (cx, cy, cz), (cx + np.cos(a) * R, cy + np.sin(a) * R, cz), 0.016, sides=4)
        p += tube(dark, (0.52, 0.0, 0.25 * sz), (0.52, 0.28, 0.25 * sz), 0.03, sides=6)
        p += tube(dsteel, (0.67, 0.78, 0.26 * sz), (0.9, 0.86, 0.26 * sz), 0.02, sides=6)
    p += tube("#8a5a2b", (0.9, 0.86, -0.3), (0.9, 0.86, 0.3), 0.03, sides=6)
    px, pz = -0.58, -0.28
    p += tube(STEEL, (px, 0.88, pz), (px, 1.98, pz), 0.028, sides=6)
    for k in range(8):
        a0, a1 = k * 2 * np.pi / 8, (k + 1) * 2 * np.pi / 8
        am = (a0 + a1) / 2
        col = "main" if k % 2 == 0 else white
        vt = np.array([px, 1.98, pz])
        va = np.array([px + np.sin(a0) * 0.85, 1.68, pz + np.cos(a0) * 0.85])
        vb = np.array([px + np.sin(a1) * 0.85, 1.68, pz + np.cos(a1) * 0.85])
        fn = np.cross(va - vt, vb - vt)
        fn = (fn if fn[1] >= 0 else -fn) / (np.linalg.norm(fn) + 1e-12)
        p.append((col, np.array([vt, va, vb], float), np.array([fn, fn, fn], float)))
        flap = box(col, (0, -0.06, 0), (float(np.linalg.norm(vb - va)), 0.12, 0.022))
        p += moved(_rot_y(flap, np.degrees(am)), (va + vb) / 2)
    p += ball(gold, (px, 2.01, pz), 0.045, 6)
    return p


@item
def banca_flores():
    """Banca de flores low-poly (2 x 1): cavalete em A, 12 baldes robustos e placa limpa."""
    p = []
    for sx in (-1, 1):
        p += tube("main:-0.16", (0.9 * sx, 0.0, 0.34), (0.9 * sx, 1.24, -0.34), 0.046, sides=4)
        p += tube("main:-0.16", (0.9 * sx, 0.0, -0.34), (0.9 * sx, 1.24, -0.34), 0.046, sides=4)
    tiers = [
        (0.2, 0.24, [("#f4f1ea", "#fdd835", "c"), ("#e57373", "#f8bbd0", "c"), ("#e06078", "#f07c5a", "c"), ("", "", "l")]),
        (0.56, -0.02, [("", "", "l"), ("", "", "s"), ("#f07c5a", "#e86a88", "c"), ("#f4f1ea", "#fdd835", "c")]),
        (0.92, -0.26, [("", "", "s"), ("#e57373", "#f8bbd0", "c"), ("", "", "l"), ("", "", "s")]),
    ]
    for sy, sz, pots in tiers:
        p += rbox("main", (0, sy, sz), (1.9, 0.055, 0.3), 0.015)
        for k, (c1, c2, kd) in enumerate(pots):
            bx, by = -0.66 + k * 0.44, sy + 0.052
            p += lathe("#9aa4ad", (bx, by, sz), [(0, 0), (0.1, 0), (0.135, 0.22), (0, 0.22)], 8)
            p += blob("#4c8c3e", (bx, by + 0.24, sz), (0.25, 0.12, 0.25), sides=6)
            if kd == "s":
                for ox, oy, oz in ((-0.055, 0.36, 0.02), (0.065, 0.31, 0.05)):
                    p += disc("#f5c632", (bx + ox, by + oy, sz + oz), 0.064, 0.022, "z", 7)
                    p += ball("#50311d", (bx + ox, by + oy, sz + oz + 0.012), 0.028, 6)
            elif kd == "l":
                for ox, oz, h in ((-0.05, 0.02, 0.18), (0.05, -0.02, 0.2), (0.0, 0.04, 0.16)):
                    p += blob("#9575cd", (bx + ox, by + 0.34, sz + oz), (0.065, h, 0.065), sides=5)
            else:
                for ox, oy, oz, cc in ((-0.06, 0.31, 0.02, c1), (0.06, 0.32, -0.02, c2), (0.0, 0.35, 0.04, c1)):
                    p += ball(cc, (bx + ox, by + oy, sz + oz), 0.062, 6)
    p += rbox("main:-0.2", (0, 1.26, -0.34), (1.12, 0.28, 0.055), 0.015)
    p += box("#2f3a33", (0, 1.4, -0.308), (1.0, 0.2, 0.012))
    p += box("#f4f1ea", (0, 1.425, -0.298), (0.58, 0.028, 0.006))
    p += box("#e8c14a", (0, 1.37, -0.298), (0.4, 0.016, 0.006))
    return p


@item
def letreiro_neon():
    """Letreiro neon 'BAR' (1,5 x 0,25 na parede): a parte 0 é o neon que acende."""
    segs = {
        "B": [(0, 0, 0, 1), (0, 1, 0.78, 1), (0, 0.5, 0.78, 0.5), (0, 0, 0.78, 0), (0.78, 0.5, 0.78, 1), (0.78, 0, 0.78, 0.5)],
        "A": [(0, 0, 0.4, 1), (0.4, 1, 0.8, 0), (0.16, 0.4, 0.64, 0.4)],
        "R": [(0, 0, 0, 1), (0, 1, 0.75, 1), (0.75, 1, 0.75, 0.55), (0, 0.55, 0.75, 0.55), (0.25, 0.55, 0.8, 0)],
    }
    lit = tube("main", (-0.48, 0.12, -0.065), (0.48, 0.12, -0.065), 0.018, sides=6)
    for i, ch in enumerate("BAR"):
        ox = -0.46 + i * 0.36
        for x0, y0, x1, y1 in segs[ch]:
            lit += tube("main", (ox + x0 * 0.24, 0.2 + y0 * 0.28, -0.065), (ox + x1 * 0.24, 0.2 + y1 * 0.28, -0.065), 0.017, sides=6)
    # Parte 0 = lamp
    body = rbox("#1f2026", (0, 0.05, -0.105), (1.42, 0.52, 0.05), 0.025)
    body += rbox("#2d3036", (0, 0.07, -0.095), (1.36, 0.48, 0.02), 0.02)
    return tag(lit, "lamp") + body


@item
def alvo_dardos():
    """Alvo de dardos (0,5 x 0,25 na parede): armarinho aberto, anéis coloridos e 2 dardos."""
    p = rbox("#6b3e26", (0, 0.02, -0.1), (0.48, 0.48, 0.06), 0.015)
    for sx in (-1, 1):
        # Portas encostadas nas dobradiças laterais, levemente abertas
        door = rbox("#58321e", (0.08 * sx, 0, 0), (0.17, 0.46, 0.03), 0.01)
        p += moved(_rot_y(door, -28 * sx), (0.235 * sx, 0.03, -0.075))
    # Alvo concêntrico
    for r, col, t in ((0.19, "#1f2026", 0.022), (0.155, "#c0392b", 0.026), (0.125, "#f4f1ea", 0.03), (0.075, "#2f6b4a", 0.034), (0.032, "#c0392b", 0.038)):
        p += disc(col, (0, 0.26, -0.075), r, t, "z", 12)
    # 2 dardos espetados
    for x, y, col in ((0.03, 0.28, "#e0b23a"), (-0.07, 0.22, "#2e86c1")):
        p += tube("#cfd6dc", (x, y, -0.04), (x + 0.03, y + 0.02, 0.05), 0.008, sides=5)
        p += blob(col, (x + 0.036, y + 0.024, 0.065), (0.032, 0.032, 0.045), sides=5)
    return p


@item
def jukebox():
    """Jukebox retrô (1 x 1): parte 0 é o arco luminoso que acende."""
    # Arco luminoso (parte 0 = lamp)
    arc = []
    segs = 8
    for k in range(segs):
        a0 = np.pi * k / segs
        a1 = np.pi * (k + 1) / segs
        arc += tube("#ffb347", (np.cos(a0) * 0.42, 0.96 + np.sin(a0) * 0.42, 0.27), (np.cos(a1) * 0.42, 0.96 + np.sin(a1) * 0.42, 0.27), 0.045, sides=6)
    for sx in (-1, 1):
        arc += tube("#ffb347", (0.42 * sx, 0.2, 0.27), (0.42 * sx, 0.96, 0.27), 0.042, sides=6)
    body = rbox("main", (0, 0, -0.02), (0.86, 1.0, 0.58), 0.04)
    body += _extrude_x("main", [(0.92 + np.sin(a) * 0.44, np.cos(a) * 0.001) for a in np.linspace(0, np.pi, 9)], -0.43, 0.43) if False else []
    # Topo arqueado facetado
    poly = [(-0.43, 0.96)] + [(np.cos(a) * 0.43, 0.96 + np.sin(a) * 0.43) for a in np.linspace(np.pi, 0, 9)] + [(0.43, 0.96)]
    body += extrude("main", poly, -0.31, 0.27)
    # Moldura cromada da base, janela de discos e grade de som
    body += rbox("#2d3036", (0, 0, 0), (0.9, 0.08, 0.64), 0.02)
    body += rbox("#e8f0f2", (0, 0.78, 0.265), (0.56, 0.34, 0.03), 0.015)
    body += rbox("#2b2d33", (0, 0.81, 0.278), (0.48, 0.24, 0.015), 0.006)
    for k, rc in enumerate(("#e57373", "#ffd54f", "#81c784", "#64b5f6")):
        body += disc(rc, (-0.15 + k * 0.1, 0.92, 0.29), 0.045, 0.014, "z", 8)
    # Grade do alto-falante
    body += rbox("#d4ad5a", (0, 0.14, 0.268), (0.56, 0.48, 0.03), 0.02)
    body += rbox("#6b4a2b", (0, 0.17, 0.28), (0.48, 0.4, 0.016), 0.012)
    for k in range(5):
        body += box("#d4ad5a", (-0.16 + k * 0.08, 0.37, 0.292), (0.022, 0.34, 0.01))
    # Botões de seleção
    for k in range(5):
        body += rbox(("#f4f1ea", "#e57373", "#f4c430")[k % 3], (-0.18 + k * 0.09, 0.65, 0.278), (0.05, 0.04, 0.035), 0.006)
    return tag(arc, "lamp") + body


@item
def balde_cerveja():
    """Balde de cerveja (0,25 x 0,25, em cima de móveis): balde inox, gelo e 3 garrafas."""
    p = lathe(STEEL, (0, 0, 0), [(0, 0), (0.08, 0), (0.11, 0.16), (0, 0.16)], 8)
    p += ring("#8b949e", (0, 0.155, 0), 0.108, 0.009, 8, 5, "y")
    for k in range(4):
        a = k * np.pi / 2 + 0.3
        p += blob("#dff2fa", (np.cos(a) * 0.045, 0.16, np.sin(a) * 0.045), (0.075, 0.055, 0.07), sides=5)
    for ang, col in ((0, "#6d3b22"), (120, "#2e7d32"), (240, "#6d3b22")):
        g = lathe(col, (0, 0, 0), [(0, 0), (0.026, 0), (0.026, 0.11), (0.012, 0.17), (0.013, 0.21), (0, 0.21)], 7)
        g += disc("#d4ad5a", (0, 0.208, 0), 0.014, 0.01, "y", 6)
        p += moved(_rot_y(tilt(g, 18, "z"), ang), (np.cos(np.radians(ang)) * 0.035, 0.08, np.sin(np.radians(ang)) * 0.035))
    return p


@item
def adega_vinho():
    """Adega de vinhos (1 x 1): estante de madeira com garrafas deitadas e taças no topo."""
    p = rbox("main", (0, 0, -0.02), (0.86, 1.32, 0.56), 0.025)
    p += rbox("main:-0.18", (0, 0.06, 0.245), (0.76, 1.18, 0.04), 0.01)
    p += rbox("main:0.12", (0, 1.31, 0), (0.94, 0.06, 0.64), 0.018)
    for row in range(4):
        sy = 0.16 + row * 0.26
        p += box("main", (0, sy, 0.02), (0.78, 0.03, 0.52))
        for k in range(4):
            bx = -0.26 + k * 0.173
            col = ("#2e5a3a", "#6d2b2e", "#2b3a2e")[(row + k) % 3]
            p += lathe(col, (bx, sy + 0.065, -0.02), [(0, 0), (0.046, 0), (0.046, 0.28), (0.02, 0.36), (0.02, 0.42), (0, 0.42)], 7, "z")
            p += disc("#d4ad5a", (bx, sy + 0.065, 0.39), 0.021, 0.02, "z", 6)
    # 2 taças no topo
    for sx in (-1, 1):
        tx = 0.2 * sx
        p += lathe(GLASS, (tx, 1.37, 0.05), [(0, 0), (0.045, 0), (0.01, 0.02), (0.008, 0.09), (0.048, 0.14), (0.042, 0.21), (0, 0.21)], 8)
    return p


@item
def quadro_cardapio():
    """Cavalete de cardápio (0,5 x 0,5): lousa de calçada em A com giz."""
    p = []
    for sd in (-1, 1):
        panel = rbox("main", (0, 0.0, 0), (0.48, 0.88, 0.04), 0.012)
        panel += box("#2f3a33", (0, 0.48, 0.022 if sd > 0 else -0.022), (0.4, 0.66, 0.008))
        fz = 0.029 if sd > 0 else -0.029
        panel += box("#e8c14a", (0, 0.72, fz), (0.28, 0.028, 0.005))
        for k in range(3):
            panel += box("#f4f1ea", (-0.02, 0.6 - k * 0.1, fz), (0.26 - k * 0.03, 0.02, 0.005))
        p += moved(tilt(panel, -12 * sd, "x"), (0, 0.0, 0.18 * sd))
    return p


@item
def recepcao_restaurante():
    """Recepção / púlpito (1 x 1): madeira clássica, livro de reservas e luminária."""
    p = rbox("main:-0.18", (0, 0, 0), (0.76, 0.08, 0.54), 0.015)
    p += rbox("main", (0, 0.07, 0), (0.7, 0.96, 0.48), 0.025)
    p += rbox("main:-0.14", (0, 0.2, 0.245), (0.52, 0.64, 0.025), 0.012)
    p += rbox("main:0.12", (0, 1.03, 0.02), (0.82, 0.06, 0.58), 0.018)
    # Púlpito inclinado com livro aberto
    top = rbox("main:0.1", (0, 0, 0), (0.58, 0.04, 0.4), 0.01)
    top += rbox("#f4f1ea", (0, 0.04, 0), (0.38, 0.03, 0.26), 0.008)
    top += box("#c0392b", (0.04, 0.072, 0), (0.02, 0.008, 0.27))
    p += moved(tilt(top, 16, "x"), (0, 1.12, -0.02))
    # Pequena luminária de latão
    p += tube("#d4ad5a", (0.28, 1.08, -0.14), (0.28, 1.24, -0.1), 0.016, sides=6)
    p += disc("#d4ad5a", (0.28, 1.23, -0.06), 0.055, 0.035, "y", 8)
    return p


@item
def carteira_escolar():
    """Carteira escolar (1 x 1): mesa e cadeira presas numa estrutura metálica (olhando para +z)."""
    steel = "#6f7780"
    # Base metálica e pernas
    for sx in (-1, 1):
        p = [] if sx == -1 else p
        x = 0.28 * sx
        p += tube(steel, (x, 0, 0.34), (x, 0.72, 0.34), 0.022, sides=6)
        p += tube(steel, (x, 0, -0.34), (x, 0.44, -0.34), 0.022, sides=6)
        p += tube(steel, (x, 0.14, -0.34), (x, 0.14, 0.34), 0.02, sides=6)
    # Tampo inclinado leve + porta-livros
    p += rbox("main", (0, 0.72, 0.22), (0.76, 0.05, 0.48), 0.015)
    p += rbox("#4f5560", (0, 0.59, 0.22), (0.64, 0.12, 0.36), 0.01)
    # Cadeira presa (encosto voltado para -z, aluno olha para +z)
    p += rbox("main", (0, 0.43, -0.22), (0.48, 0.045, 0.4), 0.016)
    for sx in (-1, 1):
        p += tube(steel, (0.18 * sx, 0.44, -0.38), (0.18 * sx, 0.8, -0.4), 0.018, sides=6)
    p += rbox("main", (0, 0.68, -0.41), (0.48, 0.16, 0.045), 0.016)
    return p


@item
def mesa_infantil():
    """Mesa infantil (2 x 2, tampo em 0,44): mesa redonda baixa e 4 cadeirinhas coloridas."""
    p = lathe("#f2efe8", (0, 0.39, 0), [(0, 0), (0.66, 0), (0.66, 0.05), (0, 0.05)], 12)
    for k in range(4):
        a = k * np.pi / 2 + np.pi / 4
        p += tube("#c9a574", (np.cos(a) * 0.44, 0, np.sin(a) * 0.44), (np.cos(a) * 0.44, 0.4, np.sin(a) * 0.44), 0.036, sides=6)
    cols = ("#e57373", "#fdd835", "#64b5f6", "#81c784")
    for k, cc in enumerate(cols):
        ch = []
        for sx in (-1, 1):
            for sz in (-1, 1):
                ch += tube(cc, (0.12 * sx, 0, 0.12 * sz), (0.12 * sx, 0.25 if sz > 0 else 0.5, 0.12 * sz), 0.022, sides=5)
        ch += rbox(cc, (0, 0.24, 0), (0.34, 0.04, 0.34), 0.015)
        ch += rbox(cc, (0, 0.4, -0.14), (0.34, 0.14, 0.04), 0.015)
        ang = k * 90
        rad = np.radians(ang)
        p += moved(_rot_y(ch, ang + 180), (np.sin(rad) * 0.72, 0, np.cos(rad) * 0.72))
    return p


@item
def lousa():
    """Lousa (3 x 0,25 na parede): quadro verde com moldura, giz e apagador."""
    p = rbox("#8a5a2b", (0, 0, -0.1), (2.92, 1.02, 0.055), 0.016)
    p += box("main", (0, 0.51, -0.072), (2.76, 0.88, 0.012))
    for k, (w, y) in enumerate(((1.1, 0.78), (0.85, 0.62), (1.3, 0.46), (0.7, 0.32))):
        p += box("#f4f1ea", (-0.65 + w / 2 + (k % 2) * 0.18, y, -0.063), (w, 0.028, 0.005))
    # Bandeja, gizes e apagador
    p += rbox("#6f4722", (0, -0.01, -0.055), (2.76, 0.045, 0.1), 0.01)
    p += rbox("#33353c", (0.8, 0.032, -0.05), (0.18, 0.045, 0.065), 0.008)
    for k, cc in enumerate(("#f4f1ea", "#fdd835", "#f8bbd0")):
        p += tube(cc, (-0.5 + k * 0.16, 0.042, -0.05), (-0.41 + k * 0.16, 0.042, -0.05), 0.01, sides=5)
    return p


@item
def quadro_branco():
    """Quadro branco (2 x 0,25 na parede): moldura de alumínio, rabiscos e canetas."""
    p = rbox("#b8c0c8", (0, 0, -0.1), (1.92, 0.92, 0.05), 0.015)
    p += box("#fbfbfb", (0, 0.46, -0.073), (1.82, 0.82, 0.01))
    for k, (x, y, w, c) in enumerate(((-0.35, 0.72, 0.65, "#1e88e5"), (-0.25, 0.56, 0.9, "#2d3036"), (-0.42, 0.4, 0.5, "#e53935"), (0.35, 0.34, 0.42, "#43a047"))):
        p += box(c, (x, y, -0.065), (w, 0.03, 0.005))
    p += rbox("#98a3ad", (0, 0.0, -0.055), (1.6, 0.04, 0.09), 0.01)
    for k, cc in enumerate(("#1e88e5", "#e53935")):
        p += tube(cc, (-0.3 + k * 0.18, 0.042, -0.045), (-0.18 + k * 0.18, 0.042, -0.045), 0.012, sides=6)
    p += rbox("#2d3036", (0.4, 0.035, -0.045), (0.16, 0.04, 0.06), 0.008)
    return p


@item
def mapa_mundi():
    """Mapa-múndi (1,5 x 0,25 na parede): oceano azul e continentes em relevo simples."""
    p = rbox("#8a5a2b", (0, 0, -0.1), (1.46, 0.82, 0.045), 0.014)
    p += box("#6fb2e6", (0, 0.41, -0.076), (1.36, 0.72, 0.01))
    for cx, cy, w, h, col in (
        (-0.44, 0.55, 0.32, 0.22, "#8bc34a"), (-0.34, 0.28, 0.16, 0.26, "#f4d03f"),
        (0.02, 0.54, 0.22, 0.18, "#8bc34a"), (0.06, 0.31, 0.2, 0.24, "#f4d03f"),
        (0.38, 0.52, 0.38, 0.22, "#8bc34a"), (0.48, 0.22, 0.18, 0.12, "#f4d03f"),
    ):
        p += rbox(col, (cx, cy - h / 2, -0.072), (w, h, 0.012), 0.02)
    return p


@item
def mural_cortica():
    """Mural de cortiça (1 x 0,25 na parede): bilhetes coloridos com alfinetes."""
    p = rbox("#8a5a2b", (0, 0, -0.1), (0.96, 0.62, 0.045), 0.014)
    p += box("#c9a06a", (0, 0.31, -0.076), (0.86, 0.52, 0.01))
    notes = (
        (-0.28, 0.42, 0.18, 0.16, "#fff59d", -5), (0.02, 0.44, 0.2, 0.18, "#f4f1ea", 4),
        (0.28, 0.4, 0.17, 0.18, "#f8bbd0", -3), (-0.2, 0.19, 0.22, 0.14, "#b3e5fc", 3),
        (0.16, 0.18, 0.19, 0.16, "#c5e1a5", -6),
    )
    for nx, ny, w, h, col, deg in notes:
        nt = box(col, (0, 0, 0), (w, h, 0.01))
        nt += ball("#c0392b", (0, h / 2 - 0.02, 0.012), 0.016, 6)
        p += moved(tilt(nt, deg, "z"), (nx, ny, -0.068))
    return p


@item
def cartaz_alfabeto():
    """Cartaz do alfabeto (2 x 0,25 na parede): 8 cartões coloridos com letras estilizadas."""
    cols = ("#e53935", "#fb8c00", "#fdd835", "#43a047", "#1e88e5", "#8e24aa")
    strokes = [
        [(0, -0.04, 0, 0.05), (0, 0.05, 0.06, 0.05), (0.06, -0.04, 0.06, 0.05), (0, 0.005, 0.06, 0.005)], # A-like
        [(0, -0.04, 0, 0.05), (0, 0.05, 0.055, 0.05), (0, 0.005, 0.055, 0.005), (0, -0.04, 0.055, -0.04), (0.055, -0.04, 0.055, 0.05)], # B
        [(0, -0.04, 0, 0.05), (0, 0.05, 0.055, 0.05), (0, -0.04, 0.055, -0.04)], # C
        [(0, -0.04, 0, 0.05), (0, 0.05, 0.05, 0.03), (0.05, 0.03, 0.05, -0.02), (0.05, -0.02, 0, -0.04)], # D
        [(0, -0.04, 0, 0.05), (0, 0.05, 0.055, 0.05), (0, 0.005, 0.045, 0.005), (0, -0.04, 0.055, -0.04)], # E
        [(0, -0.04, 0, 0.05), (0, 0.05, 0.055, 0.05), (0, 0.005, 0.045, 0.005)], # F
        [(0, -0.04, 0, 0.05), (0, 0.05, 0.055, 0.05), (0, -0.04, 0.055, -0.04), (0.055, -0.04, 0.055, 0.005)], # G
        [(0, -0.04, 0, 0.05), (0.055, -0.04, 0.055, 0.05), (0, 0.005, 0.055, 0.005)], # H
    ]
    p = []
    for k in range(8):
        x = -0.84 + k * 0.24
        p += rbox(cols[k % 6], (x, 0.0, -0.1), (0.21, 0.24, 0.036), 0.014)
        for x0, y0, x1, y1 in strokes[k]:
            p += tube("#f4f1ea", (x - 0.028 + x0, 0.115 + y0, -0.078), (x - 0.028 + x1, 0.115 + y1, -0.078), 0.011, sides=4)
    return p


@item
def armario_escolar():
    """Armários escolares (2 x 1): 4 lockers com venezianas, puxadores e plaquinhas."""
    p = rbox("#2d3036", (0, 0, 0), (1.94, 0.08, 0.56), 0.015)
    p += rbox("main", (0, 0.07, 0), (1.96, 1.44, 0.58), 0.022)
    for k in range(4):
        x = -0.72 + k * 0.48
        p += rbox("main:-0.12", (x, 0.13, 0.285), (0.43, 1.32, 0.026), 0.012)
        # Venezianas simples
        for j in range(3):
            p += box("main:-0.32", (x, 1.24 - j * 0.05, 0.302), (0.24, 0.02, 0.01))
        p += box("#f4f1ea", (x, 1.37, 0.302), (0.11, 0.05, 0.01))
        p += rbox("#cfd6dc", (x + 0.14, 0.72, 0.305), (0.032, 0.13, 0.03), 0.008)
    return p


@item
def microscopio():
    """Microscópio (0,25 x 0,25, em cima de móveis): base, braço curvo, platina e ocular."""
    dark = "#2d3036"
    p = rbox(dark, (0, 0, 0), (0.17, 0.032, 0.2), 0.01)
    p += tube("main", (0, 0.03, -0.06), (0, 0.22, -0.08), 0.024, 0.02, sides=6)
    p += tube("main", (0, 0.21, -0.08), (0, 0.27, -0.01), 0.022, sides=6)
    p += rbox(dark, (0, 0.12, 0.02), (0.13, 0.018, 0.12), 0.006)
    p += box("#bfe0eeaa", (0, 0.14, 0.02), (0.06, 0.006, 0.03))
    # Tubo da ocular e objetiva
    top = tube("main", (0, 0, 0), (0, 0.15, 0), 0.022, 0.018, sides=8)
    top += disc(dark, (0, 0.14, 0), 0.024, 0.022, "y", 8)
    p += moved(tilt(top, -28, "x"), (0, 0.23, 0.015))
    p += tube("#cfd6dc", (0, 0.175, 0.02), (0, 0.23, 0.02), 0.014, sides=6)
    return p


@item
def bebedouro():
    """Bebedouro de escola (0,5 x 0,5): gabinete de inox, bica curva e botão."""
    p = rbox("#2d3036", (0, 0, 0), (0.42, 0.06, 0.42), 0.012)
    p += rbox("main", (0, 0.05, 0), (0.44, 0.84, 0.44), 0.03)
    p += rbox("#cfd6dc", (0, 0.87, 0), (0.48, 0.07, 0.48), 0.022)
    p += disc("#5d6670", (0, 0.935, 0.02), 0.16, 0.015, "y", 10)
    p += tube("#cfd6dc", (0, 0.94, -0.14), (0, 1.03, -0.09), 0.02, sides=6)
    p += tube("#cfd6dc", (0, 1.025, -0.09), (0, 1.0, -0.04), 0.014, sides=6)
    p += rbox("#2e86c1", (0, 0.82, 0.222), (0.14, 0.05, 0.035), 0.01)
    return p


@item
def impressora():
    """Impressora multifuncional (1 x 1): gavetas, scanner, painel e folha saindo."""
    p = rbox("#2d3036", (0, 0, 0), (0.76, 0.07, 0.66), 0.015)
    p += rbox("main", (0, 0.06, 0), (0.78, 0.82, 0.68), 0.03)
    for k in range(2):
        p += rbox("main:-0.12", (0, 0.13 + k * 0.24, 0.34), (0.64, 0.2, 0.03), 0.01)
        p += box("#4b525b", (0, 0.27 + k * 0.24, 0.36), (0.18, 0.028, 0.015))
    # Fenda de saída + folha
    p += rbox("#2d3036", (0, 0.64, 0.24), (0.58, 0.1, 0.24), 0.012)
    p += box("#f4f1ea", (0, 0.68, 0.33), (0.36, 0.012, 0.28))
    # Tampa scanner + painel
    p += rbox("main:0.06", (0, 0.88, -0.02), (0.8, 0.09, 0.64), 0.022)
    p += rbox("#2d3036", (0.2, 0.91, 0.29), (0.28, 0.08, 0.12), 0.015)
    p += box("#64b5f6", (0.14, 0.96, 0.35), (0.11, 0.04, 0.01))
    p += ball("#43a047", (0.27, 0.96, 0.35), 0.018, 6)
    return p


@item
def bebedouro_galao():
    """Bebedouro de galão (0,5 x 0,5): coluna branca, 2 torneiras e galão azul translúcido."""
    p = rbox("main", (0, 0, 0), (0.4, 0.96, 0.4), 0.035)
    p += rbox("#2d3036", (0, 0.56, 0.18), (0.28, 0.05, 0.12), 0.012)
    for sx, cc in ((-1, "#1e88e5"), (1, "#e53935")):
        p += rbox(cc, (0.06 * sx, 0.72, 0.195), (0.045, 0.075, 0.05), 0.01)
    # Galão azul translúcido
    p += disc("#cfd6dc", (0, 0.955, 0), 0.15, 0.03, "y", 10)
    p += lathe("#6fb7e6aa", (0, 0.98, 0), [(0, 0), (0.06, 0), (0.06, 0.07), (0.165, 0.13), (0.165, 0.46), (0.14, 0.52), (0, 0.52)], 10)
    p += disc("#3f74ad", (0, 1.49, 0), 0.055, 0.04, "y", 8)
    return p


@item
def estacao_trabalho():
    """Baia de trabalho (2 x 2): divisórias, mesa em L, monitor, teclado e post-its."""
    # Divisórias em L
    p = rbox("main", (0, 0, -0.88), (1.92, 1.18, 0.09), 0.025)
    p += rbox("main", (-0.91, 0, 0), (0.09, 1.18, 1.84), 0.025)
    p += rbox("#8b949e", (0, 1.16, -0.88), (1.94, 0.04, 0.11), 0.01)
    p += rbox("#8b949e", (-0.91, 1.16, 0), (0.11, 0.04, 1.86), 0.01)
    # Tampo de mesa em L
    wood = "#c9a574"
    p += rbox(wood, (0.04, 0.72, -0.45), (1.82, 0.055, 0.8), 0.015)
    p += rbox(wood, (-0.48, 0.72, 0.3), (0.78, 0.055, 0.86), 0.015)
    for lx, lz in ((0.86, -0.14), (0.86, -0.76), (-0.8, 0.64), (-0.16, 0.64)):
        p += tube("#4b525b", (lx, 0, lz), (lx, 0.73, lz), 0.032, sides=6)
    # Monitor, teclado e mouse
    p += rbox("#2d3036", (0.16, 0.77, -0.62), (0.2, 0.025, 0.16), 0.008)
    p += box("#2d3036", (0.16, 0.86, -0.64), (0.05, 0.16, 0.04))
    p += rbox("#2d3036", (0.16, 0.9, -0.62), (0.62, 0.36, 0.04), 0.015)
    p += box("#6fb2e6", (0.16, 1.08, -0.597), (0.56, 0.3, 0.01))
    p += rbox("#cfd6dc", (0.16, 0.77, -0.28), (0.38, 0.022, 0.13), 0.006)
    p += blob("#2d3036", (0.46, 0.785, -0.28), (0.06, 0.03, 0.09), sides=6)
    # Post-its e copo de canetas
    p += box("#fff59d", (-0.36, 0.99, -0.818), (0.12, 0.12, 0.012))
    p += box("#f8bbd0", (-0.19, 0.94, -0.818), (0.12, 0.12, 0.012))
    p += lathe("#5b86bd", (-0.58, 0.775, -0.52), [(0, 0), (0.045, 0), (0.05, 0.11), (0, 0.11)], 7)
    return p


@item
def telefone():
    """Telefone de mesa (0,25 x 0,25, em cima de móveis): base inclinada, botões e monofone."""
    base = rbox("main", (0, 0, 0), (0.18, 0.06, 0.17), 0.016)
    for r in range(3):
        for c in range(3):
            base += box("#cfd6dc", (-0.01 + c * 0.032, 0.064, -0.02 + r * 0.032), (0.02, 0.012, 0.02))
    p = moved(tilt(base, 14, "x"), (0, 0.018, 0))
    # Monofone clássico no descanso esquerdo
    p += rbox("main:-0.18", (-0.058, 0.072, 0.0), (0.048, 0.028, 0.185), 0.012)
    for sz in (-0.08, 0.08):
        p += rbox("main:-0.18", (-0.058, 0.055, sz), (0.05, 0.032, 0.044), 0.014)
    return p


@item
def porta_documentos():
    """Porta-documentos (0,5 x 0,25, em cima de móveis): 3 bandejas com papéis."""
    p = []
    for k in range(3):
        y = k * 0.085
        p += rbox("main", (0, y, 0), (0.36, 0.026, 0.24), 0.008)
        for sx in (-1, 1):
            p += box("main:-0.15", (0.17 * sx, y + 0.03, 0), (0.02, 0.06, 0.24))
        p += box("#f4f1ea", (0.01 * (k - 1), y + 0.035, 0.01), (0.28, 0.03, 0.19))
    return p


@item
def fragmentadora():
    """Fragmentadora (0,5 x 0,25): cesto com tiras, cabeçote cinza e folha entrando."""
    p = rbox("#2d3036", (0, 0, 0), (0.36, 0.42, 0.24), 0.02)
    p += box("#e8e4daaa", (0, 0.2, 0.12), (0.2, 0.22, 0.016))
    p += rbox("main", (0, 0.41, 0), (0.39, 0.11, 0.27), 0.022)
    p += box("#1f2026", (0, 0.518, 0.02), (0.26, 0.014, 0.028))
    p += ball("#43a047", (0.13, 0.525, 0.08), 0.018, 6)
    p += moved(tilt(box("#f4f1ea", (0, 0.08, 0), (0.2, 0.16, 0.008)), -12, "x"), (0, 0.52, 0.02))
    return p


@item
def airfryer():
    """Airfryer (0,5 x 0,5, em cima de móveis): corpo arredondado, cesto, alça em D e visor."""
    p = rbox("main", (0, 0, -0.02), (0.34, 0.38, 0.36), 0.065)
    p += rbox("main:-0.14", (0, 0.04, 0.13), (0.28, 0.18, 0.09), 0.025)
    # Alça vertical em D na frente do cesto
    for y in (0.085, 0.175):
        p += tube("#cfd6dc", (0, y, 0.165), (0, y, 0.22), 0.014, sides=6)
    p += tube("#cfd6dc", (0, 0.075, 0.22), (0, 0.185, 0.22), 0.018, sides=6)
    p += disc("#2d3036", (0, 0.372, 0.0), 0.1, 0.022, "y", 10)
    p += box("#64b5f6", (0, 0.31, 0.155), (0.12, 0.05, 0.014))
    return p


@item
def whisky():
    """Garrafa de whisky (0,25 x 0,25, em cima de móveis): garrafa âmbar com rótulo e copo."""
    p = rbox("#b5651d", (-0.035, 0, 0), (0.09, 0.18, 0.09), 0.018)
    p += lathe("#b5651d", (-0.035, 0.17, 0), [(0, 0), (0.04, 0), (0.018, 0.04), (0.018, 0.09), (0, 0.09)], 8)
    p += disc("#2d3036", (-0.035, 0.255, 0), 0.022, 0.028, "y", 8)
    p += box("#f3e0b0", (-0.035, 0.09, 0.046), (0.072, 0.075, 0.006))
    # Copo baixo com whisky e gelo
    p += lathe("#e6f2f677", (0.07, 0, 0.035), [(0, 0), (0.032, 0), (0.036, 0.078), (0, 0.078)], 8)
    p += lathe("#c8751f", (0.07, 0.01, 0.035), [(0, 0), (0.029, 0), (0.032, 0.042), (0, 0.042)], 8)
    return p


@item
def bong():
    """Bong de vidro (0,25 x 0,25, em cima de móveis): base redonda, tubo e haste lateral."""
    p = lathe("#9fd8e8aa", (0, 0, 0), [(0, 0), (0.075, 0), (0.088, 0.06), (0.038, 0.12), (0.036, 0.34), (0.048, 0.355), (0.048, 0.375), (0, 0.375)], 10)
    p += tube("#7fb8c8", (0.035, 0.08, 0.01), (0.115, 0.16, 0.035), 0.014, sides=6)
    p += lathe("#6ca3b3", (0.12, 0.15, 0.038), [(0, 0), (0.012, 0), (0.026, 0.026), (0, 0.026)], 7)
    return p


@item
def baseado():
    """Baseado (0,25 x 0,25, em cima de móveis): cinzeiro baixo com cone, piteira e brasa."""
    p = lathe("#cfd6dc", (0, 0, 0), [(0, 0), (0.085, 0), (0.095, 0.03), (0.07, 0.032), (0.06, 0.012), (0, 0.012)], 10)
    cig = lathe("#f4f1ea", (0, 0, 0), [(0, 0), (0.01, 0), (0.017, 0.135), (0, 0.135)], 7, "x")
    cig += disc("#c9b48a", (-0.025, 0, 0), 0.011, 0.028, "x", 7)
    cig += ball("#e8572a", (0.138, 0, 0), 0.016, 6)
    p += moved(_rot_y(tilt(cig, 12, "z"), 25), (-0.04, 0.038, 0.02))
    return p


@item
def painel_led():
    """Painel de LED (1 x 0,5 no teto): parte 0 é o difusor que acende."""
    lit = rbox("main", (0, 0.008, 0), (0.9, 0.024, 0.4), 0.01)
    frame = rbox("#d9dde2", (0, 0.022, 0), (0.98, 0.042, 0.48), 0.014)
    return tag(lit, "lamp") + frame


# ---------- V2 low-poly: os 38 restantes do kit Lojas e rua ----------

_LP_FRUITS = ("#e8873a", "#c0392b", "#7cb342", "#f4c430", "#8e3a59", "#e57373")
_LP_BOOKS = ("#2e5a8a", "#c0504d", "#e6c27a", "#3d6b4a", "#6b4a6b", "#f4f1ea")
_LP_FLOWERS = ("#e57373", "#f8bbd0", "#fdd835", "#ba68c8", "#f4f1ea", "#ff8a65")
_LP_MAGS = ("#e57373", "#4f7ea8", "#f4c430", "#f4f1ea", "#7cb342", "#ba68c8")
_LP_CLOTHES = ("#c0504d", "#f4f1ea", "#4f7ea8", "#e6c27a", "#3d6b4a", "#d99aa8", "#2b2b2e")
_LP_JARS = ("#c0392b", "#e8873a", "#f4c430", "#8e3a59", "#7cb342")


def _lp_crate(x, y, z, w, d, fruit, full=True, seed=0):
    wood = "#b08a5a"
    p = rbox(wood, (x, y, z), (w, 0.17, d), 0.012)
    p += box("#8f6d43", (x, y + 0.165, z), (w - 0.05, 0.02, d - 0.05))
    if not full:
        return p
    nx, nz = max(2, int(round(w / 0.14))), max(2, int(round(d / 0.14)))
    for i in range(nx):
        for j in range(nz):
            fx = x - (w - 0.12) / 2 + i * (w - 0.12) / max(1, nx - 1)
            fz = z - (d - 0.12) / 2 + j * (d - 0.12) / max(1, nz - 1)
            p += ball(fruit, (fx, y + 0.195 + ((i + j + seed) % 2) * 0.015, fz), 0.055, 6)
    return p


def _lp_awning(w, color="main", dy=0.0):
    white, dark = "#f4f1ea", "#2d3036"
    out, drop = 0.6, 0.26
    ang = np.degrees(np.arctan2(drop, out))
    slope = float(np.hypot(out, drop))
    n = max(4, int(round(w / 0.2)))
    sw = w / n
    p = rbox(dark, (0, 0.31 + dy, -0.11), (w, 0.05, 0.05), 0.01)
    for k in range(n):
        sx = -w / 2 + sw * (k + 0.5)
        col = color if k % 2 == 0 else white
        sl = rbox(col, (0, -0.015, 0), (sw, 0.03, slope), 0.006)
        p += moved(tilt(sl, ang, "x"), (sx, 0.21 + dy, -0.125 + out / 2))
        p += box(col, (sx, 0.02 + dy, -0.125 + out), (sw, 0.13 if k % 2 == 0 else 0.09, 0.024))
    for sx in (-1, 1):
        p += tube(dark, (sx * (w / 2 - 0.05), 0.02 + dy, -0.11), (sx * (w / 2 - 0.05), 0.09 + dy, -0.125 + out - 0.02), 0.014, sides=5)
    return p


def _lp_hanging_sign(color="main"):
    dark = "#2d3036"
    p = rbox(dark, (0, 0.09, -0.11), (0.05, 0.18, 0.04), 0.01)
    p += tube(dark, (0, 0.2, -0.11), (0, 0.2, 0.44), 0.016, sides=6)
    p += tube(dark, (0, 0.05, -0.11), (0, 0.2, 0.1), 0.012, sides=5)
    p += ball("#d4ad5a", (0, 0.2, 0.45), 0.024, 6)
    for sz in (0.12, 0.38):
        p += tube(dark, (0, 0.14, sz), (0, 0.2, sz), 0.008, sides=4)
    p += rbox(color, (0, -0.15, 0.25), (0.06, 0.3, 0.34), 0.015)
    p += rbox("#f4ecd8", (0, -0.125, 0.25), (0.072, 0.25, 0.28), 0.01)
    return p


@item
def mesa_cafe():
    """Mesinha de café (0,75 x 0,75, tampo em 0,74): pé de ferro e tampo redondo de pedra."""
    dark = "#2d3036"
    p = lathe(dark, (0, 0, 0), [(0, 0), (0.24, 0), (0.22, 0.04), (0.12, 0.09), (0.045, 0.12), (0.04, 0.67), (0.1, 0.7), (0, 0.7)], 10)
    p += disc("main:-0.22", (0, 0.695, 0), 0.34, 0.018, "y", 14)
    p += disc("main", (0, 0.71, 0), 0.36, 0.032, "y", 14)
    return p


@item
def cadeira_cafe():
    """Cadeira de café trançada (0,75 x 0,75): bambu e palhinha em duas cores."""
    bam, wv = "#b8864b", "#f4f1ea"
    p = []
    for sx in (-1, 1):
        p += tube(bam, (0.16 * sx, 0, 0.15), (0.16 * sx, 0.44, 0.15), 0.022, sides=6)
        p += tube(bam, (0.16 * sx, 0, -0.16), (0.16 * sx, 0.82, -0.16), 0.022, sides=6)
        p += tube(bam, (0.16 * sx, 0.14, -0.16), (0.16 * sx, 0.14, 0.15), 0.014, sides=5)
    p += tube(bam, (-0.16, 0.14, 0.15), (0.16, 0.14, 0.15), 0.014, sides=5)
    p += rbox(bam, (0, 0.43, 0), (0.38, 0.04, 0.36), 0.012)
    for k in range(5):
        p += box("main" if k % 2 == 0 else wv, (0, 0.474, -0.13 + k * 0.065), (0.34, 0.012, 0.064))
    for k in range(5):
        p += box("main" if k % 2 == 0 else wv, (-0.13 + k * 0.065, 0.68, -0.16), (0.064, 0.19, 0.028))
    p += rbox(bam, (0, 0.77, -0.16), (0.38, 0.036, 0.04), 0.012)
    p += rbox(bam, (0, 0.56, -0.16), (0.36, 0.03, 0.036), 0.01)
    return p


@item
def ombrelone():
    """Ombrelone de café (base 0,5 x 0,5, copa 2,2): guarda-sol quadrado em pirâmide listrada."""
    white = "#f4f1ea"
    p = rbox("#7d8187", (0, 0, 0), (0.46, 0.09, 0.46), 0.02)
    p += tube("#8a6a46", (0, 0.08, 0), (0, 1.72, 0), 0.038, sides=8)
    # 4 lados em triângulos fatiados em listras (sem sobreposição nos cantos!)
    top = np.array([0.0, 1.7, 0.0])
    R, rim_y = 1.08, 1.32
    for s in range(4):
        side = []
        n = 6
        for k in range(n):
            x0, x1 = -R + (2 * R) * k / n, -R + (2 * R) * (k + 1) / n
            col = "main" if k % 2 == 0 else white
            va = np.array([x0, rim_y, R])
            vb = np.array([x1, rim_y, R])
            fn = np.cross(va - top, vb - top)
            fn = (fn if fn[1] >= 0 else -fn) / (np.linalg.norm(fn) + 1e-12)
            side.append((col, np.array([top, va, vb], float), np.array([fn, fn, fn], float)))
            # Verso visível de baixo
            side.append((col, np.array([top, vb, va], float), np.array([-fn, -fn, -fn], float)))
            # Babado na ponta
            fh = 0.13 if k % 2 == 0 else 0.09
            side += box(col, ((x0 + x1) / 2, rim_y - fh / 2, R), ((x1 - x0) * 0.99, fh, 0.024))
        p += _rot_y(side, s * 90)
    p += lathe("#8a6a46", (0, 1.68, 0), [(0, 0), (0.065, 0), (0.03, 0.1), (0, 0.1)], 8)
    return p


@item
def banca_frutas():
    """Banca de frutas (2 x 1): cavalete de madeira com duas fileiras de caixotes coloridos."""
    p = []
    for sx in (-1, 1):
        p += tube("main:-0.2", (0.85 * sx, 0, 0.25), (0.85 * sx, 0.62, 0.25), 0.036, sides=4)
        p += tube("main:-0.2", (0.85 * sx, 0, -0.25), (0.85 * sx, 0.84, -0.25), 0.036, sides=4)
    p += rbox("main", (0, 0.6, 0.15), (1.9, 0.05, 0.55), 0.015)
    p += rbox("main", (0, 0.81, -0.25), (1.9, 0.05, 0.45), 0.015)
    p += box("main:-0.1", (0, 0.72, -0.06), (1.88, 0.2, 0.04))
    for row, (ry, rz) in enumerate(((0.65, 0.15), (0.86, -0.25))):
        for k in range(4):
            cx = -0.69 + k * 0.46
            p += _lp_crate(cx, ry, rz, 0.42, 0.38, _LP_FRUITS[(k + row * 2) % len(_LP_FRUITS)], True, k + row * 4)
            if row == 0:
                p += box("#f4f1ea", (cx, ry + 0.1, rz + 0.2), (0.12, 0.07, 0.012))
    return p


@item
def caixotes_feira():
    """Caixotes de feira (1 x 1): pilha low-poly com frutas variadas."""
    p = _lp_crate(-0.18, 0.0, 0.05, 0.46, 0.4, "#e8873a", False, 1)
    p += _lp_crate(0.24, 0.0, -0.1, 0.46, 0.4, "#7cb342", True, 2)
    p += _lp_crate(-0.16, 0.17, 0.02, 0.44, 0.38, "#c0392b", True, 3)
    p += _lp_crate(0.22, 0.0, 0.3, 0.4, 0.3, "#f4c430", True, 4)
    return p


@item
def carrinho_livros():
    """Carrinho de livros (1 x 0,5): duas prateleiras com livros coloridos e rodinhas."""
    dark = "#2d3036"
    p = []
    for sx in (-1, 1):
        for sz in (-1, 1):
            p += disc(dark, (0.38 * sx, 0.06, 0.12 * sz), 0.058, 0.032, "z", 8)
        p += rbox("main:-0.14", (0.44 * sx, 0.08, 0), (0.045, 0.7, 0.4), 0.012)
    for sy in (0.16, 0.46):
        p += rbox("main", (0, sy, 0), (0.9, 0.04, 0.4), 0.01)
        for k in range(10):
            bh = 0.16 + ((k * 3 + int(sy * 10)) % 4) * 0.022
            p += rbox(_LP_BOOKS[(k + int(sy * 10)) % len(_LP_BOOKS)], (-0.36 + k * 0.08, sy + 0.04, 0.01), (0.068, bh, 0.27), 0.008)
    for sx in (-1, 1):
        p += tube("main:-0.25", (0.16 * sx, 0.48, -0.04), (0.16 * sx, 0.78, -0.04), 0.014, sides=5)
    p += rbox("#2f3a33", (0, 0.76, -0.04), (0.42, 0.15, 0.028), 0.008)
    p += box("#e8e4da", (0, 0.835, -0.024), (0.28, 0.028, 0.006))
    return p


@item
def hidrante():
    """Hidrante (0,5 x 0,5): corpo torneado com bocas laterais e frontal."""
    p = lathe("main:-0.2", (0, 0, 0), [(0, 0), (0.16, 0), (0.15, 0.06), (0.115, 0.07), (0.115, 0.52), (0.145, 0.54), (0.145, 0.57), (0, 0.57)], 10)
    p += ball("main", (0, 0.58, 0), 0.112, 8, 0.85)
    p += disc("main:-0.3", (0, 0.66, 0), 0.038, 0.05, "y", 6)
    for sx in (-1, 1):
        p += tube("main:-0.1", (0.1 * sx, 0.36, 0), (0.2 * sx, 0.36, 0), 0.048, sides=8)
        p += disc("main:-0.3", (0.2 * sx, 0.36, 0), 0.056, 0.022 * sx, "x", 6)
    p += tube("main:-0.1", (0, 0.32, 0.1), (0, 0.32, 0.2), 0.058, sides=8)
    p += disc("main:-0.3", (0, 0.32, 0.2), 0.068, 0.024, "z", 6)
    return p


@item
def balizador():
    """Balizador de calçada (0,25 x 0,25): frade de ferro fundido."""
    p = lathe("main", (0, 0, 0), [(0, 0), (0.095, 0), (0.088, 0.08), (0.068, 0.1), (0.052, 0.5), (0.074, 0.52), (0.055, 0.54), (0, 0.54)], 8)
    p += ball("main:0.1", (0, 0.56, 0), 0.062, 8)
    return p


@item
def bicicletario():
    """Bicicletário (2 x 1): quatro arcos robustos de aço."""
    p = rbox("main:-0.2", (0, 0, 0), (1.92, 0.04, 0.16), 0.012)
    for k in range(4):
        bx = -0.72 + k * 0.48
        for sz in (-1, 1):
            p += tube("main", (bx, 0.02, 0.2 * sz), (bx, 0.56, 0.2 * sz), 0.028, sides=6)
        p += tube("main", (bx, 0.56, -0.2), (bx, 0.62, -0.14), 0.028, sides=6)
        p += tube("main", (bx, 0.62, -0.14), (bx, 0.62, 0.14), 0.028, sides=6)
        p += tube("main", (bx, 0.62, 0.14), (bx, 0.56, 0.2), 0.028, sides=6)
    return p


@item
def floreira_calcada():
    """Floreira de calçada (2 x 1): caixa de pedra/madeira com arbustos e flores."""
    p = rbox("main:-0.18", (0, 0, 0), (1.86, 0.08, 0.76), 0.016)
    p += rbox("main", (0, 0.07, 0), (1.9, 0.48, 0.8), 0.024)
    p += rbox("main:0.1", (0, 0.53, 0), (1.98, 0.06, 0.88), 0.018)
    p += box("#5a4434", (0, 0.57, 0), (1.78, 0.04, 0.68))
    for k in range(3):
        p += blob("#4f8a3a" if k % 2 == 0 else "#659a4a", (-0.58 + k * 0.58, 0.76, -0.06), (0.52, 0.4, 0.46), sides=7)
    for k in range(6):
        p += ball(_LP_FLOWERS[k % len(_LP_FLOWERS)], (-0.72 + k * 0.29, 0.67, 0.22), 0.072, 6)
    return p


@item
def oliveira_vaso():
    """Oliveira em vaso (1 x 1): vaso cônico de barro e copa verde-prateada."""
    p = lathe("main", (0, 0, 0), [(0, 0), (0.22, 0), (0.29, 0.39), (0.32, 0.41), (0.32, 0.46), (0.26, 0.46), (0.25, 0.4), (0, 0.4)], 10)
    p += disc("#5a4434", (0, 0.4, 0), 0.26, 0.03, "y", 8)
    p += tube("#6b5440", (0, 0.4, 0), (0.04, 1.05, 0), 0.045, 0.03, 6)
    p += tube("#6b5440", (0.02, 0.88, 0), (0.14, 1.12, 0.04), 0.028, 0.02, 5)
    for ox, oy, oz, sz, col in (
        (0.0, 1.24, 0.0, (0.58, 0.42, 0.56), "#8a9a6a"),
        (0.24, 1.18, 0.12, (0.4, 0.3, 0.38), "#a0ae82"),
        (-0.22, 1.2, -0.14, (0.42, 0.32, 0.4), "#94a676"),
        (0.04, 1.44, -0.02, (0.44, 0.3, 0.42), "#a8b48a"),
    ):
        p += blob(col, (ox, oy, oz), sz, sides=7)
    return p


@item
def topiaria():
    """Topiária em vaso (0,5 x 0,5): buxinho redondo em vaso quadrado."""
    p = rbox("main", (0, 0, 0), (0.36, 0.34, 0.36), 0.022)
    p += rbox("main:-0.1", (0, 0.33, 0), (0.42, 0.05, 0.42), 0.015)
    p += tube("#6b5440", (0, 0.36, 0), (0, 0.62, 0), 0.026, sides=6)
    p += ball("#3f7a36", (0, 0.78, 0), 0.22, 8)
    return p


@item
def banca_jornal():
    """Banca de jornal (2 x 2): quiosque com balcão, letreiro e revistas coloridas."""
    p = rbox("main", (0, 0, -0.2), (1.8, 1.32, 1.3), 0.03)
    p += rbox("main:-0.25", (0, 1.32, 0), (2.02, 0.1, 1.96), 0.025)
    p += rbox("main:-0.35", (0, 1.41, 0), (1.8, 0.06, 1.7), 0.018)
    p += rbox("#f4f1ea", (0, 1.07, 0.465), (1.76, 0.22, 0.04), 0.01)
    for k in range(5):
        p += box("main:-0.3", (-0.52 + k * 0.26, 1.18, 0.49), (0.16, 0.07, 0.01))
    p += box("#3a2e24", (0, 0.88, 0.46), (1.52, 0.34, 0.024))
    p += rbox("#a8794a", (0, 0.69, 0.62), (1.72, 0.05, 0.32), 0.012)
    for k in range(4):
        p += box("#e8e4da", (-0.54 + k * 0.36, 0.755, 0.62), (0.24, 0.03, 0.25))
    for sx in (-1, 1):
        p += tube("main:-0.25", (0.88 * sx, 0, 0.6), (0.88 * sx, 1.34, 0.6), 0.036, sides=4)
    for row in range(2):
        for k in range(6):
            mg = box(_LP_MAGS[(k + row * 3) % len(_LP_MAGS)], (0, 0, 0), (0.2, 0.24, 0.022))
            p += moved(tilt(mg, -10, "x"), (-0.65 + k * 0.26, 0.22 + row * 0.27, 0.47))
    return p


@item
def relogio_rua():
    """Relógio de rua (1 x 1): poste de ferro com mostrador de dupla face."""
    dark = "#2d3036"
    p = rbox("main:-0.1", (0, 0, 0), (0.42, 0.12, 0.42), 0.02)
    p += lathe("main", (0, 0.11, 0), [(0, 0), (0.14, 0), (0.08, 0.18), (0.048, 0.22), (0.048, 1.54), (0.09, 1.58), (0, 1.58)], 8)
    p += disc("main", (0, 1.94, -0.09), 0.26, 0.18, "z", 12)
    for s in (-1, 1):
        p += disc("#f4f1ea", (0, 1.94, 0.09 * s), 0.21, 0.014 * s, "z", 12)
        p += box(dark, (0, 2.01, 0.1 * s), (0.022, 0.14, 0.01))
        p += box(dark, (0.05, 1.94, 0.1 * s), (0.11, 0.022, 0.01))
    p += ball("#d4ad5a", (0, 2.23, 0), 0.05, 6)
    return p


@item
def caixa_postal():
    """Caixa de correio de rua (0,5 x 0,5): poste, topo arredondado e boca de cartas."""
    p = tube("main:-0.28", (0, 0, 0), (0, 0.6, 0), 0.06, sides=8)
    p += rbox("main", (0, 0.58, 0), (0.42, 0.48, 0.36), 0.025)
    p += disc("main", (-0.21, 1.05, 0), 0.18, 0.42, "x", 10)
    p += box("#2d3036", (0, 0.94, 0.182), (0.26, 0.04, 0.022))
    p += box("#2e4a6b", (0, 0.72, 0.182), (0.22, 0.13, 0.012))
    return p


@item
def aquecedor_externo():
    """Aquecedor de varanda (0,5 x 0,5): parte 0 é a grade acesa que esquenta a luz."""
    lit = rbox("#ff9a4a", (0, 1.44, 0), (0.2, 0.2, 0.2), 0.04)
    body = lathe("main", (0, 0, 0), [(0, 0), (0.22, 0), (0.19, 0.08), (0.16, 0.1), (0.13, 0.52), (0.036, 0.56), (0.036, 1.46), (0, 1.46)], 10)
    body += lathe("main", (0, 1.62, 0), [(0, 0), (0.42, 0), (0.08, 0.12), (0.05, 0.16), (0, 0.16)], 12)
    return tag(lit, "lamp") + body


@item
def divisoria_cafe():
    """Cerquinha de varanda (2 x 1): postes escuros, lona listrada e jardineira."""
    p = []
    for sx in (-1, 0, 1):
        p += rbox("main:-0.3", (0.92 * sx, 0, 0), (0.08, 0.82, 0.08), 0.012)
    for k in range(6):
        side = -0.92 + (k + 0.5) * (1.84 / 6)
        p += box("main" if k % 2 == 0 else "#f4f1ea", (side, 0.42, 0), (1.84 / 6, 0.58, 0.036))
    p += rbox("#8a6a46", (0, 0.79, 0), (1.92, 0.12, 0.24), 0.016)
    for k in range(7):
        col = "#4f8a3a" if k % 2 == 0 else _LP_FLOWERS[k % len(_LP_FLOWERS)]
        p += ball(col, (-0.75 + k * 0.25, 0.94, 0), 0.09, 6)
    return p


@item
def cardapio_pedestal():
    """Cardápio de pé (0,5 x 0,5): parte 0 é a luzinha de cima que acende."""
    lit = rbox("#ffe2a8", (0, 1.22, 0.02), (0.14, 0.06, 0.09), 0.012)
    dark = "#2d3036"
    body = disc(dark, (0, 0, 0), 0.19, 0.06, "y", 10)
    body += tube(dark, (0, 0.05, 0), (0, 0.96, 0), 0.028, sides=8)
    board = rbox("main", (0, -0.24, 0), (0.44, 0.48, 0.045), 0.014)
    board += box("#f4ecd8", (0, 0, 0.025), (0.36, 0.4, 0.01))
    for k in range(4):
        board += box("#6b4a2b", (0, 0.12 - k * 0.075, 0.033), (0.24 - (k % 2) * 0.05, 0.02, 0.005))
    body += moved(tilt(board, -25, "x"), (0, 1.0, 0.03))
    body += box(dark, (0, 1.28, -0.06), (0.03, 0.04, 0.2))
    return tag(lit, "lamp") + body


@item
def expositor_paes():
    """Expositor de pães (2 x 1): 3 prateleiras inclinadas com cestos de pães e baguetes."""
    p = []
    for sx in (-1, 1):
        p += rbox("main:-0.15", (0.94 * sx, 0, 0), (0.065, 1.44, 0.6), 0.015)
    p += rbox("main", (0, 1.4, 0), (1.96, 0.06, 0.66), 0.015)
    for st in range(3):
        sy = 0.28 + st * 0.4
        sh = rbox("main", (0, 0, 0), (1.84, 0.045, 0.56), 0.01)
        for k in range(4):
            bx = -0.66 + k * 0.44
            sh += rbox("#c49a5a", (bx, 0.04, 0), (0.38, 0.1, 0.42), 0.012)
            for q in range(2):
                bcol = "#c98a42" if (st + k + q) % 2 == 0 else "#e0b070"
                sh += blob(bcol, (bx - 0.08 + q * 0.16, 0.16, 0.02 * (q - 0.5)), (0.11, 0.09, 0.28 if (st + k) % 2 == 0 else 0.15), sides=6)
        p += moved(tilt(sh, 12, "x"), (0, sy, 0.02))
    return p


@item
def balcao_loja():
    """Balcão de loja (2 x 1, tampo em 0,86): madeira almofadada."""
    p = rbox("main:-0.28", (0, 0, 0.02), (1.96, 0.08, 0.86), 0.015)
    p += rbox("main", (0, 0.07, -0.02), (1.96, 0.76, 0.86), 0.026)
    p += rbox("main:-0.18", (0, 0.82, 0), (2.02, 0.045, 0.96), 0.016)
    for k in range(4):
        p += rbox("main:0.1", (-0.72 + k * 0.48, 0.15, 0.405), (0.38, 0.58, 0.028), 0.012)
    return p


@item
def estante_mercearia():
    """Estante de mercearia (2 x 1): 4 prateleiras cheias de potes, latas e pacotes."""
    p = rbox("main:-0.2", (0, 0, -0.24), (1.96, 1.5, 0.05), 0.015)
    for sx in (-1, 1):
        p += rbox("main", (0.96 * sx, 0, -0.02), (0.055, 1.5, 0.48), 0.012)
    p += rbox("main", (0, 1.48, -0.02), (2.0, 0.065, 0.52), 0.016)
    for st in range(4):
        sy = 0.1 + st * 0.35
        p += rbox("main", (0, sy, -0.02), (1.88, 0.036, 0.46), 0.01)
        for k in range(7):
            gx = -0.76 + k * 0.253
            col = _LP_JARS[(k + st) % len(_LP_JARS)]
            if (st + k) % 2 == 0:
                p += lathe(col, (gx, sy + 0.035, 0.02), [(0, 0), (0.072, 0), (0.072, 0.16), (0, 0.16)], 8)
                p += disc("#d4ad5a", (gx, sy + 0.195, 0.02), 0.075, 0.028, "y", 8)
            else:
                p += rbox(col, (gx, sy + 0.035, 0.02), (0.16, 0.21, 0.1), 0.012)
    return p


@item
def arara_roupas():
    """Arara de roupas (2 x 1): estrutura cromada com rodinhas e roupas coloridas."""
    dark = "#2d3036"
    p = []
    for sx in (-1, 1):
        p += tube(STEEL, (0.9 * sx, 0.06, 0), (0.9 * sx, 1.38, 0), 0.026, sides=6)
        p += rbox(STEEL, (0.9 * sx, 0.04, 0), (0.06, 0.04, 0.5), 0.01)
        for sz in (-1, 1):
            p += ball(dark, (0.9 * sx, 0.03, 0.22 * sz), 0.034, 6)
    p += tube(STEEL, (-0.92, 1.38, 0), (0.92, 1.38, 0), 0.022, sides=6)
    for k in range(9):
        hx = -0.72 + k * 0.18
        cc = _LP_CLOTHES[k % len(_LP_CLOTHES)]
        p += box(dark, (hx, 1.33, 0), (0.016, 0.1, 0.016))
        p += rbox(cc, (hx, 0.72 - (k % 2) * 0.08, 0), (0.08, 0.56 + (k % 2) * 0.08, 0.38), 0.02)
    return p


@item
def manequim():
    """Manequim de vitrine (0,5 x 0,5): vestido em cor main sobre pedestal."""
    dark, skin = "#2d3036", "#e8dcc4"
    p = disc(dark, (0, 0, 0), 0.18, 0.045, "y", 10)
    p += tube(dark, (0, 0.04, 0), (0, 0.68, 0), 0.022, sides=6)
    p += lathe("main", (0, 0.64, 0), [(0, 0), (0.17, 0), (0.11, 0.28), (0.155, 0.44), (0.125, 0.48), (0, 0.48)], 10)
    p += lathe(skin, (0, 1.1, 0), [(0, 0), (0.12, 0), (0.095, 0.18), (0.038, 0.22), (0.038, 0.28), (0, 0.28)], 8)
    p += ball(skin, (0, 1.44, 0), 0.082, 8, 1.15)
    return p


@item
def toldo():
    """Toldo listrado (1 x 0,5 na parede)."""
    return _lp_awning(1.0)


@item
def toldo_largo():
    """Toldo listrado largo (2 x 0,5 na parede)."""
    return _lp_awning(2.0)


@item
def letreiro_toldo():
    """Fachada com letreiro e toldo (2 x 0,5 na parede)."""
    p = rbox("main:-0.28", (0, 0.27, -0.1), (1.96, 0.3, 0.06), 0.015)
    p += rbox("#f4ecd8", (0, 0.31, -0.07), (1.82, 0.22, 0.024), 0.008)
    for k in range(6):
        p += box("main:-0.3", (-0.6 + k * 0.24, 0.42, -0.052), (0.15, 0.08, 0.012))
    p += _lp_awning(2.0, "main", -0.08)
    return p


@item
def letreiro_loja():
    """Letreiro de loja (2 x 0,25 na parede): parte 0 são as 2 luminárias que acendem."""
    lit = rbox("#ffe2a8", (-0.62, 0.37, 0.13), (0.14, 0.06, 0.09), 0.012)
    lit += rbox("#ffe2a8", (0.62, 0.37, 0.13), (0.14, 0.06, 0.09), 0.012)
    body = rbox("main", (0, 0.0, -0.1), (1.92, 0.34, 0.06), 0.015)
    body += rbox("main:-0.22", (0, 0.04, -0.07), (1.8, 0.26, 0.024), 0.01)
    for k in range(6):
        body += box("#d4ad5a", (-0.6 + k * 0.24, 0.17, -0.052), (0.15, 0.11, 0.012))
    for sx in (-1, 1):
        body += tube("#2d3036", (0.62 * sx, 0.34, -0.1), (0.62 * sx, 0.43, 0.13), 0.014, sides=5)
    return tag(lit, "lamp") + body


@item
def placa_cafe():
    """Placa de café (0,5 x 0,25 na parede): bandeira com xícara."""
    p = _lp_hanging_sign()
    p += rbox("#6b4a2b", (0, -0.04, 0.25), (0.095, 0.11, 0.12), 0.02)
    p += box("#6b4a2b", (0, -0.06, 0.25), (0.095, 0.02, 0.2))
    return p


@item
def placa_padaria():
    """Placa de padaria (0,5 x 0,25 na parede): bandeira com pão dourado."""
    p = _lp_hanging_sign()
    p += blob("#d9a35a", (0, 0.0, 0.25), (0.11, 0.1, 0.22), sides=8)
    for k in range(3):
        p += box("#8a5a2b", (0, 0.035, 0.19 + k * 0.06), (0.115, 0.018, 0.02))
    return p


@item
def placa_flores():
    """Placa de floricultura (0,5 x 0,25 na parede): bandeira com flor."""
    p = _lp_hanging_sign()
    for sx in (-1, 1):
        p += box("#4f8a3a", (0.042 * sx, -0.05, 0.25), (0.016, 0.12, 0.026))
        for k in range(5):
            a = k * 2 * np.pi / 5
            p += ball("#e57373", (0.046 * sx, 0.04 + np.cos(a) * 0.048, 0.25 + np.sin(a) * 0.048), 0.032, 6)
        p += ball("#fdd835", (0.052 * sx, 0.04, 0.25), 0.026, 6)
    return p


@item
def floreira_janela():
    """Floreira de janela (1 x 0,25 na parede): floreira de terracota com gerânios."""
    for sx in (-1, 1):
        p = [] if sx == -1 else p
        p += box("#2d3036", (0.35 * sx, 0.0, -0.06), (0.035, 0.12, 0.13))
    p += rbox("#b5654a", (0, 0.01, -0.02), (0.92, 0.14, 0.2), 0.016)
    p += rbox("#c47a5a", (0, 0.14, -0.02), (0.98, 0.036, 0.24), 0.012)
    for k in range(5):
        fx = -0.36 + k * 0.18
        p += blob("#3f7a36" if k % 2 == 0 else "#529144", (fx, 0.22, -0.02), (0.2, 0.14, 0.18), sides=6)
        p += ball("main", (fx + 0.01, 0.29, 0.01), 0.052, 6)
    return p


@item
def lampiao_parede():
    """Lampião de parede (0,5 x 0,25 na parede): parte 0 é o vidro iluminado."""
    lit = rbox("#ffe2a8", (0, -0.09, 0.12), (0.14, 0.18, 0.14), 0.015)
    body = rbox("main", (0, -0.12, -0.11), (0.12, 0.24, 0.04), 0.01)
    body += tube("main", (0, 0.12, -0.11), (0, 0.12, 0.12), 0.018, sides=6)
    body += lathe("main", (0, 0.09, 0.12), [(0, 0), (0.14, 0), (0.04, 0.09), (0, 0.09)], 4)
    body += rbox("main", (0, -0.12, 0.12), (0.16, 0.036, 0.16), 0.01)
    for sx in (-1, 1):
        for sz in (-1, 1):
            body += box("main", (0.072 * sx, 0.0, 0.12 + 0.072 * sz), (0.022, 0.2, 0.022))
    return tag(lit, "lamp") + body


@item
def condensadora():
    """Ar-condicionado externo (0,75 x 0,5 na parede): unidade nas mãos-francesas com cano."""
    dark = "#2d3036"
    p = []
    for sx in (-1, 1):
        p += box(dark, (0.28 * sx, -0.02, 0.0), (0.036, 0.036, 0.4))
        p += tube(dark, (0.28 * sx, -0.22, -0.12), (0.28 * sx, -0.02, 0.14), 0.018, sides=5)
    p += rbox("main", (0, 0.0, 0.03), (0.7, 0.42, 0.3), 0.024)
    p += disc("#7d858d", (-0.08, 0.21, 0.175), 0.15, 0.022, "z", 12)
    p += disc("#2d3036", (-0.08, 0.21, 0.188), 0.11, 0.012, "z", 10)
    p += rbox("main:-0.12", (0.24, 0.06, 0.18), (0.13, 0.28, 0.018), 0.008)
    p += tube("#e8e4da", (0.36, 0.12, -0.08), (0.36, -0.28, -0.08), 0.022, sides=6)
    return p


@item
def sacada_ferro():
    """Sacada de ferro (1 x 0,5 na parede): base de pedra, gradil e 2 vasinhos."""
    p = rbox("#cfc8bb", (0, 0.0, 0.1), (1.02, 0.07, 0.48), 0.016)
    for sx in (-1, 1):
        p += tube("#cfc8bb", (0.4 * sx, -0.22, -0.1), (0.4 * sx, 0.02, 0.24), 0.026, sides=5)
    p += rbox("main", (0, 0.56, 0.31), (1.02, 0.045, 0.045), 0.012)
    p += rbox("main", (0, 0.08, 0.31), (1.02, 0.03, 0.03), 0.008)
    for sx in (-1, 1):
        p += tube("main", (0.48 * sx, 0.58, -0.11), (0.48 * sx, 0.58, 0.31), 0.022, sides=6)
        p += tube("main", (0.48 * sx, 0.06, 0.31), (0.48 * sx, 0.58, 0.31), 0.022, sides=6)
        for k in range(3):
            p += box("main", (0.48 * sx, 0.32, -0.04 + k * 0.12), (0.022, 0.48, 0.022))
    for k in range(9):
        p += box("main", (-0.36 + k * 0.09, 0.32, 0.31), (0.02, 0.48, 0.02))
    for sx in (-1, 1):
        vx = 0.32 * sx
        p += lathe("#b5654a", (vx, 0.065, 0.12), [(0, 0), (0.06, 0), (0.08, 0.16), (0, 0.16)], 8)
        p += blob("#3f7a36", (vx, 0.28, 0.12), (0.19, 0.15, 0.19), sides=6)
        p += ball("#e57373" if sx > 0 else "#fdd835", (vx + 0.02, 0.35, 0.14), 0.046, 6)
    return p


@item
def cardapio_parede():
    """Cardápio de parede (0,75 x 0,25): quadro-negro com moldura e linhas de giz."""
    p = rbox("main", (0, 0.0, -0.1), (0.68, 0.62, 0.045), 0.015)
    p += box("#2f3a33", (0, 0.31, -0.074), (0.56, 0.5, 0.01))
    p += box("#e8c14a", (0, 0.5, -0.066), (0.32, 0.04, 0.006))
    for k in range(4):
        p += box("#f4f1ea", (-0.04, 0.4 - k * 0.08, -0.066), (0.3 - (k % 2) * 0.06, 0.024, 0.005))
        p += box("#f4f1ea", (0.2, 0.4 - k * 0.08, -0.066), (0.055, 0.024, 0.005))
    return p


@item
def relogio_bandeira():
    """Relógio de fachada (0,5 x 0,25 na parede): dupla face saindo no braço de ferro."""
    dark = "#2d3036"
    p = rbox("main", (0, -0.05, -0.11), (0.11, 0.3, 0.04), 0.012)
    for y in (0.02, 0.18):
        p += tube("main", (0, y, -0.11), (0, y, 0.18), 0.018, sides=6)
    p += disc("main", (-0.055, 0.1, 0.32), 0.18, 0.11, "x", 12)
    for s in (-1, 1):
        p += disc("#f4f1ea", (0.056 * s, 0.1, 0.32), 0.145, 0.012 * s, "x", 12)
        p += box(dark, (0.066 * s, 0.14, 0.32), (0.008, 0.085, 0.016))
        p += box(dark, (0.066 * s, 0.1, 0.35), (0.008, 0.016, 0.068))
    p += ball("#d4ad5a", (0, 0.3, 0.32), 0.035, 6)
    return p


@item
def vaso_pendurado():
    """Vaso pendurado (0,5 x 0,25 na parede): braço de ferro e folhagem caindo."""
    dark = "#2d3036"
    p = rbox(dark, (0, 0.22, -0.11), (0.07, 0.18, 0.03), 0.01)
    p += tube(dark, (0, 0.36, -0.11), (0, 0.36, 0.24), 0.014, sides=6)
    p += tube(dark, (0, 0.22, -0.11), (0, 0.36, 0.08), 0.01, sides=5)
    for k in range(3):
        a = k * 2 * np.pi / 3
        p += tube(dark, (0, 0.36, 0.2), (np.cos(a) * 0.095, 0.14, 0.2 + np.sin(a) * 0.095), 0.006, sides=4)
    p += lathe("main", (0, 0.01, 0.2), [(0, 0), (0.075, 0), (0.11, 0.14), (0, 0.14)], 10)
    p += blob("#3f7a36", (0, 0.17, 0.2), (0.26, 0.13, 0.26), sides=7)
    for k in range(5):
        a = k * 2 * np.pi / 5
        p += blob("#4f8a3a", (np.cos(a) * 0.11, 0.04, 0.2 + np.sin(a) * 0.11), (0.07, 0.22, 0.07), sides=5)
    return p


@item
def poste_barbearia():
    """Poste de barbearia (0,25 x 0,25 na parede): cilindro listrado."""
    p = rbox("#cfd6dc", (0, -0.04, -0.11), (0.09, 0.52, 0.035), 0.012)
    p += lathe("#cfd6dc", (0, -0.06, 0.02), [(0, 0), (0.068, 0), (0.068, 0.055), (0, 0.055)], 10)
    p += lathe("#cfd6dc", (0, 0.45, 0.02), [(0, 0), (0.068, 0), (0.068, 0.055), (0, 0.055)], 10)
    cols = ("#c0392b", "#f4f1ea", "#2e4a8a")
    for k in range(9):
        p += lathe(cols[k % 3], (0, 0.0 + k * 0.05, 0.02), [(0, 0), (0.052, 0), (0.052, 0.05), (0, 0.05)], 10)
    p += ball("#cfd6dc", (0, 0.53, 0.02), 0.052, 8)
    return p


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, f in ALL.items():
        if len(sys.argv) < 3 or name in sys.argv[2:]:
            save(name, f())
