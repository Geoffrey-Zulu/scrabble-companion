"""Adds App Store captions to the raw screenshots.

    flutter test tool/store_screenshots/app_store_screenshots_test.dart
    python tool/store_screenshots/frame_screenshots.py

Reads  assets/store/ios/screenshots/raw/<size>/NN-name.png
Writes assets/store/ios/screenshots/<size>/NN-name.png   (captioned)
and flattens the raw files to RGB, because App Store Connect rejects
screenshots with an alpha channel. Needs Pillow (pip install pillow).
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SHOTS = ROOT / "assets" / "store" / "ios" / "screenshots"
FONTS = Path(__file__).resolve().parent / "fonts"

# Headline and one supporting line per screen. Keep headlines short: they
# must fit on one line at the 6.3" size.
CAPTIONS = {
    "01-score-sheet": ("Every score, every round", "Totals and the leader update as you play."),
    "02-add-score-blank": ("Keep track of blanks", "Mark which letter each blank stood for."),
    "03-turn-timer": ("A fair turn timer", "A chime at 10 seconds. Screen stays on."),
    "04-dictionary": ("Settle word arguments", "Check any word, with its meaning. Offline."),
    "05-tiles-left": ("Know what's left", "Tiles in the bag and letters still to come."),
    "06-end-game": ("End-game scoring, done", "Enter leftover tiles; every score adjusts."),
    "07-home-dark": ("Light or dark", "Everything for game night in one place."),
}

LIGHT = {"bg": "#F5E4DB", "ink": "#141413", "muted": "#5C5A52", "edge": "#E8E6DC"}
DARK = {"bg": "#0E0D0B", "ink": "#F4F2EB", "muted": "#A29F96", "edge": "#2E2B26"}


def font(weight: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTS / f"Inter-{weight}.ttf"), size)


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius, fill=255)
    return mask


def frame(raw: Image.Image, headline: str, sub: str, theme: dict) -> Image.Image:
    w, h = raw.size
    u = w / 1320  # layout unit: 1.0 at the 6.9" width
    canvas = Image.new("RGB", (w, h), theme["bg"])
    draw = ImageDraw.Draw(canvas)

    head_font = font("Bold", round(84 * u))
    sub_font = font("Regular", round(46 * u))
    top = round(150 * u)
    draw.text((w / 2, top), headline, font=head_font, fill=theme["ink"], anchor="ma")
    draw.text((w / 2, top + round(122 * u)), sub, font=sub_font, fill=theme["muted"], anchor="ma")
    for text, f in ((headline, head_font), (sub, sub_font)):
        width = draw.textlength(text, font=f)
        if width > w - 80 * u:
            raise SystemExit(f"Caption too wide for {w}px: {text!r} ({width:.0f}px)")

    # The phone screen, scaled down, with rounded corners and a soft shadow.
    scale = 0.80
    sw, sh = round(w * scale), round(h * scale)
    screen = raw.resize((sw, sh), Image.LANCZOS)
    radius = round(sw * 0.125)
    x, y = (w - sw) // 2, h - sh - round(70 * u)

    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (x, y + round(18 * u), x + sw, y + sh + round(18 * u)), radius, fill=(0, 0, 0, 70)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(round(36 * u)))
    canvas.paste(shadow, (0, 0), shadow)
    canvas.paste(screen, (x, y), rounded_mask((sw, sh), radius))
    ImageDraw.Draw(canvas).rounded_rectangle(
        (x, y, x + sw - 1, y + sh - 1), radius, outline=theme["edge"], width=max(2, round(3 * u))
    )
    return canvas


def main() -> None:
    raw_root = SHOTS / "raw"
    devices = sorted(p for p in raw_root.iterdir() if p.is_dir())
    if not devices:
        raise SystemExit(f"No raw screenshots in {raw_root}. Run the flutter test first.")
    for device in devices:
        out_dir = SHOTS / device.name
        out_dir.mkdir(parents=True, exist_ok=True)
        for raw_path in sorted(device.glob("*.png")):
            raw = Image.open(raw_path).convert("RGB")
            raw.save(raw_path, optimize=True)  # flatten: no alpha for Apple
            caption = CAPTIONS.get(raw_path.stem)
            if caption is None:
                print(f"skip (no caption): {raw_path.name}")
                continue
            theme = DARK if raw_path.stem.endswith("-dark") else LIGHT
            framed = frame(raw, *caption, theme)
            framed.save(out_dir / raw_path.name, optimize=True)
            print(f"{device.name}/{raw_path.name}  {framed.size[0]}x{framed.size[1]}")


if __name__ == "__main__":
    main()
