class_name ItemDatabase
extends RefCounted

const ITEM_DATA_DIR = "res://items/data"

# Hardcoded list of item resource files.
# IMPORTANT: DirAccess.open() does NOT work in exported builds (PCK files don't support
# directory listing), so we must enumerate .tres files explicitly here.
const ITEM_RESOURCE_FILES = [
	"butchered_meat.tres",
	"prime_meat.tres",
	"bat_ear.tres",
	"berry.tres",
	"cross_shield.tres",
	"ember_sac.tres",
	"ether.tres",
	"fire_staff.tres",
	"fire_sword.tres",
	"ge_claw.tres",
	"goblin_arm.tres",
	"golden_gummy.tres",
	"gummy.tres",
	"high_ether.tres",
	"high_potion.tres",
	"hunter_ring.tres",
	"ice_staff.tres",
	"kuragen_tentacle.tres",
	"l_armor.tres",
	"lamp_bridge.tres",
	"lamp_forget.tres",
	"lamp_lure.tres",
	"lamp_survey.tres",
	"lamp_weight.tres",
	"leather_armor.tres",
	"life_ring.tres",
	"long_sword.tres",
	"mage_robe.tres",
	"magnum.tres",
	"mantis_sickle.tres",
	"minotaur_horn.tres",
	"mirrored_ge_claw.tres",
	"pistol.tres",
	"plate_armor.tres",
	"potion_double.tres",
	"potion_root.tres",
	"potion_str.tres",
	"potion.tres",
	"ring.tres",
	"round_shield.tres",
	"rusty_sword.tres",
	"scroll_mapping.tres",
	"scroll_observation.tres",
	"scroll_return.tres",
	"scroll_teleport.tres",
	"silver_gummy.tres",
	"slime_leg.tres",
	"spark_core.tres",
	"spider_leg.tres",
	"swimsuit.tres",
	"thief_cloak.tres",
	"thunder_staff.tres",
	"warp_grass.tres",
	"wooden_bow.tres",
	"zakomushi_shell.tres"
]

static func get_all_items() -> Array[BaseItem]:
	var resource_items = _load_items_from_resources()
	
	# Failsafe: if 'berry' was not loaded from resources, append it from fallback list
	var has_berry = false
	for item in resource_items:
		if item.id == "berry":
			has_berry = true
			break
	if not has_berry:
		var fallback_items = _get_fallback_items()
		for item in fallback_items:
			if item.id == "berry":
				resource_items.append(item)
				break
				
	if not resource_items.is_empty():
		return resource_items
	return _get_fallback_items()

# Loaded once and never handed out directly: without this cache every lookup
# re-parsed all item files, because nothing else kept the originals alive.
static var _resource_cache: Array[BaseItem] = []

static func _get_item_resources() -> Array[BaseItem]:
	if _resource_cache.is_empty():
		# Use hardcoded list instead of DirAccess (DirAccess doesn't work in exported builds)
		for file in ITEM_RESOURCE_FILES:
			var resource = load(ITEM_DATA_DIR + "/" + file)
			if resource is BaseItem:
				_resource_cache.append(resource)
			else:
				push_warning("[ItemDatabase] Failed to load resource: %s" % file)
	return _resource_cache

# A deep copy, so shape/effects/connectors edits never reach the cached original.
static func _copy_item(resource: BaseItem) -> BaseItem:
	return resource.duplicate(true) as BaseItem

static func _load_items_from_resources() -> Array[BaseItem]:
	var items: Array[BaseItem] = []
	for resource in _get_item_resources():
		items.append(_copy_item(resource))
	return items

