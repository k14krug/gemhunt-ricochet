extends Node2D

signal feedback(cue: StringName, at: Vector2, slot: int)

const LocalPads = preload("res://local_pads.gd")
const Wall = preload("res://arena_wall.gd")
const Layouts = preload("res://arena_layouts.gd")
const ARENA := Rect2(8, 8, 1264, 704)
const WALL := Rect2(1184, 204, 14, 302)
const SPAWNS := [Vector2(251, 588), Vector2(863, 588)]
const PATROL_START := Vector2(252, 280)
const PATROL_END := Vector2(762, 280)
const SHOOTER := Vector2(976, 354)
const INITIAL_GOLD := [Vector2(368, 494), Vector2(745, 514)]
const GREEN_HOME := Vector2(547, 376)
const GOLD_SPOTS := [
	Vector2(111, 206), Vector2(196, 407), Vector2(315, 141), Vector2(401, 374),
	Vector2(368, 494), Vector2(465, 613), Vector2(557, 172), Vector2(647, 424),
	Vector2(745, 514), Vector2(829, 153), Vector2(909, 463), Vector2(1014, 168),
	Vector2(1065, 566), Vector2(1105, 259), Vector2(1126, 427)
]

const GOAL := 10
const STARTING_LIVES := 6
const TEAM_WINDOW := 4.0
const TEAM_BONUS := 2
const PICKUP_RADIUS := 26.0
const MOVE_SPEED := 400.0
const PLAYER_RADIUS := 16.0
const TANK_RADIUS := 32.0
const SHIELD_DURATION := 1.15
const RESPAWN_PROTECTION := 1.65
const GREEN_COOLDOWN := 8.0
const PATROL_SPEED := 112.0
const AIM_DURATION := 0.9
const SHOT_INTERVAL := 1.65
const SHOT_SPEED := 435.0
const SHOT_RADIUS := 6.0
const SHOT_LIFETIME := 4.5
const DISABLE_DURATION := 4.0

enum Phase { READY, PLAYING, COMPLETE, GAME_OVER }

class Shell:
	var position: Vector2
	var velocity: Vector2
	var remaining := SHOT_LIFETIME
	var bounced := false

	func _init(start: Vector2, direction: Vector2) -> void:
		position = start
		velocity = direction * SHOT_SPEED


@export_range(0, 10) var practice_level := 0
@onready var pads: LocalPads = $LocalPads
var level_number := 1
var level_name := "THE FIRST ARENA"
var spawn_points: Array[Vector2] = [SPAWNS[0], SPAWNS[1]]
var initial_gold: Array[Vector2] = [INITIAL_GOLD[0], INITIAL_GOLD[1]]
var gold_spots: Array[Vector2] = []
var portals: Array[Vector2] = []
var portal_exits: Array[Vector2] = []
var walls: Array[Wall] = []
var green_home := GREEN_HOME
var patrol_start := PATROL_START
var patrol_end := PATROL_END
var shooter := SHOOTER
var sentry := Vector2.INF
var bank_aim := Vector2.RIGHT
var phase := Phase.READY
var points := 0
var lives := STARTING_LIVES
var positions: Array[Vector2] = [SPAWNS[0], SPAWNS[1]]
var facing: Array[Vector2] = [Vector2.UP, Vector2.UP]
var charges: Array[int] = [1, 1]
var shield_time: Array[float] = [0.0, 0.0]
var protection: Array[float] = [0.0, 0.0]
var gold: Array[Vector2] = [INITIAL_GOLD[0], INITIAL_GOLD[1]]
var green_cooldown := 0.0
var team_slot := -1
var team_time := 0.0
var team_hint := Vector2.INF
var moving: Array[float] = [0.0, 0.0]
var patrol := PATROL_START
var patrol_direction := 1.0
var aim_direction := Vector2.LEFT
var aim_time := 0.0
var cooldown := SHOT_INTERVAL
var disabled_time := 0.0
var bank_next := false
var target_slot := 0
var shells: Array[Shell] = []
var result_confirm_frame := -1


func _ready() -> void:
	pads.a_pressed.connect(_on_a_pressed)
	pads.players_changed.connect(_on_players_changed)
	feedback.connect($ArenaView.show_feedback)
	feedback.connect($ArenaAudio.play_cue)
	_configure_arena(maxi(1, practice_level))
	reset_round()


