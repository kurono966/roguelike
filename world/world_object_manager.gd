extends Node2D

# Wilderness objects of the current surface area (see world_object_defs.gd).
# Like corpses they are separate from terrain and seen once, then remembered dimly.
# Unlike corpses their state (opened, harvested, regrowing) travels with the
# area's floor cache, so a looted chest stays empty when you come back.
# Enter uses the object under the player, else the nearest one beside them; one
# that is used up only if there is no other.

const Defs = preload("res://world/world_object_defs.gd")
const ObjectNode = preload("res://world/world_object_node.gd")
const StarGate = preload("res://world/star_gate.gd")
# Announced in the log when first seen: rare finds worth walking to.
const NOTABLE = ["chest", "shrine", "stele", "frozen_traveler", "wisp", StarGate.KIND]
const WELL_WAKES = 15 # points of tiredness
const LAMP_AMONG_BONES = 0.25 # of the finds: whoever it was may have been a surveyor
const BONES_LOOT = ["berry", "potion", "ether", "gummy", "warp_grass", "scroll_mapping"]

var main
var objects: Array = []
var rng = RandomNumberGenerator.new()

func setup(owner_main):
	main = owner_main
	name = "WorldObjects"
	z_index = 3 # same layer as corpses: above terrain, below items and actors
	rng.randomize()

# ------------------------------------------------------------------ lifecycle

# A freshly generated area: entries carry no state yet.
func load_generated(entries: Array):
	clear_all()
	for data in entries:
		var entry: Dictionary = data.duplicate(true)
		entry["discovered"] = entry.get("discovered", false) # perhaps already seen from next door
		_spawn(entry)
	_show_remembered()

func restore(entries: Array):
	clear_all()
	for data in entries:
		if Defs.DEFS.has(str(data.get("kind", ""))):
			_spawn(data.duplicate(true))
	_show_remembered()

func serialize() -> Array:
	var result = []
	for obj in objects:
		result.append(obj.entry.duplicate(true))
	return result

func clear_all():
	for obj in objects:
		if is_instance_valid(obj):
			obj.hide()
			obj.queue_free()
	objects.clear()

func _spawn(entry: Dictionary):
	var obj = ObjectNode.new()
	obj.setup(entry)
	add_child(obj)
	objects.append(obj)
	obj.set_spent(is_spent(obj))

func remove_object(obj):
	objects.erase(obj)
	if is_instance_valid(obj):
		_clear_floorboards(obj.get_grid())
		obj.hide()
		obj.queue_free()

# Where a solid piece of furniture stood one can walk again.
func _clear_floorboards(cell: Vector2i):
	if not main._is_grid_in_bounds(cell) or main._map_data[cell.x][cell.y] != MapDefinitions.CellType.FURNITURE: return
	main._map_data[cell.x][cell.y] = MapDefinitions.CellType.PLANK_FLOOR
	main._update_astar_tile(cell, false)

func object_at(cell: Vector2i):
	for obj in objects:
		if obj.get_grid() == cell:
			return obj
	return null

# ---------------------------------------------------------------------- fire

func burnable_at(cell: Vector2i):
	var obj = object_at(cell)
	return obj if obj and Defs.BURNS.has(obj.get_kind()) else null

func is_burning(obj) -> bool:
	return Defs.BURNS.has(obj.get_kind()) and main._burning_grass.has(obj.get_grid())

# The fire on that tile has gone out by itself, and taken this with it.
func burn_down(cell: Vector2i):
	var obj = burnable_at(cell)
	if obj == null: return
	if main._visible_tiles[cell.x][cell.y]: _log("%sが燃え尽きた。" % obj.get_display_name(), Color.GRAY)
	remove_object(obj)

# ---------------------------------------------------------------- visibility

# Right after an area swap the sight grid still describes the old area, so show
# only what was already discovered; the next FOV pass calls refresh_visibility.
func _show_remembered():
	var out_there = _on_foot()
	for obj in objects:
		obj.visible = out_there and obj.entry.get("discovered", false)
		obj.set_remembered(true)

# They stand on the surface and, a few of them, underground (VillageWorks.lay_finds).
func _on_foot() -> bool:
	return not main._is_on_world_map

func refresh_visibility():
	var out_there = _on_foot()
	for obj in objects:
		var cell = obj.get_grid()
		var seen = out_there and main._is_grid_in_bounds(cell) and main._visible_tiles[cell.x][cell.y] == true
		if seen: discover(obj)
		obj.visible = out_there and obj.entry.get("discovered", false)
		obj.set_remembered(not seen)
		obj.set_spent(is_spent(obj))

