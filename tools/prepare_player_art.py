#!/usr/bin/env python3
"""Build the game-ready player sprite sheets for GemHunt: Ricochet.

The supplied reference atlas is a 4x5 grid of one armored robot: five viewing
directions (a leftward sweep, south through north) drawn in four running poses
each. This tool turns that reference into the two sheets the game loads:

  * ``player_sheet_orange.png`` -- Player 1
  * ``player_sheet_blue.png``   -- Player 2 (same design, recolored armour)

Each sheet is one square frame per direction row and pose column, so the game
can drive it with a plain ``Sprite2D`` using ``hframes``/``vframes``. Frames
are cleaned, de-shadowed, scaled to a fixed game-pixel size and aligned so a
single anchor point is shared by every frame.

Usage:
    python3 tools/prepare_player_art.py <reference-atlas.png> <output-dir> [--preview out.png]

Requires Pillow and numpy.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image

# --- tunables -------------------------------------------------------------

BODY_ALPHA = 200  # alpha at or above this counts as solid body
EDGE_ALPHA = 235  # alpha used to grow the silhouette over soft edges
EDGE_DILATE = 5  # source pixels the silhouette is grown before trimming
KEEP_ALPHA = 8  # alpha at or below this is dropped as background halo
BAND_ALPHA = 40  # alpha used to find the atlas grid bands
BAND_MARGIN = 10  # source pixels of slack added around each grid band
BBOX_MARGIN = 4  # source pixels of anti-aliasing kept outside the body box
# The viewport is 1280x720 logical units and is upscaled, so a frame needs three
# times the on-screen size to stay sharp on a 4K display: 55 logical units of
# body height becomes a 165px body inside a 216px frame.
TARGET_BODY_HEIGHT = 165  # texture pixels for the median body height
CANVAS = 216  # square texture-pixel frame

# Row order of the reference atlas: a leftward sweep from south to north.
DIRECTIONS = ["south", "south_west", "west", "north_west", "north"]
# Column order: two neutral stances and two running strides.
POSES = ["stand_a", "stride_a", "stand_b", "stride_b"]
# Columns blended into the idle and running loops (indices into POSES).
IDLE_FRAMES = [0, 2]
RUN_FRAMES = [1, 0, 3, 2]

# Orange armour hue window (degrees) that is rotated for Player 2.
RECOLOR_HUE_MIN = 6.0
RECOLOR_HUE_MAX = 58.0
RECOLOR_TARGET_HUE = 205.0


def find_bands(mask: np.ndarray, axis: int, threshold: int, min_len: int) -> list[tuple[int, int]]:
    """Return (start, end) runs along ``axis`` where ``mask`` sums above threshold."""
    counts = mask.sum(axis=axis)
    bands: list[tuple[int, int]] = []
    start: int | None = None
    for index, value in enumerate(counts):
        if value > threshold and start is None:
            start = index
        elif value <= threshold and start is not None:
            if index - start >= min_len:
                bands.append((start, index))
            start = None
    if start is not None and len(counts) - start >= min_len:
        bands.append((start, len(counts)))
    return bands


def expand(band: tuple[int, int], margin: int, limit: int) -> tuple[int, int]:
    return max(0, band[0] - margin), min(limit, band[1] + margin)


def rgb_to_hsv(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Vectorized RGB (0..1) to hue (degrees), saturation and value."""
    red, green, blue = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    high = rgb.max(axis=-1)
    low = rgb.min(axis=-1)
    span = high - low
    safe = np.where(span == 0.0, 1.0, span)

    hue = np.zeros_like(high)
    red_max = (high == red) & (span > 0.0)
    green_max = (high == green) & (span > 0.0) & ~red_max
    blue_max = (high == blue) & (span > 0.0) & ~red_max & ~green_max
    hue[red_max] = ((green - blue) / safe)[red_max] % 6.0
    hue[green_max] = ((blue - red) / safe)[green_max] + 2.0
    hue[blue_max] = ((red - green) / safe)[blue_max] + 4.0
    hue *= 60.0

    saturation = np.where(high > 0.0, span / np.where(high == 0.0, 1.0, high), 0.0)
    return hue, saturation, high


