extends Node

const RATE := 22050

var cues: Dictionary[StringName, AudioStreamWAV] = {}
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
var music: AudioStreamPlayer
var themes: Dictionary[String, AudioStreamWAV] = {}
var current_world := ""


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for index in 8:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	_make_cue(&"gold", 740.0, 1040.0, 0.09)
	_make_cue(&"team", 660.0, 1320.0, 0.21)
	_make_cue(&"power", 520.0, 1570.0, 0.25)
	_make_cue(&"green", 410.0, 820.0, 0.14)
	_make_cue(&"warning", 460.0, 580.0, 0.15)
	_make_cue(&"shot", 190.0, 72.0, 0.13)
	_make_cue(&"player_shot", 880.0, 240.0, 0.18)
	_make_cue(&"bounce", 930.0, 660.0, 0.14)
	_make_cue(&"portal", 420.0, 1280.0, 0.24)
	_make_cue(&"disable", 280.0, 90.0, 0.31)
	_make_cue(&"shield", 370.0, 620.0, 0.12)
	_make_cue(&"block", 1060.0, 440.0, 0.19)
	_make_cue(&"shot_hit", 210.0, 59.0, 0.26)
	_make_cue(&"lava", 150.0, 62.0, 0.34)
	_make_cue(&"erupt", 320.0, 74.0, 0.42)
	_make_cue(&"warn_erupt", 700.0, 940.0, 0.16)
	_make_cue(&"wall_warning", 320.0, 580.0, 0.21)
	_make_cue(&"wall_hit", 210.0, 110.0, 0.09)
	_make_cue(&"reward_drop", 440.0, 1540.0, 0.34)
	_make_cue(&"reward_gold", 780.0, 1760.0, 0.24)
	_make_cue(&"unlock", 660.0, 1320.0, 0.5)
	cues[&"tank"] = cues[&"shot_hit"]
	cues[&"ricochet_hit"] = cues[&"shot_hit"]
	_make_cue(&"win", 520.0, 1040.0, 0.36)
	music = AudioStreamPlayer.new()
	add_child(music)
	apply_mix()


func play_cue(cue: StringName, _at: Vector2, slot: int) -> void:
	if slot >= 0 and cue in [&"shot_hit", &"ricochet_hit", &"tank", &"lava", &"erupt", &"block", &"shield", &"reward_drop"]:
		var device: int = get_parent().pads.devices[slot]
		if Input.get_connected_joypads().has(device):
			var impact := cue in [&"shot_hit", &"ricochet_hit", &"tank", &"lava", &"erupt"]
			Input.start_joy_vibration(device, 0.45 if impact else 0.18, 0.65 if impact else 0.28, 0.20 if impact else 0.12)
	if not cues.has(cue):
		return
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = cues[cue]
	voice.play()


func apply_mix() -> void:
	var pads = get_parent().get_node("LocalPads")
	for voice in voices:
		voice.volume_db = linear_to_db(float(pads.effects_volume) / 100.0) if pads.effects_volume > 0 else -80.0
	if music != null:
		music.volume_db = linear_to_db(float(pads.music_volume) / 100.0) if pads.music_volume > 0 else -80.0


func refresh_music(world: String) -> void:
	if music == null or world == current_world:
		return
	current_world = world
	if not themes.has(world):
		themes[world] = _make_theme(world)
	music.stream = themes[world]
	music.play()


# Short, original synth arrangements generated once per world and looped.
func _make_theme(world: String) -> AudioStreamWAV:
	var roots := {"foundry": 48, "frozen": 53, "molten": 43, "quantum": 46}
	var tempos := {"foundry": 112.0, "frozen": 88.0, "molten": 126.0, "quantum": 104.0}
	var patterns := {
		"foundry": [0, 7, 12, 3, 0, 7, 10, 3],
		"frozen": [0, 12, 7, 15, 10, 7, 12, 3],
		"molten": [0, 0, 7, 3, 0, 7, 10, 7],
		"quantum": [0, 12, 6, 7, 3, 15, 10, 7],
	}
	var root: int = roots[world]
	var pattern: Array = patterns[world]
	var beat := 60.0 / float(tempos[world])
	var size := int(RATE * beat * 16.0)
	var data := PackedByteArray()
	data.resize(size * 2)
	for index in size:
		var time := float(index) / RATE
		var quarter := int(time / beat)
		var eighth := int(time / (beat * 0.5))
		var pulse := fposmod(time, beat)
		var note_time := fposmod(time, beat * 0.5)
		var chord: int = [0, 0, -5, -2][quarter / 4]
		var bass_hz := 440.0 * pow(2.0, (root + chord - 69.0) / 12.0)
		var lead_hz := 440.0 * pow(2.0, (root + chord + 12 + pattern[eighth % 8] - 69.0) / 12.0)
		var bass := sin(TAU * bass_hz * pulse) * minf(1.0, pulse * 65.0) * exp(-pulse * 3.8)
		var lead := (sin(TAU * lead_hz * note_time) + 0.2 * sin(TAU * lead_hz * note_time * 2.0)) * minf(1.0, note_time * 90.0) * exp(-note_time * 11.0)
		var kick := sin(TAU * (64.0 * pulse + 10.0 * (1.0 - exp(-pulse * 30.0)))) * exp(-pulse * 18.0)
		var sample := bass * 0.42 + lead * 0.34 + kick * 0.24
		var edge := minf(1.0, minf(time, float(size - index) / RATE) * 100.0)
		data.encode_s16(index * 2, int(sample * edge * 11500.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = size
	stream.data = data
	return stream


func _make_cue(cue: StringName, start_hz: float, end_hz: float, duration: float) -> void:
	var size := int(duration * RATE)
	var data := PackedByteArray()
	data.resize(size * 2)
	var angle := 0.0
	for index in size:
		var progress := float(index) / size
		angle += TAU * lerpf(start_hz, end_hz, progress) / RATE
		var envelope := minf(1.0, progress * 30.0) * pow(1.0 - progress, 2.0)
		var value := (sin(angle) + sin(angle * 2.0) * 0.22) * envelope
		if cue in [&"shot_hit", &"disable", &"erupt", &"lava", &"shot", &"wall_hit"]:
			var noise := fposmod(sin(float(index) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0
			value = (value * 0.7 + noise * envelope * 0.5)
		data.encode_s16(index * 2, int(value * 5700.0))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	cues[cue] = sound
