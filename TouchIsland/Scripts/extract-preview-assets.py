from pathlib import Path
from PIL import Image

workspace = Path(__file__).resolve().parents[2]
output = workspace / "TouchIsland" / "PreviewResources"
output.mkdir(parents=True, exist_ok=True)

left = Image.open(workspace / "reference" / "left-island-expanded.png")
right = Image.open(workspace / "reference" / "right-island-expanded.png")

assets = {
    "PreviewDoubao.png": left.crop((888, 96, 952, 160)),
    "PreviewKimi.png": left.crop((888, 204, 952, 268)),
    "PreviewArtwork.png": right.crop((1060, 134, 1134, 222)),
}
for name, image in assets.items():
    image.save(output / name)
    print(name, image.size)
