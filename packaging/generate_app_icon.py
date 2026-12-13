from pathlib import Path
from PIL import Image, ImageDraw
import subprocess

ROOT = Path(__file__).resolve().parent
SIZE = 1024
image = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
mask = Image.new("L", (SIZE, SIZE), 0)
md = ImageDraw.Draw(mask)
md.rounded_rectangle((42, 42, 982, 982), radius=218, fill=255)

gradient = Image.new("RGBA", (SIZE, SIZE))
gp = gradient.load()
for y in range(SIZE):
    t = y / (SIZE - 1)
    for x in range(SIZE):
        glow = max(0, 1 - ((x - 360) ** 2 + (y - 230) ** 2) ** 0.5 / 850)
        gp[x, y] = (int(25 + 22 * t + 8 * glow), int(25 + 21 * t + 8 * glow), int(30 + 24 * t + 12 * glow), 255)
image.paste(gradient, (0, 0), mask)
d = ImageDraw.Draw(image)
d.rounded_rectangle((43, 43, 981, 981), radius=217, outline=(255, 255, 255, 32), width=3)

# Touch Bar surface
d.rounded_rectangle((112, 354, 912, 670), radius=116, fill=(7, 7, 10, 255), outline=(255, 255, 255, 38), width=3)
d.rounded_rectangle((128, 370, 896, 654), radius=100, outline=(255, 255, 255, 12), width=2)

# Now Playing capsule
d.rounded_rectangle((154, 430, 340, 594), radius=72, fill=(10, 132, 255, 255))
d.ellipse((200, 514, 235, 549), fill=(255, 255, 255, 255))
d.rounded_rectangle((224, 458, 238, 529), radius=7, fill=(255, 255, 255, 255))
d.rounded_rectangle((231, 457, 284, 475), radius=8, fill=(255, 255, 255, 255))
d.ellipse((268, 477, 301, 510), fill=(255, 255, 255, 255))
d.rounded_rectangle((280, 469, 294, 493), radius=7, fill=(255, 255, 255, 255))

# Four aligned app tiles
colors = [(255, 69, 58, 255), (255, 159, 10, 255), (48, 209, 88, 255), (94, 92, 230, 255)]
for i, color in enumerate(colors):
    x = 390 + i * 91
    d.rounded_rectangle((x, 452, x + 72, 572), radius=22, fill=color)
    d.rounded_rectangle((x + 18, 474, x + 54, 550), radius=12, fill=(255, 255, 255, 210))

# Frontmost app capsule
d.rounded_rectangle((790, 430, 856, 594), radius=33, fill=(255, 163, 190, 255))
d.ellipse((805, 493, 841, 529), fill=(74, 35, 52, 255))

# Subtle lower highlight
d.rounded_rectangle((230, 735, 794, 747), radius=6, fill=(255, 255, 255, 22))

png = ROOT / "MTMRStudio.png"
image.save(png)
iconset = ROOT / "MTMRStudio.iconset"
iconset.mkdir(exist_ok=True)
for size in (16, 32, 128, 256, 512):
    for multiplier in (1, 2):
        pixels = size * multiplier
        suffix = "" if multiplier == 1 else "@2x"
        image.resize((pixels, pixels), Image.Resampling.LANCZOS).save(iconset / f"icon_{size}x{size}{suffix}.png")
subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(ROOT / "MTMRStudio.icns")], check=True)
print(ROOT / "MTMRStudio.icns")