static func _get_fallback_items() -> Array[BaseItem]:
	var items: Array[BaseItem] = []
	
	items.append(create_item({"id": "rusty_sword", "name": "朽ちた剣", "type": -1, "w": 1, "h": 3, "desc": "長い年月により錆びついた剣。\n切れ味は期待できない。"}))
	items.back().attack = 3
	
	items.append(create_item({"id": "leather_armor", "name": "旅人の革鎧", "type": -1, "w": 2, "h": 2, "desc": "基本的な防具。\n軽くて動きやすい。"}))
	items.back().defense = 2
	
	items.append(create_item({"id": "potion", "name": "癒やしの霊薬", "type": -1, "w": 1, "h": 1, "desc": "傷ついた体を癒やす神秘の薬。\nHPを回復する。", "heal": 10, "restore_hunger": 3}))
	
	# Ether (MP recovery)
	items.append(create_item({"id": "ether", "name": "霊水", "type": -1, "w": 1, "h": 1, "desc": "魔力を回復する青い霊薬。\nMPを回復する。", "restore_mp": 10, "restore_hunger": 3}))
	
	# Berry (Hunger recovery from trees)
	items.append(create_item({"id": "berry", "name": "木の実", "type": -1, "w": 1, "h": 1, "desc": "森の木々から採れた小さな実。\nほんのり甘く、空腹を満たす。", "restore_hunger": 20}))

	# Gummy (Hunger recovery)
	items.append(create_item({"id": "gummy", "name": "金平糖", "type": -1, "w": 1, "h": 1, "desc": "星を知らない子どもは、これが何の形か知らない。\n少しだけお腹が膨れる。", "restore_hunger": 30}))
	
	# Silver Gummy (Medium recovery)
	items.append(create_item({"id": "silver_gummy", "name": "銀の金平糖", "type": -1, "w": 1, "h": 1, "desc": "上質な素材で作られた金平糖。\n空腹を大いに満たす。", "restore_hunger": 60}))
	
	# Golden Gummy (Full recovery)
	items.append(create_item({"id": "golden_gummy", "name": "黄金の金平糖", "type": -1, "w": 1, "h": 1, "desc": "光り輝く伝説の金平糖。\n空腹と体力を完全に回復する。", "restore_hunger": 100, "heal": 50}))
	
	items.append(create_item({"id": "round_shield", "name": "丸盾", "type": -1, "w": 2, "h": 2, "desc": "木製の簡素な盾。\n最低限の身を守るのに役立つ。"}))
	items.back().defense = 2
	
	items.append(create_item({"id": "long_sword", "name": "鋼の長剣", "type": -1, "w": 1, "h": 4, "desc": "標準的な長さの剣。\n扱いやすく威力もそこそこ。"}))
	items.back().attack = 6
	
	items.append(create_item({"id": "ring", "name": "ただの指輪", "type": -1, "w": 1, "h": 1, "desc": "きらりと光る指輪。\n特に効果はないようだ。"}))
	items.back().defense = 1
	
	items.append(create_item({"id": "life_ring", "name": "命の指輪", "type": -1, "w": 1, "h": 1, "desc": "生命力が溢れてくる指輪。\n最大HPが増加する。"}))
	items.back().max_hp = 5
	
	items.append(create_item({"id": "hunter_ring", "name": "狩人の指輪", "type": -1, "w": 1, "h": 1, "desc": "狩猟本能を高める指輪。\n草むらでの会心率が上がる。", "effects": {"crit_in_grass": true}}))
	items.back().dexterity = 1
	
	# New L-shaped item
	var l_shape = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)]
	items.append(create_item({"id": "l_armor", "name": "異形の鎧", "type": -1, "shape": l_shape, "desc": "奇妙な形状の鎧。\n装備するには工夫が必要だ。"}))
	items.back().defense = 3
 
	# New Cross-shaped item
	var cross_shape = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)]
	items.append(create_item({"id": "cross_shield", "name": "聖騎士の盾", "type": -1, "shape": cross_shape, "desc": "十字の形をした神聖な盾。\n高い防御力を誇る。"}))
	items.back().defense = 4

	# Corner-shaped items
	var ge_shape = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 2)]
	items.append(create_item({"id": "ge_claw", "name": "鉤爪左", "type": -1, "shape": ge_shape, "desc": "[武器] 曲がった鉤爪を左手に固定する武具。\n角を引っ掛けるように斬りつけ、攻撃と技が少し上がる。"}))
	items.back().attack = 1
	items.back().dexterity = 1

	var mirrored_ge_shape: Array[Vector2i] = []
	for cell in ge_shape:
		mirrored_ge_shape.append(Vector2i(1 - cell.x, cell.y))
	items.append(create_item({"id": "mirrored_ge_claw", "name": "鉤爪右", "type": -1, "shape": mirrored_ge_shape, "desc": "[武器] 曲がった鉤爪を右手に固定する武具。\n反対向きの角で敵を絡め取り、攻撃と技が少し上がる。"}))
	items.back().attack = 1
	items.back().dexterity = 1
	
	# Fire Sword (Burn effect)
	items.append(create_item({
		"id": "fire_sword", 
		"name": "炎の魔剣", 
		"type": -1, 
		"w": 1, 
		"h": 3, 
		"desc": "炎を纏った魔剣。\n攻撃時、敵を炎上させることがある。",
		"effects": {
			"burn": {
				"chance": 0.3,
				"min_duration": 3,
				"max_duration": 10,
				"damage": 1
			}
		}
	}))
	items.back().attack = 3
	
	# Staffs: what a blade is to a fighter (see world/spell_focus.gd)
	items.append(create_item({"id": "fire_staff", "name": "炎の杖", "type": 0, "shape": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3)] as Array[Vector2i],
		"desc": "[杖] 先端に消えない火種を抱く杖。\n炎の魔法に知力が1.5倍乗り、炎上の傷みも知力に応じて増す。\n付与スキル: 火炎球",
		"attack": 1, "intelligence": 4, "max_mp": 2, "effects": {"fire_focus": true}, "granted_skills": ["fireball"]}))
	items.append(create_item({"id": "ice_staff", "name": "氷の杖", "type": 0, "shape": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 2)] as Array[Vector2i],
		"desc": "[杖] 溶けない氷の花が咲く杖。\n氷の魔法に知力が1.5倍乗り、凍った敵は3ターン動けず、砕くと2倍のダメージになる。\n付与スキル: 氷雪球",
		"attack": 1, "intelligence": 4, "max_mp": 3, "effects": {"ice_focus": true}, "granted_skills": ["iceball"]}))
	items.append(create_item({"id": "thunder_staff", "name": "雷の杖", "type": 0, "shape": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)] as Array[Vector2i],
		"desc": "[杖] 落雷で裂けた枝の杖。\n雷の魔法に知力が1.5倍乗り、2マス先の敵まで跳び移る。自分の雷に巻き込まれない。\n付与スキル: 紫電",
		"attack": 1, "intelligence": 4, "max_mp": 2, "effects": {"thunder_focus": true}, "granted_skills": ["lightning"]}))
	
	# --- New Items ---
	
	# High Potion
	items.append(create_item({"id": "high_potion", "name": "上級霊薬", "type": -1, "w": 1, "h": 1, "desc": "高度な調合で作られた霊薬。\nHPを大きく回復する。", "heal": 30, "restore_hunger": 3}))
	
	# High Ether (Large MP recovery)
	items.append(create_item({"id": "high_ether", "name": "上級霊水", "type": -1, "w": 1, "h": 1, "desc": "高純度の魔力を含む霊薬。\nMPを大きく回復する。", "restore_mp": 30, "restore_hunger": 3}))
	
	# Scroll of Teleportation
	items.append(create_item({"id": "scroll_teleport", "name": "転移の巻物", "type": -1, "w": 1, "h": 1, "desc": "空間を歪める魔力が込められた巻物。\nランダムな場所へ転移する。"}))
	
	# Scroll of the way home
	items.append(create_item({"id": "scroll_return", "name": "帰郷の巻物", "type": -1, "w": 1, "h": 1, "desc": "家の灯が描かれた巻物。\n読むと、どこからでも見上げの里へ帰れる。一度きり。"}))
	
	# Scroll of Magic Mapping
	items.append(create_item({"id": "scroll_mapping", "name": "先人の測量図", "type": -1, "w": 1, "h": 1, "desc": "前にここを測った誰かの、丁寧な線が残っている。\nマップ全体を明らかにする。"}))
	
	# Scroll of Observation
	items.append(create_item({"id": "scroll_observation", "name": "観測の巻物", "type": -1, "w": 1, "h": 1, "desc": "見えている範囲を、森や火山、氷原など、でたらめな地形に変える巻物。\n人や物のあるマス、階段、扉はそのまま。通れた所への道は必ず残る。\n範囲の罠は消える。村では使えない。"}))
	
	# Potion of Strength
	items.append(create_item({"id": "potion_str", "name": "怪力の薬", "type": -1, "w": 1, "h": 1, "desc": "飲むと20ターンの間、怪力になる薬。\n力+5。押した敵は3マス飛び、重い敵も動かせる。\n投げると、当たった相手が怪力になる。"}))

	# Warp Grass
	items.append(create_item({"id": "warp_grass", "name": "飛び草", "type": -1, "w": 1, "h": 1, "desc": "食べるとどこかへ飛んでいく草。\n敵に投げつけると...？"}))
	
	# --- Monster Parts (Grafting System) ---
	
	# Slime Leg (Allows Swimming)
	items.append(create_item({
		"id": "slime_leg",
		"name": "粘液の欠片",
		"type": -1,
		"w": 2,
		"h": 1,
		"desc": "[足] 粘液状の不定形な足。\n水上を移動可能になる。\n付与スキル: 酸の水溜まり",
		"effects": { "can_swim": true },
		"granted_skills": ["acid_puddle"]
	}))
	items.back().defense = 1
	
	# Minotaur Horn (Knockback)
	items.append(create_item({
		"id": "minotaur_horn",
		"name": "牛頭鬼の角",
		"type": -1,
		"w": 1,
		"h": 2,
		"desc": "[頭] 荒々しい猛牛の角。\n攻撃に吹き飛ばし効果を追加。\n付与スキル: ブルラッシュ",
		"effects": { "knockback": true },
		"granted_skills": ["charge"]
	}))
	items.back().attack = 3
	
	# Goblin Arm (DEX Boost)
	items.append(create_item({
		"id": "goblin_arm",
		"name": "小鬼の腕",
		"type": -1,
		"w": 1,
		"h": 2,
		"desc": "[腕] 緑色の細い腕。\n技が上昇する。\n付与スキル: 強奪",
		"granted_skills": ["mug"]
	}))
	items.back().attack = 1
	items.back().dexterity = 2
	
	# Zakomushi Carapace (Defense)
	items.append(create_item({
		"id": "zakomushi_shell",
		"name": "雑魚虫の殻",
		"type": -1,
		"h": 2,
		"desc": "[体] 硬質な蟲の甲殻。\n防御力がある。",
	}))
	items.back().defense = 3
	
	# Spider Leg (Web Shot)
	items.append(create_item({
		"id": "spider_leg",
		"name": "土蜘蛛の脚",
		"type": -1,
		"w": 1,
		"h": 2,
		"desc": "[足] 毛が生えた不気味な脚。\n付与スキル: 蜘蛛の糸",
		"granted_skills": ["web_shot"]
	}))
	items.back().dexterity = 3
	
	# Spark Core (Lightning chain on Water)
	items.append(create_item({
		"id": "spark_core",
		"name": "雷鳴の核",
		"type": -1,
		"w": 1,
		"h": 1,
		"desc": "[核] 電気を帯びた粘液の核。\n雷耐性を得る。\n水の上で攻撃すると周囲の敵に雷が連鎖する。\n付与スキル: 紫電",
		"effects": { "electric_resist": true, "spark_core_effect": true },
		"granted_skills": ["lightning"]
	}))
	items.back().intelligence = 2
	
	# Giant Mantis Sickle (Penetration)
	items.append(create_item({
		"id": "mantis_sickle",
		"name": "大カマキリの鎌",
		"type": 0,
		"shape": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 2)],
		"attack": 3,
		"desc": "[腕] 節の先で折れ曲がった、鋸歯の並ぶ鎌。\n硬い守りの隙間を裂く。",
		"effects": {"penetration_bonus": 0.15},
		"granted_skills": []
	}))
	
	# Bat Ear (sees what hides in the grass)
	items.append(create_item({
		"id": "bat_ear",
		"name": "大コウモリの耳",
		"type": 2,
		"shape": [Vector2i(0, 0)],
		"dexterity": 1,
		"desc": "[耳] 薄く大きな耳。わずかな葉擦れも聞き逃さない。\n特性: 千里眼（草むらに隠れた相手が、遠くからでも見える）",
		"effects": {"clairvoyance": true}
	}))
	
	# Ember Lizard Sac (Fireball)
	items.append(create_item({
		"id": "ember_sac",
		"name": "火の粉トカゲの火袋",
		"type": 2,
		"shape": [Vector2i(0, 0), Vector2i(0, 1)],
		"intelligence": 1,
		"desc": "[喉] 火の粉を溜めこんだ、ほの温かい袋。\n付与スキル: 火炎球",
		"effects": {},
		"granted_skills": ["fireball"]
	}))
	
	# Kuragen Tentacle (Swimming and Water Gun)
	items.append(create_item({
		"id": "kuragen_tentacle",
		"name": "クラゲンの触腕",
		"type": 2,
		"shape": [Vector2i(0, 0), Vector2i(1, 0)],
		"dexterity": 1,
		"desc": "[腕] 半透明でよくしなる触腕。\n水上を移動可能になる。\n付与スキル: 水鉄砲",
		"effects": {"can_swim": true},
		"granted_skills": ["water_gun"]
	}))
	
	# Ranged Weapon
	items.append(create_item({
		"id": "wooden_bow",
		"name": "木の弓",
		"type": -1, # Weapon type?
		"w": 1,
		"h": 3,
		"desc": "[武器] シンプルな木の弓。\n遠くの敵を攻撃できる。\n(Fキーで射撃 / クールタイム1ターン)",
		"effects": { "range": 6, "is_ranged": true, "cooldown": 2 }
	}))
	items.back().attack = 2
	
	# Pistol (Full Reload)
	items.append(create_item({
		"id": "pistol",
		"name": "短筒",
		"type": -1,
		"w": 1,
		"h": 1,
		"desc": "[武器] 標準的な自動拳銃。\nリロードで即座に全弾補充できる。\n(Fキーで射撃 / 弾倉10発 / Rキーでリロード)",
		"effects": { "range": 6, "is_ranged": true, "magazine_size": 10, "reload_type": "full", "cooldown": 0 }
	}))
	items.back().attack = 3
 
	# Magnum Gun
	items.append(create_item({
		"id": "magnum",
		"name": "大口短筒",
		"type": -1,
		"w": 2,
		"h": 1,
		"desc": "[武器] 強力な拳銃。\n6発まで連続で撃てる。\n(Fキーで射撃 / 弾倉6発 / Rキーでリロード)",
		"effects": { "range": 8, "is_ranged": true, "magazine_size": 6, "cooldown": 0 }
	}))
	items.back().attack = 5  # 8 -> 5 にナーフ
	
	# Class Starter Equipment
	# Plate Armor (Warrior)
	items.append(create_item({
		"id": "plate_armor",
		"name": "鋼の板金鎧",
		"type": -1,
		"w": 2,
		"h": 3,
		"desc": "[防具] 重厚な金属の鎧。\n元兵士の初期装備。\n最大HPが上昇する。"
	}))
	items.back().defense = 2  # 5 -> 2
	items.back().max_hp = 2
	
	# Mage Robe
	items.append(create_item({
		"id": "mage_robe",
		"name": "魔導の法衣",
		"type": -1,
		"w": 2,
		"h": 3,
		"desc": "[防具] 魔力を高める法衣。\n星読みの初期装備。"
	}))
	items.back().defense = 1  # 2 -> 1
	items.back().intelligence = 2  # 3 -> 2
	items.back().max_mp = 3  # 5 -> 3
	
	# Swimsuit (Swimmer)
	items.append(create_item({
		"id": "swimsuit",
		"name": "水練着",
		"type": -1,
		"w": 2,
		"h": 2,
		"desc": "[防具] 水泳に特化した装備。\nスイマーの初期装備。\n水上移動が可能。",
		"effects": { "can_swim": true }
	}))
	items.back().defense = 0
	items.back().dexterity = 1
 
	# Thief Cloak (Rogue)
	items.append(create_item({
		"id": "thief_cloak",
		"name": "盗賊の外套",
		"type": -1,
		"w": 2,
		"h": 2,
		"desc": "[防具] 暗闇に溶け込む黒いマント。\n元盗人の初期装備。\n身軽で技が上昇する。"
	}))
	items.back().defense = 1
	items.back().dexterity = 2
	
	return items

