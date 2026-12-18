extends SceneTree

const Level = preload("res://level_one.gd")
const Layouts = preload("res://arena_layouts.gd")
const Pads = preload("res://local_pads.gd")
const LEVEL_SCENE = preload("res://level_one.tscn")
const PORTAL_SCENE = preload("res://level_five.tscn")
const DIAGNOSTIC_SCENE = preload("res://controller_test.tscn")
const FRAME := 1.0 / 60.0
const ORANGE_PAD := 10
const BLUE_PAD := 11
const TEST_RECORDS := "user://gemhunt_test_records.json"

var failures: Array[String] = []
var level: Level


func _initialize() -> void:
	if FileAccess.file_exists(TEST_RECORDS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RECORDS))
	run.call_deferred()


# Instantiates a level for a check and isolates its saved records from the real game.
func use(scene: PackedScene, practice: int, unlocked: int) -> void:
	if level != null:
		level.free()
	if FileAccess.file_exists(TEST_RECORDS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RECORDS))
	level = scene.instantiate()
	if practice > 0:
		level.practice_level = practice
	level.get_node("LocalPads").record_path = TEST_RECORDS
	root.add_child(level)
	level.set_physics_process(false)
	level.pads.record_path = TEST_RECORDS
	level.pads.level_records.clear()
	level.pads.max_unlocked = unlocked


func run() -> void:
	use(LEVEL_SCENE, 1, 20)
	check_input()
	check_pickups_and_win()
	check_shield_hits_and_loss()
	check_tank_and_wall()
	check_portal_circuit()
	check_worlds()
	check_campaign()
	check_team_play()
	check_solo()
	check_mechanics()
	check_phase_gates()
	check_shifting_walls()
	check_records()
	check_unlock_persistence()
	check_arcade_update()
	check_diagnostic()
	if FileAccess.file_exists(TEST_RECORDS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RECORDS))
	if failures.is_empty():
		print("PASS: four worlds, twenty arenas, select flow, records, solo and co-op campaigns")
	else:
		for failure in failures:
			printerr("FAIL: ", failure)
	quit(failures.size())


func check_input() -> void:
	expect(level.phase == Level.Phase.READY, "starts waiting for controllers")
	expect(level.points == 0 and level.lives == 6, "starts at zero points and six lives")
	tap(ORANGE_PAD)
	expect(level.pads.devices == [ORANGE_PAD, -1], "first pad joins orange")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 1.0)
	level._physics_process(FRAME)
	expect(level.positions[0].x > Level.SPAWNS[0].x, "orange can move while waiting")
	tap(BLUE_PAD)
	expect(level.phase == Level.Phase.PLAYING, "second pad starts the round")
	expect(level.charges == [1, 1], "joining leaves both starting shields available")
	var starts := level.positions.duplicate()
	axis(BLUE_PAD, JOY_AXIS_LEFT_Y, -1.0)
	level._physics_process(FRAME)
	expect(level.positions[0].is_equal_approx(starts[0] + Vector2(400.0 * FRAME, 0)), "right moves only orange")
	expect(level.positions[1].is_equal_approx(starts[1] + Vector2(0, -400.0 * FRAME)), "up moves only blue in the same frame")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.1)
	starts = level.positions.duplicate()
	level._physics_process(FRAME)
	expect(level.positions[0] == starts[0], "the tested deadzone filters drift")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)
	axis(BLUE_PAD, JOY_AXIS_LEFT_Y, 0.0)
	Input.joy_connection_changed.emit(BLUE_PAD, false)
	var before := level.cooldown
	level._physics_process(FRAME)
	expect(not level.controllers_ready() and level.cooldown == before, "disconnect pauses hazards")
	tap(BLUE_PAD)
	expect(level.controllers_ready() and level.phase == Level.Phase.PLAYING, "replacement resumes the current run")


func check_pickups_and_win() -> void:
	level.reset_round()
	expect(level.gold.size() == 2, "starts with two gold gems")
	var distant_spot := Vector2(401, 374)
	expect(level._safe_gold_spot(distant_spot), "distant spot is available before the warning")
	level.aim_direction = Level.SHOOTER.direction_to(distant_spot)
	level.aim_time = Level.AIM_DURATION
	expect(not level._safe_gold_spot(distant_spot), "gold stays out of the whole telegraphed lane")
	level.aim_time = 0.0
	collect_gold(0)
	expect(level.points == 1 and level.team_slot == 0 and level.team_time == 4.0, "first gold starts the four-second callout")
	expect(level.gold.size() == 2, "collected gold replenishes")
	for at in level.gold:
		expect(at.distance_to(level.positions[0]) >= 105.0, "replacement stays clear of players")
	collect_gold(1)
	expect(level.points == 4 and level.team_time == 0.0, "opposite player completes the pair for three points")
	collect_gold(0)
	expect(level.points == 5 and level.team_slot == 0, "paired gold cannot be reused")
	collect_gold(0)
	expect(level.points == 6 and level.team_slot == 0, "same player gold only adds one point")
	level.team_time = FRAME / 2.0
	level._physics_process(FRAME)
	collect_gold(1)
	expect(level.points == 7 and level.team_slot == 1, "expired pickup cannot pair")
	collect_gold(0)
	expect(level.points == 10 and level.phase == Level.Phase.COMPLETE, "ten points wins")
	tap(BLUE_PAD)
	expect(level.phase == Level.Phase.PLAYING, "blue can replay from a win")
	expect(level.controllers_ready() and level.points == 0 and level.lives == 6, "replay keeps pads and restores shared stats")


