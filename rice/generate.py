#!/usr/bin/env python3
"""Turn palettes.json into Plasma global themes, Konsole themes and wallpapers.

Usage: generate.py OUT_DIR [--size WIDTHxHEIGHT] [--only SLUG]
"""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ID_PREFIX = "io.github.aurora_rice."
AUTHORS = [{"Name": "aurora-rice"}]


def rgb(value):
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def mix(a, b, amount):
    """Blend two colours; amount=0 gives a, amount=1 gives b."""
    return tuple(round(x + (y - x) * amount) for x, y in zip(a, b))


def csv(colour):
    return ",".join(map(str, colour))


def luminance(colour):
    channels = [c / 255 for c in colour]
    channels = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]


def contrast(a, b):
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def write_json(path, data):
    write(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def ini(sections):
    lines = []
    for header, values in sections:
        lines.append(f"[{header}]")
        lines += [f"{key}={value}" for key, value in values.items()]
        lines.append("")
    return "\n".join(lines)


# --- Colours -----------------------------------------------------------------


def on_accent(p):
    """Text colour for accent backgrounds: whichever end of the palette reads best."""
    options = [rgb(p["dim"]), rgb(p["fg"]), rgb(p["bg"])]
    return max(options, key=lambda c: contrast(c, rgb(p["accent"])))


def colour_set(p, background, alternate, foreground=None):
    fg = foreground or rgb(p["fg"])
    return {
        "BackgroundAlternate": csv(alternate),
        "BackgroundNormal": csv(background),
        "DecorationFocus": csv(rgb(p["accent"])),
        "DecorationHover": csv(rgb(p["accent"])),
        "ForegroundActive": csv(rgb(p["accent"])),
        "ForegroundInactive": csv(rgb(p["muted"])),
        "ForegroundLink": csv(rgb(p["blue"])),
        "ForegroundNegative": csv(rgb(p["red"])),
        "ForegroundNeutral": csv(rgb(p["orange"])),
        "ForegroundNormal": csv(fg),
        "ForegroundPositive": csv(rgb(p["green"])),
        "ForegroundVisited": csv(rgb(p["magenta"])),
    }


def colour_scheme(p):
    dim, bg, surface, fg = (rgb(p[k]) for k in ("dim", "bg", "surface", "fg"))
    accent, text = rgb(p["accent"]), on_accent(p)

    selection = colour_set(p, accent, mix(accent, bg, 0.3), text)
    for key in selection:
        if key.startswith("Foreground"):
            selection[key] = csv(text)

    effects = {
        "ColorAmount": 0, "ColorEffect": 0,
        "ContrastAmount": 0.65, "ContrastEffect": 1,
        "IntensityAmount": 0.1, "IntensityEffect": 2,
        "Color": csv(rgb(p["border"])),
    }
    inactive = {
        "ChangeSelectionColor": "true", "Enable": "false",
        "ColorAmount": 0.025, "ColorEffect": 2,
        "ContrastAmount": 0.1, "ContrastEffect": 2,
        "IntensityAmount": 0, "IntensityEffect": 0,
        "Color": csv(rgb(p["muted"])),
    }
    return ini([
        ("ColorEffects:Disabled", effects),
        ("ColorEffects:Inactive", inactive),
        ("Colors:Button", colour_set(p, surface, mix(surface, accent, 0.25))),
        ("Colors:Complementary", colour_set(p, dim, bg)),
        ("Colors:Header", colour_set(p, dim, bg)),
        ("Colors:Header][Inactive", colour_set(p, bg, dim)),
        ("Colors:Selection", selection),
        ("Colors:Tooltip", colour_set(p, dim, bg)),
        ("Colors:View", colour_set(p, bg, mix(bg, surface, 0.4))),
        ("Colors:Window", colour_set(p, dim, bg)),
        ("General", {"ColorScheme": scheme_id(p), "Name": p["name"], "shadeSortColumn": "true"}),
        ("KDE", {"contrast": 4}),
        ("WM", {
            "activeBackground": csv(dim), "activeBlend": csv(fg), "activeForeground": csv(fg),
            "inactiveBackground": csv(bg), "inactiveBlend": csv(rgb(p["muted"])),
            "inactiveForeground": csv(rgb(p["muted"])),
        }),
    ])


def scheme_id(p):
    return "Rice" + "".join(part.capitalize() for part in p["slug"].split("-"))


def check_contrast(p):
    pairs = {
        "text": (rgb(p["fg"]), rgb(p["bg"]), 4.5),
        "text on buttons": (rgb(p["fg"]), rgb(p["surface"]), 4.5),
        "muted text": (rgb(p["muted"]), rgb(p["bg"]), 3.0),
        "selected text": (on_accent(p), rgb(p["accent"]), 4.5),
    }
    for label, (front, back, minimum) in pairs.items():
        ratio = contrast(front, back)
        if ratio < minimum:
            raise SystemExit(f"{p['name']}: {label} contrast is {ratio:.2f}, needs {minimum}")


# --- Konsole -----------------------------------------------------------------


def konsole(p, out):
    fg, bg = rgb(p["fg"]), rgb(p["bg"])
    light = p["variant"] == "light"
    black, white = (rgb(p["fg"]), rgb(p["border"])) if light else (rgb(p["border"]), rgb(p["fg"]))
    ansi = [black] + [rgb(p[c]) for c in ("red", "green", "yellow", "blue", "magenta", "cyan")] + [white]
    target = (0, 0, 0) if light else (255, 255, 255)

    sections = [
        ("General", {"Description": p["name"], "Opacity": 0.92, "Blur": "true", "Wallpaper": ""}),
        ("Background", {"Color": csv(bg)}),
        ("BackgroundIntense", {"Color": csv(rgb(p["surface"]))}),
        ("Foreground", {"Color": csv(fg)}),
        ("ForegroundIntense", {"Color": csv(fg), "Bold": "true"}),
    ]
    for index, colour in enumerate(ansi):
        sections.append((f"Color{index}", {"Color": csv(colour)}))
        intense = rgb(p["muted"]) if index == 0 else mix(colour, target, 0.18)
        sections.append((f"Color{index}Intense", {"Color": csv(intense)}))

    directory = out / "usr/share/konsole"
    write(directory / f"{scheme_id(p)}.colorscheme", ini(sections))
    write(directory / f"{scheme_id(p)}.profile", ini([
        ("Appearance", {
            "ColorScheme": scheme_id(p),
            "Font": "JetBrains Mono,11,-1,5,400,0,0,0,0,0,0,0,0,0,0,1",
        }),
        ("General", {"Name": p["name"], "Parent": "FALLBACK/", "TerminalMargin": 10}),
        ("Scrolling", {"HistoryMode": 2}),
    ]))


# --- Wallpapers --------------------------------------------------------------


def smooth_noise(rng, length, octaves, roughness=0.5):
    """1D fractal noise in roughly [-1, 1]."""
    x = np.linspace(0, 1, length, dtype=np.float32)
    total, amplitude, norm = np.zeros(length, np.float32), 1.0, 0.0
    for frequency in octaves:
        knots = rng.uniform(-1, 1, frequency + 2).astype(np.float32)
        position = x * frequency
        cell = position.astype(int)
        t = position - cell
        t = t * t * (3 - 2 * t)
        total += amplitude * (knots[cell] * (1 - t) + knots[cell + 1] * t)
        norm += amplitude
        amplitude *= roughness
    return total / norm


def finish(pixels, rng):
    """Add dither, which hides banding, and convert to an image."""
    pixels = pixels + rng.normal(0, 0.9, (*pixels.shape[:2], 1)).astype(np.float32)
    return Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8))


