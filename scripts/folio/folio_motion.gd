extends Node

## Only controls presentation. Game timing and simulation never consult this node.
signal preferences_changed

const CONFIG_PATH := "user://folio.cfg"
const TRACK := "res://assets/audio/folio/wayfarers.wav"
const CUES := {
	&"armor": "res://assets/audio/folio/armor.wav",
	&"hit": "res://assets/audio/folio/hit.wav",
	&"heavy_hit": "res://assets/audio/folio/heavy_hit.wav",
	&"draw_chord": "res://assets/audio/folio/draw_chord.wav",
	&"heal": "res://assets/audio/folio/heal.wav",
	&"lift": "res://assets/audio/folio/lift.wav",
	&"deal": "res://assets/audio/folio/deal.wav",
	&"click": "res://assets/audio/folio/click.wav",
	&"coin": "res://assets/audio/folio/coin.wav",
}
var speed := 0
var music := true
var effects := true
var _title_active := false
var _players: Array[AudioStreamPlayer] = []
var _sounds: Dictionary[StringName, AudioStream] = {}
var _last: Dictionary = {}
var _song := AudioStreamPlayer.new()
var _diagnostic := OS.get_cmdline_user_args().has("--main-menu-diagnostics")


func _ready() -> void:
	var prefs := ConfigFile.new()
	if not _diagnostic and prefs.load(CONFIG_PATH) == OK:
		var saved: Variant = prefs.get_value("interface", "speed", 0)
		speed = clampi(saved, 0, 2) if saved is int else 0
		music = prefs.get_value("interface", "music", true) == true
		effects = prefs.get_value("interface", "effects", true) == true
	_song.stream = load(TRACK)
	_song.volume_db = -11.0
	add_child(_song)
	_song.finished.connect(_sync_music)
	for event in CUES:
		_sounds[event] = load(CUES[event])
	for i in 5:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


func duration(seconds: float) -> float:
	return seconds * [1.0, 0.6, 0.0][speed]


func set_title(active: bool) -> void:
	_title_active = active
	_sync_music()


func _sync_music() -> void:
	if _title_active and music and not _diagnostic:
		if not _song.playing:
			_song.play()
	else:
		_song.stop()


func save_preferences(pace: int, play_music: bool, play_effects: bool) -> Error:
	speed = clampi(pace, 0, 2)
	music = play_music
	effects = play_effects
	_sync_music()
	preferences_changed.emit()
	if _diagnostic:
		return OK
	var prefs := ConfigFile.new()
	prefs.set_value("interface", "speed", speed)
	prefs.set_value("interface", "music", music)
	prefs.set_value("interface", "effects", effects)
	return prefs.save(CONFIG_PATH)


func cue(event: StringName) -> void:
	if not effects or _diagnostic or not _sounds.has(event):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(event, -200)) < (90 if event == &"lift" else 50):
		return
	_last[event] = now
	for player in _players:
		if not player.playing:
			player.stream = _sounds[event]
			player.volume_db = -14.0 if event == &"lift" else -7.0
			player.play()
			return


func reveal(control: Control, seconds := 0.18) -> void:
	if speed == 2:
		return
	control.modulate.a = 0.0
	control.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(
		control, "modulate:a", 1.0, duration(seconds)
	)