func check_shield_hits_and_loss() -> void:
	tap(ORANGE_PAD)
	expect(level.charges == [0, 1] and level.shield_time[1] == 0.0, "A spends only orange's charge")
	var before := level.positions[0]
	send_shell_through(before)
	expect(level.lives == 6 and level.positions[0] == before and level.shells.is_empty(), "shield absorbs a shell")
	level.positions[0] = Level.GREEN_HOME
	level._physics_process(FRAME)
	expect(level.charges == [1, 1] and level.green_cooldown > 0.0, "green restores one charge to its collector")
	level._physics_process(FRAME)
	expect(level.charges == [1, 1], "green is consumed once")
	level.shield_time[0] = 0.0
	send_shell_through(Level.GREEN_HOME)
	expect(level.lives == 5 and level.positions[0] == Level.SPAWNS[0], "one hit costs one shared life and respawns safely")
	send_shell_through(Level.SPAWNS[0])
	expect(level.lives == 5 and level.protection[0] > 0.0, "respawn protection prevents repeat hits")
	for life in range(4, -1, -1):
		level.protection[0] = 0.0
		send_shell_through(Level.SPAWNS[0])
		expect(level.lives == life, "each unprotected hit consumes one life")
	expect(level.phase == Level.Phase.GAME_OVER, "zero lives ends the level")
	tap(ORANGE_PAD)
	expect(level.phase == Level.Phase.PLAYING and level.charges == [1, 1], "orange can replay from a loss with fresh charges")
	expect(level.green_cooldown == 0.0 and level.shells.is_empty() and level.team_time == 0.0, "replay clears transient hazards and pickups")


func check_tank_and_wall() -> void:
	var before := level.patrol
	level._physics_process(FRAME)
	expect(level.patrol.x > before.x, "patrol tank moves")
	level.positions[0] = level.patrol
	level._physics_process(FRAME)
	expect(level.lives == 5 and level.positions[0] == Level.SPAWNS[0], "patrol contact costs a life")
	level.cooldown = 0.0
	level._physics_process(FRAME)
	expect(level.aim_time == Level.AIM_DURATION and level.shells.is_empty(), "shooter warns before launching")
	level.aim_time = FRAME / 2.0
	level._physics_process(FRAME)
	expect(level.shells.size() == 1 and not level.shells[0].bounced, "warning launches an outbound shell")
	level.shells.clear()
	level.cooldown = 0.0
	level._physics_process(FRAME)
	expect(level.aim_direction.is_equal_approx(level.shooter.direction_to(level.positions[1])), "second warning targets Blue instead of a fixed wall")
	for frame in 120:
		level._physics_process(FRAME)
	expect(level.disabled_time == 0.0, "second shot no longer guarantees a self-hit")
	level.shells.clear()
	level.positions[0] = Vector2(1100, 354)
	level.cooldown = 0.0
	level._physics_process(FRAME)
	level.positions[0] = Level.SPAWNS[0]
	for frame in 120:
		level._physics_process(FRAME)
	expect(level.disabled_time > 0.0, "dodging after lock can still cause a natural self-hit")
	level._update_tanks(Level.DISABLE_DURATION)
	expect(level.disabled_time == 0.0 and level.aim_time == 0.0, "shooter recovers after its disabled interval")
	var shell := Level.Shell.new(Vector2(1168, 400), Vector2.RIGHT)
	level.shells.append(shell)
	level._update_shells(0.05)
	expect(shell.bounced and shell.velocity.x < 0.0, "marked wall reverses the shell and sets its ricochet state")
	var outside := Level.Shell.new(Vector2(1168, 175), Vector2.RIGHT)
	level.shells.append(outside)
	level._update_shells(0.05)
	expect(not outside.bounced and outside.velocity.x > 0.0, "outside the marked wall there is no bounce")
	level.positions[0] = Vector2(Level.WALL.position.x - Level.PLAYER_RADIUS - 1.0, 400)
	before = level.positions[0]
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 1.0)
	level._move_players(FRAME)
	expect(level.positions[0] == before, "the marked wall stops player movement")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)


