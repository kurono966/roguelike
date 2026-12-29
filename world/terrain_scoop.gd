extends RefCounted

# 地形すくい: takes up one thing beside the player and throws it down somewhere
# else: ground, fire and vapours, walls and doors, what lies or stands about, and
# the living. The player carries one at a time (player.scooped, {} for none) for
# as long as they like, over stairs too; only the living break loose after a few
# turns (see HeldCreature). Taking it up costs the MP, throwing it is free, and
# each takes a turn. Where a tile holds several things the player says which.
#
# What is left where it was taken is bare ground, so it opens a way as well:
# through lava, over a stream, or by taking the fire out of a burning meadow.
# Taking the floor itself leaves a hole.

const TerrainTactics = preload("res://world/terrain_tactics.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const StrikeEffect = preload("res://world/strike_effect.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const Credit = preload("res://world/credit.gd")
const Doors = preload("res://world/doors.gd")
const VillageLife = preload("res://world/village_life.gd")
const ObjectDefs = preload("res://world/world_object_defs.gd")
const HeldCreature = preload("res://world/held_creature.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const ID = "terrain_scoop"
const CREATURE = "creature"
const OBJECT = "object"
const ITEM = "item"
const CORPSE = "corpse"
const TRAP = "trap"
const TORCH = "torch"
const LAVA = "lava"
const FIRE = "fire"
const ACID = "acid"
const OIL = "oil"
const WATER = "water"
const SHALLOW = "shallow"
const ICE = "ice"
const GAS = "gas"
const STEAM = "steam"
const GRASS = "grass"
const ASH = "ash"
const WALL = "wall"
const FLOOR = "floor"
const BLIND_TURNS = 3 # of the foe's own, for something in the eyes
# In the order the cursor looks for something worth taking. `strike` is the
# effect it lands with; `about` is for the list of what the player carries.
# `needs` is what has to be known of it besides its kind.
const KINDS = {
	CREATURE: {"name": "生き物", "strike": "stone", "tint": Color("e8d9c0"), "icon": "shadow", "needs": "creature",
		"about": "ほかの敵に当てると両方がダメージを受ける。穴・水・溶岩にも投げ込める。投げないまま%dターンたつと、暴れて攻撃力ぶんのダメージを与え、隣に飛び出す。" % HeldCreature.HOLD_TURNS},
	OBJECT: {"name": "置き物", "damage": 7, "elements": ["blunt", "magic"], "strike": "stone", "tint": Color("c9b58c"), "icon": "tidy", "needs": "object",
		"about": "地面に投げると、そのままの姿でそこに据わる。敵に当てるとダメージを与えて砕ける。"},
	ITEM: {"name": "品物", "strike": "stone", "tint": Color("e8d9c0"), "icon": "tidy", "needs": "item",
		"about": "敵に当てると、品物を投げたときと同じように効く。床に投げるとそこに落ちる。"},
	CORPSE: {"name": "死体", "damage": 4, "elements": ["blunt", "magic"], "strike": "stone", "tint": Color("a08a7c"), "icon": "messy", "needs": "corpse",
		"about": "敵に当てると少しダメージを与える。床に横たえるほか、穴や溶岩にも投げ込める。"},
	TRAP: {"name": "罠", "strike": "stone", "tint": Color("c9a2ff"), "icon": "poison", "needs": "trap",
		"about": "敵に当てるとその場で発動する。床に投げると、見えている罠として残る。"},
	TORCH: {"name": "松明", "damage": 3, "elements": ["fire", "magic"], "strike": "fire", "tint": Color("ffb43c"), "icon": "burn",
		"about": "当たった敵は燃える。草・木・花・油などに投げると火がつく。床に投げるとそこを照らす。"},
	LAVA: {"name": "溶岩", "damage": 10, "elements": ["fire", "magic"], "strike": "fire", "tint": Color("ff7a30"), "icon": "burn",
		"about": "当たった敵は大きなダメージを受けて燃え、その場は溶岩になる。敵は歩いて出るまで焼かれ続ける。水に投げると冷えて固まる。"},
	FIRE: {"name": "炎", "damage": 5, "elements": ["fire", "magic"], "strike": "fire", "tint": Color("ffb43c"), "icon": "burn",
		"about": "当たった敵は燃える。草・木・花・油などに投げると火がつく。"},
	ACID: {"name": "酸", "damage": 4, "elements": ["acid", "magic"], "strike": "water", "tint": Color("9be04a"), "icon": "poison", "needs": "data",
		"about": "当たった敵を溶かし、その場は酸だまりになる。"},
	OIL: {"name": "油", "strike": "stone", "tint": Color("8a7650"), "icon": "footing",
		"about": "その場が油だまりになる。火がつくと燃え上がる。"},
	WATER: {"name": "水", "strike": "water", "tint": Color("66b0ff"), "icon": "swim",
		"about": "その場が水になり、火を消す。泳げない敵はもがいて動けない。雷がよく伝わる。"},
	SHALLOW: {"name": "浅瀬の水", "strike": "water", "tint": Color("9ccfff"), "icon": "swim",
		"about": "その場が浅瀬になり、火を消す。足を取られて攻撃が当たりにくくなる。雷がよく伝わる。"},
	ICE: {"name": "氷", "damage": 6, "elements": ["ice", "magic"], "strike": "water", "tint": Color("c4f2ff"), "icon": "frozen",
		"about": "当たった敵はダメージを受け、その場は滑る氷になる。"},
	GAS: {"name": "毒ガス", "strike": "vine", "tint": Color("a45fd0"), "icon": "poison", "needs": "data",
		"about": "その場に立ちこめて広がり、中にいる者を毒で蝕む。"},
	STEAM: {"name": "蒸気", "strike": "water", "tint": Color("d8e0e6"), "icon": "blind", "needs": "data",
		"about": "その場に立ちこめて広がり、視界をさえぎる。"},
	GRASS: {"name": "草", "strike": "vine", "tint": Color("5fbf62"), "icon": "rooted",
		"about": "敵に当てると%dターン視界を奪う。床に投げると草むらになり、身を隠せるが、よく燃える。" % BLIND_TURNS},
	ASH: {"name": "火山灰", "strike": "stone", "tint": Color("8d8580"), "icon": "blind",
		"about": "敵に当てると%dターン視界を奪う。床に投げると灰が積もる。" % BLIND_TURNS},
	WALL: {"name": "壁", "damage": 8, "elements": ["blunt", "magic"], "strike": "stone", "tint": Color("9c9484"), "icon": "footing", "needs": "cell",
		"about": "敵に当てるとダメージを与え、押しのけてその場をふさぐ。穴・水・溶岩に投げると、埋めて床にする。"},
	FLOOR: {"name": "床", "damage": 5, "elements": ["blunt", "magic"], "strike": "stone", "tint": Color("8a8072"), "icon": "footing", "needs": "cell",
		"about": "敵に当てるとダメージを与える。穴・水・溶岩に投げると、埋めて床にする。"},
}
# These crystal floor sends back at the player; the rest is mere stuff to it.
const FORCES = [TORCH, LAVA, FIRE, WATER, SHALLOW, ICE, GAS, STEAM]
const PLAIN = [WALL, FLOOR] # taken only where nothing is on or in front of it
const STANDING = {C.WALL: "壁", C.WOOD_WALL: "木の壁", C.ROCK: "岩", C.TREE: "木", C.TREE_FRUIT: "実のなる木", C.DOOR_CLOSED: "扉", C.DOOR_OPEN: "開いた扉", C.DOOR_LOCKED: "鍵のかかった扉"}
const UNDERFOOT = {C.FLOOR: "床", C.CRYSTAL_FLOOR: "結晶の床", C.ASH: "敷石", C.PLANK_FLOOR: "床板"}
const COVERS = [C.ASH, C.PLANK_FLOOR] # laid over the ground: taking them leaves no hole
const GROUND = [C.FLOOR, C.GRASS, C.ASH, C.VOLCANIC_ASH, C.CRYSTAL_FLOOR] # where it can be laid
const BARE = [C.FLOOR, C.VOLCANIC_ASH, C.CRYSTAL_FLOOR] # what can come to light under it
const HOLLOW = [C.PIT, C.LAVA, C.WATER] # what a wall or a piece of floor fills
const LIGHT_THINGS = ["flowers", "reeds", "dead_bush", "snow_mound", "herb", "berry_bush", "mushroom", "wisp", "rug", "hay"]
const BURN = {"duration": 3, "damage": 2}

# What may be carried, however it was written down: {} for nothing, or for
# something unknown. The first form of it was the kind alone.
static func sound(value) -> Dictionary:
	if value is String: value = {"kind": value}
	if not value is Dictionary or not KINDS.has(value.get("kind", "")): return {}
	return value if KINDS[value.kind].get("needs", "kind") in value else {}

static func held(player) -> String:
	return player.scooped.get("kind", "") if is_instance_valid(player) and "scooped" in player else ""

static func name_of(burden: Dictionary) -> String: return str(burden.get("name", KINDS[burden.kind].name))

# The skill as it stands: with something in hand it is the throwing of it.
static func stage(player, skill: Dictionary) -> Dictionary:
	var kind = held(player)
	if skill.get("id", "") != ID or kind == "": return skill
	var throwing = skill.duplicate()
	var about = KINDS[kind]
	var its_name = name_of(player.scooped)
	throwing.merge({"name": "%sを投げる" % its_name, "short": its_name.left(3), "mp_cost": 0, "range": skill.throw_range, "throws": kind,
		"damage": _force(player.scooped), "elements": about.get("elements", ["magic"]), "turned": kind in FORCES,
		"description": "すくい上げた%sを、%dマス先まで投げる。MPは使わない。\n%s" % [its_name, skill.throw_range, about.about]}, true)
	return throwing

static func _force(burden: Dictionary) -> int:
	if burden.kind == OBJECT and burden.object.get("kind", "") in LIGHT_THINGS: return 2
	return int(KINDS[burden.kind].get("damage", 0))

# ---------------------------------------------------------------- taking it up

static func kind_at(main, cell: Vector2i) -> String:
	if not main._is_grid_in_bounds(cell) or not main._visible_tiles[cell.x][cell.y]: return ""
	if main._burning_grass.has(cell): return FIRE
	match main._map_data[cell.x][cell.y]:
		C.LAVA: return LAVA
		C.ICE: return ICE
		C.WATER: return ICE if main._frozen_tiles.has(cell) else WATER
	if main.terrain_features.is_oil(cell): return OIL
	if main.terrain_features.is_shallow(cell): return SHALLOW
	return GRASS if main._map_data[cell.x][cell.y] == C.GRASS else ""

static func _in_sight(main, cell: Vector2i) -> bool: return main._is_grid_in_bounds(cell) and main._visible_tiles[cell.x][cell.y]

# Everything on a tile that can be taken up, the uppermost first. Each is what
# the player would carry, with `node` for what stands for it on the map now. The
# wall or floor itself counts only where nothing else is.
static func things_at(main, cell: Vector2i) -> Array:
	var out = []
	if not _in_sight(main, cell): return out
	var other = TerrainTactics.creature_at(main, cell, main.player)
	if Mimic.is_hidden(other): out.append({"kind": CREATURE, "name": Mimic.false_name(Mimic.prize(other)) if Mimic.prize(other) else "品物", "node": other, "false": true})
	elif other != null and not main._can_player_recognize_entity(other): other = null # nothing gives it away
	elif other != null and HeldCreature.why_not(main, other) == "": out.append({"kind": CREATURE, "name": TerrainTactics._name_of(main, other), "node": other})
	for item in main.get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item) and not item.is_queued_for_deletion() and "item_data" in item and item.item_data and FallenItems.grid_of(item) == cell:
			out.append({"kind": ITEM, "name": item.item_data.name, "node": item})
	var object = main.world_objects.object_at(cell) if main.world_objects else null
	if object != null and not WorldObjectDefs.is_fixed(object.get_kind()): out.append({"kind": OBJECT, "name": object.get_display_name(), "node": object})
	for corpse in main.corpse_manager.corpses if main.corpse_manager else []:
		if is_instance_valid(corpse) and corpse.death_grid == cell and corpse.hero == "": out.append({"kind": CORPSE, "name": "%sの死体" % corpse.enemy_name, "node": corpse})
	var torch = _torch_at(main, cell)
	if torch != null: out.append({"kind": TORCH, "node": torch})
	if main._is_revealed_trap(cell): out.append({"kind": TRAP, "trap": str(main._traps[cell].type)})
	if main._hazards.has(cell): out.append({"kind": ACID})
	if main._poison_gas_tiles.has(cell): out.append({"kind": GAS})
	if main._steam_tiles.has(cell): out.append({"kind": STEAM})
	var top = kind_at(main, cell)
	if top == "" and main._map_data[cell.x][cell.y] == C.VOLCANIC_ASH: top = ASH
	if top != "": out.append({"kind": top})
	if out.is_empty() and other == null and _why_plain_stays(main, cell) == "":
		var ground = main._map_data[cell.x][cell.y]
		if STANDING.has(ground): out.append({"kind": WALL, "name": STANDING[ground].replace("扉", Doors.NAMES[Doors.of(main, cell)]) if Doors.is_door(ground) else STANDING[ground], "cell": ground})
		else: out.append({"kind": FLOOR, "name": "土" if ground == C.FLOOR and main.current_floor == 0 else UNDERFOOT[ground], "cell": ground})
	return out

static func _torch_at(main, cell: Vector2i):
	for torch in main.get_tree().get_nodes_in_group("torches"):
		if is_instance_valid(torch) and not torch.is_queued_for_deletion() and main.tile_map.local_to_map(torch.position) == cell: return torch
	return null

# Why the wall or floor of that tile stays where it is; "" when it can be taken.
static func _why_plain_stays(main, cell: Vector2i) -> String:
	var ground = main._map_data[cell.x][cell.y]
	var object = main.world_objects.object_at(cell) if main.world_objects else null
	if object != null and WorldObjectDefs.is_fixed(object.get_kind()): return "%sはすくえない。" % object.get_display_name()
	if ground == C.PIT: return "そこは穴だ。すくうものがない。"
	if main.campaign and main.campaign.lamps.is_bridge(cell): return "光の橋はすくえない。"
	if not STANDING.has(ground) and not UNDERFOOT.has(ground): return "階段はすくえない。"
	if cell.x <= 0 or cell.y <= 0 or cell.x >= main.MAP_WIDTH - 1 or cell.y >= main.MAP_HEIGHT - 1: return "外周は硬くてすくえない。"
	if STANDING.has(ground) or ground in COVERS: return ""
	if cell == main.tile_map.local_to_map(main.player.position): return "自分の立っている床はすくえない。"
	return "ここの床は厚くてすくえない。" if FallenItems.floor_below(main) == "" else ""

static func _around(main) -> Array[Vector2i]:
	var here: Vector2i = main.tile_map.local_to_map(main.player.position)
	var cells: Array[Vector2i] = []
	for y in range(-1, 2): for x in range(-1, 2): cells.append(here + Vector2i(x, y))
	return cells

# The tiles within reach that have more to take than their wall or floor.
static func within_reach(main) -> Array[Vector2i]:
	return _around(main).filter(func(cell): return things_at(main, cell).any(func(thing): return thing.kind not in PLAIN))

# Where the cursor starts: straight ahead if there is something, else at the
# rarest thing around, else at the wall or floor ahead. Null when there is
# nothing at all.
static func first_choice(main):
	var here: Vector2i = main.tile_map.local_to_map(main.player.position)
	var ahead: Vector2i = here + main.player.gaze
	var best = null
	var least = INF
	for cell in _around(main):
		var things = things_at(main, cell)
		if things.is_empty(): continue
		var plain = things[0].kind in PLAIN
		if cell == ahead and cell != here and not plain: return cell
		# The rarest first, then the nearest, underfoot last.
		var rank = KINDS.keys().find(things[0].kind) * 10 + (9 if cell == here else cell.distance_squared_to(here))
		if plain: rank = 1000 + (0 if cell == ahead else rank)
		if rank < least:
			least = rank
			best = cell
	return best

const NOTHING_HERE = "すくえるものがない。"

# ---------------------------------------------------------------- may it be done

static func refusal(main, skill: Dictionary, cell: Vector2i) -> String:
	var here: Vector2i = main.tile_map.local_to_map(main.player.position)
	if not main._is_grid_in_bounds(cell): return "そこには使えない。"
	var gap = (cell - here).abs()
	if not skill.has("throws"):
		if maxi(gap.x, gap.y) > 1: return "すくえるのは隣か足元だけだ。"
		return "" if not things_at(main, cell).is_empty() else _why_nothing(main, cell)
	if held(main.player) != skill.throws: return "手には何もない。"
	if cell == here: return "自分の足元には投げられない。"
	if MapDefinitions.steps(here, cell) > skill.range: return "射程が足りない！"
	if not main._visible_tiles[cell.x][cell.y] or not main._has_line_of_sight(here, cell): return "そこは見えない！"
	if _takes(main, main.player.scooped, cell): return ""
	var its_name = name_of(main.player.scooped)
	match skill.throws:
		FIRE: return "燃えるものも、当てる相手もいない。"
		CREATURE: return "そこに%sを放り出す場所はない。" % its_name
		ITEM, CORPSE: return "そこに%sは置けない。" % its_name
	return "そこに%sは敷けない。" % its_name

static func _why_nothing(main, cell: Vector2i) -> String:
	if not _in_sight(main, cell): return NOTHING_HERE
	var other = TerrainTactics.creature_at(main, cell, main.player)
	if other != null and main._can_player_recognize_entity(other): return HeldCreature.why_not(main, other)
	for corpse in main.corpse_manager.corpses if main.corpse_manager else []:
		if is_instance_valid(corpse) and corpse.death_grid == cell and corpse.hero != "": return "この亡骸は、弔ってやるほかない。"
	var why = _why_plain_stays(main, cell)
	return why if why != "" else NOTHING_HERE

static func _is_furniture(burden: Dictionary) -> bool: return burden.kind == OBJECT and WorldObjectDefs.is_furniture(str(burden.object.get("kind", "")))

# Whether the thing has any business on that tile.
static func _takes(main, burden: Dictionary, cell: Vector2i) -> bool:
	var kind: String = burden.kind
	var ground = main._map_data[cell.x][cell.y]
	var there = kind_at(main, cell)
	var other = TerrainTactics.creature_at(main, cell, main.player)
	var at_someone = other != null and main._can_player_recognize_entity(other)
	var solid = ground in TerrainTactics.SOLID
	match kind:
		CREATURE: return not solid and (other == null or HeldCreature.room(main, burden, cell, 1).x >= 0)
		CORPSE, GAS, STEAM: return not solid
		ITEM: return not solid and (at_someone or ground != C.LAVA and there != WATER)
		TRAP: return (ground in GROUND or ground in COVERS) and there in ["", GRASS] and not main._is_revealed_trap(cell)
		ACID: return not solid and at_someone or (ground in GROUND or ground in COVERS) and not main._hazards.has(cell)
		TORCH: return at_someone or there != SHALLOW and main._is_flammable_tile(cell) or (ground in GROUND or ground in COVERS) and there != SHALLOW and _torch_at(main, cell) == null
		FIRE:
			if there == FIRE: return false
			return (main._is_flammable_tile(cell) and there != SHALLOW) or main._frozen_tiles.has(cell) or at_someone
		GRASS, ASH: if at_someone: return true # it is for their face, whatever they stand on
		OBJECT: if at_someone and not solid: return true
	if main.world_objects and main.world_objects.object_at(cell) != null: return false
	match kind:
		OBJECT: return (ground in GROUND or ground == C.PLANK_FLOOR and _is_furniture(burden)) and there not in [FIRE, SHALLOW, OIL]
		WALL, FLOOR: return ground in GROUND or ground in HOLLOW or there == ICE
		ASH: return ground in GROUND and ground != C.VOLCANIC_ASH and there != FIRE
		LAVA: return ground in GROUND or there in [WATER, ICE]
	if kind in [WATER, SHALLOW, ICE] and there == LAVA: return true
	if there == kind: return false
	match kind:
		WATER: return ground in GROUND
		ICE: return ground in GROUND or there == WATER
		GRASS: return ground in GROUND and there != FIRE
		OIL: return ground in main.terrain_features.BASE[OIL] and there != FIRE
	return ground in main.terrain_features.BASE[SHALLOW]

# What the cursor says over a spot where it works.
static func promise(main, skill: Dictionary, cell: Vector2i) -> String:
	if not skill.has("throws"):
		var things = things_at(main, cell)
		if things.size() > 1: return "%s など%dつから選んですくう" % [name_of(things[0]), things.size()]
		return ("%sを抱え上げる" if things[0].kind == CREATURE and not things[0].has("false") else "%sをすくう（穴があく）" if _leaves_hole(things[0]) else "%sをすくう") % name_of(things[0])
	var other = TerrainTactics.creature_at(main, cell, main.player)
	return "%sを%sに投げる" % [name_of(main.player.scooped), TerrainTactics._name_of(main, other) if other != null and main._can_player_recognize_entity(other) else "ここ"]

static func _leaves_hole(thing: Dictionary) -> bool: return thing.kind == FLOOR and thing.cell not in COVERS

# ---------------------------------------------------------------- which of them

# Has the player say which, where there are several. False when they think
# better of it. The answer is in skill.picked.
static func choose(main, skill: Dictionary, cell: Vector2i) -> bool:
	skill.erase("picked")
	if skill.has("throws"): return true
	var things = things_at(main, cell)
	var which = 0
	if things.size() > 1:
		var labels = []
		for thing in things: labels.append("%d. %s%s" % [labels.size() + 1, name_of(thing), "（%dターンまで）" % HeldCreature.HOLD_TURNS if thing.kind == CREATURE and not thing.has("false") else ""])
		which = await main.ask_which("どれをすくう？", labels)
	if which < 0 or which >= things.size(): return false
	skill["picked"] = things[which]
	return true

static func perform(main, skill: Dictionary, cell: Vector2i):
	if skill.has("throws"): await _throw(main, skill, cell)
	else: _take(main, cell, skill.get("picked", things_at(main, cell)[0]))

# ---------------------------------------------------------------- lifting it

static func _take(main, cell: Vector2i, thing: Dictionary):
	if thing.kind == WALL and thing.cell not in [C.ROCK, C.TREE, C.TREE_FRUIT] or thing.kind == FLOOR and thing.cell == C.PLANK_FLOOR or thing.kind == OBJECT and WorldObjectDefs.is_furniture(thing.node.get_kind()):
		NpcCrime.on_house_harmed(main, cell, "%sを持ち去る" % name_of(thing))
	var burden = thing.duplicate()
	var node = thing.get("node")
	burden.erase("node")
	burden.erase("false")
	match thing.kind:
		CREATURE: burden = HeldCreature.take(main, node)
		ITEM:
			if VillageLife.is_owned(node.item_data): VillageLife.on_item_taken(main, node.item_data)
			burden["item"] = main.get_node("/root/SaveManager")._serialize_item(node.item_data)
			_gone(node, ["items", "entities"])
		OBJECT:
			burden["object"] = node.entry.duplicate(true)
			var ablaze = main.world_objects.is_burning(node)
			main.world_objects.remove_object(node)
			if ablaze and main.hazard_manager.fuel_at(cell).is_empty(): main._burning_grass.erase(cell) # nothing is left to it there
			# A vein is in its boulder, a well in its water: that comes along.
			burden["base"] = main._map_data[cell.x][cell.y] if main._map_data[cell.x][cell.y] in [C.ROCK, C.WATER] else -1
			if burden.base >= 0: _set_ground(main, cell, _under(main, cell))
		CORPSE:
			burden["corpse"] = main.corpse_manager._entry(node)
			main.corpse_manager.remove_corpse(node)
		TORCH: _gone(node, ["torches"])
		TRAP: main._traps.erase(cell)
		ACID:
			burden["data"] = main._hazards[cell].duplicate()
			main._hazards.erase(cell)
			main._remove_hazard_visual(cell)
		GAS: burden["data"] = _breath_of(main._poison_gas_tiles, cell)
		STEAM: burden["data"] = _breath_of(main._steam_tiles, cell)
		FIRE: main._burning_grass.erase(cell) # what it was eating is spared
		OIL, SHALLOW: main.terrain_features.remove(cell)
		ASH: _set_ground(main, cell, C.FLOOR)
		WALL:
			if main._jammed_doors.has(cell): burden["jammed"] = true
			if Doors.is_door(thing.cell):
				burden["door"] = Doors.of(main, cell)
				Doors.gone(main, cell)
			_set_ground(main, cell, _under(main, cell))
			main._update_shadow_cell(cell)
		FLOOR:
			if _leaves_hole(thing): _dig(main, cell)
			else: _set_ground(main, cell, C.FLOOR)
		_: _set_ground(main, cell, _under(main, cell))
	main.player.scooped = burden
	_redraw(main)
	main._spawn_skill_particles(main.tile_map.map_to_local(cell), "water" if thing.kind in [WATER, SHALLOW, ICE] else "dust", 0.4)
	if thing.kind == CREATURE: _log(main, "%sを抱え上げた！ %dターンのうちに投げよう。" % [name_of(burden), HeldCreature.HOLD_TURNS], KINDS[CREATURE].tint)
	else: _log(main, "%sをすくい上げた！%s もう一度使うと投げられる。" % [name_of(burden), " あとには穴があいた。" if _leaves_hole(thing) else ""], UiPalette.TEXT)

static func _gone(node, groups: Array):
	for group in groups: if node.is_in_group(group): node.remove_from_group(group)
	node.hide()
	node.queue_free()

# A lungful of a cloud; in the hand it does not thin out.
static func _breath_of(cloud: Dictionary, cell: Vector2i) -> Dictionary:
	var breath = cloud[cell].duplicate()
	cloud.erase(cell)
	breath["turns_remaining"] = maxi(4, int(breath.turns_remaining))
	return breath

# The floor is gone: whatever nobody knew to be there goes down.
static func _dig(main, cell: Vector2i):
	main.terrain_features.remove(cell)
	_set_ground(main, cell, C.PIT)
	main._update_shadow_cell(cell)
	main.terrain_features._clear_collapsed_tile(cell)
	var unseen = TerrainTactics.creature_at(main, cell, main.player)
	if unseen != null: main._resolve_forced_landing(unseen, cell)

# The bare ground most of the tiles around it show.
static func _under(main, cell: Vector2i) -> int:
	var seen = {}
	for y in range(-1, 2):
		for x in range(-1, 2):
			var next = cell + Vector2i(x, y)
			if next == cell or not main._is_grid_in_bounds(next): continue
			var ground = main._map_data[next.x][next.y]
			if ground in BARE: seen[ground] = seen.get(ground, 0) + 1
	var best = C.FLOOR
	for ground in seen: if seen[ground] > seen.get(best, 0): best = ground
	return best

static func _set_ground(main, cell: Vector2i, ground: int):
	main._map_data[cell.x][cell.y] = ground
	main._frozen_tiles.erase(cell)

static func _redraw(main):
	main._setup_pathfinding()
	main.terrain_features.queue_refresh()
	main._calculate_fov()
	main._draw_map()

# ---------------------------------------------------------------- throwing it

static func _throw(main, skill: Dictionary, cell: Vector2i):
	var epoch = main._floor_epoch
	var burden: Dictionary = main.player.scooped
	var kind: String = burden.kind
	if kind == CREATURE:
		await _hurl(main, burden, cell)
		return
	var damage = main._calculate_skill_damage(skill, null) if int(skill.damage) > 0 else 0
	var item = main._deserialize_item(burden.item) if kind == ITEM else null
	main.player.scooped = {}
	await _fly(main, KINDS[kind].tint, cell, ItemLooks.texture_of(item) if item else null)
	if epoch != main._floor_epoch: return
	var other = TerrainTactics.creature_at(main, cell, main.player)
	if item:
		main._thrown_item_lands(item, cell, other)
		if epoch == main._floor_epoch: _redraw(main)
		return
	StrikeEffect.strike(main, [cell], KINDS[kind].strike)
	_log(main, "%sを%s投げつけた！" % [name_of(burden), "%s に" % TerrainTactics._name_of(main, other) if other != null and main._can_player_recognize_entity(other) else ""], UiPalette.TEXT)
	if kind in FORCES and other != null and main.CrystalWard.guards(main, other):
		_come_back(main, burden, other, damage)
		if epoch == main._floor_epoch: _redraw(main)
		return
	match kind:
		WALL, FLOOR: _stand(main, burden, cell, other, damage)
		OBJECT:
			if other == null: _set_down(main, burden, cell)
			else: _hit(main, kind, cell, other, damage)
			if other != null: _log(main, "%sは砕け散った。" % name_of(burden), Color.GRAY)
		TORCH: _light(main, cell, other, damage)
		_:
			# What hits someone in the eyes is spent on them. Growing at their feet,
			# grass would only hide them from whoever threw it.
			if kind not in [GRASS, ASH] or other == null: _lay(main, burden, cell)
			if other != null: _hit(main, kind, cell, other, damage)
	if epoch == main._floor_epoch: _redraw(main)

# Off the crystal floor under them. A cloud is around the player from then on;
# of anything else nothing is left but the pain.
static func _come_back(main, burden: Dictionary, other, damage: int):
	var kind: String = burden.kind
	main.CrystalWard.new(main, main.player, damage, KINDS[kind].get("elements", ["water"]), func(who):
		if kind in [LAVA, FIRE, TORCH]: who.apply_effect("burn", BURN.duplicate())).turns(other)
	if kind in [GAS, STEAM]: _lay(main, burden, main.tile_map.local_to_map(main.player.position))
	elif kind in [WATER, SHALLOW]:
		main.player.remove_effect("burn")
		_log(main, "頭から水をかぶった。", KINDS[kind].tint)

# The living: they hit the ground, or somebody.
static func _hurl(main, burden: Dictionary, cell: Vector2i):
	var epoch = main._floor_epoch
	var player = main.player
	var here: Vector2i = main.tile_map.local_to_map(player.position)
	var struck = TerrainTactics.creature_at(main, cell, player)
	var landing = cell if struck == null else HeldCreature.room(main, burden, cell, 1)
	player.scooped = {}
	var who = HeldCreature.release(main, burden, here)
	var its_name = TerrainTactics._name_of(main, who)
	# Friends come down on their feet, and anybody can be set down beside the player.
	var friend = who.is_in_group("allies")
	var gentle = struck == null and (friend or not who.is_in_group("enemies") and maxi(absi(cell.x - here.x), absi(cell.y - here.y)) == 1)
	var tween = GridVisualMotion.slide(who, Vector2(landing) * TILE, 0.12 if gentle else 0.22, player.position + Vector2(0, -TILE * 0.7))
	await tween.finished
	if epoch != main._floor_epoch or not is_instance_valid(who): return
	if who.is_in_group("enemies"): TerrainTactics.notice(who, main)
	var force = TerrainTactics.SLAM_BASE + TerrainTactics.strength_of(player)
	if gentle: _log(main, "%sを下ろした。" % its_name, KINDS[CREATURE].tint)
	else: StrikeEffect.strike(main, [cell], KINDS[CREATURE].strike)
	if is_instance_valid(struck):
		if Mimic.is_hidden(struck): Mimic.reveal(struck)
		if struck.is_in_group("enemies"): TerrainTactics.notice(struck, main)
		_log(main, "%sを%s に投げつけた！" % [its_name, TerrainTactics._name_of(main, struck)], KINDS[CREATURE].tint)
		_knock(main, struck, force)
		if not friend: _knock(main, who, force)
	elif not gentle:
		_log(main, "%sを投げ飛ばした！" % its_name, KINDS[CREATURE].tint)
		_knock(main, who, maxi(1, force / 2))
	if is_instance_valid(who) and not who.is_queued_for_deletion() and who.hp > 0:
		TerrainTactics.land(main, who, landing)
	if epoch == main._floor_epoch: _redraw(main)

static func _knock(main, who, force: int):
	var dealt = TerrainTactics.slam_damage_against(who, force)
	_log(main, "%s に %d ダメージ！" % [TerrainTactics._name_of(main, who), dealt], Color.ORANGE)
	who.take_damage(dealt, main.player, ["blunt"])

# A handful of it, on its way.
static func _fly(main, tint: Color, cell: Vector2i, texture = null):
	var lump
	if texture:
		lump = Sprite2D.new()
		lump.texture = texture
	else:
		lump = Polygon2D.new()
		lump.polygon = PackedVector2Array([Vector2(-8, -4), Vector2(-4, -8), Vector2(4, -8), Vector2(8, -4), Vector2(8, 4), Vector2(4, 8), Vector2(-4, 8), Vector2(-8, 4)])
		lump.color = tint
	lump.z_index = 86
	lump.position = main.player.position + Vector2(TILE, TILE) / 2.0
	main.add_child(lump)
	var goal = Vector2(cell) * TILE + Vector2(TILE, TILE) / 2.0
	var tween = lump.create_tween()
	tween.tween_property(lump, "position", goal, clampf(lump.position.distance_to(goal) / 900.0, 0.05, 0.16))
	await tween.finished
	lump.queue_free()

# What becomes of the ground.
static func _lay(main, burden: Dictionary, cell: Vector2i):
	var kind: String = burden.kind
	var there = kind_at(main, cell)
	match kind:
		CORPSE:
			_lay_body(main, burden, cell)
			return
		TRAP:
			main._traps[cell] = {"type": burden.trap, "is_revealed": true}
			return
		ACID:
			main._remove_hazard_visual(cell)
			main._hazards[cell] = Credit.mark(main, burden.data.duplicate())
			main._spawn_hazard_visual(cell, str(burden.data.get("type", "acid_puddle")))
			return
		GAS:
			main._poison_gas_tiles[cell] = Credit.mark(main, burden.data.duplicate())
			return
		STEAM:
			main._steam_tiles[cell] = Credit.mark(main, burden.data.duplicate())
			return
	if kind == FIRE:
		if main._frozen_tiles.has(cell):
			_set_ground(main, cell, C.WATER)
			_log(main, "[炎] 氷が溶けた！", Color.ORANGE)
		else: main.hazard_manager.land_fire(cell)
		return
	# Lava and water in one place: neither is left.
	if there == LAVA or (kind == LAVA and there in [WATER, ICE]):
		_set_ground(main, cell, _under(main, cell))
		_log(main, "溶岩が冷えて固まった。", Color(0.8, 0.75, 0.7))
		main._create_steam(cell)
		return
	if kind == LAVA and there == OIL: main.terrain_features.ignite(cell)
	if there == FIRE and kind != LAVA: _log(main, "火が消えた。", KINDS[kind].tint)
	main._burning_grass.erase(cell)
	main.terrain_features.remove(cell)
	match kind:
		OIL, SHALLOW:
			main.terrain_features.add(cell, kind)
			return
		LAVA: _set_ground(main, cell, C.LAVA)
		WATER: _set_ground(main, cell, C.WATER)
		GRASS: _set_ground(main, cell, C.GRASS)
		ASH: _set_ground(main, cell, C.VOLCANIC_ASH)
		ICE:
			main._map_data[cell.x][cell.y] = C.ICE
			main._frozen_tiles[cell] = {"turns_remaining": 4} # so that fire melts it
	if kind not in [GRASS, ASH]: main._traps.erase(cell)
	if kind in [LAVA, WATER]: _clear_things(main, cell, kind == LAVA)
	if kind == LAVA:
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]: main.hazard_manager.land_fire(cell + step)

