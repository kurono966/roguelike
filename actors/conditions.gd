class_name Conditions
extends RefCounted

# Everything currently helping or hindering the player, in one list: timed
# effects (poison, a shadow double ...) and what the ground, an empty stomach or
# the state of the bag does right now. The HUD and the status screen both read
# it, so a new effect only has to be described here. of_creature() is the same
# for monsters, residents and allies (IN SIGHT list, look tooltip).
#
# Entry: id, name, kind (GOOD / BAD / MIXED), short (a few words for the HUD),
# detail (full sentence), turns (-1 = lasts as long as its cause does; 0 = about
# to wear off). kind is always from the affected one's own point of view.

const PlayerStats = preload("res://actors/player_stats.gd")
const Frost = preload("res://actors/frost.gd")
const Evolution = preload("res://actors/enemy/evolution.gd")
const TerrainScoop = preload("res://world/terrain_scoop.gd")
const LampMarks = preload("res://actors/lamp_marks.gd")
const Drowsiness = preload("res://actors/drowsiness.gd")

const GOOD = "good"
const BAD = "bad"
const MIXED = "mixed"

const ICONS = {
	"paralysis": ["    ## ", "   ##  ", "  ##   ", " ##### ", "   ##  ", "  ##   ", " ##    "],
	"sleep": ["###### ", "    #  ", "  ##   ", " #     ", "###### ", "       ", "       "],
	"drowsy": [" ####  ", "   #   ", "  #    ", " ####  ", "       ", "# # #  ", "       "],
	"frozen": ["#  #  #", " # # # ", "  ###  ", "#######", "  ###  ", " # # # ", "#  #  #"],
	"blind": ["#     #", " ## ## ", "  ###  ", " # # # ", "  ###  ", " ## ## ", "#     #"],
	"burn": ["   #   ", "   ##  ", "  ###  ", " ##### ", "## ####", "##  ###", " ##### "],
	"poison": [" ##### ", "#######", "#  #  #", "#######", " ## ## ", "  ###  ", "  # #  "],
	"rooted": ["   #   ", "   #   ", "   #   ", "  ###  ", " # # # ", "#  #  #", "#  #  #"],
	"heavy": ["  ###  ", "  # #  ", " ##### ", " ##### ", "#######", "#######", "#######"],
	"forgetful": [" ####  ", "##  ## ", "    ## ", "   ##  ", "  ##   ", "       ", "  ##   "],
	"might": ["       ", "##   ##", "##   ##", "#######", "##   ##", "##   ##", "       "],
	"starving": [" ##### ", "##   ##", "#     #", "#     #", "##   ##", " ##### ", "       "],
	"footing": ["       ", " ##   #", "#  # # ", "    #  ", " ##   #", "#  # # ", "    #  "],
	"tidy": ["### ###", "### ###", "### ###", "       ", "### ###", "### ###", "### ###"],
	"messy": ["##   ##", "##  ## ", "       ", "  ##   ", "  ##  #", "#    ##", "##     "],
	"instinct": ["##   ##", " ## ## ", "  ###  ", "  ###  ", " ## ## ", "##   ##", "#     #"],
	"grass_crit": ["      #", " #   # ", "  # #  ", "#  #  #", " # # # ", " # # # ", "  ###  "],
	"shadow": ["  ###  ", "  ###  ", "   #   ", " ##### ", "# ### #", "  # #  ", "  # #  "],
	"crystal": ["   #   ", "  ###  ", " ##### ", "#######", " ##### ", "  ###  ", "   #   "],
	"link": ["###    ", "# #    ", "# ###  ", "### ###", "  ### #", "    # #", "    ###"],
	"eating": ["#######", "# # # #", "       ", "       ", " # # # ", "#######", " ##### "],
	"swim": ["   #   ", "   #   ", "  ###  ", " ##### ", "#######", "#######", " ##### "],
}

static func list(player, main = null) -> Array:
	var out: Array = []
	if not is_instance_valid(player): return out
	if main != null and not ("_is_on_world_map" in main): main = null
	_timed(player, out)
	_condition_of_body(player, out)
	var on_map = main != null and main._is_on_world_map
	if main != null and not on_map: _ground(player, main, out)
	_bag(player, out)
	if not on_map: _strengths(player, main, out)
	_sort(out)
	return out

