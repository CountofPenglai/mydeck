extends RefCounted
class_name RunRandomStreams

## 整局持有的用途序列；业务层负责生成时点，模块只负责派生、精确持久化和恢复。
const VERSION := 1
const IDS := [&"map_events", &"enemies", &"card_rewards", &"equipment_rewards", &"shop"]
var run_seed: int
var _streams: Dictionary = {}

static func create(seed_value: int) -> RunRandomStreams:
	var result := RunRandomStreams.new()
	result.run_seed = seed_value
	for id in IDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = derive_seed(seed_value, id)
		result._streams[id] = rng
	return result

static func derive_seed(seed_value: int, id: StringName) -> int:
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(("mydeck-rng-v%d:%d:%s" % [VERSION, seed_value, id]).to_utf8_buffer())
	var digest := hash_context.finish()
	var value := int(digest[0] & 127)
	for i in range(1, 8):
		value = (value << 8) | int(digest[i])
	return value

func has_stream(id: StringName) -> bool:
	return _streams.has(id)

func get_stream(id: StringName) -> RandomNumberGenerator:
	if not has_stream(id):
		push_error("RunRandomStreams: unavailable stream '%s' (battle is deferred)" % id)
		return null
	return _streams[id]

func to_dict() -> Dictionary:
	var values := {}
	for id in IDS:
		var rng: RandomNumberGenerator = _streams[id]
		values[str(id)] = {"seed": str(rng.seed), "state": str(rng.state)}
	return {"version": VERSION, "run_seed": str(run_seed), "streams": values}

static func is_int_string(value: Variant) -> bool:
	return value is String and value.is_valid_int() and str(int(value)) == value

static func validate(data: Dictionary) -> bool:
	if data.get("version") != VERSION or not is_int_string(data.get("run_seed")):
		return false
	var values: Variant = data.get("streams")
	if not values is Dictionary or values.size() != IDS.size():
		return false
	for id in IDS:
		var entry: Variant = values.get(str(id))
		if not entry is Dictionary or not is_int_string(entry.get("seed")) or not is_int_string(entry.get("state")):
			return false
		if int(entry.seed) != derive_seed(int(data.run_seed), id):
			return false
	return true

static func from_dict(data: Dictionary) -> RunRandomStreams:
	if not validate(data):
		return null
	var result := RunRandomStreams.new()
	result.run_seed = int(data.run_seed)
	for id in IDS:
		var rng := RandomNumberGenerator.new()
		var entry: Dictionary = data.streams[str(id)]
		# seed 会重置 state，因此恢复时次序不可互换。
		rng.seed = int(entry.seed)
		rng.state = int(entry.state)
		result._streams[id] = rng
	return result
