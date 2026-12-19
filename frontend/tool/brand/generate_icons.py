#!/usr/bin/env python3
"""Generate every CeraFlaw app icon and splash image from one vector design.

The mark: a porcelain tile with a hairline crack, framed by camera
viewfinder brackets, on a steel-navy field. It reads as "tile inspection"
down to a 16 px favicon.

Run from frontend/:
    python3 tool/brand/generate_icons.py

Needs: rsvg-convert (brew install librsvg) and, on macOS, iconutil.
Writes the master SVGs next to this script and the PNG/ICNS/ICO files into
the platform folders and assets/.
"""

from __future__ import annotations

import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]  # frontend/
HERE = Path(__file__).resolve().parent

# Brand colours. Keep in sync with AppColors in lib/src/theme/app_theme.dart.
NAVY_TOP = "#24466E"
NAVY_BOTTOM = "#14263F"
PORCELAIN = "#F5F2EB"
CRACK = "#1B3556"
SCAN = "#5CC8FF"
# Solid launch-screen background (native splashes cannot draw a gradient).
SPLASH_BG = "#1C3657"


def mark_svg(*, shape: str) -> str:
    """Return the mark as SVG on a 1024 canvas.

    shape:
      "full"    full-bleed square (iOS, maskable/adaptive icons; OS masks it)
      "rounded" rounded square filling the canvas (Android legacy, web, Windows,
                in-app logo)
      "macos"   rounded square inset to the macOS icon grid (824 on 1024)
    """
    if shape == "macos":
        # Apple grid: 824x824 body, 100 px margin, ~185 px corner radius.
        scale, offset, bg_radius = 824 / 1024, 100, 230
    elif shape == "rounded":
        scale, offset, bg_radius = 1.0, 0, 224
    else:
        scale, offset, bg_radius = 1.0, 0, 0

    # Full-bleed and maskable icons keep the art inside the central 80 % safe
    # zone; shrink the content slightly there.
    content = 0.86 if shape == "full" else 1.0

    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{NAVY_TOP}"/>
      <stop offset="1" stop-color="{NAVY_BOTTOM}"/>
    </linearGradient>
    <linearGradient id="tile" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#FFFFFF"/>
      <stop offset="1" stop-color="{PORCELAIN}"/>
    </linearGradient>
  </defs>
  <g transform="translate({offset} {offset}) scale({scale})">
    <rect width="1024" height="1024" rx="{bg_radius}" fill="url(#bg)"/>
    <g transform="translate(512 512) scale({content}) translate(-512 -512)">
      <!-- Viewfinder brackets -->
      <g fill="none" stroke="{SCAN}" stroke-width="44" stroke-linecap="round" stroke-linejoin="round">
        <path d="M196 336 V244 a48 48 0 0 1 48 -48 H336"/>
        <path d="M688 196 H780 a48 48 0 0 1 48 48 V336"/>
        <path d="M828 688 V780 a48 48 0 0 1 -48 48 H688"/>
        <path d="M336 828 H244 a48 48 0 0 1 -48 -48 V688"/>
      </g>
      <!-- Porcelain tile -->
      <rect x="300" y="300" width="424" height="424" rx="52" fill="url(#tile)"/>
      <!-- Hairline crack from the top edge -->
      <path d="M478 300 L530 404 L482 474 L566 560 L540 620"
            fill="none" stroke="{CRACK}" stroke-width="22"
            stroke-linecap="round" stroke-linejoin="round"/>
    </g>
  </g>