# What hurts comes first, and within that what runs out soonest.
static func _sort(out: Array):
	var rank = {BAD: 0, MIXED: 1, GOOD: 2}
	for i in out.size(): out[i]["order"] = i
	out.sort_custom(func(a, b):
		if rank[a.kind] != rank[b.kind]: return rank[a.kind] < rank[b.kind]
		var ta = a.turns if a.turns >= 0 else 9999
		var tb = b.turns if b.turns >= 0 else 9999
		return ta < tb if ta != tb else a.order < b.order)

static func of_creature(creature, main = null) -> Array:
	var out: Array = []
	if not is_instance_valid(creature) or not ("status_effects" in creature): return out
	for id in creature.status_effects:
		var data = creature.status_effects[id]
		var duration = int(data.get("duration", 0))
		var damage = maxi(1, int(data.get("damage", 1)))
		# A creature's effects tick just before it acts, so whatever spoils its
		# turns has one turn less left than its counter says.
		var spoiled = maxi(0, duration - 1)
		match id:
			"paralyze": _add(out, id, "麻痺", BAD, "動けない", "体が痺れて行動できない。", spoiled, "paralysis")
			Frost.ID: _add(out, id, "凍結", BAD, "動けない", "氷に閉ざされている。氷以外の攻撃を当てると砕けて威力が%s倍になるが、動けるようになる。" % String.num(float(data.get("shatter", Frost.SHATTER)), 1).trim_suffix(".0"), spoiled)
			Frost.WARD: _add(out, id, "氷解", GOOD, "凍らない", "氷から出たばかりで、しばらくは凍りつかない。", spoiled, "frozen")
			"floundering": _add(out, id, "もがき", BAD, "動けない", "水に落ちてもがいている。", spoiled, "swim")
			"blind": _add(out, id, "視界喪失", BAD, "視界1マス", "隣までしか見えていない。", spoiled)
			"rooted": _add(out, id, "根付き", MIXED, "被害-90%", "その場から動けないが、受けるダメージが約1割になる。", spoiled)
			LampMarks.WEIGHED: _add(out, id, "重り", BAD, "飛べない・跳べない", "体が重い。空を飛べず、突進も飛びかかりも、飛びのくこともできない。", spoiled, "heavy")
			LampMarks.FORGETFUL: _add(out, id, "もの忘れ", BAD, "あなたを忘れている", "目の前にいても、あなたに気づかない。攻撃すると思い出すが、その一撃は不意打ちになる。", spoiled, "forgetful")
			Might.ID: _add(out, id, "怪力", GOOD, "攻+%d" % Might.attack_of(creature), "薬で力がみなぎっている。近接攻撃が強い。", spoiled)
			"burn": _add(out, id, "炎上", BAD, "%dダメージ" % damage, "毎ターン炎のダメージを受ける。", duration)
			"poison": _add(out, id, "毒", BAD, "%dダメージ" % damage, "毎ターン毒のダメージを受ける。", duration)
	if main != null and "_is_on_world_map" in main and not main._is_on_world_map: _ground(creature, main, out)
	if "flame_charge" in creature and creature.enemy_id == "candle_eater" and creature.flame_charge > 0:
		_add(out, "flame_charge", "蓄火", GOOD, "攻+%d" % (creature.flame_charge * 2), "飲み込んだ火の数だけ攻撃力が上がっている。", -1, "burn")
	if Evolution.is_eating(creature):
		var form = EnemyDatabase.get_enemy_def(Evolution.next_by_eating(creature)).get("name", "")
		_add(out, "eating", "食事中", GOOD, "%sに進化" % form, "死体を食べている。食べ終わると%sに進化する。近くまで気づかれにくく、攻撃すれば手を止める。" % form, Evolution.turns_left(creature))
	if "titles" in creature and creature.titles.get("raging", false):
		_add(out, "raging", "激昂", GOOD, "攻1.5倍", "傷ついて荒れ狂っている。", -1, "might")
	if creature.enemy_id == "turnback_statue" and creature.noticed_player:
		if creature.eyes_open: _add(out, "unwatched", "開眼", GOOD, "2マスずつ迫る", "誰にも見られていないので動ける。歩いて逃げると、詰めてそのまま殴ってくる。そちらを向けば止まる。", -1, "footing")
		else: _add(out, "watched", "石化", BAD, "動けない", "見られている間は動けない。背を向けると動き出す。", -1, "rooted")
	_sort(out)
	return out

static func _add(out: Array, id: String, name: String, kind: String, short: String, detail: String, turns: int = -1, icon: String = ""):
	out.append({"id": id, "name": name, "kind": kind, "short": short, "detail": detail, "turns": turns, "icon": icon if icon != "" else id})

