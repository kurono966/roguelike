extends Node

const SAVE_PATH: String = "user://save_game.cfg"
# Written by itself on arriving somewhere and on closing the window; the one
# before belongs to an earlier journey and is kept when a new one begins.
# (Variables only so that tests can stay away from the real records.)
var own_path := SAVE_PATH
var auto_path := "user://autosave.cfg"
var old_auto_path := "user://autosave_before.cfg"
const JourneyRecord = preload("res://world/journey_record.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const OldNames = preload("res://world/old_names.gd")

# Only a game begun from the title keeps itself; tests and tools do not.
var autosave_enabled := false
var _told := false # the player has been told once that this happens

func save_exists(target_path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(target_path)

func save_game(player: CharacterBody2D, main: Node2D, target_path: String = SAVE_PATH) -> bool:
	if not player or not main:
		return false
		
	var config = ConfigFile.new()
	var gs = get_node_or_null("/root/GameState")

	# First in the file, so that the title can read it without the rest.
	var summary = _summarize(player, main, gs)
	for key in summary: config.set_value("summary", key, summary[key])
	
	# 1. Serialize Player to "player" section
	_write_player(config, player, gs)
	
	# 2. Serialize World Map & Floor Data to "world" section
	config.set_value("world", "current_floor", main.current_floor if "current_floor" in main else 1)
	config.set_value("world", "current_branch", main._current_branch if "_current_branch" in main else 0)
	config.set_value("world", "is_on_world_map", main._is_on_world_map if "_is_on_world_map" in main else false)
	config.set_value("world", "campaign", main.campaign.serialize() if main.campaign else {})
	config.set_value("world", "run_id", main.run_id)
	config.set_value("world", "land_seed", main.land_seed)
	config.set_value("world", "journey", JourneyRecord.pack(main, self))
	config.set_value("world", "world_map_data", main._world_map_data if "_world_map_data" in main else [])
	config.set_value("world", "world_player_pos_x", main._world_player_pos.x if "_world_player_pos" in main else 0)
	config.set_value("world", "world_player_pos_y", main._world_player_pos.y if "_world_player_pos" in main else 0)
	config.set_value("world", "starting_village_pos_x", main._starting_village_pos.x if "_starting_village_pos" in main else 0)
	config.set_value("world", "starting_village_pos_y", main._starting_village_pos.y if "_starting_village_pos" in main else 0)
	config.set_value("world", "dungeon_sites", DungeonSites.serialize(main._dungeon_sites) if "_dungeon_sites" in main else [])
	config.set_value("world", "map_data", main.lasting_map() if main.has_method("lasting_map") else [])
	config.set_value("world", "height_data", main._height_data)
	config.set_value("world", "corpses", main.corpse_manager.serialize() if main.corpse_manager else [])
	config.set_value("world", "world_objects", main.world_objects.serialize() if main.world_objects else [])
	var liquid_entries: Array = []
	for pos in main._liquid_state:
		var entry = main._liquid_state[pos].duplicate(true)
		entry["x"] = pos.x
		entry["y"] = pos.y
		liquid_entries.append(entry)
	config.set_value("world", "liquid_state", liquid_entries)
	config.set_value("world", "explored_tiles", main._explored_tiles if "_explored_tiles" in main else []) # 2D Array directly supported by ConfigFile
	
	var enemies_array: Array = []
	var npcs_array: Array = []
	
	var all_chars: Array = []
	var visited: Dictionary = {}
	var char_groups = ["enemies", "npcs", "allies"]
	for g in char_groups:
		for char_node in main.get_tree().get_nodes_in_group(g):
			if is_instance_valid(char_node) and not char_node.is_queued_for_deletion():
				if not visited.has(char_node):
					visited[char_node] = true
					all_chars.append(char_node)
					
	for char_node in all_chars:
		var is_ally = char_node.is_in_group("allies")
		var is_npc = char_node.is_npc if "is_npc" in char_node else false
		
		var char_data = _serialize_enemy(char_node)
		if is_npc and not is_ally:
			npcs_array.append(char_data)
		else:
			char_data["is_ally"] = is_ally
			enemies_array.append(char_data)
	
	config.set_value("world", "enemies", enemies_array)
	config.set_value("world", "npcs", npcs_array)
	
	var items_array: Array = []
	for item_node in main.get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item_node) and not item_node.is_queued_for_deletion():
			var item_data_prop = item_node.item_data if "item_data" in item_node else null
			if item_data_prop:
				items_array.append({
					"position_x": item_node.position.x,
					"position_y": item_node.position.y,
					"item": _serialize_item(item_data_prop)
				})
	config.set_value("world", "items", items_array)
	config.set_value("world", "fallen_items", FallenItems.serialize(main, self))
	config.set_value("world", "fallen_corpses", main.corpse_manager.fallen if main.corpse_manager else {})
	
	var torches_array: Array = []
	for torch in main.get_tree().get_nodes_in_group("torches"):
		if is_instance_valid(torch) and not torch.is_queued_for_deletion():
			torches_array.append({
				"x": torch.position.x,
				"y": torch.position.y
			})
	config.set_value("world", "torches", torches_array)
	
	config.set_value("world", "floor_state", main._pack_floor_state())
	
	var burning_grass_array: Array = []
	if "_burning_grass" in main:
		for pos in main._burning_grass:
			var entry = main._burning_grass[pos].duplicate()
			entry["x"] = pos.x
			entry["y"] = pos.y
			burning_grass_array.append(entry)
	config.set_value("world", "burning_grass", burning_grass_array)
	
	var frozen_tiles_array: Array = []
	if "_frozen_tiles" in main:
		for pos in main._frozen_tiles:
			var entry = main._frozen_tiles[pos].duplicate()
			entry["x"] = pos.x
			entry["y"] = pos.y
			frozen_tiles_array.append(entry)
	config.set_value("world", "frozen_tiles", frozen_tiles_array)
	
	var steam_tiles_array: Array = []
	if "_steam_tiles" in main:
		for pos in main._steam_tiles:
			var entry = main._steam_tiles[pos].duplicate()
			entry["x"] = pos.x
			entry["y"] = pos.y
			steam_tiles_array.append(entry)
	config.set_value("world", "steam_tiles", steam_tiles_array)
	
	# Written beside the old record and then put in its place, so that being cut
	# off halfway never costs the record that was already there.
	var fresh_path = target_path + ".new"
	if config.save(fresh_path) == OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(fresh_path), ProjectSettings.globalize_path(target_path)) == OK:
		return true
	return config.save(target_path) == OK

