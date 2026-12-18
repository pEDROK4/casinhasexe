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


def blur(a, s, sy=None):
    """Desfoque que dá a volta nas bordas (mantém a repetição sem emenda). sy = desfoque na vertical, se for outro."""
    f = np.fft.fftfreq(N)
    sy = s if sy is None else sy
    g = np.exp(-2 * np.pi ** 2 * ((sy * f[:, None]) ** 2 + (s * f[None, :]) ** 2))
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
    k = np.broadcast_to(np.asarray(k, np.float32), (N, N))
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
# Estilo: formas limpas, cor quase lisa e manchas macias. Da foto fica só o movimento
# geral (veio, mancha), sem o granulado.

def calm(a, s, sy=None, size=1.0):
    """Só as formas grandes da foto, entre -size e size (mais ou menos)."""
    a = blur(a, s, sy)
    return np.tanh((a - a.mean()) / (a.std() * 1.6)) * size


def blades(n, seed, w, h):
    """Folhinhas em pé (gotas finas) espalhadas: 0 a 1."""
    g = np.random.default_rng(seed)
    out = np.zeros((N, N), np.float32)
    r = int(h) + 2
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1].astype(np.float32)
    for x, y, lean, size in zip(g.uniform(0, N, n), g.uniform(0, N, n), g.uniform(-0.5, 0.5, n), g.uniform(0.7, 1.1, n)):
        t = (yy / (h * size) + 1) / 2  # 0 na ponta de cima, 1 no pé
        d = np.abs(xx + lean * yy) - w * size * np.clip(t, 0, 1) * (1 - np.clip(t, 0, 1) ** 4)
        a = (1 - smooth(d, -0.7, 0.7)) * ((t > 0) & (t < 1))
        iy, ix = (yy.astype(int) + int(y)) % N, (xx.astype(int) + int(x)) % N
        out[iy, ix] = np.maximum(out[iy, ix], a)
    return out


def grama():
    light, dark = blades(900, 1, 3.4, 10), blades(700, 2, 3.4, 10)
    save("grama", noise(34, 1) * 0.04 + noise(12, 6) * 0.015 + light * 0.13 - dark * (1 - light) * 0.1, 0, 1, None)


def terra():
    idx, d, *_ = cells(26, 31, 0.42)
    clod = smooth(blur(d, 3), 5, 13) * (rnd(idx, 2) > 0.72)  # um torrão aqui, outro ali
    save("terra", noise(34, 2) * 0.05 + noise(10, 7) * 0.018 + blur(clod, 1.5) * 0.13, 0, 1, relief(blur(clod, 2.5) * 5))


def areia():
    wave = np.sin((Y / N * 2 * np.pi * 14) + noise(60, 3) * 1.6)  # ondinhas do vento
    soft = smooth(noise(50, 5), -0.8, 1)
    save("areia", wave * soft * 0.025 + noise(40, 4) * 0.02, 0, 1, relief(wave * soft * 1.1))


def cimento():
    save("cimento", calm(photo("Concrete034", 0.8), 9) * 0.05 + noise(44, 4) * 0.02, 0, 0.8, None)


def pebbles(name, n, seed, tone):
    """Pedrinhas arredondadas, cada uma de um tom."""
    idx, d, *_ = cells(n, seed, 0.4)
    r = N / n
    d = blur(d, r * 0.1)
    gap, dome = 1 - smooth(d, r * 0.07, r * 0.16), np.sqrt(np.clip(d / (r * 0.42), 0, 1))
    dome = blur(dome, r * 0.06)
    save(name, (rnd(idx) - 0.5) * tone - gap * 0.2 + (dome - 0.7) * 0.22, gap * 0.8, 0.85, relief(dome * r * 0.13))


def brita():
    pebbles("brita", 40, 21, 0.26)


def cascalho():
    pebbles("cascalho", 26, 22, 0.24)


def wood(mat, idx, flip=False):
    """Veio largo e macio, ao longo da tábua."""
    k = calm(photo(mat, 0.9), 26, 2.6)
    return cut(k.T if flip else k, idx, 5)


