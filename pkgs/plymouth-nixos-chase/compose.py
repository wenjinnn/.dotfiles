#!/usr/bin/env python3
"""Add a fixed-size rotating ring around the Steam mark in each frame."""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw  # pyright: ignore[reportMissingImports]

frames_dir = Path(sys.argv[1])
steam_path = Path(sys.argv[2])
gap = int(sys.argv[3])
frames = sorted(frames_dir.glob("frame-*.png"), key=lambda p: int(p.stem.split("-")[1]))
if not frames or gap < 0:
    raise SystemExit("expected animation frames and a non-negative logo gap")

with Image.open(steam_path) as image:
    steam = image.convert("RGBA")

icon_right = round(steam.width * 0.302)
pad = round(steam.height * 0.3)
canvas_size = (steam.width + 2 * pad, steam.height + 2 * pad)
center = (pad + icon_right // 2, pad + steam.height // 2)
line_width = max(2, round(steam.height * 0.012))
radius = icon_right / 2 + line_width * 4

for index, path in enumerate(frames):
    with Image.open(path) as image:
        nixos = image.convert("RGBA")
    progress = index / len(frames)
    rotation = 360 * progress
    arc_length = round(180 - 60 * math.cos(2 * math.pi * progress))

    steam_canvas = Image.new("RGBA", canvas_size, (0, 0, 0, 0))
    arcs = Image.new("RGBA", canvas_size, (0, 0, 0, 0))
    arc_draw = ImageDraw.Draw(arcs)

    box = tuple(round(value) for value in (
        center[0] - radius,
        center[1] - radius,
        center[0] + radius,
        center[1] + radius,
    ))
    arc_draw.arc(
        box,
        round(rotation),
        round(rotation) + arc_length,
        fill=(255, 255, 255, 230),
        width=line_width,
    )

    steam_canvas.alpha_composite(arcs)
    steam_canvas.alpha_composite(steam, (pad, pad))

    width = nixos.width + gap + steam_canvas.width
    height = max(nixos.height, steam_canvas.height)
    group = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    group.alpha_composite(nixos, (0, (height - nixos.height) // 2))
    group.alpha_composite(steam_canvas, (nixos.width + gap, (height - steam_canvas.height) // 2))
    group.save(path)
