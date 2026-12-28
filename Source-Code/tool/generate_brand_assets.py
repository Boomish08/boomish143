"""Generates the Notifyloop launcher icon source assets.

Requires Pillow and the Material Icons font bundled with the Flutter SDK.
Run from Source-Code/:  python tool/generate_brand_assets.py
"""

from __future__ import annotations

import math
import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "brand"
OUT.mkdir(parents=True, exist_ok=True)

SIZE = 1024
NAVY = (9, 21, 47)
PURPLE = (95, 63, 242)
PURPLE_LIGHT = (124, 92, 255)
PINK = (244, 114, 182)
BELL_CODEPOINT = "\U000F0026"  # Icons.notifications_active_rounded


def _material_icon_font(size: int) -> ImageFont.FreeTypeFont:
    candidates = [
        Path(r"C:\src\flutter\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf"),
        Path(os.environ.get("FLUTTER_ROOT", "")) / "bin/cache/artifacts/material_fonts/materialicons-regular.otf",
    ]
    for candidate in candidates:
        if candidate.exists():
            return ImageFont.truetype(str(candidate), size)
    raise FileNotFoundError("MaterialIcons-Regular.otf was not found. Set FLUTTER_ROOT.")


def _gradient_background() -> Image.Image:
    """Diagonal navy -> purple gradient with a soft pink bloom and glass rings."""
    img = Image.new("RGBA", (SIZE, SIZE), NAVY + (255,))
    px = img.load()
    for y in range(SIZE):
        for x in range(SIZE):
            t = max(0.0, min(1.0, (x + y) / (2 * (SIZE - 1))))
            # Ease so the purple lands late and feels luminous.
            t = t * t * (3 - 2 * t)
            r = int(NAVY[0] + (PURPLE[0] - NAVY[0]) * t)
            g = int(NAVY[1] + (PURPLE[1] - NAVY[1]) * t)
            b = int(NAVY[2] + (PURPLE[2] - NAVY[2]) * t)
            px[x, y] = (r, g, b, 255)

    bloom = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(bloom)
    # Pink bloom bottom-left.
    d.ellipse((-320, 520, 620, 1460), fill=PINK + (105,))
    # Violet bloom top-right.
    d.ellipse((560, -300, 1380, 520), fill=PURPLE_LIGHT + (125,))
    bloom = bloom.filter(ImageFilter.GaussianBlur(150))
    img = Image.alpha_composite(img, bloom)

    rings = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rings)
    rd.ellipse((-120, -160, 470, 430), outline=(255, 255, 255, 26), width=3)
    rd.ellipse((550, 610, 1250, 1310), outline=(255, 255, 255, 24), width=3)
    rd.ellipse((690, 750, 1110, 1170), outline=(255, 255, 255, 18), width=3)
    img = Image.alpha_composite(img, rings)
    return img


def _foreground(layers: tuple[int, int, int] | None = None) -> Image.Image:
    """Ringing bell with a soft-pink notification dot.

    `layers` overrides the bell colour (used for the monochrome icon).
    """
    fg = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    bell_color = layers if layers is not None else (255, 255, 255)
    dot_color = (255, 126, 182) if layers is None else (255, 255, 255)

    # Soft shadow under the bell.
    if layers is None:
        shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        sd = ImageDraw.Draw(shadow)
        font = _material_icon_font(566)
        sd.text((512, 548), BELL_CODEPOINT, font=font, fill=(4, 10, 28, 150), anchor="mm")
        shadow = shadow.filter(ImageFilter.GaussianBlur(28))
        fg = Image.alpha_composite(fg, shadow)

    bell = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bell)
    font = _material_icon_font(566)
    bd.text((512, 536), BELL_CODEPOINT, font=font, fill=bell_color + (255,), anchor="mm")
    fg = Image.alpha_composite(fg, bell)

    # Notification badge, slightly overlapping the ringing waves.
    dot = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    dd = ImageDraw.Draw(dot)
    cx, cy, r = 706, 318, 76
    dd.ellipse((cx - r - 22, cy - r - 22, cx + r + 22, cy + r + 22), fill=(255, 255, 255, 255))
    dd.ellipse((cx - r, cy - r, cx + r, cy + r), fill=dot_color + (255,))
    # Tiny highlight on the badge.
    if layers is None:
        dd.ellipse((cx - 34, cy - 42, cx - 12, cy - 20), fill=(255, 204, 228, 255))
    fg = Image.alpha_composite(fg, dot)
    return fg


def main() -> None:
    bg = _gradient_background()
    fg = _foreground()
    icon = Image.alpha_composite(bg, fg).convert("RGB")
    icon.save(OUT / "app_icon.png")

    # Adaptive foreground: transparent with content inside the safe zone.
    fg.save(OUT / "app_icon_foreground.png")

    # Themed-icon layer (Android 13+): monochrome bell on transparency.
    mono = _foreground(layers=(255, 255, 255))
    mono.save(OUT / "app_icon_monochrome.png")

    # A simple gradient backdrop for adaptive icons.
    bg.convert("RGB").save(OUT / "app_icon_background.png")
    print(f"Wrote brand assets to {OUT}")


if __name__ == "__main__":
    main()
