class_name AudioService
extends Node

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 8

var _voices: Array[AudioStreamPlayer] = []
var _clips: Dictionary = {}
var _voice_index: int = 0
var _music: AudioStreamPlayer
var _engine: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _silent: bool = false
var _pitch_min: float = 0.7
var _pitch_max: float = 2.2


func configure(data: GameData) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_silent = DisplayServer.get_name() == "headless"
	_pitch_min = float(data.audio["engine_pitch_min"])
	_pitch_max = float(data.audio["engine_pitch_max"])
	SettingsService.ensure_buses()
	if _silent:
		return
	for index: int in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % index
		player.bus = &"SFX"
		player.volume_db = -11.0
		add_child(player)
		_voices.append(player)
	_clips[&"ui"] = _tone(0.07, 660.0, 990.0)
	_clips[&"hover"] = _tone(0.035, 920.0, 1120.0)
	_clips[&"error"] = _tone(0.18, 260.0, 130.0)
	_clips[&"confirm"] = _tone(0.16, 440.0, 880.0)
	_clips[&"coin"] = _tone(0.22, 880.0, 1760.0)
	_clips[&"boost"] = _tone(0.42, 110.0, 550.0)
	_clips[&"countdown"] = _tone(0.18, 523.25, 523.25)
	_music = _player("Music", &"Music", -13.0)
	_music.stream = _music_loop()
	_music.play()
	_engine = _player("Engine", &"Engine", -16.0)
	_engine.stream = _engine_loop(false)
	_skid = _player("Skid", &"SFX", -20.0)
	_skid.stream = _engine_loop(true)


func play(cue: StringName) -> void:
	if _silent or _voices.is_empty() or not _clips.has(cue):
		return
	var player: AudioStreamPlayer = _voices[_voice_index]
	_voice_index = (_voice_index + 1) % POOL_SIZE
	player.stop()
	player.volume_db = -26.0 if cue == &"hover" else -11.0
	player.stream = _clips[cue]
	player.play()


func update_engine(rpm_fraction: float, slip: float, active: bool) -> void:
	if _silent or _engine == null:
		return
	if not active:
		_engine.stop()
		_skid.stop()
		return
	_engine.pitch_scale = lerpf(_pitch_min, _pitch_max, clampf(rpm_fraction, 0.0, 1.0))
	if not _engine.playing:
		_engine.play()
	if slip > 0.15:
		_skid.volume_db = linear_to_db(clampf(slip, 0.01, 1.0)) - 17.0
		if not _skid.playing:
			_skid.play()
	else:
		_skid.stop()


func _player(node_name: String, bus: StringName, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus
	player.volume_db = volume
	add_child(player)
	return player


func _stream(bytes: PackedByteArray, loop: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = bytes.size() / 2
	return stream


func _tone(duration: float, start_hz: float, end_hz: float) -> AudioStreamWAV:
	var count: int = int(duration * SAMPLE_RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase: float = 0.0
	for index: int in count:
		var fraction: float = float(index) / count
		phase += TAU * lerpf(start_hz, end_hz, fraction) / SAMPLE_RATE
		var envelope: float = minf(fraction * 35.0, 1.0) * pow(1.0 - fraction, 1.8)
		var sample: float = (sin(phase) + 0.25 * sin(phase * 2.0)) * envelope * 0.6
		bytes.encode_s16(index * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _stream(bytes)


func _engine_loop(noisy: bool) -> AudioStreamWAV:
	var count: int = SAMPLE_RATE
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 86
	for index: int in count:
		var time: float = float(index) / SAMPLE_RATE
		var phase: float = TAU * 48.0 * time
		var sample: float
		if noisy:
			sample = random.randf_range(-0.5, 0.5) * (0.65 + 0.35 * sin(phase * 8.0))
		else:
			sample = sin(phase) * 0.45 + sin(phase * 2.0) * 0.22 + sin(phase * 4.0) * 0.1
			sample += random.randf_range(-0.04, 0.04)
		bytes.encode_s16(index * 2, int(sample * 32767.0))
	return _stream(bytes, true)


func _music_loop() -> AudioStreamWAV:
	var beat_seconds: float = 60.0 / 108.0
	var duration: float = beat_seconds * 8.0
	var count: int = int(duration * SAMPLE_RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var notes := PackedFloat32Array([110.0, 130.8128, 164.8138, 146.8324])
	for index: int in count:
		var time: float = float(index) / SAMPLE_RATE
		var beat: float = time / beat_seconds
		var note: float = notes[int(beat * 2.0) % notes.size()]
		var step_phase: float = fmod(beat * 2.0, 1.0)
		var lead: float = (sin(TAU * note * 2.0 * time) + 0.24 * sin(TAU * note * 4.0 * time))
		lead *= minf(step_phase * 30.0, 1.0) * exp(-step_phase * 4.0) * 0.12
		var bass: float = sin(TAU * 55.0 * time) * 0.12 * exp(-fmod(beat, 1.0) * 4.0)
		var kick_phase: float = fmod(time, beat_seconds)
		var kick: float = sin(TAU * (55.0 * kick_phase + 2.6 * (1.0 - exp(-kick_phase * 28.0))))
		kick *= exp(-kick_phase * 18.0) * 0.25
		var edge_fade: float = minf(1.0, minf(time, duration - time) * 80.0)
		var sample: float = clampf((lead + bass + kick) * edge_fade, -1.0, 1.0)
		bytes.encode_s16(index * 2, int(sample * 32767.0))
	return _stream(bytes, true)
