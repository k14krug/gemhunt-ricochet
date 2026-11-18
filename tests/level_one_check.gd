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
	check_diagnostic()
	if failures.is_empty():
		print("PASS: controller routing, scoring, shields, hits, ricochet, portals, and the full ten-level run")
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
	expect(not level.both_joined() and level.cooldown == before, "disconnect pauses hazards")
	tap(BLUE_PAD)
	expect(level.both_joined() and level.phase == Level.Phase.PLAYING, "replacement resumes the current run")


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
	expect(level.both_joined() and level.points == 0 and level.lives == 6, "replay keeps pads and restores shared stats")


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
	expect(level.aim_time > 0.0 and level.aim_direction == Vector2.RIGHT, "bank shot warns along the marked wall")
	for frame in 120:
		level._physics_process(FRAME)
	expect(level.disabled_time > 0.0 and level.shells.is_empty(), "bank shot returns to disable its own shooter")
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
	expect(level.level_number == 5 and level.both_joined(), "Portal Circuit starts through the regular join flow")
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
	expect(level.level_number == 1 and level.lives == Level.STARTING_LIVES and level.both_joined(), "A after a loss starts Level 1 with the same controllers")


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


func tap(device: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = JOY_BUTTON_A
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