func check_portal_circuit() -> void:
	use(PORTAL_SCENE, 5, 20)
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	expect(level.level_number == 5 and level.controllers_ready(), "Portal Circuit starts through the regular join flow")
	var y := level.portals[0].y
	level.positions.assign([Vector2(45, y - 12), Vector2(1235, y + 10)])
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, -1.0)
	axis(BLUE_PAD, JOY_AXIS_LEFT_X, 1.0)
	level._physics_process(FRAME)
	expect(level.positions[0].is_equal_approx(level.portal_exits[1] + Vector2(0, -12)), "left gate carries orange to the right-side exit")
	expect(level.positions[1].is_equal_approx(level.portal_exits[0] + Vector2(0, 10)), "right gate carries blue to the left-side exit")
	var arrivals := level.positions.duplicate()
	level._physics_process(FRAME)
	expect(level.positions[0].x < arrivals[0].x and level.positions[1].x > arrivals[1].x, "both pads keep moving inward after teleporting")
	expect(level.lives == Level.STARTING_LIVES, "both exits are clear of tanks")
	level.positions[0] = Vector2(45, y + 70)
	level._physics_process(FRAME)
	expect(level.positions[0].x < 45, "the rim outside the portal does not teleport")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)
	axis(BLUE_PAD, JOY_AXIS_LEFT_X, 0.0)

	level.reset_round()
	level.positions[1] = Vector2(103, y)
	level.gold.assign([Vector2(415, y), Vector2(1146, y)])
	level._collect_gold(0, Vector2(418, 221))
	level._update_team_hint()
	expect(level.team_hint == level.gold[1], "the gold hint accounts for the shortcut through the portal")
	level._collect_gold(1, level.team_hint)
	expect(level.points == 4 and not level.team_hint.is_finite(), "a teammate pickup awards one bonus and clears the ring")

	var energy := level.walls[1]
	expect(not level._blocks_runner(energy.center), "the energy barrier lets runners through")
	var shell := Level.Shell.new(energy.center + Vector2(0, -40), Vector2.DOWN)
	expect(level._advance_shell(shell, 0.12) and not shell.bounced, "the energy barrier absorbs shells")
	var solid := level.walls[0]
	expect(level._blocks_runner(solid.center), "the solid wall stops runners")
	shell = Level.Shell.new(solid.center + Vector2(0, -40), Vector2.DOWN)
	expect(level._advance_shell(shell, 0.12) and not shell.bounced, "the solid wall absorbs shells")
	var bank := level.walls[2]
	var normal := Vector2.UP.rotated(bank.angle)
	shell = Level.Shell.new(bank.center + normal * 40, -normal)
	level._advance_shell(shell, 0.12)
	expect(shell.bounced and shell.velocity.normalized().dot(normal) > 0.99, "the sloped ricochet wall reflects along its own normal")


# Every arena must load with reachable spawns and pickups and a clear path to the goal.
func check_worlds() -> void:
	level._configure_arena(1)
	level.reset_round()
	var names: Array[String] = []
	for number in range(1, Layouts.LAST_LEVEL + 1):
		level._configure_arena(number)
		level.reset_round()
		var world: Dictionary = Layouts.world_for(number)
		expect(not names.has(level.level_name), "arena %d has a distinct title" % number)
		names.append(level.level_name)
		expect(level.world_key == world["key"], "arena %d uses its world palette" % number)
		for at in level.spawn_points + level.initial_gold + [level.green_home]:
			expect(not level._blocks_runner(at), "arena %d keeps spawns and pickups reachable" % number)
		for field in level.fields:
			if field.exit != Vector2.ZERO:
				expect(not level._blocks_runner(field.entry) and not level._blocks_runner(field.exit), "arena %d links clear portal endpoints" % number)
	# The four worlds split the campaign evenly and lay out their own mechanics.
	for index in 4:
		var info: Dictionary = Layouts.WORLDS[index]
		expect(int(info["levels"][0]) == index * 5 + 1 and int(info["levels"][1]) == index * 5 + 5, "world %d spans five arenas" % index)
	# Molten Core carries lava and vents; Quantum Fortress carries linked fields and shifting walls.
	level._configure_arena(12)
	level.reset_round()
	expect(level.lava.size() == 3 and level.eruptions.size() == 3, "Molten Core loads lava pools and vents")
	level._configure_arena(18)
	level.reset_round()
	expect(level.fields.size() == 3, "Quantum Fortress loads two linked field pairs")
	var shifting := 0
	for wall in level.walls:
		if wall.get_meta("shift", 0.0) > 0.0:
			shifting += 1
	expect(shifting >= 2, "Quantum Fortress phases several walls in and out")


