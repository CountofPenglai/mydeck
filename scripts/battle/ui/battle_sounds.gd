extends Node
class_name BattleSounds

## 同一帧只弹一个和弦。轻重击共用冷却，连续命中不堆叠尾音。
const HEAVY_DAMAGE := BattleStrikeFeedback.DAMAGE_THRESHOLDS[2]
const PRIORITY := {&"heavy_hit": 5, &"hit": 4, &"heal": 3, &"armor": 2, &"draw_chord": 1}
const GAP_MS := 280
const REPEAT_MS := 380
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
			sound = &"heavy_hit" if event.amount >= HEAVY_DAMAGE else &"hit"
		BattleEffectEvent.Kind.HEAL:
			sound = &"heal"
		BattleEffectEvent.Kind.DRAW:
			sound = &"draw_chord"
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
	var family := &"hit" if sound == &"heavy_hit" else sound
	if sound == &"" or now < _next or now < _repeat.get(family, 0):
		return &""
	_next = now + GAP_MS
	_repeat[family] = now + REPEAT_MS
	return sound
