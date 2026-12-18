extends Node2D

const Level = preload("res://level_one.gd")
const Pads = preload("res://local_pads.gd")
const Wall = preload("res://arena_wall.gd")
const FLOOR = preload("res://arena_floor.gdshader")
const Layouts = preload("res://arena_layouts.gd")
const WORLD_TAGS := {
	"foundry": "Boards, banks and tank fire",
	"frozen": "Ice slides. Crystal walls.",
	"molten": "Lava, moving plates, eruptions.",
	"quantum": "Linked portals. Walls phase out.",
}
const INK := Color("f1f5ff")
const MUTED := Color("a3b0d0")
const GOLD := Color("ffca42")
const GREEN := Color("59ff87")
const RED := Color("fb4e53")
const AMBER := Color("ff974f")
const BANK := Color("dc9aff")
const CYAN := Color("3cfafa")
const LAVA := Color("ff6a2b")
const WARN := Color("ff2d1b")
const FROST := Color("cfefff")
const QUANTA := Color("d68cff")
const POWER_COLORS := {
	"Slow": Color("539bff"), "Clear": BANK, "Phase": INK,
	"Vanish": Color("ff7cba"), "Wings": GOLD, "Life": RED
}
const EFFECT_COLORS := {
	&"gold": GOLD, &"team": GOLD, &"green": GREEN, &"shield": CYAN, &"block": CYAN,
	&"shot": AMBER, &"bounce": AMBER, &"disable": BANK, &"tank": RED, &"wall_hit": AMBER,
	&"shot_hit": RED, &"ricochet_hit": BANK, &"portal": CYAN, &"portal_out": CYAN,
	&"lava": LAVA, &"erupt": WARN, &"warn_erupt": AMBER, &"unlock": GOLD,
	&"reward_drop": GOLD, &"reward_gold": GOLD, &"player_shot": CYAN
}
const STATUS_TEXT := {
	&"block": "shield blocked a shot", &"tank": "hit by tank",
	&"shot_hit": "hit by a shell", &"ricochet_hit": "hit by a ricochet",
	&"lava": "fell in the lava", &"erupt": "caught by an eruption"
}

class Burst:
	var at: Vector2
	var color: Color
	var remaining := 0.44
	var duration := 0.44
	var size := 36.0
	var sparks := 9

	func _init(location: Vector2, tint: Color, cue: StringName) -> void:
		at = location
		color = tint
		if cue in [&"disable", &"reward_drop", &"erupt"]:
			duration = 0.75
			size = 62.0
			sparks = 18
		remaining = duration


@onready var level: Level = get_parent()
var floor_material: ShaderMaterial
var bursts: Array[Burst] = []
var status := ""
var status_color := INK
var status_time := 0.0
var motion_time := 0.0
var stride: Array[float] = [0.0, 0.0]
var turret_angles: Array[float] = [PI / 2, PI, PI]
var title_air := 0.0


func _ready() -> void:
	var floor_panel := ColorRect.new()
	floor_panel.position = Level.ARENA.position
	floor_panel.size = Level.ARENA.size
	floor_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floor_panel.z_index = -1
	var surface := ShaderMaterial.new()
	surface.shader = FLOOR
	floor_material = surface
	refresh_world_style()
	floor_panel.material = surface
	add_child(floor_panel)


# Repaints the floor whenever the arena switches worlds.
func refresh_world_style() -> void:
	if floor_material == null:
		return
	floor_material.set_shader_parameter("deep", level.floor_deep)
	floor_material.set_shader_parameter("shallow", level.floor_shallow)
	floor_material.set_shader_parameter("grid", level.floor_line)
	floor_material.set_shader_parameter("speck", level.floor_dot)
	floor_material.set_shader_parameter("world", Layouts.world_index_for(level.level_number))
	queue_redraw()


func _process(delta: float) -> void:
	if level.rules_open:
		return
	motion_time += delta
	if level.ui != Level.Screen.RUN:
		title_air += delta
		queue_redraw()
		return
	status_time = maxf(0.0, status_time - delta)
	for index in range(bursts.size() - 1, -1, -1):
		bursts[index].remaining -= delta
		if bursts[index].remaining <= 0.0:
			bursts.remove_at(index)
	for slot in level.player_count:
		stride[slot] += level.moving[slot] * delta * 24.0
	var patrol_target := _closest_runner(level.patrol) - level.patrol
	var sentry_target := _closest_runner(level.sentry) - level.sentry if level.sentry.is_finite() else Vector2.LEFT
	if level.sentry_warning > 0.0:
		sentry_target = level.sentry_aim
	var aims := [patrol_target.angle(), level.aim_direction.angle(), sentry_target.angle()]
	for index in turret_angles.size():
		var speed := 22.0 if index == 1 and level.aim_time > 0.0 else 12.0
		turret_angles[index] = rotate_toward(turret_angles[index], aims[index], delta * speed)
	queue_redraw()


func _closest_runner(at: Vector2) -> Vector2:
	if level.player_count == 1 or at.distance_squared_to(level.positions[0]) < at.distance_squared_to(level.positions[1]):
		return level.positions[0]
	return level.positions[1]


func show_feedback(cue: StringName, at: Vector2, slot: int) -> void:
	if EFFECT_COLORS.has(cue):
		bursts.append(Burst.new(at, EFFECT_COLORS[cue], cue))
	if slot >= 0 and STATUS_TEXT.has(cue):
		_set_status("%s %s" % [Pads.PLAYER_NAMES[slot], STATUS_TEXT[cue]], EFFECT_COLORS[cue])
	elif cue == &"team":
		var message := "+2 GOLD BONUS" if level.player_count == 1 else "+2 TEAMWORK"
		if level.level_number >= Level.SHOT_UNLOCK:
			message += "  /  %s X READY" % Pads.PLAYER_NAMES[slot].to_upper()
		_set_status(message, GOLD)
	elif cue == &"disable":
		_set_status("TANK OFFLINE", BANK)
	elif cue == &"reward_drop":
		_set_status("TANK HIT!  COLLECT THE +2 GEM", GOLD)
	elif cue == &"reward_gold":
		_set_status("+2 TANK REWARD", GOLD)
	elif cue == &"power":
		_set_status(level.power.to_upper() + "!", CYAN)


func _set_status(message: String, color: Color) -> void:
	status = message
	status_color = color
	status_time = 2.0


func clear_feedback() -> void:
	bursts.clear()
	status_time = 0.0