# The hero alone, as a record keeps them: what goes along on the next journey.
func player_data(player) -> Dictionary:
	var config = ConfigFile.new()
	_write_player(config, player, get_node_or_null("/root/GameState"))
	var out := {}
	for key in config.get_section_keys("player"): out[key] = config.get_value("player", key)
	return out

func _write_player(config: ConfigFile, player, gs):
	config.set_value("player", "player_class", gs.player_class if gs and "player_class" in gs else 0)
	config.set_value("player", "player_name", gs.player_name if gs else "旅人")
	if gs: config.set_value("player", "custom_growth_rates", gs.custom_growth_rates.duplicate())
	if "_growth_accumulators" in player: config.set_value("player", "growth_accumulators", player._growth_accumulators.duplicate())
	config.set_value("player", "strength", player.strength if "strength" in player else 10)
	config.set_value("player", "dexterity", player.dexterity if "dexterity" in player else 10)
	config.set_value("player", "intelligence", player.intelligence if "intelligence" in player else 10)
	config.set_value("player", "level", player.level if "level" in player else 1)
	config.set_value("player", "pending_growth_choices", player.pending_growth_choices)
	config.set_value("player", "pending_connector_choices", player.pending_connector_choices)
	config.set_value("player", "connector_affinity", player.connector_affinity.duplicate())
	config.set_value("player", "exp", player.exp if "exp" in player else 0)
	config.set_value("player", "last_action_id", player.last_action_id)
	config.set_value("player", "exp_to_next_level", player.exp_to_next_level if "exp_to_next_level" in player else 10)
	config.set_value("player", "gold", player.gold if "gold" in player else 0)
	config.set_value("player", "hunger", player.hunger if "hunger" in player else 100)
	config.set_value("player", "max_hunger", player.max_hunger if "max_hunger" in player else 100)
	config.set_value("player", "drowsiness", player.drowsiness if "drowsiness" in player else 0)
	config.set_value("player", "nodding", player.nodding if "nodding" in player else 20)
	config.set_value("player", "position_x", player.position.x)
	config.set_value("player", "position_y", player.position.y)
	config.set_value("player", "level_hp_bonus", player.level_hp_bonus if "level_hp_bonus" in player else 0)
	config.set_value("player", "level_mp_bonus", player.level_mp_bonus if "level_mp_bonus" in player else 0)
	config.set_value("player", "initial_hp_bonus", player.initial_hp_bonus if "initial_hp_bonus" in player else 0)
	config.set_value("player", "initial_mp_bonus", player.initial_mp_bonus if "initial_mp_bonus" in player else 0)
	config.set_value("player", "base_can_swim", player._base_can_swim if "_base_can_swim" in player else false)
	config.set_value("player", "turn_counter", player.turn_counter if "turn_counter" in player else 0)
	config.set_value("player", "notoriety", player.notoriety if "notoriety" in player else 0)
	config.set_value("player", "discovered_reactions", Array(player.discovered_reactions) if "discovered_reactions" in player else [])
	config.set_value("player", "link_state", player.link_state.duplicate(true) if "link_state" in player else {})
	config.set_value("player", "turns_since_damage", player.turns_since_damage if "turns_since_damage" in player else 0)
	config.set_value("player", "status_effects", _make_safe(player.status_effects) if "status_effects" in player else {})
	config.set_value("player", "skill_cooldowns", _make_safe(player.skill_cooldowns) if "skill_cooldowns" in player else {})
	config.set_value("player", "ranged_weapon_cooldown", player.ranged_weapon_cooldown if "ranged_weapon_cooldown" in player else 0)
	config.set_value("player", "bonus_action_available", player.bonus_action_available if "bonus_action_available" in player else false)
	config.set_value("player", "ranged_weapon_shots_fired", player.ranged_weapon_shots_fired if "ranged_weapon_shots_fired" in player else 0)
	config.set_value("player", "base_known_skills", player.base_known_skills.duplicate() if "base_known_skills" in player else [])
	config.set_value("player", "shortcuts", Array(player.shortcuts) if "shortcuts" in player else [])
	config.set_value("player", "scooped", _make_safe(player.scooped) if "scooped" in player else {})
	config.set_value("player", "skill_goal", player.skill_goal if "skill_goal" in player else "")
	config.set_value("player", "max_hp", player.max_hp if "max_hp" in player else 10)
	config.set_value("player", "hp", player.hp if "hp" in player else 10)
	config.set_value("player", "deep_wound", player.deep_wound if "deep_wound" in player else 0)
	config.set_value("player", "max_mp", player.max_mp if "max_mp" in player else 5)
	config.set_value("player", "mp", player.mp if "mp" in player else 5)
	
	# Serialize Inventory/Equipment
	var eq_items = []
	var bag_items = []
	if "equipment_component" in player and player.equipment_component:
		var eq_comp = player.equipment_component
		if "equipment_data" in eq_comp and eq_comp.equipment_data:
			for item in eq_comp.equipment_data.items:
				eq_items.append(_serialize_item(item))
		if "bag_data" in eq_comp and eq_comp.bag_data:
			for item in eq_comp.bag_data.items:
				bag_items.append(_serialize_item(item))
	
	config.set_value("player", "equipment", {"items": eq_items})
	config.set_value("player", "bag", {"items": bag_items})
	config.set_value("player", "bag_columns", player.equipment_component.bag_data.size.x if "equipment_component" in player and player.equipment_component else 10)

