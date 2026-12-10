"""Builds the iOS app icons from the rounded master artwork.

    python scripts/make_ios_icons.py

The master (assets/icons/iOS/iTunesArtwork@2x.png) is a pre-rounded tile on
a transparent background. iOS rounds icons itself and App Store Connect
rejects icons with an alpha channel, so this fills the transparent margin
with the tile's own cream, enlarges the art slightly to fill the square, and
writes opaque RGB PNGs at every size the Xcode asset catalog lists.
Needs Pillow (pip install pillow).
"""

import json
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
MASTER = ROOT / "assets" / "icons" / "iOS" / "iTunesArtwork@2x.png"
ICONSET = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
STORE_ICON = ROOT / "assets" / "store" / "ios" / "app-store-icon-1024.png"

# The tile's cream just inside its edge, sampled from the master.
CREAM = (253, 247, 239)
# Grow the art so the old tile edge reaches the canvas edge and iOS's own
# corner mask.
ZOOM = 1.12


def full_bleed_master() -> Image.Image:
    art = Image.open(MASTER).convert("RGBA")
    size = art.size[0]
    grown = round(size * ZOOM)
    art = art.resize((grown, grown), Image.LANCZOS)
    offset = (size - grown) // 2
    # Pull the blend inside the tile's lighter rim and feather it, so no seam
    # shows where the tile used to end.
    mask = art.getchannel("A").filter(ImageFilter.MinFilter(15)).filter(ImageFilter.GaussianBlur(8))
    canvas = Image.new("RGB", (size, size), CREAM)
    canvas.paste(art.convert("RGB"), (offset, offset), mask)
    return canvas


def main() -> None:
    master = full_bleed_master()
    STORE_ICON.parent.mkdir(parents=True, exist_ok=True)
    master.save(STORE_ICON, optimize=True)
    print(f"{STORE_ICON.relative_to(ROOT)}  1024x1024 RGB")

    contents = json.loads((ICONSET / "Contents.json").read_text(encoding="utf-8"))
    written = set()
    for image in contents["images"]:
        name = image["filename"]
        if name in written:
            continue
        points = float(image["size"].split("x")[0])
        pixels = round(points * int(image["scale"].rstrip("x")))
        icon = master if pixels == master.size[0] else master.resize((pixels, pixels), Image.LANCZOS)
        icon.save(ICONSET / name, optimize=True)
        written.add(name)
        print(f"{name}  {pixels}x{pixels} RGB")


if __name__ == "__main__":
    main()
