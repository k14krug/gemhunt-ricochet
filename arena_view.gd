extends Node2D

const Level = preload("res://level_one.gd")
const Pads = preload("res://local_pads.gd")
const Wall = preload("res://arena_wall.gd")
const FLOOR = preload("res://arena_floor.gdshader")
const INK := Color("f1f5ff")
const MUTED := Color("a3b0d0")
const GOLD := Color("ffca42")
const GREEN := Color("59ff87")
const RED := Color("fb4e53")
const AMBER := Color("ff974f")
const BANK := Color("dc9aff")
const CYAN := Color("3cfafa")
const POWER_COLORS := {
	"Slow": Color("539bff"), "Clear": BANK, "Phase": INK,
	"Vanish": Color("ff7cba"), "Wings": GOLD, "Life": RED
}
const EFFECT_COLORS := {
	&"gold": GOLD, &"team": GOLD, &"green": GREEN, &"shield": CYAN, &"block": CYAN,
	&"shot": AMBER, &"bounce": AMBER, &"disable": BANK, &"tank": RED, &"wall_hit": AMBER,
	&"shot_hit": RED, &"ricochet_hit": BANK, &"portal": CYAN, &"portal_out": CYAN
}
const STATUS_TEXT := {
	&"block": "shield blocked a shot", &"tank": "hit by tank",
	&"shot_hit": "hit by a shell", &"ricochet_hit": "hit by a ricochet"
}

class Burst:
	var at: Vector2
	var color: Color
	var remaining := 0.44

	func _init(location: Vector2, tint: Color) -> void:
		at = location
		color = tint


@onready var level: Level = get_parent()
var bursts: Array[Burst] = []
var status := ""
var status_color := INK
var status_time := 0.0
var motion_time := 0.0
var stride: Array[float] = [0.0, 0.0]
var turret_angles: Array[float] = [PI / 2, PI, PI]


func _ready() -> void:
	var floor_panel := ColorRect.new()
	floor_panel.position = Level.ARENA.position
	floor_panel.size = Level.ARENA.size
	floor_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floor_panel.z_index = -1
	var surface := ShaderMaterial.new()
	surface.shader = FLOOR
	floor_panel.material = surface
	add_child(floor_panel)


func _process(delta: float) -> void:
	if level.rules_open:
		return
	motion_time += delta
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
		bursts.append(Burst.new(at, EFFECT_COLORS[cue]))
	if STATUS_TEXT.has(cue):
		_set_status("%s %s" % [Pads.PLAYER_NAMES[slot], STATUS_TEXT[cue]], EFFECT_COLORS[cue])
	elif cue == &"team":
		_set_status("+2 GOLD BONUS" if level.player_count == 1 else "+2 TEAMWORK", GOLD)
	elif cue == &"disable":
		_set_status("TANK OFFLINE", BANK)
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
	for at in level.portals:
		_draw_portal(at, at.x < 640.0)
	for wall in level.walls:
		_draw_wall(wall)
	if level.phase != Level.Phase.READY:
		_draw_hazards()
		for at in level.gold:
			_draw_gem(at, GOLD, 13.0, false)
		if level.green_cooldown <= 0.0:
			_draw_gem(level.green_home, GREEN, 12.0, true)
		if level.power_at.is_finite():
			_draw_power()
		if level.team_time > 0.0 and level.team_hint.is_finite():
			_draw_team_ring()
		for burst in bursts:
			var fade := burst.remaining / 0.44
			var radius := lerpf(36.0, 7.0, fade)
			draw_arc(burst.at, radius, 0.0, TAU, 28, Color(burst.color, fade), 2.0, true)
			for spark in 7:
				var direction := Vector2.from_angle(TAU * spark / 7.0)
				draw_line(burst.at + direction * (radius + 1), burst.at + direction * (radius + 7), Color(burst.color, fade), 1.5, true)
	for slot in level.player_count:
		if level.pads.joined(slot):
			_draw_player(slot)
	_draw_hud()
	_draw_overlay()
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


