#!/usr/bin/env python3
"""
Generates the CiscoRepackager app icon into:
  Resources/Assets.xcassets/AppIcon.appiconset/   (for the Xcode build)
  Resources/AppIcon.iconset/                      (for the swiftc fallback build)

Requires Pillow:  python3 -m pip install --user Pillow
Run from the project root:  python3 Tools/make_icon.py
"""

import json
import os
import math
from PIL import Image, ImageDraw, ImageFilter

S = 4                      # supersampling factor
CANVAS = 1024
BOX_INSET = 100            # Apple's macOS icon grid: 824pt plate inside 1024pt canvas
CORNER = 185

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APPICONSET = os.path.join(ROOT, "Resources", "Assets.xcassets", "AppIcon.appiconset")
ICONSET = os.path.join(ROOT, "Resources", "AppIcon.iconset")


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def vertical_gradient(size, top, bottom):
    w, h = size
    img = Image.new("RGB", (1, h))
    px = img.load()
    for y in range(h):
        px[0, y] = lerp(top, bottom, y / max(h - 1, 1))
    return img.resize((w, h), Image.BICUBIC)


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1],
                                           radius=radius, fill=255)
    return mask


def build_icon():
    c = CANVAS * S
    inset = BOX_INSET * S
    plate = c - inset * 2
    radius = CORNER * S

    base = Image.new("RGBA", (c, c), (0, 0, 0, 0))

    # ---- plate: dark slate with a faint green cast ------------------------
    grad = vertical_gradient((plate, plate), (44, 52, 48), (13, 17, 16)).convert("RGBA")
    grad.putalpha(rounded_mask((plate, plate), radius))

    # soft drop shadow under the plate
    shadow = Image.new("RGBA", (c, c), (0, 0, 0, 0))
    sh_mask = rounded_mask((plate, plate), radius)
    shadow.paste((0, 0, 0, 150), (inset, inset + 14 * S), sh_mask)
    shadow = shadow.filter(ImageFilter.GaussianBlur(18 * S))
    base = Image.alpha_composite(base, shadow)
    base.paste(grad, (inset, inset), grad)

    # ---- ambient glow behind the package ---------------------------------
    glow = Image.new("RGBA", (c, c), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([300 * S, 300 * S, 730 * S, 760 * S], fill=(52, 199, 89, 70))
    glow = glow.filter(ImageFilter.GaussianBlur(60 * S))
    glow.putalpha(glow.getchannel("A").point(lambda v: v))
    clipped = Image.new("RGBA", (c, c), (0, 0, 0, 0))
    clip_mask = Image.new("L", (c, c), 0)
    clip_mask.paste(rounded_mask((plate, plate), radius), (inset, inset))
    clipped.paste(glow, (0, 0), clip_mask)
    base = Image.alpha_composite(base, clipped)

    # ---- isometric package ------------------------------------------------
    d = ImageDraw.Draw(base)
    cx = 512 * S
    top_y = 316 * S
    hw = 192 * S              # half width
    rh = 107 * S              # rhombus half-height
    body = 258 * S            # vertical face height

    T = (cx, top_y)
    R = (cx + hw, top_y + rh)
    B = (cx, top_y + rh * 2)
    L = (cx - hw, top_y + rh)

    Lb = (L[0], L[1] + body)
    Rb = (R[0], R[1] + body)
    Bb = (B[0], B[1] + body)

    TOP = (110, 236, 168)
    RIGHT = (46, 176, 106)
    LEFT = (28, 122, 76)

    d.polygon([T, R, B, L], fill=TOP)
    d.polygon([L, B, Bb, Lb], fill=LEFT)
    d.polygon([R, B, Bb, Rb], fill=RIGHT)

    # tape seam across the lid
    d.line([((T[0] + L[0]) // 2, (T[1] + L[1]) // 2),
            ((R[0] + B[0]) // 2, (R[1] + B[1]) // 2)],
           fill=(18, 84, 54), width=int(7 * S))
    # vertical seam on the front-left face
    d.line([B, Bb], fill=(14, 70, 44), width=int(7 * S))

    # ---- selection check mark carved into the right face ------------------
    ck = [
        (cx + 46 * S, top_y + rh + 158 * S),
        (cx + 92 * S, top_y + rh + 206 * S),
        (cx + 168 * S, top_y + rh + 96 * S),
    ]
    d.line(ck, fill=(232, 255, 242), width=int(23 * S), joint="curve")

    # ---- specular sheen along the top edge --------------------------------
    sheen = Image.new("RGBA", (c, c), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sheen)
    sd.polygon([T, R, B, L], fill=(255, 255, 255, 42))
    sheen = sheen.filter(ImageFilter.GaussianBlur(8 * S))
    base = Image.alpha_composite(base, sheen)

    # ---- hairline rim on the plate ---------------------------------------
    rim = Image.new("RGBA", (c, c), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle(
        [inset, inset, inset + plate - 1, inset + plate - 1],
        radius=radius, outline=(255, 255, 255, 46), width=int(2.5 * S))
    base = Image.alpha_composite(base, rim)

    return base.resize((CANVAS, CANVAS), Image.LANCZOS)


APPICON_ENTRIES = [
    (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2),
    (256, 1), (256, 2), (512, 1), (512, 2),
]


def main():
    icon = build_icon()

    os.makedirs(APPICONSET, exist_ok=True)
    os.makedirs(ICONSET, exist_ok=True)

    images = []
    for size, scale in APPICON_ENTRIES:
        px = size * scale
        name = f"icon_{size}x{size}{'@2x' if scale == 2 else ''}.png"
        icon.resize((px, px), Image.LANCZOS).save(os.path.join(APPICONSET, name))
        icon.resize((px, px), Image.LANCZOS).save(os.path.join(ICONSET, name))
        images.append({
            "size": f"{size}x{size}",
            "idiom": "mac",
            "filename": name,
            "scale": f"{scale}x",
        })

    with open(os.path.join(APPICONSET, "Contents.json"), "w") as f:
        json.dump({"images": images,
                   "info": {"version": 1, "author": "xcode"}}, f, indent=2)

    print(f"Wrote {len(images)} icon sizes to:")
    print(f"  {APPICONSET}")
    print(f"  {ICONSET}")


if __name__ == "__main__":
    main()