def madeira():
    idx, gap, h = tiles(T * 2, T / 4, 1.1, 6, jitter=True)
    k = wood("Wood049", idx)
    save("madeira", k * 0.05 + (rnd(idx) - 0.5) * 0.2, np.maximum(gap * 0.9, smooth(-k, 0.3, 0.9) * 0.2), 0.5 + gap * 0.4,
         relief(h * 2.2))


def deck():
    idx, gap, h = tiles(T * 4, N / 12, 4, 10, jitter=True)
    k = wood("Wood048", idx)
    save("deck", k * 0.06 + (rnd(idx) - 0.5) * 0.18 - gap * 0.5, np.maximum(gap, smooth(-k, 0.3, 0.9) * 0.22), 0.75, relief(h * 5))


def taco():
    horiz = (np.floor(X / T) + np.floor(Y / T)) % 2 == 0
    a, b = (grid(T, T / 4), grid(T / 4, T))
    idx = np.where(horiz, a[0], b[0] + 64)
    d = np.where(horiz, a[1], b[1])
    gap, h = 1 - smooth(d, 0.3, 1.9), smooth(d, 0, 6)
    k = np.where(horiz, wood("Wood049", idx), wood("Wood049", idx, True))
    save("taco", k * 0.05 + (rnd(idx) - 0.5) * 0.24, np.maximum(gap * 0.9, smooth(-k, 0.3, 0.9) * 0.2), 0.45 + gap * 0.4, relief(h * 2.2))


def porcelanato():
    idx, gap, h = tiles(T * 2, T * 2, 1.6, 6)
    save("porcelanato", calm(photo("Concrete034", 0.5), 14) * 0.015 + (rnd(idx) - 0.5) * 0.05 - gap * 0.2, gap, 0.22 + gap * 0.6, relief(h * 2))


def marmore():
    idx, gap, h = tiles(T * 2, T * 2, 1.4, 5)

    def vein(a, b, w):  # risco onde o ruído cruza o zero, ora grosso, ora sumindo
        f = noise(a, b) + noise(16, b + 1) * 0.12
        g = np.hypot(np.roll(f, -1, 0) - f, np.roll(f, -1, 1) - f)
        return 1 - smooth(np.abs(f) / (blur(g, 6) + 1e-4), 0, w * smooth(noise(50, b + 2), -0.9, 1.6) + 0.5)

    v = np.maximum(vein(60, 41, 11), vein(34, 51, 4) * 0.5)
    save("marmore", cut(noise(40, 43), idx) * 0.02 - gap * 0.2, np.maximum(cut(v, idx) * 0.6, gap * 0.8), 0.16 + gap * 0.5, relief(h * 2))


def glazed(name, w, h_, gap, tone, shift=0.0, bevel=7, height=5.0):
    """Azulejo esmaltado: borda arredondada e brilho."""
    idx, g, h = tiles(w, h_, gap, bevel, shift)
    tilt = np.stack([rnd(idx, 8) - 0.5, rnd(idx, 9) - 0.5], -1) * 0.05
    k = (rnd(idx) - 0.5) * tone - (1 - h) * 0.1
    save(name, k * (1 - g), g, 0.12 + g * 0.75, relief(h * height) + tilt * (1 - g)[..., None])


def azulejo():
    glazed("azulejo", T / 2, T / 2, 2.6, 0.07, bevel=10)


def pastilha():
    glazed("pastilha", T / 8, T / 8, 2, 0.26, bevel=5, height=3)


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
    save("ladrilho", (rnd(idx) - 0.5) * 0.05 - gap * 0.3, g * 0.92, 0.5, relief(h * 1.5))


def ceramica():
    idx, gap, h = tiles(T, T, 4, 14)
    save("ceramica", cut(calm(photo("Clay002", 0), 16), idx) * 0.03 + (rnd(idx) - 0.5) * 0.2 - (1 - h) * (1 - gap) * 0.08, gap,
         0.6 + gap * 0.3, relief(h * 6))


def calcada():
    idx, gap, h = tiles(T, T, 2.8, 11)
    save("calcada", cut(calm(photo("Concrete047A", 0.8), 10), idx) * 0.04 + (rnd(idx) - 0.5) * 0.09 - gap * 0.2, gap, 0.95, relief(h * 5))


