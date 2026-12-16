extends Node

signal a_pressed(slot: int)
signal players_changed

const NO_DEVICE := -1
const STICK_DEADZONE := 0.2
const PLAYER_COLORS := [Color("ff9b50"), Color("63c7ff")]
const PLAYER_NAMES := ["Orange", "Blue"]

var devices: Array[int] = [NO_DEVICE, NO_DEVICE]
var player_limit := 2


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		var slot := devices.find(event.device)
		if slot != -1:
			a_pressed.emit(slot)
		else:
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
