"""
Deterministic brand & store visual asset generator for SeismoPulse.
Generates:
- 1024x1024 App Store Icon & Master Icon
- 512x512 Google Play Store Icon
- 1024x1024 Adaptive Icon Foreground
- Android mipmap-* ic_launcher.png & ic_launcher_foreground.png
- iOS AppIcon.appiconset PNGs
- 1024x500 Google Play Feature Graphic
"""

import math
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def lerp_color(c1: tuple, c2: tuple, t: float) -> tuple:
    return tuple(int(lerp(c1[i], c2[i], t)) for i in range(len(c1)))


def draw_icon_base(size: int, include_background: bool = True) -> Image.Image:
    if include_background:
        img = Image.new("RGBA", (size, size), (6, 9, 15, 255))
    else:
        img = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    cx, cy = size / 2.0, size / 2.0

    if include_background:
        # Radial bioluminescent glow backdrop
        glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        gdraw = ImageDraw.Draw(glow)
        for r_step in range(36, 0, -1):
            frac = r_step / 36.0
            rad = size * 0.48 * frac
            alpha = int(42 * (1.0 - frac) ** 1.8)
            col = lerp_color((0, 245, 160), (0, 217, 245), frac)
            gdraw.ellipse(
                [cx - rad, cy - rad, cx + rad, cy + rad],
                fill=(col[0], col[1], col[2], alpha),
            )
        img = Image.alpha_composite(img, glow)

    draw = ImageDraw.Draw(img)

    # Outer precision telemetry ring
    ring_r = size * 0.34 if not include_background else size * 0.39
    ring_w = max(2, int(size * 0.016))
    draw.ellipse(
        [cx - ring_r, cy - ring_r, cx + ring_r, cy + ring_r],
        outline=(0, 217, 245, 165),
        width=ring_w,
    )

    # Inner dashed/segmented arc ring
    inner_r = ring_r * 0.84
    arc_w = max(2, int(size * 0.010))
    for i in range(6):
        start = i * 60 + 8
        end = start + 38
        draw.arc(
            [cx - inner_r, cy - inner_r, cx + inner_r, cy + inner_r],
            start=start,
            end=end,
            fill=(0, 245, 160, 120),
            width=arc_w,
        )

    # Crisp SCG/PPG dual-peak seismic heartbeat waveform
    wave_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    wdraw = ImageDraw.Draw(wave_layer)
    span = size * 0.64 if not include_background else size * 0.72
    x0 = cx - span / 2.0
    points = []
    steps = 220
    for i in range(steps + 1):
        u = i / steps
        x = x0 + u * span
        # Realistic SCG aortic-opening + dicrotic notch composite waveform
        y_offset = (
            -0.06 * math.exp(-((u - 0.32) / 0.025) ** 2)
            + 0.09 * math.exp(-((u - 0.42) / 0.018) ** 2)
            - 0.34 * math.exp(-((u - 0.49) / 0.022) ** 2)
            + 0.19 * math.exp(-((u - 0.56) / 0.022) ** 2)
            - 0.11 * math.exp(-((u - 0.66) / 0.032) ** 2)
        )
        y = cy + y_offset * size * 0.85
        points.append((x, y))

    glow_w = max(4, int(size * 0.042))
    wdraw.line(points, fill=(0, 245, 160, 110), width=glow_w, joint="curve")
    wave_layer = wave_layer.filter(ImageFilter.GaussianBlur(radius=max(1.5, size * 0.015)))
    img = Image.alpha_composite(img, wave_layer)

    draw = ImageDraw.Draw(img)
    line_w = max(2, int(size * 0.026))
    for i in range(len(points) - 1):
        t = i / (len(points) - 1)
        col = lerp_color((0, 217, 245, 255), (0, 245, 160, 255), t)
        draw.line([points[i], points[i + 1]], fill=col, width=line_w)

    # Peak glowing node dot
    px, py = points[int(steps * 0.49)]
    dot_r = max(3, size * 0.028)
    draw.ellipse(
        [px - dot_r, py - dot_r, px + dot_r, py + dot_r],
        fill=(255, 255, 255, 255),
        outline=(0, 245, 160, 255),
        width=max(1, int(size * 0.008)),
    )
    return img


