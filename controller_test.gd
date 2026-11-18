extends Node2D

const LocalPads = preload("res://local_pads.gd")
const ARENA := Rect2(32, 135, 1216, 553)
const SPAWNS := [Vector2(424, 400), Vector2(856, 400)]
const MOVE_SPEED := 400.0
const SHIELD_DURATION := 0.35
const SHIELD_RADIUS := 35.0
const MARKER_RADIUS := 18.0

@onready var pads: LocalPads = $LocalPads
var positions: Array[Vector2] = [SPAWNS[0], SPAWNS[1]]
var shield_time: Array[float] = [0.0, 0.0]


func _ready() -> void:
	pads.a_pressed.connect(_flash_shield)
	pads.players_changed.connect(_reset_empty_slots)


func _flash_shield(slot: int) -> void:
	shield_time[slot] = SHIELD_DURATION


func _reset_empty_slots() -> void:
	for slot in positions.size():
		if not pads.joined(slot):
			positions[slot] = SPAWNS[slot]
			shield_time[slot] = 0.0


func _process(delta: float) -> void:
	var movement_bounds := ARENA.grow(-SHIELD_RADIUS - 4.0)
	for slot in positions.size():
		if not pads.joined(slot):
			continue
		positions[slot] += pads.stick_for(slot) * MOVE_SPEED * delta
		positions[slot] = positions[slot].clamp(movement_bounds.position, movement_bounds.end)
		shield_time[slot] = maxf(0.0, shield_time[slot] - delta)
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(32, 48), "GemHunt: Ricochet", HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
	draw_string(font, Vector2(32, 81), "Left stick to move   /   A to shield", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("abb9cc"))
	draw_string(font, Vector2(998, 48), "F11  Fullscreen   /   Esc  Exit", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("abb9cc"))
	draw_rect(ARENA, Color("111d2b"))
	draw_rect(ARENA, Color("40546a"), false, 2.0)

	for slot in positions.size():
		var color: Color = LocalPads.PLAYER_COLORS[slot]
		var status := "Press A to join" if not pads.joined(slot) else "Joined"
		var hud_position := Vector2(32 + slot * 260, 113)
		draw_string(font, hud_position, "%s  /  %s" % [LocalPads.PLAYER_NAMES[slot], status], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)
		if pads.joined(slot):
			_draw_player(slot, color)


func _draw_player(slot: int, color: Color) -> void:
	var center := positions[slot]
	if shield_time[slot] > 0.0:
		var flash := shield_time[slot] / SHIELD_DURATION
		draw_circle(center, SHIELD_RADIUS, Color(color, 0.18 * flash), true, -1.0, true)
		draw_arc(center, SHIELD_RADIUS, 0.0, TAU, 48, Color(color, 0.35 + 0.65 * flash), 4.0, true)
	if slot == 0:
		draw_circle(center, MARKER_RADIUS, color, true, -1.0, true)
	else:
		var offsets := PackedVector2Array([Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT])
		for index in offsets.size():
			offsets[index] = center + offsets[index] * (MARKER_RADIUS + 4.0)
		draw_colored_polygon(offsets, color)