def retro_ground(p, sky, colour, xx, yy, aspect, height, rng):
    """Striped sun over a neon perspective grid."""
    horizon, radius, cy = 0.62, 0.27, 0.45
    distance = np.sqrt(((xx - 0.5) * aspect) ** 2 + (yy - cy) ** 2)
    glow = np.exp(-np.clip(distance - radius, 0, None) / 0.12)[..., None] * 0.45
    sky += (colour["accent"] - sky) * glow
    depth = np.clip((yy - (cy - radius)) / (2 * radius), 0, 1)
    stripes = np.where(depth > 0.42, (depth * 13) % 1 > (depth - 0.42) * 1.05, True)
    disc = (np.clip((radius - distance) * height / 1.5, 0, 1) * stripes)[..., None]
    shade = np.clip(depth * 1.35, 0, 1)[..., None]
    sky += (colour["accent2"] * (1 - shade) + colour["accent"] * shade - sky) * disc

    below = np.clip((yy - horizon) * height, 0, 1)[..., None]
    sky += (colour["dim"] * 0.8 - sky) * below
    near = np.clip((yy - horizon) / (1 - horizon), 1e-3, 1)
    # Lines are kept a constant pixel width by dividing by the local cell size
    row = 0.9 / near
    column = (xx - 0.5) * aspect * 5.5 / near
    row_step = 0.9 / near**2 / (height * (1 - horizon))
    column_step = 5.5 / near / height
    lines = np.zeros_like(sky[..., 0])
    for value, step in ((row, row_step), (column, column_step)):
        offset = np.abs(value - np.round(value)) / step
        thickness = height / 1080 * 1.1
        fade = np.clip(0.45 / step / 6, 0, 1)
        lines = np.maximum(lines, (np.exp(-((offset / thickness) ** 2)) + 0.35 * np.exp(-offset / (thickness * 5))) * fade)
    lines = np.clip(lines, 0, 1)[..., None] * below * np.clip(near * 3, 0.25, 0.9)[..., None]
    sky += (colour["accent"] - sky) * lines
    edge = np.exp(-np.abs(yy - horizon) / 0.004)[..., None]
    sky += (colour["cyan"] - sky) * edge * 0.8
    return finish(sky, rng)


