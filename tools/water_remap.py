#!/usr/bin/env python3
"""
Water remap for the background images (levels with water: 04, 07, 08).

The Copper reflection effect rewrites palette entries on the water lines. A palette entry changes every pixel that uses it on
that line, and the water shares its colors with the land next to it. This tool gives the water its own palette indices, so
that the Copper changes only the water:

  1. A water mask per level: polygons (image coordinates, x 0-319, y 0-255) AND a color rule, so that trees, rocks, or the
     sand inside the polygon stay as they are.
  2. All masked pixels are moved onto new palette indices appended after the image colors (#first_water_index ..). Water
     colors are merged until there are at most --max-colors of them (nearest 9-bit RGB, weighted by pixel count). With
     enough colors, the image looks the same as before.
  3. Writes bg_0.nxi .. bg_9.nxi and bg.nxp into the output directory, plus preview PNGs:
     - water_LL_mask.png:  original image, water pixels tinted red,
     - water_LL_after.png: remapped image (should look like the original),
     - water_LL_cycle.png: remapped image with the water colors brightened, to see exactly what the Copper will change.
  4. Writes the data for the Copper code (#cr): src/crd_copper_reflection_data.asm with --in-place, otherwise into the
     output directory. Per level: the water rows, the first water index, and for each water color its darker and brighter
     neighbour. The water colors are sorted dark to bright, and a level can split them into ramps by hue (#hue_split), so
     that a brighter shade of cyan stays cyan and does not become lavender.

The image format: 320x256 Layer 2, 10 files of 8KB, column major (byte at x*256 + y). The palette: 2 bytes per color,
E = RRRGGGBB, D = xxxxxxxB. Indices 215+ belong to the stars (#btd.PAL_BG_BYTES_D430), so the image may use 0-214.

Usage:
  python3 tools/water_remap.py                         # All levels, output into bin/water (assets stay untouched).
  python3 tools/water_remap.py --in-place              # Overwrite the files in assets/LL and write the asm data into src.

--in-place needs the original images: it refuses to remap a palette twice. To run it again, restore assets/04, 07, 08 from git.
"""

import argparse
import colorsys
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

from PIL import Image, ImageDraw

WIDTH = 320
HEIGHT = 256
FILES = 10
FILE_BYTES = 8192
MAX_IMAGE_COLORS = 215                                  # Indices 215-255 are the stars.

RGB = tuple[int, int, int]                              # 3-bit channels, 0-7.


@dataclass
class Level:
    colors: int                                         # Image colors in the original bg.nxp, guards against remapping twice.
    polygons: list[list[tuple[int, int]]]
    is_water: Callable[[RGB], bool]                     # Color rule, applied only inside the polygons.
    exclude: list[list[tuple[int, int]]] = field(default_factory=list)
    hue_split: float | None = None                      # Hue in degrees: below and above it are separate ramps.


def _lum(c: RGB) -> int:
    return c[0] * 2 + c[1] * 5 + c[2]


# Water areas, see the water_LL_mask.png previews.
LEVELS: dict[str, Level] = {
    # River and the pool on the left: cyan, teal, and blue. Purple rocks have red >= blue, the sand is orange.
    "04": Level(
        colors=111,
        polygons=[[(100, 166), (240, 166), (250, 196), (225, 212), (205, 255), (60, 255), (28, 228), (30, 202), (95, 186)]],
        is_water=lambda c: c[2] > c[0] and c[1] >= c[0],
        hue_split=205,                                  # Cyan/teal (170-200) and blue/lavender (210-240).
    ),
    # Lake: blue to white, green over red. The trees in front of it share some colors, so they are cut out.
    "07": Level(
        colors=76,
        polygons=[[(55, 166), (205, 166), (196, 204), (180, 236), (50, 236)]],
        is_water=lambda c: _lum(c) >= 13 and (c[1] > c[0] or _lum(c) >= 45) and c[2] >= c[0],
        exclude=[
            [(172, 166), (198, 236), (145, 236)],                    # Big fir on the right.
            [(135, 190), (152, 236), (118, 236)],                    # Small firs.
            [(38, 186), (56, 186), (60, 236), (38, 236)],            # Firs on the left.
            [(178, 200), (206, 200), (206, 236), (178, 236)],        # Rocks under the lighthouse.
        ],
    ),
    # Sea between the horizon and the shore. Teal: green and blue over red, not too dark. The island and the rocks are
    # grey (1,1,1), (1,1,2), or very dark teal (0,1,1), so the color rule drops them; the island is cut out to be sure.
    "08": Level(
        colors=53,
        polygons=[[(0, 93), (319, 93), (319, 145), (250, 145), (230, 135), (100, 135), (50, 140), (0, 142)]],
        is_water=lambda c: c[1] > c[0] and c[2] > c[0] and _lum(c) >= 12,
        exclude=[
            [(142, 84), (176, 84), (190, 100), (204, 118), (212, 146), (104, 146), (114, 120), (130, 98)],  # Island.
        ],
    ),
}


