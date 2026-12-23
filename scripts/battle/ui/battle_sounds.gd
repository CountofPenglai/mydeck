extends Node
class_name BattleSounds

## Merge a burst of resolved facts into one short accent. Never queue sounds
## behind an animation, or derive a draw from a card slot entering the HUD.
const PRIORITY := {&"hit": 4, &"heal": 3, &"armor": 2, &"deal": 1}
const GAP_MS := 150
const REPEAT_MS := 310
var _pending: StringName
var _next := 0
var _repeat: Dictionary[StringName, int] = {}


func _ready() -> void:
	set_process(false)


func receive(event: BattleEffectEvent) -> void:
	if event.amount <= 0 or not FolioMotion.effects:
		return
	var sound: StringName
	match event.kind:
		BattleEffectEvent.Kind.HIT:
			sound = &"hit"
		BattleEffectEvent.Kind.HEAL:
			sound = &"heal"
		BattleEffectEvent.Kind.DRAW:
			sound = &"deal"
		BattleEffectEvent.Kind.SHIELD:
			if event.shield_status != &"armor":
				return
			sound = &"armor"
		_:
			return
	if PRIORITY[sound] > PRIORITY.get(_pending, 0):
		_pending = sound
		set_process(true)


func _process(_delta: float) -> void:
	var sound := take_cue(Time.get_ticks_msec())
	if sound != &"":
		FolioMotion.cue(sound)


func take_cue(now: int) -> StringName:
	set_process(false)
	var sound := _pending
	_pending = &""
	if sound == &"" or now < _next or now < _repeat.get(sound, 0):
		return &""
	_next = now + GAP_MS
	_repeat[sound] = now + REPEAT_MS
	return sound