func _summarize(player, main, gs) -> Dictionary:
	var place = "世界地図"
	if not main._is_on_world_map:
		var area = main.area_display_name()
		place = "%s %s" % area if main.current_floor > 0 else str(area[0])
	return {
		"name": gs.player_name if gs else "旅人",
		"role": gs.CLASS_NAMES.get(gs.player_class, "") if gs else "",
		"level": player.level,
		"place": place.strip_edges(),
		"turns": main.campaign.elapsed_turns if main.campaign else 0,
		"cores": main.campaign.cores.size() if main.campaign else 0,
		"won": main.campaign.won if main.campaign else false,
		"going_on": main.campaign.going_on if main.campaign else false,
		"loop": main.campaign.heat.loop if main.campaign else 0,
		"star": main.campaign.star_name if main.campaign else "",
		"run_id": main.run_id,
		"time": int(Time.get_unix_time_from_system()),
	}

# Just the summary at the head of a record; {} if there is none to read.
func read_summary(path: String) -> Dictionary:
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null: return {}
	var head = ""
	while not file.eof_reached():
		var line = file.get_line()
		if line == "[player]": break
		head += line + "\n"
	var config = ConfigFile.new()
	if not head.begins_with("[summary]"): # a record from before there was a summary
		file.close()
		if config.load(path) != OK or not config.has_section("player") or not config.has_section("world"): return {}
		var gs = get_node_or_null("/root/GameState")
		var campaign = config.get_value("world", "campaign", {})
		var floor_number = int(config.get_value("world", "current_floor", 0))
		return {"name": str(config.get_value("player", "player_name", "旅人")),
			"role": gs.CLASS_NAMES.get(int(config.get_value("player", "player_class", 0)), "") if gs else "",
			"level": int(config.get_value("player", "level", 1)),
			"place": MapDefinitions.floor_label(floor_number, int(config.get_value("world", "current_branch", 0))) if floor_number > 0 else "地上",
			"turns": int(campaign.get("elapsed_turns", 0)), "cores": campaign.get("cores", []).size(),
			"won": bool(campaign.get("won", false)), "run_id": 0, "time": int(FileAccess.get_modified_time(path))}
	if config.parse(head) != OK: return {}
	var out := {}
	for key in config.get_section_keys("summary"): out[key] = config.get_value("summary", key)
	if out.has("place"): out.place = OldNames.renewed(str(out.place))
	if out.has("role"): out.role = OldNames.of_trade(str(out.role))
	return out

