#!/usr/bin/env python3
"""Generate authentic skeuomorphic iOS 6 assets for Komari6:
1. Full-bleed metallic rackplate + Komari mascot medallion icons using official 118x120 MobileIcons mask/overlay/shadow (gloss=0.35 for rich crimson hair).
2. Exact-resolution Launch Images (320x480, 640x960, 640x1136) matching the brushed-silver & steel-blue UI chrome.
3. 4 crisp Alpha-mask UITabBarItem template icons (@1x 30x30, @2x 60x60).
"""
from pathlib import Path
from collections import deque
import math
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Resources"
KIT = Path(__file__).resolve().parent / "ios6_icon_kit"
SRC_ICON = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset" / "Icon-App-1024x1024@1x.png"


def make_master_icon(size: int = 1024) -> Image.Image:
    """Use the clean original white-background Komari icon directly without extra frame/rivets/LED."""
    src = Image.open(SRC_ICON).convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    bg = Image.new("RGBA", (size, size), (255, 255, 255, 255))
    bg.paste(src, (0, 0), src)
    return bg.convert("RGB")


def composite_ios6_icon(master: Image.Image, target_w: int, target_h: int, gloss_opacity: float = 0.35) -> Image.Image:
    """Apply official iOS 6 MobileIcons 118x120 Mask, Overlay (reduced gloss for crimson), and Shadow."""
    mask_2x = Image.open(KIT / "AppIconMask@2x~iphone.png").convert("L")
    overlay_2x = Image.open(KIT / "AppIconOverlay@2x~iphone.png").convert("RGBA")
    shadow_2x = Image.open(KIT / "AppIconShadow@2x~iphone.png").convert("RGBA")

    canvas = Image.new("RGBA", (118, 120), (0, 0, 0, 0))
    body = master.resize((114, 114), Image.Resampling.LANCZOS).convert("RGBA")
    canvas.paste(body, (2, 1))

    if gloss_opacity < 0.999:
        r, g, b, a = overlay_2x.split()
        a = a.point(lambda v: int(v * gloss_opacity))
        overlay_2x = Image.merge("RGBA", (r, g, b, a))

    canvas = Image.alpha_composite(canvas, overlay_2x)
    canvas.putalpha(mask_2x)
    final_2x = Image.alpha_composite(shadow_2x, canvas)
    if (target_w, target_h) == (118, 120):
        return final_2x
    return final_2x.resize((target_w, target_h), Image.Resampling.LANCZOS)


def make_small_icon(master: Image.Image, px_size: int, gloss_opacity: float = 0.45) -> Image.Image:
    """Generate Spotlight/Settings small rounded icon using masked & glossed body without shadow overflow."""
    masked_shadowed = composite_ios6_icon(master, 118, 120, gloss_opacity=gloss_opacity)
    body = masked_shadowed.crop((2, 1, 116, 115))
    return body.resize((px_size, px_size), Image.Resampling.LANCZOS)


def make_launch_image(w: int, h: int, scale: int) -> Image.Image:
    """Authentic iOS 6 skeleton launch screen matching our steel-blue navbar + silver canvas + dark tabbar."""
    img = Image.new("RGB", (w, h), (227, 231, 238))
    px = img.load()

    # Subtle silver brushed canvas
    for y in range(h):
        for x in range(w):
            v = ((x % 4) == 0) * 2
            px[x, y] = (226 + v, 230 + v, 237 + v)

    draw = ImageDraw.Draw(img)
    # Top steel-blue glossy navbar (0..44*scale because UILaunchImage sits below 20pt status bar)
    nav_h = 44 * scale
    for y in range(nav_h):
        t = y / max(1, nav_h - 1)
        if t < 0.5:
            u = t / 0.5
            r = int(106 + (74 - 106) * u)
            g = int(129 + (98 - 129) * u)
            b = int(156 + (125 - 156) * u)
        else:
            u = (t - 0.5) / 0.5
            r = int(56 + (45 - 56) * u)
            g = int(77 + (63 - 77) * u)
            b = int(101 + (84 - 101) * u)
        draw.line([(0, y), (w, y)], fill=(r, g, b))
    draw.line([(0, 0), (w, 0)], fill=(138, 158, 182))
    draw.line([(0, nav_h - 1), (w, nav_h - 1)], fill=(30, 42, 58))

    # Bottom classic dark glossy TabBar (49*scale)
    tab_h = 49 * scale
    tab_y = h - tab_h
    for y in range(tab_y, h):
        t = (y - tab_y) / max(1, tab_h - 1)
        c = int(54 - 22 * (t / 0.48)) if t < 0.48 else int(18 - 10 * ((t - 0.48) / 0.52))
        draw.line([(0, y), (w, y)], fill=(c, c + 1, c + 2))
    draw.line([(0, tab_y), (w, tab_y)], fill=(0, 0, 0))
    draw.line([(0, tab_y + 1), (w, tab_y + 1)], fill=(76, 80, 86))
    return img


def save_tab_icon(name: str, draw_fn) -> None:
    """Draw 240x240 supersampled alpha template and export @2x (60x60) & @1x (30x30)."""
    hi = Image.new("RGBA", (240, 240), (0, 0, 0, 0))
    draw_fn(hi, ImageDraw.Draw(hi, "RGBA"))
    hi.resize((60, 60), Image.Resampling.LANCZOS).save(RES / f"{name}@2x.png", format="PNG")
    hi.resize((30, 30), Image.Resampling.LANCZOS).save(RES / f"{name}.png", format="PNG")


