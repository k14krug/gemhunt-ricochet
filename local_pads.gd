extends Node

signal a_pressed(slot: int)
signal players_changed

const NO_DEVICE := -1
const STICK_DEADZONE := 0.2
const PLAYER_COLORS := [Color("ff9b50"), Color("63c7ff")]
const PLAYER_NAMES := ["Orange", "Blue"]
var record_path := "user://gemhunt_records.json"
const SAVE_VERSION := 1

var devices: Array[int] = [NO_DEVICE, NO_DEVICE]
var player_limit := 2
# Menus own pad joining so a single A press does not both join and confirm.
var accept_join := true
# Highest level the campaign has unlocked. Levels 1-5 are an open world from the start.
var max_unlocked := 5
# Per-level local records: best score, clears and best team bonuses.
var level_records: Dictionary = {}
var difficulty := 1
var effects_volume := 75
var music_volume := 25


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	load_records()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		var slot := devices.find(event.device)
		if slot != -1:
			a_pressed.emit(slot)
		elif accept_join:
			slot = devices.find(NO_DEVICE)
			if slot >= 0 and slot < player_limit:
				devices[slot] = event.device
				players_changed.emit()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F11:
				var window := get_window()
				if window.mode == Window.MODE_FULLSCREEN:
					window.mode = Window.MODE_WINDOWED
				else:
					window.mode = Window.MODE_FULLSCREEN
			KEY_ESCAPE:
				get_tree().quit()


func joined(slot: int) -> bool:
	return devices[slot] != NO_DEVICE


func stick_for(slot: int) -> Vector2:
	if not joined(slot):
		return Vector2.ZERO
	var device := devices[slot]
	var stick := Vector2(
		Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(device, JOY_AXIS_LEFT_Y),
	)
	var strength := inverse_lerp(STICK_DEADZONE, 1.0, clampf(stick.length(), STICK_DEADZONE, 1.0))
	return stick.normalized() * strength


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		return
	var slot := devices.find(device)
	if slot != -1:
		devices[slot] = NO_DEVICE
		players_changed.emit()


func is_unlocked(level: int) -> bool:
	return level <= max_unlocked


# Records a clear and unlocks the next level. Returns true when this advanced the frontier.
func record_clear(level: int, record: Dictionary) -> bool:
	if level <= 0 or level > 20:
		return false
	var entry: Dictionary = level_records.get(level, {})
	entry["cleared"] = true
	entry["best_points"] = maxi(int(entry.get("best_points", 0)), int(record.get("points", 0)))
	entry["best_combos"] = maxi(int(entry.get("best_combos", 0)), int(record.get("combos", 0)))
	entry["best_lives"] = maxi(int(entry.get("best_lives", 0)), int(record.get("lives", 0)))
	level_records[level] = entry
	var before := max_unlocked
	max_unlocked = maxi(max_unlocked, mini(level + 1, 20))
	save_records()
	return max_unlocked > before


func record_for(level: int) -> Dictionary:
	return level_records.get(level, {})


func cleared(level: int) -> bool:
	return level_records.has(level)


func save_records() -> void:
	var file := FileAccess.open(record_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"version": SAVE_VERSION,
		"max_unlocked": max_unlocked,
		"levels": level_records,
		"difficulty": difficulty,
		"effects_volume": effects_volume,
		"music_volume": music_volume,
	}))
	file.close()


func load_records() -> void:
	if not FileAccess.file_exists(record_path):
		return
	var file := FileAccess.open(record_path, FileAccess.READ)
	if file == null:
		return
	var raw := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(raw) != OK:
		return
	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return
	# Untrusted local data: clamp the frontier and keep only sane per-level records.
	max_unlocked = clampi(int(data.get("max_unlocked", 5)), 5, 20)
	difficulty = clampi(int(data.get("difficulty", 1)), 0, 2)
	effects_volume = clampi(int(data.get("effects_volume", 75)), 0, 100)
	music_volume = clampi(int(data.get("music_volume", 25)), 0, 100)
	level_records.clear()
	if data.get("levels") is Dictionary:
		for key in data["levels"]:
			var number := int(str(key)) if not (key is int or key is float) else int(key)
			var entry = data["levels"][key]
			if number >= 1 and number <= 20 and entry is Dictionary:
				level_records[number] = {
					"cleared": true,
					"best_points": maxi(0, int(entry.get("best_points", 0))),
					"best_combos": maxi(0, int(entry.get("best_combos", 0))),
					"best_lives": clampi(int(entry.get("best_lives", 0)), 0, 99),
				}
