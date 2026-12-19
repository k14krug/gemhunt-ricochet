# Artwork requirements: player characters

Assessment of the supplied player artwork and the exact specification for
additional artwork. Written to be answered without further code reading.

## What is integrated now

`assets/reference/orange_robot_sprite_atlas.png` — a 1122x1402 atlas, a clean
4x5 grid of one armored robot: five viewing directions in four running poses
each. `tools/prepare_player_art.py` converts it into
`assets/characters/player/player_sheet_{orange,blue}.png`, and `player_art.gd`
renders them.

Strengths worth keeping in whatever comes next:

- **Readable silhouette.** The helmet dome, shoulder mass and tapered legs stay
  legible against both the light floor grid and the dark backdrop.
- **Consistent perspective.** Every row is the same three-quarter overhead
  angle, so the character never appears to tilt as it turns.
- **Genuinely different poses.** The four columns are distinct strides, not
  near-duplicates, so the run cycle reads as motion.
- **Friendly proportions.** The chunky build suits a family arcade game.

## Direction coverage

**All eight directions are covered, with no gaps.** The eight-way compass maps
onto the five drawn rows by mirroring the east half:

| Compass direction | Drawn row used | Mirrored? |
|---|---|---|
| East | `west` | yes |
| South-east | `south_west` | yes |
| South | `south` | no |
| South-west | `south_west` | no |
| West | `west` | no |
| North-west | `north_west` | no |
| North | `north` | no |
| North-east | `north_west` | yes |

**The caveat to weigh:** east, south-east and north-east have no unique drawing —
they are horizontal mirrors of their western counterparts. This is standard
practice and is why the pipeline only loses three rows, but it is the reason the
lighting mismatch below matters.

## Two measured defects

**1. Mirroring reverses the baked lighting.** The artwork carries its own light
source in the pixels. Measured brightness across the body of the west-facing
row: left side 97.6, right side 85.6 — the light comes from the left. Mirroring
that row for east-facing frames puts the light on the right, so east- and
west-facing frames are lit from opposite sides. The north and south rows are
nearly symmetric (deltas of +1.8 and -5.4) and mirror safely. Rebuilding the
east-facing rows with a consistent light direction is the single highest-value
art fix; a runtime relight would only mask it.

**2. Resolution is the quality ceiling.** The drawn figure is roughly 55px tall,
art made for about 1:1 use at 720p. The sheets are baked at 3x (216px frames)
and drawn at 72 logical units, so the GPU downsamples instead of magnifying and
the result is sharp — but there is no more detail in the source than 55px holds.
At fullscreen this reads as slightly soft rather than bad. It has been verified
by eye at 2560x1440 (`portal-circuit-windows-2.5d.png`).

## Required additional artwork

The atlas has no effect frames, so shooting, shields, impacts and respawns are
currently drawn with primitives in the existing arcade style. To move those to
artwork, the following is needed. Match the existing grid: **216x216 texture
pixels per frame**, body anchored on its torso centre, transparent background.

| Asset | Frames needed | Size | Notes |
|---|---|---|---|
| **Shoot / recoil** | 3 per direction | 216x216 | Braced stance, muzzle flash, settle. Only needs east/west/south/north if the diagonals are mirrored. |
| **Shield active** | 2 (idle + hit) | 256x256 | A bubble that reads as protection at a glance. Must let the character show through. Idle should loop slowly; hit is a short flare. |
| **Impact / hit reaction** | 3 | 216x216 | Struck, stagger, recover. This replaces the current red burst. |
| **Respawn** | 3 | 216x216 | Re-entry that ends protected, so the last frame should blend into the respawn ring. |
| **Death / despawn** | 3 | 216x216 | Optional; currently a burst plus respawn. |
| **Gem-hunter motif** | 1 overlay | 216x216 | See below. |

### One design question for Ken

The character reads as a generic armored robot — it carries no gem-hunter motif.
Adding one small element (a gem insignia on the chest or shoulder) would tie the
heroes to the game's identity and to the gold, green and power gems they collect.
It changes the character's look, so it is Ken's call, not an implementation
detail.

### Also needed for the wider overhaul

Nothing yet — but the conventions in [../README.md](../README.md) are written so
tanks, gems, barriers and portals can follow the same grid, anchoring and
naming. Those assets do not exist in any form today; they are all still drawn
procedurally.

## Is image generation needed?

**For the source character: yes, and it cannot be generated from the current
atlas.** The resolution wall and the reversed-lighting defect are both baked into
the supplied pixels, and no amount of processing recovers detail that was never
drawn. A replacement needs either a fresh, higher-resolution render (aim for a
~150–180px figure so the sheets can be baked at 3x without upscaling) or
regenerated art at the existing quality with the lighting corrected.

**For the effects: yes, if they are to match the character.** They need to look
like the same game as the robot. If they stay procedural, they should stay
consistent with the existing arcade primitives, which the current implementation
already does.

## How to add the art

Drop new sheets under `assets/characters/<name>/` with a JSON sidecar in the
same shape as `assets/characters/player/player_sheet.json`, then record the
grid and loops in [../README.md](../README.md). `player_art.gd` holds the only
direction mapping (`DIRECTION_ROWS` and `DIRECTION_FLIP`); no gameplay code
changes are needed for a swap.