def wallpaper(p, width, height):
    rng = np.random.default_rng(p["seed"])
    light = p["variant"] == "light"
    colour = {k: np.array(rgb(v), np.float32) for k, v in p.items() if isinstance(v, str) and v.startswith("#")}
    yy = np.linspace(0, 1, height, dtype=np.float32)[:, None]
    xx = np.linspace(0, 1, width, dtype=np.float32)[None, :]
    aspect = width / height

    top = colour["bg"] if light else colour["dim"] * 0.75
    horizon = colour["accent"] * (0.30 if light else 0.38) + colour["bg"] * (0.70 if light else 0.62)
    blend = np.clip(yy / 0.72, 0, 1) ** 1.7
    sky = (top * (1 - blend[..., None]) + horizon * blend[..., None]) * np.ones((1, width, 1), np.float32)

    if not light:
        count = 900
        sx, sy = rng.uniform(0, width, count), rng.uniform(0, height * 0.6, count)
        brightness = rng.power(0.35, count) * (1 - sy / (height * 0.65))
        radius = max(1, round(height / 1500))
        for x, y, b in zip(sx.astype(int), sy.astype(int), brightness):
            patch = sky[y : y + radius, x : x + radius]
            patch += (colour["fg"] - patch) * b * 0.9

    if p["scene"] == "aurora":
        for index, key in enumerate(("accent", "accent2", "cyan")):
            base = 0.43 - index * 0.085 + 0.10 * smooth_noise(rng, width, (2, 5, 11))[None, :]
            rays = 0.62 + 0.38 * smooth_noise(rng, width, (24, 70, 160), 0.7)[None, :]
            envelope = np.clip(0.65 + 0.8 * smooth_noise(rng, width, (2, 4))[None, :], 0, 1)
            distance = base - yy
            curtain = np.where(distance > 0, np.exp(-distance / 0.15), np.exp(distance / 0.018))
            strength = (curtain * rays * envelope * (0.62 - index * 0.12))[..., None]
            sky += (colour[key] - sky) * np.clip(strength, 0, 1)
    elif p["scene"] == "moon":
        cx, cy, r = 0.68, 0.36, 0.105
        distance = np.sqrt(((xx - cx) * aspect) ** 2 + (yy - cy) ** 2)
        glow = np.exp(-np.clip(distance - r, 0, None) / 0.17)[..., None] * (0.35 if light else 0.42)
        sky += (colour["accent2"] - sky) * glow
        disc = np.clip((r - distance) * height / 1.5, 0, 1)[..., None]
        shade = np.clip((yy - (cy - r)) / (2 * r), 0, 1)[..., None]
        sky += (colour["accent2"] * (1 - shade) + colour["accent"] * shade - sky) * disc

    if p["scene"] == "retro":
        return retro_ground(p, sky, colour, xx, yy, aspect, height, rng)

    layers = 6
    far = horizon * 0.72 + colour["accent"] * 0.28
    near = colour["accent"] * 0.62 + colour["fg"] * 0.38 if light else colour["dim"] * 0.62
    rows = yy * height
    for index in range(layers):
        t = index / (layers - 1)
        octaves = [2 + index, 6 + index * 2, 15, 37, 90, 210]
        ridge = 0.60 + 0.30 * t**1.15 + (0.105 - 0.035 * t) * smooth_noise(rng, width, octaves, 0.48)
        edge = ridge[None, :] * height
        body = far * (1 - t**0.8) + near * t**0.8
        mist = np.clip((yy - ridge[None, :]) / 0.20, 0, 1)[..., None] * (1 - t) * 0.55
        layer = body * (1 - mist) + horizon * mist
        mask = np.clip(rows - edge, 0, 1)[..., None]
        sky += (layer - sky) * mask

    return finish(sky, rng)


