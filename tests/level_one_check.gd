extends SceneTree

const Level = preload("res://level_one.gd")
const LEVEL_SCENE = preload("res://level_one.tscn")
const PORTAL_SCENE = preload("res://level_five.tscn")
const DIAGNOSTIC_SCENE = preload("res://controller_test.tscn")
const FRAME := 1.0 / 60.0
const ORANGE_PAD := 10
const BLUE_PAD := 11

var failures: Array[String] = []
var level: Level


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	level = LEVEL_SCENE.instantiate()
	level.practice_level = 1
	root.add_child(level)
	level.set_physics_process(false)
	check_input()
	check_pickups_and_win()
	check_shield_hits_and_loss()
	check_tank_and_wall()
	check_portal_circuit()
	check_campaign()
	check_team_play()
	check_solo()
	check_diagnostic()
	if failures.is_empty():
		print("PASS: solo and co-op campaigns, controller routing, scoring, shields, hits, ricochet, and portals")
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
	root.remove_child(level)
	level.free()
	level = PORTAL_SCENE.instantiate()
	root.add_child(level)
	level.set_physics_process(false)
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


func check_campaign() -> void:
	root.remove_child(level)
	level.free()
	level = LEVEL_SCENE.instantiate()
	root.add_child(level)
	level.set_physics_process(false)
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	level.lives = 5
	level.charges.assign([3, 1])
	var names: Array[String] = []
	for number in range(1, 11):
		expect(level.level_number == number, "campaign loads arena %d" % number)
		expect(not names.has(level.level_name), "arena %d has a distinct title" % number)
		names.append(level.level_name)
		expect(level.phase == Level.Phase.PLAYING and level.points == 0, "arena %d begins with a fresh score" % number)
		expect(level.pads.devices == [ORANGE_PAD, BLUE_PAD], "arena %d keeps both controller slots" % number)
		expect(level.lives == 5 and level.charges == [3, 1], "arena %d keeps shared lives and shield charges" % number)
		expect(level.gold.size() == 2 and level.shells.is_empty() and level.team_time == 0.0, "arena %d clears transient state" % number)
		for at in level.spawn_points + level.initial_gold + [level.green_home]:
			expect(not level._blocks_runner(at), "arena %d has reachable spawns and pickups" % number)
		if number == 5:
			expect(level.level_name == "PORTAL CIRCUIT" and level.portals.size() == 2, "campaign Level 5 loads Portal Circuit")
		level.cooldown = INF
		for pickup in 6:
			if level.phase == Level.Phase.PLAYING and not level.gold.is_empty():
				collect_gold(pickup % 2)
		expect(level.phase == Level.Phase.COMPLETE, "arena %d can be cleared by collecting gold" % number)
		expect(level.has_next_level() == (number < 10), "only the finale ends the run")
		tap(ORANGE_PAD if number % 2 == 0 else BLUE_PAD)
		if number == 1:
			tap(ORANGE_PAD)
			expect(level.level_number == 2 and level.charges == [3, 1], "both pads confirming together preserves shield charges")
	expect(level.level_number == 1 and level.lives == Level.STARTING_LIVES and level.charges == [1, 1], "A after the finale starts a fresh run")
	level.points = Level.GOAL - 1
	level._collect_gold(0, level.gold[0])
	tap(ORANGE_PAD)
	level.lives = 1
	level._hit_player(0, &"tank")
	expect(level.phase == Level.Phase.GAME_OVER and level.level_number == 2, "game over keeps the defeated arena on screen")
	tap(BLUE_PAD)
	expect(level.level_number == 1 and level.lives == Level.STARTING_LIVES and level.controllers_ready(), "A after a loss starts Level 1 with the same controllers")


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
	expect(level.charges[0] == 2 and level.shells.is_empty(), "winged power clears shots and adds shield")
	level.lives = 3
	level._hit_player(0, &"tank")
	expect(level.power == "Life" and level.power_at.is_finite(), "heart appears at two lives")
	level.positions[0] = level.power_at
	level._check_pickups(0)
	expect(level.lives == 3, "heart restores one life")
	level._configure_arena(8)
	level.reset_round()
	var shot := Level.Shell.new(Vector2(30, level.portals[0].y), Vector2.LEFT)
	level._advance_shell(shot, FRAME)
	expect(shot.position.x > 1200, "shells travel through marked portals")
	level.reset_round()
	expect(not level.ammo.has(true) and level.phase_left == 0.0 and level.combos == 0, "replay clears power state")


func check_solo() -> void:
	level.free()
	level = LEVEL_SCENE.instantiate()
	root.add_child(level)
	level.set_physics_process(false)
	tap(ORANGE_PAD)
	tap(BLUE_PAD, JOY_BUTTON_START)
	expect(level.phase == Level.Phase.READY, "an unjoined pad cannot start solo")
	tap(ORANGE_PAD, JOY_BUTTON_START)
	expect(level.phase == Level.Phase.PLAYING and level.player_count == 1, "joined pad starts solo")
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

	for number in range(1, 11):
		expect(level.level_number == number and level.player_count == 1, "solo reaches arena %d with one player" % number)
		if number == 5:
			level.sentry_wait = 0.0
			level._update_tanks(FRAME)
			expect(level.sentry_aim.is_equal_approx(level.sentry.direction_to(level.positions[0])) and level.sentry_target == 0, "the sentry keeps targeting the solo runner")
		if number == 6:
			collect_gold(0)
			collect_gold(0)
			expect(level.ammo[0], "a solo pair earns a shot in Level 6")
			tap(BLUE_PAD, JOY_BUTTON_X)
			expect(not level.ammo[0] and level.shells.size() == 1 and level.shells[0].owner == 0, "the solo runner can fire")
		for pickup in Level.GOAL:
			if level.phase == Level.Phase.PLAYING:
				level._collect_gold(0, level.positions[0])
		expect(level.phase == Level.Phase.COMPLETE, "solo clears arena %d" % number)
		tap(BLUE_PAD)
	expect(level.level_number == 1 and level.player_count == 1 and level.controllers_ready(), "a solo rematch keeps one controller and returns to Level 1")

	level.free()
	level = PORTAL_SCENE.instantiate()
	root.add_child(level)
	level.set_physics_process(false)
	tap(ORANGE_PAD)
	tap(ORANGE_PAD, JOY_BUTTON_START)
	level.sentry_wait = 0.0
	level._update_tanks(FRAME)
	expect(level.level_number == 5 and level.sentry_aim.is_equal_approx(level.sentry.direction_to(level.positions[0])), "a solo Portal Circuit practice starts with the sentry targeting the only runner")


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
