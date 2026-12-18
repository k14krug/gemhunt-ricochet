extends Node2D

signal feedback(cue: StringName, at: Vector2, slot: int)

const LocalPads = preload("res://local_pads.gd")
const Wall = preload("res://arena_wall.gd")
const Layouts = preload("res://arena_layouts.gd")
const ARENA := Rect2(8, 8, 1264, 704)
# Frozen Circuit ice keeps momentum: accelerate slower and glide to a stop.
const ICE_ACCEL := 900.0
const ICE_FRICTION := 1.6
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
const TEAM_BONUS := 2
const PICKUP_RADIUS := 26.0
const FIELD_RADIUS := 22.0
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
# Elite Quantum Fortress tanks patrol faster and reach the arena earlier.
const ELITE_PATROL := 96.0
# Molten Core eruptions and Quantum Fortress shifting walls.
const ERUPT_WARN := 1.1

enum Phase { READY, PLAYING, COMPLETE, GAME_OVER }
enum Screen { TITLE, SELECT, RUN }

class Shell:
	var position: Vector2
	var velocity: Vector2
	var remaining := SHOT_LIFETIME
	var owner := -1
	var bounced := false

	func _init(start: Vector2, direction: Vector2) -> void:
		position = start
		velocity = direction * SHOT_SPEED


# A linking portal pair for the Quantum Fortress formula.
class Field:
	var entry: Vector2
	var exit: Vector2

	func _init(a: Vector2, b: Vector2) -> void:
		entry = a
		exit = b


@export var practice_level := 0
@onready var pads: LocalPads = $LocalPads
var float_velocity: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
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
var rules_open := false
var sentry_aim := Vector2.LEFT
var sentry_warning := 0.0
var sentry_wait := 0.0
var sentry_target := 1
var sentry_off := 0.0
var patrol_off := 0.0
var ammo: Array[bool] = [false, false]
var collected: Array[int] = [0, 0]
var stuns: Array[int] = [0, 0]
var combos := 0
var gold_origins: Array[Vector2] = []
var elapsed := 0.0
var power_at := Vector2.INF
var power := ""
var slow_left := 0.0
var phase_left := 0.0
var heart_given := false
var clear_recorded := false
var lava: Array[Dictionary] = []
var eruptions: Array[Dictionary] = []
var fields: Array[Field] = []
# A runner must step off a phase gate before it can be used again, so arriving
# at a gate never bounces straight back to the gate they just left.
var field_cool: Array[Vector2] = [Vector2.INF, Vector2.INF]
var world_key := "foundry"
var world_name := "NEON FOUNDRY"
var world_tag := "THE ORIGINAL ARENA"
var floor_deep := Color("1a1e47")
var floor_shallow := Color("0c0e24")
var floor_line := Color("3b5276")
var floor_dot := Color("1b2b41")
var rim_outer := Color("555787")
var rim_inner := Color("9494c4")
var portal_tint := Color("3cfafa")
var ui := Screen.TITLE
var sel_index := 0
var sel_unlocked := 6
var intro_number := 0
var seen_intros: Array[int] = []
var menu_stick: Dictionary = {}

const POWERS := ["", "", "Slow", "Clear", "Phase", "Vanish", "Clear", "Slow", "Phase", "Wings", "Wings",
	"Clear", "Slow", "Vanish", "Phase", "Wings", "Slow", "Clear", "Phase", "Vanish", "Wings"]
const SHOT_UNLOCK := 6
var phase := Phase.READY
var player_count := 2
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
var target_slot := 0
var shells: Array[Shell] = []
var result_confirm_frame := -1
var reward_gold: Array[Vector2] = []
var rewarded_tanks: Array[bool] = [false, false, false]


func difficulty() -> Dictionary:
	return Layouts.DIFFICULTIES[pads.difficulty]


func team_window() -> float:
	return float(difficulty()["team"])


func aim_duration() -> float:
	return AIM_DURATION * float(difficulty()["warning"])


func eruption_warning() -> float:
	return ERUPT_WARN * float(difficulty()["warning"])


func _ready() -> void:
	pads.a_pressed.connect(_on_a_pressed)
	pads.players_changed.connect(_on_players_changed)
	feedback.connect($ArenaView.show_feedback)
	feedback.connect($ArenaAudio.play_cue)
	if practice_level > 0:
		ui = Screen.RUN
		pads.accept_join = true
		_configure_arena(practice_level)
		reset_round()
	else:
		ui = Screen.TITLE
		pads.accept_join = false
		sel_unlocked = pads.max_unlocked
		sel_index = clampi(sel_unlocked - 1, 0, Layouts.LAST_LEVEL - 1)
		_configure_arena(clampi(sel_index + 1, 1, Layouts.LAST_LEVEL))
		reset_round()


