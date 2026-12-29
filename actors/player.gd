extends CharacterBody2D

const PlayerStats = preload("res://actors/player_stats.gd")

const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const DeepWound = preload("res://actors/deep_wound.gd")
const GroundShadow = preload("res://actors/ground_shadow.gd")
const StarBeasts = preload("res://actors/enemy/star_beasts.gd")
const Travel = preload("res://world/travel.gd")

const TILE_SIZE = 32  # 1タイルのサイズ（ピクセル）
const BASE_MAX_HP = 10  # 基本の最大HP
const BASE_MAX_MP = 5   # 基本の最大MP

@onready var camera = get_parent().get_node("Camera2D")  # カメラへの参照
@onready var light = $PointLight2D  # ライトへの参照（シーン内のノード名に合わせる）

# ステータス
var max_hp: int = BASE_MAX_HP
var hp: int = BASE_MAX_HP
# However MP comes or goes, the bar on the screen follows.
var max_mp: int = BASE_MAX_MP:
	set(value):
		max_mp = value
		if PlayerUi: PlayerUi.update_mp(mp, max_mp)
var mp: int = BASE_MAX_MP:
	set(value):
		mp = value
		if PlayerUi: PlayerUi.update_mp(mp, max_mp)
var sprite_offset = Vector2(16, 16) # Offset for centering sprite in tile
var _idle_tween: Tween
var _base_scale: Vector2 = Vector2.ONE
var max_hunger: int = 100
var hunger: int = 100
var _was_starving: bool = false # so the weakness is announced once, however hunger ran out

const HUNGER_WARNING_LEVEL: int = 30
const HUNGER_CRITICAL_LEVEL: int = 10
const HUNGER_DAMAGE_PER_TURN: int = 1
const HUNGER_EVERY: int = 4 # turns between two pangs
var starved_away: int = 0 # HP that hunger has taken so far, to tell it from other harm

const Drowsiness = preload("res://actors/drowsiness.gd")
const Slumber = preload("res://world/slumber.gd")
var drowsiness: int = 0 # 0 to 100, see there
var nodding: int = Drowsiness.NODS_AFTER # turns until one nods off, once it is at its worst
var asleep: String = "" # on what the player is lying asleep just now (Slumber.PLACES)
var slept: int = 0 # turns of this sleep

var strength: int = 1  # 力
var dexterity: int = 1  # 器用さ
var intelligence: int = 1  # 知力
var level: int = 1  # レベル
var gold: int = 0:  # 所持金
	set(value):
		var old_gold = gold
		gold = value
		if old_gold != value:
			_on_gold_changed(old_gold, value)
var exp: int = 0  # 現在の経験値
var exp_to_next_level: int = 10  # 次のレベルまでに必要な経験値
var last_action_id: String = ""
var _pending_action_id: String = ""
var _pending_action_epoch: int = -1

func set_pending_action(action_id: String):
	_pending_action_id = action_id
	var main = get_parent()
	_pending_action_epoch = main._floor_epoch if main and "_floor_epoch" in main else -1

# The way the last step, blow, shot or shove went, as a tile offset; zero = all
# round. Only the turnback statue cares: what lies behind it is not being watched.
var gaze: Vector2i = Vector2i.ZERO

func look_toward(cell: Vector2i):
	var offset = cell - Vector2i((position / 32.0).round())
	if offset != Vector2i.ZERO: gaze = offset

func take_pending_action(fallback: String = "wait") -> String:
	var main = get_parent()
	var valid = not main or not "_floor_epoch" in main or _pending_action_epoch == main._floor_epoch
	var result = _pending_action_id if valid and _pending_action_id != "" else fallback
	_pending_action_id = ""
	return result

func record_action(action_id: String, enemies_visible: bool) -> int:
	if action_id == "": return 0
	var changed = last_action_id != "" and action_id != last_action_id
	last_action_id = action_id
	var gs = get_node_or_null("/root/GameState")
	if not gs or gs.player_class != 0 or not enemies_visible or not changed: return 0
	if action_id.begins_with("disabled:"): return 0
	var restored = mini(1, maxi(0, max_mp - mp))
	if restored > 0:
		mp += restored
		if PlayerUi: PlayerUi.update_mp(mp, max_mp)
		var log_ui = get_node_or_null("/root/LogUI")
		if log_ui: log_ui.add_log("適応力：MP +1", Color.CYAN)
	return restored

var hit_rate: float:
	get:
		return get_raw_hit_rate()
var level_hp_bonus: int = 0 # Extra HP gained from leveling up
var initial_hp_bonus: int = 0 # Bonus from character creation
var level_mp_bonus: int = 0 
var initial_mp_bonus: int = 0
var _base_can_swim: bool = false # Ability to traverse water (Base)
var is_on_water: bool = false # Current terrain status
var is_in_grass: bool = false
var is_on_crystal: bool = false # Standing on crystal floor

var can_swim: bool:
	get:
		if _base_can_swim: return true
		return _check_equipment_effect("can_swim")

# Sees from afar what hides in the grass.
var has_clairvoyance: bool:
	get:
		var gs = get_node_or_null("/root/GameState")
		return _check_equipment_effect("clairvoyance") or gs != null and gs.player_class == 99

var has_knockback: bool:
	get:
		return _check_equipment_effect("knockback")

func is_using_swim_gear() -> bool:
	return _check_equipment_effect("can_swim")



# HP/MP自動回復
var turns_since_damage: int = 0  # ダメージを受けてからのターン数
const REGEN_TURN_THRESHOLD: int = 10  # 回復開始までのターン数
var deep_wound: int = 0 # HP that does not come back by itself; see DeepWound
var deep_wound_told := false
const MP_REGEN_TURN: int = 20 # MP自然回復に必要なターン数
var road_steps: int = 0 # over open country, with no foe in sight
var turn_counter: int = 0
var notoriety: int = 0 # known killings of townsfolk; see NpcCrime
var discovered_reactions: Array[String] = [] # LinkReactions ids made at least once
var link_state: Dictionary = {} # what reactions carry between turns; see LinkEffects

# 装備関連
@onready var equipment_component: Node = $EquipmentComponent

const SkillDatabase = preload("res://skills/skill_database.gd")
const TerrainScoop = preload("res://world/terrain_scoop.gd")
const Remaking = preload("res://world/remaking.gd")
var base_known_skills: Array[String] = []
var known_skills: Array[String] = [] 
# What lies under the keys 1-9, in the order the player wants it. "" is free; a
# skill that is not known just now (its gear is off) keeps its place, unseen.
const SHORTCUT_KEYS := 9
var shortcuts: Array[String] = []
var scooped = {}: # what is being carried about, {} for nothing; see TerrainScoop
	set(value): scooped = TerrainScoop.sound(value)
var skill_goal: String = "" # the skill to grow towards, chosen in the skill menu; see SkillPath
var skill_cooldowns: Dictionary = {}
var ranged_weapon_cooldown: int = 0
var bonus_action_available: bool = false
var ranged_weapon_shots_fired: int = 0
var ammo_inventory: int = 20 # Ammo available for the current floor


func _get_equipment_stats() -> Dictionary:
	return PlayerStats._get_equipment_stats(self)

func _get_hunger_attack_multiplier() -> float:
	return PlayerStats._get_hunger_attack_multiplier(self)

func _get_hunger_defense_multiplier() -> float:
	return PlayerStats._get_hunger_defense_multiplier(self)

# 攻撃力と防御力を計算するプロパティ
var attack_power: int:
	get:
		return PlayerStats.get_attack_power(self)

# 元兵士パッシブ: 闘争本能 (隣接敵1体につき攻撃+40%、最大+120%)
func _get_warrior_instinct_multiplier() -> float:
	return PlayerStats._get_warrior_instinct_multiplier(self)

func get_battle_instinct_state() -> Dictionary:
	return PlayerStats.get_battle_instinct_state(self)

func _count_adjacent_hostiles() -> int:
	if not is_inside_tree():
		return 0
	var tree = get_tree()
	if tree == null:
		return 0
	var pg = Vector2i(position / TILE_SIZE)
	var targets = tree.get_nodes_in_group("enemies") + tree.get_nodes_in_group("npcs")
	var n = 0
	for child in targets:
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not (child is Node2D):
			continue
		if child == self:
			continue
		var friendly = child.is_in_group("allies") or (child.is_in_group("npcs") and not child.is_in_group("enemies"))
		if friendly:
			continue
		if "disguised" in child and child.disguised:
			continue
		if "hp" in child and int(child.hp) <= 0:
			continue
		var eg = Vector2i((child as Node2D).position / TILE_SIZE)
		var d = eg - pg
		if abs(d.x) <= 1 and abs(d.y) <= 1 and (abs(d.x) + abs(d.y) > 0):
			n += 1
	return n

var defense_power: int:
	get:
		return PlayerStats.get_defense_power(self)

var crit_rate: float:
	get:
		return PlayerStats.get_crit_rate(self)

var penetration_rate: float:
	get:
		return PlayerStats.get_penetration_rate(self)

# 命中率の素値(上限クランプ前)。装備・整頓ボーナス込み。
func get_raw_hit_rate() -> float:
	return PlayerStats.get_raw_hit_rate(self)

# 命中超過から変換された貫通ボーナス分(表示用)
func get_overflow_penetration_bonus() -> float:
	return PlayerStats.get_overflow_penetration_bonus(self)

func get_total_strength() -> int:
	return PlayerStats.get_total_strength(self)

func get_total_dexterity() -> int:
	return PlayerStats.get_total_dexterity(self)

func get_total_intelligence() -> int:
	return PlayerStats.get_total_intelligence(self)

func _ready():
	z_index = 10 # Ensure player is drawn above floor/stairs overlays
	add_to_group("player")
	add_to_group("entities")
	
	_load_class_sprite()
	
	# Apply Initial Stats from creation
	var gs = get_node_or_null("/root/GameState")
	if gs:
		strength = gs.initial_str
		dexterity = gs.initial_dex
		intelligence = gs.initial_int
		initial_hp_bonus = gs.initial_hp_bonus
		max_hp = BASE_MAX_HP + initial_hp_bonus
		hp = max_hp
		
		# MP Calculation: Base + Int bonus (e.g. +3 per Int over 1? Or just Int * 3. Let's do simple)
		initial_mp_bonus = 0 # Future expansion
		max_mp = BASE_MAX_MP + (intelligence * 2) 
		mp = max_mp
		
		_base_can_swim = gs.initial_can_swim
		
		# Reset internal level bonuses if any (though this is new game)
		level_hp_bonus = 0
		level_mp_bonus = 0
		
		# Set skills based on class
		base_known_skills = gs.initial_skills.duplicate()
	
	# Initialize skills (no announcement for what the character starts with)
	_check_skill_learning(false)
	_update_known_skills()

	
	_start_idle_animation()
	
	# positionをTILE_SIZEの倍数にスナップさせる
	position = position.snapped(Vector2.ONE * TILE_SIZE)
	
	# 装備の変更を監視
	if equipment_component:
		# Wait for component to initialize if needed or directly access
		# Assuming child _ready runs first
		if equipment_component.equipment_data:
			equipment_component.equipment_data.grid_changed.connect(_on_equipment_grid_changed)
		
		# 初期装備を追加
		add_initial_equipment()
	_dressed = true