func _configure_arena(number: int) -> void:
	level_number = number
	var layout: Dictionary = Layouts.ARENAS.get(number, {})
	level_name = layout.get("name", "THE FIRST ARENA")
	spawn_points.assign(layout.get("spawns", SPAWNS))
	initial_gold.assign(layout.get("gold", INITIAL_GOLD))
	gold_spots.assign(layout.get("spots", GOLD_SPOTS))
	var patrol_route: Array = layout.get("patrol", [PATROL_START, PATROL_END])
	patrol_start = patrol_route[0]
	patrol_end = patrol_route[1]
	shooter = layout.get("shooter", SHOOTER)
	sentry = layout.get("sentry", Vector2.INF)
	green_home = layout.get("green", GREEN_HOME)
	portals.clear()
	portal_exits.clear()
	if layout.has("portal_y"):
		var y: float = layout["portal_y"]
		portals.assign([Vector2(28, y), Vector2(1252, y)])
		portal_exits.assign([Vector2(85, y), Vector2(1195, y)])
	walls.clear()
	if number == 1:
		walls.append(Wall.new(WALL.get_center(), Vector2(WALL.size.y, WALL.size.x), PI / 2.0, Wall.Kind.RICOCHET))
		bank_aim = Vector2.RIGHT
		return
	for spec: Array in layout["walls"]:
		walls.append(Wall.new(spec[1], Vector2(spec[2], spec[3]), spec[4], spec[0]))
	for wall in walls:
		if wall.kind == Wall.Kind.RICOCHET:
			var axis := Vector2.from_angle(wall.angle)
			var offset := clampf((shooter - wall.center).dot(axis), -wall.size.x * 0.4, wall.size.x * 0.4)
			var target: Vector2 = layout.get("bank_target", wall.center + axis * offset)
			bank_aim = shooter.direction_to(target)
			break


func _on_players_changed() -> void:
	if phase == Phase.READY and both_joined():
		phase = Phase.PLAYING


func _on_a_pressed(slot: int) -> void:
	match phase:
		Phase.COMPLETE, Phase.GAME_OVER:
			if practice_level == 0:
				result_confirm_frame = Engine.get_process_frames()
			if phase == Phase.COMPLETE and has_next_level():
				_configure_arena(level_number + 1)
				reset_round(true)
			else:
				_configure_arena(maxi(1, practice_level))
				reset_round()
		Phase.PLAYING:
			if result_confirm_frame == Engine.get_process_frames():
				return
			if both_joined() and charges[slot] > 0 and shield_time[slot] <= 0.0:
				charges[slot] -= 1
				shield_time[slot] = SHIELD_DURATION
				feedback.emit(&"shield", positions[slot], slot)


func both_joined() -> bool:
	return pads.joined(0) and pads.joined(1)


func has_next_level() -> bool:
	return practice_level == 0 and level_number < Layouts.LAST_LEVEL


func reset_round(keep_loadout := false) -> void:
	points = 0
	if not keep_loadout:
		lives = STARTING_LIVES
		charges.assign([1, 1])
	positions.assign(spawn_points)
	moving.assign([0.0, 0.0])
	facing.assign([Vector2.UP, Vector2.UP])
	shield_time.assign([0.0, 0.0])
	protection.assign([0.0, 0.0])
	gold.assign(initial_gold)
	green_cooldown = 0.0
	team_slot = -1
	team_time = 0.0
	team_hint = Vector2.INF
	patrol = patrol_start
	patrol_direction = 1.0
	aim_direction = Vector2.LEFT
	aim_time = 0.0
	cooldown = SHOT_INTERVAL
	disabled_time = 0.0
	bank_next = false
	target_slot = 0
	shells.clear()
	$ArenaView.clear_feedback()
	phase = Phase.PLAYING if both_joined() else Phase.READY


func _physics_process(delta: float) -> void:
	if phase == Phase.READY:
		_move_players(delta)
		return
	if phase != Phase.PLAYING or not both_joined():
		return
	_move_players(delta)
	team_time = maxf(0.0, team_time - delta)
	if team_time == 0.0:
		team_slot = -1
		team_hint = Vector2.INF
	green_cooldown = maxf(0.0, green_cooldown - delta)
	_update_tanks(delta)
	_update_shells(delta)
	for slot in 2:
		if phase != Phase.PLAYING:
			break
		if (positions[slot].distance_to(patrol) < PLAYER_RADIUS + TANK_RADIUS
				or positions[slot].distance_to(sentry) < PLAYER_RADIUS + TANK_RADIUS):
			_hit_player(slot, &"tank")
		elif disabled_time <= 0.0 and positions[slot].distance_to(shooter) < PLAYER_RADIUS + TANK_RADIUS:
			_hit_player(slot, &"tank")
		if phase == Phase.PLAYING:
			_check_pickups(slot)
	if phase == Phase.PLAYING:
		_replenish_gold()
		_update_team_hint()


