extends RefCounted
## Draws one hunter as high-resolution 2.5D sprite artwork.
##
## Gameplay lives in level_one.gd and this module only reads it. ArenaView owns
## the draw order, so this class is handed a canvas instead of being a node.
## The artwork is a standard sprite sheet (hframes x vframes), so a new
## character set can be dropped in without touching movement, collision,
## controls or scoring.

const Level = preload("res://level_one.gd")
const Pads = preload("res://local_pads.gd")
const Palette = preload("res://arena_palette.gd")

const SHEETS := [
	preload("res://assets/characters/player/player_sheet_orange.png"),
	preload("res://assets/characters/player/player_sheet_blue.png"),
]
## Texture pixels per frame on the source sheet.
const FRAME := 216.0
## Logical units the artwork occupies in the arena. The sheets are rendered at
## three times this size so the upscaled 4K viewport still looks sharp.
const DRAW_SIZE := 72.0

# The sheet sweeps south to north, so the east half of the compass is mirrored.
# Both arrays are indexed by the eight-way compass angle, clockwise from east.
const DIRECTION_ROWS := [2, 1, 0, 1, 2, 3, 4, 3]
const DIRECTION_FLIP := [true, true, false, false, false, false, false, true]

const IDLE_FRAMES := [0, 2]
const RUN_FRAMES := [1, 0, 3, 2]
const IDLE_FPS := 3.0
const RUN_FPS := 11.0
const RUN_THRESHOLD := 0.35

const SHADOW := Color("080817a0")
const SHADOW_OFFSET := Vector2(0, 18)
const SHADOW_RADIUS := 20.0
const SHADOW_SQUASH := 0.36
const SHOT_MARKER_REACH := 40.0
const PREVIEW_ZOOM := 0.95

enum Mode { ARENA, PREVIEW }

var slot := 0
var mode := Mode.ARENA
## Artwork size relative to the gameplay frame. Derived from the mode so a
## switch between a preview and the arena can never leave the wrong scale.
var art_scale: float:
	get:
		return 1.0 if mode == Mode.ARENA else PREVIEW_ZOOM

var level: Level
var cycle := 0.0
var motion_time := 0.0
var pose_position := Vector2.ZERO
var pose_facing := Vector2.DOWN
var pose_moving := 0.0


func _init(level_ref: Level, player_slot: int) -> void:
	level = level_ref
	slot = player_slot


## Texture for a player slot, so screen illustrations can reuse the artwork.
static func sheet_for(player_slot: int) -> Texture2D:
	return SHEETS[clampi(player_slot, 0, SHEETS.size() - 1)]


## Eight-way compass index, clockwise from east.
static func compass_index(facing: Vector2) -> int:
	return posmod(int(round(facing.angle() / (PI / 4.0))), 8)


## The sheet rectangle and mirror flag for an eight-way facing. The intro cards
## use this to draw the same artwork the arena shows.
static func framing(facing: Vector2) -> Array:
	var direction := compass_index(facing)
	return [
		Rect2(0.0, DIRECTION_ROWS[direction] * FRAME, FRAME, FRAME),
		DIRECTION_FLIP[direction],
	]


## Points a preview instance at a position, facing and movement amount.
func set_pose(at: Vector2, facing: Vector2, moving: float) -> void:
	pose_position = at
	if facing != Vector2.ZERO:
		pose_facing = facing.normalized()
	pose_moving = moving


## Advances the animation clock. The pose set and the frame rate both follow the
## movement amount, so previews idle and runners run without extra bookkeeping.
func advance(delta: float) -> void:
	motion_time += delta
	var running := _moving() > RUN_THRESHOLD
	var count := RUN_FRAMES.size() if running else IDLE_FRAMES.size()
	var fps := RUN_FPS if running else IDLE_FPS
	cycle = fposmod(cycle + delta * fps / count, 1.0)


