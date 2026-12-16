#!/usr/bin/env python3
"""Gera as imagens de textures/ a partir de materiais CC0 do ambientCG.

Só é preciso rodar de novo para mudar o desenho de uma textura:
    python3 tools/make_textures.py PASTA_DOS_MATERIAIS [nome ...]
PASTA_DOS_MATERIAIS tem uma subpasta por material (Grass005/Color.jpg, NormalGL.jpg,
Displacement.jpg, AmbientOcclusion.jpg), vindos do zip "1K-JPG" de https://ambientcg.com.

Cada textura cobre 4 x 4 quadrados do jogo (256 px por quadrado) e se repete sem emenda.
  nome.jpg    R = claro/escuro (0,5 = a cor do catálogo), G = quanto vira "cor do desenho"
              (rejunte, veio...), B = aspereza (0 = espelhado)
  nome_n.jpg  relevo (normal map, padrão OpenGL)
"""
import os
import sys

import numpy as np
from PIL import Image

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
N = 1024
T = N // 4  # 1 quadrado do jogo
Y, X = np.mgrid[0:N, 0:N].astype(np.float32) + 0.5
RNG = np.random.default_rng(7)


# ---------- ferramentas ----------

def img(mat, kind, gray=True):
    p = f"{SRC}/{mat}/{kind}.jpg"
    if not os.path.exists(p):
        return np.ones((N, N), np.float32)
    im = Image.open(p)
    a = np.asarray(im.convert("L") if gray and im.mode == "RGB" else im).astype(np.float32)
    a /= 65535.0 if im.mode.startswith("I") else 255.0
    reps = (N // a.shape[0], N // a.shape[1]) + (1,) * (a.ndim - 2)
    return np.tile(a, reps)


def blur(a, s):
    """Desfoque que dá a volta nas bordas (mantém a repetição sem emenda)."""
    f = np.fft.fftfreq(N)
    g = np.exp(-2 * (np.pi * s) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g)).astype(np.float32)


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def noise(s, seed=0):
    """Ruído suave que se repete, desvio 1."""
    a = blur(np.random.default_rng(seed).standard_normal((N, N)), s)
    return (a - a.mean()) / a.std()


def photo(mat, even=0.6, ao=0.7):
    """Claro/escuro da foto em volta de 0. `even` tira as manchas grandes, que entregam a repetição."""
    l = img(mat, "Color") ** 2.2 * img(mat, "AmbientOcclusion") ** ao
    l = l / (blur(l, 90) ** even * l.mean() ** (1 - even))
    return l / l.mean() - 1


def bump(mat):
    n = img(mat, "NormalGL", False)[..., :2] * 2 - 1
    return n - n.mean((0, 1))


def turned(k, n):
    """A mesma foto deitada (troca x e y)."""
    return k.T, np.stack([-n[..., 1].T, -n[..., 0].T], -1)