# True the first time it is seen.
func discover(obj) -> bool:
	if obj.entry.get("discovered", false): return false
	obj.entry["discovered"] = true
	if obj.get_kind() in NOTABLE and not is_spent(obj):
		_log("%sを見つけた。（Enterで%s）" % [obj.get_display_name(), Defs.DEFS[obj.get_kind()].verb], Color(0.85, 0.78, 0.55))
		if main.travel: main.travel.come_upon(obj.get_display_name())
	return true

func is_spent(obj) -> bool:
	var def: Dictionary = Defs.DEFS.get(obj.get_kind(), {})
	match def.get("mode", ""):
		"once":
			return obj.entry.get("used", false)
		"cooldown":
			return main._turn_count < int(obj.entry.get("ready_turn", 0))
	return false

func describe(obj) -> String:
	var text = _describe_itself(obj)
	if is_burning(obj): return text + "\n燃えている。このままだと燃え尽きる。"
	return text + "\n炎で燃える。" if Defs.BURNS.has(obj.get_kind()) else text

func _describe_itself(obj) -> String:
	var def: Dictionary = Defs.DEFS[obj.get_kind()]
	if def.mode == "decor":
		return "%s — %s" % [def.name, def.desc]
	if is_spent(obj):
		return def.get("spent_desc", def.name)
	var whose = main.campaign.slumber.whose(obj) if main.campaign else ""
	return "%s — %s（Enterで%s）%s" % [def.name, def.desc, def.verb, "" if whose == "" else "\n" + whose]

# Usable objects currently in sight, for the IN SIGHT list. Of the furniture only what is
# within reach: a house full of it would crowd out everything else.
func get_visible_usable() -> Array:
	var result = []
	if not _on_foot(): return result
	var here: Vector2i = main.tile_map.local_to_map(main.player.position)
	for obj in objects:
		var cell = obj.get_grid()
		if Defs.is_furniture(obj.get_kind()) and MapDefinitions.steps(cell, here) > 1: continue
		if Defs.is_interactive(obj.get_kind()) and not is_spent(obj) and main._visible_tiles[cell.x][cell.y] == true:
			result.append(obj)
	return result

# --------------------------------------------------------------- interaction