def portuguesa():
    idx, d, cx, cy = cells(32, 11)
    d = blur(d, 1)
    gap, h = 1 - smooth(d, 0.8, 2.8), smooth(d, 0.5, 9)
    wave = ((cy + np.sin(cx / N * 2 * np.pi * 2) * T * 0.22) % T) >= T / 2  # a cor é da pedra inteira
    save("portuguesa", (rnd(idx) - 0.5) * 0.12 - gap * 0.25, np.where(gap > 0.5, wave * 0.6 + 0.25, wave * 1.0), 0.7, relief(h * 4))


def pedra():
    idx, d, *_ = cells(9, 5, 0.34)
    wob = blur(d, 5)  # cantos arredondados
    gap, h = 1 - smooth(wob, 4, 7), smooth(wob, 3, 24)
    k = cut(calm(photo("Tiles093", 0.9), 14), idx) * 0.04
    save("pedra", k + (rnd(idx) - 0.5) * 0.2 - gap * 0.25, gap * 0.9, 0.8, relief(h * 8))


def atermica():
    idx, gap, h = tiles(T, T, 2, 9)
    save("atermica", cut(calm(photo("Travertine009", 0.5), 24, 7), idx) * 0.04 + (rnd(idx) - 0.5) * 0.07 - gap * 0.2, gap, 0.8, relief(h * 4))


def carpete():
    tuft = calm(photo("Carpet012", 1), 3)
    save("carpete", tuft * 0.04 + noise(30, 8) * 0.02, 0, 1, relief(tuft * 0.45))


def piscina():
    idx, gap, h = tiles(T / 4, T / 4, 1.6, 3)
    wx, wy = noise(34, 31) * 15, noise(34, 32) * 15
    _, d, *_ = cells(9, 13)
    i, j = (Y + wy).astype(int) % N, (X + wx).astype(int) % N
    light = np.exp(-blur(d, 2)[i, j] / 7)  # reflexos do sol no fundo
    save("piscina", (rnd(idx) - 0.5) * 0.09 + noise(40, 9) * 0.03 + light * 0.1, np.maximum(gap * 0.35, light * 0.75), 0.6, None)


# ---------- paredes ----------

def w_plain():
    save("w_plain", 0, 0, 0.9, None)  # qualquer mancha fraquinha vira degrau visível na parede


def w_cimento():
    save("w_cimento", calm(photo("Concrete034", 0.4), 12) * 0.06 + noise(46, 14) * 0.03, 0, 0.6, None)


def w_tijolo():
    """Tijolinhos gordinhos, de cantos redondos."""
    idx, d = grid(T / 2, N / 20, 0.5)
    d = blur(d, 2.5)
    gap, h = 1 - smooth(d, 2.6, 4.6), smooth(d, 1, 18)
    k = (rnd(idx) - 0.5) * 0.16 - (rnd(idx, 2) > 0.86) * 0.1  # um ou outro mais escuro
    save("w_tijolo", k + noise(16, 15) * 0.012 - (1 - h) * (1 - gap) * 0.08, gap * 0.9, 0.9, relief(blur(h, 2) * 2.4))


def w_metro():
    glazed("w_metro", T / 2, T / 4, 2.4, 0.07, 0.5, bevel=14, height=1.8)


def w_azulejo():
    glazed("w_azulejo", T / 2, T / 2, 2.4, 0.07, bevel=12, height=1.6)