func check_campaign() -> void:
	use(LEVEL_SCENE, 0, 5)
	expect(level.ui == Level.Screen.TITLE, "a fresh campaign opens on the title")
	tap(ORANGE_PAD)
	expect(level.pads.devices == [ORANGE_PAD, -1] and level.ui == Level.Screen.TITLE, "A joins the first hunter on the title")
	tap(ORANGE_PAD)
	expect(level.ui == Level.Screen.SELECT and level.sel_index == 4, "A opens the arena select at the frontier")
	for step in 4:
		tap(ORANGE_PAD, JOY_BUTTON_DPAD_LEFT)
	expect(level.sel_index == 0, "the D-pad moves the arena cursor")
	tap(BLUE_PAD)
	expect(level.pads.devices == [ORANGE_PAD, BLUE_PAD] and level.ui == Level.Screen.SELECT, "a second pad joins on the select screen")
	tap(ORANGE_PAD)
	expect(level.ui == Level.Screen.RUN and level.level_number == 1 and level.player_count == 2, "A starts the chosen arena in co-op")
	dismiss_intro(ORANGE_PAD)
	expect(level.charges == [1, 1] and level.lives == Level.STARTING_LIVES, "the run starts with a full loadout")
	level.lives = 5
	level.charges.assign([3, 1])
	var seen: Array[String] = []
	for number in range(1, Layouts.LAST_LEVEL + 1):
		expect(level.level_number == number, "campaign loads arena %d" % number)
		expect(not seen.has(level.level_name), "arena %d keeps its own layout name" % number)
		seen.append(level.level_name)
		expect(level.phase == Level.Phase.PLAYING and level.points == 0, "arena %d begins with a fresh score" % number)
		expect(level.pads.devices == [ORANGE_PAD, BLUE_PAD], "arena %d keeps both controller slots" % number)
		expect(level.lives == 5 and level.charges == [3, 1], "arena %d keeps shared lives and shield charges" % number)
		expect(level.gold.size() == 2 and level.shells.is_empty() and level.team_time == 0.0, "arena %d clears transient state" % number)
		level.cooldown = INF
		for pickup in 6:
			if level.phase == Level.Phase.PLAYING and not level.gold.is_empty():
				collect_gold(pickup % 2)
		expect(level.phase == Level.Phase.COMPLETE, "arena %d can be cleared by collecting gold" % number)
		expect(level.pads.cleared(number), "arena %d records its clear" % number)
		expect(level.has_next_level() == (number < Layouts.LAST_LEVEL), "only the finale ends the run")
		tap(ORANGE_PAD if number % 2 == 0 else BLUE_PAD)
		if number == 1:
			tap(ORANGE_PAD)
			expect(level.level_number == 2 and level.charges == [3, 1], "both pads confirming together preserves shield charges")
		dismiss_intro(ORANGE_PAD)
	expect(level.level_number == 1 and level.lives == Level.STARTING_LIVES and level.charges == [1, 1], "A after the finale starts a fresh run")
	level.points = Level.GOAL - 1
	level._collect_gold(0, level.gold[0])
	tap(ORANGE_PAD)
	level.lives = 1
	level._hit_player(0, &"tank")
	expect(level.phase == Level.Phase.GAME_OVER and level.level_number == 2, "game over keeps the defeated arena on screen")
	tap(BLUE_PAD, JOY_BUTTON_BACK)
	expect(level.ui == Level.Screen.SELECT and level.sel_index == 1, "Back returns to the arena list for a replay")
	level.ui = Level.Screen.RUN
	tap(BLUE_PAD)
	expect(level.level_number == 2 and level.lives == Level.STARTING_LIVES and level.controllers_ready(), "A after a loss retries the defeated arena with the same controllers")


func check_team_play() -> void:
	level._configure_arena(6)
	level.reset_round()
	var before := level.gold[0]
	level._physics_process(FRAME)
	expect(before != level.gold[0], "gold moves after the opener")
	level._collect_gold(0, before)
	level._collect_gold(1, level.gold[1])
	expect(level.ammo == [false, true] and level.combos == 1, "combo awards only the finisher")
	tap(ORANGE_PAD, JOY_BUTTON_BACK)
	var time := level.cooldown
	level._physics_process(1.0)
	tap(BLUE_PAD, JOY_BUTTON_X)
	expect(level.rules_open and level.cooldown == time and level.ammo[1], "rules suspend the game")
	tap(BLUE_PAD, JOY_BUTTON_BACK)
	expect(not level.rules_open, "either controller can close rules")
	level.positions.assign([Vector2(395, 228), Vector2(515, 228)])
	level.facing[1] = Vector2.LEFT
	tap(BLUE_PAD, JOY_BUTTON_X)
	tap(BLUE_PAD, JOY_BUTTON_X)
	expect(level.shells.size() == 1 and not level.ammo[1], "X spends exactly one shot")
	for tick in 30:
		level._update_shells(FRAME)
	expect(level.lives == 6 and level.stuns[1] == 1, "friendly shot passes through partner and stuns tank")
	level._configure_arena(5)
	level.reset_round()
	level.sentry_wait = 0.0
	level._update_tanks(FRAME)
	expect(level.sentry_warning > 0.0, "second shooter warns")
	level._update_tanks(1.0)
	expect(level.shells.size() == 1, "second shooter fires")
	level.power = "Wings"
	level._take_power(0)
	expect(level.phase_left > 0.0 and level.slow_left > 0.0 and level.disabled_time > 0.0, "winged power activates timers")
	expect(level.charges[0] == 2 and level.shells.is_empty(), "winged power clears shots and adds a shield")
	level.lives = 3
	level._hit_player(0, &"tank")
	expect(level.power == "Life" and level.power_at.is_finite(), "heart appears at two lives")
	level.positions[0] = level.power_at
	level._check_pickups(0)
	expect(level.lives == 3, "heart restores one life")
	level._configure_arena(16)
	level.reset_round()
	expect(level.portals.size() == 2 and level.shell_portals(), "Quantum arenas keep rim portals that carry shots")
	level._configure_arena(17)
	level.reset_round()
	expect(level.portals.is_empty() and not level.shell_portals(), "a Quantum field arena uses linked gates instead of rim portals")
	var field := level.fields[0]
	level.positions[0] = field.entry
	level._try_field(0)
	expect(level.positions[0] == field.exit, "a phase gate links straight to its partner ring")


