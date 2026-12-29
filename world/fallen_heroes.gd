extends RefCounted

# Those who set out before and did not come back. Whoever falls is written down
# in a file of its own, outside every journey's records. In later journeys their
# remains lie on the floor where they fell, until someone gets to them first:
# the player, who lays them to rest and is left a keepsake, or a gravekeeper, a
# will-o'-the-wisp or a reaper, who has them walk again.
#
# The file (records) is shared by all journeys. What has become of the remains
# in this one (places) goes with its save, so a journey taken up again from an
# older record finds them as they were then.

const VillageLife = preload("res://world/village_life.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const OldNames = preload("res://world/old_names.gd")

const ID := "fallen_hero"
const KEPT := 8              # the oldest are forgotten beyond this
const KEEPSAKES := 3
const RAISERS := ["gravekeeper", "hitodama", "grim_reaper"]
const SENSED_AFTER := 30     # turns on the floor until raisers go looking for the remains
const BURIAL_TURNS := 8
const APART := 10            # from the arrival, so there is a way to go for both
const OUT_OF_DEPTH := 3      # floors too shallow for the hero by more than this do not keep them
const FROM_AFAR := 0.8
const FIRST_FLOOR := 0.7
const GRIP := 0.35           # of its health, from the draught it never drank
const MAGIC := {"fireball": "fireball", "explosion": "fireball", "meteor": "fireball", "lightning": "lightning", "iceball": "freeze", "freeze": "freeze"}
const HOW := {"": "武器を振るう", "arrow_shot": "離れて射る", "fireball": "火球を放つ", "lightning": "雷を呼ぶ", "freeze": "凍らせる"}
const PALE := Color("a9c4cf")
const LOG := Color("b9cfd8")
enum {LYING, RISEN, RESTED}

var campaign
var main
var path := "user://fallen_heroes.cfg" # changed by tests
var always_open := false               # for tests: as if begun from the title
var places := {}                       # floor key -> {hero, cell, stage, turns}
var newest := {}                       # who fell last in this journey, for the death screen

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

# ---------------------------------------------------------------- the file

# Only a journey begun from the title reads and writes it; a scene run by
# itself leaves it alone, as it does the other records.
func is_open() -> bool:
	var saver = main.get_node_or_null("/root/SaveManager")
	return always_open or (saver != null and saver.autosave_enabled)

func records() -> Array:
	if not is_open(): return []
	var config = ConfigFile.new()
	if config.load(path) != OK: return []
	var found = config.get_value("fallen", "heroes", [])
	return found.filter(_is_sound) if found is Array else []

static func _is_sound(hero) -> bool:
	return hero is Dictionary and hero.get("run") is int and hero.get("name") is String and hero.get("branch") is int and hero.get("floor") is int \
		and hero.get("cell") is Vector2i and hero.get("level") is int and hero.get("keepsakes") is Array

func _write(list: Array):
	var config = ConfigFile.new()
	# Those laid to rest in some other journey are gone for good.
	var staying = list.filter(func(hero): return int(hero.get("rested_by", 0)) in [0, main.run_id])
	config.set_value("fallen", "heroes", staying.slice(maxi(0, staying.size() - KEPT)))
	if config.save(path) != OK: push_warning("Could not write down the fallen: " + path)

# The player has fallen. One journey leaves one body: taken up again from an
# older record and lost again, it is the last fall that counts.
func remember(player) -> Dictionary:
	newest = {}
	var game_state = main.get_node_or_null("/root/GameState")
	if not is_open() or game_state == null or game_state.player_class == 99: return newest
	newest = describe_player(player, game_state)
	_write(records().filter(func(hero): return hero.run != main.run_id) + [newest])
	return newest

# They came home after all.
func forget_own():
	var list = records()
	var others = list.filter(func(hero): return hero.run != main.run_id)
	if others.size() < list.size(): _write(others)

func describe_player(player, game_state) -> Dictionary:
	var saver = main.get_node("/root/SaveManager")
	var gear = player.equipment_component.equipment_data.items.duplicate()
	gear.sort_custom(func(a, b): return _worth(a) > _worth(b))
	var carried = player.equipment_component.bag_data.items
	var where = _where_they_lie(player.level)
	var look = PlayerAppearance.load_image()
	return {
		"run": main.run_id, "rested_by": 0, "name": game_state.player_name, "class": game_state.player_class, "level": player.level,
		"max_hp": player.max_hp, "attack": player.attack_power, "defense": player.defense_power, "swim": player.can_swim,
		"skill": _way_of_fighting(player), "draught": carried.any(func(item): return item.id in ["potion", "high_potion"]),
		"cause": str(player.last_damage_cause), "turns": campaign.elapsed_turns, "fell_at": " ".join(main.area_display_name()).strip_edges(),
		"branch": where[0], "floor": where[1], "cell": main.tile_map.local_to_map(player.position) if where[2] else Vector2i(-1, -1),
		"look": look.save_png_to_buffer() if look and not PlayerAppearance.is_blank(look) else PackedByteArray(),
		"keepsakes": gear.slice(0, KEEPSAKES).map(func(item): return saver._serialize_item(item)),
	}

static func _worth(item) -> int: return item.rarity * 100 + item.attack * 2 + item.defense * 2

static func _way_of_fighting(player) -> String:
	if player.get_total_intelligence() >= player.get_total_strength():
		for id in MAGIC: if id in player.known_skills: return MAGIC[id]
	return "arrow_shot" if player._get_ranged_weapon() else ""

# [branch, floor, whether that is the very place]. Nobody is left lying on the
# surface, in a village or before the furnace, nor where they would be far out
# of their depth: the gravekeepers of the stone dungeon take those in.
func _where_they_lie(level: int) -> Array:
	var fitting = clampi(level - 2, 1, 9)
	if fitting == campaign.VILLAGE_FLOOR: fitting -= 1
	var floor_number: int = main.current_floor
	if floor_number <= 0 or main._current_branch == campaign.FINAL_BRANCH or floor_number < fitting - OUT_OF_DEPTH: return [0, fitting, false]
	if floor_number == campaign.VILLAGE_FLOOR and main._current_branch != MapDefinitions.TOWER: return [main._current_branch, floor_number - 1, false]
	return [main._current_branch, floor_number, true]

# ------------------------------------------------------- in this journey

func pack() -> Dictionary: return places.duplicate(true)

func unpack(data: Dictionary):
	places.clear()
	for key in data:
		var entry = data[key]
		if entry is Dictionary and _is_sound(entry.get("hero")) and entry.get("cell") is Vector2i: places[key] = entry.duplicate(true)

func _key() -> String: return main._floor_key(main.current_floor, main._current_branch)

func here() -> Dictionary: return {} if main._is_on_world_map or main.current_floor <= 0 else places.get(_key(), {})

# Newest first. Each floor takes in one of them per journey.
func _waiting() -> Array:
	var met = places.values().map(func(entry): return entry.hero.run)
	var list = records().filter(func(hero): return hero.run != main.run_id and int(hero.get("rested_by", 0)) in [0, main.run_id] and hero.run not in met)
	list.reverse()
	return list

# The player has come to a floor, or a record was loaded there (moved = false).
func arrive(fresh: bool, moved: bool):
	if main._is_on_world_map or main.current_floor <= 0: return
	var entry = here()
	var first = entry.is_empty() and moved
	if first:
		for hero in _waiting():
			if hero.branch != main._current_branch or hero.floor != main.current_floor: continue
			entry = {"hero": hero.duplicate(true), "cell": Vector2i(-1, -1), "stage": LYING, "turns": 0}
			places[_key()] = entry
			break
	if entry.is_empty() or entry.stage == RESTED: return
	if entry.stage == RISEN:
		var walking = _walking()
		if walking: dress(walking, entry.hero)
		else: _set_walking(entry, _a_place_for(entry.cell))
		return
	_lay(entry)
	if not moved: return
	if first or fresh: _send_raiser(entry)
	_log("この階のどこかで、%s が眠っている。ここから%s。墓守たちに見つかる前に弔おう（隣で B）。" % [title(entry.hero), _way_to(entry.cell)])

func _way_to(cell: Vector2i) -> String:
	return main.world_objects._direction_text(main.tile_map.local_to_map(main.player.position), cell).replace("区画", "歩ほど")

func _lay(entry: Dictionary):
	entry.cell = _a_place_for(entry.cell if entry.cell.x >= 0 else entry.hero.cell, entry.cell.x < 0)
	for corpse in main.corpse_manager.corpses.duplicate(): if corpse.hero != "": main.corpse_manager.remove_corpse(corpse)
	var corpse = main.corpse_manager.add_corpse(ID, entry.hero.name, Vector2(entry.cell) * MapDefinitions.TILE_SIZE)
	if corpse == null: return
	corpse.hero = _key()
	corpse.queue_redraw()

# Where they lie, or the nearest ground to it that can be walked to: the floor
# is not laid out as it was then.
func _a_place_for(wanted: Vector2i, apart := false) -> Vector2i:
	var at: Vector2i = main.tile_map.local_to_map(main.player.position)
	var ground = FallenItems._reachable_ground(main).filter(func(cell): return _is_free(cell))
	if ground.is_empty(): return at
	if wanted.x < 0: wanted = ground.pick_random()
	elif wanted in ground and not apart: return wanted
	var far = ground.filter(func(cell): return Vector2(cell).distance_to(Vector2(at)) >= APART) if apart else []
	return FallenItems._take_nearest(main, far if not far.is_empty() else ground, wanted)

func _is_free(cell: Vector2i) -> bool:
	for entity in main.get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(entity) and not entity.is_queued_for_deletion() and entity.has_method("take_damage") and main.tile_map.local_to_map(entity.position) == cell: return false
	return true

# Someone who would raise them is about, whatever else lives here.
func _send_raiser(entry: Dictionary):
	if not _raisers().is_empty(): return
	var id = "hitodama" if main._current_branch == 10 or main.current_floor <= 2 else "gravekeeper"
	var at: Vector2i = main.tile_map.local_to_map(main.player.position)
	var ground = FallenItems._reachable_ground(main).filter(func(cell): return _is_free(cell) and Vector2(cell).distance_to(Vector2(at)) >= APART)
	if ground.is_empty(): return
	# As far from the remains as the player is, or farther: it is a race, not a trap.
	var way = Vector2(at).distance_to(Vector2(entry.cell))
	var fair = ground.filter(func(cell): return Vector2(cell).distance_to(Vector2(entry.cell)) >= way)
	campaign._spawn(id, (fair if not fair.is_empty() else ground).pick_random())

func _raisers() -> Array:
	return main.get_tree().get_nodes_in_group("enemies").filter(func(enemy): return is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.hp > 0 and raises(enemy))

static func raises(enemy) -> bool: return str(enemy.enemy_id) in RAISERS and not enemy.is_in_group("allies")

# One turn on the floor. After a while its raisers go looking, wherever they are.
func advance():
	var entry = here()
	if entry.is_empty() or entry.stage != LYING: return
	entry.turns += 1
	if entry.turns != SENSED_AFTER: return
	var raisers = _raisers()
	if not raisers.is_empty(): _log("%s が、%s の亡骸の気配を嗅ぎつけた。" % [raisers[0].enemy_name, entry.hero.name], UiPalette.BAD)

func is_sensed(corpse) -> bool: return corpse.hero != "" and int(places.get(corpse.hero, {}).get("turns", 0)) >= SENSED_AFTER

# ------------------------------------------------- laid to rest, or raised

func bury(corpse):
	var entry = places.get(corpse.hero, {})
	if entry.is_empty(): return
	_rest(entry)
	_log("%s を弔った。" % title(entry.hero))
	_leave(entry.hero, 1, entry.cell)

func raise(actor, corpse):
	var entry = places.get(corpse.hero, {})
	if entry.is_empty(): return
	var is_spirit = str(actor.enemy_id) == "hitodama" # it does not raise the dead, it moves in
	var cell: Vector2i = main.corpse_manager.room_by(corpse.death_grid, bool(entry.hero.get("swim", false)), false, actor if is_spirit else null)
	if cell.x < 0: return
	var how = "%s が %s の亡骸に宿った！" % [actor.enemy_name, entry.hero.name] if is_spirit else "%s が %s を蘇らせた！" % [actor.enemy_name, entry.hero.name]
	if is_spirit:
		for group in ["enemies", "entities"]: actor.remove_from_group(group)
		actor.queue_free()
	main.corpse_manager.remove_corpse(corpse)
	entry.stage = RISEN
	_set_walking(entry, cell)
	if not main._visible_tiles[cell.x][cell.y]: how = "どこかで、土をかき分ける音がした。" + how
	_log(how + " 亡者となって、この階をさまよう。", UiPalette.BAD)

func _set_walking(entry: Dictionary, cell: Vector2i):
	entry.cell = cell
	var enemy = campaign._spawn(ID, cell, func(made): _give_strength(made, entry.hero); dress(made, entry.hero))
	main.visibility_manager.update_single_entity_visibility(enemy)

func _walking():
	for enemy in main.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion() and enemy.enemy_id == ID: return enemy
	return null

# It fights as it did in life. What a record or a revisited floor does not keep
# of it is given back here.
static func dress(enemy, hero: Dictionary):
	enemy.hero = hero
	enemy.enemy_name = "%sの亡者" % hero.name
	enemy.can_swim = bool(hero.get("swim", false))
	enemy.skill_id = str(hero.get("skill", "")) if HOW.has(hero.get("skill", "")) else ""
	enemy.attack_range = 5 if enemy.skill_id != "" else 1
	enemy.max_skill_cooldown = 3 if enemy.skill_id != "freeze" else 6

# As strong as they were, as far as the floor allows: always more than what
# else lives there, never beyond what someone who belongs there can face.
func _give_strength(enemy, hero: Dictionary):
	var kinds = FurnaceHeat.kinds_at(main).filter(func(kind): return int(kind.atk) > 0 and int(kind.get("ai", 0)) != 3 and kind.id not in FurnaceHeat.NEVER_EARLY)
	if kinds.is_empty(): return
	var usual = {}
	for part in ["hp", "atk", "def", "exp"]: usual[part] = kinds.reduce(func(sum, kind): return sum + float(kind.get(part, 0)), 0.0) / kinds.size()
	# Whoever strikes from afar gets more blows in, and needs less of both.
	var share = 1.0 if hero.get("skill", "") == "" else FROM_AFAR
	if main.current_floor == 1: share *= FIRST_FLOOR # whoever comes here has nothing yet
	enemy.max_hp = roundi(clampf(float(hero.get("max_hp", 0)) * 1.5, usual.hp * 2.4, usual.hp * 3.6) * share)
	enemy.hp = enemy.max_hp
	enemy.attack_power = roundi(clampf(float(hero.get("attack", 0)) * 0.8, usual.atk * 1.4, usual.atk * 1.9) * share)
	enemy.defense = roundi(clampf(float(hero.get("defense", 0)) * 0.7, usual.def, usual.def * 1.5 + 1.0))
	enemy.exp_reward = maxi(6, roundi(usual.exp * 3.0))

# The draught it never got to drink. Returns true when that took its turn.
func drink(enemy) -> bool:
	if not enemy.hero.get("draught", false) or enemy.hp <= 0 or enemy.hp * 2 > enemy.max_hp: return false
	enemy.hero.draught = false
	enemy.heal(roundi(enemy.max_hp * GRIP))
	if main.visibility_manager.is_entity_visible_to_player(enemy): _log("%s は、生前飲みそびれた回復薬をあおった！" % enemy.enemy_name, UiPalette.BAD)
	return true

# Struck down, and this time for good.
func on_defeated(enemy):
	var entry = here()
	if entry.is_empty(): return
	_rest(entry)
	_log("%s は、ようやく眠りについた。" % entry.hero.name)
	_leave(entry.hero, KEEPSAKES, main.tile_map.local_to_map(enemy.position))

func _rest(entry: Dictionary):
	entry.stage = RESTED
	var list = records()
	for hero in list: if hero.run == entry.hero.run: hero["rested_by"] = main.run_id
	if not list.is_empty(): _write(list)

static var lamp_chance := 0.35 # that one of the lamps of their trade is left as well

func _leave(hero: Dictionary, count: int, cell: Vector2i):
	var names = []
	for saved in hero.keepsakes.slice(0, count):
		var item = main._deserialize_item(saved)
		if item == null: continue
		item.grid_position = Vector2i(-1, -1)
		item.auto_pickup_ignored = false
		for mark in [VillageLife.OWNER_TAG, VillageLife.OWNER_NAME]: if item.has_meta(mark): item.remove_meta(mark) # its owner lives in another world
		main.spawn_world_item(item, Vector2(cell) * MapDefinitions.TILE_SIZE)
		names.append(item.name)
	if randf() < lamp_chance:
		var lamp = ItemDatabase.get_used_lamp()
		main.spawn_world_item(lamp, Vector2(cell) * MapDefinitions.TILE_SIZE)
		names.append(lamp.name)
	if not names.is_empty(): _log("形見に %s が残された。" % "、".join(names), Color.GOLD)

# ------------------------------------------------------------------- words

static func title(hero: Dictionary) -> String:
	return "%s（%s Lv.%d）" % [hero.name, preload("res://autoloads/game_state.gd").CLASS_NAMES.get(int(hero.get("class", 0)), "見習い測量士"), hero.level]

static func how_they_fell(hero: Dictionary) -> String:
	var cause = OldNames.renewed(str(hero.get("cause", "")))
	return "%sで%s倒れた" % [OldNames.renewed(str(hero.get("fell_at", "旅の途中"))), "%sに" % cause if cause != "" else ""]

func describe(corpse) -> String:
	var hero = places.get(corpse.hero, {}).get("hero", {})
	if hero.is_empty(): return "亡骸"
	return "%s の亡骸\n帰らなかった測量士。%s\n隣で B：弔って形見を受け取る（%dターン）" % [title(hero), how_they_fell(hero), BURIAL_TURNS]

static func describe_risen(enemy) -> String:
	if enemy.hero.is_empty(): return "帰らなかった測量士"
	return "帰らなかった測量士 %s\n戦い方：%s\n倒すと形見を残し、二度と蘇らない" % [title(enemy.hero), HOW[enemy.skill_id] + ("、回復薬を一つ持つ" if enemy.hero.get("draught", false) else "")]

# For the journal: [who, how it stands], newest first.
func known() -> Array:
	var lines = []
	for hero in _waiting(): lines.append([title(hero), "%s。亡骸は %s" % [how_they_fell(hero), MapDefinitions.floor_label(hero.floor, hero.branch)]])
	for entry in places.values():
		var where = MapDefinitions.floor_label(entry.hero.floor, entry.hero.branch)
		lines.append([title(entry.hero), {LYING: "%s に横たわっている" % where, RISEN: "亡者となって %s をさまよっている" % where, RESTED: "安らかに眠っている"}[int(entry.stage)]])
	return lines

# The look they had drawn for themselves, gone pale; null for those without one.
static func look_of(hero: Dictionary) -> Texture2D:
	var drawn = hero.get("look", PackedByteArray())
	if not drawn is PackedByteArray or drawn.is_empty(): return null
	var image = Image.new()
	if image.load_png_from_buffer(drawn) != OK or image.is_empty(): return null
	image.convert(Image.FORMAT_RGBA8)
	for x in image.get_width():
		for y in image.get_height():
			var ink = image.get_pixel(x, y)
			if ink.a > 0.0: image.set_pixel(x, y, Color(PALE * (0.25 + 0.85 * ink.get_luminance()), ink.a))
	return ImageTexture.create_from_image(image)

func _log(text: String, color: Color = LOG):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