func _configure_arena(number: int) -> void:
	level_number = number
	var world: Dictionary = Layouts.world_for(number)
	world_key = world["key"]
	world_name = world["name"]
	world_tag = world["tag"]
	floor_deep = world["floor_a"]
	floor_shallow = world["floor_b"]
	floor_line = world["line"]
	floor_dot = world["dot"]
	rim_outer = world["rim_outer"]
	rim_inner = world["rim_inner"]
	portal_tint = world["portal"]
	$ArenaAudio.refresh_music(world_key)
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
	fields.clear()
	for pair: Array in layout.get("portal_pairs", []):
		fields.append(Field.new(pair[0], pair[1]))
	fields.append(Field.new(Vector2.ZERO, Vector2.ZERO))
	lava.clear()
	for zone: Array in layout.get("lava", []):
		lava.append({"at": zone[0], "radius": zone[1], "charge": 0.0, "warn": 0.0})
	eruptions.clear()
	for at: Vector2 in layout.get("eruptions", []):
		eruptions.append({"at": at, "timer": 2.4 + lava.size() * 0.4, "warn": 0.0})
	walls.clear()
	if number == 1:
		walls.append(Wall.new(WALL.get_center(), Vector2(WALL.size.y, WALL.size.x), PI / 2.0, Wall.Kind.RICOCHET))
		$ArenaView.refresh_world_style()
		return
	for spec: Array in layout["walls"]:
		var kind: Wall.Kind = spec[0]
		# Crystal walls are frozen ricochet surfaces: durable flat reflections.
		if kind == Wall.Kind.CRYSTAL:
			kind = Wall.Kind.RICOCHET
		var wall := Wall.new(spec[1], Vector2(spec[2], spec[3]), spec[4], kind)
		if spec.size() > 5 and spec[5] is Dictionary:
			for key in spec[5]:
				wall.set_meta(key, spec[5][key])
		walls.append(wall)
	$ArenaView.refresh_world_style()


func _input(event: InputEvent) -> void:
	var toggle := false
	if event is InputEventKey:
		toggle = ui == Screen.RUN and event.pressed and not event.echo and event.keycode == KEY_F1
	elif event is InputEventJoypadMotion and ui == Screen.SELECT and pads.devices.has(event.device):
		if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			var key := Vector2i(event.device, event.axis)
			var direction := int(signf(event.axis_value)) if absf(event.axis_value) > 0.6 else 0
			if direction != 0 and direction != menu_stick.get(key, 0):
				_move_selection(direction * (1 if event.axis == JOY_AXIS_LEFT_X else Layouts.LEVELS_PER_WORLD))
			menu_stick[key] = direction
	elif event is InputEventJoypadButton and event.pressed:
		# The title and level-select screens own pad joining, so new pads can
		# fill a slot before the run begins.
		if ui != Screen.RUN:
			if event.button_index == JOY_BUTTON_A:
				_ui_a(event.device)
			elif ui == Screen.SELECT and pads.devices.has(event.device):
				match event.button_index:
					JOY_BUTTON_DPAD_LEFT: _move_selection(-1)
					JOY_BUTTON_DPAD_RIGHT: _move_selection(1)
					JOY_BUTTON_DPAD_UP: _move_selection(-Layouts.LEVELS_PER_WORLD)
					JOY_BUTTON_DPAD_DOWN: _move_selection(Layouts.LEVELS_PER_WORLD)
					JOY_BUTTON_X:
						pads.difficulty = (pads.difficulty + 1) % Layouts.DIFFICULTIES.size()
						pads.save_records()
					JOY_BUTTON_LEFT_SHOULDER:
						pads.effects_volume = (pads.effects_volume + 25) % 125
						pads.save_records()
						$ArenaAudio.apply_mix()
						$ArenaAudio.play_cue(&"gold", Vector2.ZERO, -1)
					JOY_BUTTON_RIGHT_SHOULDER:
						pads.music_volume = (pads.music_volume + 25) % 125
						pads.save_records()
						$ArenaAudio.apply_mix()
			return
		var slot := pads.devices.find(event.device)
		match event.button_index:
			JOY_BUTTON_B:
				if phase in [Phase.COMPLETE, Phase.GAME_OVER] and not rules_open and slot >= 0 and practice_level == 0:
					_return_to_select()
			JOY_BUTTON_BACK:
				if phase in [Phase.COMPLETE, Phase.GAME_OVER] and not rules_open and slot >= 0 and practice_level == 0:
					# Back from a result returns to the arena list for a replay.
					_return_to_select()
				else:
					toggle = slot >= 0
			JOY_BUTTON_START:
				if phase == Phase.READY and not rules_open and slot == 0:
					player_count = 1
					pads.player_limit = player_count
					sentry_target = 0
					phase = Phase.PLAYING
			JOY_BUTTON_X:
				_fire(slot)
	if toggle:
		rules_open = not rules_open
		$ArenaView.queue_redraw()