func check_solo() -> void:
	use(LEVEL_SCENE, 0, 1)
	tap(ORANGE_PAD)
	tap(ORANGE_PAD)
	tap(ORANGE_PAD)
	expect(level.ui == Level.Screen.RUN and level.player_count == 1 and level.level_number == 1, "one pad chooses an arena and starts solo")
	dismiss_intro(ORANGE_PAD)
	expect(level.charges[0] == 1, "starting solo keeps the starting shield")
	tap(BLUE_PAD)
	tap(BLUE_PAD, JOY_BUTTON_BACK)
	expect(not level.pads.joined(1) and not level.rules_open, "an extra pad cannot join or pause a solo run")
	tap(ORANGE_PAD)
	expect(level.charges[0] == 0 and level.shield_time[0] > 0.0, "A shields during solo play")
	var start := level.positions[0]
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 1.0)
	level._physics_process(FRAME)
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)
	expect(level.positions[0].x > start.x, "the solo runner moves with the joined stick")

	level.positions[1] = level.gold[0]
	send_shell_through(level.positions[1])
	level._physics_process(FRAME)
	expect(level.points == 0 and level.lives == 6, "the unused player cannot collect gold or be hit by shells")
	level.positions[1] = level.shooter
	level._physics_process(FRAME)
	expect(level.lives == 6, "the unused player cannot collide with a tank")
	level.cooldown = 0.0
	level._update_tanks(FRAME)
	expect(level.aim_direction.is_equal_approx(level.shooter.direction_to(level.positions[0])) and level.target_slot == 0, "the main shooter keeps targeting the solo runner")

	collect_gold(0)
	expect(level.team_hint.is_finite() and level.bonus_slot() == 0, "the solo bonus highlights gold for the only runner")
	collect_gold(0)
	expect(level.points == 4 and level.combos == 1, "one runner can complete a gold pair")
	Input.joy_connection_changed.emit(ORANGE_PAD, false)
	var elapsed_before := level.elapsed
	level._physics_process(1.0)
	expect(not level.controllers_ready() and level.elapsed == elapsed_before, "unplugging the solo controller pauses the run")
	tap(BLUE_PAD)
	expect(level.controllers_ready() and level.pads.devices == [BLUE_PAD, -1] and level.points == 4, "a replacement controller resumes solo in the first slot")

	for number in range(1, Layouts.LAST_LEVEL + 1):
		expect(level.level_number == number and level.player_count == 1, "solo reaches arena %d with one player" % number)
		if number == 5:
			level.sentry_wait = 0.0
			level._update_tanks(FRAME)
			expect(level.sentry_aim.is_equal_approx(level.sentry.direction_to(level.positions[0])) and level.sentry_target == 0, "the sentry keeps targeting the solo runner")
		if number == 6:
			collect_gold(0)
			collect_gold(0)
			expect(level.ammo[0], "a solo pair earns a shot in Arena 6")
			tap(BLUE_PAD, JOY_BUTTON_X)
			expect(not level.ammo[0] and level.shells.size() == 1 and level.shells[0].owner == 0, "the solo runner can fire")
		for pickup in Level.GOAL:
			if level.phase == Level.Phase.PLAYING:
				level._collect_gold(0, level.positions[0])
		expect(level.phase == Level.Phase.COMPLETE, "solo clears arena %d" % number)
		tap(BLUE_PAD)
		dismiss_intro(BLUE_PAD)
	expect(level.level_number == 1 and level.player_count == 1 and level.controllers_ready(), "a solo rematch keeps one controller and returns to Level 1")

	use(PORTAL_SCENE, 5, 20)
	tap(ORANGE_PAD)
	tap(ORANGE_PAD, JOY_BUTTON_START)
	level.sentry_wait = 0.0
	level._update_tanks(FRAME)
	expect(level.level_number == 5 and level.sentry_aim.is_equal_approx(level.sentry.direction_to(level.positions[0])), "a solo Portal Circuit practice starts with the sentry targeting the only runner")


# Unlock progression and local records advance the frontier and keep the best result.