</svg>
"""


def glyph_svg(*, pad: float = 0.0) -> str:
    """The mark's art (brackets, tile, crack) with no background, cropped to
    the art. [pad] adds transparent margin as a fraction of the art size."""
    lo, hi = 174, 850  # art bounds on the 1024 grid, stroke included
    span = hi - lo
    m = span * pad
    vb = f"{lo - m} {lo - m} {span + 2 * m} {span + 2 * m}"
    body = mark_svg(shape="rounded")
    art = body[body.index("<!-- Viewfinder brackets -->"):body.index("    </g>\n  </g>\n</svg>")]
    defs = body[body.index("<defs>"):body.index("</defs>") + len("</defs>")]
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
            f'viewBox="{vb}">\n  {defs}\n  {art}</svg>\n')


def render(svg: Path, out: Path, size: int) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(out), str(svg)],
        check=True,
    )


def write_ico(pngs: list[tuple[int, Path]], out: Path) -> None:
    """Write a Windows .ico that embeds PNG images (Vista+ format)."""
    datas = [(size, p.read_bytes()) for size, p in pngs]
    header = struct.pack("<HHH", 0, 1, len(datas))
    offset = 6 + 16 * len(datas)
    entries, blobs = b"", b""
    for size, data in datas:
        dim = 0 if size >= 256 else size
        entries += struct.pack("<BBBBHHII", dim, dim, 0, 0, 1, 32, len(data), offset)
        offset += len(data)
        blobs += data
    out.write_bytes(header + entries + blobs)


def remove_alpha(png: Path) -> None:
    """iOS rejects app icons with an alpha channel."""
    subprocess.run(
        ["sips", "-s", "format", "jpeg", str(png), "--out", str(png) + ".jpg"],
        check=True, capture_output=True,
    )
    subprocess.run(
        ["sips", "-s", "format", "png", str(png) + ".jpg", "--out", str(png)],
        check=True, capture_output=True,
    )
    Path(str(png) + ".jpg").unlink()


def main() -> int:
    if not shutil.which("rsvg-convert"):
        print("rsvg-convert not found: brew install librsvg", file=sys.stderr)
        return 1

    svgs = {}
    for shape in ("full", "rounded", "macos"):
        path = HERE / f"ceraflaw_mark_{shape}.svg"
        path.write_text(mark_svg(shape=shape))
        svgs[shape] = path

    glyph = HERE / "ceraflaw_glyph.svg"
    glyph.write_text(glyph_svg())
    # Android 12+ splash icon: 288 dp canvas, art inside the 192 dp circle.
    glyph_a12 = HERE / "ceraflaw_glyph_android12.svg"
    glyph_a12.write_text(glyph_svg(pad=0.62))

    # In-app logo (navigation rail, About) and launch-screen glyph.
    render(svgs["rounded"], ROOT / "assets/brand/ceraflaw_mark.png", 512)
    render(glyph, ROOT / "assets/brand/ceraflaw_glyph.png", 480)

    # Splash: Android (pre-12 bitmap at 160 dp, 12+ icon at 288 dp).
    res = ROOT / "android/app/src/main/res"
    for folder, scale in {
        "mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4,
    }.items():
        render(glyph, res / f"drawable-{folder}/splash_glyph.png", round(160 * scale))
        render(glyph_a12, res / f"drawable-{folder}/android12_splash.png",
               round(288 * scale))

    # Splash: iOS LaunchImage at 160 pt.
    launch = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    for name, scale in {"LaunchImage.png": 1, "LaunchImage@2x.png": 2,
                        "LaunchImage@3x.png": 3}.items():
        render(glyph, launch / name, 160 * scale)

    # Splash: Web (shown at 160 CSS px until Flutter paints).
    render(glyph, ROOT / "web/splash/ceraflaw_glyph.png", 320)

    # Web.
    render(svgs["rounded"], ROOT / "web/favicon.png", 64)
    render(svgs["rounded"], ROOT / "web/icons/Icon-192.png", 192)
    render(svgs["rounded"], ROOT / "web/icons/Icon-512.png", 512)
    render(svgs["full"], ROOT / "web/icons/Icon-maskable-192.png", 192)
    render(svgs["full"], ROOT / "web/icons/Icon-maskable-512.png", 512)

    # Android legacy launcher icons.
    for folder, size in {
        "mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192,
    }.items():
        render(svgs["rounded"],
               ROOT / f"android/app/src/main/res/mipmap-{folder}/ic_launcher.png",
               size)

    # iOS: full-bleed, opaque.
    ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for png in sorted(ios.glob("Icon-App-*.png")):
        # Icon-App-83.5x83.5@2x.png -> 83.5 * 2
        base, mult = png.stem.removeprefix("Icon-App-").split("@")
        size = round(float(base.split("x")[0]) * int(mult.rstrip("x")))
        render(svgs["full"], png, size)
        remove_alpha(png)

    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        # macOS .icns.
        if shutil.which("iconutil"):
            iconset = tmp / "app_icon.iconset"
            iconset.mkdir()
            for size in (16, 32, 128, 256, 512):
                render(svgs["macos"], iconset / f"icon_{size}x{size}.png", size)
                render(svgs["macos"], iconset / f"icon_{size}x{size}@2x.png", size * 2)
            subprocess.run(
                ["iconutil", "-c", "icns", str(iconset), "-o",
                 str(ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon.icns")],
                check=True,
            )
        else:
            print("iconutil not found: skipped macOS icon", file=sys.stderr)

        # Windows .ico.
        pngs = []
        for size in (16, 24, 32, 48, 64, 256):
            p = tmp / f"win_{size}.png"
            render(svgs["rounded"], p, size)
            pngs.append((size, p))
        write_ico(pngs, ROOT / "windows/runner/resources/app_icon.ico")

    print("Icons and splash images written.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