func _move_players(delta: float) -> void:
	var bounds := ARENA.grow(-PLAYER_RADIUS - 2.0)
	for slot in 2:
		var movement := pads.stick_for(slot)
		moving[slot] = movement.length()
		if movement != Vector2.ZERO:
			facing[slot] = movement.normalized()
			var from := positions[slot]
			var to := (from + movement * MOVE_SPEED * delta).clamp(bounds.position, bounds.end)
			if _blocks_runner(Vector2(to.x, from.y)):
				to.x = from.x
			if _blocks_runner(to):
				to.y = from.y
			positions[slot] = to
			_try_portal(slot)
		shield_time[slot] = maxf(0.0, shield_time[slot] - delta)
		protection[slot] = maxf(0.0, protection[slot] - delta)


func _blocks_runner(point: Vector2) -> bool:
	for wall in walls:
		if wall.kind != Wall.Kind.ENERGY and wall.contains(point, PLAYER_RADIUS):
			return true
	return false


func _try_portal(slot: int) -> void:
	for side in portals.size():
		var entry := portals[side]
		var offset := positions[slot] - entry
		var entering := facing[slot].x < 0.0 if side == 0 else facing[slot].x > 0.0
		if entering and absf(offset.x) <= 13.0 and absf(offset.y) < 42.0:
			feedback.emit(&"portal_out", entry, slot)
			positions[slot] = portal_exits[1 - side] + Vector2(0, offset.y)
			feedback.emit(&"portal", positions[slot], slot)
			return


func _update_tanks(delta: float) -> void:
	patrol.x += patrol_direction * PATROL_SPEED * delta
	if patrol.x <= patrol_start.x or patrol.x >= patrol_end.x:
		patrol.x = clampf(patrol.x, patrol_start.x, patrol_end.x)
		patrol_direction *= -1.0
	if disabled_time > 0.0:
		disabled_time = maxf(0.0, disabled_time - delta)
		return
	if aim_time > 0.0:
		aim_time = maxf(0.0, aim_time - delta)
		if aim_time == 0.0:
			var muzzle := shooter + aim_direction * 42.0
			shells.append(Shell.new(muzzle, aim_direction))
			feedback.emit(&"shot", muzzle, -1)
			cooldown = SHOT_INTERVAL
		return
	cooldown -= delta
	if cooldown > 0.0:
		return
	if bank_next:
		aim_direction = bank_aim
	else:
		aim_direction = shooter.direction_to(positions[target_slot])
		if aim_direction == Vector2.ZERO:
			aim_direction = Vector2.LEFT
		target_slot = 1 - target_slot
	bank_next = not bank_next
	aim_time = AIM_DURATION
	feedback.emit(&"warning", shooter, -1)


func _update_shells(delta: float) -> void:
	for index in range(shells.size() - 1, -1, -1):
		var shell := shells[index]
		shell.remaining -= delta
		if shell.remaining <= 0.0 or _advance_shell(shell, delta):
			shells.remove_at(index)
		if phase != Phase.PLAYING:
			break


func _advance_shell(shell: Shell, delta: float) -> bool:
	var finish := shell.position + shell.velocity * delta
	var hit := _first_wall(shell.position, finish)
	var impact: Vector3 = hit[1]
	var stop := finish if is_inf(impact.z) else shell.position.lerp(finish, impact.z)
	if _shell_hit(shell, stop):
		return true
	shell.position = stop
	if not is_inf(impact.z):
		var wall: Wall = hit[0]
		if shell.bounced or wall.kind != Wall.Kind.RICOCHET:
			feedback.emit(&"wall_hit", stop, -1)
			return true
		shell.bounced = true
		var normal := Vector2(impact.x, impact.y)
		shell.velocity = shell.velocity.bounce(normal)
		shell.position += normal * 0.05
		feedback.emit(&"bounce", stop, -1)
		if impact.z < 1.0:
			return _advance_shell(shell, delta * (1.0 - impact.z))
	return not ARENA.grow(SHOT_RADIUS).has_point(shell.position)


func _shell_hit(shell: Shell, finish: Vector2) -> bool:
	if shell.position.is_equal_approx(finish):
		return false
	var first := INF
	var victim := -1
	for slot in 2:
		var radius := PLAYER_RADIUS + SHOT_RADIUS
		if shield_time[slot] > 0.0:
			radius += 9.0
		var fraction := _contact_fraction(shell.position, finish, positions[slot], radius)
		if fraction < first:
			first = fraction
			victim = slot
	if shell.bounced and disabled_time <= 0.0:
		var fraction := _contact_fraction(shell.position, finish, shooter, TANK_RADIUS + SHOT_RADIUS)
		if fraction < first:
			disabled_time = DISABLE_DURATION
			aim_time = 0.0
			cooldown = SHOT_INTERVAL
			feedback.emit(&"disable", shooter, -1)
			return true
	if victim == -1:
		return false
	var cause: StringName = &"ricochet_hit" if shell.bounced else &"shot_hit"
	_hit_player(victim, cause)
	return true