# Each world adds its own movement, hazard and elite behaviour.
func check_mechanics() -> void:
	use(LEVEL_SCENE, 1, 20)
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	expect(level.controllers_ready() and level.phase == Level.Phase.PLAYING, "the practice world starts for mechanics")

	# Frozen Circuit: momentum builds and keeps gliding after the stick is released.
	level._configure_arena(7)
	level.reset_round()
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 1.0)
	for frame in 20:
		level._move_players(FRAME)
	expect(level.float_velocity[0].length() > 0.0, "ice builds up runner momentum")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)
	var glide := level.positions[0]
	level._move_players(FRAME)
	expect(level.positions[0] != glide and level.float_velocity[0].length() > 0.0, "the runner keeps gliding after the stick is released")
	# The Neon Foundry keeps its direct, crisp movement.
	level._configure_arena(2)
	level.reset_round()
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 1.0)
	level._move_players(FRAME)
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)
	var stopped := level.positions[0]
	level._move_players(FRAME)
	expect(level.positions[0] == stopped, "foundry movement stops with the stick")

	# Molten Core: open lava bites, an eruption catches a standing runner, plates move.
	level._configure_arena(12)
	level.reset_round()
	level.positions[0] = level.lava[0]["at"]
	var alive := level.lives
	level._move_players(FRAME)
	expect(level.lives == alive - 1 and level.positions[0] == level.spawn_points[0], "an open lava pool costs a life and respawns the runner")
	level.reset_round()
	level.positions[0] = level.eruptions[0]["at"]
	level.eruptions[0]["warn"] = FRAME / 2.0
	level._update_world(FRAME)
	expect(level.lives == alive - 1, "an eruption catches a runner on the vent")
	level._configure_arena(11)
	level.reset_round()
	var plate := level.walls[0]
	var home := plate.home
	level.elapsed = 1.4
	level._update_world(FRAME)
	expect(plate.center != home, "a moving plate slides off its home position")

	# Quantum Fortress: shifting walls phase out, elite tanks fire a spread.
	level._configure_arena(16)
	level.reset_round()
	var shift := level.walls[0]
	level.elapsed = 0.0
	level._update_world(FRAME)
	expect(shift.present, "a shifting wall starts solid")
	level.elapsed = 0.8 * float(shift.get_meta("shift"))
	level._update_world(FRAME)
	expect(not shift.present and not level._blocks_runner(shift.center), "a shifted wall phases out and lets runners pass")
	level._configure_arena(16)
	level.reset_round()
	level.target_slot = 0
	level.cooldown = 0.0
	level._update_tanks(FRAME)
	level.aim_time = FRAME / 2.0
	level._update_tanks(FRAME)
	expect(level.shells.size() == 3, "elite Quantum tanks fire a three-round spread")


# Phase gates link both ways, and arriving at a gate does not bounce straight back.
func check_phase_gates() -> void:
	use(LEVEL_SCENE, 16, 20)
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	level.reset_round()
	expect(level.fields.size() == 3 and level.fields[0].exit != Vector2.ZERO, "the Phase Gate arena loads its linked field pair")
	var field = level.fields[0]

	# Forward: stepping into the entry ring appears at the partner ring.
	level.positions[0] = field.entry
	level._try_field(0)
	expect(level.positions[0] == field.exit, "a runner entering the first ring appears at its partner")

	# Standing on the arrival ring is not sent straight back to the gate just left.
	level._try_field(0)
	expect(level.positions[0] == field.exit, "arriving at a gate does not teleport straight back")

	# Reverse: a different runner entering the partner ring arrives at the first.
	level.positions[1] = field.exit
	level._try_field(1)
	expect(level.positions[1] == field.entry, "a runner entering the partner ring appears at the first")

	# After stepping clear of the arrival ring, the entry gate works again.
	level.positions[0] = field.exit + Vector2(0, Level.FIELD_RADIUS + 40.0)
	level._move_players(FRAME)
	level.positions[0] = field.entry
	level._try_field(0)
	expect(level.positions[0] == field.exit, "a phase gate re-arms after the runner steps clear")
	level.reset_round()
	expect(level.field_cool == [Vector2.INF, Vector2.INF], "a fresh round clears any phase gate lock")


# Arena 16's paired shifting walls alternate so one lane is open while the other is shut.
func check_shifting_walls() -> void:
	use(LEVEL_SCENE, 16, 20)
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	level.reset_round()
	expect(level.walls.size() >= 2, "the Phase Gate arena places its paired walls")
	var left = level.walls[0]
	var right = level.walls[1]
	expect(left.get_meta("offset") != right.get_meta("offset"), "the paired shifting walls stagger their timing")
	var shift := float(left.get_meta("shift"))
	level.elapsed = 0.35 * shift
	level._update_world(FRAME)
	expect(left.present and not right.present, "the first wall is solid while its partner is phased out")
	level.elapsed = 0.85 * shift
	level._update_world(FRAME)
	expect(not left.present and right.present, "the pair alternates as time advances")