def w_pedra():
    """Canjiquinha: filetes de pedra empilhados, de alturas, comprimentos e saliências diferentes."""
    g = np.random.default_rng(5)
    hs = g.uniform(38, 66, 20)
    edges = np.concatenate([[0], np.cumsum(hs / hs.sum() * N)])
    idx, d = np.zeros((N, N), int), np.zeros((N, N), np.float32)
    n = 0
    for r in range(len(hs)):
        y0, y1 = edges[r], edges[r + 1]
        ls = g.uniform(110, 240, 6)
        xs = np.concatenate([[0], np.cumsum(ls / ls.sum() * N)])
        off = g.uniform(0, N)
        row = (Y[:, 0] >= y0) & (Y[:, 0] < y1)
        x = (X[row] + off) % N
        c = np.clip(np.searchsorted(xs, x, "right") - 1, 0, 5)
        idx[row] = n + c
        d[row] = np.minimum(np.minimum(x - xs[c], xs[c + 1] - x), np.minimum(Y[row] - y0, y1 - Y[row]))
        n += 6
    d = blur(d, 3)  # cantos arredondados
    gap, h = 1 - smooth(d, 2.4, 4.6), smooth(d, 1, 20)
    save("w_pedra", (rnd(idx) - 0.5) * 0.22 + noise(18, 16) * 0.012 - gap * 0.2, gap * 0.9, 0.85, relief(blur(h * (2 + rnd(idx, 3) * 2), 2)))


def w_ripado():
    w = N / 20
    idx = np.floor(X / w).astype(int)
    x = X % w
    d = np.minimum(x, w - x)
    gap, h = 1 - smooth(d, 4.5, 6.5), smooth(d, 4, 15)
    k = wood("Wood049", idx, True)
    save("w_ripado", k * 0.04 + (rnd(idx) - 0.5) * 0.14 - gap * 0.4, np.maximum(gap, smooth(-k, 0.3, 0.9) * 0.18), 0.65, relief(h * 7))


def w_toras():
    """Parede de toras (cabana do campo): toras roliças deitadas, com veio comprido, nós, uma emenda
    aqui e ali e a massa clara entre elas (a cor do desenho). Toda feita de ruído, sem foto."""
    rows_n = 14
    h = N / rows_n
    r = np.floor(Y / h).astype(int) % rows_n
    t = (Y % h) / h
    u = np.clip((t - 0.5) / 0.44, -1, 1)
    round_ = np.sqrt(1 - u * u)
    gap = 1 - smooth(np.abs(t - 0.5), 0.435, 0.475)                     # 1 no meio da tora, 0 na massa
    chink = 1 - gap
    grain = blur(np.random.default_rng(31).standard_normal((N, N)), 26, 0.9)
    grain = (grain - grain.mean()) / grain.std()
    rings = np.sin((X / 9.0 + grain * 1.6 + r * 7.3)) * 0.5                     # veio ondulado
    k = -0.42 * (1 - round_) - 0.14 * u + grain * 0.035 + rings * 0.025 + (rnd(r) - 0.5) * 0.16
    g = np.random.default_rng(8)
    for _ in range(26):                                                          # nós
        cx, cy = g.uniform(0, N), (g.integers(rows_n) + g.uniform(0.3, 0.7)) * h
        rr = g.uniform(5, 10)
        dx = (X - cx + N / 2) % N - N / 2
        dy = (Y - cy + N / 2) % N - N / 2
        k -= 0.3 * np.exp(-(dx * dx / (rr * 2.2) ** 2 + dy * dy / rr ** 2))
    seam_x = (rnd(r, 9) * N)
    has = rnd(r, 10) > 0.45
    dseam = np.abs((X - seam_x + N / 2) % N - N / 2)
    seam = has * (1 - smooth(dseam, 0.8, 2.4)) * gap
    k -= seam * 0.35
    save("w_toras", k * gap + chink * (noise(6, 33) * 0.06), chink * 0.95, 0.85, relief(round_ * 16 * gap - seam * 2))


def w_listras():
    x = X % (T / 2)
    g = smooth(x, T / 4 - 1, T / 4 + 1) * (1 - smooth(x, T / 2 - 1, T / 2))
    pin = 1 - smooth(np.abs(np.abs(x - T / 8) - T / 14), 1, 2.4)
    save("w_listras", 0, np.maximum(g, pin * 0.7), 0.9)


def w_poa():
    s = N / 12
    r = np.floor(Y / s)
    x = (X + (r % 2) * s / 2) % s - s / 2
    save("w_poa", 0, 1 - smooth(np.hypot(x, Y % s - s / 2), s * 0.17 - 1, s * 0.17 + 1), 0.9)