def hsv_to_rgb(hue: np.ndarray, saturation: np.ndarray, value: np.ndarray) -> np.ndarray:
    """Vectorized hue (degrees), saturation and value back to RGB (0..1)."""
    hue = (hue % 360.0) / 60.0
    sector = np.floor(hue).astype(np.int64) % 6
    fraction = hue - np.floor(hue)

    chroma = value * saturation
    low = value - chroma
    rising = chroma * fraction
    falling = chroma * (1.0 - fraction)
    # Standard HSV sector table over (max, rising-mid, falling-mid, min).
    table = np.array(
        [
            [0, 2, 3],
            [1, 0, 3],
            [3, 0, 2],
            [3, 1, 0],
            [2, 3, 0],
            [0, 3, 1],
        ]
    )
    parts = np.stack([value, value - rising, value - falling, low], axis=-1)
    picks = table[sector]
    rows = np.arange(value.shape[0])[:, None]
    cols = np.arange(value.shape[1])[None, :]
    return np.stack(
        [
            parts[rows, cols, picks[..., 0]],
            parts[rows, cols, picks[..., 1]],
            parts[rows, cols, picks[..., 2]],
        ],
        axis=-1,
    )


def dilate(mask: np.ndarray, radius: int) -> np.ndarray:
    """Grow a boolean mask by ``radius`` pixels in eight directions."""
    grown = mask.copy()
    for _ in range(radius):
        step = grown.copy()
        step[1:, :] |= grown[:-1, :]
        step[:-1, :] |= grown[1:, :]
        step[:, 1:] |= grown[:, :-1]
        step[:, :-1] |= grown[:, 1:]
        step[1:, 1:] |= grown[:-1, :-1]
        step[:-1, :-1] |= grown[1:, 1:]
        step[1:, :-1] |= grown[:-1, 1:]
        step[:-1, 1:] |= grown[1:, :-1]
        grown = step
    return grown


def clean_cell(cell: np.ndarray) -> np.ndarray:
    """Trim the background halo and the soft baked drop shadow around a sprite.

    The artist's shadow is a translucent warm-grey blur hugging the feet, so it
    cannot be separated by alpha alone. The body silhouette is grown over the
    sprite's own soft edge and everything the grown silhouette does not reach
    is dropped, which keeps the anti-aliased outline but removes the shadow.
    """
    rgba = cell.astype(np.float32)
    alpha = rgba[..., 3]
    solid = alpha >= BODY_ALPHA
    if not solid.any():
        return np.zeros_like(cell)

    rows = np.where(solid.any(axis=1))[0]
    cols = np.where(solid.any(axis=0))[0]
    top = max(0, rows.min() - BBOX_MARGIN)
    bottom = min(cell.shape[0], rows.max() + 1 + BBOX_MARGIN)
    left = max(0, cols.min() - BBOX_MARGIN)
    right = min(cell.shape[1], cols.max() + 1 + BBOX_MARGIN)

    keep = np.zeros_like(alpha, dtype=bool)
    keep[top:bottom, left:right] = True
    keep &= dilate(alpha >= EDGE_ALPHA, EDGE_DILATE)

    rgba[~keep] = 0.0
    return rgba.astype(np.uint8)


def body_metrics(rgba: np.ndarray) -> tuple[float, float, float]:
    """Return (anchor_x, anchor_y, body_height) for a cleaned cell."""
    alpha = rgba[..., 3]
    solid = alpha >= BODY_ALPHA
    rows = np.where(solid.any(axis=1))[0]
    cols = np.where(solid.any(axis=0))[0]
    top, bottom = float(rows.min()), float(rows.max())
    height = bottom - top + 1.0

    # The torso is the stable part of the silhouette; limbs swing around it.
    torso = solid.copy()
    torso[: int(top + height * 0.32)] = False
    torso[int(top + height * 0.66) :] = False
    torso_cols = np.where(torso.any(axis=0))[0]
    anchor_x = float((torso_cols.min() + torso_cols.max()) / 2.0)
    return anchor_x, (top + bottom) / 2.0, height


def compose_frame(rgba: np.ndarray, anchor: tuple[float, float], scale: float) -> Image.Image:
    """Scale a cleaned cell and place its anchor at the centre of a canvas."""
    height, width = rgba.shape[:2]
    target = (max(1, round(width * scale)), max(1, round(height * scale)))
    scaled = Image.fromarray(rgba, "RGBA").resize(target, Image.LANCZOS)

    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    offset = (
        round(CANVAS / 2.0 - anchor[0] * scale),
        round(CANVAS / 2.0 - anchor[1] * scale),
    )
    canvas.alpha_composite(scaled, offset)
    return canvas


