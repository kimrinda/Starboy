#!/usr/bin/env python3
"""Build the original Starboy signage atlas.

The atlas is generated, not downloaded. Every cell is drawn on its own
canvas and pasted into a fixed 512 by 256 slot, so padding and borders
cannot bleed into a neighboring sign. Runtime UVs inset each cell by
the same padding used here.
"""
from __future__ import annotations

import json
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "textures" / "signage_atlas.png"
META = ROOT / "assets" / "textures" / "signage_atlas.json"
COLS = 4
ROWS = 4
CELL_W = 512
CELL_H = 256
PAD = 18

# Muted dusk palette. Warm light is reserved for lit signs and windows;
# architecture colors stay slate, stone, brick brown, sage and charcoal.
CELLS = [
    ("ramen", "RAMEN", "NOODLE BAR", (24, 31, 38), (238, 190, 116), (146, 74, 58)),
    ("books", "BOOKS", "OPEN LATE", (31, 39, 45), (222, 216, 196), (92, 116, 108)),
    ("cafe_moon", "CAFE MOON", "COFFEE AND TEA", (28, 35, 42), (235, 205, 150), (104, 86, 70)),
    ("pharmacy", "PHARMACY", "CARE 24 H", (25, 42, 43), (190, 226, 205), (70, 128, 112)),
    ("hotel_nova", "HOTEL NOVA", "ROOMS", (30, 34, 48), (232, 196, 128), (92, 96, 124)),
    ("mart_24", "MART 24", "FOOD AND GOODS", (35, 40, 38), (226, 222, 198), (126, 92, 62)),
    ("cinema", "CINEMA", "AVENUE PICTURES", (38, 30, 36), (238, 190, 132), (128, 70, 66)),
    ("bakery", "BAKERY", "FRESH BREAD", (42, 36, 31), (240, 214, 164), (142, 96, 62)),
    ("arcade", "ARCADE", "GAMES", (27, 34, 48), (170, 214, 224), (82, 104, 132)),
    ("sushi_go", "SUSHI GO", "RICE AND FISH", (29, 39, 42), (224, 232, 218), (96, 126, 112)),
    ("windows_lit", "", "", (24, 30, 38), (244, 198, 124), (92, 112, 126)),
    ("windows_dark", "", "", (18, 25, 33), (116, 148, 166), (62, 82, 98)),
    ("poster", "CITY STRONG", "HELP EACH OTHER", (42, 48, 54), (232, 224, 202), (150, 92, 64)),
    ("vending", "DRINKS", "COLD", (30, 43, 48), (198, 228, 222), (78, 126, 128)),
    ("bus_stop", "AVENUE LINE", "BUS STOP", (32, 42, 50), (226, 232, 224), (96, 128, 112)),
    ("construction", "WORK AHEAD", "KEEP CLEAR", (48, 42, 34), (238, 204, 132), (150, 104, 58)),
]


def font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ]
    for path in candidates:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def fit_font(draw: ImageDraw.ImageDraw, text: str, max_width: int, start: int) -> ImageFont.FreeTypeFont:
    size = start
    while size > 24:
        candidate = font(size)
        box = draw.textbbox((0, 0), text, font=candidate)
        if box[2] - box[0] <= max_width:
            return candidate
        size -= 4
    return font(24)


def grain(draw: ImageDraw.ImageDraw, rng: random.Random, amount: int = 260) -> None:
    for _ in range(amount):
        x = rng.randrange(PAD, CELL_W - PAD)
        y = rng.randrange(PAD, CELL_H - PAD)
        shade = rng.randrange(-14, 15)
        draw.point((x, y), fill=(128 + shade, 128 + shade, 128 + shade))


def draw_windows(cell: Image.Image, lit: bool, rng: random.Random) -> None:
    draw = ImageDraw.Draw(cell, "RGBA")
    draw.rectangle((0, 0, CELL_W, CELL_H), fill=(22, 29, 37, 255))
    for row in range(3):
        for col in range(6):
            x = PAD + 18 + col * 76
            y = PAD + 18 + row * 68
            is_lit = lit and rng.random() > 0.28
            color = (244, 198, 124, 255) if is_lit else (54, 76, 92, 255)
            if lit and not is_lit:
                color = (70, 92, 108, 255)
            draw.rectangle((x, y, x + 54, y + 44), fill=color)
            draw.rectangle((x, y, x + 54, y + 44), outline=(12, 17, 23, 255), width=4)
            draw.line((x + 27, y, x + 27, y + 44), fill=(24, 32, 40, 180), width=3)
            if is_lit:
                draw.rectangle((x + 6, y + 6, x + 20, y + 16), fill=(255, 226, 166, 120))