func _contact_fraction(from: Vector2, to: Vector2, center: Vector2, radius: float) -> float:
	if from.distance_squared_to(center) <= radius * radius:
		return 0.0
	var fraction := Geometry2D.segment_intersects_circle(from, to, center, radius)
	return INF if fraction < 0.0 else fraction


func _first_wall(from: Vector2, to: Vector2) -> Array:
	var nearest: Wall
	var impact := Vector3(0, 0, INF)
	for wall in walls:
		var candidate := wall.impact(from, to, SHOT_RADIUS)
		if candidate.z < impact.z:
			nearest = wall
			impact = candidate
	return [nearest, impact]


func warning_end(origin: Vector2) -> Vector2:
	var distance := 1500.0
	if not is_zero_approx(aim_direction.x):
		var edge := ARENA.end.x if aim_direction.x > 0.0 else ARENA.position.x
		distance = minf(distance, (edge - origin.x) / aim_direction.x)
	if not is_zero_approx(aim_direction.y):
		var edge := ARENA.end.y if aim_direction.y > 0.0 else ARENA.position.y
		distance = minf(distance, (edge - origin.y) / aim_direction.y)
	var end := origin + aim_direction * distance
	var impact: Vector3 = _first_wall(origin, end)[1]
	return end if is_inf(impact.z) else origin.lerp(end, impact.z)


func _hit_player(slot: int, cause: StringName) -> void:
	if shield_time[slot] > 0.0:
		if cause != &"tank":
			feedback.emit(&"block", positions[slot], slot)
		return
	if protection[slot] > 0.0:
		return
	lives -= 1
	feedback.emit(cause, positions[slot], slot)
	positions[slot] = spawn_points[slot]
	protection[slot] = RESPAWN_PROTECTION
	if lives == 0:
		phase = Phase.GAME_OVER


func _check_pickups(slot: int) -> void:
	for index in range(gold.size() - 1, -1, -1):
		if positions[slot].distance_to(gold[index]) < PICKUP_RADIUS:
			var at := gold[index]
			gold.remove_at(index)
			_collect_gold(slot, at)
			if phase != Phase.PLAYING:
				return
	if green_cooldown <= 0.0 and positions[slot].distance_to(green_home) < PICKUP_RADIUS:
		charges[slot] += 1
		green_cooldown = GREEN_COOLDOWN
		feedback.emit(&"green", green_home, slot)


func _collect_gold(slot: int, at: Vector2) -> void:
	team_hint = Vector2.INF
	points += 1
	feedback.emit(&"gold", at, slot)
	if team_time > 0.0 and team_slot != slot:
		points += TEAM_BONUS
		team_time = 0.0
		team_slot = -1
		feedback.emit(&"team", at, slot)
	else:
		team_slot = slot
		team_time = TEAM_WINDOW
	if points >= GOAL:
		phase = Phase.COMPLETE
		feedback.emit(&"win", at, slot)


func _replenish_gold() -> void:
	if gold.size() >= 2:
		return
	var candidates := gold_spots.duplicate()
	candidates.shuffle()
	for spot: Vector2 in candidates:
		if _safe_gold_spot(spot):
			gold.append(spot)
			if gold.size() == 2:
				return


func _safe_gold_spot(spot: Vector2) -> bool:
	if not _has_pickup_clearance(spot):
		return false
	for player in positions:
		if spot.distance_to(player) < 105.0:
			return false
	for gem in gold:
		if spot.distance_to(gem) < 110.0:
			return false
	if aim_time > 0.0 and _near_shot_lane(spot, shooter, warning_end(shooter)):
		return false
	for shell in shells:
		if _near_shot_lane(spot, shell.position, shell.position + shell.velocity * 0.5):
			return false
	return true


func _has_pickup_clearance(spot: Vector2) -> bool:
	var patrol_lane := Geometry2D.get_closest_point_to_segment(spot, patrol_start, patrol_end)
	if minf(spot.distance_to(patrol_lane), minf(spot.distance_to(shooter), spot.distance_to(sentry))) < 70.0:
		return false
	if spot.distance_to(green_home) < 55.0:
		return false
	for wall in walls:
		if wall.contains(spot, PICKUP_RADIUS):
			return false
	return true


func _near_shot_lane(spot: Vector2, start: Vector2, end: Vector2) -> bool:
	var closest := Geometry2D.get_closest_point_to_segment(spot, start, end)
	return closest.distance_to(spot) < 50.0


func _update_team_hint() -> void:
	if team_slot < 0 or gold.has(team_hint):
		return
	var partner := positions[1 - team_slot]
	var shortest := INF
	for at in gold:
		var distance := partner.distance_to(at)
		for side in portals.size():
			var via_portal := partner.distance_to(portals[side]) + portal_exits[1 - side].distance_to(at)
			distance = minf(distance, via_portal)
		if distance < shortest:
			shortest = distance
			team_hint = at
