"""Builds the transfer chest sprites from the vanilla requester chest:
the blue paint becomes white (passive) or black (active), shading kept.

    python tools/recolor_chests.py [factorio_data_dir]
"""
import colorsys
import os
import sys

from PIL import Image

DATA = sys.argv[1] if len(sys.argv) > 1 else "D:/SteamLibrary/steamapps/common/Factorio/data"
OUT = os.path.join(os.path.dirname(__file__), "..", "local-drone-network", "graphics")

# name -> (value floor, value range, saturation, hue) applied to painted pixels
VARIANTS = {
    "transfer-chest-passive": (0.62, 0.40, 0.04, 0.60),
    "transfer-chest-active": (0.07, 0.22, 0.10, 0.75),
}


def recolor(image, floor, span, saturation, hue):
    image = image.convert("RGBA")
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if 0.5 < h < 0.72:  # the blue paint of the requester chest
                # Blend by saturation so anti-aliased edges fade smoothly.
                w = min(1.0, max(0.0, (s - 0.08) / 0.2))
                if w == 0:
                    continue
                nr, ng, nb = colorsys.hsv_to_rgb(hue, saturation, min(1.0, floor + span * v))
                pixels[x, y] = (round(r + (nr * 255 - r) * w), round(g + (ng * 255 - g) * w),
                                round(b + (nb * 255 - b) * w), a)
    return image


def main():
    sources = {
        "entity": os.path.join(DATA, "base/graphics/entity/logistic-chest/requester-chest.png"),
        "icon": os.path.join(DATA, "base/graphics/icons/requester-chest.png"),
    }
    for kind, source in sources.items():
        os.makedirs(os.path.join(OUT, kind), exist_ok=True)
        for name, params in VARIANTS.items():
            recolor(Image.open(source), *params).save(os.path.join(OUT, kind, name + ".png"), optimize=True)
            print("wrote", kind, name)


if __name__ == "__main__":
    main()
