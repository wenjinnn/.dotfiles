#!/usr/bin/env python3
"""Add a one-turn spinner beside the Steam mark in each NixOS frame."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter  # pyright: ignore[reportMissingImports]

frames_dir = Path(sys.argv[1])
steam_path = Path(sys.argv[2])
gap = int(sys.argv[3])
frames = sorted(frames_dir.glob("frame-*.png"), key=lambda p: int(p.stem.split("-")[1]))
if not frames or gap < 0:
    raise SystemExit("expected animation frames and a non-negative logo gap")

with Image.open(steam_path) as image:
    steam = image.convert("RGBA")

icon_right = round(steam.width * 0.302)
wordmark_start = round(steam.width * 0.38)
pad = round(steam.height * 0.2)
canvas_size = (steam.width + 2 * pad, steam.height + 2 * pad)
center = (pad + (icon_right + wordmark_start) // 2, pad + steam.height // 2)
colors = ((0, 170, 255), (197, 195, 192), (151, 81, 255))
line_width = max(2, round(steam.height * 0.012))
radius = steam.height * 0.085
segments = ((0, 150, colors[0]), (165, 105, colors[1]), (285, 60, colors[2]))

for index, path in enumerate(frames):
    with Image.open(path) as image:
        nixos = image.convert("RGBA")
    progress = index / max(1, len(frames) - 1)
    rotation = 360 * progress

    steam_canvas = Image.new("RGBA", canvas_size, (0, 0, 0, 0))
    glow = Image.new("RGBA", canvas_size, (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)
    arcs = Image.new("RGBA", canvas_size, (0, 0, 0, 0))
    arc_draw = ImageDraw.Draw(arcs)

    box = tuple(round(value) for value in (
        center[0] - radius,
        center[1] - radius,
        center[0] + radius,
        center[1] + radius,
    ))
    for offset, length, color in segments:
        start = round(rotation + offset)
        end = start + length
        glow_draw.arc(box, start, end, fill=(*color, 100), width=line_width * 3)
        arc_draw.arc(box, start, end, fill=(*color, 230), width=line_width)

    steam_canvas.alpha_composite(glow.filter(ImageFilter.GaussianBlur(line_width)))
    steam_canvas.alpha_composite(arcs)
    steam_canvas.alpha_composite(steam, (pad, pad))

    width = nixos.width + gap + steam_canvas.width
    height = max(nixos.height, steam_canvas.height)
    group = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    group.alpha_composite(nixos, (0, (height - nixos.height) // 2))
    group.alpha_composite(steam_canvas, (nixos.width + gap, (height - steam_canvas.height) // 2))
    group.save(path)