# A body goes where a body would: down a hole, or up in the lava.
static func _lay_body(main, burden: Dictionary, cell: Vector2i):
	if main._map_data[cell.x][cell.y] == C.LAVA:
		_log(main, "%sは溶岩に呑まれて消えた。" % name_of(burden), KINDS[LAVA].tint)
		return
	var corpse = main.corpse_manager.lay_fallen(burden.corpse, cell)
	if corpse: main.corpse_manager.settle(corpse)

# A thing of the wilds, as it was, with the rock or the water it is in.
static func _set_down(main, burden: Dictionary, cell: Vector2i):
	var base = int(burden.get("base", -1))
	if base >= 0:
		_set_ground(main, cell, base)
		main._traps.erase(cell)
		_clear_things(main, cell, true)
	var entry = burden.object.duplicate(true)
	entry.merge({"x": cell.x, "y": cell.y, "discovered": true}, true)
	main.world_objects._spawn(entry)
	if main._map_data[cell.x][cell.y] == C.PLANK_FLOOR and WorldObjectDefs.is_solid(entry.kind): # back in a house it is in the way again
		_clear_things(main, cell, true)
		_set_ground(main, cell, C.FURNITURE)

# A torch sets alight what will burn, and stands where nothing does.
static func _light(main, cell: Vector2i, other, damage: int):
	if other != null: _hit(main, TORCH, cell, other, damage)
	if main._is_flammable_tile(cell) and kind_at(main, cell) != SHALLOW:
		main.hazard_manager.land_fire(cell)
	elif other == null:
		var torch = main.TorchScene.instantiate()
		torch.position = (Vector2(cell) + Vector2(0.5, 0.5)) * TILE
		torch.add_to_group("torches")
		main.add_child(torch)