def relief(h):
    """Relevo (px) -> normal."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    return np.stack([-dx, dy], -1)


def rnd(idx, seed=0):
    """Um número 0..1 por peça."""
    t = np.random.default_rng(100 + seed).random(int(idx.max()) + 1).astype(np.float32)
    return t[idx]


def cut(a, idx, seed=0):
    """Cada peça recebe um pedaço diferente da foto."""
    ox = (rnd(idx, seed) * N).astype(int)
    oy = (rnd(idx, seed + 1) * N).astype(int)
    return a[(Y.astype(int) + oy) % N, (X.astype(int) + ox) % N]


def grid(w, h, shift=0.0, jitter=False):
    """Placas de w x h px: (número da peça, distância até a borda dela). shift = desencontro por fileira."""
    rows, cols = round(N / h), round(N / w)
    r = np.floor(Y / h).astype(int) % rows
    off = np.random.default_rng(3).random(rows)[r] * N if jitter else (r % 2) * shift * w
    x = (X + off) % N
    c = np.floor(x / w).astype(int) % cols
    d = np.minimum(np.minimum(x % w, w - x % w), np.minimum(Y % h, h - Y % h))
    return r * cols + c, d


def cells(n, seed, jitter=0.36):
    """Pedras irregulares: (número, distância até a divisa, centro x, centro y)."""
    g = np.random.default_rng(seed)
    s = N / n
    px = (np.arange(n)[None, :] + 0.5 + g.uniform(-jitter, jitter, (n, n))) * s
    py = (np.arange(n)[:, None] + 0.5 + g.uniform(-jitter, jitter, (n, n))) * s
    gi, gj = (X // s).astype(int), (Y // s).astype(int)
    P = []
    for dj in range(-2, 3):
        for di in range(-2, 3):
            i, j = gi + di, gj + dj
            P.append((px[j % n, i % n] + (i // n) * N, py[j % n, i % n] + (j // n) * N, (j % n) * n + i % n))
    D = np.stack([(X - a) ** 2 + (Y - b) ** 2 for a, b, _ in P])
    b = D.argmin(0)[None]
    qx, qy, idx = (np.take_along_axis(np.stack([p[k] for p in P]), b, 0)[0] for k in range(3))
    d = np.full((N, N), 1e9, np.float32)
    for a, c, _ in P:
        L = np.hypot(a - qx, c - qy)
        e = ((a + qx) / 2 - X) * (a - qx) + ((c + qy) / 2 - Y) * (c - qy)
        d = np.where(L > 1e-3, np.minimum(d, e / np.maximum(L, 1e-3)), d)
    return idx, d, qx % N, qy % N


def save(name, k, g=0.0, rough=0.9, n=None):
    g = np.broadcast_to(np.asarray(g, np.float32), (N, N))
    free = g < 0.3
    k = np.clip(k - (k[free].mean() if free.any() else 0) * (1 - g), -1, 1)  # a média fica na cor do catálogo
    m = np.stack([k * 0.5 + 0.5, np.clip(g, 0, 1), np.broadcast_to(np.asarray(rough, np.float32), (N, N))], -1)
    if n is None:
        n = np.zeros((N, N, 2), np.float32)
    z = np.ones((N, N, 1), np.float32)
    v = np.concatenate([n, z], -1)
    v /= np.linalg.norm(v, axis=-1, keepdims=True)
    for a, end in ((m, ""), (v * 0.5 + 0.5, "_n")):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(
            f"{OUT}/{name}{end}.jpg", quality=88, subsampling=0, optimize=True)


def tiles(w, h, gap, bevel, shift=0.0, jitter=False):
    """Placas com rejunte: (peça, quanto é rejunte, relevo da borda)."""
    idx, d = grid(w, h, shift, jitter)
    return idx, 1 - smooth(d, gap - 0.8, gap + 0.8), smooth(d, gap - 1, gap + bevel)


# ---------- pisos e chão ----------

def grama():
    k = photo("Grass005", 0.8)
    save("grama", k * 0.42 + blur(k, 5) * 0.6 + noise(26, 1) * 0.03, 0, 1, bump("Grass005") * 0.35)


def terra():
    save("terra", photo("Ground048", 0.9) * 0.4, 0, 1, bump("Ground048") * 0.5)


def areia():
    save("areia", photo("Ground080", 0.9) * 0.9 + photo("Ground093C") * 0.4, 0, 1, bump("Ground080") * 0.9)


def cimento():
    save("cimento", photo("Concrete034", 0.8) * 0.6 + photo("Concrete036", 1) * 0.2, 0, 0.8, bump("Concrete034") * 0.5)


def stones(name, mat, k, b):
    h = img(mat, "Displacement")
    gap = 1 - smooth(h, np.percentile(h, 4), np.percentile(h, 30))
    save(name, np.clip(photo(mat, 0.9, 1) * k, -0.8, 0.7), gap * 0.5, 0.9, bump(mat) * b)


def brita():
    stones("brita", "Rocks006", 0.32, 0.5)


def cascalho():
    stones("cascalho", "Rocks022", 0.38, 0.6)


def wood(mat, idx, flip=False):
    k, n = photo(mat, 0.9), bump(mat)
    if flip:
        k, n = turned(k, n)
    return cut(k, idx, 5), cut(n, idx, 5)


def madeira():
    idx, gap, h = tiles(T * 2, T / 4, 0.9, 3, jitter=True)
    k, n = wood("Wood049", idx)
    save("madeira", k * 0.3 + (rnd(idx) - 0.5) * 0.26, np.maximum(gap, np.clip(-k, 0, 1) * 0.35), 0.45 + gap * 0.4,
         n * 0.16 + relief(h * 1.6))


def deck():
    idx, gap, h = tiles(T * 4, N / 12, 4, 6, jitter=True)
    k, n = wood("Wood048", idx)
    save("deck", k * 0.42 + (rnd(idx) - 0.5) * 0.2 - gap * 0.6, np.maximum(gap, np.clip(-k, 0, 1) * 0.4), 0.75,
         n * 0.35 + relief(h * 4))


def taco():
    horiz = (np.floor(X / T) + np.floor(Y / T)) % 2 == 0
    a, b = (grid(T, T / 4), grid(T / 4, T))
    idx = np.where(horiz, a[0], b[0] + 64)
    d = np.where(horiz, a[1], b[1])
    gap, h = 1 - smooth(d, 0.2, 1.7), smooth(d, 0, 4)
    (k1, n1), (k2, n2) = wood("Wood049", idx), wood("Wood049", idx, True)
    k, n = np.where(horiz, k1, k2), np.where(horiz[..., None], n1, n2)
    save("taco", k * 0.28 + (rnd(idx) - 0.5) * 0.3, np.maximum(gap, np.clip(-k, 0, 1) * 0.35), 0.4 + gap * 0.4,
         n * 0.15 + relief(h * 1.6))


def porcelanato():
    idx, gap, h = tiles(T * 2, T * 2, 1.4, 4)
    k = cut(photo("Concrete034", 0.5), idx) * 0.5
    save("porcelanato", k + (rnd(idx) - 0.5) * 0.07 - gap * 0.3, gap, 0.18 + gap * 0.6, relief(h * 1.6))


def marmore():
    idx, gap, h = tiles(T * 2, T * 2, 0.9, 3)
    l = cut(photo("Marble012", 0.7), idx)
    vein = smooth(-l, 0.16, 0.75)
    save("marmore", np.clip(l, -0.2, 0.2) * 0.45 - gap * 0.3, np.maximum(vein * 0.8, gap * 0.8), 0.12 + gap * 0.5, relief(h * 1.2))


def glazed(name, w, h_, gap, tone, shift=0.0, bevel=7, height=5.0):
    """Azulejo esmaltado: borda arredondada, leve ondulação e brilho."""
    idx, g, h = tiles(w, h_, gap, bevel, shift)
    tilt = np.stack([rnd(idx, 8) - 0.5, rnd(idx, 9) - 0.5], -1) * 0.05
    k = (rnd(idx) - 0.5) * tone + noise(14, 2) * 0.012 + cut(photo("Clay002", 0.3), idx) * 0.15 - (1 - h) * 0.1
    save(name, k * (1 - g), g, 0.12 + g * 0.75, relief(h * height + noise(10, 4) * 0.25) + tilt * (1 - g)[..., None])


def azulejo():
    glazed("azulejo", T / 2, T / 2, 2.2, 0.08)


def pastilha():
    glazed("pastilha", T / 8, T / 8, 1.8, 0.34, bevel=4, height=3)


def ladrilho():
    idx, gap, h = tiles(T, T, 0.8, 3)
    u, v = np.abs(X % T / T - 0.5), np.abs(Y % T / T - 0.5)
    a = 1.6 / T
    r, rc = np.hypot(u, v), np.hypot(0.5 - u, 0.5 - v)
    ang = np.arctan2(Y % T / T - 0.5, X % T / T - 0.5)

    def on(dist):  # dentro = dist < 0
        return 1 - smooth(dist, -a, a)

    flor = on(r - (0.13 + 0.1 * np.abs(np.cos(2 * ang)) ** 1.5))  # quatro pétalas
    flor *= 1 - on(r - 0.055)
    anel = on(np.abs(u + v - 0.36) - 0.018)
    canto = np.maximum(on(np.abs(rc - 0.2) - 0.022), on(rc - 0.1))
    borda = on(np.abs(np.maximum(u, v) - 0.475) - 0.009)
    g = np.maximum.reduce([flor, anel, canto, borda])
    wear = cut(photo("Concrete034", 0.4), idx)
    save("ladrilho", wear * 0.6 + (rnd(idx) - 0.5) * 0.05 - gap * 0.35, g * (0.94 - np.clip(wear, 0, 0.5) * 0.5), 0.5, relief(h * 1.5))


def ceramica():
    idx, gap, h = tiles(T, T, 4, 9)
    k = cut(photo("Concrete047A", 0.6), idx) * 0.3 + cut(photo("Clay002", 0), idx) * 0.8 + (rnd(idx) - 0.5) * 0.28
    save("ceramica", k - (1 - h) * (1 - gap) * 0.12, gap, 0.6 + gap * 0.3,
         relief(h * 5 + noise(16, 5) * 0.5) + cut(bump("Concrete047A"), idx) * 0.15)


def calcada():
    idx, gap, h = tiles(T, T, 2.6, 7)
    save("calcada", cut(photo("Concrete047A", 0.8), idx) * 0.6 + (rnd(idx) - 0.5) * 0.1 - gap * 0.25, gap, 0.95,
         relief(h * 4) + cut(bump("Concrete047A"), idx) * 0.5)


def portuguesa():
    idx, d, cx, cy = cells(36, 11)
    gap, h = 1 - smooth(d, 0.8, 2.6), smooth(d, 0.5, 7)
    wave = ((cy + np.sin(cx / N * 2 * np.pi * 2) * T * 0.22) % T) >= T / 2  # a cor é da pedra inteira
    k = cut(photo("Concrete036", 0.8), idx) * 0.3 + (rnd(idx) - 0.5) * 0.16
    save("portuguesa", k - gap * 0.4, np.where(gap > 0.5, wave * 0.6 + 0.25, wave * 1.0), 0.7, relief(h * 4))


def pedra():
    h = img("Tiles093", "Displacement")
    c = img("Tiles093", "Color", False)
    warm = blur(c[..., 0] - c[..., 2], 1.2)  # o rejunte é marrom, a pedra é cinza
    gap = smooth(warm, 0.05, 0.12)
    idx, *_ = cells(10, 5)
    k = photo("Tiles093", 0.9) * (1 - gap)
    save("pedra", k * 0.5 + noise(30, 6) * 0.05 - gap * 0.35, gap * 0.9, 0.75, bump("Tiles093") * 0.9)


def atermica():
    idx, gap, h = tiles(T, T, 1.8, 6)
    save("atermica", cut(photo("Travertine009", 0.5), idx) * 0.5 + cut(photo("Concrete047A", 1), idx) * 0.2 + (rnd(idx) - 0.5) * 0.08 - gap * 0.3,
         gap, 0.8, relief(h * 3))


def carpete():
    k = photo("Carpet012", 1)
    save("carpete", k * 0.22 + noise(22, 8) * 0.03, 0, 1, bump("Carpet012") * 0.4)


def piscina():
    idx, gap, h = tiles(T / 4, T / 4, 1.6, 3)
    wx, wy = noise(34, 31) * 15, noise(34, 32) * 15
    _, d, *_ = cells(9, 13)
    i, j = (Y + wy).astype(int) % N, (X + wx).astype(int) % N
    light = np.exp(-blur(d, 2)[i, j] / 7)  # reflexos do sol no fundo
    save("piscina", (rnd(idx) - 0.5) * 0.09 + noise(40, 9) * 0.03 + light * 0.1, np.maximum(gap * 0.35, light * 0.75), 0.6, None)


# ---------- paredes ----------

def w_plain():
    save("w_plain", photo("Plaster001", 1) * 0.35 + noise(40, 12) * 0.006, 0, 0.9, bump("Plaster001") * 0.45)


def w_cimento():
    save("w_cimento", photo("Concrete034", 0.4) * 0.9 + photo("Concrete036", 0.9) * 0.22, 0, 0.55, bump("Concrete034") * 0.6)


def w_tijolo():
    c = img("Bricks101", "Color", False)
    gap = 1 - smooth(blur(c[..., 0] - c[..., 2], 0.8), 0.13, 0.24)
    gap *= 1 - smooth(img("Bricks101", "Displacement"), 0.5, 0.8) * 0.6
    k = photo("Bricks101", 0.5)
    save("w_tijolo", np.clip(k, -0.75, 0.6) * (0.6 - gap * 0.35), gap, 0.9, bump("Bricks101") * 0.9)


def w_metro():
    glazed("w_metro", T / 2, T / 4, 2, 0.06, 0.5, bevel=12, height=6)


def w_azulejo():
    glazed("w_azulejo", T / 2, T / 2, 2, 0.06)


def w_pedra():
    """Canjiquinha: filetes de pedra empilhados, de alturas, comprimentos e saliências diferentes."""
    g = np.random.default_rng(5)
    hs = g.uniform(22, 46, 30)
    edges = np.concatenate([[0], np.cumsum(hs / hs.sum() * N)])
    idx, d = np.zeros((N, N), int), np.zeros((N, N), np.float32)
    n = 0
    for r in range(len(hs)):
        y0, y1 = edges[r], edges[r + 1]
        ls = g.uniform(90, 260, 6)
        xs = np.concatenate([[0], np.cumsum(ls / ls.sum() * N)])
        off = g.uniform(0, N)
        row = (Y[:, 0] >= y0) & (Y[:, 0] < y1)
        x = (X[row] + off) % N
        c = np.clip(np.searchsorted(xs, x, "right") - 1, 0, 5)
        idx[row] = n + c
        d[row] = np.minimum(np.minimum(x - xs[c], xs[c + 1] - x), np.minimum(Y[row] - y0, y1 - Y[row]))
        n += 6
    gap, h = 1 - smooth(d, 0.8, 3), smooth(d, 0, 6)
    k = cut(photo("Rock023", 1), idx) * 0.45 + (rnd(idx) - 0.5) * 0.36
    save("w_pedra", k - gap * 0.35, gap, 0.9, relief(h * (4 + rnd(idx, 3) * 7)) + cut(bump("Rock023"), idx) * 0.6)


def w_ripado():
    w = N / 20
    idx = np.floor(X / w).astype(int)
    x = X % w
    d = np.minimum(x, w - x)
    gap, h = 1 - smooth(d, 4.5, 6.5), smooth(d, 4, 12)
    k, n = cut(photo("Wood058", 0.9), idx, 5), cut(bump("Wood058"), idx, 5)
    save("w_ripado", k * 0.7 + (rnd(idx) - 0.5) * 0.16 - gap * 0.45, np.maximum(gap, np.clip(-k, 0, 1) * 0.35), 0.6,
         n * 0.4 + relief(h * 7))


def paper(name, g):
    """Papel de parede: o desenho com uma trama fina."""
    save(name, photo("Fabric061", 1) * 0.1, g, 0.9, bump("Fabric061") * 0.12)


def w_listras():
    x = X % (T / 2)
    g = smooth(x, T / 4 - 1, T / 4 + 1) * (1 - smooth(x, T / 2 - 1, T / 2))
    pin = 1 - smooth(np.abs(np.abs(x - T / 8) - T / 14), 1, 2.4)
    paper("w_listras", np.maximum(g, pin * 0.7))


def w_poa():
    s = N / 12
    r = np.floor(Y / s)
    x = (X + (r % 2) * s / 2) % s - s / 2
    paper("w_poa", 1 - smooth(np.hypot(x, Y % s - s / 2), s * 0.17 - 1, s * 0.17 + 1))


# ---------- telhas (y desce a água) ----------

def roof(name, mat, k, b):
    h = img(mat, "Displacement")
    low = 1 - smooth(h, np.percentile(h, 3), np.percentile(h, 45))
    save(name, photo(mat, 0.8, 1.2) * k - low * 0.16, low * 0.55, 0.85, bump(mat) * b)


def t_colonial():
    roof("t_colonial", "RoofingTiles014A", 0.8, 0.9)


def t_plana():
    roof("t_plana", "RoofingTiles012A", 0.8, 0.9)


def t_metal():
    x = (X % (T / 2)) - T / 4
    rib = 1 - smooth(np.abs(x), 5, 9)
    foot = smooth(np.abs(x), 7, 10) * (1 - smooth(np.abs(x), 12, 22))
    save("t_metal", photo("Concrete034", 0.8) * 0.2 + rib * 0.12, foot * 0.35, 0.3, relief(rib * 7))


def t_palha():
    k = photo("ThatchedRoof001A", 1)
    jag = blur(np.random.default_rng(4).standard_normal((1, N)).repeat(N, 0), 2)
    y = (Y + jag / jag.std() * 9) % T
    step = smooth(y, T * 0.8, T * 0.985) * (1 - smooth(y, T * 0.985, T))
    save("t_palha", k * 0.7 + (1 - y / T) * 0.16, step * 0.75, 1, bump("ThatchedRoof001A") * 0.9 + relief(-y / T * 10) * (y[..., None] < T * 0.97))


def t_lisa():
    save("t_lisa", photo("Concrete034", 0.8) * 0.4, 0, 0.9, bump("Concrete034") * 0.4)


ALL = [grama, terra, areia, cimento, brita, madeira, taco, porcelanato, marmore, azulejo, ladrilho, pastilha, ceramica, carpete,
       calcada, portuguesa, deck, pedra, cascalho, piscina, atermica, w_plain, w_cimento, w_tijolo, w_metro, w_azulejo, w_pedra,
       w_ripado, w_listras, w_poa, t_colonial, t_plana, t_metal, t_palha, t_lisa]

if __name__ == "__main__":
    for f in ALL:
        if len(sys.argv) < 3 or f.__name__ in sys.argv[2:]:
            f()
            print(f.__name__)