var _dressed := false # the starting kit is on

const ItemDatabase = preload("res://items/item_database.gd")

func add_initial_equipment():
	if not equipment_component:
		return
	
	# 初期装備を作成
	var items = ItemDatabase.get_all_items()
	
	# 全クラス共通: ポーション、銀の金平糖、黄金の金平糖、ランダムな指輪
	for item in items:
		if item.id == "potion":
			equipment_component.add_to_bag(item)
		elif item.id == "silver_gummy":
			equipment_component.add_to_bag(item)
		elif item.id == "golden_gummy":
			equipment_component.add_to_bag(item)
	
	# ランダムな指輪を装備（ただの指輪 or 命の指輪）
	var ring_ids = ["ring", "life_ring"]
	var selected_ring_id = ring_ids[randi() % ring_ids.size()]
	for item in items:
		if item.id == selected_ring_id:
			equipment_component.equip_item(item)
			break
	
	# クラス別初期装備
	var gs = get_node_or_null("/root/GameState")
	if gs:
		match gs.player_class:
			0: # Balanced
				# バランスは皮の鎧のみ
				for item in items:
					if item.id == "leather_armor":
						equipment_component.equip_item(item)
						break
			1: # Warrior
				# 鋼の板金鎧を装備
				for item in items:
					if item.id == "plate_armor":
						equipment_component.equip_item(item)
						break
			2: # Rogue
				# 元盗人には弓を装備済みで開始
				for item in items:
					if item.id == "wooden_bow":
						equipment_component.equip_item(item)
						break
				# また、盗賊の外套も装備
				for item in items:
					if item.id == "thief_cloak":
						equipment_component.equip_item(item)
						break
			3: # Mage
				# 星読みには魔導の法衣を装備
				for item in items:
					if item.id == "mage_robe":
						equipment_component.equip_item(item)
						break
			4: # Swimmer
				# 水練着を装備
				for item in items:
					if item.id == "swimsuit":
						equipment_component.equip_item(item)
						break
			99: # Debug
				# 大口短筒
				for item in items:
					if item.id == "magnum":
						equipment_component.equip_item(item)
						break
				# Г字型アイテム
				for item in items:
					if item.id == "ge_claw" or item.id == "mirrored_ge_claw":
						equipment_component.add_to_bag(item)
				# 二重の薬と根付きの薬
				for item in items:
					if item.id == "potion_double":
						equipment_component.add_to_bag(item)
				for item in items:
					if item.id == "potion_root":
						equipment_component.add_to_bag(item)
	
	# 初期スキル: ヒールを追加
	if (not gs or gs.player_class != -1) and not base_known_skills.has("heal"):
		base_known_skills.append("heal")
		_update_known_skills()



# 装備グリッドが変更されたときの処理
signal inventory_bonus_changed(bonus_data)

func _on_equipment_grid_changed():
	
	# 最大HP・最大MPを更新
	var equipment_stats = equipment_component.get_total_stats()
	max_hp = PlayerStats.max_hp_from_gear(self, equipment_stats)
	max_mp = PlayerStats.max_mp_from_gear(self, equipment_stats)
	
	# 現在の数値を新しい最大値に合わせて調整
	hp = min(hp, max_hp)
	mp = min(mp, max_mp)
	
	# UIを更新
	if PlayerUi:
		PlayerUi.update_hp(hp, max_hp)
		PlayerUi.update_mp(mp, max_mp)
	
	# Calculate organization bonus (hit_rate is now derived via get_raw_hit_rate())
	var bonus = get_inventory_bonus_state()
	
	var total_atk = attack_power
	var total_def = defense_power
	var status_msg = bonus.message
	
	inventory_bonus_changed.emit(bonus)
	
	
	if has_node("/root/LogUI") and status_msg != "":
		get_node("/root/LogUI").add_log("装備変更: HP %d, 攻撃 %d, 防御 %d%s" % [max_hp, total_atk, total_def, status_msg], bonus.color)

	_update_known_skills()
	_update_ui_weapon()
	# The starting kit is announced at the end of the first turn instead.
	if _dressed: LinkEffects.announce_new(self)

func get_inventory_bonus_state() -> Dictionary:
	return PlayerStats.get_inventory_bonus_state(self)

const SKILL_LEARNING_REQUIREMENTS = {
	# What some set out with, the others can pick up on the way.
	"heal": {"level": 2, "str": 0, "dex": 0, "int": 4},
	"blank_shot": {"level": 3, "str": 0, "dex": 5, "int": 0},
	"water_gun": {"level": 3, "str": 0, "dex": 6, "int": 0},
	"fireball": {"level": 2, "str": 0, "dex": 0, "int": 8},
	"iceball": {"level": 3, "str": 0, "dex": 0, "int": 10},
	"helm_splitter": {"level": 3, "str": 9, "dex": 0, "int": 0},
	"super_seoi_nage": {"level": 5, "str": 10, "dex": 2, "int": 0},
	"freeze": {"level": 4, "str": 0, "dex": 0, "int": 9},
	"water_escape": {"level": 4, "str": 0, "dex": 0, "int": 9},
	"gale_thrust": {"level": 4, "str": 0, "dex": 9, "int": 0},
	"grass_snipe": {"level": 5, "str": 0, "dex": 10, "int": 0},
	"recall": {"level": 4, "str": 0, "dex": 8, "int": 0},
	"place_swap": {"level": 5, "str": 0, "dex": 9, "int": 0},
	"terrain_scoop": {"level": 4, "str": 0, "dex": 4, "int": 7},
	"pull_vortex": {"level": 4, "str": 0, "dex": 5, "int": 5},
	"rune_mark": {"level": 4, "str": 0, "dex": 0, "int": 10},
	"wall": {"level": 7, "str": 0, "dex": 12, "int": 10},
	"lightning": {"level": 5, "str": 0, "dex": 0, "int": 13},
	"blood_beam": {"level": 6, "str": 12, "dex": 0, "int": 8},
	"teleport": {"level": 6, "str": 0, "dex": 3, "int": 12},
	"cyclone_slash": {"level": 6, "str": 11, "dex": 8, "int": 0},
	"explosion": {"level": 8, "str": 0, "dex": 0, "int": 16},
	"collapse": {"level": 10, "str": 20, "dex": 0, "int": 20},
	"meteor": {"level": 12, "str": 0, "dex": 0, "int": 22}
}

# Remaining growth points use the same unmodified base stats as natural learning.
# Level is shown separately and is not added to the stat shortfall.
func get_nearby_skill_unlocks(max_missing: int = 5, include_learned: bool = false) -> Array:
	var result = []
	var values = {"str": strength, "dex": dexterity, "int": intelligence}
	var labels = {"str": "力", "dex": "技", "int": "知力", "red": "赤", "blue": "青", "yellow": "黄", "purple": "紫"}
	for skill_id in SKILL_LEARNING_REQUIREMENTS:
		if not include_learned and base_known_skills.has(skill_id): continue
		var req = SKILL_LEARNING_REQUIREMENTS[skill_id]
		var missing = 0
		var details = []
		for key in values:
			var deficit = maxi(0, int(req.get(key, 0)) - int(values[key]))
			if deficit > 0:
				missing += deficit
				details.append("%s +%d" % [labels[key], deficit])
		for color in SKILL_COLOR_REQUIREMENTS.get(skill_id, {}):
			var deficit = maxi(0, int(SKILL_COLOR_REQUIREMENTS[skill_id][color]) - get_connector_affinity(color))
			if deficit > 0:
				missing += deficit
				details.append("%s +%d" % [labels[color], deficit])
		if max_missing >= 0 and missing > max_missing: continue
		var skill = SkillDatabase.get_skill_by_id(skill_id)
		result.append({"id": skill_id, "name": skill.get("name", skill_id), "missing": missing,
			"details": details, "required_level": int(req.level), "level_ready": level >= int(req.level)})
	result.sort_custom(func(a, b):
		if a.missing != b.missing: return a.missing < b.missing
		if a.required_level != b.required_level: return a.required_level < b.required_level
		return a.id < b.id)
	return result

func get_nearby_skill_unlocks_text() -> String:
	var lines = []
	for skill in get_nearby_skill_unlocks():
		lines.append("%s — 不足合計 %d\n  %s / 必要Lv.%d%s" % [skill.name, skill.missing,
			"・".join(skill.details) if not skill.details.is_empty() else "能力条件達成",
			skill.required_level, "（レベル不足）" if not skill.level_ready else "（レベル条件達成）"])
	return "\n".join(lines) if not lines.is_empty() else "該当する未習得スキルはありません。"

func _check_skill_learning(announce: bool = true):

	var learned_any = false
	for skill_id in SKILL_LEARNING_REQUIREMENTS.keys():
		if base_known_skills.has(skill_id):
			continue
			
		var req = SKILL_LEARNING_REQUIREMENTS[skill_id]
		# 装備やバフを除いた生ステータスで判定
		if level >= req["level"] and strength >= req["str"] and dexterity >= req["dex"] and intelligence >= req["int"] and meets_skill_color_requirements(skill_id):
			base_known_skills.append(skill_id)
			learned_any = true
			
			var skill_name = skill_id
			var skill_data = SkillDatabase.get_skill_by_id(skill_id)
			if not skill_data.is_empty():
				skill_name = skill_data.get("name", skill_id)
			
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("スキル「%s」を自然に習得した！" % skill_name, Color.CYAN)
			if announce:
				_announce_skill_learned(skill_name, str(skill_data.get("description", "")))
				
	if learned_any:
		_update_known_skills()

func announce_link_reaction(reaction_name: String, effect: String, recipe: String):
	var notice = _get_notice()
	if notice: notice.announce(reaction_name, effect, self, "CONSTELLATION　—　星座を発見", recipe)

func _announce_skill_learned(skill_name: String, description: String):
	var notice = _get_notice()
	if notice: notice.announce(skill_name, description, self)

func _get_notice():
	if not is_inside_tree(): return null
	var root = get_tree().root
	var notice = root.get_node_or_null("SkillLearnedNotice")
	if notice == null:
		notice = preload("res://ui/skill_learned_notice.gd").new()
		notice.name = "SkillLearnedNotice"
		root.add_child(notice)
	return notice

func _update_known_skills():
	known_skills = base_known_skills.duplicate()
	
	if equipment_component and equipment_component.equipment_data:
		for item in equipment_component.equipment_data.items:
			if not item.granted_skills.is_empty():
				for skill_id in item.granted_skills:
					if not known_skills.has(skill_id):
						known_skills.append(skill_id)
						print("Skill granted from equipment: ", skill_id)
	_fill_shortcuts()
	
	# Defer UI update to ensure PlayerUI is ready
	call_deferred("_update_skill_ui")

# Whatever is newly known takes the first free key, then one that is only kept.
func _fill_shortcuts():
	while shortcuts.size() < SHORTCUT_KEYS: shortcuts.append("")
	for skill_id in known_skills:
		if shortcuts.has(skill_id): continue
		var key = _free_key()
		if key < 0: return
		shortcuts[key] = skill_id

