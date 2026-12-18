extends Node
## Procedural SFX: loads generated WAVs, plays them from a small pool with
## random pitch variation so repeats don't sound mechanical.

const POOL_SIZE := 8

var _streams: Dictionary = {}
var _players: Array = []
var _next := 0


func _ready() -> void:
	var names := [
		"slash", "hit", "crit", "cast", "fire", "ice", "zap", "boom",
		"death", "hurt", "levelup", "click", "flask", "bow", "tick",
		"portal", "whiff", "clang",
	]
	for n in names:
		var path := "res://assets/audio/%s.wav" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)


func play(name: String, vol_db := -6.0, pitch_jitter := 0.08) -> void:
	if not _streams.has(name):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = _streams[name]
	p.volume_db = vol_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func play_at(name: String, world_pos: Vector2, listener: Vector2, vol_db := -6.0) -> void:
	# Simple stereo-ish attenuation by distance (2D listener approximation).
	var dist := world_pos.distance_to(listener)
	var atten := clampf(-dist / 40.0, -18.0, 0.0)
	play(name, vol_db + atten)