static func create_item(p_args: Dictionary) -> BaseItem:
	var id: String = p_args.get("id", "")
	var item_name: String = p_args.get("name", "")
	var equipment_type: int = p_args.get("type", -1)
	var w: int = p_args.get("w", 1)
	var h: int = p_args.get("h", 1)
	var desc: String = p_args.get("desc", "")
	var shape = p_args.get("shape", null)
	var effects = p_args.get("effects", {})
	var granted_skills = p_args.get("granted_skills", [])
	
	var item = BaseItem.new(id, item_name, null, equipment_type, w, h, desc, shape)
	item.effects = effects
	item.granted_skills.append_array(granted_skills)
	
	# Handle direct stat assignments from args if provided (convenience)
	item.attack = p_args.get("attack", 0)
	item.defense = p_args.get("defense", 0)
	item.strength = p_args.get("strength", 0)
	item.dexterity = p_args.get("dexterity", 0)
	item.intelligence = p_args.get("intelligence", 0)
	item.max_hp = p_args.get("max_hp", 0)
	item.max_mp = p_args.get("max_mp", 0)
	item.heal = p_args.get("heal", 0)
	item.restore_mp = p_args.get("restore_mp", 0)
	item.restore_hunger = p_args.get("restore_hunger", 0)
	
	return item