func _free_key() -> int:
	var key = shortcuts.find("")
	if key >= 0: return key
	for i in shortcuts.size(): if not known_skills.has(shortcuts[i]): return i
	return -1

# "" for a key with nothing to use under it.
func skill_on_key(key: int) -> String:
	return shortcuts[key] if key >= 0 and key < shortcuts.size() and known_skills.has(shortcuts[key]) else ""

func skills_on_keys() -> Array: return range(SHORTCUT_KEYS).map(skill_on_key)

func swap_shortcuts(from: int, to: int):
	if from == to or from < 0 or to < 0 or from >= shortcuts.size() or to >= shortcuts.size(): return
	var moved = shortcuts[from]
	shortcuts[from] = shortcuts[to]
	shortcuts[to] = moved
	_update_skill_ui()

# From the skill menu, which also holds what has no key yet. What lay there
# moves to a free key, if there is one.
func put_on_key(skill_id: String, key: int):
	if key < 0 or key >= shortcuts.size() or not known_skills.has(skill_id): return
	if shortcuts.has(skill_id):
		swap_shortcuts(shortcuts.find(skill_id), key)
		return
	shortcuts[key] = skill_id
	_fill_shortcuts()
	_update_skill_ui()

func _update_skill_ui():
	var ui = get_node_or_null("/root/PlayerUi")  # Note: PlayerUi not PlayerUI
	if ui:
		if ui.has_method("update_skill_bar"):
			ui.update_skill_bar(skills_on_keys(), skill_cooldowns)
		else:
			print("ERROR: PlayerUi doesn't have update_skill_bar method!")
	else:
		print("ERROR: PlayerUi not found at /root/PlayerUi")

func get_on_hit_effects() -> Array:
	var effects_list = []
	if equipment_component and equipment_component.equipment_data:
		for item in equipment_component.equipment_data.items:
			if not item.effects.is_empty():
				effects_list.append(item.effects)
	return effects_list

func _check_equipment_effect(key: String) -> bool:
	if equipment_component and equipment_component.equipment_data:
		for item in equipment_component.equipment_data.items:
			if item.effects.has(key) and item.effects[key] == true:
				return true
	return false


var _move_tween: Tween

var is_moving: bool = false