# A wall, a door or a piece of floor. In a hole, lava or water it is the ground
# from then on. Elsewhere it stands, once whoever was there is out of the way.
static func _stand(main, burden: Dictionary, cell: Vector2i, other, damage: int):
	var what = int(burden.cell)
	var fills = main._map_data[cell.x][cell.y] in HOLLOW and not main._frozen_tiles.has(cell)
	if fills or burden.kind == FLOOR:
		if other == null or fills:
			main._burning_grass.erase(cell)
			main.terrain_features.remove(cell)
			_set_ground(main, cell, what if burden.kind == FLOOR else C.FLOOR)
			if fills: _log(main, "%sで埋まり、歩けるようになった。" % name_of(burden), UiPalette.TEXT)
		if other != null: _hit(main, burden.kind, cell, other, damage)
		return
	if other != null: _hit(main, burden.kind, cell, other, damage)
	if is_instance_valid(other) and not other.is_queued_for_deletion() and other.hp > 0 and what in TerrainTactics.SOLID and not _step_aside(main, cell, other):
		_log(main, "%sは砕けて崩れ落ちた。" % name_of(burden), Color.GRAY)
		return
	main._burning_grass.erase(cell)
	main.terrain_features.remove(cell)
	main._traps.erase(cell)
	if main._hazards.erase(cell): main._remove_hazard_visual(cell)
	_set_ground(main, cell, what)
	if burden.get("jammed", false): main._jammed_doors[cell] = true
	if Doors.is_door(what): main._doors[cell] = str(burden.get("door", Doors.WOOD))
	main._update_shadow_cell(cell)
	_clear_things(main, cell, true)