func _draw_rules() -> void:
	draw_rect(Level.ARENA, Color("050919df"))
	_bevel(Rect2(76, 42, 1128, 636), Color("10172e"), CYAN, Color("171f46"))
	_text(Vector2(112, 96), "How to play", 34, INK)
	_bevel(Rect2(112, 117, 1056, 70), Color("182441"), Color("3b5276"), Color("0b1329"))
	_draw_gem(Vector2(140, 150), GOLD, 13.0, false)
	_text(Vector2(167, 146), "Score %d points to clear an arena" % Level.GOAL, 22, GOLD)
	_text(Vector2(167, 172), "Collect gold and dodge tanks and their shots.", 17, INK)
	_heart(Vector2(697, 151))
	_text(Vector2(722, 146), "Start each run with %d lives" % Level.STARTING_LIVES, 22, RED.lightened(0.2))
	_text(Vector2(722, 172), "A hit costs one life. In co-op, you share lives.", 17, INK)
	draw_line(Vector2(640, 211), Vector2(640, 610), Color("324266"))

	_text(Vector2(112, 224), "Controls", 22, CYAN)
	var controls := [
		["Left stick", "Move. Your shot goes where you face."],
		["A", "Use a shield charge. Green gems add a charge."],
		["X", "Fire an earned shot to stun a tank (Level %d+)." % Level.SHOT_UNLOCK],
		["A on results", "Continue to the next arena or start a new run."]
	]
	for index in controls.size():
		var y := 255 + index * 29
		_text(Vector2(112, y), controls[index][0], 17, INK)
		_text(Vector2(232, y), controls[index][1], 17, MUTED)

	_text(Vector2(112, 403), "Gold bonus", 22, GOLD)
	var bonus_example := "Two gems in %d seconds earn %d points" % [int(Level.TEAM_WINDOW), 2 + Level.TEAM_BONUS]
	_text(Vector2(112, 437), bonus_example, 20, INK)
	_text(Vector2(112, 467), "1 per gem + %d bonus. The ring shows the time left." % Level.TEAM_BONUS, 17, MUTED)
	_text(Vector2(112, 496), "Solo", 17, INK)
	_text(Vector2(232, 496), "Grab the next gold gem yourself.", 17, MUTED)
	_text(Vector2(112, 524), "Co-op", 17, INK)
	_text(Vector2(232, 524), "Your partner grabs the next gold gem.", 17, MUTED)
	_text(Vector2(112, 563), "From Level %d, the player who finishes the pair earns a shot." % Level.SHOT_UNLOCK, 17, MUTED)
	_text(Vector2(112, 589), "Your shots pass safely through your partner.", 17, MUTED)

	_draw_rules_arena()
	_draw_rules_powers()
	draw_line(Vector2(112, 622), Vector2(1168, 622), Color("324266"))
	_center(Vector2(640, 653), "F1 or View / Back to return to the game", 18, CYAN)


func _draw_rules_arena() -> void:
	_text(Vector2(668, 224), "Read the arena", 22, CYAN)
	var rows := [
		["Amber line", "A tank is about to fire. Step out of the line.", AMBER],
		["Striped wall", "Bounces shots. Purple rebounds can stun tanks.", GOLD],
		["Solid wall", "Blocks players and shots.", Color("aaa8ff")],
		["Blue barrier", "Players can run through. Shots stop.", Color("85d1ff")],
		["Cyan portal", "Run in to cross the arena. In Levels 8 and 10,", CYAN]
	]
	for index in rows.size():
		var y := 255 + index * 27
		_text(Vector2(668, y), rows[index][0], 17, rows[index][2])
		_text(Vector2(787, y), rows[index][1], 17, MUTED)
	_text(Vector2(787, 385), "portals marked SHOTS also carry shots.", 17, MUTED)