func _draw() -> void:
	_draw_rim()
	if level.ui == Level.Screen.TITLE:
		_draw_title()
		return
	if level.ui == Level.Screen.SELECT:
		_draw_select()
		return
	for field in level.fields:
		if field.exit != Vector2.ZERO:
			_draw_field(field)
	for at in level.portals:
		_draw_portal(at, at.x < 640.0)
	if level.world_key == "molten":
		_draw_lava()
	for wall in level.walls:
		_draw_wall(wall)
	if level.phase != Level.Phase.READY:
		_draw_hazards()
		if level.world_key == "molten":
			_draw_eruptions()
		for at in level.gold:
			_draw_gem(at, GOLD, 13.0, false)
		for at in level.reward_gold:
			_draw_reward(at)
		if level.green_cooldown <= 0.0:
			_draw_gem(level.green_home, GREEN, 12.0, true)
		if level.power_at.is_finite():
			_draw_power()
		if level.team_time > 0.0 and level.team_hint.is_finite():
			_draw_team_ring()
		for burst in bursts:
			var fade := burst.remaining / burst.duration
			var radius := lerpf(burst.size, 7.0, fade)
			draw_arc(burst.at, radius, 0.0, TAU, 28, Color(burst.color, fade), 2.0, true)
			for spark in burst.sparks:
				var direction := Vector2.from_angle(TAU * spark / burst.sparks + burst.at.x)
				var reach := radius * (0.7 + 0.3 * sin(spark * 7.0))
				draw_line(burst.at + direction * reach, burst.at + direction * (reach + 6 + 8 * fade), Color(burst.color, fade), 2.0, true)
	for slot in level.player_count:
		if level.pads.joined(slot):
			_draw_player(slot)
	_draw_hud()
	_draw_overlay()
	if level.intro_number != 0:
		_draw_intro()
	if level.rules_open:
		_draw_rules()


func _draw_power() -> void:
	var at := level.power_at
	_draw_power_icon(at, level.power, 13.0)
	_center(at + Vector2(0, 31), level.power.to_upper(), 13, POWER_COLORS[level.power])


func _draw_power_icon(at: Vector2, kind: String, radius: float) -> void:
	if kind == "Life":
		_heart(at)
	else:
		_draw_gem(at, POWER_COLORS[kind], radius, false)
		if kind == "Wings":
			var scale := radius / 13.0
			for side in [-1, 1]:
				_poly([at + Vector2(side * 11, 0) * scale, at + Vector2(side * 28, -10) * scale, at + Vector2(side * 18, 6) * scale], INK)


func _draw_reward(at: Vector2) -> void:
	var radius := 27.0 + sin(motion_time * 5.0) * 3.0
	draw_arc(at, radius, 0.0, TAU, 32, Color(GOLD, 0.65), 2.5, true)
	_draw_gem(at, GOLD, 18.0, false)
	_center(at + Vector2(0, 43), "+2", 18, GOLD)


func _draw_intro() -> void:
	var card: Array = Layouts.INTRODUCTIONS[level.intro_number]
	var accent := level.portal_tint
	draw_rect(Level.ARENA, Color("050919df"))
	_bevel(Rect2(94, 100, 1092, 520), Color("10172e"), accent, Color("080d20"))
	_text(Vector2(138, 153), "ARENA %d  /  %s" % [level.level_number, level.world_name], 18, accent)
	_text(Vector2(138, 204), card[0], 40, INK)
	_bevel(Rect2(138, 245, 306, 277), Color("151c36"), accent.darkened(0.45), Color("080d20"))
	_draw_intro_illustration(Vector2(291, 383))
	for row in 3:
		var y := 292.0 + row * 80.0
		draw_circle(Vector2(482, y - 7), 5.0, accent, true, -1.0, true)
		var line: String = card[row + 1]
		if level.intro_number == 1 and row == 2:
			line = "Your partner grabs the next gold in time for +2." if level.player_count == 2 else "Grab the next gold in time for +2."
		_text(Vector2(500, y), line, 20, INK)
		if row < 2:
			draw_line(Vector2(482, y + 27), Vector2(1138, y + 27), Color("273650"))
	var message := "Press A to start" if level.controllers_ready() else "Press A on the missing controller to rejoin"
	_center(Vector2(640, 577), message, 24, GOLD)


func _draw_intro_illustration(at: Vector2) -> void:
	match level.intro_number:
		1, 2:
			_draw_gem(at + Vector2(-65, -38), GOLD, 26, false)
			_draw_gem(at + Vector2(65, -38), GREEN, 23, true)
			_draw_runner_mark(at + Vector2(-60, 61), Pads.PLAYER_COLORS[0], Vector2.UP)
			_draw_runner_mark(at + Vector2(60, 61), Pads.PLAYER_COLORS[1], Vector2.UP)
		3:
			_draw_tank(at + Vector2(-79, 42), 0.0, -0.5, false)
			_draw_wall(Wall.new(at + Vector2(44, -38), Vector2(130, 20), PI / 2, Wall.Kind.RICOCHET))
			draw_line(at + Vector2(-47, 23), at + Vector2(25, -18), AMBER, 3.0, true)
			draw_line(at + Vector2(25, -18), at + Vector2(-34, -70), BANK, 3.0, true)
		4:
			_draw_wall(Wall.new(at, Vector2(182, 24), 0, Wall.Kind.ENERGY))
			_draw_runner_mark(at + Vector2(0, 59), Pads.PLAYER_COLORS[1], Vector2.UP)
			draw_line(at + Vector2(-35, -86), at + Vector2(-35, -18), AMBER, 4.0, true)
			_glow(at + Vector2(-35, -18), AMBER, 16)
		5:
			_draw_portal(at + Vector2(-84, 0), true, true)
			_draw_portal(at + Vector2(84, 0), false, true)
			_draw_runner_mark(at, Pads.PLAYER_COLORS[0], Vector2.LEFT)
		6:
			_draw_wall(Wall.new(at + Vector2(0, -79), Vector2(200, 20), 0, Wall.Kind.RICOCHET))
			_draw_runner_mark(at + Vector2(-78, 47), Pads.PLAYER_COLORS[0], Vector2.RIGHT)
			_draw_tank(at + Vector2(82, 47), PI, PI, true)
			draw_line(at + Vector2(-48, 47), at + Vector2(46, 47), CYAN, 3.0, true)
			_draw_reward(at + Vector2(38, -12))
		11:
			_glow(at + Vector2(-68, 25), LAVA, 50)
			draw_circle(at + Vector2(-68, 25), 46, Color("a83919"), true, -1.0, true)
			draw_circle(at + Vector2(-68, 25), 21, AMBER, true, -1.0, true)
			_draw_wall(Wall.new(at + Vector2(42, -45), Vector2(145, 20), 0, Wall.Kind.SOLID))
			draw_circle(at + Vector2(65, 50), 40, WARN, false, 3.0, true)
			draw_circle(at + Vector2(65, 50), 16, AMBER, true, -1.0, true)
		16:
			_draw_field(Level.Field.new(at + Vector2(-80, -60), at + Vector2(80, 55)))
			var ghost := Wall.new(at, Vector2(100, 19), -0.4, Wall.Kind.SOLID)
			ghost.present = false
			ghost.closing = 0.8
			_draw_wall(ghost)
			_draw_tank(at + Vector2(72, -55), 0, PI, false)