# The object under the player, else the closest one beside them (orthogonal first).
# One that is used up only counts when there is nothing else to use.
func find_interaction_target():
	if not _on_foot() or not is_instance_valid(main.player): return null
	var origin: Vector2i = main.tile_map.local_to_map(main.player.position)
	var spent = null
	for d in [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var obj = object_at(origin + d)
		if obj == null or not Defs.is_interactive(obj.get_kind()): continue
		if not is_spent(obj): return obj
		if spent == null: spent = obj
	return spent

func _input(event):
	if not event is InputEventKey or not event.pressed or event.is_echo(): return
	if event.keycode not in [KEY_ENTER, KEY_KP_ENTER]: return
	if not _on_foot() or get_tree().paused: return
	if not is_instance_valid(main.player) or main.player.hp <= 0 or main.player.get("is_moving") == true: return
	if main._is_processing_action or main.target_manager.is_active(): return
	if main.campaign and is_instance_valid(main.campaign.modal): return
	var game_ui = get_node_or_null("/root/GameUI")
	if game_ui and (game_ui.is_visible or game_ui.is_skill_visible or game_ui.is_status_visible or game_ui.help_ui.visible or game_ui.dialog_menu.visible or game_ui.is_trade_visible): return
	var origin: Vector2i = main.tile_map.local_to_map(main.player.position)
	if main._is_stairs_cell(main._map_data[origin.x][origin.y]): return # stairs keep Enter
	var target = find_interaction_target()
	if target == null: return
	get_viewport().set_input_as_handled()
	await interact(target)

# Returns true when a turn was spent.
func interact(obj) -> bool:
	if not is_instance_valid(obj) or not objects.has(obj): return false
	var kind = obj.get_kind()
	var def: Dictionary = Defs.DEFS[kind]
	if def.mode == "decor": return false
	if is_burning(obj):
		_log("%sは燃えていて、手が出せない。" % def.name, Color.ORANGE)
		return false
	if is_spent(obj):
		var text: String = def.get("spent_desc", "もう何も起きない。")
		if def.mode == "cooldown":
			text += "（あと約%dターン）" % (int(obj.entry.ready_turn) - main._turn_count)
		_log(text, Color.GRAY)
		return false
	if kind == StarGate.KIND:
		await StarGate.enter(main)
		return false
	if kind == "signpost":
		_read_signpost()
		return false
	if kind == "bookshelf":
		_log("本棚：%s" % Defs.BOOKS[absi(hash([obj.get_grid(), main._world_player_pos, main.current_floor])) % Defs.BOOKS.size()], Color(0.85, 0.78, 0.55))
		return false
	if def.has("sleep"): return await main.campaign.slumber.lie_down_on(obj)
	if kind == "stele" and obj.entry.get("revealed", false):
		_log("石碑：%s" % Defs.STELE_LORE[int(obj.entry.variant) % Defs.STELE_LORE.size()], Color(0.7, 0.85, 1.0))
		return false
	var epoch = main._floor_epoch
	main._is_processing_action = true
	main._cancel_active_auto_movement()
	_apply(obj)
	if main.campaign: main.campaign.requests.on_gathered(kind)
	if main.campaign: main.campaign.works.tell()
	match def.mode:
		"once":
			obj.entry["used"] = true
		"cooldown":
			obj.entry["ready_turn"] = main._turn_count + int(def.cooldown)
		"consume":
			remove_object(obj)
	if is_instance_valid(obj) and objects.has(obj):
		obj.set_spent(is_spent(obj))
	await main._end_player_turn(epoch, "use_" + kind)
	main._is_processing_action = false
	return true

func _apply(obj):
	var player = main.player
	var depth = _loot_depth()
	match obj.get_kind():
		"herb":
			_heal(maxi(5, int(player.max_hp * 0.25)))
			_cure(["poison"])
			_log("薬草を摘んで噛んだ。苦いが、体が楽になる。", Color(0.6, 0.9, 0.55))
		"berry_bush":
			var count = rng.randi_range(1, 2)
			_log("木の実を%d個摘んだ。" % count, Color(0.6, 0.9, 0.55))
			for i in count: _give(ItemDatabase.get_item_by_id("berry"))
		"mushroom":
			var roll = rng.randf()
			if roll < 0.55:
				_feed(15)
				_log("キノコを焼いて食べた。香ばしい。（満腹度+15）", Color(0.85, 0.75, 0.5))
			elif roll < 0.8:
				_heal(8)
				_restore_mp(3)
				_log("滋養のあるキノコだった。力が湧く。", Color(0.6, 0.9, 0.55))
			else:
				player.apply_effect("poison", {"duration": 6, "damage": 1})
				_log("毒キノコだった！", Color(0.85, 0.45, 0.85))
		"beehive":
			_heal(8)
			_feed(20)
			_log("甘い蜂蜜をなめた。（満腹度+20）", Color(1.0, 0.85, 0.4))
			if rng.randf() < 0.4:
				_log("蜂に刺された！", Color(1.0, 0.5, 0.3))
				player.take_damage(2, null, ["poison"])
		"chest":
			if rng.randf() < 0.15:
				_log("罠だ！ 毒の霧が噴き出した。", Color(0.85, 0.45, 0.85))
				player.apply_effect("poison", {"duration": 5, "damage": 1})
			var gold = rng.randi_range(4, 12) * depth
			player.gold += gold
			_log("宝箱を開けた。金貨%d枚が入っていた。" % gold, Color.GOLD)
			_give(ItemDatabase.get_random_item(depth))
		"bones":
			var roll = rng.randf()
			var purse = 0.65 if main.current_floor > 0 else 0.4 # nobody comes by down there to take it
			if roll < purse:
				var gold = rng.randi_range(2, 8) * depth
				player.gold += gold
				_log("亡骸の財布に金貨%d枚が残っていた。" % gold, Color.GOLD)
			elif roll < purse + (0.2 if main.current_floor > 0 else 0.3):
				_log("亡骸の荷物から使えそうな物を見つけた。", Color(0.8, 0.8, 0.7))
				_give(ItemDatabase.get_used_lamp() if rng.randf() < LAMP_AMONG_BONES else ItemDatabase.get_item_by_id(BONES_LOOT[rng.randi_range(0, BONES_LOOT.size() - 1)]))
			else:
				_log("めぼしい物はなかった。旅人の冥福を祈った。", Color.GRAY)
		"frozen_traveler":
			_log("氷を砕くと、冒険者の装備が転がり出た。", Color(0.7, 0.9, 1.0))
			_give(_random_gear(depth + 1))
		"campfire":
			_heal(maxi(4, int(player.max_hp * 0.4)))
			_restore_mp(maxi(2, int(player.max_mp * 0.4)))
			_log("焚き火にあたって体を休めた。", Color(1.0, 0.7, 0.4))
		"shrine":
			_heal(player.max_hp)
			_cure(["poison", "burn", "paralysis"])
			_log("祠に手を合わせた。温かい光に包まれ、傷が癒えた。", Color(1.0, 0.9, 0.6))
		"well":
			_restore_mp(maxi(3, int(player.max_mp * 0.5)))
			_cure(["poison"])
			main.player.Drowsiness.ease_off(main.player, WELL_WAKES)
			_log("冷たい井戸水を飲んだ。頭が冴える。（眠気-%d）" % WELL_WAKES, Color(0.6, 0.8, 1.0))
		"ore":
			var gold = rng.randi_range(8, 20) * depth
			player.gold += gold
			_log("鉱石を砕いて金の粒を集めた。（%dゴールド）" % gold, Color.GOLD)
		"stele":
			_log("石碑：%s" % Defs.STELE_LORE[int(obj.entry.variant) % Defs.STELE_LORE.size()], Color(0.7, 0.85, 1.0))
			_log("刻まれた地図から、この一帯の地形が頭に入った。", Color(0.7, 0.85, 1.0))
			obj.entry["revealed"] = true
			main.reveal_map()
		"wisp":
			var roll = rng.randf()
			if roll < 0.4:
				player.mp = player.max_mp
				_update_mp()
				_log("鬼火が体に溶け込み、魔力が満ちた。", Color(0.6, 0.85, 1.0))
			elif roll < 0.7:
				_log("鬼火に触れた途端、景色がゆがんだ！", Color(0.7, 0.6, 1.0))
				player._teleport_randomly()
			else:
				_log("冷たい炎に焼かれた！", Color(0.7, 0.6, 1.0))
				player.take_damage(4, null, ["magic"])

func _read_signpost():
	var here: Vector2i = main._world_player_pos
	var lines = []
	var village = _nearest_world_cell(MapDefinitions.WorldCell.VILLAGE, here)
	if village.x >= 0:
		var label = "見上げの里" if village == main._starting_village_pos else "村"
		lines.append("%s %s" % [_direction_text(here, village), label])
	var dungeon = _nearest_world_cell(MapDefinitions.WorldCell.DUNGEON, here)
	if dungeon.x >= 0:
		lines.append("%s %s" % [_direction_text(here, dungeon), MapDefinitions.dungeon_name(main.dungeon_at(dungeon))])
	if lines.is_empty():
		_log("道標の文字はかすれて読めない。", Color.GRAY)
	else:
		_log("道標：「%s」" % "／".join(lines), Color(0.85, 0.78, 0.55))

func _nearest_world_cell(cell_type: int, from: Vector2i) -> Vector2i:
	var best = Vector2i(-1, -1)
	var best_distance = INF
	for x in main._world_map_data.size():
		for y in main._world_map_data[x].size():
			if main._world_map_data[x][y] != cell_type or Vector2i(x, y) == from: continue
			var distance = Vector2(from).distance_squared_to(Vector2(x, y))
			if distance < best_distance:
				best_distance = distance
				best = Vector2i(x, y)
	return best

static func _direction_text(from: Vector2i, to: Vector2i) -> String:
	var delta = Vector2(to - from)
	var names = ["東", "南東", "南", "南西", "西", "北西", "北", "北東"] # y grows southward
	var index = int(round(delta.angle() / (PI / 4.0))) % 8
	if index < 0: index += 8
	var distance = maxi(absi(to.x - from.x), absi(to.y - from.y))
	return "%sへ%d区画" % [names[index], distance]

# Farther from the starting village, richer finds.
func _loot_depth() -> int:
	if main.current_floor > 0: return clampi(1 + main.current_floor / 2, 1, 5)
	var distance = Vector2(main._world_player_pos).distance_to(Vector2(main._starting_village_pos))
	return clampi(1 + int(distance / 6.0), 1, 4)

func _random_gear(depth: int) -> BaseItem:
	var item = null
	for attempt in 40: # about half of all items are gear
		item = ItemDatabase.get_random_item(depth)
		if item and item.is_equippable(): break
	return item

# ------------------------------------------------------------------ effects

func _give(item):
	if item == null: return
	if not main.player.pickup_item(item):
		main.spawn_world_item(item, main.player.position)

func _heal(amount: int):
	main.player.heal(amount, true)

func _restore_mp(amount: int):
	main.player.mp = mini(main.player.mp + amount, main.player.max_mp)
	_update_mp()

func _update_mp():
	var ui = get_node_or_null("/root/PlayerUi")
	if ui: ui.update_mp(main.player.mp, main.player.max_mp)

func _feed(amount: int):
	main.player.hunger = mini(main.player.hunger + amount, main.player.max_hunger)
	var ui = get_node_or_null("/root/PlayerUi")
	if ui: ui.update_hunger(main.player.hunger, main.player.max_hunger)

func _cure(effects: Array):
	for effect_id in effects:
		if main.player.has_status_effect(effect_id):
			main.player.remove_status_effect(effect_id)

func _log(text: String, color: Color = Color.WHITE):
	var log_ui = get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
