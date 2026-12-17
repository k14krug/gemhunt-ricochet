extends Node

const RATE := 22050

var cues: Dictionary[StringName, AudioStreamWAV] = {}
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for index in 4:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	_make_cue(&"gold", 740.0, 1040.0, 0.09)
	_make_cue(&"team", 660.0, 1320.0, 0.21)
	_make_cue(&"power", 520.0, 1570.0, 0.25)
	_make_cue(&"green", 410.0, 820.0, 0.14)
	_make_cue(&"warning", 460.0, 580.0, 0.15)
	_make_cue(&"shot", 190.0, 72.0, 0.13)
	_make_cue(&"bounce", 930.0, 660.0, 0.14)
	_make_cue(&"portal", 420.0, 1280.0, 0.24)
	_make_cue(&"disable", 280.0, 90.0, 0.31)
	_make_cue(&"shield", 370.0, 620.0, 0.12)
	_make_cue(&"block", 1060.0, 440.0, 0.19)
	_make_cue(&"shot_hit", 210.0, 59.0, 0.26)
	_make_cue(&"lava", 150.0, 62.0, 0.34)
	_make_cue(&"erupt", 320.0, 74.0, 0.42)
	_make_cue(&"warn_erupt", 700.0, 940.0, 0.16)
	_make_cue(&"unlock", 660.0, 1320.0, 0.5)
	cues[&"tank"] = cues[&"shot_hit"]
	cues[&"ricochet_hit"] = cues[&"shot_hit"]
	_make_cue(&"win", 520.0, 1040.0, 0.36)


func play_cue(cue: StringName, _at: Vector2, _slot: int) -> void:
	if not cues.has(cue):
		return
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = cues[cue]
	voice.play()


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
		data.encode_s16(index * 2, int(value * 5700.0))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	cues[cue] = sound