func check_records() -> void:
	use(LEVEL_SCENE, 0, 5)
	var pads = level.pads
	tap(ORANGE_PAD)
	tap(ORANGE_PAD)
	tap(ORANGE_PAD)
	expect(level.ui == Level.Screen.RUN and level.level_number == 5, "a full frontier lets the fifth arena be chosen")
	dismiss_intro(ORANGE_PAD)
	level.points = Level.GOAL - 1
	level.combos = 2
	level.lives = 4
	level._collect_gold(0, level.positions[0])
	tap(ORANGE_PAD)
	expect(pads.max_unlocked == 6, "clearing arena 5 unlocks the Frozen Circuit")
	expect(pads.is_unlocked(6) and not pads.is_unlocked(7), "the frontier stops at the next arena")
	expect(int(pads.record_for(5)["best_points"]) == Level.GOAL, "the clear stores the best score")
	expect(int(pads.record_for(5)["best_combos"]) == 2, "the clear stores the best bonuses")
	expect(pads.cleared(5), "the arena is marked cleared")

	# A better replay raises the record; a weaker one leaves it alone.
	level._configure_arena(5)
	level.reset_round()
	level.points = Level.GOAL - 1
	level.combos = 1
	level._collect_gold(0, level.positions[0])
	expect(int(pads.record_for(5)["best_combos"]) == 2, "a weaker replay keeps the best record")
	level._configure_arena(5)
	level.reset_round()
	level.points = Level.GOAL - 1
	level.combos = 3
	level._collect_gold(0, level.positions[0])
	expect(int(pads.record_for(5)["best_combos"]) == 3, "a stronger replay raises the record")

	# Replays are allowed for any unlocked arena, and locked arenas stay locked.
	pads.max_unlocked = 6
	expect(pads.is_unlocked(2) and pads.is_unlocked(6) and not pads.is_unlocked(7), "unlocked arenas stay replayable while later ones stay locked")
	level.ui = Level.Screen.SELECT
	level.sel_unlocked = 6
	level.sel_index = 6
	var held := level.level_number
	level._ui_a(ORANGE_PAD)
	expect(level.level_number == held and level.ui == Level.Screen.SELECT, "selecting a locked arena does nothing")
	level.sel_index = 5
	level._ui_a(ORANGE_PAD)
	expect(level.level_number == 6 and level.ui == Level.Screen.RUN, "selecting an unlocked arena starts it")

	# Records survive a restart, and a corrupt save falls back to a fresh frontier.
	pads.max_unlocked = 9
	pads.level_records.clear()
	pads.record_clear(8, {"points": 13, "combos": 4, "lives": 3})
	var reloaded = Pads.new()
	reloaded.record_path = TEST_RECORDS
	root.add_child(reloaded)
	expect(reloaded.max_unlocked == 9 and reloaded.cleared(8) and int(reloaded.record_for(8)["best_points"]) == 13, "records survive a restart")
	reloaded.free()
	var file := FileAccess.open(TEST_RECORDS, FileAccess.WRITE)
	file.store_string("{ not valid json")
	file.close()
	var recovered = Pads.new()
	recovered.record_path = TEST_RECORDS
	root.add_child(recovered)
	expect(recovered.max_unlocked == 5 and recovered.level_records.is_empty(), "a corrupt save falls back to a fresh frontier")
	recovered.free()


# Clearing an arena saves the newly unlocked frontier to disk before the write,
# so a reload sees the next arena (including the world transitions at 5 and 19).
func check_unlock_persistence() -> void:
	# Arena 5 with only five arenas unlocked: clearing it must persist Arena 6.
	use(LEVEL_SCENE, 0, 5)
	var pads = level.pads
	expect(pads.max_unlocked == 5 and not pads.is_unlocked(6), "the frontier starts at arena five")
	var advanced := pads.record_clear(5, {"points": 10, "combos": 0, "lives": 4})
	expect(advanced and pads.max_unlocked == 6, "clearing arena five unlocks arena six in memory")
	var reopened = Pads.new()
	reopened.record_path = TEST_RECORDS
	root.add_child(reopened)
	expect(reopened.max_unlocked == 6 and reopened.is_unlocked(6) and not reopened.is_unlocked(7), "a reload sees the new frontier and stops at arena six")
	reopened.free()

	# Arena 19 with nineteen arenas unlocked: clearing the last arena of Quantum
	# Fortress unlocks the Arena 20 finale and survives a reload.
	pads.max_unlocked = 19
	pads.level_records.clear()
	pads.save_records()
	expect(not pads.is_unlocked(20), "the finale is still locked before arena nineteen is cleared")
	var finished := pads.record_clear(19, {"points": 12, "combos": 3, "lives": 2})
	expect(finished and pads.max_unlocked == 20, "clearing arena nineteen unlocks the finale in memory")
	var finale = Pads.new()
	finale.record_path = TEST_RECORDS
	root.add_child(finale)
	expect(finale.max_unlocked == 20 and finale.is_unlocked(20), "a reload sees the finale unlocked")
	finale.free()


func check_diagnostic() -> void:
	root.remove_child(level)
	level.free()
	var diagnostic = DIAGNOSTIC_SCENE.instantiate()
	root.add_child(diagnostic)
	diagnostic.set_process(false)
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	tap(BLUE_PAD)
	expect(diagnostic.pads.devices == [ORANGE_PAD, BLUE_PAD], "original diagnostic still joins both devices")
	expect(diagnostic.shield_time[0] == 0.0 and diagnostic.shield_time[1] > 0.0, "original diagnostic flashes only the matching shield")


func dismiss_intro(device: int) -> void:
	if level.intro_number != 0:
		# The suite sends many events in one engine frame. Real players
		# confirm the card on a later frame.
		level.result_confirm_frame = -1
		tap(device)
		expect(level.intro_number == 0, "A dismisses the introduction")
		level.result_confirm_frame = -1