static func _timed(player, out: Array):
	for id in player.status_effects:
		var data = player.status_effects[id]
		var turns = int(data.get("duration", 0))
		var damage = maxi(1, int(data.get("damage", 1)))
		match id:
			"paralysis": _add(out, id, "麻痺", BAD, "動けない", "体が痺れて行動できない。", turns)
			"sleep": _add(out, id, "睡眠", BAD, "動けない", "眠っていて行動できない。攻撃を受けるとたいてい目が覚める。", turns)
			"burn":
				if player._check_equipment_effect("fire_immune"): _add(out, id, "炎上", MIXED, "装備で無効", "体に火がついているが、装備が炎を防いでいる。", turns)
				else: _add(out, id, "炎上", BAD, "毎ターン%dダメージ" % damage, "体に火がついている。水に入ると消える。", turns)
			"poison": _add(out, id, "毒", BAD, "毎ターン%dダメージ" % damage, "毒が回っている。薬草などで治せる。", turns)
			"rooted" when data.get("heavy", false): _add(out, id, "重り", BAD, "移動不可", "体が重くて歩けず、テレポートもできない。攻撃や道具は使える。", turns, "heavy")
			"rooted": _add(out, id, "根付き", MIXED, "移動不可 被害-90%", "その場から動けず、テレポートもできない。代わりに受けるダメージが約1割になり、押されても動かない。", turns)
			Might.ID: _add(out, id, "怪力", GOOD, "力+%d" % Might.of(player), "薬で力がみなぎっている。押した敵は%dマス飛び、重い敵も動かせる。" % Might.SHOVE_DISTANCE, turns)
			_: _add(out, id, str(id), BAD, "", "", turns, "footing")
	if player.decay_sleep_timer > 0:
		_add(out, "drowsy", "崩壊の反動", BAD, "0になると眠る", "崩壊を使った反動。残りがなくなると10ターン眠ってしまう。", player.decay_sleep_timer)

static func _condition_of_body(player, out: Array):
	_tiredness(player, out)
	if player.hunger > 0: return
	var attack = roundi((1.0 - PlayerStats.STARVING_ATTACK) * 100.0)
	var defense = roundi((1.0 - PlayerStats.STARVING_DEFENSE) * 100.0)
	_add(out, "starving", "空腹", BAD, "攻-%d%% 防-%d%%" % [attack, defense], "満腹度が0。攻撃力-%d%%、防御力-%d%%、4ターンごとに%dダメージ。何か食べれば治る。" % [attack, defense, player.HUNGER_DAMAGE_PER_TURN])

static func _tiredness(player, out: Array):
	if player.asleep != "": return _add(out, "asleep", "睡眠中", MIXED, "眠気が抜けていく", "眠っている。どのキーでも目を覚ます。敵の姿は見えない。近づく敵の気配で目が覚めることもあるが、気づかなければ寝込みを襲われる。寝込みへの一撃は必ず当たる。", -1, "sleep")
	var band = Drowsiness.band(player)
	if band == 0: return
	var slow = "眠気%d。HPとMPの自然回復が半分の速さになる。" % player.drowsiness
	var miss = roundi(Drowsiness.miss(player) * 100.0)
	var cure = "眠れば治る（Shift+Q。寝床ならぐっすり眠れる）。"
	match band:
		1: _add(out, "sleepy", "眠い", BAD, "回復半分", slow + cure, -1, "sleep")
		2: _add(out, "sleepy", "とても眠い", BAD, "命中-%d%% 回復半分" % miss, slow + "命中率-%d%%。" % miss + cure, -1, "sleep")
		3: _add(out, "sleepy", "眠気の限界", BAD, "命中-%d%% 回復半分" % miss, slow + "命中率-%d%%。残りがなくなると、立ったまま%dターン眠ってしまう（敵が見えている間は減らない）。" % [miss, Drowsiness.NODS_FOR] + cure, player.nodding, "sleep")