def load_image(directory: Path) -> bytearray:
    return bytearray(b"".join((directory / f"bg_{i}.nxi").read_bytes() for i in range(FILES)))


def load_palette(directory: Path) -> list[tuple[int, int]]:
    data = (directory / "bg.nxp").read_bytes()
    return [(data[i], data[i + 1]) for i in range(0, len(data), 2)]


def to_rgb(entry: tuple[int, int]) -> RGB:
    e, d = entry
    return ((e >> 5) & 7, (e >> 2) & 7, ((e & 3) << 1) | (d & 1))


def from_rgb(c: RGB) -> tuple[int, int]:
    r, g, b = c
    return ((r << 5) | (g << 2) | (b >> 1), b & 1)


def to_24(c: RGB) -> tuple[int, int, int]:
    return tuple(v * 255 // 7 for v in c)


def polygon_mask(polygons: list[list[tuple[int, int]]]) -> Image.Image:
    mask = Image.new("1", (WIDTH, HEIGHT), 0)
    draw = ImageDraw.Draw(mask)
    for p in polygons:
        draw.polygon(p, fill=1)
    return mask


def hue(c: RGB) -> float:
    return colorsys.rgb_to_hsv(*[v / 7 for v in c])[0] * 360


def ramps(colors: list[RGB], split: float | None) -> tuple[list[int], list[int]]:
    """For each color (sorted dark to bright), the index of its darker and brighter neighbour within its hue ramp."""
    groups = [list(range(len(colors)))] if split is None else [
        [i for i, c in enumerate(colors) if hue(c) < split],
        [i for i, c in enumerate(colors) if hue(c) >= split],
    ]
    down, up = list(range(len(colors))), list(range(len(colors)))
    for g in groups:
        for k, i in enumerate(g):
            down[i] = g[max(0, k - 1)]
            up[i] = g[min(len(g) - 1, k + 1)]
    return down, up


def merge_colors(counts: dict[RGB, int], max_colors: int) -> dict[RGB, RGB]:
    """Merges the least used color into its nearest neighbour until at most max_colors are left. Returns old -> new."""
    groups: dict[RGB, list[RGB]] = {c: [c] for c in counts}
    weight = dict(counts)

    def dist(a: RGB, b: RGB) -> int:
        return sum((x - y) ** 2 for x, y in zip(a, b))

    while len(groups) > max_colors:
        smallest = min(groups, key=lambda c: weight[c])
        target = min((c for c in groups if c != smallest), key=lambda c: dist(c, smallest))
        groups[target] += groups.pop(smallest)
        weight[target] += weight.pop(smallest)

    mapping = {}
    for rep, members in groups.items():
        for m in members:
            mapping[m] = rep
    return mapping


def render(pixels: bytearray, palette: list[RGB], tint: set[int] | None = None, bright: set[int] | None = None) -> Image.Image:
    img = Image.new("RGB", (WIDTH, HEIGHT))
    px = img.load()
    for x in range(WIDTH):
        for y in range(HEIGHT):
            i = pixels[x * HEIGHT + y]
            r, g, b = to_24(palette[i]) if i < len(palette) else (255, 0, 255)
            if tint and i in tint:
                r, g, b = 255, g // 3, b // 3
            if bright and i in bright:
                r, g, b = min(255, r + 110), min(255, g + 110), min(255, b + 110)
            px[x, y] = (r, g, b)
    return img


def process(level: str, cfg: Level, src: Path, out: Path, preview: Path, max_colors: int) -> str:
    pixels = load_image(src)
    entries = load_palette(src)
    palette = [to_rgb(e) for e in entries]
    first_water = len(palette)
    if first_water != cfg.colors:
        sys.exit(f"Level {level}: {src / 'bg.nxp'} has {first_water} colors, expected the original {cfg.colors}. Already remapped?")

    inside = polygon_mask(cfg.polygons)
    outside = polygon_mask(cfg.exclude) if cfg.exclude else None
    inside_px, outside_px = inside.load(), outside.load() if outside else None

    # ##########################################
    # Water pixels.
    water: list[int] = []
    counts: dict[RGB, int] = {}
    for x in range(WIDTH):
        for y in range(HEIGHT):
            if not inside_px[x, y] or (outside_px and outside_px[x, y]):
                continue
            pos = x * HEIGHT + y
            c = palette[pixels[pos]]
            if cfg.is_water(c):
                water.append(pos)
                counts[c] = counts.get(c, 0) + 1

    if not water:
        sys.exit(f"Level {level}: no water pixels found.")

    # ##########################################
    # New palette indices for the water.
    mapping = merge_colors(counts, max_colors)
    water_colors = sorted(set(mapping.values()), key=_lum)  # Dark to bright, the Copper may treat them as a ramp.
    if first_water + len(water_colors) > MAX_IMAGE_COLORS:
        sys.exit(f"Level {level}: {first_water} + {len(water_colors)} colors exceed {MAX_IMAGE_COLORS}.")
    index_of = {c: first_water + i for i, c in enumerate(water_colors)}

    original = bytearray(pixels)
    for pos in water:
        pixels[pos] = index_of[mapping[palette[pixels[pos]]]]
    new_palette = palette + water_colors
    water_idx = set(index_of.values())

    # ##########################################
    # Output.
    out.mkdir(parents=True, exist_ok=True)
    for i in range(FILES):
        (out / f"bg_{i}.nxi").write_bytes(pixels[i * FILE_BYTES:(i + 1) * FILE_BYTES])
    (out / "bg.nxp").write_bytes(b"".join(bytes(from_rgb(c)) for c in new_palette))

    preview.mkdir(parents=True, exist_ok=True)
    water_pos = set(water)
    mask_img = render(original, palette)
    mpx = mask_img.load()
    for pos in water_pos:
        x, y = divmod(pos, HEIGHT)
        r, g, b = mpx[x, y]
        mpx[x, y] = (255, g // 3, b // 3)
    draw = ImageDraw.Draw(mask_img)
    for p in cfg.polygons:
        draw.polygon(p, outline=(255, 255, 0))
    big = lambda im: im.resize((WIDTH * 3, HEIGHT * 3), Image.NEAREST)
    big(mask_img).save(preview / f"water_{level}_mask.png")
    big(render(pixels, new_palette)).save(preview / f"water_{level}_after.png")
    big(render(pixels, new_palette, bright=water_idx)).save(preview / f"water_{level}_cycle.png")

    rows = sorted({pos % HEIGHT for pos in water})
    down, up = ramps(water_colors, cfg.hue_split)
    print(f"Level {level}: {len(water)} water pixels, rows {rows[0]}-{rows[-1]}, {len(counts)} water colors -> {len(water_colors)}, "
          f"indices {first_water}-{first_water + len(water_colors) - 1}, palette {len(new_palette)} colors.")

    # ##########################################
    # Asm data, see #cr.Start.
    hexes = ", ".join(f"${from_rgb(c)[0]:02X}/{from_rgb(c)[1]}" for c in water_colors)
    return (f"water{level}\n"
            f"    DB {rows[0]}, {rows[-1] - rows[0] + 1}, {first_water}, {len(water_colors)}"
            f"{' ' * max(1, 24 - len(str(rows[0])) - len(str(rows[-1] - rows[0] + 1)) - len(str(first_water)) - len(str(len(water_colors))))}"
            f"; First row, rows, first index, colors.\n"
            f"    DB {', '.join(map(str, down))}{' ' * 4}; Darker neighbour.\n"
            f"    DB {', '.join(map(str, up))}{' ' * 4}; Brighter neighbour.\n"
            f"    ; Colors (RRRGGGBB/B): {hexes}\n")


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", type=Path, default=root / "bin" / "water", help="Output directory, a subdirectory per level.")
    ap.add_argument("--in-place", action="store_true", help="Overwrite assets/LL (the source must be the original files).")
    ap.add_argument("--max-colors", type=int, default=16, help="Max palette indices for the water of one level.")
    args = ap.parse_args()

    if args.max_colors > 16:
        sys.exit("#cr rewrites at most 16 water colors per Copper entry.")

    data = {}
    for level in sorted(LEVELS):
        src = root / "assets" / level
        out = src if args.in_place else args.out / level
        data[level] = process(level, LEVELS[level], src, out, args.out, args.max_colors)

    # ##########################################
    # Asm data for #cr.
    table = ", ".join(f"water{n:02d}" if f"{n:02d}" in data else "0" for n in range(1, 11))
    asm = (ASM_HEADER + f"waterLevels\n    DW {table}\n    ASSERT $ - waterLevels == _LEVEL_MAX_D10 * 2\n\n"
           + "\n".join(data[level] for level in sorted(data)))
    asm_file = root / "src" / "crd_copper_reflection_data.asm" if args.in_place else args.out / "crd_copper_reflection_data.asm"
    asm_file.write_text(asm)
    print(f"Asm data: {asm_file}")


ASM_HEADER = """/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                  Copper Water Reflection Data            ;
;----------------------------------------------------------;
; Generated by tools/water_remap.py, do not edit. Included by #cr.
;
; Per level with water: first image row, number of rows, first water palette index, number of water colors (max 16), then
; for each water color the index (0-15) of its darker and its brighter neighbour within its hue ramp. The water colors are
; sorted dark to bright. #waterLevels has a pointer per level 1-10, 0 = no water.

"""


if __name__ == "__main__":
    main()