def draw_tab_overview(img: Image.Image, d: ImageDraw.ImageDraw) -> None:
    # Symmetric precision tachometer/gauge silhouette (-220 deg to +40 deg)
    cx, cy = 120, 124
    r_out = 94
    d.ellipse([cx - r_out, cy - r_out, cx + r_out, cy + r_out], outline=(255, 255, 255, 255), width=20)
    # Symmetrically cut bottom opening (below +38 deg / -218 deg -> y > cy + 56)
    d.polygon([(cx - 102, cy + 56), (cx + 102, cy + 56), (cx + 102, 240), (cx - 102, 240)], fill=(0, 0, 0, 0))
    # Rounded bottom arc caps
    for deg in (148, 32):
        rad = math.radians(deg)
        kx = cx + math.cos(rad) * (r_out - 10)
        ky = cy + math.sin(rad) * (r_out - 10)
        d.ellipse([kx - 10, ky - 10, kx + 10, ky + 10], fill=(255, 255, 255, 255))
    # 7 symmetric ticks across 256 degrees (-218 to +38)
    for idx in range(7):
        deg = -212 + idx * (244 / 6.0)
        rad = math.radians(deg)
        x1, y1 = cx + math.cos(rad) * 56, cy + math.sin(rad) * 56
        x2, y2 = cx + math.cos(rad) * 76, cy + math.sin(rad) * 76
        d.line([x1, y1, x2, y2], fill=(255, 255, 255, 255), width=11)
    # Needle + hub
    d.line([cx, cy, cx + 46, cy - 42], fill=(255, 255, 255, 255), width=15)
    d.ellipse([cx - 18, cy - 18, cx + 18, cy + 18], fill=(255, 255, 255, 255))


def draw_tab_nodes(img: Image.Image, d: ImageDraw.ImageDraw) -> None:
    # 3-unit rackmount server stack with punched-out bays & LEDs
    for idx, y0 in enumerate([32, 96, 160]):
        d.rounded_rectangle([28, y0, 212, y0 + 48], radius=10, fill=(255, 255, 255, 255))
        # Punch out drive slot & LED hole
        d.rounded_rectangle([46, y0 + 17, 138, y0 + 31], radius=5, fill=(0, 0, 0, 0))
        d.ellipse([168, y0 + 14, 188, y0 + 34], fill=(0, 0, 0, 0))


def draw_tab_admin(img: Image.Image, d: ImageDraw.ImageDraw) -> None:
    # Console shield / terminal window with punched-out `>_`
    d.rounded_rectangle([28, 36, 212, 204], radius=22, fill=(255, 255, 255, 255))
    # Top title divider cut
    d.rectangle([38, 72, 202, 82], fill=(0, 0, 0, 0))
    # Prompt `>` and `_`
    d.line([58, 108, 98, 136, 58, 164], fill=(0, 0, 0, 0), width=18)
    d.rounded_rectangle([114, 152, 174, 170], radius=5, fill=(0, 0, 0, 0))


def draw_tab_settings(img: Image.Image, d: ImageDraw.ImageDraw) -> None:
    cx, cy = 120, 120
    outer_r, inner_r = 92, 70
    pts = []
    teeth = 8
    for i in range(teeth * 2):
        a0 = i * math.pi / teeth
        a1 = (i + 0.55) * math.pi / teeth
        r = outer_r if (i % 2 == 0) else inner_r
        pts.append((cx + math.cos(a0) * r, cy + math.sin(a0) * r))
        pts.append((cx + math.cos(a1) * r, cy + math.sin(a1) * r))
    d.polygon(pts, fill=(255, 255, 255, 255))
    d.ellipse([cx - 32, cy - 32, cx + 32, cy + 32], fill=(0, 0, 0, 0))


def main() -> None:
    RES.mkdir(parents=True, exist_ok=True)
    master = make_master_icon(1024)

    # Full-frame 118:120 icons matching MobileIcons.framework geometry
    icons = {
        "Icon.png": (59, 60),
        "Icon@2x.png": (118, 120),
        "Icon-72.png": (74, 76),
        "Icon-72@2x.png": (148, 152),
    }
    for name, (w, h) in icons.items():
        composite_ios6_icon(master, w, h, gloss_opacity=0.45).save(RES / name, format="PNG", optimize=True)
        print(f"Wrote {RES / name} ({w}x{h})")

    for name, sz in [("Icon-Small.png", 29), ("Icon-Small@2x.png", 58), ("Icon-Small-50.png", 50), ("Icon-Small-50@2x.png", 100)]:
        make_small_icon(master, sz, gloss_opacity=0.45).save(RES / name, format="PNG", optimize=True)
        print(f"Wrote {RES / name} ({sz}x{sz})")

    launches = [
        ("Default.png", 320, 480, 1),
        ("Default@2x.png", 640, 960, 2),
        ("Default-568h@2x.png", 640, 1136, 2),
    ]
    for name, w, h, sc in launches:
        make_launch_image(w, h, sc).save(RES / name, format="PNG", optimize=True)
        print(f"Wrote {RES / name} ({w}x{h})")

    save_tab_icon("tab_overview", draw_tab_overview)
    save_tab_icon("tab_nodes", draw_tab_nodes)
    save_tab_icon("tab_admin", draw_tab_admin)
    save_tab_icon("tab_settings", draw_tab_settings)
    print("Wrote 4 tab icon sets (@1x/@2x)")


if __name__ == "__main__":
    main()