# Things lying there would be out of reach for good: they are washed aside.
static func _clear_things(main, cell: Vector2i, bodies: bool):
	for item in main.get_tree().get_nodes_in_group("items"):
		if not is_instance_valid(item) or item.is_queued_for_deletion() or FallenItems.grid_of(item) != cell: continue
		var aside: Vector2i = main.find_nearest_empty_cell(cell)
		if aside == cell: aside = main.tile_map.local_to_map(main.player.position) # no room anywhere near
		item.position = Vector2(aside) * TILE
	if not bodies: return
	for corpse in main.corpse_manager.corpses.duplicate():
		if is_instance_valid(corpse) and corpse.death_grid == cell: main.corpse_manager.move_aside(corpse)

# What becomes of whoever stands there.
static func _hit(main, kind: String, cell: Vector2i, other, damage: int):
	if Mimic.is_hidden(other): Mimic.reveal(other)
	if other.is_in_group("enemies"): TerrainTactics.notice(other, main)
	var unburnt = KINDS[kind].get("strike") == "fire" and main._is_fire_immune(other)
	if unburnt: _log(main, "%s には炎が効かない。" % TerrainTactics._name_of(main, other), Color.GRAY)
	elif damage > 0:
		_log(main, "%s に %d ダメージ！" % [TerrainTactics._name_of(main, other), damage], Color.ORANGE)
		other.take_damage(damage, main.player, KINDS[kind].elements)
	if not is_instance_valid(other) or other.is_queued_for_deletion() or other.hp <= 0: return
	if kind in [LAVA, FIRE, TORCH] and not unburnt and other.has_method("apply_effect"): other.apply_effect("burn", BURN.duplicate())
	if kind in [GRASS, ASH]: _blind(main, other, KINDS[kind].name)
	var ground = main._map_data[cell.x][cell.y]
	if kind in [OIL, SHALLOW]: main.terrain_features.on_enter(other, cell)
	elif kind == TRAP: main.hazard_manager.trigger_trap(cell, other)
	elif kind == LAVA and ground == C.LAVA: _flood(main, cell, other)
	elif kind == WATER and ground == C.WATER:
		# The great ones keep their feet, as they do when pushed.
		if TerrainTactics.is_key_enemy(other): other.remove_effect("burn")
		else: TerrainTactics.land(main, other, cell)