def recolor_blue(sheet: np.ndarray) -> np.ndarray:
    """Rotate the orange armour hue toward blue, leaving the visor and gems cyan."""
    rgba = sheet.astype(np.float32)
    rgb = rgba[..., :3] / 255.0
    hue, saturation, value = rgb_to_hsv(rgb)

    armour = (hue >= RECOLOR_HUE_MIN) & (hue <= RECOLOR_HUE_MAX) & (saturation > 0.18) & (value > 0.06)
    # Keep the warm-to-cool shading spread by translating the hue band as a whole.
    shifted = hue[armour] - RECOLOR_HUE_MIN
    span = RECOLOR_HUE_MAX - RECOLOR_HUE_MIN
    hue[armour] = RECOLOR_TARGET_HUE - span * 0.5 + shifted

    out = np.zeros_like(rgba)
    out[..., :3] = np.clip(hsv_to_rgb(hue, saturation, value) * 255.0, 0.0, 255.0)
    out[..., 3] = rgba[..., 3]
    return out.astype(np.uint8)


def build(reference: Path, out_dir: Path, preview: Path | None) -> None:
    atlas = np.array(Image.open(reference).convert("RGBA"))
    alpha = atlas[..., 3]

    rows = find_bands(alpha >= BAND_ALPHA, axis=1, threshold=3, min_len=60)
    cols = find_bands(alpha >= BAND_ALPHA, axis=0, threshold=3, min_len=60)
    if len(rows) != len(DIRECTIONS) or len(cols) != len(POSES):
        raise SystemExit(f"expected a {len(DIRECTIONS)}x{len(POSES)} grid, found {len(rows)}x{len(cols)}")

    cleaned: list[list[np.ndarray]] = []
    anchors: list[list[tuple[float, float]]] = []
    heights: list[float] = []
    for row in rows:
        row_y = expand(row, BAND_MARGIN, atlas.shape[0])
        row_cells: list[np.ndarray] = []
        row_anchors: list[tuple[float, float]] = []
        for col in cols:
            col_x = expand(col, BAND_MARGIN, atlas.shape[1])
            cell = clean_cell(atlas[row_y[0] : row_y[1], col_x[0] : col_x[1]])
            anchor_x, anchor_y, height = body_metrics(cell)
            heights.append(height)
            row_cells.append(cell)
            row_anchors.append((anchor_x, anchor_y))
        cleaned.append(row_cells)
        anchors.append(row_anchors)

    # One shared scale keeps every direction and pose in proportion.
    scale = TARGET_BODY_HEIGHT / float(np.median(heights))

    sheet = Image.new("RGBA", (CANVAS * len(POSES), CANVAS * len(DIRECTIONS)), (0, 0, 0, 0))
    for row_index in range(len(DIRECTIONS)):
        for col_index in range(len(POSES)):
            frame = compose_frame(cleaned[row_index][col_index], anchors[row_index][col_index], scale)
            sheet.alpha_composite(frame, (col_index * CANVAS, row_index * CANVAS))

    out_dir.mkdir(parents=True, exist_ok=True)
    sheet.save(out_dir / "player_sheet_orange.png")
    blue = recolor_blue(np.array(sheet))
    Image.fromarray(blue, "RGBA").save(out_dir / "player_sheet_blue.png")

    meta = {
        "source": reference.name,
        "frame_width": CANVAS,
        "frame_height": CANVAS,
        "hframes": len(POSES),
        "vframes": len(DIRECTIONS),
        "directions": DIRECTIONS,
        "poses": POSES,
        "idle_frames": IDLE_FRAMES,
        "run_frames": RUN_FRAMES,
        "body_height": round(TARGET_BODY_HEIGHT, 1),
        "source_scale": round(scale, 5),
        "anchor": "body centre",
    }
    (out_dir / "player_sheet.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")

    if preview is not None:
        write_preview(sheet, Image.fromarray(blue, "RGBA"), preview)

    print(f"wrote {len(DIRECTIONS)}x{len(POSES)} frames of {CANVAS}px to {out_dir} (scale {scale:.4f})")


def write_preview(orange: Image.Image, blue: Image.Image, path: Path) -> None:
    """Render both sheets at 3x over the arena backdrop for a quick visual check."""
    zoom = 3
    pad = 12
    width = orange.width * zoom
    height = orange.height * zoom
    preview = Image.new("RGBA", (width * 2 + pad * 3, height + pad * 2), (12, 15, 32, 255))
    for index, frame in enumerate((orange, blue)):
        preview.alpha_composite(frame.resize((width, height), Image.NEAREST), (pad + index * (width + pad), pad))
    path.parent.mkdir(parents=True, exist_ok=True)
    preview.convert("RGB").save(path)
    print(f"wrote preview {path}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path, help="reference atlas PNG")
    parser.add_argument("output", type=Path, help="directory for the generated sheets")
    parser.add_argument("--preview", type=Path, default=None, help="optional preview contact sheet")
    args = parser.parse_args()
    build(args.reference, args.output, args.preview)


if __name__ == "__main__":
    main()
