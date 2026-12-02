#!/usr/bin/env python3
"""Build the tiling PBR texture set used by the office materials.

Pure standard library (no numpy/Pillow) so it runs anywhere. Every texture is
seamless and neutral: albedo maps are greyscale multipliers that the material
tints with its own colour, so one carpet map serves all four floors.

    python3 tools/overhaul/build_textures.py

Writes models/overhaul/textures/<name>.png and <name>_n.png (OpenGL-style
normal map). Materials sample these in world space (triplanar), so one texture
covers exactly one metre unless the material scales it.
"""
import hashlib
import math
import pathlib
import random
import struct
import zlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / 'models' / 'overhaul' / 'textures'
SIZE = 256
MASK = 0xFFFFFFFF


def lattice(period, seed):
    """Tileable value-noise grid of `period` cells across the texture."""
    rng = random.Random(seed)
    cells = [[rng.random() for _ in range(period)] for _ in range(period)]
    return cells, period


def smooth(t):
    return t * t * (3.0 - 2.0 * t)


def layer(cells, period, x, y):
    """Sample one noise layer at pixel (x, y) with bilinear interpolation."""
    fx = x * period / SIZE
    fy = y * period / SIZE
    ix, iy = int(fx), int(fy)
    tx, ty = smooth(fx - ix), smooth(fy - iy)
    x0, x1 = ix % period, (ix + 1) % period
    y0, y1 = iy % period, (iy + 1) % period
    top = cells[y0][x0] * (1 - tx) + cells[y0][x1] * tx
    bottom = cells[y1][x0] * (1 - tx) + cells[y1][x1] * tx
    return top * (1 - ty) + bottom * ty


def fbm(seed, octaves=4, base=4, gain=0.5):
    """Return a sampler: fbm(seed)(x, y, stretch_x=1, stretch_y=1) in 0..1.

    stretch > 1 squeezes the pattern along that axis (streaks / grain).
    """
    stack = []
    amp, total = 1.0, 0.0
    for octave in range(octaves):
        period = base * 2 ** octave
        if period > SIZE:
            break
        stack.append((lattice(period, seed + octave * 977)[0], period, amp))
        total += amp
        amp *= gain

    def sample(x, y, stretch_x=1.0, stretch_y=1.0):
        value = 0.0
        for cells, period, weight in stack:
            value += weight * layer(cells, period, (x * stretch_x) % SIZE, (y * stretch_y) % SIZE)
        return value / total
    return sample


def normal_map(height, strength):
    """Finite-difference tangent-space normal map (green = up)."""
    out = bytearray()
    for y in range(SIZE):
        for x in range(SIZE):
            # Rows run top to bottom while tangent V runs upward, hence +gy.
            gx = (height[y][(x + 1) % SIZE] - height[y][(x - 1) % SIZE]) * 0.5
            gy = (height[(y + 1) % SIZE][x] - height[(y - 1) % SIZE][x]) * 0.5
            nx, ny, nz = -gx * strength, gy * strength, 1.0
            length = math.sqrt(nx * nx + ny * ny + nz * nz)
            out += bytes((int((nx / length * 0.5 + 0.5) * 255),
                          int((ny / length * 0.5 + 0.5) * 255),
                          int((nz / length * 0.5 + 0.5) * 255)))
    return out


def write_png(path, pixels):
    raw = b''.join(b'\x00' + pixels[row * SIZE * 3:(row + 1) * SIZE * 3] for row in range(SIZE))

    def chunk(kind, body):
        return (struct.pack('>I', len(body)) + kind + body
                + struct.pack('>I', zlib.crc32(kind + body) & MASK))

    header = struct.pack('>IIBBBBB', SIZE, SIZE, 8, 2, 0, 0, 0)
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', header)
                     + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


def clamp01(value):
    return max(0.0, min(1.0, value))


def bake(name, shade, strength, tint=(1.0, 1.0, 1.0)):
    """shade(x, y) -> (albedo 0..1, height 0..1)."""
    rng = random.Random(hashlib.md5(name.encode()).digest()[0])
    dither = [rng.random() for _ in range(SIZE * SIZE)]
    albedo, height = bytearray(), [[0.0] * SIZE for _ in range(SIZE)]
    for y in range(SIZE):
        for x in range(SIZE):
            light, relief = shade(x, y)
            light = clamp01(light + (dither[y * SIZE + x] - 0.5) / 255.0)
            albedo += bytes((int(light * tint[0] * 255), int(light * tint[1] * 255), int(light * tint[2] * 255)))
            height[y][x] = relief
    write_png(OUT / (name + '.png'), albedo)
    write_png(OUT / (name + '_n.png'), normal_map(height, strength))
    print('built', name, flush=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    fibre, mottle = fbm(11, 2, 32), fbm(12, 4, 4)

    def carpet(x, y):
        f = fibre(x, y) * 0.7 + mottle(x, y) * 0.3
        return 0.74 + 0.26 * f, f
    bake('carpet', carpet, 2.2)

    marble, grit = fbm(21, 5, 5), fbm(22, 2, 64)
    GROUT = 7  # pixels of grout on every tile edge

    def tile(x, y):
        edge = min(x, y, SIZE - 1 - x, SIZE - 1 - y)
        if edge < GROUT:
            g = grit(x, y)
            return 0.5 + 0.1 * g, 0.1 + 0.05 * g
        bevel = clamp01((edge - GROUT) / 10.0)
        m = marble(x, y)
        return 0.84 + 0.14 * m, 0.55 + 0.35 * bevel + 0.1 * m
    bake('tile', tile, 3.0)

    grain, wander = fbm(31, 4, 4), fbm(32, 3, 4)

    def wood(x, y):
        # Tight, gently wandering rings: veneer, not zebra.
        rings = math.sin((y / SIZE * 11.0 + wander(x, y) * 0.22) * math.tau) * 0.5 + 0.5
        g = (rings ** 2.2) * 0.55 + grain(x, y, 0.25, 6.0) * 0.45
        return 0.76 + 0.24 * g, g
    bake('wood', wood, 1.6)

    weave, fuzz = fbm(41, 1, 64), fbm(42, 3, 16)

    def fabric(x, y):
        w = abs(math.sin(x * math.pi / 4.0) * math.sin(y * math.pi / 4.0))
        f = w * 0.55 + fuzz(x, y) * 0.45
        return 0.74 + 0.26 * f, f
    bake('fabric', fabric, 1.8)

    plaster = fbm(51, 5, 4)
    bake('plaster', lambda x, y: (0.88 + 0.12 * plaster(x, y), plaster(x, y)), 0.9)

    brush = fbm(61, 4, 4)

    def metal(x, y):
        b = brush(x, y, 0.2, 10.0)
        return 0.82 + 0.18 * b, b
    bake('metal', metal, 0.6)

    bubble = fbm(71, 4, 4)
    bake('cheese', lambda x, y: (0.86 + 0.14 * bubble(x, y), 1.0 - bubble(x, y) ** 2), 3.5)

    speckle = fbm(81, 3, 32)
    bake('cork', lambda x, y: (0.58 + 0.42 * speckle(x, y), speckle(x, y)), 2.4)

    aggregate, stain = fbm(91, 2, 64), fbm(92, 4, 4)

    def concrete(x, y):
        c = aggregate(x, y) * 0.45 + stain(x, y) * 0.55
        return 0.74 + 0.26 * c, c
    bake('concrete', concrete, 1.4)


if __name__ == '__main__':
    main()