func _return_to_select() -> void:
	rules_open = false
	intro_number = 0
	ui = Screen.SELECT
	pads.accept_join = false
	menu_stick.clear()
	sel_unlocked = pads.max_unlocked
	sel_index = clampi(level_number - 1, 0, sel_unlocked - 1)
	$ArenaView.queue_redraw()


func _ui_a(device: int) -> void:
	var slot := pads.devices.find(device)
	if slot == -1:
		var free := pads.devices.find(-1)
		if free == -1:
			return
		pads.devices[free] = device
		pads.players_changed.emit()
		return
	if ui == Screen.TITLE:
		ui = Screen.SELECT
		sel_unlocked = pads.max_unlocked
		sel_index = clampi(sel_unlocked - 1, 0, Layouts.LAST_LEVEL - 1)
		return
	if not pads.is_unlocked(sel_index + 1):
		return
	_finish_pad_join()
	rules_open = false
	ui = Screen.RUN
	_configure_arena(sel_index + 1)
	reset_round()
	phase = Phase.PLAYING
	_show_introduction()


func _move_selection(step: int) -> void:
	sel_index = clampi(sel_index + step, 0, sel_unlocked - 1)


func _finish_pad_join() -> void:
	# After a solo run the second slot may be empty, or the first may have disconnected.
	if not pads.joined(0) and pads.joined(1):
		pads.devices.assign([pads.devices[1], -1])
	player_count = 2 if pads.joined(1) else 1
	pads.player_limit = player_count
	pads.accept_join = true


func _show_introduction() -> void:
	intro_number = 0
	if practice_level > 0:
		return
	var card := level_number
	if not Layouts.INTRODUCTIONS.has(card):
		card = Layouts.first_level_of_world(Layouts.world_index_for(level_number))
	if Layouts.INTRODUCTIONS.has(card) and not seen_intros.has(card):
		intro_number = card
		seen_intros.append(card)
		result_confirm_frame = Engine.get_process_frames()


func _fire(slot: int) -> void:
	if rules_open or intro_number != 0 or phase != Phase.PLAYING or not controllers_ready() or slot < 0 or not ammo[slot]:
		return
	ammo[slot] = false
	var shot := Shell.new(positions[slot], facing[slot])
	shot.owner = slot
	shot.velocity *= 1.4
	shells.append(shot)
	feedback.emit(&"player_shot", shot.position, slot)


func _on_players_changed() -> void:
	if ui != Screen.RUN:
		return
	if phase == Phase.READY and controllers_ready():
		phase = Phase.PLAYING


func _on_a_pressed(slot: int) -> void:
	if ui != Screen.RUN or rules_open:
		return
	if intro_number != 0:
		# A second confirmation in the same frame cannot skip the introduction.
		if controllers_ready() and result_confirm_frame != Engine.get_process_frames():
			intro_number = 0
			result_confirm_frame = Engine.get_process_frames()
			$ArenaView.queue_redraw()
		return
	match phase:
		Phase.COMPLETE, Phase.GAME_OVER:
			if practice_level == 0:
				result_confirm_frame = Engine.get_process_frames()
			if phase == Phase.COMPLETE and has_next_level():
				_configure_arena(level_number + 1)
				reset_round(true)
				_show_introduction()
			elif phase == Phase.GAME_OVER:
				_configure_arena(level_number)
				reset_round()
			else:
				_configure_arena(maxi(1, practice_level))
				reset_round()
		Phase.PLAYING:
			if result_confirm_frame == Engine.get_process_frames():
				return
			if controllers_ready() and charges[slot] > 0 and shield_time[slot] <= 0.0:
				charges[slot] -= 1
				shield_time[slot] = SHIELD_DURATION
				feedback.emit(&"shield", positions[slot], slot)


func round_record() -> Dictionary:
	return {
		"points": points,
		"combos": combos,
		"lives": lives,
		"stuns": stuns[0] + stuns[1],
	}


func controllers_ready() -> bool:
	return pads.joined(0) and (player_count == 1 or pads.joined(1))


func has_next_level() -> bool:
	return practice_level == 0 and level_number < Layouts.LAST_LEVEL