static func _blind(main, other, with: String):
	if TerrainTactics.is_key_enemy(other):
		_log(main, "%s は%sをものともしない。" % [TerrainTactics._name_of(main, other), with], Color.GRAY)
		return
	if not other.has_method("apply_effect") or not "status_effects" in other: return
	var turns = BLIND_TURNS + 1 # one is spent just before the first turn it spoils
	if other.status_effects.has("blind"): other.status_effects.blind.duration = maxi(turns, int(other.status_effects.blind.get("duration", 0)))
	else: other.apply_effect("blind", {"duration": turns})

# They are in it from then on, and have to walk out by themselves. Around those
# who are never lost to lava, and those who never move, it sets instead.
static func _flood(main, cell: Vector2i, other):
	if "is_flying" in other and other.is_flying: return
	if not _stays_put(other):
		main.InLava.sink(main, other)
		_log(main, "%s の足元が溶岩に沈んだ！" % TerrainTactics._name_of(main, other), KINDS[LAVA].tint)
		return
	_set_ground(main, cell, _under(main, cell))
	_log(main, "溶岩は足元で冷えて固まった。", Color(0.8, 0.75, 0.7))

static func _stays_put(other) -> bool: return TerrainTactics.is_key_enemy(other) or ("ai_type" in other and int(other.ai_type) == TerrainTactics.IMMOBILE_AI)

# Out of a tile that nobody can be on any more. False when there is no way out,
# or for those who do not budge.
static func _step_aside(main, cell: Vector2i, other) -> bool:
	var here: Vector2i = main.tile_map.local_to_map(main.player.position)
	var ways = []
	for y in range(-1, 2):
		for x in range(-1, 2):
			var next = cell + Vector2i(x, y)
			if next == cell or not main._is_walkable(next, "can_swim" in other and other.can_swim) or main._map_data[next.x][next.y] in TerrainTactics.SOLID: continue
			if TerrainTactics.creature_at(main, next, other) == null: ways.append(next)
	if ways.is_empty() or _stays_put(other): return false
	# Away from whoever threw it, and rather straight than aslant.
	ways.sort_custom(func(a, b):
		var far = [a.distance_squared_to(here), b.distance_squared_to(here)]
		return far[0] > far[1] if far[0] != far[1] else a.distance_squared_to(cell) < b.distance_squared_to(cell))
	GridVisualMotion.slide(other, Vector2(ways[0]) * TILE, 0.12)
	TerrainTactics.land(main, other, ways[0])
	return true

static func _log(main, text: String, color: Color): TerrainTactics._log(main, text, color)