# Every record that can be gone on from, the latest first.
func records() -> Array:
	var out := []
	var kinds = {own_path: "自分で保存", auto_path: "自動の記録", old_auto_path: "前の旅の自動記録"}
	for path in kinds:
		var summary = read_summary(path) if save_exists(path) else {}
		if summary.is_empty(): continue
		out.append({"path": path, "kind": kinds[path], "summary": summary})
	out.sort_custom(func(a, b): return int(a.summary.time) > int(b.summary.time))
	return out

static func who(s: Dictionary) -> String: return "%s%s　Lv.%d" % [s.name, "（%s）" % s.role if str(s.role) != "" else "", int(s.level)]

static func when(s: Dictionary) -> String:
	var zone = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var at = Time.get_datetime_dict_from_unix_time(int(s.time) + zone)
	return "%d/%d %02d:%02d" % [at.month, at.day, at.hour, at.minute]

static func progress(s: Dictionary) -> String:
	var state = ("冒険達成・旅の続き" if s.get("going_on", false) else "冒険達成") if s.won else "道しるべの星 %d/3" % int(s.cores)
	if int(s.get("loop", 0)) > 0: state = "%d周目　%s" % [int(s.loop) + 1, state]
	return "%dターン　%s" % [int(s.turns), state]

static func describe(record: Dictionary) -> Array:
	var s: Dictionary = record.summary
	var star = "　星：%s" % s.star if str(s.get("star", "")) != "" else ""
	return ["%s　%s%s" % [who(s), s.place, star], "%s　%s　%s" % [record.kind, when(s), progress(s)]]