func reset_round(keep_loadout := false) -> void:
	points = 0
	intro_number = 0
	reward_gold.clear()
	rewarded_tanks.assign([false, false, false])
	if not keep_loadout:
		lives = int(difficulty()["lives"])
		charges.assign([1, 1])
		ammo.assign([false, false])
		heart_given = false
	collected.assign([0, 0])
	stuns.assign([0, 0])
	combos = 0
	elapsed = 0.0
	sentry_wait = 3.1
	sentry_warning = 0.0
	sentry_target = player_count - 1
	sentry_off = 0.0
	patrol_off = 0.0
	slow_left = 0.0
	phase_left = 0.0
	positions.assign(spawn_points)
	moving.assign([0.0, 0.0])
	float_velocity.assign([Vector2.ZERO, Vector2.ZERO])
	facing.assign([Vector2.UP, Vector2.UP])
	shield_time.assign([0.0, 0.0])
	protection.assign([0.0, 0.0])
	field_cool.assign([Vector2.INF, Vector2.INF])
	gold.assign(initial_gold)
	gold_origins.assign(initial_gold)
	green_cooldown = 0.0
	team_slot = -1
	team_time = 0.0
	team_hint = Vector2.INF
	clear_recorded = false
	patrol = patrol_start
	patrol_direction = 1.0
	aim_direction = Vector2.LEFT
	aim_time = 0.0
	cooldown = SHOT_INTERVAL
	disabled_time = 0.0
	target_slot = 0
	shells.clear()
	for wall in walls:
		wall.relax()
	for zone in lava:
		zone["charge"] = 0.0
		zone["warn"] = 0.0
	for vent in eruptions:
		vent["timer"] = 2.4 + lava.size() * 0.4
		vent["warn"] = 0.0
	power = ""
	power_at = Vector2.INF
	if level_number >= 2:
		_place_power(POWERS[level_number])
	$ArenaView.clear_feedback()
	if phase != Phase.READY:
		phase = Phase.PLAYING


func _physics_process(delta: float) -> void:
	if ui != Screen.RUN or rules_open or intro_number != 0:
		return
	if phase == Phase.READY:
		_move_players(delta)
		return
	if phase != Phase.PLAYING or not controllers_ready():
		return
	_move_players(delta)
	if phase != Phase.PLAYING:
		return
	_update_world(delta)
	if phase != Phase.PLAYING:
		return
	team_time = maxf(0.0, team_time - delta)
	if team_time == 0.0:
		team_slot = -1
		team_hint = Vector2.INF
	green_cooldown = maxf(0.0, green_cooldown - delta)
	_update_powers(delta)
	_update_tanks(delta)
	_update_shells(delta)
	for slot in player_count:
		if phase != Phase.PLAYING:
			break
		if ((patrol_off <= 0.0 and positions[slot].distance_to(patrol) < PLAYER_RADIUS + TANK_RADIUS)
				or (sentry_off <= 0.0 and positions[slot].distance_to(sentry) < PLAYER_RADIUS + TANK_RADIUS)):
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
	for slot in player_count:
		var movement := pads.stick_for(slot)
		moving[slot] = movement.length()
		if movement != Vector2.ZERO:
			facing[slot] = movement.normalized()
		if world_key == "frozen":
			# Slippery ice glides toward the requested direction instead of snapping.
			float_velocity[slot] = float_velocity[slot].move_toward(movement * MOVE_SPEED, ICE_ACCEL * delta)
		elif movement == Vector2.ZERO:
			float_velocity[slot] = float_velocity[slot].move_toward(Vector2.ZERO, MOVE_SPEED * ICE_FRICTION * delta)
		else:
			float_velocity[slot] = Vector2.ZERO
		var velocity := movement * MOVE_SPEED if movement != Vector2.ZERO and world_key != "frozen" else float_velocity[slot]
		if velocity != Vector2.ZERO:
			var from := positions[slot]
			var to := (from + velocity * delta).clamp(bounds.position, bounds.end)
			if _blocks_runner(Vector2(to.x, from.y)):
				to.x = from.x
			if _blocks_runner(to):
				to.y = from.y
			positions[slot] = to
			_try_portal(slot)
			_try_field(slot)
		# Re-arm a phase gate once the runner has stepped clear of it.
		if field_cool[slot].is_finite() and positions[slot].distance_to(field_cool[slot]) > FIELD_RADIUS + 8.0:
			field_cool[slot] = Vector2.INF
		shield_time[slot] = maxf(0.0, shield_time[slot] - delta)
		protection[slot] = maxf(0.0, protection[slot] - delta)
		for zone in lava:
			if positions[slot].distance_to(zone["at"]) < zone["radius"]:
				_hit_player(slot, &"lava")
				break


