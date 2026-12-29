extends RefCounted

# What a save has to remember besides the player and the floor they stand on:
# every floor already visited, the land glimpsed over a border but not entered
# yet, the companions walking along on the world map,
# the names of the villages and the turn counter that waits are measured by.
# Without it a restart would make every other floor anew.

const ITEM := "@item"
# The parts of a remembered floor that may hold things (BaseItem).
const WITH_THINGS := ["items", "enemies", "npcs", "world_objects", "terrain_features"]
const MODE := FileAccess.COMPRESSION_ZSTD

static func pack(main, saver) -> Dictionary:
	var here = "" if main._is_on_world_map else main._floor_key(main.current_floor, main._current_branch)
	var floors := {}
	for key in main._floor_caches:
		if key == here: continue # saved by itself, as it is now
		var cache: Dictionary = main._floor_caches[key]
		# A remembered floor does not change until it is walked again, so it is packed once.
		if not cache.has("packed"): cache["packed"] = _squeeze(_floor(cache, saver))
		floors[key] = cache.packed
	# Land nobody has looked at yet may as well be made anew.
	var glimpsed := {}
	for key in main._overworld_preview_maps:
		var land: Dictionary = main._overworld_preview_maps[key]
		if key == here or main._floor_caches.has(key) or land.get("explored_cells", {}).is_empty(): continue
		if not land.has("packed"): land["packed"] = _squeeze(_plain(land, saver))
		glimpsed[key] = land.packed
	return {
		"floors": floors,
		"glimpsed": glimpsed,
		"allies": _plain(main._saved_allies, saver) if main._is_on_world_map else [],
		"rooms": main._rooms.duplicate(),
		"names": main._area_names.duplicate(),
		"turn_count": main._turn_count,
		"goal": main.travel.goal,
	}

static func unpack(main, data: Dictionary, elapsed: int):
	main._floor_caches.clear()
	main._overworld_preview_maps.clear() # they were another journey's
	main._saved_allies.clear()
	for key in data.get("floors", {}):
		var cache = _loosen(data.floors[key])
		if not cache is Dictionary or not cache.has("map_data"): continue
		for part in WITH_THINGS: cache[part] = _whole(cache.get(part, []), main)
		cache["packed"] = data.floors[key]
		main._floor_caches[str(key)] = cache
	for key in data.get("glimpsed", {}):
		var land = _loosen(data.glimpsed[key])
		if not land is Dictionary or not land.has("map_data") or main._floor_caches.has(str(key)): continue
		land = _whole(land, main)
		land["packed"] = data.glimpsed[key]
		main._overworld_preview_maps[str(key)] = land
	main._saved_allies = _whole(data.get("allies", []), main)
	if data.has("rooms"): main._rooms = data.rooms.duplicate()
	for cell in data.get("names", {}): main._area_names[cell] = str(data.names[cell])
	# Older saves did not keep the counter; the turns of the journey are never below it.
	main._turn_count = int(data.get("turn_count", elapsed))
	main.travel.walking = false
	main.travel.goal = data.get("goal")

static func _floor(cache: Dictionary, saver) -> Dictionary:
	var out := {}
	for key in cache:
		out[key] = _plain(cache[key], saver) if key in WITH_THINGS else cache[key]
	return out

static func _squeeze(value) -> Dictionary:
	var bytes = var_to_bytes(value)
	return {"size": bytes.size(), "data": bytes.compress(MODE)}

static func _loosen(packed):
	if not packed is Dictionary or not packed.get("data") is PackedByteArray or int(packed.get("size", 0)) <= 0: return null
	var bytes = packed.data.decompress(int(packed.size), MODE)
	return null if bytes.is_empty() else bytes_to_var(bytes)

static func _plain(value, saver):
	if value is BaseItem: return {ITEM: saver._serialize_item(value)}
	if value is Dictionary:
		var out := {}
		for key in value: out[key] = _plain(value[key], saver)
		return out
	if value is Array:
		var out := []
		for entry in value: out.append(_plain(entry, saver))
		return out
	return null if value is Object or value is Callable else value

static func _whole(value, main):
	if value is Dictionary:
		if value.has(ITEM): return main._deserialize_item(value[ITEM])
		var out := {}
		for key in value: out[key] = _whole(value[key], main)
		return out
	if value is Array:
		var out := []
		for entry in value:
			var made = _whole(entry, main)
			if made != null or entry == null: out.append(made)
		return out
	return value
