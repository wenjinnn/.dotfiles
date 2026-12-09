"""Adds glitch bursts to the chasing-light logo frames (see logo-chase.py).

The loop is the chase repeated <repeat> times. Most frames stay clean; a
short burst near the end of the loop, and a single-frame flicker earlier,
look like a corrupted video signal: horizontal slices tear sideways, the red
and cyan channels split apart, scanlines show, and a few blocks flash neon
cyan or pink. Same seed every build, so the frames don't change between
rebuilds.

Every frame is padded on both sides by the same amount (so torn slices have
room to move) and flattened onto the background (black, or the colour
scheme's), which is what Plymouth draws behind it anyway. All frames stay the same size, since the script centers the
sprite using the first frame's size.

Usage: python3 logo-glitch.py <in-dir> <out-dir> <repeat> [hold]
  hold          frames each burst step lasts (default 1). Raise it for higher frame rates,
                so a burst lasts as long as at Plymouth's 12.5 fps (e.g. 3 for a 30 fps video).

The animation is composed on black with neon cyan and pink glitch bursts.
"""
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw  # pyright: ignore[reportMissingImports]

# --- Knobs ---
TEAR = 0.015        # max slice shift, as a share of the logo width
SPLIT = 0.003        # max red/cyan channel split, as a share of the logo width
SCANLINES = 0.18     # how dark the scanlines get at full strength
NEON = [(0, 170, 255), (255, 42, 109)]  # #00aaff, #ff2a6d
# Burst strengths, frame by frame: hits hard, stutters, fades out.
BURST = [0.4, 0.18, 0.25, 0.12, 0.08]
BURST_AT = 0.62      # where in the loop the burst starts (0 to 1)
FLICKER_AT = 0.25    # a single weaker glitch frame here
FLICKER = 0.12


def glitch(img, k, rng, logo_x, logo_w, neon=NEON, unit=1, rows=None, background=None):
    """Glitches img at strength k (0 to 1).

    The splash calls it with the defaults. A larger picture with the logo
    somewhere in it (a wallpaper) passes its own neon colours, `unit` to scale
    the band and block sizes (tuned for a 400 px logo), and `rows`, the
    (top, bottom) pixel rows the neon blocks may land in. A splash frame on a
    coloured background passes `background`, so the scanlines darken only the
    logo and not the frame's edges (on black that makes no difference).
    """
    w, h = img.size
    top, bottom = rows or (0, h)

    # Channel split: red one way, cyan (green + blue) the other.
    s = max(1, round(logo_w * SPLIT * k))
    r, g, b = img.split()
    img = Image.merge("RGB", (ImageChops.offset(r, s, 0),
                              ImageChops.offset(g, -s, 0),
                              ImageChops.offset(b, -s, 0)))

    # Tearing: uneven horizontal bands, some shifted sideways.
    y = 0
    while y < h:
        bh = rng.randint(max(1, round(4 * unit)), max(1, round(28 * unit)))
        if rng.random() < 0.45 * k:
            dx = round((rng.random() * 2 - 1) * logo_w * TEAR * k)
            band = img.crop((0, y, w, min(y + bh, h)))
            img.paste(ImageChops.offset(band, dx, 0), (0, y))
        y += bh

    # Corrupted blocks in neon, over the logo's area.
    draw = ImageDraw.Draw(img)
    for _ in range(rng.randint(0, round(8 * k))):
        bw, bhh = rng.randint(max(1, round(20 * unit)), max(1, round(70 * unit))), rng.randint(max(1, round(6 * unit)), max(1, round(16 * unit)))
        x0 = rng.randint(logo_x, max(logo_x, logo_x + logo_w - bw))
        y0 = rng.randint(top, max(top, bottom - bhh))
        draw.rectangle((x0, y0, x0 + bw, y0 + bhh), fill=rng.choice(neon))

    # Scanlines: 2 dark rows out of every 4.
    dark = img.point(lambda v: int(v * (1 - SCANLINES * k)))
    mask = Image.new("L", (w, h), 0)
    mdraw = ImageDraw.Draw(mask)
    for row in range(0, h, 4):
        mdraw.rectangle((0, row, w, row + 1), fill=255)
    if background is not None:
        flat = Image.new("RGB", (w, h), tuple(background))
        r, g, b = ImageChops.difference(img, flat).split()
        differs = ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: 255 if v else 0)
        mask = ImageChops.multiply(mask, differs)
    return Image.composite(dark, img, mask)


def main():
    in_dir, out_dir, repeat = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3])
    hold = int(sys.argv[4]) if len(sys.argv) > 4 else 1
    src = sorted(in_dir.glob("frame-*.png"), key=lambda p: int(p.stem.split("-")[1]))
    if not src:
        sys.exit(f"no frame-*.png in {in_dir}")
    total = len(src) * repeat

    strength = {(int(total * FLICKER_AT) + j) % total: FLICKER for j in range(hold)}
    start = int(total * BURST_AT)
    for i, k in enumerate(BURST):
        for j in range(hold):
            strength[(start + i * hold + j) % total] = k

    out_dir.mkdir(parents=True, exist_ok=True)
    for i in range(total):
        logo = Image.open(src[i % len(src)]).convert("RGBA")
        lw, lh = logo.size
        pad = round(lw * (TEAR + SPLIT)) + 2
        background = (0, 0, 0)
        frame = Image.new("RGB", (lw + 2 * pad, lh), background)
        frame.paste(logo, (pad, 0), logo)
        if i in strength:
            frame = glitch(frame, strength[i], random.Random(i), pad, lw, neon=NEON,
                           background=background)
        # 1-indexed, like the chase frames
        frame.save(out_dir / f"frame-{i + 1}.png")


if __name__ == "__main__":
    main()