def draw_cell(index: int, spec: tuple) -> Image.Image:
    name, title, subtitle, bg, fg, accent = spec
    rng = random.Random(20261223 + index * 101)
    cell = Image.new("RGBA", (CELL_W, CELL_H), bg + (255,))
    draw = ImageDraw.Draw(cell, "RGBA")
    # Subtle vertical panel rhythm and grime stay inside this cell.
    for x in range(PAD, CELL_W - PAD, 64):
        draw.line((x, PAD, x, CELL_H - PAD), fill=(255, 255, 255, 7), width=2)
    for _ in range(46):
        x = rng.randrange(PAD, CELL_W - PAD)
        y = rng.randrange(PAD, CELL_H - PAD)
        r = rng.randrange(1, 4)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=(0, 0, 0, rng.randrange(18, 52)))
    if name in ("windows_lit", "windows_dark"):
        draw_windows(cell, name == "windows_lit", rng)
        draw = ImageDraw.Draw(cell, "RGBA")
    else:
        draw.rectangle((PAD, PAD, CELL_W - PAD, CELL_H - PAD), outline=accent + (255,), width=5)
        draw.rectangle((PAD + 10, PAD + 10, CELL_W - PAD - 10, PAD + 28), fill=accent + (210,))
        if name == "poster":
            draw.ellipse((356, 58, 446, 148), fill=(150, 92, 64, 255))
            draw.polygon([(374, 196), (404, 118), (434, 196)], fill=(70, 88, 96, 255))
            draw.rectangle((58, 176, 330, 190), fill=accent + (255,))
        elif name == "vending":
            for i, color in enumerate([(150, 92, 64), (92, 128, 112), (104, 124, 150), (190, 150, 82)]):
                x = 350 + i * 34
                draw.rounded_rectangle((x, 74, x + 24, 176), radius=7, fill=color + (255,))
                draw.rectangle((x + 5, 88, x + 19, 104), fill=(232, 236, 228, 220))
        elif name == "bus_stop":
            draw.rounded_rectangle((356, 66, 462, 150), radius=16, outline=fg + (255,), width=7)
            draw.rectangle((376, 92, 442, 122), fill=(116, 148, 166, 255))
            draw.ellipse((384, 146, 404, 166), fill=fg + (255,))
            draw.ellipse((426, 146, 446, 166), fill=fg + (255,))
        elif name == "construction":
            for x in range(330, 470, 36):
                draw.polygon([(x, 188), (x + 22, 188), (x + 42, 150), (x + 20, 150)], fill=accent + (255,))
        title_font = fit_font(draw, title, 292 if name in ("poster", "vending", "bus_stop", "construction") else 430, 76)
        draw.text((44, 58), title, font=title_font, fill=fg + (255,))
        if subtitle:
            draw.text((47, 154), subtitle, font=font(30, False), fill=(214, 220, 218, 235))
        draw.rectangle((46, 202, 196, 210), fill=accent + (255,))
    # Hard clipped border: no drawn element can cross into another cell.
    draw.rectangle((0, 0, CELL_W - 1, CELL_H - 1), outline=(10, 14, 18, 255), width=3)
    return cell


def main() -> None:
    atlas = Image.new("RGBA", (COLS * CELL_W, ROWS * CELL_H), (12, 16, 20, 255))
    cells = {}
    for index, spec in enumerate(CELLS):
        x = (index % COLS) * CELL_W
        y = (index // COLS) * CELL_H
        atlas.paste(draw_cell(index, spec), (x, y))
        cells[spec[0]] = {
            "index": index,
            "col": index % COLS,
            "row": index // COLS,
            "uv_rect": [
                (x + PAD) / atlas.width,
                (y + PAD) / atlas.height,
                (CELL_W - PAD * 2) / atlas.width,
                (CELL_H - PAD * 2) / atlas.height,
            ],
        }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT, optimize=True)
    META.write_text(json.dumps({
        "generator": "tools/build_signage_atlas.py",
        "size": [atlas.width, atlas.height],
        "columns": COLS,
        "rows": ROWS,
        "cell_size": [CELL_W, CELL_H],
        "padding_px": PAD,
        "cells": cells,
    }, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {OUT} {atlas.width}x{atlas.height} cells={len(cells)} padding={PAD}")


if __name__ == "__main__":
    main()
