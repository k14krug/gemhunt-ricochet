extends SceneTree
## Renders the campaign title and arena-select screens to PNG so the preview
## character art can be reviewed without a physical display.
##
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
##       --script res://tests/render_screens.gd --resolution 1920x1080 --windowed

const LEVEL_SCENE = preload("res://level_one.tscn")
const TEST_RECORDS := "user://gemhunt_screen_records.json"
const SHOT_DIR := "res://.shots"

const ORANGE_PAD := 10
const BLUE_PAD := 11

var level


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


func shoot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s/%s.png" % [SHOT_DIR, name]
	if image.save_png(path) != OK:
		printerr("could not write ", path)
	else:
		print("wrote ", path, " ", image.get_size())


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	if FileAccess.file_exists(TEST_RECORDS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RECORDS))
	level = LEVEL_SCENE.instantiate()
	root.add_child(level)
	level.pads.record_path = TEST_RECORDS
	level.pads.level_records.clear()
	level.pads.max_unlocked = 20

	# Campaign title with both hunters joined, showing the preview artwork.
	tap(ORANGE_PAD)
	tap(BLUE_PAD)
	await _frames(60)
	await shoot("10_title_two_players")

	# Arena select, reached by pressing A again on a joined pad.
	tap(ORANGE_PAD)
	await _frames(30)
	await shoot("11_select")

	# The first illustrated card uses the character art in its illustration.
	level.ui = level.Screen.RUN
	level.intro_number = 1
	level.phase = level.Phase.READY
	await _frames(20)
	await shoot("12_intro_card")

	if FileAccess.file_exists(TEST_RECORDS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_RECORDS))
	print("screen render complete")
	quit(0)