func _draw_rules() -> void:
	draw_rect(Level.ARENA, Color("050919df"))
	_bevel(Rect2(76, 42, 1128, 636), Color("10172e"), CYAN, Color("171f46"))
	_text(Vector2(112, 96), "How to play", 34, INK)
	_bevel(Rect2(112, 117, 1056, 70), Color("182441"), Color("3b5276"), Color("0b1329"))
	_draw_gem(Vector2(140, 150), GOLD, 13.0, false)
	_text(Vector2(167, 146), "Score %d points to clear an arena" % Level.GOAL, 22, GOLD)
	_text(Vector2(167, 172), "Collect gold and dodge tanks and their shots.", 17, INK)
	_heart(Vector2(697, 151))
	_text(Vector2(722, 146), "Start each run with %d lives" % int(level.difficulty()["lives"]), 22, RED.lightened(0.2))
	_text(Vector2(722, 172), "A hit costs one life. In co-op, you share lives.", 17, INK)
	draw_line(Vector2(640, 211), Vector2(640, 610), Color("324266"))

	_text(Vector2(112, 224), "Controls", 22, CYAN)
	var controls := [
		["Left stick", "Move. Your shot goes where you face."],
		["A", "Use a shield charge. Green gems add a charge."],
		["X", "Fire an earned shot to stun a tank (Arena 6+)."],
		["A on results", "Continue or retry. B returns to arena select."]
	]
	for index in controls.size():
		var y := 255 + index * 29
		_text(Vector2(112, y), controls[index][0], 17, INK)
		_text(Vector2(232, y), controls[index][1], 17, MUTED)

	_text(Vector2(112, 403), "Gold bonus", 22, GOLD)
	var bonus_example := "Two gems in %d seconds earn %d points" % [int(level.team_window()), 2 + Level.TEAM_BONUS]
	_text(Vector2(112, 437), bonus_example, 20, INK)
	_text(Vector2(112, 467), "1 per gem + %d bonus. The ring shows the time left." % Level.TEAM_BONUS, 17, MUTED)
	_text(Vector2(112, 496), "Solo", 17, INK)
	_text(Vector2(232, 496), "Grab the next gold gem yourself.", 17, MUTED)
	_text(Vector2(112, 524), "Co-op", 17, INK)
	_text(Vector2(232, 524), "Your partner grabs the next gold gem.", 17, MUTED)
	_text(Vector2(112, 563), "From Arena %d, the player who finishes the pair earns a shot." % Level.SHOT_UNLOCK, 17, MUTED)
	_text(Vector2(112, 589), "Shoot a tank: collect its +2 gem (once per tank).", 17, MUTED)

	_draw_rules_arena()
	_draw_rules_powers()
	draw_line(Vector2(112, 622), Vector2(1168, 622), Color("324266"))
	_center(Vector2(640, 653), "F1 or View / Back to return to the game", 18, CYAN)


func _draw_rules_arena() -> void:
	_text(Vector2(668, 224), "Read the arena", 22, CYAN)
	var rows := [
		["Amber line", "A tank is about to fire. Step out of the line.", AMBER],
		["Striped wall", "Bounces shots. Purple rebounds can stun tanks.", GOLD],
		["Solid wall", "Blocks players and shots.", world_wall_color(false)],
		["Blue barrier", "Players can run through. Shots stop.", world_wall_color(true)],
		["Rim portal", "Run in to cross the arena. Shots travel too.", CYAN]
	]
	for index in rows.size():
		var y := 255 + index * 27
		_text(Vector2(668, y), rows[index][0], 17, rows[index][2])
		_text(Vector2(787, y), rows[index][1], 17, MUTED)
	var world_notes := {
		"frozen": ["Crystal bank", "Flat frozen ricochet. Ice makes runners glide.", FROST],
		"molten": ["Lava and vents", "Open pools bite. Sliding plates block. Vents erupt.", LAVA],
		"quantum": ["Linked field", "A phase gate links straight to its partner ring.", QUANTA],
	}
	if world_notes.has(level.world_key):
		var note: Array = world_notes[level.world_key]
		_text(Vector2(668, 414), note[0], 16, note[2])
		_text(Vector2(787, 414), note[1], 16, MUTED)


func _draw_rules_powers() -> void:
	_text(Vector2(668, 440), "Power pickups", 22, CYAN)
	var powers := [
		["Slow", "Slows tanks and enemy shots."],
		["Clear", "Removes enemy shots."],
		["Phase", "Lets players run through walls."],
		["Vanish", "Temporarily disables the main shooter."],
		["Wings", "Combines those four powers and adds a shield."],
		["Life", "Adds one life. Watch for a heart at two lives."]
	]
	for index in powers.size():
		var y := 468 + index * 28
		var kind: String = powers[index][0]
		_draw_power_icon(Vector2(681, y - 7), kind, 8.0)
		_text(Vector2(708, y), kind, 17, INK)
		_text(Vector2(787, y), powers[index][1], 17, MUTED)


func _draw_rim() -> void:
	var rim := Level.ARENA
	draw_rect(rim.grow(4.0), level.rim_outer.darkened(0.62), false, 8.0)
	draw_rect(rim.grow(2.0), level.rim_outer, false, 4.0)
	draw_rect(rim, level.rim_inner, false, 1.0)
	draw_rect(rim.grow(-2.0), level.rim_outer.darkened(0.32), false, 1.0)
	for x in [198, 425, 644, 855, 1087]:
		for y in [5, 715]:
			var at := Vector2(x, y)
			draw_line(at - Vector2(12, 0), at + Vector2(12, 0), Color(AMBER, 0.26), 7.0, true)
			draw_line(at - Vector2(9, 0), at + Vector2(9, 0), AMBER, 2.0, true)
	for x in [5, 1275]:
		for y in [179, 540]:
			var at := Vector2(x, y)
			draw_line(at - Vector2(0, 12), at + Vector2(0, 12), Color(AMBER, 0.3), 7.0, true)
			draw_line(at - Vector2(0, 8), at + Vector2(0, 8), AMBER, 2.0, true)
	for corner in [Vector2(8, 8), Vector2(1272, 8), Vector2(8, 712), Vector2(1272, 712)]:
		draw_circle(corner, 7.0, level.rim_outer.darkened(0.34), true, -1.0, true)
		draw_circle(corner, 5.0, level.rim_inner.darkened(0.18), false, 1.0, true)
		draw_line(corner + Vector2(-2, 2), corner + Vector2(2, -2), GOLD, 1.0, true)