# ---------- telhas (y desce a água) ----------

def rows(h, lip):
    """Fileiras de telha, uma por cima da outra: (fileira, 0 no alto a 1 na ponta de baixo). lip = quanto a ponta sobe (px)."""
    y = Y + lip
    return np.floor(y / h).astype(int) % round(N / h), y % h / h


def t_colonial():
    w, h = N / 16, T / 2
    u = np.abs(X % w / w - 0.5) * 2  # 0 no meio da telha, 1 na canaleta
    r, v = rows(h, u ** 2 * w * 0.22)
    idx = r * 16 + np.floor(X / w).astype(int)
    arch = np.sqrt(np.clip(1 - (u * 0.97) ** 2, 0, 1))
    under = 1 - smooth(v, 0.0, 0.16)  # sombra da telha de cima
    groove = smooth(u, 0.74, 1)
    save("t_colonial", (rnd(idx) - 0.5) * 0.18 + (arch - 0.7) * 0.2 + smooth(v, 0.84, 0.95) * 0.07,
         np.maximum(under * 0.6, groove * 0.65), 0.85, relief(blur(arch * 17 + v * 5, 1.2)))


def t_plana():
    """Escamas: telhas chatas de ponta redonda, uma fileira desencontrada da outra."""
    w, h = T / 4, T / 4
    layers = []
    for s in (0, 1):
        x = (X + s * w / 2) % N
        u = np.abs(x % w / w - 0.5) * 2
        low = Y + s * h + (1 - np.sqrt(1 - 0.9 * u ** 2)) * h * 0.7  # a ponta sobe nos cantos
        layers.append((low % (2 * h) / h, np.floor(low / (2 * h)).astype(int) % 8 * 32 + s * 16 + np.floor(x / w).astype(int)))
    (a, ia), (b, ib) = layers
    y, idx = np.maximum(a, b), np.where(a > b, ia, ib)  # aparece a que está mais perto da ponta: ela cobre a de baixo
    under = 1 - smooth(np.minimum(a, b), 0.0, 0.22)  # sombra logo abaixo da ponta
    save("t_plana", (rnd(idx) - 0.5) * 0.3 + smooth(y, 1.84, 1.95) * 0.06, under * 0.6, 0.85, relief(blur(y * 5, 1.2)))


def t_metal():
    x = (X % (T / 2)) - T / 4
    rib = 1 - smooth(np.abs(x), 4, 12)
    foot = smooth(np.abs(x), 8, 12) * (1 - smooth(np.abs(x), 12, 24))
    save("t_metal", noise(50, 17) * 0.012 + rib * 0.1, foot * 0.3, 0.4, relief(rib * 8))


def t_palha():
    """Camadas de palha: fios largos e macios, com a ponta de baixo recortada em tufos."""
    k = calm(photo("ThatchedRoof001A", 1), 3.2, 16)
    tuft = np.abs(np.sin(X / N * np.pi * 24 + noise(60, 18)[:1] * 0.8))
    r, v = rows(T / 2, (1 - tuft) * 16)
    under = 1 - smooth(v, 0.0, 0.2)
    save("t_palha", k * 0.07 + (v - 0.5) * 0.12, np.maximum(under * 0.7, smooth(-k, 0.2, 0.9) * 0.18), 1,
         relief(blur(k * 1.2 + v * 7 + tuft * v * 4, 1.5)))


def t_lisa():
    save("t_lisa", noise(44, 19) * 0.02, 0, 0.9, None)


ALL = [grama, terra, areia, cimento, brita, madeira, taco, porcelanato, marmore, azulejo, ladrilho, pastilha, ceramica, carpete,
       calcada, portuguesa, deck, pedra, cascalho, piscina, atermica, w_plain, w_cimento, w_tijolo, w_metro, w_azulejo, w_pedra,
       w_ripado, w_toras, w_listras, w_poa, t_colonial, t_plana, t_metal, t_palha, t_lisa]

if __name__ == "__main__":
    for f in ALL:
        if len(sys.argv) < 3 or f.__name__ in sys.argv[2:]:
            f()
            print(f.__name__)