func _update_world(delta: float) -> void:
	for wall in walls:
		var move: Vector2 = wall.get_meta("move", Vector2.ZERO)
		var shift: float = wall.get_meta("shift", 0.0)
		var speed: float = wall.get_meta("speed", 1.0)
		if move != Vector2.ZERO:
			var phase: float = wall.get_meta("phase", 0.0)
			wall.center = wall.home + move * 0.5 * (1.0 - cos(elapsed * speed + phase))
			wall.present = true
		elif shift > 0.0:
			# Shifting walls stagger with `offset` so a pair can alternate open lanes.
			var offset: float = wall.get_meta("offset", 0.0)
			wall.center = wall.home
			var cycle := fposmod(elapsed + offset, shift)
			wall.present = cycle < shift * 0.62
			var warning_span := minf(shift * 0.38, 0.35 * float(difficulty()["warning"]))
			var closing := clampf(1.0 - (shift - cycle) / warning_span, 0.0, 1.0)
			if closing > 0.0 and wall.closing == 0.0:
				feedback.emit(&"wall_warning", wall.center, -1)
			if wall.present:
				closing = 0.0
			wall.closing = closing
	if world_key != "molten":
		return
	for zone in lava:
		if zone["warn"] > 0.0:
			zone["warn"] = maxf(0.0, zone["warn"] - delta)
			if zone["warn"] == 0.0:
				zone["charge"] = 6.5 + 0.5 * lava.size()
				feedback.emit(&"erupt", zone["at"], -1)
		elif zone["charge"] > 0.0:
			zone["charge"] = maxf(0.0, zone["charge"] - delta)
			if zone["charge"] == 0.0:
				zone["warn"] = eruption_warning()
	for vent in eruptions:
		if vent["warn"] > 0.0:
			vent["warn"] = maxf(0.0, vent["warn"] - delta)
			if vent["warn"] == 0.0:
				feedback.emit(&"erupt", vent["at"], -1)
				for slot in player_count:
					if phase == Phase.PLAYING and positions[slot].distance_to(vent["at"]) < 40.0:
						_hit_player(slot, &"erupt")
				vent["timer"] = maxf(1.1, 2.7 - 0.1 * level_number)
		else:
			vent["timer"] = maxf(0.0, vent["timer"] - delta)
			if vent["timer"] == 0.0:
				vent["warn"] = eruption_warning()
				feedback.emit(&"warn_erupt", vent["at"], -1)


func _blocks_runner(point: Vector2) -> bool:
	if phase_left > 0.0:
		return false
	for wall in walls:
		if wall.kind != Wall.Kind.ENERGY and wall.contains(point, PLAYER_RADIUS):
			return true
	return false


func shell_portals() -> bool:
	return not portals.is_empty()


# Quantum Fortress fields link both ways: stepping into either ring sends the
# runner to the other, whichever direction they approach from.
func _try_field(slot: int) -> void:
	for field in fields:
		if field.exit == Vector2.ZERO:
			continue
		if field_cool[slot].is_finite() and positions[slot].distance_to(field_cool[slot]) <= FIELD_RADIUS:
			continue
		var pairing := _field_pair(field, positions[slot])
		if pairing == Vector2.INF:
			continue
		positions[slot] = pairing
		field_cool[slot] = pairing
		feedback.emit(&"portal", pairing, slot)
		return