func _draw_title() -> void:
	var accent: Color = level.portal_tint
	_glow(Vector2(640, 250), accent, 96.0)
	_center(Vector2(640, 238), "GEMHUNT", 96, INK)
	_center(Vector2(640, 312), "RICOCHET", 66, accent)
	_center(Vector2(640, 360), "Four worlds. Twenty arenas. One or two hunters.", 24, MUTED)
	var left: PackedStringArray = []
	for slot in 2:
		if level.pads.joined(slot):
			left.append("%s  READY" % Pads.PLAYER_NAMES[slot].to_upper())
	var join_line := "Press A on a pad to join the hunt"
	if not left.is_empty():
		join_line = "  ".join(left)
	_center(Vector2(640, 420), join_line, 20, CYAN)
	_center(Vector2(640, 466), "Press A again to open the arena list", 24, GOLD)
	_center(Vector2(640, 512), "A second controller can join before you start", 17, MUTED)
	var world_y := 566.0
	var cursor := 52.0
	for index in 4:
		var info: Dictionary = Layouts.WORLDS[index]
		var first := index * 5 + 1
		var unlocked := level.pads.max_unlocked >= first
		var tint: Color = info["accent"] if unlocked else Color("3a3f63")
		_bevel(Rect2(cursor, world_y - 26, 292, 52), Color("101830") if unlocked else Color("0b0f22"), tint, Color("08091d"))
		_center(Vector2(cursor + 146, world_y - 4), info["name"], 19, tint)
		_center(Vector2(cursor + 146, world_y + 15), "Arenas %d-%d" % [first, first + 4], 14, MUTED)
		cursor += 300.0
	for slot in level.player_count:
		if level.pads.joined(slot):
			var runner := _idle_runner(slot)
			_draw_runner_mark(runner, Pads.PLAYER_COLORS[slot], level.facing[slot])
	if left.is_empty():
		_center(Vector2(640, 636), "No controller yet. Press A on a pad.", 16, MUTED)
	_center(Vector2(640, 692), "F11 fullscreen    ESC exits", 14, MUTED)


func _idle_runner(slot: int) -> Vector2:
	var angle := title_air * 0.6 + slot * PI
	return Vector2(640, 132) + Vector2(cos(angle) * 150.0, sin(angle * 1.3) * 26.0)


