"""Build the Mac and Windows icons. Run on macOS with Python and Pillow."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parents[1]
SIZE = (1024, 1024)
FACE = (85, 74, 939, 928)


def draw_icon():
    shadow = Image.new("RGBA", SIZE)
    ImageDraw.Draw(shadow).rounded_rectangle((88, 89, 936, 936), 193, fill=(23, 22, 56, 80))
    icon = shadow.filter(ImageFilter.GaussianBlur(16))

    face = Image.new("RGB", SIZE)
    drawing = ImageDraw.Draw(face)
    for y in range(FACE[1], FACE[3] + 1):
        position = (y - FACE[1]) / (FACE[3] - FACE[1])
        color = tuple(round(a + (b - a) * position) for a, b in zip((71, 69, 140), (39, 39, 82)))
        drawing.line((FACE[0], y, FACE[2], y), fill=color)

    # Quiet writing guides echo the Hanzi practice panel.
    guides = Image.new("RGBA", SIZE)
    pen = ImageDraw.Draw(guides)
    for line in [(210, 501, 814, 501), (512, 199, 512, 803),
                 (210, 199, 814, 803), (814, 199, 210, 803)]:
        pen.line(line, fill=(248, 245, 240, 33), width=4)
    pen.rounded_rectangle((210, 199, 814, 803), radius=18, outline=(248, 245, 240, 52), width=5)
    face = Image.alpha_composite(face.convert("RGBA"), guides)
    mask = Image.new("L", SIZE)
    ImageDraw.Draw(mask).rounded_rectangle(FACE, 196, fill=255)
    face.putalpha(mask)
    icon.alpha_composite(face)

    font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Songti.ttc", 582, index=1)
    pen = ImageDraw.Draw(icon)
    left, top, right, bottom = pen.textbbox((0, 0), "字", font=font)
    pen.text((512 - (left + right) / 2, 495 - (top + bottom) / 2), "字", font=font,
             fill=(255, 252, 244))
    return icon


if __name__ == "__main__":
    icon = draw_icon()
    icon.save(ROOT / "macos" / "AppIcon.icns", format="ICNS")
    sizes = [(n, n) for n in (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)]
    icon.save(ROOT / "windows" / "AppIcon.ico", format="ICO", sizes=sizes)