# Returns the partner ring for a runner close to either end, or Vector2.INF.
func _field_pair(field: Field, at: Vector2) -> Vector2:
	if at.distance_to(field.entry) < FIELD_RADIUS:
		return field.exit
	if at.distance_to(field.exit) < FIELD_RADIUS:
		return field.entry
	return Vector2.INF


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
	var step := delta * 0.55 if slow_left > 0.0 else delta
	if sentry.is_finite():
		if sentry_off > 0.0:
			sentry_off = maxf(0.0, sentry_off - delta)
		else:
			_update_sentry(step)
	if patrol_off > 0.0:
		patrol_off = maxf(0.0, patrol_off - delta)
	else:
		var patrol_speed := ELITE_PATROL + 6.0 * (level_number - 1) if world_key == "quantum" else PATROL_SPEED + 6.0 * (level_number - 1)
		var axis := patrol_start.direction_to(patrol_end)
		var span := maxf(1.0, patrol_start.distance_to(patrol_end))
		var travelled := patrol_start.distance_to(patrol) + patrol_direction * patrol_speed * step * float(difficulty()["speed"])
		if travelled >= span:
			patrol = patrol_end
			patrol_direction = -1.0
		elif travelled <= 0.0:
			patrol = patrol_start
			patrol_direction = 1.0
		else:
			patrol = patrol_start + axis * travelled
	if disabled_time > 0.0:
		disabled_time = maxf(0.0, disabled_time - delta)
		return
	if aim_time > 0.0:
		aim_time = maxf(0.0, aim_time - step)
		if aim_time == 0.0:
			var muzzle := shooter + aim_direction * 42.0
			# Elite Quantum Fortress shooters fire a three-round spread.
			var spread := 3 if world_key == "quantum" else 1
			for round in spread:
				var angle := (round - (spread - 1) * 0.5) * 0.22
				shells.append(Shell.new(muzzle, aim_direction.rotated(angle)))
			feedback.emit(&"shot", muzzle, -1)
			var interval := SHOT_INTERVAL - 0.065 * (level_number - 1)
			if world_key == "quantum":
				interval -= 0.25
			cooldown = maxf(1.0, interval)
		return
	cooldown -= step * float(difficulty()["fire"])
	if cooldown > 0.0:
		return
	# A runner can bait a return by dodging after the warning locks.
	aim_direction = shooter.direction_to(positions[target_slot])
	if aim_direction == Vector2.ZERO:
		aim_direction = Vector2.LEFT
	target_slot = (target_slot + 1) % player_count
	aim_time = aim_duration()
	feedback.emit(&"warning", shooter, -1)


func _update_sentry(delta: float) -> void:
	if sentry_warning > 0.0:
		sentry_warning = maxf(0.0, sentry_warning - delta)
		if sentry_warning == 0.0:
			var shot := Shell.new(sentry + sentry_aim * 42.0, sentry_aim)
			shot.velocity *= 0.8
			shells.append(shot)
			feedback.emit(&"shot", sentry, -1)
			sentry_wait = maxf(0.9, 3.0 - 0.22 * (level_number - 5))
	else:
		sentry_wait -= delta * float(difficulty()["fire"])
		if sentry_wait <= 0.0 and aim_time <= 0.0:
			sentry_aim = sentry.direction_to(positions[sentry_target])
			if sentry_aim == Vector2.ZERO:
				sentry_aim = Vector2.LEFT
			sentry_target = (sentry_target + 1) % player_count
			sentry_warning = aim_duration()
			feedback.emit(&"warning", sentry, -1)


func _update_shells(delta: float) -> void:
	for index in range(shells.size() - 1, -1, -1):
		var shell := shells[index]
		shell.remaining -= delta
		var step := delta
		if shell.owner < 0:
			step *= float(difficulty()["speed"])
			if slow_left > 0.0:
				step *= 0.55
		if shell.remaining <= 0.0 or _advance_shell(shell, step):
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
	if shell_portals() and absf(stop.y - portals[0].y) < 42.0:
		if stop.x < 28.0 and shell.velocity.x < 0.0:
			shell.position.x = 1252.0
		elif stop.x > 1252.0 and shell.velocity.x > 0.0:
			shell.position.x = 28.0
	return not ARENA.grow(SHOT_RADIUS).has_point(shell.position)


func _shell_hit(shell: Shell, finish: Vector2) -> bool:
	if shell.position.is_equal_approx(finish):
		return false
	var first := INF
	var victim := -1
	# Player shots pass through both partners.
	var potential_victims := player_count if shell.owner < 0 else 0
	for slot in potential_victims:
		var radius := PLAYER_RADIUS + SHOT_RADIUS
		if shield_time[slot] > 0.0:
			radius += 9.0
		var fraction := _contact_fraction(shell.position, finish, positions[slot], radius)
		if fraction < first:
			first = fraction
			victim = slot
	if shell.bounced or shell.owner >= 0:
		var tank := Vector2.INF
		for at: Vector2 in [shooter, patrol, sentry]:
			if not at.is_finite() or _offline(at):
				continue
			var fraction := _contact_fraction(shell.position, finish, at, TANK_RADIUS + SHOT_RADIUS)
			if fraction < first:
				first = fraction
				tank = at
		if tank.is_finite():
			_disable(tank, DISABLE_DURATION)
			if shell.owner >= 0:
				stuns[shell.owner] += 1
				_drop_tank_reward(tank, shell.owner)
			return true
	if victim == -1:
		return false
	var cause: StringName = &"ricochet_hit" if shell.bounced else &"shot_hit"
	_hit_player(victim, cause)
	return true


func _offline(at: Vector2) -> bool:
	if at == shooter:
		return disabled_time > 0.0
	if at == sentry:
		return sentry_off > 0.0
	return patrol_off > 0.0