def preview(p, picture):
    """Small mock desktop shown in System Settings > Global Theme."""
    image = picture.resize((1200, 675), Image.LANCZOS)
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 1200, 26), fill=rgb(p["dim"]))
    draw.rounded_rectangle((570, 10, 630, 16), 3, fill=rgb(p["fg"]))
    draw.rounded_rectangle((250, 120, 950, 520), 14, fill=rgb(p["bg"]), outline=rgb(p["border"]), width=2)
    draw.rounded_rectangle((250, 120, 950, 160), 14, fill=rgb(p["dim"]))
    draw.rectangle((251, 146, 949, 160), fill=rgb(p["dim"]))
    draw.rectangle((252, 160, 420, 505), fill=rgb(p["dim"]))
    for i, key in enumerate(("red", "yellow", "green")):
        draw.ellipse((900 - i * 24, 133, 914 - i * 24, 147), fill=rgb(p[key]))
    draw.rounded_rectangle((264, 180, 408, 206), 6, fill=rgb(p["accent"]))
    for i in range(6):
        draw.rounded_rectangle((276, 226 + i * 32, 380 - i % 3 * 18, 236 + i * 32), 5, fill=rgb(p["muted"]))
    for i, key in enumerate(("red", "orange", "yellow", "green", "cyan", "blue", "magenta", "accent")):
        x, y = 450 + i % 4 * 122, 190 + i // 4 * 130
        draw.rounded_rectangle((x, y, x + 96, y + 70), 10, fill=rgb(p[key]))
        draw.rounded_rectangle((x + 14, y + 84, x + 82, y + 92), 4, fill=rgb(p["fg"]))
    draw.rounded_rectangle((420, 602, 780, 660), 18, fill=rgb(p["dim"]))
    for i, key in enumerate(("accent", "blue", "green", "yellow", "red", "magenta")):
        draw.rounded_rectangle((440 + i * 56, 612, 478 + i * 56, 650), 10, fill=rgb(p[key]))
    return image


# --- Packages ----------------------------------------------------------------