# What only a butchered body yields; never found lying about.
const MONSTER_PARTS = ["slime_leg", "minotaur_horn", "goblin_arm", "spider_leg", "spark_core", "zakomushi_shell",
	"mantis_sickle", "bat_ear", "ember_sac", "kuragen_tentacle", "butchered_meat", "prime_meat"]

# Gear that is never plain: of at least that rarity, with that prefix if given.
static func get_fine_gear(floor_depth: int, least_rarity: int, prefix: String = "") -> BaseItem:
	var kinds = get_all_items().filter(func(item): return item.is_equippable() and not MONSTER_PARTS.has(item.id) and (item.id != "pistol" or floor_depth >= 5))
	return EquipmentGenerator.enhance_item(kinds.pick_random(), floor_depth, least_rarity, prefix)

static func get_random_item(floor_depth: int = 1) -> BaseItem:
	var items = get_all_items()
	
	# Filter based on floor and type
	var spawnable_items = []
	var lamps = []
	for item in items:
		if item.effects.has("lamp"):
			lamps.append(item)
			continue
		# Exclude monster parts from floor loot
		if MONSTER_PARTS.has(item.id):
			continue
			
		# Pistol: Deep floors only (e.g. 5+)
		if item.id == "pistol" and floor_depth < 5:
			continue
			
		spawnable_items.append(item)
	
	if spawnable_items.is_empty():
		return EquipmentGenerator.enhance_item(items.pick_random(), floor_depth)
	
	# Create weighted pool
	var weighted_pool = []
	for item in spawnable_items:
		weighted_pool.append(item)
		# Slightly increase spawn rate for Gummy family
		if "gummy" in item.id:
			weighted_pool.append(item) # Add one more time (2x weight)
	# The star lamps together turn up as often as two other things.
	for i in 2: if not lamps.is_empty(): weighted_pool.append(lamps.pick_random())
			
	return EquipmentGenerator.enhance_item(weighted_pool.pick_random(), floor_depth)