func _disable(at: Vector2, duration: float) -> void:
	if at == shooter:
		disabled_time = duration
		aim_time = 0.0
		cooldown = SHOT_INTERVAL
	elif at == sentry:
		sentry_off = duration
		sentry_warning = 0.0
		sentry_wait = 2.0
	else:
		patrol_off = duration
	feedback.emit(&"disable", at, -1)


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


func warning_end(origin: Vector2, direction: Vector2 = Vector2.ZERO) -> Vector2:
	if direction == Vector2.ZERO:
		direction = aim_direction
	var distance := 1500.0
	if not is_zero_approx(direction.x):
		var edge := ARENA.end.x if direction.x > 0.0 else ARENA.position.x
		distance = minf(distance, (edge - origin.x) / direction.x)
	if not is_zero_approx(direction.y):
		var edge := ARENA.end.y if direction.y > 0.0 else ARENA.position.y
		distance = minf(distance, (edge - origin.y) / direction.y)
	var end := origin + direction * distance
	var impact: Vector3 = _first_wall(origin, end)[1]
	return end if is_inf(impact.z) else origin.lerp(end, impact.z)


func _hit_player(slot: int, cause: StringName) -> void:
	if phase != Phase.PLAYING or lives <= 0:
		return
	if shield_time[slot] > 0.0:
		if cause != &"tank":
			feedback.emit(&"block", positions[slot], slot)
		return
	if protection[slot] > 0.0:
		return
	lives -= 1
	if lives == 2 and not heart_given:
		_place_power("Life")
		heart_given = power == "Life"
	feedback.emit(cause, positions[slot], slot)
	positions[slot] = spawn_points[slot]
	float_velocity[slot] = Vector2.ZERO
	field_cool[slot] = Vector2.INF
	protection[slot] = RESPAWN_PROTECTION
	if lives == 0:
		phase = Phase.GAME_OVER


func _check_pickups(slot: int) -> void:
	for index in range(gold.size() - 1, -1, -1):
		if positions[slot].distance_to(gold[index]) < PICKUP_RADIUS:
			var at := gold[index]
			gold.remove_at(index)
			gold_origins.remove_at(index)
			_collect_gold(slot, at)
			if phase != Phase.PLAYING:
				return
	for index in range(reward_gold.size() - 1, -1, -1):
		if positions[slot].distance_to(reward_gold[index]) < PICKUP_RADIUS:
			var at := reward_gold[index]
			reward_gold.remove_at(index)
			collected[slot] += 1
			points += 2
			feedback.emit(&"reward_gold", at, slot)
			_finish_if_goal(slot, at)
			if phase != Phase.PLAYING:
				return
	if positions[slot].distance_to(power_at) < PICKUP_RADIUS:
		_take_power(slot)
	if green_cooldown <= 0.0 and positions[slot].distance_to(green_home) < PICKUP_RADIUS:
		charges[slot] += 1
		green_cooldown = GREEN_COOLDOWN
		feedback.emit(&"green", green_home, slot)


func _collect_gold(slot: int, at: Vector2) -> void:
	team_hint = Vector2.INF
	collected[slot] += 1
	points += 1
	feedback.emit(&"gold", at, slot)
	if team_time > 0.0 and (player_count == 1 or team_slot != slot):
		points += TEAM_BONUS
		combos += 1
		if level_number >= SHOT_UNLOCK:
			ammo[slot] = true
		team_time = 0.0
		team_slot = -1
		feedback.emit(&"team", at, slot)
	else:
		team_slot = slot
		team_time = team_window()
	_finish_if_goal(slot, at)


func _finish_if_goal(slot: int, at: Vector2) -> void:
	if points >= GOAL:
		phase = Phase.COMPLETE
		_record_clear_now()
		feedback.emit(&"win", at, slot)


func _drop_tank_reward(tank: Vector2, slot: int) -> void:
	var index := 0 if tank == shooter else (1 if tank == patrol else 2)
	if rewarded_tanks[index]:
		return
	# Drop as close to the tank as possible while keeping the pickup accessible.
	var candidates: Array[Vector2] = []
	for distance in [84.0, 124.0, 180.0]:
		for direction in 8:
			candidates.append(tank + Vector2.from_angle(TAU * direction / 8.0) * distance)
	candidates.append_array(gold_spots)
	for spot in candidates:
		if not ARENA.grow(-40.0).has_point(spot) or not _has_pickup_clearance(spot):
			continue
		if _near_lava_or_vent(spot):
			continue
		if gold.any(func(gem: Vector2) -> bool: return gem.distance_to(spot) < 52.0):
			continue
		if reward_gold.any(func(gem: Vector2) -> bool: return gem.distance_to(spot) < 52.0):
			continue
		if spot.distance_to(power_at) < 52.0:
			continue
		reward_gold.append(spot)
		rewarded_tanks[index] = true
		feedback.emit(&"reward_drop", spot, slot)
		return