def global_theme(p, out, picture):
    theme_id = ID_PREFIX + p["slug"]
    root = out / "usr/share/plasma/look-and-feel" / theme_id
    picture_path = f"/usr/share/wallpapers/{scheme_id(p)}/contents/images/{picture.width}x{picture.height}.jpg"
    dark = p["variant"] == "dark"

    write_json(root / "metadata.json", {
        "KPackageStructure": "Plasma/LookAndFeel",
        "KPlugin": {
            "Authors": AUTHORS, "Description": f"{p['name']} for Aurora", "Id": theme_id,
            "License": "Apache-2.0", "Name": p["name"], "Version": "1.0",
        },
        "X-Plasma-APIVersion": "2",
    })
    write(root / "contents/defaults", ini([
        ("kdeglobals][KDE", {"widgetStyle": "Breeze"}),
        ("kdeglobals][General", {"ColorScheme": scheme_id(p)}),
        ("kdeglobals][Icons", {"Theme": f"{scheme_id(p)}-Icons"}),
        ("plasmarc][Theme", {"name": "default"}),
        ("Wallpaper", {"Image": scheme_id(p)}),
        ("kcminputrc][Mouse", {"cursorTheme": "breeze_cursors" if dark else "Breeze_Light"}),
        ("kwinrc][WindowSwitcher", {"LayoutName": "org.kde.breeze.desktop"}),
        ("kwinrc][DesktopSwitcher", {"LayoutName": "org.kde.breeze.desktop"}),
        ("kwinrc][org.kde.kdecoration2", {"library": "org.kde.breeze", "theme": "Breeze"}),
        ("ksplashrc][KSplash", {"Theme": "dev.getaurora.aurora.desktop"}),
    ]))
    write(root / "contents/layouts/org.kde.plasma.desktop-layout.js",
          (HERE / "files/usr/share/aurora-rice/layouts/dock.js").read_text(encoding="utf-8"))
    write(root / "contents/plasmoidsetupscripts/org.kde.plasma.folder.js",
          "applet.wallpaperPlugin = 'org.kde.image'\n"
          'applet.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]\n'
          f'applet.writeConfig("Image", "file://{picture_path}")\n'
          "applet.reloadConfig()\n")

    mock = preview(p, picture)
    previews = root / "contents/previews"
    previews.mkdir(parents=True)
    mock.resize((600, 337), Image.LANCZOS).save(previews / "preview.png", optimize=True)
    mock.save(previews / "fullscreenpreview.jpg", quality=88)

    package = out / "usr/share/wallpapers" / scheme_id(p)
    write_json(package / "metadata.json", {
        "KPlugin": {"Authors": AUTHORS, "Id": scheme_id(p), "License": "CC-BY-SA-4.0", "Name": p["name"]},
    })
    (package / "contents/images").mkdir(parents=True)
    picture.save(out / picture_path.lstrip("/"), quality=91, subsampling=0)
    return picture_path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--size", default="3840x2160")
    parser.add_argument("--only")
    args = parser.parse_args()
    width, height = map(int, args.size.split("x"))

    config = json.loads((HERE / "palettes.json").read_text(encoding="utf-8"))
    rows = []
    for p in config["themes"]:
        check_contrast(p)
        if args.only and p["slug"] != args.only:
            continue
        write(args.out / f"usr/share/color-schemes/{scheme_id(p)}.colors", colour_scheme(p))
        konsole(p, args.out)
        picture_path = global_theme(p, args.out, wallpaper(p, width, height))
        rows.append("\t".join((p["slug"], p["name"], p["variant"], ID_PREFIX + p["slug"],
                               scheme_id(p), p["folders"], picture_path)))
        print("generated", p["name"], flush=True)

    # Read by /usr/bin/rice and install.sh; the default theme comes first.
    rows.sort(key=lambda row: row.split("\t")[0] != config["default"])
    write(args.out / "usr/share/aurora-rice/themes.tsv", "\n".join(rows) + "\n")


if __name__ == "__main__":
    main()
