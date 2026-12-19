extends SceneTree
## Renders the game to PNG files so the new character art can be reviewed
## without a physical display. Run it windowed (not --headless) so the
## renderer produces real frames:
##
##   xvfb-run -s "-screen 0 1920x1080x24" godot --path . \
##       --script res://tests/render_check.gd --resolution 1920x1080 --windowed
##
## Screenshots land in the project's `.shots/` folder and are not committed.

const Level = preload("res://level_one.gd")
const PORTAL_SCENE = preload("res://level_five.tscn")
const TEST_RECORDS := "user://gemhunt_render_records.json"
const SHOT_DIR := "res://.shots"

const ORANGE_PAD := 10
const BLUE_PAD := 11

var level: Level
var view: Node2D


func _initialize() -> void:
	run.call_deferred()


func _frames(count: int) -> void:
	for _step in count:
		await process_frame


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


func shoot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s/%s.png" % [SHOT_DIR, name]
	var error := image.save_png(path)
	if error != OK:
		printerr("could not write ", path, " (", error, ")")
	else:
		print("wrote ", path, " ", image.get_size())


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	if FileAccess.file_exists(TEST_RECORDS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RECORDS))
	level = PORTAL_SCENE.instantiate()
	root.add_child(level)
	view = level.get_node("ArenaView")
	level.pads.record_path = TEST_RECORDS
	level.pads.level_records.clear()
	level.pads.max_unlocked = 20

	# Title screen with a joined pad, showing the preview artwork.
	tap(ORANGE_PAD)
	await _frames(30)
	await shoot("01_title_orange")

	# Second pad joins and the Portal Circuit round begins.
	tap(BLUE_PAD)
	await _frames(10)

	# Both hunters run in opposite directions so facing and the run cycle show.
	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, -1.0)
	axis(ORANGE_PAD, JOY_AXIS_LEFT_Y, -0.55)
	axis(BLUE_PAD, JOY_AXIS_LEFT_X, 1.0)
	axis(BLUE_PAD, JOY_AXIS_LEFT_Y, 0.55)
	await _frames(22)
	await shoot("02_portal_circuit_run")

	axis(ORANGE_PAD, JOY_AXIS_LEFT_X, 0.0)
	axis(ORANGE_PAD, JOY_AXIS_LEFT_Y, -1.0)
	axis(BLUE_PAD, JOY_AXIS_LEFT_X, 0.0)
	axis(BLUE_PAD, JOY_AXIS_LEFT_Y, 1.0)
	await _frames(18)
	await shoot("03_facing_north_south")

	# Shields: pressing A spends a charge on each joined pad.
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	await _frames(4)
	await shoot("04_shields")

	# A stored shot marker appears once a hunter earns one.
	level.ammo[0] = true
	level.ammo[1] = true
	await _frames(6)
	await shoot("05_shot_markers")

	# Respawn protection rings.
	level.shield_time[0] = 0.0
	level.shield_time[1] = 0.0
	level.protection[0] = 1.5
	level.protection[1] = 1.5
	await _frames(6)
	await shoot("06_protection")

	# Rules overlay (opaque) must cover the runners.
	level.protection[0] = 0.0
	level.protection[1] = 0.0
	level.rules_open = true
	await _frames(6)
	view.queue_redraw()
	await _frames(2)
	await shoot("07_rules")
	level.rules_open = false

	# Arena-cleared overlay.
	level.phase = Level.Phase.COMPLETE
	await _frames(6)
	await shoot("08_arena_cleared")
	level.phase = Level.Phase.PLAYING

	if FileAccess.file_exists(TEST_RECORDS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RECORDS))
	print("render check complete")
	quit(0)