static func get_beginner_item(floor_depth: int = 1) -> BaseItem:
	var items = get_all_items()
	
	var beginner_friendly_ids = [
		"rusty_sword", "leather_armor", "round_shield", "ring", "life_ring", "hunter_ring",
		"potion", "ether", "gummy", "silver_gummy", "wooden_bow"
	]
	
	var spawnable_items = []
	for item in items:
		if beginner_friendly_ids.has(item.id):
			spawnable_items.append(item)
			
	if spawnable_items.is_empty():
		return get_random_item(floor_depth)
		
	var weighted_pool = []
	for item in spawnable_items:
		weighted_pool.append(item)
		if item.id in ["potion", "gummy", "ether"]:
			weighted_pool.append(item)
			weighted_pool.append(item)
			
	return EquipmentGenerator.enhance_item(weighted_pool.pick_random(), floor_depth)

# One of the star lamps (world/star_lamps.gd), used by somebody before: at least
# one grain is gone, at least one is left.
static func get_used_lamp() -> BaseItem:
	var lamps = get_all_items().filter(func(item): return item.effects.has("lamp"))
	if lamps.is_empty(): return null
	var lamp: BaseItem = lamps.pick_random()
	lamp.effects.grains = randi_range(1, int(lamp.effects.full) - 1)
	lamp.effects.shot = true
	return lamp

static func get_item_by_id(item_id: String) -> BaseItem:
	for resource in _get_item_resources():
		if resource.id == item_id:
			return _copy_item(resource)
	# Fallback definitions (used when resources are missing).
	var items = get_all_items()
	for item in items:
		if item.id == item_id:
			return item
	return null