func _draw_rules_powers() -> void:
	_text(Vector2(668, 420), "Power pickups", 22, CYAN)
	var powers := [
		["Slow", "Slows tanks and enemy shots."],
		["Clear", "Removes enemy shots."],
		["Phase", "Lets players run through walls."],
		["Vanish", "Temporarily disables the main shooter."],
		["Wings", "Combines those four powers and adds a shield."],
		["Life", "Adds one life. Watch for a heart at two lives."]
	]
	for index in powers.size():
		var y := 449 + index * 29
		var kind: String = powers[index][0]
		_draw_power_icon(Vector2(681, y - 7), kind, 8.0)
		_text(Vector2(708, y), kind, 17, INK)
		_text(Vector2(787, y), powers[index][1], 17, MUTED)


func _draw_rim() -> void:
	var rim := Level.ARENA
	draw_rect(rim.grow(4.0), Color("0a0a1b"), false, 8.0)
	draw_rect(rim.grow(2.0), Color("555787"), false, 4.0)
	draw_rect(rim, Color("9494c4"), false, 1.0)
	draw_rect(rim.grow(-2.0), Color("333262"), false, 1.0)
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
		draw_circle(corner, 7.0, Color("373956"), true, -1.0, true)
		draw_circle(corner, 5.0, Color("9b91b9"), false, 1.0, true)
		draw_line(corner + Vector2(-2, 2), corner + Vector2(2, -2), GOLD, 1.0, true)