def draw_feature_graphic(out_path: Path) -> None:
    w, h = 1024, 500
    img = Image.new("RGBA", (w, h), (6, 9, 15, 255))
    draw = ImageDraw.Draw(img)

    # Subtle scientific grid
    for gx in range(0, w, 32):
        draw.line([(gx, 0), (gx, h)], fill=(20, 34, 54, 140), width=1)
    for gy in range(0, h, 32):
        draw.line([(0, gy), (w, gy)], fill=(20, 34, 54, 140), width=1)

    # Left radial glow
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow)
    for step in range(40, 0, -1):
        frac = step / 40.0
        rx, ry = 230 * frac, 230 * frac
        alpha = int(34 * (1.0 - frac) ** 1.6)
        gdraw.ellipse([230 - rx, 250 - ry, 230 + rx, 250 + ry], fill=(0, 245, 160, alpha))
    img = Image.alpha_composite(img, glow)

    # Embed icon emblem on the left
    emblem = draw_icon_base(280, include_background=False)
    img.paste(emblem, (85, 110), emblem)

    # Continuous background waveform sweep across right side
    draw = ImageDraw.Draw(img)
    pts = []
    for x in range(380, 990, 2):
        u = (x - 380) / 610.0
        beat = (
            -42 * math.exp(-((u - 0.25) / 0.020) ** 2)
            + 26 * math.exp(-((u - 0.30) / 0.018) ** 2)
            - 54 * math.exp(-((u - 0.65) / 0.020) ** 2)
            + 30 * math.exp(-((u - 0.70) / 0.018) ** 2)
            + 7 * math.sin(u * 26.0)
        )
        pts.append((x, 345 + beat))
    draw.line(pts, fill=(0, 217, 245, 220), width=4, joint="curve")

    # Typography
    try:
        font_title = ImageFont.truetype("arialbd.ttf", 64)
        font_sub = ImageFont.truetype("arial.ttf", 26)
        font_pill = ImageFont.truetype("arialbd.ttf", 18)
    except OSError:
        font_title = ImageFont.load_default()
        font_sub = ImageFont.load_default()
        font_pill = ImageFont.load_default()

    draw.text((385, 110), "SeismoPulse", font=font_title, fill=(240, 247, 255, 255))
    draw.text(
        (388, 188),
        "Chest SCG + Optical PPG Bio-Radar & HRV Lab",
        font=font_sub,
        fill=(148, 174, 206, 255),
    )

    pills = ["100 Hz Chest SCG", "Camera PPG HRV", "0.1 Hz Shader Orb", "100% Offline"]
    px = 388
    for label in pills:
        bbox = draw.textbbox((0, 0), label, font=font_pill)
        tw = bbox[2] - bbox[0]
        pw = tw + 26
        draw.rounded_rectangle(
            [px, 415, px + pw, 452],
            radius=18,
            fill=(14, 24, 38, 255),
            outline=(0, 245, 160, 190),
            width=2,
        )
        draw.text((px + 13, 424), label, font=font_pill, fill=(0, 245, 160, 255))
        px += pw + 12

    img.convert("RGB").save(out_path, "PNG")


def main() -> None:
    (ROOT / "assets" / "branding").mkdir(parents=True, exist_ok=True)
    (ROOT / "store_release_kit").mkdir(parents=True, exist_ok=True)

    master = draw_icon_base(1024, include_background=True)
    master.save(ROOT / "assets" / "branding" / "app_icon.png", "PNG")
    master.convert("RGB").save(ROOT / "store_release_kit" / "app_store_icon_1024.png", "PNG")
    master.resize((512, 512), Image.Resampling.LANCZOS).save(
        ROOT / "store_release_kit" / "play_store_icon_512.png", "PNG"
    )

    fg = draw_icon_base(1024, include_background=False)
    fg.save(ROOT / "assets" / "branding" / "icon_foreground.png", "PNG")

    # Android mipmaps
    android_res = ROOT / "android" / "app" / "src" / "main" / "res"
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in densities.items():
        d = android_res / folder
        d.mkdir(parents=True, exist_ok=True)
        master.resize((px, px), Image.Resampling.LANCZOS).save(d / "ic_launcher.png", "PNG")

    # iOS AppIcon.appiconset
    ios_set = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    ios_specs = {
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    for fname, px in ios_specs.items():
        master.convert("RGB").resize((px, px), Image.Resampling.LANCZOS).save(
            ios_set / fname, "PNG"
        )

    draw_feature_graphic(ROOT / "store_release_kit" / "feature_graphic_1024x500.png")
    print("Generated all SeismoPulse brand and store icons successfully.")


if __name__ == "__main__":
    main()