# Keeps the journey as it is now. Not after a death, nor over a finished record.
func autosave(main) -> bool:
	if not autosave_enabled or not is_instance_valid(main) or not main.is_inside_tree(): return false
	var player = main.player
	if not is_instance_valid(player) or player.hp <= 0 or (main.campaign and main.campaign.is_finished()): return false
	if save_exists(auto_path):
		var before = read_summary(auto_path)
		if not before.is_empty() and int(before.get("run_id", 0)) != main.run_id:
			DirAccess.rename_absolute(ProjectSettings.globalize_path(auto_path), ProjectSettings.globalize_path(old_auto_path))
	var kept = save_game(player, main, auto_path)
	if kept and not _told:
		_told = true
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log("ここまでの旅を記録した。（場所を移るたびに自動で記録される）", UiPalette.TEXT_DIM)
	return kept

func begin_journey():
	autosave_enabled = true
	get_tree().auto_accept_quit = false # so that the closing window can still be recorded

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and autosave_enabled and is_inside_tree(): _close()

func _close():
	var main = get_tree().get_first_node_in_group("main")
	# Let the step in progress finish: half a step is not a place to come back to.
	for i in 60:
		if not is_instance_valid(main) or main.is_at_rest(): break
		await get_tree().process_frame
	if is_instance_valid(main) and main.is_at_rest(): autosave(main)
	get_tree().quit()

func load_game(target_path: String = SAVE_PATH) -> Dictionary:
	if not save_exists(target_path):
		return {}
		
	var config = ConfigFile.new()
	var err = config.load(target_path)
	if err != OK:
		return {}
		
	var player_data = {}
	if config.has_section("player"):
		for key in config.get_section_keys("player"):
			player_data[key] = config.get_value("player", key)
			
	var world_data = {}
	if config.has_section("world"):
		for key in config.get_section_keys("world"):
			world_data[key] = config.get_value("world", key)
			
	return {
		"player": player_data,
		"world": world_data
	}

func _serialize_item(item: BaseItem) -> Dictionary:
	if not item:
		return {}
	item.ensure_connectors()
		
	return {
		"id": item.id,
		"name": item.display_name,
		"equipment_type": item.equipment_type,
		"auto_pickup_ignored": item.auto_pickup_ignored,
		"heal": item.heal,
		"restore_mp": item.restore_mp,
		"restore_hunger": item.restore_hunger,
		"attack": item.attack,
		"defense": item.defense,
		"grid_x": item.grid_position.x,
		"grid_y": item.grid_position.y,
		"strength": item.strength,
		"dexterity": item.dexterity,
		"intelligence": item.intelligence,
		"max_hp": item.max_hp,
		"max_mp": item.max_mp,
		"value": item.value,
		"rarity": item.rarity,
		"description": item.description,
		"shape": item.shape, # Array[Vector2i] directly supported
		"connectors": item.connectors.duplicate(true),
		"effects": _make_safe(item.effects) if item.effects else {},
		"granted_skills": item.granted_skills.duplicate() if item.granted_skills else [],
		"prefix_name": item.prefix_name,
		"suffix_name": item.suffix_name,
		"generated_level": item.generated_level,
		# Whose it is, for things lying in a resident's home.
		"owner_tag": str(item.get_meta(VillageLife.OWNER_TAG, "")),
		"owner_name": str(item.get_meta(VillageLife.OWNER_NAME, "")),
		"stolen_at": str(item.get_meta(VillageLife.STOLEN_AT, ""))
	}

