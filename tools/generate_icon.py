"""Generate 简账 app icons (素纸朱印: warm paper, ink Kaiti 简, vermilion 账 seal).

Run with:
    python tools/generate_icon.py
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
PAPER = (244, 243, 238, 255)   # #F4F3EE
LINE = (220, 224, 215, 255)    # #DCE0D7
INK = (32, 37, 32, 255)        # #202520
SEAL = (168, 50, 40, 255)      # #A83228

FONT_CANDIDATES = [
    Path(r"C:\Windows\Fonts\STKAITI.TTF"),
    Path(r"C:\Windows\Fonts\simkai.ttf"),
    Path(r"C:\Windows\Fonts\STSONG.TTF"),
    Path(r"C:\Windows\Fonts\msyhbd.ttc"),
]


def pick_font() -> Path:
    for candidate in FONT_CANDIDATES:
        if candidate.exists():
            return candidate
    raise FileNotFoundError("No usable Chinese font found in C:\\Windows\\Fonts")


FONT_PATH = pick_font()


def render_glyph(text: str, font_size: int, color: tuple[int, int, int, int]) -> Image.Image:
    font = ImageFont.truetype(str(FONT_PATH), font_size)
    bbox = font.getbbox(text)
    glyph = Image.new(
        "RGBA",
        (max(1, bbox[2] - bbox[0]), max(1, bbox[3] - bbox[1])),
        (0, 0, 0, 0),
    )
    ImageDraw.Draw(glyph).text((-bbox[0], -bbox[1]), text, font=font, fill=color)
    return glyph


def paste_centered(
    base: Image.Image,
    layer: Image.Image,
    cx_ratio: float = 0.5,
    cy_ratio: float = 0.5,
) -> None:
    x = int(round(base.width * cx_ratio - layer.width / 2))
    y = int(round(base.height * cy_ratio - layer.height / 2))
    base.alpha_composite(layer, (x, y))


def draw_mark_on_canvas(
    canvas: Image.Image,
    *,
    scale_ratio: float,
    draw_border: bool,
) -> None:
    """Draw 简 + bottom-right vermilion 账 seal on a high-res square canvas."""
    s = canvas.width
    draw = ImageDraw.Draw(canvas)

    if draw_border:
        inset = int(round(s * 0.08))
        radius = int(round(s * 0.18))
        stroke = max(1, int(round(s * 0.017)))
        draw.rounded_rectangle(
            (inset, inset, s - 1 - inset, s - 1 - inset),
            radius=radius,
            outline=LINE,
            width=stroke,
        )

    # 墨色楷体「简」（略偏左上，为右下朱砂方印留出呼吸空间）
    glyph_font_size = int(round(s * 0.58 * scale_ratio))
    glyph = render_glyph("简", glyph_font_size, INK)
    paste_centered(canvas, glyph, cx_ratio=0.5 - 0.045 * scale_ratio, cy_ratio=0.48)

    # 右下角朱砂方印「账」
    seal_size = int(round(s * 0.175 * scale_ratio))
    seal_cx = 0.5 + 0.25 * scale_ratio
    seal_cy = 0.5 + 0.22 * scale_ratio
    x0 = int(round(s * seal_cx - seal_size / 2))
    y0 = int(round(s * seal_cy - seal_size / 2))
    x1 = x0 + seal_size
    y1 = y0 + seal_size
    seal_radius = max(2, int(round(seal_size * 0.16)))

    seal_img = Image.new("RGBA", (seal_size, seal_size), (0, 0, 0, 0))
    seal_draw = ImageDraw.Draw(seal_img)
    seal_draw.rounded_rectangle(
        (0, 0, seal_size - 1, seal_size - 1),
        radius=seal_radius,
        fill=SEAL,
    )
    # 细微宣纸白内框增强传统印章质感
    if seal_size >= 24:
        inner_pad = max(2, int(round(seal_size * 0.1)))
        seal_draw.rounded_rectangle(
            (inner_pad, inner_pad, seal_size - 1 - inner_pad, seal_size - 1 - inner_pad),
            radius=max(1, int(round(seal_radius * 0.65))),
            outline=(244, 243, 238, 120),
            width=max(1, int(round(seal_size * 0.03))),
        )
    seal_glyph = render_glyph("账", int(round(seal_size * 0.64)), PAPER)
    paste_centered(seal_img, seal_glyph, cx_ratio=0.5, cy_ratio=0.5)
    canvas.alpha_composite(seal_img, (x0, y0))


def build_full_icon(size: int, rounded: bool = True) -> Image.Image:
    ss = 4 if size <= 512 else 2
    hi = size * ss
    canvas = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas)
    if rounded:
        draw.rounded_rectangle(
            (0, 0, hi - 1, hi - 1),
            radius=int(round(hi * 0.22)),
            fill=PAPER,
        )
    else:
        draw.rectangle((0, 0, hi - 1, hi - 1), fill=PAPER)
    draw_mark_on_canvas(canvas, scale_ratio=1.0, draw_border=True)
    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def build_adaptive_foreground(size: int) -> Image.Image:
    """Adaptive icon foreground: keep entire mark comfortably inside 62% safe zone."""
    ss = 4 if size <= 432 else 2
    hi = size * ss
    canvas = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    draw_mark_on_canvas(canvas, scale_ratio=0.66, draw_border=False)
    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def main() -> None:
    branding = ROOT / "assets" / "branding"
    branding.mkdir(parents=True, exist_ok=True)

    master = build_full_icon(1024, rounded=True)
    master.save(branding / "app_icon_1024.png")

    fg_master = build_adaptive_foreground(432)
    fg_master.save(branding / "app_icon_foreground_432.png")

    android = ROOT / "android" / "app" / "src" / "main" / "res"
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, size in densities.items():
        target = android / folder
        target.mkdir(parents=True, exist_ok=True)
        build_full_icon(size, rounded=True).save(target / "ic_launcher.png")

    foreground_sizes = {
        "mipmap-mdpi": 108,
        "mipmap-hdpi": 162,
        "mipmap-xhdpi": 216,
        "mipmap-xxhdpi": 324,
        "mipmap-xxxhdpi": 432,
    }
    for folder, size in foreground_sizes.items():
        target = android / folder
        target.mkdir(parents=True, exist_ok=True)
        build_adaptive_foreground(size).save(target / "ic_launcher_foreground.png")

    windows = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
    master.save(
        windows,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )

    print("font:", FONT_PATH)
    print("branding:", branding)
    print("windows:", windows)
    print("android:", android)


if __name__ == "__main__":
    main()