func _draw_portal(at: Vector2, left_side: bool) -> void:
	var center := at + Vector2(6.0 if left_side else -6.0, 0.0)
	if level.shell_portals():
		draw_circle(center, 36.0, BANK, false, 3.0, true)
		_center(center + Vector2(0, 83), "SHOTS", 13, BANK)
	var pulse := 0.85 + 0.15 * sin(motion_time * 4.0)
	draw_set_transform(center, 0.0, Vector2(0.46, 1.0))
	for edge in range(8):
		draw_circle(Vector2.ZERO, 49.0 + edge * 3.2, Color(CYAN, 0.027), true, -1.0, true)
	draw_circle(Vector2.ZERO, 49.0, Color("043642"), true, -1.0, true)
	draw_circle(Vector2.ZERO, 38.0, Color("072133"), true, -1.0, true)
	for band in 4:
		var radius := 21.0 + fposmod(motion_time * 18.0 + band * 8.0, 31.0)
		draw_circle(Vector2.ZERO, radius, Color(CYAN, 0.20 + band * 0.09), false, 1.9, true)
	draw_circle(Vector2.ZERO, 46.0, Color(CYAN, 0.35 * pulse), false, 8.0, true)
	draw_circle(Vector2.ZERO, 44.0, CYAN, false, 3.0, true)
	draw_circle(Vector2.ZERO, 41.0, Color("c3ffff"), false, 1.4, true)
	var back := PI if left_side else 0.0
	draw_arc(Vector2.ZERO, 56.0, back - 1.1, back + 1.1, 28, Color("555479"), 17.0, true)
	draw_arc(Vector2.ZERO, 59.0, back - 1.1, back + 1.1, 28, Color("8e90b2"), 4.0, true)
	for socket in [-1.0, 1.0]:
		var fixture := Vector2.from_angle(back + 1.04 * socket) * 57.0
		draw_circle(fixture, 10.0, Color("aeb4d1"), true, -1.0, true)
		draw_circle(fixture, 6.0, Color("4b507a"), true, -1.0, true)
		draw_circle(fixture, 3.5, CYAN, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


func _draw_wall(wall: Wall) -> void:
	draw_set_transform(wall.center, wall.angle)
	var face := Rect2(-wall.size * 0.5, wall.size)
	draw_rect(Rect2(face.position + Vector2(2, 5), face.size).grow(2.0), Color("07081799"))
	match wall.kind:
		Wall.Kind.SOLID:
			_bevel(face, Color("29205a"), Color("8583f9"), Color("0d0c30"))
			_bevel(face.grow(-5.0), Color("211d50"), Color("514caa"), Color("100d31"))
		Wall.Kind.RICOCHET:
			_bevel(face, Color("353046"), Color("d3c2e7"), Color("131229"))
			for x in range(int(face.position.x) + 5, int(face.end.x) - 13, 15):
				_poly([Vector2(x, 5), Vector2(x + 5, 5), Vector2(x + 13, -5), Vector2(x + 8, -5)], Color("f4b943"))
		Wall.Kind.ENERGY:
			_bevel(face, Color("123952be"), Color("559bd1"), Color("10243d"))
			draw_line(Vector2(face.position.x, 0), Vector2(face.end.x, 0), Color(CYAN, 0.25), 10.0, true)
			for x in range(int(face.position.x) + 8, int(face.end.x) - 5, 8):
				draw_circle(Vector2(x, 3), 1.25, CYAN, true, -1.0, true)
				draw_circle(Vector2(x + 3, -3), 1.0, Color(CYAN, 0.7), true, -1.0, true)
	var cap := Color("8aeaff") if wall.kind == Wall.Kind.ENERGY else Color("a198d7")
	for x in [face.position.x + 2, face.end.x - 6]:
		_bevel(Rect2(x, face.position.y, 4, face.size.y), cap.darkened(0.43), cap, Color("25223f"))
	draw_set_transform(Vector2.ZERO)


func _draw_hazards() -> void:
	if level.aim_time > 0.0:
		_draw_warning(level.shooter, level.aim_direction, level.aim_time)
	if level.sentry_warning > 0.0:
		_draw_warning(level.sentry, level.sentry_aim, level.sentry_warning)
	var heading := 0.0 if level.patrol_direction > 0.0 else PI
	_draw_tank(level.patrol, heading, turret_angles[0], level.patrol_off > 0.0)
	var disabled := level.disabled_time > 0.0
	_draw_tank(level.shooter, 0.2, turret_angles[1], disabled)
	if level.sentry.is_finite():
		_draw_tank(level.sentry, PI, turret_angles[2], level.sentry_off > 0.0)
	if disabled:
		_center(level.shooter + Vector2(0, 44), "OFFLINE  %.1fs" % level.disabled_time, 13, BANK)
	for shell in level.shells:
		var tint := BANK if shell.bounced else AMBER
		if shell.owner >= 0:
			tint = CYAN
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
	draw_arc(at, 30.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - remaining / Level.AIM_DURATION), 32, AMBER, 2.0, true)


func _draw_tank(at: Vector2, heading: float, turret: float, disabled: bool) -> void:
	var steel := Color("756d92")
	var body := Color("9a2737") if not disabled else Color("49405d")
	var hot := RED if not disabled else BANK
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


func _draw_team_ring() -> void:
	var at := level.team_hint
	var remaining := level.team_time / Level.TEAM_WINDOW * 8.0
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
	_text(Vector2(37, 33), "LEVEL %d" % level.level_number, 20, INK)
	_text(Vector2(37, 51), level.level_name, 13, CYAN)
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
		if level.has_next_level():
			_panel("Level complete", result, "Press A for Level %d" % (level.level_number + 1), GOLD)
		elif level.practice_level > 0:
			_panel("Level complete", result, "Press A to play again", GOLD)
		else:
			_panel("Run complete", "All %d arenas cleared  /  %d lives left" % [level.level_number, level.lives], "Press A to start a new run", GOLD)
	elif level.phase == Level.Phase.GAME_OVER:
		var action := "Press A to restart at Level 1" if level.practice_level == 0 else "Press A to try again"
		_panel("Game over", "Level %d  /  %d of %d gold points" % [level.level_number, level.points, Level.GOAL], action, RED)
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