func _serialize_enemy(enemy: CharacterBody2D) -> Dictionary:
	if not enemy:
		return {}
		
	return {
		"enemy_id": enemy.enemy_id if "enemy_id" in enemy else "",
		"attack": enemy.attack_power if "attack_power" in enemy else 1,
		"defense": enemy.defense if "defense" in enemy else 0,
		"flame_charge": enemy.flame_charge if "flame_charge" in enemy else 0,
		"mimic": Mimic.pack(enemy, _serialize_item) if "disguised" in enemy else {},
		"heat": preload("res://world/furnace_heat.gd").pack(enemy) if "fevered" in enemy else {},
		"titles": preload("res://actors/enemy/epithets.gd").pack(enemy) if "titles" in enemy else {},
		"enemy_name": enemy.enemy_name if "enemy_name" in enemy else "",
		"position_x": enemy.position.x,
		"position_y": enemy.position.y,
		"hp": enemy.hp if "hp" in enemy else 10,
		"max_hp": enemy.max_hp if "max_hp" in enemy else 10,
		"fear": enemy.fear if "fear" in enemy else 0,
		"affection": enemy.affection if "affection" in enemy else 0,
		"is_hostile_to_player_only": enemy.is_hostile_to_player_only if "is_hostile_to_player_only" in enemy else false,
		"status_effects": _make_safe(enemy.status_effects) if "status_effects" in enemy and enemy.status_effects else {},
		"skill_cooldown": enemy.skill_cooldown if "skill_cooldown" in enemy else 0,
		"skill_id": enemy.skill_id if "skill_id" in enemy else "",
		"attack_range": enemy.attack_range if "attack_range" in enemy else 1,
		"max_skill_cooldown": enemy.max_skill_cooldown if "max_skill_cooldown" in enemy else 5,
		"is_npc": enemy.is_npc if "is_npc" in enemy else false,
		"sprite_path": enemy.sprite_path if "sprite_path" in enemy else "",
		"is_ally": enemy.is_in_group("allies"),
		"noticed_player": enemy.noticed_player if "noticed_player" in enemy else false,
		"unseen_turns": enemy.unseen_turns if "unseen_turns" in enemy else 0,
		# A resident's home and what they have seen the player do.
		"owner_tag": enemy.owner_tag if "owner_tag" in enemy else "",
		"theft_anger": enemy.theft_anger if "theft_anger" in enemy else 0.5,
		"home_rect": enemy.home_rect if "home_rect" in enemy else Rect2i(),
		"thefts_seen": int(enemy.get_meta("thefts_seen", 0)),
		# What they carry to sell, once the player has seen it.
		"trade_state": enemy.trade_state.duplicate() if "trade_state" in enemy else {},
		"goods": enemy.inventory_items.map(_serialize_item) if "trade_state" in enemy and not enemy.trade_state.is_empty() else []
	}

# Decompress helper is kept for main.gd compatibility
# Returns the 2D array directly if it was saved by ConfigFile as such
func decompress_explored_tiles(data, map_width: int, map_height: int) -> Array:
	if data is Array and data.size() > 0 and data[0] is Array:
		return data
		
	var map = []
	map.resize(map_width)
	for x in range(map_width):
		map[x] = []
		map[x].resize(map_height)
		for y in range(map_height):
			map[x][y] = false
			
	for cell in data:
		if cell is Array and cell.size() >= 2:
			var x = int(cell[0])
			var y = int(cell[1])
			if x >= 0 and x < map_width and y >= 0 and y < map_height:
				map[x][y] = true
	return map

# Recursive safety check to strip non-native JSON types (like Nodes, Callables)
func _make_safe(data):
	if data is Dictionary:
		var safe_dict = {}
		for key in data:
			var val = data[key]
			var safe_val = _make_safe(val)
			if safe_val != null:
				safe_dict[key] = safe_val
		return safe_dict
	elif data is Array:
		var safe_array = []
		for item in data:
			var safe_val = _make_safe(item)
			if safe_val != null:
				safe_array.append(safe_val)
		return safe_array
	elif data is String or data is int or data is float or data is bool or data is Vector2 or data is Vector2i or data is Color or data is Rect2 or data is Rect2i:
		return data
	elif data == null:
		return null
	else:
		# Exclude complex objects/nodes to prevent serializing native Godot instances
		return null