func _draw_runner_mark(at: Vector2, tint: Color, aim: Vector2) -> void:
	var facing := aim.normalized() if aim != Vector2.ZERO else Vector2.DOWN
	_glow(at, tint, 24)
	draw_set_transform(at + Vector2(3, 7), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 18, Color("080817a0"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_circle(at, 15.0, tint, true, -1.0, true)
	draw_circle(at + facing * 6.0 - Vector2(0, 12), 6.0, Color("130e28"), true, -1.0, true)
	draw_circle(at + facing * 6.0 - Vector2(0, 12), 4.8, tint, true, -1.0, true)
	draw_line(at + facing * 9.0, at + facing * 24.0, tint.lightened(0.5), 2.6, true)


func _draw_select() -> void:
	var accent: Color = level.portal_tint
	_center(Vector2(640, 58), "SELECT ARENA", 34, accent)
	_center(Vector2(640, 88), "Clear the previous world to unlock the next", 16, MUTED)
	var top := 122.0
	for index in 4:
		var info: Dictionary = Layouts.WORLDS[index]
		var first := index * 5 + 1
		var unlocked := level.pads.max_unlocked >= first
		var tint: Color = info["accent"] if unlocked else Color("383d5e")
		_bevel(Rect2(52, top + index * 122, 1176, 100), Color("0d1126") if unlocked else Color("090b1a"), tint, Color("08091d"))
		_text(Vector2(78, top + index * 122 + 32), info["name"], 23, tint)
		_text(Vector2(78, top + index * 122 + 56), WORLD_TAGS[info["key"]], 15, MUTED)
		_text(Vector2(78, top + index * 122 + 78), "Arenas %d-%d" % [first, first + 4], 14, MUTED)
		if not unlocked:
			_text(Vector2(78, top + index * 122 + 96), "LOCKED", 13, Color("6a6f96"))
		for column in 5:
			var number := first + column
			var tile := Rect2(560 + column * 130, top + index * 122 + 18, 122, 64)
			var available := level.pads.is_unlocked(number)
			var chosen := number == level.sel_index + 1
			var border: Color = GOLD if chosen else (tint if available else Color("2b2f4c"))
			_bevel(tile, Color("16203f") if available else Color("0b0e20"), border, Color("07091a"))
			_center(tile.get_center() - Vector2(0, 8), "ARENA %d" % number, 16, INK if available else MUTED)
			var record := level.pads.record_for(number)
			var label := "LOCKED"
			if available:
				label = ("BEST %d" % int(record["best_points"])) if record.has("best_points") else "READY"
			_center(tile.get_center() + Vector2(0, 16), label, 13, GOLD if available and chosen else MUTED)
	_center(Vector2(640, 614), "Stick / D-pad to select arena     A play     X difficulty", 18, INK)
	var mode: Dictionary = level.difficulty()
	_center(Vector2(640, 642), "%s   /   %d lives   /   %ds gold bonus" % [mode["name"], mode["lives"], int(mode["team"])], 20, GOLD)
	_center(Vector2(640, 677), "LB  Effects %d%%     RB  Music %d%%" % [level.pads.effects_volume, level.pads.music_volume], 17, MUTED)


func _draw_portal(at: Vector2, left_side: bool, illustrate := false) -> void:
	var tint: Color = level.portal_tint
	var center := at + Vector2(6.0 if left_side else -6.0, 0.0)
	if level.shell_portals() or illustrate:
		draw_circle(center, 36.0, BANK, false, 3.0, true)
		_center(center + Vector2(0, 83), "SHOTS", 13, BANK)
	var pulse := 0.85 + 0.15 * sin(motion_time * 4.0)
	draw_set_transform(center, 0.0, Vector2(0.46, 1.0))
	for edge in range(8):
		draw_circle(Vector2.ZERO, 49.0 + edge * 3.2, Color(tint, 0.027), true, -1.0, true)
	draw_circle(Vector2.ZERO, 49.0, tint.darkened(0.78), true, -1.0, true)
	draw_circle(Vector2.ZERO, 38.0, tint.darkened(0.84), true, -1.0, true)
	for band in 4:
		var radius := 21.0 + fposmod(motion_time * 18.0 + band * 8.0, 31.0)
		draw_circle(Vector2.ZERO, radius, Color(tint, 0.20 + band * 0.09), false, 1.9, true)
	for spark in 7:
		var angle := motion_time * 2.3 + spark * TAU / 7.0
		var point := Vector2.from_angle(angle) * (24.0 + 15.0 * sin(angle * 1.4))
		draw_line(point, point.rotated(-0.26), Color(tint.lightened(0.5), 0.62), 2.3, true)
	draw_circle(Vector2.ZERO, 46.0, Color(tint, 0.35 * pulse), false, 8.0, true)
	draw_circle(Vector2.ZERO, 44.0, tint, false, 3.0, true)
	draw_circle(Vector2.ZERO, 41.0, tint.lightened(0.7), false, 1.4, true)
	var back := PI if left_side else 0.0
	draw_arc(Vector2.ZERO, 56.0, back - 1.1, back + 1.1, 28, tint.darkened(0.7), 17.0, true)
	draw_arc(Vector2.ZERO, 59.0, back - 1.1, back + 1.1, 28, tint.darkened(0.42), 4.0, true)
	for socket in [-1.0, 1.0]:
		var fixture := Vector2.from_angle(back + 1.04 * socket) * 57.0
		draw_circle(fixture, 10.0, tint.lightened(0.4), true, -1.0, true)
		draw_circle(fixture, 6.0, tint.darkened(0.7), true, -1.0, true)
		draw_circle(fixture, 3.5, tint, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


# Quantum Fortress fields: a linked pair of glowing rings you can run between.
func _draw_field(field: Level.Field) -> void:
	var tint: Color = level.portal_tint
	var pulse := 0.8 + 0.2 * sin(motion_time * 3.0)
	for node in [field.entry, field.exit]:
		_glow(node, tint, 46.0)
		draw_circle(node, 30.0, tint.darkened(0.84), true, -1.0, true)
		for ring in 3:
			var radius := 18.0 + fposmod(motion_time * 26.0 + ring * 8.0, 26.0)
			draw_arc(node, radius, 0.0, TAU, 26, Color(tint, 0.34 * pulse), 2.2, true)
		draw_circle(node, 30.0, tint, false, 3.0, true)
		draw_arc(node, 34.0, motion_time, motion_time + 1.4, 22, tint.lightened(0.5), 3.0, true)
		draw_arc(node, 34.0, motion_time + PI, motion_time + PI + 1.4, 22, tint.lightened(0.5), 3.0, true)
	draw_dashed_line(field.entry, field.exit, Color(tint, 0.12), 1.4, 16.0, false, true)


# Molten Core lava pools: warning rim, then open and molten.
func _draw_lava() -> void:
	for zone in level.lava:
		var at: Vector2 = zone["at"]
		var radius: float = zone["radius"]
		var boiling: bool = zone["charge"] > 0.0
		var warning: bool = zone["warn"] > 0.0
		var jitter := Vector2.from_angle(motion_time * 6.0 + at.x) * 2.4 if boiling else Vector2.ZERO
		var rim: Color = WARN if warning else (LAVA if boiling else LAVA.darkened(0.55))
		draw_circle(at + jitter, radius + 7.0, Color(rim, 0.30), true, -1.0, true)
		draw_circle(at, radius, Color(LAVA.darkened(0.7), 0.72), true, -1.0, true)
		if boiling:
			_glow(at, LAVA, radius * 0.7)
			draw_circle(at + jitter, radius * 0.55, Color("ffdf7a", 0.5), true, -1.0, true)
		for bubble in 8:
			var angle := bubble * TAU / 8.0 + at.x * 0.08
			var cycle := fposmod(motion_time * 0.9 + bubble * 0.27, 1.0)
			var point := at + Vector2.from_angle(angle) * radius * (0.15 + cycle * 0.68)
			var size := (3.0 + 5.0 * cycle) * (1.0 - cycle)
			draw_circle(point, size, Color(AMBER, 0.68 * (1.0 - cycle)), false, 1.6, true)
			if bubble % 2 == 0:
				draw_circle(point + Vector2(0, -12.0 * cycle), 2.0, Color(GOLD, (1.0 - cycle) * 0.8), true, -1.0, true)
		for crack in 6:
			var angle := crack * TAU / 6.0 + at.y * 0.02
			var point := at + Vector2.from_angle(angle) * radius * 0.72
			draw_line(at, point, Color("ff8a3d", 0.45), 2.2, true)
		draw_circle(at, radius, rim, false, 2.4, true)
		if warning:
			draw_arc(at, radius + 11.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - zone["warn"] / level.eruption_warning()), 32, WARN, 2.4, true)


func _draw_eruptions() -> void:
	for vent in level.eruptions:
		var at: Vector2 = vent["at"]
		if vent["warn"] > 0.0:
			var pulse := 0.5 + 0.5 * sin(motion_time * 14.0)
			draw_circle(at, 40.0, Color(WARN, 0.22 + 0.2 * pulse), true, -1.0, true)
			draw_circle(at, 40.0, WARN, false, 2.4, true)
			draw_arc(at, 44.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - vent["warn"] / level.eruption_warning()), 32, AMBER, 2.6, true)
		else:
			draw_circle(at, 22.0, Color(LAVA.darkened(0.6), 0.5), true, -1.0, true)
			draw_circle(at, 12.0, Color(LAVA, 0.4), true, -1.0, true)


func _draw_wall(wall: Wall) -> void:
	draw_set_transform(wall.center, wall.angle)
	var face := Rect2(-wall.size * 0.5, wall.size)
	if not wall.present:
		var tint := level.portal_tint
		if wall.closing > 0.0:
			tint = AMBER
		draw_rect(face, Color(tint, 0.05 + wall.closing * 0.22), true)
		draw_rect(face, Color(tint, 0.32 + wall.closing * 0.6), false, 2.0)
		if wall.closing > 0.0:
			draw_rect(Rect2(face.position, Vector2(face.size.x * wall.closing, face.size.y)), Color(tint, 0.25))
		draw_set_transform(Vector2.ZERO)
		return
	draw_rect(Rect2(face.position + Vector2(2, 5), face.size).grow(2.0), Color("07081799"))
	var solid := world_wall_color(false)
	var energy := world_wall_color(true)
	match wall.kind:
		Wall.Kind.SOLID:
			_bevel(face, solid.darkened(0.35), solid, Color("0d0c30"))
			_bevel(face.grow(-5.0), solid.darkened(0.5), solid.darkened(0.2), Color("100d31"))
		Wall.Kind.RICOCHET:
			_bevel(face, Color("353046"), Color("d3c2e7"), Color("131229"))
			for x in range(int(face.position.x) + 5, int(face.end.x) - 13, 15):
				_poly([Vector2(x, 5), Vector2(x + 5, 5), Vector2(x + 13, -5), Vector2(x + 8, -5)], Color("f4b943"))
		Wall.Kind.ENERGY:
			_bevel(face, Color("123952be"), energy, Color("10243d"))
			draw_line(Vector2(face.position.x, 0), Vector2(face.end.x, 0), Color(energy, 0.25), 10.0, true)
			for x in range(int(face.position.x) + 8, int(face.end.x) - 5, 8):
				draw_circle(Vector2(x, 3), 1.25, energy, true, -1.0, true)
				draw_circle(Vector2(x + 3, -3), 1.0, Color(energy, 0.7), true, -1.0, true)
	var cap := Color("8aeaff") if wall.kind == Wall.Kind.ENERGY else Color("a198d7")
	for x in [face.position.x + 2, face.end.x - 6]:
		_bevel(Rect2(x, face.position.y, 4, face.size.y), cap.darkened(0.43), cap, Color("25223f"))
	draw_set_transform(Vector2.ZERO)
	if level.world_key == "frozen" and wall.kind == Wall.Kind.RICOCHET:
		_draw_crystal_facet(wall.center, wall.angle + 0.5)


func world_wall_color(energy: bool) -> Color:
	if energy:
		match level.world_key:
			"frozen": return Color("9be7ff")
			"molten": return Color("ffb03d")
			"quantum": return QUANTA
			_: return CYAN
	match level.world_key:
		"frozen": return Color("bfe6ff")
		"molten": return Color("ff9a52")
		"quantum": return Color("cdb3ff")
		_: return Color("8583f9")


func _draw_hazards() -> void:
	if level.aim_time > 0.0:
		_draw_warning(level.shooter, level.aim_direction, level.aim_time)
		if level.world_key == "quantum":
			for angle in [-0.22, 0.22]:
				var direction := level.aim_direction.rotated(angle)
				var origin := level.shooter + level.aim_direction * 42.0
				draw_dashed_line(origin, level.warning_end(origin, direction), Color(AMBER, 0.65), 1.5, 10.0, false, true)
	if level.sentry_warning > 0.0:
		_draw_warning(level.sentry, level.sentry_aim, level.sentry_warning)
	var heading := 0.0 if level.patrol_direction > 0.0 else PI
	_draw_tank(level.patrol, heading, turret_angles[0], level.patrol_off > 0.0)
	var disabled := level.disabled_time > 0.0
	_draw_tank(level.shooter, 0.2, turret_angles[1], disabled)
	if level.sentry.is_finite():
		_draw_tank(level.sentry, PI, turret_angles[2], level.sentry_off > 0.0)
	if level.level_number >= Level.SHOT_UNLOCK:
		var tanks := [level.shooter, level.patrol, level.sentry]
		for index in tanks.size():
			if tanks[index].is_finite() and not level.rewarded_tanks[index]:
				_draw_gem(tanks[index] + Vector2(31, -29), GOLD, 6.0, false)
	if disabled:
		_center(level.shooter + Vector2(0, 44), "OFFLINE  %.1fs" % level.disabled_time, 13, BANK)
	for shell in level.shells:
		var tint := BANK if shell.bounced else AMBER
		if shell.owner >= 0:
			tint = CYAN
		elif level.world_key == "quantum" and not shell.bounced:
			# Elite fire reads violet so it stands apart from ordinary shells.
			tint = QUANTA
		var at: Vector2 = shell.position
		var tail: Vector2 = shell.velocity.normalized() * 29.0
		draw_line(at - tail, at, Color(tint, 0.16), 11.0, true)
		draw_line(at - tail, at, tint, 2.1, true)
		_glow(at, tint, 7.0)
		draw_line(at - tail.normalized() * 5.0, at, INK, 4.0, true)


func _draw_warning(at: Vector2, direction: Vector2, remaining: float) -> void:
	var origin := at + direction * 33.0
	var end := level.warning_end(origin, direction)
	draw_line(origin, end, Color(RED, 0.16), 9.0, true)
	draw_dashed_line(origin, end, AMBER, 1.8, 10.0, false, true)
	draw_circle(end, 4.0, AMBER, false, 1.3, true)
	draw_arc(at, 30.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - remaining / level.aim_duration()), 32, AMBER, 2.0, true)


