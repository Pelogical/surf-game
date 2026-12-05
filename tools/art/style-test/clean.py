#!/usr/bin/env python3
"""Clean the SURF.EXE style-test-01 SpriteCook downloads into one-pixel art.

Run from the repository root with the git-ignored venv:

    python3 -m venv tools/art/style-test/.venv
    tools/art/style-test/.venv/bin/pip install pillow numpy proper-pixel-art
    tools/art/style-test/.venv/bin/python -I tools/art/style-test/clean.py

Reads art/style-test-01/raw/, writes clean/, preview/ (x4 nearest-neighbour),
palette.txt and checks.json. Only nearest-neighbour resampling is used anywhere.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "art/style-test-01"
RAW, CLEAN, PREVIEW = OUT / "raw", OUT / "clean", OUT / "preview"
PREVIEW_SCALE = 4

# Palette budget: the brief allows 48 colours in all. A palette built only from the
# backdrop and wave holds no skin, coral or hair, so the surfer and board get their
# own slots (deviation recorded in REPORT.md).
SCENE_COLOURS = 64  # median-cut candidates before merging
SPRITE_COLOURS = 32
NEAR_DUPLICATE = 6.0  # Lab distance below which two palette entries are merged

# Surfer scale: head measured 15 px (top of hair outline to chin) in the raw file.
# 7.5 heads standing = 112.5 px; the brief wants 76 px standing.
SURFER_HEAD_PX = 15
SURFER_SCALE = 76 / (7.5 * SURFER_HEAD_PX)

IMAGES = {
    # name: raw file, target size, geometry
    "01_backdrop": dict(raw="01_backdrop.png", target=(384, 150), crop=(0, 52, 384, 202)),
    "02_wave": dict(raw="02b_wave_retry.png", target=(195, 422), crop=(46, 40, 241, 462)),
    "02a_wave_try1": dict(raw="02_wave.png", target=(195, 422), crop=None, keep_true_size=True),
    # v3: layout guide + woodblock-style lip foam. Same crop as 02_wave, true size, no scaling.
    "02c_wave_v3": dict(raw="02c_wave_v3.png", target=(195, 422), crop=(46, 40, 241, 462)),
    "03_surfer": dict(raw="03_surfer.png", target=None, scale=SURFER_SCALE, alpha=True),
    "04_board": dict(raw="04_board.png", target=(80, 21), fit_bbox=True, alpha=True),
}


# ---------------------------------------------------------------- measuring

def unique_colours(a: np.ndarray) -> int:
    return len(np.unique(a.reshape(-1, a.shape[-1]), axis=0))


def grid_phase_test(img: Image.Image, factors=(2, 3, 4, 5, 6, 8)) -> dict:
    """Edge counts by column/row phase after a 24-colour quantise.

    An image enlarged by k has its colour edges on one phase of k only.
    Returns the max/mean ratio per factor; ~1.0 everywhere means one art pixel per pixel.
    """
    q = np.array(img.convert("RGB").quantize(24, dither=Image.Dither.NONE))
    col = (q[:, 1:] != q[:, :-1]).sum(0)
    row = (q[1:] != q[:-1]).sum(1)
    out = {}
    for f in factors:
        c = np.array([col[i::f].sum() for i in range(f)], float)
        r = np.array([row[i::f].sum() for i in range(f)], float)
        out[f] = round(float(max(c.max() / c.mean(), r.max() / r.mean())), 3)
    return out


def isolated_pixels(a: np.ndarray) -> int:
    """Opaque pixels with no 8-neighbour of the same colour."""
    return int(_isolated_mask(a).sum())


def _isolated_mask(a: np.ndarray) -> np.ndarray:
    h, w, _ = a.shape
    pad = np.zeros((h + 2, w + 2, 4), a.dtype)
    pad[1:-1, 1:-1] = a
    same = np.zeros((h, w), bool)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dy == dx == 0:
                continue
            nb = pad[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
            same |= (nb == a).all(-1)
    return (~same) & (a[..., 3] == 255)


# ---------------------------------------------------------------- colour

def _lab(rgb: np.ndarray) -> np.ndarray:
    c = rgb.astype(float) / 255.0
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def _median_cut(pixels: np.ndarray, n: int) -> np.ndarray:
    side = int(np.ceil(np.sqrt(len(pixels))))
    buf = np.zeros((side * side, 3), np.uint8)
    buf[: len(pixels)] = pixels
    buf[len(pixels):] = pixels[0]
    q = Image.fromarray(buf.reshape(side, side, 3)).quantize(n, method=Image.Quantize.MEDIANCUT,
                                                              dither=Image.Dither.NONE)
    pal = np.array(q.getpalette()[: n * 3], np.uint8).reshape(-1, 3)
    used = np.unique(np.array(q))
    return pal[used]


def build_palette(scene: list[np.ndarray], sprites: list[np.ndarray]) -> np.ndarray:
    sp = np.concatenate([a[..., :3].reshape(-1, 3) for a in scene])
    spr = np.concatenate([a[a[..., 3] == 255][:, :3] for a in sprites])
    pal = np.concatenate([_median_cut(sp, SCENE_COLOURS), _median_cut(spr, SPRITE_COLOURS)])
    # merge near-duplicates (keep the first, which is the scene entry)
    keep: list[int] = []
    lab = _lab(pal)
    for i in range(len(pal)):
        if all(np.linalg.norm(lab[i] - lab[j]) >= NEAR_DUPLICATE for j in keep):
            keep.append(i)
    pal = pal[keep]
    assert len(pal) <= 48, len(pal)
    return pal[np.argsort(_lab(pal)[:, 0])]


def map_to_palette(a: np.ndarray, pal: np.ndarray) -> np.ndarray:
    lab_pal = _lab(pal)
    lab = _lab(a[..., :3])
    d = ((lab[..., None, :] - lab_pal[None, None]) ** 2).sum(-1)
    out = a.copy()
    out[..., :3] = pal[d.argmin(-1)]
    out[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    out[out[..., 3] == 0] = 0
    return out


def remove_isolated(a: np.ndarray) -> np.ndarray:
    """Replace each isolated opaque pixel with the most common colour among its 8 neighbours."""
    a = a.copy()
    h, w, _ = a.shape
    ys, xs = np.nonzero(_isolated_mask(a))
    src = a.copy()
    for y, x in zip(ys, xs):
        nbs = [tuple(src[yy, xx]) for yy in range(max(0, y - 1), min(h, y + 2))
               for xx in range(max(0, x - 1), min(w, x + 2)) if (yy, xx) != (y, x)]
        nbs = [n for n in nbs if n[3] == 255] or nbs
        vals, counts = np.unique(np.array(nbs), axis=0, return_counts=True)
        a[y, x] = vals[counts.argmax()]
    return a


# ---------------------------------------------------------------- geometry

def nn_resize(img: Image.Image, size) -> Image.Image:
    return img.resize(size, Image.NEAREST)


def fit(name: str, spec: dict, img: Image.Image) -> Image.Image:
    if spec.get("crop"):
        img = img.crop(spec["crop"])
    if spec.get("scale"):
        bb = img.getbbox()
        img = img.crop(bb)
        img = nn_resize(img, (round(img.width * spec["scale"]), round(img.height * spec["scale"])))
    if spec.get("fit_bbox"):
        img = nn_resize(img.crop(img.getbbox()), spec["target"])
    return img


def sha12(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()[:12]


# ---------------------------------------------------------------- main

def main() -> None:
    for d in (CLEAN, PREVIEW):
        d.mkdir(parents=True, exist_ok=True)
    report: dict = {"surfer_scale": SURFER_SCALE, "images": {}}

    fitted = {}
    for name, spec in IMAGES.items():
        raw = Image.open(RAW / spec["raw"]).convert("RGBA")
        ra = np.array(raw)
        report["images"][name] = {
            "raw": f"raw/{spec['raw']}", "raw_sha12": sha12(RAW / spec["raw"]),
            "raw_size": list(raw.size), "raw_unique_colours": unique_colours(ra),
            "raw_alpha_values": int(len(np.unique(ra[..., 3]))),
            "grid_phase_ratio": grid_phase_test(raw),
        }
        fitted[name] = np.array(fit(name, spec, raw))

    pal = build_palette([fitted["01_backdrop"], fitted["02_wave"]],
                        [fitted["03_surfer"], fitted["04_board"]])
    (OUT / "palette.txt").write_text("".join(f"#{r:02X}{g:02X}{b:02X}\n" for r, g, b in pal))
    lab = _lab(pal)
    dists = [float(np.linalg.norm(lab[i] - lab[j])) for i in range(len(pal)) for j in range(i)]
    report["palette"] = {"count": int(len(pal)), "min_lab_distance": round(min(dists), 2)}
    pal_set = {tuple(c) for c in pal}

    for name, spec in IMAGES.items():
        mapped = map_to_palette(fitted[name], pal)
        iso_before = isolated_pixels(mapped)
        clean = remove_isolated(mapped)
        out = CLEAN / f"{name}.png"
        Image.fromarray(clean).save(out)
        prev = nn_resize(Image.fromarray(clean), (clean.shape[1] * PREVIEW_SCALE, clean.shape[0] * PREVIEW_SCALE))
        prev.save(PREVIEW / f"{name}_x4.png")

        opaque = clean[clean[..., 3] == 255][:, :3]
        used = {tuple(c) for c in np.unique(opaque, axis=0)}
        pa = np.array(prev)
        round_trip = np.array(nn_resize(nn_resize(prev, (clean.shape[1], clean.shape[0])), prev.size))
        half = Image.fromarray(clean)
        hw = (max(1, clean.shape[1] // 2), max(1, clean.shape[0] // 2))
        half_rt = np.array(nn_resize(nn_resize(half, hw), (clean.shape[1], clean.shape[0])))
        target = spec.get("target")
        r = report["images"][name]
        r.update({
            "clean": f"clean/{name}.png", "clean_sha12": sha12(out),
            "target_size": list(target) if target else None,
            "clean_size": [clean.shape[1], clean.shape[0]],
            "size_ok": (target is None) or (tuple(target) == (clean.shape[1], clean.shape[0])),
            "colours_used": len(used), "all_in_palette": used <= pal_set,
            "alpha_values": sorted(int(v) for v in np.unique(clean[..., 3])),
            "preview_round_trip_identical": bool((round_trip == pa).all()),
            "clean_half_round_trip_changed_frac": round(float((half_rt != clean).any(-1).mean()), 3),
            "isolated_pixels_before_cleanup": iso_before,
            "isolated_pixels": isolated_pixels(clean),
        })
        if clean[..., 3].min() == 0:
            ys, xs = np.nonzero(clean[..., 3])
            r["content_bbox_wh"] = [int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1)]

    (OUT / "checks.json").write_text(json.dumps(report, indent=2) + "\n")
    build_sheets()
    print(json.dumps(report, indent=1))


# ---------------------------------------------------------------- owner pictures

MOCKUP_SURFER_AT = {"02_wave": (40, 288), "02c_wave_v3": (31, 315)}  # surfer top-left per wave frame
MOCKUP_FRAMES = [("02c_wave_v3", "wave v3 (layout guide, woodblock foam)"), ("02_wave", "wave retry (previous)")]


def _frame(wave_name: str) -> Image.Image:
    wave = Image.open(CLEAN / f"{wave_name}.png").convert("RGBA")
    frame = Image.new("RGBA", (195, 422), (0, 0, 0, 255))
    frame.alpha_composite(wave, ((195 - wave.width) // 2, (422 - wave.height) // 2))
    frame.alpha_composite(Image.open(CLEAN / "03_surfer.png").convert("RGBA"), MOCKUP_SURFER_AT[wave_name])
    return frame


def build_sheets() -> None:
    # mockup: the 195 x 422 frames at x4, new wave beside the old one, on mid-grey
    frames = [(_frame(n), label) for n, label in MOCKUP_FRAMES]
    frames[0][0].save(OUT / "mockup_1x.png")
    pad, lab_h = 24, 20
    big = [(nn_resize(f, (195 * 4, 422 * 4)), label) for f, label in frames]
    mock = Image.new("RGBA", (pad + sum(b.width + pad for b, _ in big), pad + lab_h + 422 * 4 + pad),
                     (128, 128, 128, 255))
    d = ImageDraw.Draw(mock)
    x = pad
    for b, label in big:
        d.text((x, pad), label, fill=(255, 255, 255, 255))
        mock.alpha_composite(b, (x, pad + lab_h))
        x += b.width + pad
    mock.save(PREVIEW / "mockup.png")

    names = [("01_backdrop", "backdrop 384x150"), ("02c_wave_v3", "wave v3 195x422"),
             ("02_wave", "wave retry 195x422 (previous)"), ("03_surfer", "surfer"), ("04_board", "board 80x21"),
             ("02a_wave_try1", "wave try 1, not used (true size)")]
    tiles = [(Image.open(CLEAN / f"{n}.png").convert("RGBA"), label) for n, label in names]
    tiles = [(nn_resize(t, (t.width * 4, t.height * 4)), label) for t, label in tiles]
    # row 1: backdrop, surfer, board; row 2: v3 wave, retry wave, try-1 wave
    row1 = [tiles[0], tiles[3], tiles[4]]
    row2 = [tiles[1], tiles[2], tiles[5]]
    rw = lambda row: sum(t.width for t, _ in row) + pad * (len(row) - 1)
    w = max(rw(row1), rw(row2)) + 2 * pad
    h1 = lab_h + max(t.height for t, _ in row1)
    h = pad + h1 + pad + lab_h + max(t.height for t, _ in row2) + pad
    sheet = Image.new("RGBA", (w, h), (128, 128, 128, 255))
    d = ImageDraw.Draw(sheet)
    for row, y in ((row1, pad), (row2, pad + h1 + pad)):
        x = pad
        for t, label in row:
            d.text((x, y), label, fill=(255, 255, 255, 255))
            sheet.alpha_composite(t, (x, y + lab_h))
            x += t.width + pad
    sheet.save(PREVIEW / "contact-sheet.png")


if __name__ == "__main__":
    main()