func move_to_grid(target_grid: Vector2i, is_auto: bool = false):
	GridVisualMotion.reset(self)
	var target_pos = Vector2(target_grid) * TILE_SIZE
	var diff = target_pos - position
	position = target_pos # Strict Grid Alignment
	
	velocity = Vector2.ZERO
	
	# Visual smoothing
	var sprite = get_node_or_null("Sprite2D")
	if sprite:
		# Kill idle tween during movement
		if _idle_tween and _idle_tween.is_valid():
			_idle_tween.kill()
			
		sprite.position -= diff

		if _move_tween:
			_move_tween.kill()
		_move_tween = create_tween()
		
		is_moving = true
		var anim_time = 0.02 if is_auto else 0.12 # Faster for auto-move, slightly slower for manual bounce
		
		_move_tween.set_parallel(true)
		_move_tween.tween_property(sprite, "position", sprite_offset, anim_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_move_tween.chain().tween_callback(func(): is_moving = false)
		
		if _base_scale.is_zero_approx() or _base_scale == Vector2.ONE:
			_base_scale = sprite.scale
			if _base_scale.is_zero_approx(): _base_scale = Vector2.ONE
			
		# Squash & Stretch walk bounce sequence
		var scale_tween = create_tween()
		if is_auto:
			scale_tween.tween_property(sprite, "scale", _base_scale * Vector2(0.9, 1.1), anim_time * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			scale_tween.tween_property(sprite, "scale", _base_scale, anim_time * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		else:
			var stretch_scale = _base_scale * Vector2(0.82, 1.22)
			var squash_scale = _base_scale * Vector2(1.22, 0.82)
			scale_tween.tween_property(sprite, "scale", stretch_scale, anim_time * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			scale_tween.tween_property(sprite, "scale", squash_scale, anim_time * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			scale_tween.tween_property(sprite, "scale", _base_scale, anim_time * 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			
		scale_tween.tween_callback(_start_idle_animation)
		
	# The light follows the logical tile immediately.

# Deprecated wrapper for non-main callers if any
func move(direction: Vector2):
	var grid = Vector2i((position + (direction * TILE_SIZE)) / TILE_SIZE)
	move_to_grid(grid)



# What dealt the last real hit (a creature's name, or fire/poison ...), for
# the epitaph on the death screen.
var last_damage_cause := ""

func _damage_cause_name(attacker, elements: Array) -> String:
	if is_instance_valid(attacker) and attacker != self:
		if "enemy_name" in attacker and str(attacker.enemy_name) != "": return str(attacker.enemy_name)
	for elem in elements:
		match elem:
			"lava": return "溶岩"
			"fire": return "炎"
			"poison": return "毒"
			"electric": return "雷"
			"ice": return "冷気"
	return ""

func take_damage(amount: int, attacker = null, elements = ["normal"], is_crit: bool = false, pierced: int = 0):
	# Damage calculation is handled by the caller (Main), which accounts for defense & penetration.
	# We just apply the final amount.
	if typeof(elements) == TYPE_STRING:
		elements = [elements]
	if LinkEffects.absorb_electric(self, amount, elements): return
	var land = get_parent()
	if land and "campaign" in land and land.campaign: amount = land.campaign.open_sky.weigh(self, amount, elements)
		
	var multiplier = 1.0
	for elem in elements:
		if elem == "electric":
			if _check_equipment_effect("electric_immune"):
				multiplier = 0.0
			elif _check_equipment_effect("electric_resist"):
				multiplier = 0.5
		elif elem == "fire":
			if _check_equipment_effect("fire_immune"):
				multiplier = 0.0
			elif _check_equipment_effect("fire_resist"):
				multiplier = 0.5
	# Mage passive: always halve fire damage (stacks multiplicatively with gear)
	var gs_passive = get_node_or_null("/root/GameState")
	if gs_passive and gs_passive.player_class == 3 and "fire" in elements and multiplier > 0.0:
		multiplier *= 0.5
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("炎耐性(魔道士)でダメージ半減！", Color(1.0, 0.6, 0.2))
				
	var damage = max(0 if multiplier == 0.0 else 1, int(amount * multiplier))
	# 根付き状態: 受けるダメージを約10%に軽減
	if has_status_effect("rooted") and not status_effects["rooted"].get("heavy", false) and damage > 0:
		damage = max(1, int(round(float(damage) * 0.1)))
	damage = LinkEffects.soak(self, damage)
	if damage > 0:
		var cause = _damage_cause_name(attacker, elements)
		if cause != "": last_damage_cause = cause
	hp -= damage
	if hp <= 0 and LinkEffects.try_molt(self): hp = 1
	DeepWound.deepen(self, mini(pierced, damage))
	
	var main_p = get_parent()
	if main_p and main_p.has_method("_stop_auto_explore"):
		main_p._stop_auto_explore("ダメージを受けたため自動探索を停止しました。")
	
	if damage > 0 and asleep != "" and "campaign" in land and land.campaign: land.campaign.slumber.startle(attacker)
	if has_status_effect("sleep"):
		if randf() < 0.9:
			remove_status_effect("sleep")
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("攻撃を受けて目が覚めた！", Color.GREEN)
		else:
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("攻撃を受けたが眠り続けている...", Color.YELLOW)
	
	# ダメージを受けたので回復カウンターをリセット
	turns_since_damage = 0
	
	print("Player took ", damage, " damage. HP: ", hp, "/", max_hp)
	
	# --- Juicy Hit Feedback ---
	
	GridVisualMotion.reset(self)

	var sprite = get_node_or_null("Sprite2D")
	# 1. Hit Flash modulation (Intense Red HDR flash with safe reset)
	if sprite:
		# Kill any ongoing flash tween to avoid initial color corruption on consecutive hits
		if has_meta("flash_tween"):
			var old_tween = get_meta("flash_tween")
			if old_tween and old_tween.is_valid():
				old_tween.kill()
		
		# Base color dynamically calculated (accounting for grass transparency)
		var base_color = Color(1.0, 1.0, 1.0, 0.6 if is_in_grass else 1.0)
		
		# Set bright red/white hit color immediately
		sprite.modulate = Color(3.5, 0.4, 0.4) if not is_crit else Color(4.5, 0.2, 0.2)
		
		# Tween back to base color safely
		var flash_tween = create_tween()
		set_meta("flash_tween", flash_tween)
		flash_tween.tween_interval(0.04)
		flash_tween.tween_property(sprite, "modulate", base_color, 0.08)

	# Recoil shares ownership of sprite position with movement and attacks.
	if sprite and attacker:
		var recoil_dir = (position - attacker.position).normalized()
		if recoil_dir.is_zero_approx():
			recoil_dir = Vector2.DOWN
		GridVisualMotion.bump(self, recoil_dir, 8.0 if is_crit else 4.0, 0.04, 0.06)

	# 3. Screen shake trigger
	var main_node = get_parent()
	if main_node and main_node.has_method("shake_camera"):
		if is_crit:
			main_node.shake_camera(7.0, 0.22)
		else:
			main_node.shake_camera(3.0, 0.12)

	# 4. Spawn blood sparks particles
	if main_node and main_node.has_method("_spawn_skill_particles"):
		main_node._spawn_skill_particles(position + Vector2(16, 16), "hit_player", 0.4)

	# ---

	# Play Damage Sound
	var sound_file = "res://assets/sounds/damage.mp3"
	if ResourceLoader.exists(sound_file):
		var asp = AudioStreamPlayer.new()
		asp.stream = load(sound_file)
		add_child(asp)
		asp.finished.connect(asp.queue_free)
		asp.play()
	
	# Float Text
	var float_text = load("res://ui/floating_text.tscn").instantiate()
	float_text.position = Vector2(16, -16)
	
	var color = Color(1, 0.2, 0.2)
	if is_crit:
		color = Color(1.0, 0.8, 0.1) # Gold for heavy crit on player
		
	float_text.set_text(str(damage) + (" (会心!)" if is_crit else ""), color, is_crit)
	add_child(float_text)

	if hp <= 0:
		var gs = get_node_or_null("/root/GameState")
		if gs and gs.god_mode:
			hp = 1
			print("God Mode saved you!")
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("God Mode! 耐えた！", Color.MAGENTA)
		else:
			print("Player defeated!")
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("星図は、ここで途切れている。", UiPalette.BAD)
			
			# Disable player processing
			set_process(false)
			set_physics_process(false)
			# The world is paused under the death screen; show the empty bar now.
			if PlayerUi:
				PlayerUi.update_hp(maxi(hp, 0), max_hp)
			
			# Call deferred to avoid physics/logic conflict during frame
			_play_gameover_sound()
			_trigger_game_over.call_deferred()

func _play_gameover_sound():
	var sound_file = "res://assets/sounds/gameover.mp3"
	if ResourceLoader.exists(sound_file):
		var asp = AudioStreamPlayer.new()
		asp.stream = load(sound_file)
		# Add to root so it persists
		get_tree().root.add_child(asp)
		asp.finished.connect(asp.queue_free)
		asp.play()

func _trigger_game_over():
	# The world dims and a short epitaph is shown (ui/death_screen.gd); the
	# player goes back to the title from there.
	var tree = get_tree()
	if tree == null: return
	var main = get_parent()
	if main and main.get("campaign"): main.campaign.heroes.remember(self)
	var screen = preload("res://ui/death_screen.gd").new()
	tree.root.add_child(screen)
	screen.present(self)
	tree.paused = true


# `mends`: medicine and the like, which also closes a deep wound, and that first.
func heal(amount: int, mends: bool = false):
	var old_hp = hp
	if mends: DeepWound.mend(self, amount)
	hp = maxi(hp, mini(hp + amount, max_hp if mends else DeepWound.ceiling(self)))
	var healed = hp - old_hp
	if healed > 0:
		print("Player healed ", healed)
		var float_text = load("res://ui/floating_text.tscn").instantiate()
		float_text.position = Vector2(16, -16)
		float_text.set_text("+" + str(healed), Color(0.3, 1.0, 0.3))
		add_child(float_text)
		
		# Particles
		_spawn_skill_particles(position + Vector2(16, 16), "heal", 0.6)
		
	# UIを更新
	if PlayerUi:
		PlayerUi.update_hp(hp, max_hp)

# 経験値を獲得する
func gain_exp(amount: int):
	exp += amount
	print("* Player gained ", amount, " EXP! Total: ", exp, "/", exp_to_next_level)
	
	# ログにも表示
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("%d EXP獲得！" % amount, Color(0.5, 1.0, 1.0))
	
	
	# レベルアップチェック
	while exp >= exp_to_next_level:
		level_up()

signal growth_choices_finished
var pending_growth_choices: int = 0
var pending_connector_choices: int = 0
var connector_affinity: Dictionary = {"red": 0, "blue": 0, "yellow": 0, "purple": 0}
var _growth_selection = null
const GROWTH_OPTIONS = [
	{"key": "strength", "label": "力 +1", "detail": "物理攻撃を強化。力3ごとに最大HPも上昇。"},
	{"key": "dexterity", "label": "技 +1", "detail": "命中・会心・射撃などを強化。"},
	{"key": "intelligence", "label": "知力 +1", "detail": "魔法を強化。最大MPも2上昇。"}
]

const CONNECTOR_GROWTH_OPTIONS = [
	{"key": "red", "label": "赤 +1", "detail": "赤の接続1本につき攻撃+1。共鳴と混線も強まる。"},
	{"key": "blue", "label": "青 +1", "detail": "青の接続1本につき防御+1。共鳴と混線も強まる。"},
	{"key": "yellow", "label": "黄 +1", "detail": "黄の接続1本につき命中+1%。共鳴と混線も強まる。"},
	{"key": "purple", "label": "紫 +1", "detail": "紫の接続1本につき会心+1%。共鳴と混線も強まる。"}
]
const SKILL_COLOR_REQUIREMENTS = {
	"heal": {"blue": 1}, "blank_shot": {"yellow": 1}, "water_gun": {"blue": 1},
	"fireball": {"red": 1}, "iceball": {"blue": 1, "purple": 1},
	"helm_splitter": {"red": 1}, "super_seoi_nage": {"red": 2, "blue": 1},
	"freeze": {"blue": 2}, "water_escape": {"blue": 1}, "gale_thrust": {"yellow": 2}, "grass_snipe": {"yellow": 2},
	"recall": {"blue": 1, "yellow": 1}, "place_swap": {"yellow": 1, "purple": 1}, "terrain_scoop": {"red": 1, "blue": 1},
	"pull_vortex": {"yellow": 1, "purple": 1}, "rune_mark": {"red": 1, "purple": 1},
	"wall": {"blue": 3, "purple": 1}, "lightning": {"yellow": 2, "purple": 2},
	"blood_beam": {"red": 2, "purple": 2}, "teleport": {"purple": 3, "yellow": 1},
	"cyclone_slash": {"red": 2, "yellow": 2}, "explosion": {"purple": 4, "red": 2},
	"collapse": {"red": 4, "blue": 4}, "meteor": {"purple": 5, "red": 3}
}

func get_connector_affinity(color: String) -> int:
	return maxi(0, int(connector_affinity.get(color, 0)))

func meets_skill_color_requirements(skill_id: String) -> bool:
	var requirements = SKILL_COLOR_REQUIREMENTS.get(skill_id, {})
	for color in requirements:
		if get_connector_affinity(color) < int(requirements[color]): return false
	return true

func has_pending_growth_choices() -> bool:
	return pending_growth_choices > 0 or pending_connector_choices > 0

func is_connector_growth_turn() -> bool:
	return pending_connector_choices > 0 and pending_connector_choices > pending_growth_choices

func get_growth_options() -> Array:
	return CONNECTOR_GROWTH_OPTIONS if is_connector_growth_turn() else GROWTH_OPTIONS

func _finish_growth_choice():
	_refresh_growth_stats()
	_check_skill_learning()
	if is_instance_valid(_growth_selection): _growth_selection.refresh()
	if not has_pending_growth_choices(): growth_choices_finished.emit()

func choose_connector_growth(color: String) -> bool:
	if is_level_up_sound_playing(): return false
	if not is_connector_growth_turn() or not connector_affinity.has(color): return false
	connector_affinity[color] = get_connector_affinity(color) + 1
	pending_connector_choices -= 1
	var log_ui = get_node_or_null("/root/LogUI")
	if log_ui:
		for option in CONNECTOR_GROWTH_OPTIONS:
			if option.key == color: log_ui.add_log("コネクタ成長：%s" % option.label, Color.GOLD)
	_finish_growth_choice()
	return true

func get_skill_color_requirements_text(filter_color: String = "") -> String:
	var names = {"red": "赤", "blue": "青", "yellow": "黄", "purple": "紫"}
	var lines = []
	for skill_id in SKILL_COLOR_REQUIREMENTS:
		if filter_color != "" and not SKILL_COLOR_REQUIREMENTS[skill_id].has(filter_color): continue
		var parts = []
		for color in SKILL_COLOR_REQUIREMENTS[skill_id]:
			parts.append("%s%d" % [names[color], SKILL_COLOR_REQUIREMENTS[skill_id][color]])
		var skill = SkillDatabase.get_skill_by_id(skill_id)
		lines.append("%s：%s" % [skill.get("name", skill_id), "・".join(parts)])
	return "\n".join(lines)

func _refresh_growth_stats():
	var stats = _get_equipment_stats()
	max_hp = BASE_MAX_HP + initial_hp_bonus + level_hp_bonus + stats.max_hp + int((strength + stats.strength) / 3)
	max_mp = BASE_MAX_MP + level_mp_bonus + (intelligence + stats.intelligence) * 2 + stats.max_mp
	hp = max_hp
	deep_wound = 0
	mp = max_mp
	if PlayerUi:
		PlayerUi.update_level(level)
		PlayerUi.update_hp(hp, max_hp)
		PlayerUi.update_mp(mp, max_mp)

func _show_growth_selection():
	if not has_pending_growth_choices() or not is_inside_tree(): return
	if is_instance_valid(_growth_selection): return
	_growth_selection = preload("res://ui/level_growth_selection.gd").new()
	_growth_selection.player = self
	add_child(_growth_selection)

func choose_level_growth(key: String) -> bool:
	if is_level_up_sound_playing(): return false
	if pending_growth_choices <= 0 or is_connector_growth_turn(): return false
	var label = ""
	for option in GROWTH_OPTIONS:
		if option.key == key: label = option.label
	if label == "": return false
	match key:
		"strength": strength += 1
		"dexterity": dexterity += 1
		"intelligence": intelligence += 1
		"hp": level_hp_bonus += 5
		"mp": level_mp_bonus += 3
	pending_growth_choices -= 1
	var log_ui = get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log("成長を選択：%s" % label, Color.GOLD)
	_finish_growth_choice()
	return true

func wait_for_growth_choices():
	while has_pending_growth_choices():
		await growth_choices_finished

# レベルアップ処理
func level_up():
	level += 1
	exp -= exp_to_next_level
	exp_to_next_level = int(exp_to_next_level * 1.5)  # 次のレベルに必要な経験値を1.5倍
	
	# レベルアップで最大HPと最大MPを1ずつ上昇
	level_hp_bonus += 1
	level_mp_bonus += 1

	# Each level grants a player-selected increase, independent of class.
	pending_growth_choices += 1
	pending_connector_choices += 1
	_refresh_growth_stats()
	call_deferred("_show_growth_selection")

	print("Level Up! Now level ", level)
	print("Stats increased! HP: ", max_hp, " MP: ", max_mp, " STR: ", strength, " DEX: ", dexterity, " INT: ", intelligence)
	
	# --- Juicy Level Up Feedback ---

	# 1. Screen Shake
	var main_node = get_parent()
	if main_node and main_node.has_method("shake_camera"):
		main_node.shake_camera(4.0, 0.35)
		
	# 2. Golden Rising sparks
	if main_node and main_node.has_method("_spawn_skill_particles"):
		main_node._spawn_skill_particles(position + Vector2(16, 16), "levelup", 1.2)

	# 3. Gold/Yellow Screen Flash tint Overlay
	var flash_canvas = CanvasLayer.new()
	add_child(flash_canvas)
	var flash_rect = ColorRect.new()
	flash_rect.color = Color(1.0, 0.86, 0.5, 0.2) # A soft warm flash, not a white-out
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_canvas.add_child(flash_rect)
	
	var flash_tween = create_tween()
	flash_tween.tween_property(flash_rect, "color:a", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flash_tween.tween_callback(flash_canvas.queue_free)

	# 4. Large bouncy "LEVEL UP!" float text
	var float_text_scene = load("res://ui/floating_text.tscn")
	if float_text_scene:
		var lvl_up_text = float_text_scene.instantiate()
		lvl_up_text.position = Vector2(16, -16)
		lvl_up_text.set_text("レベルアップ！", Color(0.95, 0.82, 0.45), true) # treated as crit for pop & wiggle
		add_child(lvl_up_text)

	play_level_up_sound()
	_show_growth_selection()

	# ---

	# ログに表示
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("レベルアップ！ Lv.%d：最大HP+1、最大MP+1。上昇させる能力を選択してください。" % level, Color(1.0, 0.8, 0.0))

	# Update UI
	if PlayerUi:
		PlayerUi.update_level(level)
		PlayerUi.update_hp(hp, max_hp)
		PlayerUi.update_mp(mp, max_mp)

	# スキル習得判定
	_check_skill_learning()

# 状態異常
var status_effects: Dictionary = {}
var decay_sleep_timer: int = -1

func apply_status_effect(effect_id: String, duration: int):
	apply_effect(effect_id, {"duration": duration})

func apply_effect(effect_id: String, params: Dictionary = {}):
	if status_effects.has(effect_id):
		# 根付きは重複時にも持続時間を更新（延長）する
		if effect_id == "rooted" and params.has("duration"):
			status_effects[effect_id].duration = params.duration
			status_effects[effect_id].erase("heavy") # roots hold better than weight
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("根付き状態が更新された（残り%dターン）" % params.duration, Color.YELLOW)
		return # 重ねがけ防止
	status_effects[effect_id] = params
	print("Applied status: ", effect_id, " Params: ", params)
	if has_node("/root/LogUI"):
		var effect_name = effect_id
		if effect_id == "paralysis": effect_name = "麻痺"
		elif effect_id == "burn": effect_name = "炎上"
		elif effect_id == "poison": effect_name = "毒"
		elif effect_id == "sleep": effect_name = "睡眠"
		elif effect_id == "rooted": effect_name = "根付き"
		get_node("/root/LogUI").add_log("%s 状態になった！" % effect_name, Color.YELLOW)

func remove_status_effect(effect_id: String):
	remove_effect(effect_id)

func remove_effect(effect_id: String):
	if status_effects.has(effect_id):
		status_effects.erase(effect_id)

func has_status_effect(effect_id: String) -> bool:
	return status_effects.has(effect_id)

func is_paralyzed() -> bool:
	return has_status_effect("paralysis")

func process_status_effects():
	# Burning and poison hurt the player each turn, as they do every creature.
	# Stepping into water puts the flames out.
	if status_effects.has("burn") and is_on_water:
		status_effects.erase("burn")
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("水に浸かって火が消えた。", Color(0.5, 0.8, 1.0))
	for dot_id in ["burn", "poison"]:
		if status_effects.has(dot_id) and hp > 0:
			var dot_damage = maxi(1, int(status_effects[dot_id].get("damage", 1)))
			take_damage(dot_damage, null, ["fire"] if dot_id == "burn" else ["poison"])
	var keys_to_remove = []
	for effect_id in status_effects:
		var effect = status_effects[effect_id]
		effect.duration -= 1
		if effect.duration <= 0:
			keys_to_remove.append(effect_id)
	
	for k in keys_to_remove:
		var ended = status_effects[k]
		status_effects.erase(k)
		print("Status expired: ", k)
		if k == Might.ID:
			if has_node("/root/LogUI"): get_node("/root/LogUI").add_log("怪力が切れ、力が元に戻った。", Color(0.85, 0.75, 0.55))
			continue
		if has_node("/root/LogUI"):
			var effect_name = k
			if k == "paralysis": effect_name = "麻痺"
			elif k == "burn": effect_name = "炎上"
			elif k == "poison": effect_name = "毒"
			elif k == "sleep": effect_name = "睡眠"
			elif k == "rooted": effect_name = "体の重さ" if ended.get("heavy", false) else "根付き"
			get_node("/root/LogUI").add_log("%s が治った！" % effect_name, Color.GREEN)

# ターン終了時の処理（HP自動回復）
# What hunger will take within so many turns, with nothing eaten; 0 while there
# is something left in the stomach.
func starvation_within(turns: int) -> int:
	if hunger > 0: return 0
	return ((turn_counter + turns) / HUNGER_EVERY - turn_counter / HUNGER_EVERY) * HUNGER_DAMAGE_PER_TURN

func on_turn_end(on_the_road := false):
	turn_counter += 1
	# The turn as stomach and mind count it: out on the road only every few steps, -1 between.
	var counted = turn_counter
	if on_the_road:
		road_steps += 1
		counted = road_steps / Travel.STEPS_A_TURN if road_steps % Travel.STEPS_A_TURN == 0 else -1
	
	if decay_sleep_timer > 0:
		decay_sleep_timer -= 1
		if decay_sleep_timer == 0:
			decay_sleep_timer = -1
			apply_status_effect("sleep", 10)
	
	# Process Cooldowns
	var keys_to_remove = []
	for skill_id in skill_cooldowns:
		skill_cooldowns[skill_id] -= 1
		if skill_cooldowns[skill_id] <= 0:
			keys_to_remove.append(skill_id)
			
	for k in keys_to_remove:
		skill_cooldowns.erase(k)
	
	# Ranged Weapon Cooldown
	if ranged_weapon_cooldown > 0:
		ranged_weapon_cooldown -= 1
		if ranged_weapon_cooldown == 0:
			# Reset shots when cooldown ends? 
			# NOTE: If we are using Magazine system, do NOT reset shots on cooldown end unless it acts as 'refresh'.
			# Pistol/Magnum uses explicit reload, but simple bows use cooldown.
			# Let's check item type? Or just assume simple cooldown reset logic applies to non-magazine?
			# Current logic in update_terrain_info resets shots_fired.
			# If player has Magnum (Magazine), cooldown usually only applies AFTER magazine empty?
			# Actually, main.gd sets cooldown when magazine empties.
			# BUT logic says "Reset shots when cooldown ends". This implies AUTO-RELOAD for cooldown weapons.
			# For Magnum, if cooldown ends, shots set to 0 -> Means fully reloaded.
			# Is this desired? "Magazine empty -> Cooldown -> Full Reload".
			# This seems to be the intended mechanic for "Cooldown based reload" vs "Manual Reload".
			# But current Pistol/Magnum has "Manual Reload (R key)" or "Auto cooldown"?
			# item_database says Pistol: "R key to reload". Magnum: "Cooldown 5 turn".
			# So Magnum is auto-reload.
			# We should keep existing logic:
			ranged_weapon_shots_fired = 0
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("遠距離武器が再使用可能になった", Color.CYAN)
	
	_update_ui_weapon()
	_update_skill_ui()
	
	process_status_effects()

	
	# Hunger System
	var stomach = counted
	if asleep != "":
		slept += 1
		stomach = slept / Slumber.EATS if slept % Slumber.EATS == 0 else -1
	if asleep == "inn" and hunger <= 5: stomach = -1 # nobody starves at an inn
	if stomach >= 0 and stomach % HUNGER_EVERY == 0:
		if hunger > 0:
			hunger = max(hunger - 1, 0)
			if hunger == HUNGER_WARNING_LEVEL:
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("お腹がすいてきた...", Color(1.0, 0.9, 0.4))
			elif hunger == HUNGER_CRITICAL_LEVEL:
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("とても空腹だ！何か食べないと...", Color(1.0, 0.6, 0.3))
		elif hunger == 0:
			# Starvation damage
			var hp_before_pang = hp
			take_damage(HUNGER_DAMAGE_PER_TURN)
			starved_away += maxi(0, hp_before_pang - hp)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("空腹で %d ダメージを受けた..." % HUNGER_DAMAGE_PER_TURN, Color(1.0, 0.4, 0.2))
	if hunger <= 0 and not _was_starving and has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("空腹で力が入らない。攻撃力と防御力が下がった。", Color(1.0, 0.4, 0.2))
	_was_starving = hunger <= 0
	Drowsiness.on_turn(self, counted)
	var weary = Drowsiness.holds_back(self)

	# HPが最大でない場合のみ回復処理
	if hp < max_hp:
		turns_since_damage += 1
		
		# 一定ターン経過後に回復開始
		if turns_since_damage >= REGEN_TURN_THRESHOLD and not (weary and turns_since_damage % Drowsiness.SLOWER != 0):
			# 最大HPの5%回復（最低1）
			var regen_amount = max(1, int(max_hp * 0.05))
			var hp_before = hp
			heal(regen_amount)
			if hp > hp_before and asleep == "" and has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("HP回復 +%d" % (hp - hp_before), Color(0.5, 1.0, 0.5))
			if hp >= DeepWound.ceiling(self): DeepWound.tell(self)

	# Swimmer Water Regeneration
	# Class 4 = Swimmer
	# Requirement: Class is Swimmer AND equipped with Swimming Equipment (can_swim is true explicitly from gear) AND is in water
	var gs = get_node_or_null("/root/GameState")
	if gs and gs.player_class == 4 and is_on_water and is_using_swim_gear():
		if hp < max_hp:
			heal(1)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("水の中で傷が癒える... (+1)", Color(0.3, 0.8, 1.0))

	# Crystal Floor MP Regeneration (Regenerate 1 MP every turn on crystal floor)
	if is_on_crystal and mp < max_mp:
		mp_heal(1)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("結晶の魔力でMPが回復した (+1)", Color(0.4, 0.8, 1.0))

	LinkEffects.on_turn_end(self)

	# MP Natural Regeneration
	if mp < max_mp:
		var total_int = intelligence
		var eq_stats = _get_equipment_stats()
		total_int += eq_stats.intelligence
		
		var turns_per_mp = max(3, MP_REGEN_TURN - total_int) * (Drowsiness.SLOWER if weary else 1)
		
		if counted >= 0 and counted % turns_per_mp == 0:
			mp_heal(1)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("MP回復 +1", Color(0.5, 0.5, 1.0))

func update_terrain_info(is_grass: bool, is_water: bool, is_crystal: bool = false):
	var sprite = get_node_or_null("Sprite2D")
	if sprite:
		sprite.modulate.a = 0.6 if is_grass else 1.0
	is_on_water = is_water
	is_in_grass = is_grass
	is_on_crystal = is_crystal

	# Cooldowns processed in on_turn_end now to support waiting.
	

	
	_update_ui_weapon()
	_update_skill_ui()

func _update_ui_weapon():
	if not PlayerUi: return
	
	# Get equipped ranged weapon
	var ranged_weapon = _get_ranged_weapon() 
	if not ranged_weapon:
		PlayerUi.update_weapon_info("", 0, 0, 0)
		if "ammo_label" in PlayerUi and PlayerUi.ammo_label:
			PlayerUi.ammo_label.visible = false
		return
		
	var mag_size = ranged_weapon.effects.get("magazine_size", 0)
	PlayerUi.update_weapon_info(ranged_weapon.name, ranged_weapon_shots_fired, mag_size, ranged_weapon_cooldown)
	
	# Update reserve ammo UI
	PlayerUi.update_ammo(ammo_inventory)
	if PlayerUi.ammo_label:
		PlayerUi.ammo_label.visible = true

func mp_heal(amount: int):
	mp = min(mp + amount, max_mp)
	if PlayerUi:
		PlayerUi.update_mp(mp, max_mp)

func replenish_ammo(amount: int):
	var had = ammo_inventory
	ammo_inventory = amount # Reset/Set to fixed amount per floor as requested
	# Alternatively: ammo_inventory += amount

	# Only worth a line when something was actually restocked.
	if had < amount and has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("弾薬を補充した (予備: %d)" % ammo_inventory, Color(0.6, 1.0, 1.0))
	if PlayerUi:
		PlayerUi.update_ammo(ammo_inventory)
	_update_ui_weapon()

func pickup_item(item_data: BaseItem) -> bool:
	var cramped = equipment_component.bag_data.find_free_space(item_data).x < 0
	if equipment_component.add_to_bag(item_data):
		item_data.auto_pickup_ignored = false
		print("Picked up: ", item_data.name)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log(("鞄を詰め直して %s を拾った" if cramped else "%s を拾った") % item_data.name, Color(0.5, 1.0, 1.0))
		play_pickup_sound()
		# A villager's belongings: the owner may see the theft.
		if VillageLife.is_owned(item_data):
			VillageLife.on_item_taken(get_parent(), item_data)
		return true
	else:
		item_data.auto_pickup_ignored = true
		print("Inventory full!")
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("インベントリがいっぱいで %s を拾えない" % item_data.name, Color(1.0, 0.5, 0.5))
		return false
		

func update_on_grass(is_on_grass: bool):
	var sprite = get_node_or_null("Sprite2D")
	if sprite:
		sprite.modulate.a = 0.6 if is_on_grass else 1.0

signal turn_end_triggered

func trigger_turn_end(action_id: String = ""):
	if action_id != "": set_pending_action(action_id)
	turn_end_triggered.emit()

# Growth accumulators
var _growth_accumulators = {
	"str": 0.0,
	"dex": 0.0,
	"int": 0.0,
	"hp": 0.0
}

func _accumulate_growth(stat: String, amount: float):
	if _growth_accumulators.has(stat):
		_growth_accumulators[stat] += amount

func _get_accumulated_increase(stat: String) -> int:
	if _growth_accumulators.has(stat):
		var val = _growth_accumulators[stat]
		var increase = floor(val)
		if increase > 0:
			_growth_accumulators[stat] -= increase
			return int(increase)
	return 0

func _start_idle_animation():
	var sprite = get_node_or_null("Sprite2D")
	if not sprite: return
	
	if _base_scale.is_zero_approx() or _base_scale == Vector2.ONE:
		_base_scale = sprite.scale
		if _base_scale.is_zero_approx(): _base_scale = Vector2.ONE
	
	if _idle_tween and _idle_tween.is_valid():
		_idle_tween.kill()
		
	_idle_tween = create_tween().set_loops()
	
	# Squash and stretch (subtle breathing animation)
	var squash = _base_scale * Vector2(1.03, 0.97)
	var stretch = _base_scale * Vector2(0.97, 1.03)
	
	_idle_tween.tween_property(sprite, "scale", squash, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_idle_tween.tween_property(sprite, "scale", stretch, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)



# 二重の薬などで影の分身を生成する（main.shadow_clone_manager に委譲）
func _spawn_shadow_clone(duration: int):
	var main_node = get_parent()
	if main_node and main_node.shadow_clone_manager:
		main_node.shadow_clone_manager.spawn_clone(self, duration)


func use_item(item: BaseItem):
	var main_node = get_parent()
	if main_node and main_node.get("_is_on_world_map"):
		if item.id == "scroll_teleport" or item.id == "warp_grass" or item.id == "scroll_mapping" or item.id == "scroll_observation" or item.id == "scroll_return":
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("地図を広げている間は、それは使えない。", Color.GRAY)
			return

	print("Player using item: ", item.name)

	# A star lamp is aimed first; the shot is what takes the turn.
	if item.effects.has("lamp"):
		var game_ui = get_node_or_null("/root/GameUI")
		if main_node.aim_lamp(item) and game_ui and game_ui.is_visible: game_ui.toggle_ui()
		return
	
	# 1. Potion / High Potion
	if item.id == "potion" or item.id == "high_potion":
		heal(item.heal, true)
		hunger = min(hunger + item.restore_hunger, max_hunger)
		_consume_item(item, "回復薬を飲んだ。HPが%d回復した。(おまけで満腹度+3)" % item.heal)
	
	# 1.2. Ether / High Ether (MP recovery)
	elif item.id == "ether" or item.id == "high_ether":
		var old_mp = mp
		mp = min(mp + item.restore_mp, max_mp)
		var recovered = mp - old_mp
		hunger = min(hunger + item.restore_hunger, max_hunger)
		if has_node("/root/LogUI"):
			if recovered > 0:
				get_node("/root/LogUI").add_log("%s を飲んだ。MPが%d回復した。" % [item.name, recovered], Color(0.3, 0.6, 1.0))
			else:
				get_node("/root/LogUI").add_log("%s を飲んだ。しかしMPは既に最大だ。" % item.name, Color(0.6, 0.6, 0.6))
		_consume_item(item, "")
		
	# 1.4. Berry (Hunger recovery from trees)
	elif item.id == "berry":
		var old_hunger = hunger
		hunger = min(hunger + item.restore_hunger, max_hunger)
		var gained = hunger - old_hunger
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("木の実を食べた。空腹が少しおさまった。(満腹度+%d)" % gained, Color(0.7, 0.9, 0.4))
		_consume_item(item, "")

	# 1.5. Gummy family
	elif item.id == "gummy" or item.id == "silver_gummy" or item.id == "golden_gummy":
		var old_hunger = hunger
		hunger = min(hunger + item.restore_hunger, max_hunger)
		var gained = hunger - old_hunger
		
		if item.heal > 0:
			heal(item.heal, true)
			
		if item.id == "golden_gummy":
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("黄金の金平糖を食べた！空腹が完全に満たされ、HPが%d回復した！" % item.heal, Color(1.0, 0.84, 0.0))
		elif item.id == "silver_gummy":
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("銀の金平糖を食べた。空腹がかなりおさまった。(満腹度+%d)" % gained, Color(0.9, 0.9, 0.9))
		else:
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("金平糖を食べた。空腹が少しおさまった。(満腹度+%d)" % gained, Color(1.0, 0.8, 0.6))
		
		_consume_item(item, "")
		
	# 2. Strength Potion
	elif item.id == "potion_str":
		Might.give(self)
		hunger = min(hunger + item.restore_hunger, max_hunger)
		_consume_item(item, "怪力の薬を飲んだ。%dターンの間、力が%d上がる！ (おまけで満腹度+%d)" % [Might.TURNS, Might.STRENGTH, item.restore_hunger])
		
	# 3. Teleport Scroll / Warp Grass
	elif item.id == "scroll_teleport" or item.id == "warp_grass":
		_teleport_randomly()
		_consume_item(item, "空間が歪んだ！テレポートした！")
		
	# 3.5. The way home: like any change of floor, it ends the turn by itself
	elif item.id == "scroll_return":
		if main_node.campaign.may_read_home():
			_take_out(item)
			main_node.campaign.go_home("巻物の灯が広がり、見上げの里へ帰り着いた。")
		
	# 4. Mapping Scroll
	elif item.id == "scroll_mapping":
		var map_node = get_parent()
		if map_node.has_method("reveal_map"):
			map_node.reveal_map()
			_consume_item(item, "頭の中に地図が浮かび上がった！")
		else:
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("しかし、何も起こらなかった。", Color.GRAY)
				
	# 4.5. Observation Scroll
	elif item.id == "scroll_observation":
		var why = Remaking.refusal(main_node)
		if why == "" and Remaking.remake(main_node).is_empty(): why = "しかし、何も起こらなかった。"
		if why == "":
			_consume_item(item, "見えている土地が、地響きとともに別の土地へ変わった！")
		elif has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log(why, Color.GRAY)

	# 5. Poison Mushroom
	elif item.id == "poison_mushroom":
		apply_status_effect("paralysis", 3)
		_consume_item(item, "毒キノコを食べた！体が痺れる！")
		
	# 5.5. Root Potion (根付きの薬)
	elif item.id == "potion_root":
		apply_effect("rooted", {"duration": 5})
		_consume_item(item, "根付きの薬を飲んだ。5ターン動けなくなるが、受けるダメージが激減する。")

	# 5.6. Double Potion (二重の薬)
	elif item.id == "potion_double":
		_spawn_shadow_clone(20)
		_consume_item(item, "二重の薬を飲んだ。影の分身が動き出す！")

	# 6. Generic Consumable (Fallback for newly added items via Editor)
	else:
		var has_effect = false
		var recovered_hp = 0
		var recovered_mp = 0
		var recovered_hunger = 0
		
		if item.heal > 0:
			var old_hp = hp
			heal(item.heal, true)
			recovered_hp = hp - old_hp
			has_effect = true
		if item.restore_mp > 0:
			var old_mp = mp
			mp = min(mp + item.restore_mp, max_mp)
			recovered_mp = mp - old_mp
			has_effect = true
		if item.restore_hunger > 0:
			var old_hunger = hunger
			hunger = min(hunger + item.restore_hunger, max_hunger)
			recovered_hunger = hunger - old_hunger
			has_effect = true
			
		if has_effect:
			var log_parts = []
			if recovered_hp > 0: log_parts.append("HPが%d" % recovered_hp)
			if recovered_mp > 0: log_parts.append("MPが%d" % recovered_mp)
			if recovered_hunger > 0: log_parts.append("満腹度が%d" % recovered_hunger)
			
			var effect_text = "、".join(log_parts) + "回復した。"
			_consume_item(item, "%s を使用した。%s" % [item.name, effect_text])
		else:
			print("Cannot use this item")
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("%s は使えない。" % item.name, Color.GRAY)

# Out of the bag, or else from what is worn.
func _take_out(item) -> bool:
	return equipment_component.bag_data.remove_item(item) or equipment_component.equipment_data.remove_item(item)

func _consume_item(item, log_msg):
	set_pending_action("item:" + item.id)
	if _take_out(item):
		print("Used ", item.name)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log(log_msg, Color(0.5, 1.0, 0.5))
		trigger_turn_end()

func _teleport_randomly():
	var map_node = get_parent()
	if map_node.has_method("get_random_floor_position"):
		var pos = map_node.get_random_floor_position()
		if pos != Vector2.ZERO:
			# Particles at old position
			_spawn_skill_particles(position + Vector2(16, 16), "ice", 0.3)
			
			position = pos
			
			# Particles at new position
			_spawn_skill_particles(position + Vector2(16, 16), "ice", 0.5)
			
			# Camera update is automatic in process
			# Update FOV?
			if map_node.has_method("_calculate_fov"):
				map_node._calculate_fov()
				map_node._draw_map()

# --- Sprite & Animation Handling ---
var _anim_timer: float = 0.0
const ANIM_SPEED: float = 0.2 # 0.2s per frame



func _load_class_sprite():
	var gs = get_node_or_null("/root/GameState")
	if not gs: return
	
	var sprite = get_node_or_null("Sprite2D")
	if not sprite: return
	
	# Default offset
	sprite_offset = Vector2(16, 16)
	
	# Class-specific colors for hero @
	var hero_color = Color(1.0, 0.95, 0.70, 1.0)
	match gs.player_class:
		1: hero_color = Color(0.95, 0.85, 0.60, 1.0) # Warrior: Gold-bronze
		2: hero_color = Color(0.60, 0.95, 0.75, 1.0) # Rogue: Emerald-mint
		3: hero_color = Color(0.75, 0.75, 1.0, 1.0)  # Mage: Arcane blue
		4: hero_color = Color(0.50, 0.90, 1.0, 1.0)  # Swimmer: Aqua
		_: hero_color = Color(1.0, 0.95, 0.70, 1.0)
		
	sprite.texture = AsciiArtGenerator.create_ascii_sprite("@", hero_color, true)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	# A look the player drew themselves replaces the "@".
	var custom_look := PlayerAppearance.load_texture()
	var look_scale := 1.0
	if custom_look:
		sprite.texture = custom_look
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Any resolution fills exactly one tile; finer drawings show detail when zoomed.
		look_scale = PlayerAppearance.map_scale(custom_look)
	sprite.modulate = Color.WHITE
	sprite.position = sprite_offset
	sprite.scale = Vector2.ONE * look_scale
	_base_scale = sprite.scale # Walk squash/stretch is relative to this.
	GroundShadow.under(sprite)
	sprite.hframes = 1
	sprite.vframes = 1
	sprite.frame = 0
	_use_sheet_anim = false
	_start_idle_animation()
	return

	
	var texture_path = ""
	var is_sheet = false
	
	match gs.player_class:
		0: # Balanced (Default)
			# texture_path = "res://assets/player.png" 
			is_sheet = false
		1: # Warrior
			texture_path = "res://assets/warrior.png"
			is_sheet = false
		2: # Rogue
			texture_path = "res://assets/rogue.png"
			is_sheet = false
		3: # Mage
			texture_path = "res://assets/mage.png"
			is_sheet = false
		4: # Swimmer
			texture_path = "res://assets/swimmer.png"
			is_sheet = false
			
	if texture_path != "":
		var tex = load(texture_path)
		if tex:
			sprite.texture = tex
			# Reset basic properties
			sprite.modulate = Color.WHITE
			sprite.position = Vector2(16, 16)
			sprite.hframes = 1
			sprite.vframes = 1
			sprite.frame = 0
			
			# Calculate scale based on texture size to fit within 32x32
			var texture_size = tex.get_size()
			var max_dim = max(texture_size.x, texture_size.y)
			var target_size = 32.0
			
			var scale_factor = target_size / max_dim
			scale_factor *= 1.2 # Fill tile nicely
			
			# Class specifics overrides
			# Class specifics overrides
			if gs.player_class == 1: # Warrior
				pass # Warrior size is fine
			elif gs.player_class == 3: # Mage
				scale_factor *= 1.5 
			else:
				# Rogue(2), Swimmer(4) - boost size
				scale_factor *= 1.8 
			
			sprite.scale = Vector2(scale_factor, scale_factor)
			sprite_offset = Vector2(16, 16)
			sprite.position = sprite_offset
			
			# Use breathing animation for everyone since they are single sprites now
			_use_sheet_anim = false
			_start_idle_animation()

func _create_ascii_sprite(ch: String, fg_color: Color) -> Texture2D:
	var img = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bitmap = _get_ascii_bitmap(ch)
	var scale = 4
	var origin = Vector2i(6, 2)
	for y in range(bitmap.size()):
		for x in range(bitmap[y].length()):
			if bitmap[y].substr(x, 1) == "#":
				for dx in range(scale):
					for dy in range(scale):
						img.set_pixel(origin.x + x * scale + dx, origin.y + y * scale + dy, fg_color)
	return ImageTexture.create_from_image(img)

func _get_ascii_bitmap(ch: String) -> Array:
	match ch:
		"@":
			return [" ### ", "#...#", "#.###", "#.#.#", "#.###", "#....", " ####"]
		_:
			return [" ### ", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"]

var _use_sheet_anim = false

func _process(delta):
	# Sync camera to player position (smoothly handled by Camera2D smoothing)
	if camera:
		camera.position = position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		var targeting = get_parent().get("target_manager")
		if targeting and targeting.view_center != null and get_parent()._is_on_world_map: camera.position = targeting.view_center
		
	# Animation Update
	if _use_sheet_anim:
		_anim_timer += delta
		if _anim_timer >= ANIM_SPEED:
			_anim_timer = 0.0
			var sprite = get_node_or_null("Sprite2D")
			if sprite:
				sprite.frame = (sprite.frame + 1) % sprite.hframes


func _unhandled_input(event):
	var main_node = get_parent()
	if main_node and main_node.get("_is_on_world_map"):
		return
		
	if event is InputEventKey and event.pressed and not event.is_echo():
		# Only the top-row number keys 1-9 use the shortcuts.
		# Exclude numpad keys so numpad movement works on Web exports.
		var is_top_row_number: bool = event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9
		if is_top_row_number and event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var idx = event.keycode - KEY_1
			if skill_on_key(idx) != "":
				use_skill(skill_on_key(idx))
			else:
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("そのスロットにスキルはありません。", Color.GRAY)

# F Key handling is now in main.gd to support targeting mode

func use_skill_by_id(skill_id: String):
	use_skill(skill_id)

func use_skill(skill_id: String):
	var main_node = get_parent()
	if main_node and main_node.get("_is_on_world_map"):
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("地図を広げている間はスキルを使えない。", Color.GRAY)
		return

	if not known_skills.has(skill_id):
		print("Unknown skill or not learned: ", skill_id)
		return

	if skill_id in StarBeasts.eaten_names(main_node):
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("その技の名は、名喰いに食べられている。倒せば戻る。", Color.GRAY)
		return

	# Cooldown Check
	if skill_cooldowns.has(skill_id) and skill_cooldowns[skill_id] > 0:
		var turns = skill_cooldowns[skill_id]
		print("Skill on cooldown: ", skill_id, " Turns: ", turns)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s はまだ使えない (あと%dターン)" % [SkillDatabase.get_skill_by_id(skill_id).name, turns], Color.GRAY)
		return

	var skill = TerrainScoop.stage(self, SkillDatabase.get_skill_by_id(skill_id))
	if skill.is_empty(): return
	
	if LinkEffects.blood_price(self, skill.mp_cost, skill.get("hp_cost", 0)) < 0:
		print("Not enough MP")
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("MPが足りない！", Color.RED)
		return

	var hp_cost = skill.get("hp_cost", 0)
	if hp_cost > 0 and hp <= hp_cost:
		print("Not enough HP for skill")
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("これ以上HPがない！御衰えだ。", Color.RED)
		return

	# Water-only skill gate (e.g. 水鉄砲)
	if skill.get("requires_water", false) and not is_on_water:
		print("Skill requires water: ", skill_id)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("水中でないと使えない！", Color.CYAN)
		return

	print("Player preparing skill: ", skill.name)
	
	match skill.type:
		SkillDatabase.SKILL_TYPE_SELF:
			_execute_self_skill(skill)
		SkillDatabase.SKILL_TYPE_DIRECTION, SkillDatabase.SKILL_TYPE_TARGET_ENEMY, SkillDatabase.SKILL_TYPE_POINT:
			var main = get_tree().current_scene
			# Search for main scene in case player is instantiated deeper
			if not main.has_method("start_skill_targeting"):
				main = get_node("/root/Main") # Try direct root access if standard fails
			
			if main and main.has_method("start_skill_targeting"):
				main.start_skill_targeting(skill)
			else:
				print("Cannot find main scene for targeting")
		_:
			print("Unknown skill type")

func _execute_self_skill(skill):
	# Apply effects
	if skill.id == "heal":
		var base_heal = skill.get("heal_amount", 8)
		var final_heal = base_heal
		if skill.get("is_magic", false):
			final_heal += intelligence
			
		heal(final_heal)
		# 影の行動記録（回復スキル）
		var _mn = get_parent()
		if _mn and _mn.shadow_clone_manager:
			_mn.shadow_clone_manager.record(self, {"type": "heal", "amount": final_heal})
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s を唱えた。(+%d回復)" % [skill.name, final_heal], Color.CYAN)
	elif skill.id == "teleport":
		# 根付き状態ではテレポート（移動系スキル）を使えない
		if has_status_effect("rooted"):
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("根付いてテレポートできない！", Color.YELLOW)
			return
		_teleport_randomly()
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s を唱えた。空間が歪む！" % skill.name, Color.PURPLE)
	elif skill.id == "recall":
		var main = get_parent()
		if not main.campaign.arts.cast(skill, main.tile_map.local_to_map(position)): return
	elif skill.id == "cyclone_slash":
		var main = get_tree().current_scene
		if not main.has_method("_execute_cyclone_slash"):
			main = get_node("/root/Main")
		if main and main.has_method("_execute_cyclone_slash"):
			main._execute_cyclone_slash(skill)
			on_skill_executed(skill, false)
			return
	elif skill.id == "acid_puddle":
		var main = get_tree().current_scene
		if not main.has_method("create_hazard"):
			main = get_node("/root/Main")
		if main and main.has_method("create_hazard"):
			for x in range(-1, 2):
				for y in range(-1, 2):
					if x == 0 and y == 0: continue
					var offset = Vector2(x, y) * TILE_SIZE
					main.create_hazard("acid_puddle", position + offset)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("周囲に酸の沼を作り出した！", Color.GREEN_YELLOW)
				
	on_skill_executed(skill)

func on_skill_executed(skill, auto_end_turn: bool = true):
	set_pending_action("skill:" + str(skill.id))
	LinkEffects.pay_mp(self, skill.mp_cost)
	LinkEffects.on_skill_used(self, skill)
	
	# Set Cooldown
	var cd = skill.get("cooldown", 0)
	if cd > 0:
		skill_cooldowns[skill["id"]] = cd
		
	if PlayerUi:
		PlayerUi.update_mp(mp, max_mp)
	
	_update_skill_ui()
	
	if auto_end_turn:
		trigger_turn_end()

func _get_ranged_weapon() -> BaseItem:
	var candidates = []
	if equipment_component and equipment_component.equipment_data:
		for item in equipment_component.equipment_data.items:
			if item.effects.has("is_ranged") and item.effects["is_ranged"] == true:
				candidates.append(item)
	
	if candidates.is_empty():
		return null
		
	# Sort candidates: Top-Left first (Ascending Y, then Ascending X)
	candidates.sort_custom(func(a, b):
		if a.grid_position.y != b.grid_position.y:
			return a.grid_position.y < b.grid_position.y
		return a.grid_position.x < b.grid_position.x
	)
	
	return candidates[0]


func apply_debug_upgrade():
	var gs = get_node_or_null("/root/GameState")
	if gs:
		gs.set_class_stats(99) # Debug Class
		
		# Re-apply stats
		strength = gs.initial_str
		dexterity = gs.initial_dex
		intelligence = gs.initial_int
		initial_hp_bonus = gs.initial_hp_bonus
		
		# Recalculate caps
		level_hp_bonus = 0
		level_mp_bonus = 0
		
		var equipment_stats = _get_equipment_stats()
		max_hp = BASE_MAX_HP + initial_hp_bonus + 0 # Neutralize level bonuses
		hp = max_hp
		deep_wound = 0
		
		# MP Calculation matching _ready logic
		max_mp = BASE_MAX_MP + (intelligence * 2)
		mp = max_mp
		
		_base_can_swim = gs.initial_can_swim
		base_known_skills = gs.initial_skills.duplicate()
		shortcuts.clear()
		_update_known_skills()
		_load_class_sprite()
		
		# Update UI
		if PlayerUi:
			PlayerUi.update_hp(hp, max_hp)
			PlayerUi.update_mp(mp, max_mp)
			PlayerUi.update_level(level)
		
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("デバッグモードが有効になりました！神の如き強さを得た。", Color.CYAN)


func _spawn_skill_particles(pos: Vector2, particle_type: String, duration: float = 0.5):
	var particles = CPUParticles2D.new()
	# Relative to player if we add to player, but better to add to parent (World)
	particles.position = pos
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.8
	particles.amount = 25
	particles.lifetime = duration
	
	match particle_type:
		"fire":
			particles.color = Color(1, 0.4, 0, 1)
			particles.spread = 180.0
			particles.gravity = Vector2(0, -60)
			particles.initial_velocity_min = 40.0
			particles.initial_velocity_max = 80.0
			particles.scale_amount_min = 3.0
			particles.scale_amount_max = 6.0
		"lightning":
			particles.color = Color(1, 1, 0.5, 1)
			particles.amount = 30
			particles.spread = 180.0
			particles.initial_velocity_min = 100.0
			particles.initial_velocity_max = 150.0
		"ice":
			particles.color = Color(0.7, 1.0, 1.0, 1)
			particles.amount = 20
			particles.gravity = Vector2(0, 40)
			particles.initial_velocity_min = 20.0
			particles.initial_velocity_max = 50.0
		"heal":
			particles.color = Color(0.6, 1.0, 0.6, 1)
			particles.amount = 40
			particles.spread = 180.0
			particles.gravity = Vector2(0, -30)
			particles.initial_velocity_min = 30.0
			particles.initial_velocity_max = 60.0
			particles.explosiveness = 0.5
		"blood":
			particles.color = Color(0.8, 0.0, 0.1, 1)
			particles.amount = 35
			particles.spread = 160.0
			particles.gravity = Vector2(0, 60)
			particles.initial_velocity_min = 50.0
			particles.initial_velocity_max = 100.0
			particles.scale_amount_min = 2.0
			particles.scale_amount_max = 5.0
			particles.explosiveness = 0.9
	
	if get_parent():
		get_parent().add_child(particles)
	else:
		add_child(particles)
		
	get_tree().create_timer(duration + 0.5).timeout.connect(particles.queue_free)

var _coin_sound_stream: AudioStream = null
var _coin_loss_sound_stream: AudioStream = null
var _fall_sound_stream: AudioStream = null

func _on_gold_changed(old_gold: int, new_gold: int):
	# UIの自動更新
	var player_ui = get_node_or_null("/root/PlayerUi")
	if player_ui and player_ui.has_method("update_gold"):
		player_ui.update_gold(new_gold)
		
	# シーン準備完了後の変化のみ音を鳴らす (ロード時の発火防止)
	if is_node_ready():
		if new_gold > old_gold:
			_play_coin_sound()
		elif new_gold < old_gold:
			_play_coin_loss_sound()

func _play_coin_sound():
	if _coin_sound_stream == null:
		_coin_sound_stream = _create_coin_sound()
	_play_generated_stream(_coin_sound_stream)

func _play_coin_loss_sound():
	if _coin_loss_sound_stream == null:
		_coin_loss_sound_stream = _create_coin_loss_sound()
	_play_generated_stream(_coin_loss_sound_stream)

func _play_generated_stream(stream: AudioStream):
	if stream:
		var asp = AudioStreamPlayer.new()
		asp.stream = stream
		# Playerが消滅した際にも途切れないように、親ノードかルートに追加する
		var main_node = get_parent()
		if main_node:
			main_node.add_child(asp)
		else:
			get_tree().root.add_child(asp)
		asp.finished.connect(asp.queue_free)
		asp.play()

func _create_coin_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.25
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)

	var freq1 = 987.77  # B5
	var freq2 = 1318.51 # E6
	var switch_sample = int(mix_rate * 0.07)

	var phase = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var freq = freq1 if i < switch_sample else freq2
		phase += 2.0 * PI * freq / mix_rate
		
		var envelope = exp(-t * 9.0)
		var sample_val = sin(phase) * envelope
		
		var int_val = int(sample_val * 24000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF

	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

func _create_coin_loss_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.2
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)

	var phase = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var freq = 600.0 - (float(i) / num_samples) * 380.0
		phase += 2.0 * PI * freq / mix_rate
		
		var envelope = exp(-t * 12.0)
		var sample_val = sin(phase) * envelope
		
		var int_val = int(sample_val * 20000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF

	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

func play_fall_sound():
	if _fall_sound_stream == null:
		_fall_sound_stream = _create_fall_sound()
	_play_generated_stream(_fall_sound_stream)

func _create_fall_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.5
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)

	var phase = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var sample_val = 0.0
		
		if t < 0.3:
			# falling part: slide pitch down rapidly (from 900Hz to 150Hz)
			var freq = 900.0 - (t / 0.3) * 750.0
			phase += 2.0 * PI * freq / mix_rate
			var envelope = 1.0 - (t / 0.3)
			sample_val = sin(phase) * envelope * 0.4
		else:
			# landing part: heavy thud noise (combination of low sine and random noise)
			var t_thud = t - 0.3
			var thud_dur = 0.2
			var freq = 80.0 * exp(-t_thud * 15.0) # decay frequency
			phase += 2.0 * PI * freq / mix_rate
			var noise = randf_range(-1.0, 1.0)
			var envelope = exp(-t_thud * 10.0)
			sample_val = (sin(phase) * 0.7 + noise * 0.3) * envelope * 0.6
		
		var int_val = int(sample_val * 24000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF

	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

var _level_up_sound_stream: AudioStream = null
var _level_up_audio_players: Array[AudioStreamPlayer] = []
signal level_up_audio_finished

func is_level_up_sound_playing() -> bool:
	return not _level_up_audio_players.is_empty()

func _on_level_up_audio_finished(audio: AudioStreamPlayer):
	_level_up_audio_players.erase(audio)
	audio.queue_free()
	if not is_level_up_sound_playing():
		if is_instance_valid(_growth_selection) and not _growth_selection.is_queued_for_deletion():
			_growth_selection.refresh()
		level_up_audio_finished.emit()
var _pickup_sound_stream: AudioStream = null
var _door_open_sound_stream: AudioStream = null
var _door_close_sound_stream: AudioStream = null
var _lockpick_sound_stream: AudioStream = null
var _reload_sound_stream: AudioStream = null

func play_level_up_sound():
	if _level_up_sound_stream == null:
		_level_up_sound_stream = _create_level_up_sound()
	var audio = AudioStreamPlayer.new()
	audio.stream = _level_up_sound_stream
	# Growth selection pauses the game, but its sound must finish normally.
	audio.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(audio)
	_level_up_audio_players.append(audio)
	audio.finished.connect(_on_level_up_audio_finished.bind(audio))
	audio.play()

func play_pickup_sound():
	if _pickup_sound_stream == null:
		_pickup_sound_stream = _create_pickup_sound()
	_play_generated_stream(_pickup_sound_stream)

func play_door_open_sound():
	if _door_open_sound_stream == null:
		_door_open_sound_stream = _create_door_open_sound()
	_play_generated_stream(_door_open_sound_stream)

func play_door_close_sound():
	if _door_close_sound_stream == null:
		_door_close_sound_stream = _create_door_close_sound()
	_play_generated_stream(_door_close_sound_stream)

func play_lockpick_sound():
	if _lockpick_sound_stream == null:
		_lockpick_sound_stream = _create_lockpick_sound()
	_play_generated_stream(_lockpick_sound_stream)

func play_reload_sound():
	if _reload_sound_stream == null:
		_reload_sound_stream = _create_reload_sound()
	_play_generated_stream(_reload_sound_stream)

func _create_level_up_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.6
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	
	var switch1 = int(mix_rate * 0.1)
	var switch2 = int(mix_rate * 0.2)
	var switch3 = int(mix_rate * 0.3)
	
	var phase = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var freq = 523.25 # C5
		if i >= switch3:
			freq = 1046.50 # C6
		elif i >= switch2:
			freq = 783.99 # G5
		elif i >= switch1:
			freq = 659.25 # E5
			
		phase += 2.0 * PI * freq / mix_rate
		
		# Envelope
		var envelope = 1.0
		if i >= switch3:
			var t_final = t - 0.3
			envelope = exp(-t_final * 5.0)
		else:
			envelope = 0.7
			
		# Chiptune feel: square wave
		var sample_val = 1.0 if sin(phase) >= 0.0 else -1.0
		sample_val *= envelope * 0.2
		
		var int_val = int(sample_val * 16000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF
		
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

func _create_pickup_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.12
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	
	var phase = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var freq = 800.0 + (t / duration) * 800.0
		phase += 2.0 * PI * freq / mix_rate
		
		var envelope = exp(-t * 15.0)
		var sample_val = sin(phase) * envelope * 0.3
		
		var int_val = int(sample_val * 20000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF
		
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

func _create_door_open_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.35
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	
	var phase = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var freq = 120.0 + sin(t * 80.0) * 30.0 + randf_range(-10.0, 10.0)
		phase += 2.0 * PI * freq / mix_rate
		
		var envelope = 1.0
		if t < 0.05:
			envelope = t / 0.05
		else:
			envelope = 1.0 - ((t - 0.05) / 0.3)
			
		var sample_val = sin(phase) * envelope * 0.2
		
		var int_val = int(sample_val * 18000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF
		
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

func _create_door_close_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.15
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	
	var phase = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var freq = 150.0 * exp(-t * 20.0)
		phase += 2.0 * PI * freq / mix_rate
		
		var envelope = exp(-t * 25.0)
		var noise = randf_range(-1.0, 1.0)
		var sample_val = (sin(phase) * 0.6 + noise * 0.4) * envelope * 0.4
		
		var int_val = int(sample_val * 20000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF
		
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

func _create_lockpick_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.25
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	
	var click2_start = int(mix_rate * 0.12)
	
	var phase1 = 0.0
	var phase2 = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var sample_val = 0.0
		
		if i < click2_start:
			phase1 += 2.0 * PI * 2200.0 / mix_rate
			var env1 = exp(-t * 60.0)
			sample_val = sin(phase1) * env1 * 0.25
		else:
			var t2 = t - 0.12
			phase2 += 2.0 * PI * 1800.0 / mix_rate
			var env2 = exp(-t2 * 60.0)
			sample_val = sin(phase2) * env2 * 0.25
			
		var int_val = int(sample_val * 16000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF
		
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream

func _create_reload_sound() -> AudioStream:
	var mix_rate = 44100
	var duration = 0.3
	var num_samples = int(mix_rate * duration)
	var data = PackedByteArray()
	data.resize(num_samples * 2)
	
	var step2_start = int(mix_rate * 0.15)
	
	var phase1 = 0.0
	var phase2 = 0.0
	for i in range(num_samples):
		var t = float(i) / mix_rate
		var sample_val = 0.0
		
		if i < step2_start:
			phase1 += 2.0 * PI * 300.0 / mix_rate
			var env = exp(-t * 40.0)
			var noise = randf_range(-1.0, 1.0)
			sample_val = (sin(phase1) * 0.5 + noise * 0.5) * env * 0.3
		else:
			var t2 = t - 0.15
			phase2 += 2.0 * PI * 1000.0 / mix_rate
			var env = exp(-t2 * 60.0)
			var noise = randf_range(-1.0, 1.0)
			sample_val = (sin(phase2) * 0.7 + noise * 0.3) * env * 0.3
			
		var int_val = int(sample_val * 16000.0)
		int_val = clamp(int_val, -32768, 32767)
		
		var idx = i * 2
		data[idx] = int_val & 0xFF
		data[idx + 1] = (int_val >> 8) & 0xFF
		
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	return stream
