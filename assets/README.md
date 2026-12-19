# Art assets

Source artwork and the game-ready sheets it produces. Everything here is
committed, so a fresh `git clone` opens straight into the finished look.

## Layout

| Path | Contents |
|------|----------|
| `reference/` | Supplied source artwork, kept for attribution and future re-exports. |
| `characters/` | Game-ready character sheets plus their metadata sidecar. |

## Character sheets

Each character ships as a **sprite sheet** — one square frame per grid cell —
so a plain `Sprite2D` or `draw_texture_rect_region` call can drive it without a
custom importer.

`characters/player/` holds:

| File | Purpose |
|------|---------|
| `player_sheet_orange.png` | Player 1 |
| `player_sheet_blue.png` | Player 2 (same design, recoloured armour) |
| `player_sheet.json` | Grid size, frame names and animation loops |

Both sheets share one grid:

- **Columns** are poses, in repeating order: `stand_a`, `stride_a`, `stand_b`,
  `stride_b`.
- **Rows** are viewing directions, top to bottom: `south`, `south_west`,
  `west`, `north_west`, `north`.
- Frames are **216×216 texture pixels**. The arena viewport is 1280×720
  logical units and is upscaled, so sheets are drawn at three times their
  on-screen size to stay sharp at 4K.

The sheet art covers a leftward sweep, so the east half of the compass is
mirrored at draw time. `player_art.gd` owns that mapping in `DIRECTION_ROWS`
and `DIRECTION_FLIP`; both arrays are indexed by the eight-way compass angle
clockwise from east.

Animation loops live in the same script: idle ping-pongs between the two
standing poses at 3 fps, and the run cycle plays all four poses at 11 fps.

## Regenerating the sheets

`tools/prepare_player_art.py` rebuilds both sheets from the reference atlas. It
trims the background halo, removes the soft baked drop shadow, scales every
frame to one shared body height and re-anchors each frame on its torso centre
so the sprite never jitters between poses. Player 2 is a hue rotation of the
armour only; the cyan visor and gems are left alone.

```bash
python3 tools/prepare_player_art.py \
    assets/reference/orange_robot_sprite_atlas.png \
    assets/characters/player \
    --preview /tmp/player_sheet_preview.png
```

`--preview` writes a contact sheet of both results for a quick visual check.
Requires Pillow and numpy.

## Adding characters for tanks, gems, barriers and portals

Follow the same shape so later art drops in without touching gameplay code:

1. Put the source artwork in `reference/`.
2. Produce one sheet per variant under a new `characters/<name>/` folder, using
   a square frame grid and a `hframes`/`vframes` pair recorded in a sidecar.
3. Keep every frame anchored on the same point so poses do not jitter.
4. Draw the sheet at the gameplay size the arena expects and let the texture be
   larger, rather than scaling a small texture up.
5. Keep the palette in `arena_palette.gd` and the per-world accents in
   `arena_layouts.gd` so new art stays consistent with the existing look.

## Attribution

`reference/orange_robot_sprite_atlas.png` is supplied project artwork, created
for GemHunt: Ricochet. It is not third-party licensed material.