static func _ground(creature, main, out: Array):
	if main.InLava.holds(main, creature):
		if main.InLava.unharmed(main, creature): _add(out, "lava", "溶岩の中", MIXED, "炎が効かない", "溶岩に浸かっているが、炎が効かないので平気でいる。動けば陸に上がれる。", -1, "burn")
		else: _add(out, "lava", "溶岩の中", BAD, "毎ターン%dダメージ" % main.InLava.harm(main, creature), "動いて陸に上がるまで、毎ターン炎のダメージを受けて燃え続ける。炎の耐性があれば減る。", -1, "burn")
	var penalty = TerrainTactics.footing_penalty(main, creature)
	if penalty > 0.0:
		var percent = roundi(penalty * 100.0)
		_add(out, "footing", "足場", BAD, "命中-%d%%" % percent, "水に足を取られて、近接攻撃が当たりにくい。")

static func _bag(player, out: Array):
	if not player.equipment_component or not player.equipment_component.equipment_data: return
	var state = player.get_inventory_bonus_state()
	var parts = []
	if state.crit_bonus != 0.0: parts.append("会心%+d%%" % roundi(state.crit_bonus * 100.0))
	if state.hit_bonus != 0.0: parts.append("命中%+d%%" % roundi(state.hit_bonus * 100.0))
	var short = " ".join(parts)
	match state.state:
		"bad": _add(out, "messy", "散乱", BAD, short, "装備が3か所以上に分かれていて動きにくい。まとめて並べると治る。")
		"good": _add(out, "tidy", "整頓", GOOD, short, "装備がよくまとまっている。隙間なく並べるとさらに良くなる。")
		"perfect": _add(out, "tidy", "整頓", GOOD, short, "装備が隙間なく並んでいる。")

static func _strengths(player, main, out: Array):
	var held = TerrainScoop.held(player)
	if held != "":
		var about = TerrainScoop.KINDS[held]
		var alive = held == TerrainScoop.CREATURE
		_add(out, "scooped", "%sを%s" % [TerrainScoop.name_of(player.scooped), "抱えている" if alive else "所持"], MIXED if alive else GOOD, "投げられる", "地形すくいで持ち上げている。もう一度使うと、MPなしで4マス先まで投げられる。%s" % about.about, int(player.scooped.turns) if alive else -1, about.icon)
	var instinct = player.get_battle_instinct_state()
	if instinct.bonus > 0.0:
		_add(out, "instinct", "闘争本能", GOOD, "攻+%d%%" % roundi(instinct.bonus * 100.0), "元兵士の力。隣にいる敵1体ごとに攻撃力+40%（3体まで）。")
	if player.is_in_grass and player._check_equipment_effect("crit_in_grass"):
		_add(out, "grass_crit", "草隠れ", GOOD, "会心+30%", "装備の力で、草むらにいる間は会心が出やすい。")
	if main != null and main.shadow_clone_manager:
		for clone in main.shadow_clone_manager.get_clones_for(player):
			_add(out, "shadow", "影の分身", GOOD, "行動をまねる", "影が1ターン遅れで同じ行動を繰り返す。", clone.turns_remaining)
	if "link_state" in player:
		for c in LinkEffects.conditions(player):
			_add(out, "link_" + c[0], c[1], GOOD if c[5] else MIXED, c[2], c[3], c[4], "link")
	if player.is_on_crystal:
		_add(out, "crystal", "結晶の床", GOOD, "毎ターンMP+1・魔法を反射", "結晶の床に立っている間、MPが毎ターン回復し、攻撃魔法の威力が1.5倍になる。\n魔法や、火・氷・雷・水などの力は、放った側へ跳ね返る。殴打や矢は防げない。")
	var game_state = player.get_node_or_null("/root/GameState")
	if game_state and game_state.player_class == 4 and player.is_on_water and player.is_using_swim_gear():
		_add(out, "swim", "水の加護", GOOD, "毎ターンHP+1", "素潜りの力。水中ではHPが毎ターン回復し、泳いだあと続けてもう1回行動できる（連続はしない）。")

static func color_of(kind: String) -> Color:
	return {GOOD: UiPalette.GOOD, BAD: UiPalette.BAD}.get(kind, UiPalette.ACCENT)

static var _icon_cache := {}

# 7x7 cells at 2px, in the same blocky style as the map's glyphs.
static func icon_texture(id: String, color: Color) -> ImageTexture:
	var key = "%s|%s" % [id, color.to_html()]
	if _icon_cache.has(key): return _icon_cache[key]
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var rows = ICONS.get(id, ICONS["footing"])
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#": img.fill_rect(Rect2i(1 + x * 2, 1 + y * 2, 2, 2), color.lightened(0.16 * (1.0 - float(y) / 6.0)))
	_icon_cache[key] = ImageTexture.create_from_image(img)
	return _icon_cache[key]