# Saves the clear the moment it happens so records and unlocks survive a quit.
func _record_clear_now() -> void:
	if clear_recorded or practice_level != 0:
		return
	clear_recorded = true
	var reached := pads.record_clear(level_number, round_record())
	sel_unlocked = pads.max_unlocked
	sel_index = clampi(level_number, 0, sel_unlocked - 1)
	if reached:
		feedback.emit(&"unlock", positions[0], 0)


func _replenish_gold() -> void:
	if gold.size() >= 2:
		return
	var candidates := gold_spots.duplicate()
	candidates.shuffle()
	for spot: Vector2 in candidates:
		if _safe_gold_spot(spot):
			gold.append(spot)
			gold_origins.append(spot)
			if gold.size() == 2:
				return


func _safe_gold_spot(spot: Vector2) -> bool:
	if spot.distance_to(power_at) < 60.0 or not _has_pickup_clearance(spot):
		return false
	for slot in player_count:
		if spot.distance_to(positions[slot]) < 105.0:
			return false
	for gem in gold:
		if spot.distance_to(gem) < 110.0:
			return false
	for gem in reward_gold:
		if spot.distance_to(gem) < 65.0:
			return false
	if _near_lava_or_vent(spot):
		return false
	if aim_time > 0.0 and _near_shot_lane(spot, shooter, warning_end(shooter)):
		return false
	if sentry_warning > 0.0 and _near_shot_lane(spot, sentry, warning_end(sentry, sentry_aim)):
		return false
	for shell in shells:
		if _near_shot_lane(spot, shell.position, shell.position + shell.velocity * 0.5):
			return false
	return true


func _near_lava_or_vent(spot: Vector2) -> bool:
	for zone in lava:
		if spot.distance_to(zone["at"]) < zone["radius"] + PICKUP_RADIUS + 8.0:
			return true
	for vent in eruptions:
		if spot.distance_to(vent["at"]) < 70.0:
			return true
	return false


func _place_power(kind: String) -> void:
	var spots := gold_spots.duplicate()
	spots.shuffle()
	for spot in spots:
		if _safe_gold_spot(spot):
			power_at = spot
			power = kind
			return


func _take_power(slot: int) -> void:
	var wings := power == "Wings"
	if wings or power == "Slow":
		slow_left = 5.0
	if wings or power == "Clear":
		for shot in shells.duplicate():
			if shot.owner < 0:
				shells.erase(shot)
	if wings or power == "Phase":
		phase_left = 6.0
	if wings or power == "Vanish":
		_disable(shooter, 6.0)
	if wings:
		charges[slot] += 1
	if power == "Life":
		lives += 1
	feedback.emit(&"power", power_at, slot)
	power_at = Vector2.INF


func _update_powers(delta: float) -> void:
	elapsed += delta
	slow_left = maxf(0.0, slow_left - delta)
	if phase_left > 0.0:
		phase_left = maxf(0.0, phase_left - delta)
		if phase_left == 0.0:
			for slot in player_count:
				if _blocks_runner(positions[slot]):
					positions[slot] = spawn_points[slot]
					protection[slot] = RESPAWN_PROTECTION
	if level_number < 2:
		return
	# Short orbits around validated spawns keep moving gold within reach.
	for index in gold.size():
		var origin := gold_origins[index]
		var angle := elapsed * (0.85 + level_number * 0.12) + origin.x
		var destination := origin + Vector2.from_angle(angle) * 36.0
		var next := gold[index].move_toward(destination, (38.0 + level_number * 4.0) * delta)
		if ARENA.grow(-30.0).has_point(next) and _has_pickup_clearance(next):
			if gold[index] == team_hint:
				team_hint = next
			gold[index] = next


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


func bonus_slot() -> int:
	return 0 if player_count == 1 else 1 - team_slot


func _update_team_hint() -> void:
	if team_slot < 0 or gold.has(team_hint):
		return
	var runner := positions[bonus_slot()]
	var shortest := INF
	for at in gold:
		var distance := runner.distance_to(at)
		for side in portals.size():
			var via_portal := runner.distance_to(portals[side]) + portal_exits[1 - side].distance_to(at)
			distance = minf(distance, via_portal)
		if distance < shortest:
			shortest = distance
			team_hint = at