## Paints the hunter into a canvas at the position the arena draws it.
func draw(canvas: CanvasItem, at: Vector2) -> void:
	var facing := _facing()
	var direction := compass_index(facing)
	var frames: Array = RUN_FRAMES if _moving() > RUN_THRESHOLD else IDLE_FRAMES
	var frame: int = frames[int(fposmod(cycle, 1.0) * frames.size())]

	_draw_shadow(canvas, at)
	if mode == Mode.ARENA:
		_draw_slide_effects(canvas, at)
	_draw_shield(canvas, at)
	_draw_protection(canvas, at)
	_draw_body(canvas, at, DIRECTION_ROWS[direction], DIRECTION_FLIP[direction], frame)
	if mode == Mode.ARENA:
		_draw_shot_marker(canvas, at, facing)


func _facing() -> Vector2:
	var facing := pose_facing if mode == Mode.PREVIEW else level.facing[slot]
	return Vector2.DOWN if facing == Vector2.ZERO else facing


func _moving() -> float:
	return pose_moving if mode == Mode.PREVIEW else level.moving[slot]


func _draw_body(canvas: CanvasItem, at: Vector2, row: int, flip: bool, frame: int) -> void:
	var source := Rect2(frame * FRAME, row * FRAME, FRAME, FRAME)
	var size := Vector2.ONE * DRAW_SIZE * art_scale
	var target := Rect2(-size / 2.0, size)
	# A negative horizontal scale mirrors the sprite for the east-facing half.
	canvas.draw_set_transform(at, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
	canvas.draw_texture_rect_region(sheet_for(slot), target, source)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_shadow(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_set_transform(at + SHADOW_OFFSET, 0.0, Vector2(1.0, SHADOW_SQUASH))
	canvas.draw_circle(Vector2.ZERO, SHADOW_RADIUS, SHADOW)
	canvas.draw_set_transform(Vector2.ZERO)


## A cyan chevron points the way a stored shot will fire, drawn over the sprite
## so it stays readable against the larger artwork.
func _draw_shot_marker(canvas: CanvasItem, at: Vector2, facing: Vector2) -> void:
	if not level.ammo[slot]:
		return
	var tip := at + facing * SHOT_MARKER_REACH
	var wing := facing.orthogonal() * 6.0
	var base := tip - facing * 10.0
	canvas.draw_colored_polygon(PackedVector2Array([tip, base - wing, base + wing]), Palette.CYAN)


func _draw_shield(canvas: CanvasItem, at: Vector2) -> void:
	if level.shield_time[slot] <= 0.0:
		return
	var tint: Color = Pads.PLAYER_COLORS[slot]
	for layer in 5:
		canvas.draw_circle(at, 33.0 * (1.0 + layer * 0.29), Color(tint, 0.08 - 0.012 * layer))
	canvas.draw_circle(at, 33, Color(tint, 0.12))
	canvas.draw_circle(at, 33, tint.lightened(0.46), false, 2.0, true)
	for tile in 6:
		var angle := tile * TAU / 6.0
		canvas.draw_arc(at, 29, angle + 0.12, angle + 0.80, 9, Color(tint, 0.38), 1.1, true)


func _draw_protection(canvas: CanvasItem, at: Vector2) -> void:
	if level.protection[slot] <= 0.0:
		return
	var tint: Color = Pads.PLAYER_COLORS[slot].lightened(0.48)
	for part in 4:
		var angle := motion_time * 2.0 + part * TAU / 4.0
		canvas.draw_arc(at, 27, angle, angle + 0.8, 10, tint, 1.8, true)


## Faint streaks behind the runner on Frozen Circuit ice.
func _draw_slide_effects(canvas: CanvasItem, at: Vector2) -> void:
	if level.world_key != "frozen" or level.float_velocity[slot].length() <= 40.0:
		return
	var slide := level.float_velocity[slot].normalized()
	canvas.draw_set_transform(at, 0.0, Vector2(1.0, 0.3))
	canvas.draw_circle(Vector2.ZERO, 17.0, Color(Palette.FROST, 0.14), false, 2.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_line(at - slide * 26.0, at - slide * 12.0, Color(Palette.FROST, 0.3), 1.4, true)
	for spark in 6:
		var distance := fposmod(motion_time * 60.0 + spark * 9.0, 55.0)
		var point := at - slide * (12.0 + distance) + slide.orthogonal() * sin(spark * 2.0) * 10.0
		canvas.draw_circle(point, 2.4, Color(Palette.FROST, 0.7 * (1.0 - distance / 55.0)))