func _draw_tank(at: Vector2, heading: float, turret: float, disabled: bool) -> void:
	var steel := Color("756d92")
	var hot := RED
	if disabled:
		hot = BANK
	elif level.world_key == "frozen":
		hot = Color("7fe9ff")
	elif level.world_key == "molten":
		hot = Color("ff8a3d")
	elif level.world_key == "quantum":
		hot = QUANTA
	var body := Color("9a2737") if not disabled else Color("49405d")
	if level.world_key == "frozen":
		body = Color("25455c") if not disabled else body
	elif level.world_key == "molten":
		body = Color("54231a") if not disabled else body
	elif level.world_key == "quantum":
		body = Color("3c2358") if not disabled else body
	draw_set_transform(at + Vector2(3, 6), heading)
	draw_rect(Rect2(-24, -22, 48, 44).grow(2), Color("050614a0"))
	draw_set_transform(at, heading)
	for y in [-20, 11]:
		_bevel(Rect2(-24, y, 48, 9), Color("282638"), steel, Color("0c0b19"))
		for x in range(-20, 24, 7):
			draw_line(Vector2(x, y + 1), Vector2(x, y + 8), Color("66607d"), 1.4, true)
	_bevel(Rect2(-21, -12, 42, 24), body, hot, Color("4a1228"))
	for x in [-15, 15]:
		for y in [-9, 9]:
			draw_circle(Vector2(x, y), 2.0, Color("ffd4ce"), true, -1.0, true)
	draw_set_transform(at, turret)
	_bevel(Rect2(6, -5, 24, 10), Color("6b2438"), Color("f59a9c"), Color("250e23"))
	_bevel(Rect2(25, -6, 7, 12), hot.darkened(0.24), hot.lightened(0.42), Color("27213a"))
	draw_circle(Vector2.ZERO, 13.0, Color("3c182c"), true, -1.0, true)
	draw_circle(Vector2.ZERO, 11.0, body, true, -1.0, true)
	draw_arc(Vector2.ZERO, 10.5, -PI, 0.3, 22, hot.lightened(0.3), 1.5, true)
	draw_circle(Vector2(1, -1), 5.0, hot, true, -1.0, true)
	draw_circle(Vector2(1, -1), 2.0, Color("fff1e3"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	if level.world_key == "quantum" and not disabled:
		# An elite crest marks the three-round Quantum shooters.
		_poly([at + Vector2(0, -44), at + Vector2(-10, -30), at + Vector2(0, -25), at + Vector2(10, -30)], QUANTA)
		draw_circle(at + Vector2(0, -33), 2.4, GOLD, true, -1.0, true)


func _draw_gem(at: Vector2, tint: Color, radius: float, shield: bool) -> void:
	_glow(at, tint, radius * (1.22 + 0.1 * sin(motion_time * 4.0)))
	var top := at + Vector2(0, -radius)
	var right := at + Vector2(radius * 0.82, -2.0)
	var bottom := at + Vector2(0, radius + 2)
	var left := at + Vector2(-radius * 0.82, -2.0)
	var mid := at + Vector2(0, -2.0)
	draw_circle(at + Vector2(3, 9), radius * 0.75, Color("08081898"), true, -1.0, true)
	_poly([top, right, bottom, left], tint.darkened(0.54))
	_poly([top, mid, left], tint.lightened(0.6))
	_poly([top, right, mid], tint)
	_poly([left, mid, bottom], tint.darkened(0.09))
	_poly([mid, right, bottom], tint.darkened(0.29))
	draw_polyline(PackedVector2Array([top, right, bottom, left, top]), tint.lightened(0.57), 1.3, true)
	if shield:
		_poly([at + Vector2(-5, -5), at + Vector2(0, -7), at + Vector2(5, -5), at + Vector2(4, 2), at + Vector2(0, 5), at + Vector2(-4, 2)], Color("d1ffdf"))


# A frozen extra facet marks crystal banks without changing their reflection logic.
func _draw_crystal_facet(at: Vector2, angle: float) -> void:
	draw_set_transform(at, angle)
	_poly([Vector2(-18, 0), Vector2(0, -9), Vector2(18, 0), Vector2(0, 9)], Color(FROST, 0.5))
	draw_line(Vector2(-14, 0), Vector2(14, 0), Color(FROST, 0.8), 1.4, true)
	draw_set_transform(Vector2.ZERO)


func _draw_team_ring() -> void:
	var at := level.team_hint
	var remaining := level.team_time / level.team_window() * 8.0
	for index in 8:
		var start := -PI / 2 + index * TAU / 8 + 0.08
		var span := TAU / 8 - 0.16
		draw_arc(at, 31, start, start + span, 12, Color(GOLD, 0.24), 2.5, true)
		var amount := clampf(remaining - index, 0.0, 1.0)
		if amount > 0.0:
			draw_arc(at, 31, start, start + span * amount, 12, Color(GOLD, 0.26), 7.5, true)
			draw_arc(at, 31, start, start + span * amount, 12, Color("fff0a3"), 2.8, true)


func _draw_player(slot: int) -> void:
	var at := level.positions[slot]
	var color: Color = Pads.PLAYER_COLORS[slot]
	if level.ammo[slot]:
		var tip := at + level.facing[slot] * 34.0
		var wing := level.facing[slot].orthogonal() * 5.0
		var base := tip - level.facing[slot] * 8.0
		_poly([tip, base - wing, base + wing], CYAN)
	var move := level.moving[slot]
	var facing := level.facing[slot]
	var side := -1.0 if facing.x < -0.05 else 1.0
	var gait := sin(stride[slot]) * move
	var lift := absf(cos(stride[slot])) * move
	if level.shield_time[slot] > 0.0:
		_glow(at, color, 33)
		draw_circle(at, 33, Color(color, 0.12), true, -1.0, true)
		draw_circle(at, 33, color.lightened(0.46), false, 2.0, true)
		for tile in 6:
			var angle := tile * TAU / 6.0
			draw_arc(at, 29, angle + 0.12, angle + 0.80, 9, Color(color, 0.38), 1.1, true)
	elif level.protection[slot] > 0.0:
		for part in 4:
			var angle := motion_time * 2.0 + part * TAU / 4.0
			draw_arc(at, 27, angle, angle + 0.8, 10, color.lightened(0.48), 1.8, true)
	draw_set_transform(at + Vector2(0, 15), 0.0, Vector2(1.0, 0.36))
	draw_circle(Vector2.ZERO, 20, Color("080817a0"), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	if move > 0.35:
		for trail in 3:
			var tail := at + Vector2(0, trail * 7 - 8) - facing * 14.0
			draw_line(tail - facing * (23 + trail * 5) * move, tail, Color(color, 0.34 - trail * 0.06), 1.35, true)
	if level.world_key == "frozen" and level.float_velocity[slot].length() > 40.0:
		var slide := level.float_velocity[slot].normalized()
		draw_set_transform(at, 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, 17.0, Color(FROST, 0.14), false, 2.0, true)
		draw_set_transform(Vector2.ZERO)
		draw_line(at - slide * 26.0, at - slide * 12.0, Color(FROST, 0.3), 1.4, true)
		for spark in 6:
			var distance := fposmod(motion_time * 60.0 + spark * 9.0, 55.0)
			var point := at - slide * (12.0 + distance) + slide.orthogonal() * sin(spark * 2.0) * 10.0
			draw_circle(point, 2.4, Color(FROST, 0.7 * (1.0 - distance / 55.0)), true, -1.0, true)
	draw_set_transform(at + Vector2(0, -lift * 2.0), facing.y * 0.09, Vector2(side, 1))
	var hip := Vector2(-2, 5)
	var shoulder := Vector2(2, -7)
	_limb(hip, Vector2(2 - gait * 9, 11), Vector2(-4 - gait * 13, 18 - lift * 3), color.darkened(0.27))
	_limb(shoulder, Vector2(7 + gait * 8, -1), Vector2(13 + gait * 11, -5), color.darkened(0.27))
	_limb(hip, Vector2(2 + gait * 10, 11), Vector2(4 + gait * 14, 18 - (1.0 - lift) * move * 4), color)
	_joint(hip, shoulder, 9.0, color)
	_limb(shoulder, Vector2(-6 - gait * 7, 0), Vector2(-2 - gait * 11, -1), color)
	draw_circle(Vector2(6, -15), 8.0, Color("130e28"), true, -1.0, true)
	draw_circle(Vector2(6, -15), 6.8, color, true, -1.0, true)
	draw_arc(Vector2(6, -15), 5.8, -PI, -0.4, 12, color.lightened(0.56), 1.45, true)
	draw_line(Vector2(8, -15), Vector2(12, -14), Color("fff5df"), 2.3, true)
	draw_set_transform(Vector2.ZERO)


func _limb(start: Vector2, joint: Vector2, tip: Vector2, tint: Color) -> void:
	_joint(start, joint, 5.0, tint)
	_joint(joint, tip, 5.0, tint)
	draw_circle(joint, 2.3, tint.lightened(0.62), true, -1.0, true)


func _joint(start: Vector2, end: Vector2, weight: float, tint: Color) -> void:
	draw_line(start, end, Color("141129"), weight + 3.0, true)
	draw_line(start, end, tint.darkened(0.18), weight, true)
	draw_line(start + Vector2(0, -0.8), end + Vector2(0, -0.8), tint.lightened(0.36), weight * 0.36, true)


func _draw_hud() -> void:
	var accent: Color = level.portal_tint
	_text(Vector2(37, 33), "LEVEL %d" % level.level_number, 20, INK)
	_text(Vector2(37, 51), "ARENA %d/%d" % [level.level_number, Layouts.LAST_LEVEL], 12, MUTED)
	_center(Vector2(214, 24), level.world_name, 12, accent)
	_center(Vector2(214, 40), level.level_name, 13, INK)
	_draw_gem(Vector2(592, 27), GOLD, 9, false)
	_center(Vector2(652, 34), "%d / %d" % [level.points, Level.GOAL], 20, INK)
	_bevel(Rect2(570, 43, 140, 7), Color("101832"), Color("818ba7"), Color("08091d"))
	if level.points > 0:
		draw_rect(Rect2(572, 45, 136.0 * minf(1.0, float(level.points) / Level.GOAL), 3), GOLD)
	_heart(Vector2(1201, 30))
	_text(Vector2(1220, 37), str(level.lives), 21, INK)
	for slot in level.player_count:
		var tint: Color = Pads.PLAYER_COLORS[slot]
		var width := 42 + mini(level.charges[slot], 5) * 17
		var x := 32.0 if slot == 0 else 1246.0 - width
		_text(Vector2(x, 689), "P%d" % (slot + 1), 18, tint)
		if level.pads.joined(slot):
			var count := level.charges[slot]
			for icon in maxi(1, mini(count, 5)):
				_badge(Vector2(x + 36 + icon * 17, 682), tint, count > 0)
			if count > 5:
				_text(Vector2(x + 121, 687), "+%d" % (count - 5), 12, tint)
		if level.ammo[slot]:
			_center(Vector2(205 if slot == 0 else 1075, 689), "X  READY", 16, tint)
	_text(Vector2(1024, 36), "F1 / VIEW   Rules", 14, MUTED)
	if level.team_time > 0.0:
		var runner := level.bonus_slot()
		var prompt := "GRAB GOLD FOR +2"
		if level.player_count == 2:
			prompt = "%s   %s" % [Pads.PLAYER_NAMES[runner].to_upper(), prompt]
		_center(Vector2(640, 668), prompt, 16, Pads.PLAYER_COLORS[runner])
	var effects: PackedStringArray = []
	if level.phase_left > 0.0:
		effects.append("PHASE %.1f" % level.phase_left)
	if level.slow_left > 0.0:
		effects.append("SLOW %.1f" % level.slow_left)
	if not effects.is_empty():
		_center(Vector2(375, 35), "    ".join(effects), 15, CYAN)
	if status_time > 0.0:
		_center(Vector2(640, 690), status, 15, status_color)


func _badge(at: Vector2, tint: Color, filled: bool) -> void:
	var points := PackedVector2Array([at + Vector2(-6, -6), at + Vector2(0, -8), at + Vector2(6, -6), at + Vector2(5, 3), at + Vector2(0, 7), at + Vector2(-5, 3), at + Vector2(-6, -6)])
	if filled:
		_glow(at, tint, 7.0)
		draw_colored_polygon(points, tint.darkened(0.16))
	draw_polyline(points, tint.lightened(0.48), 1.2, true)


func _heart(at: Vector2) -> void:
	_glow(at, RED, 10)
	draw_circle(at + Vector2(-4, -3), 5.4, RED, true, -1.0, true)
	draw_circle(at + Vector2(4, -3), 5.4, RED, true, -1.0, true)
	_poly([at + Vector2(-9, -1), at + Vector2(9, -1), at + Vector2(0, 9)], RED)
	draw_circle(at + Vector2(-5, -4), 1.4, Color("ffc7ce"), true, -1.0, true)


func _draw_overlay() -> void:
	if level.phase == Level.Phase.READY:
		if level.pads.joined(0):
			_panel("GemHunt: Ricochet", "Menu / Start to play solo", "Press A on a second controller for two players", CYAN)
		else:
			_panel("GemHunt: Ricochet", "Press A to join", "Play solo or with a second controller", CYAN)
	elif level.phase == Level.Phase.COMPLETE:
		var result := "%d gold points  /  %d lives left" % [level.points, level.lives]
		var accent: Color = level.portal_tint
		if level.has_next_level():
			var next := level.level_number + 1
			var into_world := Layouts.world_for(next)
			var message := "Press A for Arena %d" % next
			if int(next) == int(Layouts.first_level_of_world(Layouts.world_index_for(next))):
				message = "Press A to enter %s" % into_world["name"]
			_panel("Arena %d cleared" % level.level_number, result, message, accent)
		elif level.practice_level > 0:
			_panel("Arena cleared", result, "Press A to play again", accent)
		else:
			_panel("All 20 arenas cleared", "Four worlds conquered  /  %d lives left" % level.lives, "Press A to start a new run", GOLD)
	elif level.phase == Level.Phase.GAME_OVER:
		var action := "A retry this arena   /   B select arena" if level.practice_level == 0 else "Press A to try again"
		_panel("Game over", "%s  /  Level %d  /  %d of %d gold points" % [level.world_name, level.level_number, level.points, Level.GOAL], action, RED)
	elif not level.controllers_ready():
		_panel("Controller disconnected", "Press A on a controller to fill the open slot", "Your run will resume", INK)

	if level.phase in [Level.Phase.COMPLETE, Level.Phase.GAME_OVER]:
		_bevel(Rect2(380, 447, 520, 96), Color("11152f"), Color("7d83b0"), Color("27264b"))
		var bonus_label := "GOLD BONUSES" if level.player_count == 1 else "TEAMWORK BONUSES"
		_center(Vector2(640, 476), "%s    %d" % [bonus_label, level.combos], 18, GOLD)
		for slot in level.player_count:
			var detail := "%s    %d gold    %d stuns" % [Pads.PLAYER_NAMES[slot], level.collected[slot], level.stuns[slot]]
			var x := 640 if level.player_count == 1 else 515 + slot * 250
			_center(Vector2(x, 516), detail, 16, Pads.PLAYER_COLORS[slot])
		if level.phase == Level.Phase.COMPLETE:
			var record: Dictionary = level.pads.record_for(level.level_number)
			if record.has("best_points"):
				_center(Vector2(640, 540), "LOCAL BEST  %d points" % int(record["best_points"]), 13, MUTED)


func _panel(title: String, detail: String, action: String, color: Color) -> void:
	var panel := Rect2(380, 286, 520, 151)
	draw_rect(Level.ARENA, Color("08091876"))
	_bevel(panel, Color("11152f"), Color("7d83b0"), Color("27264b"))
	_center(Vector2(640, 335), title, 34, color)
	_center(Vector2(640, 373), detail, 19, INK)
	_center(Vector2(640, 405), action, 16, MUTED)


func _bevel(rect: Rect2, fill: Color, highlight: Color, shadow: Color) -> void:
	draw_rect(rect, fill)
	draw_line(rect.position, rect.position + Vector2(rect.size.x, 0), highlight, 1.5, true)
	draw_line(rect.position, rect.position + Vector2(0, rect.size.y), highlight, 0.9, true)
	draw_line(rect.end, rect.end - Vector2(rect.size.x, 0), shadow, 1.7, true)
	draw_line(rect.end, rect.end - Vector2(0, rect.size.y), shadow, 1.2, true)


func _glow(at: Vector2, tint: Color, radius: float) -> void:
	for layer in 5:
		draw_circle(at, radius * (1.0 + layer * 0.29), Color(tint, 0.08 - 0.012 * layer), true, -1.0, true)


func _poly(points: Array, tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), tint)


func _text(at: Vector2, value: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color("090b21"))
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _center(at: Vector2, value: String, size: int, color: Color) -> void:
	var width := ThemeDB.fallback_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(at - Vector2(width / 2.0, 0), value, size, color)