func check_arcade_update() -> void:
	use(LEVEL_SCENE, 0, 20)
	tap(ORANGE_PAD)
	tap(ORANGE_PAD)
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, -1.0)
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, -1.0)
	expect(level.sel_index == 18, "holding a stick selects one arena, not a stream of arenas")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)
	tap(ORANGE_PAD, JOY_BUTTON_DPAD_UP)
	expect(level.sel_index == 13, "D-pad up jumps one world")
	tap(ORANGE_PAD, JOY_BUTTON_X)
	expect(level.pads.difficulty == 2, "X selects Expert")
	tap(ORANGE_PAD, JOY_BUTTON_X)
	expect(level.pads.difficulty == 0, "X wraps to Casual")
	tap(ORANGE_PAD, JOY_BUTTON_LEFT_SHOULDER)
	tap(ORANGE_PAD, JOY_BUTTON_RIGHT_SHOULDER)
	var saved = Pads.new()
	saved.record_path = TEST_RECORDS
	root.add_child(saved)
	expect(saved.difficulty == 0 and saved.effects_volume == 100 and saved.music_volume == 50, "difficulty and volume settings survive reload")
	saved.free()
	level.sel_index = 15
	tap(ORANGE_PAD)
	expect(level.player_count == 1 and level.intro_number == 16 and level.lives == 10, "starting Quantum solo shows its card and Casual lives")
	var before := level.elapsed
	level._physics_process(1.0)
	tap(ORANGE_PAD)
	expect(level.elapsed == before and level.intro_number == 16 and level.charges[0] == 1, "intro pauses play and cannot be skipped by another A in the same frame")
	dismiss_intro(ORANGE_PAD)
	expect(level.charges == [1, 1], "dismissing an introduction does not spend a shield")
	level.phase = Level.Phase.GAME_OVER
	tap(ORANGE_PAD, JOY_BUTTON_B)
	expect(level.ui == Level.Screen.SELECT and level.sel_index == 15, "B returns to the defeated arena in the menu")
	tap(BLUE_PAD)
	tap(ORANGE_PAD)
	expect(level.player_count == 2 and level.intro_number == 0 and level.pads.player_limit == 2, "a second pad joins after solo and a seen card stays dismissed")
	Input.joy_connection_changed.emit(BLUE_PAD, false)
	tap(BLUE_PAD)
	expect(level.controllers_ready(), "blue reconnects after switching from solo to co-op")
	var wall = level.walls[0]
	level.elapsed = 2.2
	level._update_world(FRAME)
	expect(not wall.present and wall.closing > 0.0, "an open shifting wall warns before it closes")
	level.positions[0] = wall.center
	level.elapsed = 2.4
	level._update_world(FRAME)
	axis(ORANGE_PAD, JOY_AXIS_LEFT_Y, -1.0)
	level._move_players(FRAME)
	expect(level.positions[0] == wall.center, "a closing wall intentionally traps a runner")
	level.elapsed = 4.3
	level._update_world(FRAME)
	level._move_players(FRAME)
	expect(level.positions[0] != wall.center, "a trapped runner escapes when the wall opens")
	axis(ORANGE_PAD, JOY_AXIS_LEFT_Y, 0.0)
	level._configure_arena(12)
	level.reset_round()
	level.lives = 1
	level.positions[0] = level.lava[0]["at"]
	level.positions[1] = level.lava[1]["at"]
	level._physics_process(FRAME)
	expect(level.lives == 0 and level.phase == Level.Phase.GAME_OVER, "simultaneous lava hits stop at zero lives")
	tap(BLUE_PAD)
	expect(level.lives == 10 and level.level_number == 12 and level.charges == [1, 1], "A retries this arena with Casual lives")
	level._configure_arena(6)
	level.reset_round()
	level._collect_gold(0, level.gold[0])
	expect(level.team_time == 6.0, "Casual gives six seconds to finish a pair")
	level._collect_gold(1, level.gold[1])
	expect(level.ammo[1], "finishing a gold pair earns an X shot")
	level.positions.assign([Vector2(395, 228), Vector2(515, 228)])
	level.facing[1] = Vector2.LEFT
	level.result_confirm_frame = -1
	tap(BLUE_PAD, JOY_BUTTON_X)
	for tick in 30:
		level._update_shells(FRAME)
	expect(level.reward_gold.size() == 1 and level.rewarded_tanks[0], "a player shot drops a collectable tank reward")
	if not level.reward_gold.is_empty():
		var reward := level.reward_gold[0]
		level.positions[0] = reward
		var points := level.points
		level._check_pickups(0)
		expect(level.points == points + 2 and level.reward_gold.is_empty(), "either partner can collect the special +2 gem")
	level.disabled_time = 0.0
	level._drop_tank_reward(level.shooter, 1)
	expect(level.reward_gold.is_empty(), "the same tank cannot be farmed for more rewards")
	level.reset_round()
	expect(not level.rewarded_tanks.has(true), "retrying clears tank reward history")
	level.pads.difficulty = 2
	level.reset_round()
	expect(level.lives == 4 and level.team_window() == 3.0 and level.aim_duration() < Level.AIM_DURATION, "Expert has four lives and shorter warnings and bonuses")
	level.cooldown = 0.0
	level._update_tanks(FRAME)
	expect(is_equal_approx(level.aim_time, level.aim_duration()), "the tank uses the difficulty warning duration")
	var audio = level.get_node("ArenaAudio")
	for world in Layouts.WORLDS:
		var theme: AudioStreamWAV = audio._make_theme(world["key"])
		expect(theme.loop_mode == AudioStreamWAV.LOOP_FORWARD and theme.data.size() > 0, "world theme generates looping PCM audio")


func collect_gold(slot: int) -> void:
	level.positions[slot] = level.gold[0]
	level._physics_process(FRAME)


func send_shell_through(at: Vector2) -> void:
	level.shells.append(Level.Shell.new(at - Vector2(47, 0), Vector2.RIGHT))
	level._update_shells(0.2)


func tap(device: int, button := JOY_BUTTON_A) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func axis(device: int, axis_index: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis_index
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func expect(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)
