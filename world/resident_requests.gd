class_name ResidentRequests
extends RefCounted

# Small favours the residents ask for, and the talk around them. A person with
# a home asks for one thing at a time; the player can hold a few at once and
# goes back to the giver for the reward. Owned by the campaign, saved with it.

const OldNames = preload("res://world/old_names.gd")
const MAX_ACTIVE = 3
const REST_TURNS = 300        # before the same person asks for something else
const DECLINED_REST = 60
const GOODWILL = 20           # affection for a favour done

const ASK = "困りごとを聞く"
const ACCEPT = "引き受ける"
const DECLINE = "今は断る"
const REPORT = "頼まれごとを報告する"
const HAND_OVER = "頼まれた品を渡す"
const REVIEW = "頼まれごとを確かめる"
const WITHDRAW = "頼まれごとを降りる"
const STORY = "話を聞く"
const MORE_STORY = "もっと聞く"
const LEAVE = "話を終える"

# kind: "hunt" (target = enemy id), "bring" (item id, taken from the bag),
# "gather" (wilderness object used), "scout" (reach that floor of a dungeon).
# branch/floors: where it can be done, told to the player as a hint.
# needs_branch: only asked once the player has found that dungeon.
const REQUESTS = {
	# --- small errands around the first dungeon ---
	"pests": {"kind": "hunt", "target": "zakomushi", "count": [3, 4], "branch": 10, "floors": [1, 3], "tier": 0, "roles": ["farmer", "villager", "innkeeper"],
		"ask": "「始まりの迷宮から雑魚虫が這い出してきて、蓄えをかじるんだ。いくらか減らしてきてもらえないか。」"},
	"slimes": {"kind": "hunt", "target": "leaf_slime", "count": [2, 3], "branch": 10, "floors": [1, 3], "tier": 0, "roles": ["farmer", "mage"],
		"ask": "「若葉粘液が苗を溶かして困っている。洞窟にいるうちに片付けてくれると助かるよ。」"},
	"bats": {"kind": "hunt", "target": "bat", "count": [2, 3], "branch": 10, "floors": [2, 3], "tier": 0, "roles": ["guard", "villager", "smith"],
		"ask": "「夜になると大コウモリが屋根まで来る。ねぐらの迷宮で数を減らしてきてほしい。」"},
	"berries": {"kind": "bring", "target": "berry", "count": [3, 3], "tier": 0, "roles": ["innkeeper", "villager"], "where": "木の実のなる木や茂み",
		"ask": "「煮込みに入れる木の実を切らしてしまってね。野で摘んできてくれないかい。」"},
	"meat": {"kind": "bring", "target": "butchered_meat", "count": [2, 2], "tier": 0, "roles": ["innkeeper", "guard"], "where": "倒した魔物の解体（B）",
		"ask": "「肉が足りないんだ。魔物の肉でかまわない。よく焼けば食えるさ。」"},
	"herbs": {"kind": "gather", "target": "herb", "count": [2, 3], "tier": 0, "roles": ["elder", "villager", "mage"], "where": "草原・森・湿地に生える薬草",
		"ask": "「熱を出した者がおってな。薬草を摘んできてはもらえんか。村の近くのものは採り尽くしてしまった。」"},
	"medicine": {"kind": "bring", "target": "potion", "count": [1, 1], "tier": 0, "roles": ["villager", "farmer"], "where": "持ち物の癒やしの霊薬",
		"ask": "「家の者が怪我をしてしまって……。癒やしの霊薬を、ひとつ譲っていただけませんか。」"},
	"sweets": {"kind": "bring", "target": "gummy", "count": [2, 2], "tier": 0, "roles": ["merchant", "villager"], "where": "雑魚虫などが落とす金平糖",
		"ask": "「暗い夜が続いて、子どもたちに元気がなくてね。金平糖をいくつか分けてやってくれないかい。」"},
	"first_scout": {"kind": "scout", "branch": 10, "floors": [3, 3], "tier": 0, "roles": ["guard", "elder"],
		"ask": "「始まりの迷宮の底がどうなっているか、見てきてほしい。このごろ、下から妙な音がするのだ。」"},
	# --- the stone dungeon ---
	"goblins": {"kind": "hunt", "target": "goblin", "count": [2, 3], "branch": 0, "floors": [2, 3], "tier": 1, "roles": ["guard", "merchant", "farmer"],
		"ask": "「小鬼どもが街道に出て荷を荒らす。巣のある石の迷宮で、少し懲らしめてきてくれ。」"},
	"ogre": {"kind": "hunt", "target": "orc", "count": [1, 1], "branch": 0, "floors": [2, 3], "tier": 1, "roles": ["guard", "elder", "innkeeper"],
		"ask": "「石の迷宮の浅い階に大鬼が居着いたそうだ。一匹でも、あれがいるだけで皆が怯える。退治してもらえないか。」"},
	"mushrooms": {"kind": "hunt", "target": "poison_mushroom", "count": [2, 2], "branch": 0, "floors": [2, 3], "tier": 1, "roles": ["mage", "innkeeper", "farmer"],
		"ask": "「毒キノコの胞子が風に乗ってくるんだ。石の迷宮で見かけたら、焼くなり斬るなりしておくれ。」"},
	"stone_scout": {"kind": "scout", "branch": 0, "floors": [3, 3], "tier": 1, "roles": ["guard", "merchant", "elder"],
		"ask": "「石の迷宮の地下三階まで、道が生きているか確かめてきてほしい。昔の地図は、もう当てにならん。」"},
	"ether": {"kind": "bring", "target": "ether", "count": [1, 1], "tier": 1, "roles": ["mage", "smith"], "where": "持ち物の霊水",
		"ask": "「霊水をひとつ分けてほしい。星の代わりになる明かりを、作ってみたいんだ。」"},
	"shell": {"kind": "bring", "target": "zakomushi_shell", "count": [1, 1], "tier": 1, "roles": ["smith", "merchant"], "where": "雑魚虫か熔岩蟹の解体（B）で狙える殻",
		"ask": "「雑魚虫の殻がひとつ欲しい。軽くて丈夫で、留め具にちょうどいいんだ。」"},
	# --- deeper down ---
	"skeletons": {"kind": "hunt", "target": "skeleton", "count": [2, 3], "branch": 0, "floors": [4, 6], "tier": 2, "roles": ["guard", "elder", "villager"],
		"ask": "「迷宮の深くで、昔の兵がまだ歩いていると聞く。あの者たちを、そろそろ休ませてやってほしい。」"},
	"spiders": {"kind": "hunt", "target": "spider", "count": [2, 2], "branch": 0, "floors": [4, 6], "tier": 2, "roles": ["merchant", "farmer", "mage"],
		"ask": "「土蜘蛛の糸が隊商の道まで伸びてきた。石の迷宮の深みで、親を断ってきてくれないか。」"},
	"giant_slime": {"kind": "hunt", "target": "slime_giant", "count": [1, 1], "branch": 0, "floors": [4, 6], "tier": 2, "roles": ["smith", "innkeeper"],
		"ask": "「大粘液が地下の水脈をふさいでいる。おかげで井戸が濁ってね。一匹、退治してきてほしい。」"},
	"mermen": {"kind": "hunt", "target": "merman", "count": [2, 2], "branch": 2, "floors": [1, 6], "tier": 2, "needs_branch": 2, "roles": ["innkeeper", "merchant"],
		"ask": "「半魚人が川をさかのぼって、漁の網を破るんだ。水の迷宮で数を減らしてもらえないか。」"},
	"crabs": {"kind": "hunt", "target": "lava_crab", "count": [2, 2], "branch": 4, "floors": [1, 6], "tier": 2, "needs_branch": 4, "roles": ["smith"],
		"ask": "「熔岩蟹が火の石を食い荒らしている。火山の迷宮で少し狩ってきてくれ。あれは鍛冶屋の敵だ。」"},
}

# What each kind of person has to give, by tier.
const REWARD_ITEMS = {
	"innkeeper": [["gummy", "potion"], ["potion", "silver_gummy"], ["high_potion", "golden_gummy"]],
	"villager": [["gummy", "gummy"], ["potion", "silver_gummy"], ["high_potion", "silver_gummy"]],
	"farmer": [["gummy", "warp_grass"], ["silver_gummy", "warp_grass"], ["golden_gummy", "high_potion"]],
	"merchant": [["scroll_mapping", "potion"], ["scroll_teleport", "ether"], ["high_ether", "high_potion"]],
	"mage": [["ether", "scroll_mapping"], ["scroll_observation", "ether"], ["high_ether", "scroll_teleport"]],
	"elder": [["potion", "ether"], ["high_potion", "scroll_observation"], ["golden_gummy", "potion_str"]],
	"guard": [["potion", "potion"], ["high_potion", "gear"], ["gear", "potion_str"]],
	"smith": [["gear", "gear"], ["gear", "gear"], ["gear", "gear"]],
}
const REWARD_GOLD = [[15, 30], [35, 60], [70, 110]]
const REWARD_EXP = [5, 15, 40]

var main
var campaign
var active: Array[Dictionary] = []
var offers: Dictionary = {}       # giver tag -> the request they have in mind
var rest_until: Dictionary = {}   # giver tag -> campaign turn
var heard: Array[String] = []     # story topics told, in order
var fulfilled := 0
var _story_step: Dictionary = {}  # role -> next telling, this session only
var _last_area = null
var _loading := false              # residents are still being put back

func _init(owner_main, owner_campaign):
	main = owner_main
	campaign = owner_campaign

# ------------------------------------------------------------------ save data

func serialize() -> Dictionary:
	# Only this map's residents survive a save, so neither do the others' plans.
	var here = {}
	for npc in _residents(): here[npc.owner_tag] = true
	var kept_offers = {}
	var kept_rest = {}
	for tag in offers:
		if here.has(tag): kept_offers[tag] = offers[tag].duplicate(true)
	for tag in rest_until:
		if here.has(tag): kept_rest[tag] = rest_until[tag]
	return {"active": active.duplicate(true), "offers": kept_offers, "rest_until": kept_rest,
		"heard": heard.duplicate(), "fulfilled": fulfilled}

func restore(data):
	active.clear()
	offers.clear()
	rest_until.clear()
	heard.clear()
	_story_step.clear()
	_last_area = null
	fulfilled = 0
	if not data is Dictionary: return
	for entry in data.get("active", []):
		if _is_valid(entry) and active.size() < MAX_ACTIVE: active.append(entry.duplicate(true))
	var saved_offers = data.get("offers", {})
	for tag in saved_offers:
		if _is_valid(saved_offers[tag]): offers[str(tag)] = saved_offers[tag].duplicate(true)
	var saved_rest = data.get("rest_until", {})
	for tag in saved_rest: rest_until[str(tag)] = int(saved_rest[tag])
	for topic in data.get("heard", []):
		if ResidentLore.note_of(str(topic)) != "" and not heard.has(str(topic)): heard.append(str(topic))
	fulfilled = maxi(0, int(data.get("fulfilled", 0)))
	for request in active + offers.values(): request["place"] = OldNames.renewed(str(request.get("place", "")))

static func _is_valid(entry) -> bool:
	return entry is Dictionary and REQUESTS.has(entry.get("id", "")) and int(entry.get("need", 0)) > 0 and str(entry.get("giver", "")) != ""

# ------------------------------------------------------------------ who asks

func _residents() -> Array:
	var result = []
	for npc in main.get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(npc) or npc.is_queued_for_deletion() or npc.is_in_group("allies"): continue
		if npc.is_npc and npc.hp > 0: result.append(npc)
	return result

func _in_village() -> bool:
	return main.current_floor == 0 and not main._is_on_world_map

func _can_give(npc) -> bool:
	if not _in_village() or not REWARD_ITEMS.has(ResidentLore.role_of(npc)): return false
	if npc.home_rect.size != Vector2i.ZERO: return true
	# Saves from before residents kept their homes: anyone settled may ask.
	for other in _residents():
		if other.home_rect.size != Vector2i.ZERO: return false
	return true

func active_from(npc) -> Dictionary:
	if npc.owner_tag == "": return {}
	for request in active:
		if request.giver == npc.owner_tag: return request
	return {}

func _tier() -> int:
	var level = main.player.level
	if campaign.cores.size() >= 1 or level >= 8: return 2
	if level >= 4 or campaign.tutorial_complete or not campaign.visited_destinations.is_empty(): return 1
	return 0

# What this person would ask for now, decided once and remembered.
func offer_from(npc) -> Dictionary:
	if campaign.is_finished() or not _can_give(npc) or not active_from(npc).is_empty(): return {}
	if npc.owner_tag == "": npc.owner_tag = VillageLife._new_tag()
	if campaign.elapsed_turns < int(rest_until.get(npc.owner_tag, 0)): return {}
	if offers.has(npc.owner_tag): return offers[npc.owner_tag]
	var role = ResidentLore.role_of(npc)
	var tier = _tier()
	var taken = {}
	for request in active: taken[request.id] = true
	for resident in _residents():
		if offers.has(resident.owner_tag): taken[offers[resident.owner_tag].id] = true
	var pool = []
	for id in REQUESTS:
		var spec = REQUESTS[id]
		if taken.has(id) or not spec.roles.has(role) or spec.tier > tier or spec.tier < tier - 1: continue
		if spec.has("needs_branch") and not campaign.visited_destinations.has(str(spec.needs_branch)): continue
		if id == "first_scout" and campaign.tutorial_complete: continue
		for i in (3 if spec.tier == tier else 1): pool.append(id)
	if pool.is_empty(): return {}
	offers[npc.owner_tag] = make_request(pool.pick_random(), npc)
	return offers[npc.owner_tag]

func make_request(id: String, npc) -> Dictionary:
	var spec = REQUESTS[id]
	var role = ResidentLore.role_of(npc)
	var count = spec.get("count", [1, 1])
	return {
		"id": id, "need": randi_range(count[0], count[1]), "have": 0,
		"giver": npc.owner_tag, "giver_name": str(npc.enemy_name),
		"village": main._world_player_pos, "place": _place_name(),
		"gold": randi_range(REWARD_GOLD[spec.tier][0], REWARD_GOLD[spec.tier][1]),
		"reward": REWARD_ITEMS[role][spec.tier].pick_random(),
	}

func _place_name() -> String:
	if main._world_player_pos == main._starting_village_pos: return "見上げの里"
	return str(main._area_names.get(main._world_player_pos, "村"))

# ------------------------------------------------------------------ wording

static func _enemy_name(id: String) -> String:
	return str(EnemyDatabase.get_enemy_def(id).get("name", "魔物"))

static func _item_name(id: String) -> String:
	var item = ItemDatabase.get_item_by_id(id)
	return item.name if item else "品物"

# A few words for the HUD: 雑魚虫退治
func short_title(request: Dictionary) -> String:
	var spec = REQUESTS[request.id]
	match spec.kind:
		"hunt": return "%s退治" % _enemy_name(spec.target)
		"bring": return "%sを届ける" % _item_name(spec.target)
		"gather": return "%sを摘む" % WorldObjectDefs.DEFS[spec.target].name
	return "%s 地下%d階へ" % [MapDefinitions.dungeon_name(spec.branch), spec.floors[0]]

# The whole task in one sentence.
func task_text(request: Dictionary) -> String:
	var spec = REQUESTS[request.id]
	match spec.kind:
		"hunt": return "%sを%d匹倒す" % [_enemy_name(spec.target), request.need]
		"bring": return "%sを%dつ届ける" % [_item_name(spec.target), request.need]
		"gather": return "%sを%dつ摘む" % [WorldObjectDefs.DEFS[spec.target].name, request.need]
	return "%sの地下%d階まで行く" % [MapDefinitions.dungeon_name(spec.branch), spec.floors[0]]

func where_text(request: Dictionary) -> String:
	var spec = REQUESTS[request.id]
	if spec.kind == "scout": return ""
	if spec.has("where"): return spec.where
	var floors = "地下%d階" % spec.floors[0] if spec.floors[0] == spec.floors[1] else "地下%d～%d階" % spec.floors
	return "%s %s" % [MapDefinitions.dungeon_name(spec.branch), floors]

func reward_text(request: Dictionary) -> String:
	var item = "見立ててもらう武具" if request.reward == "gear" else _item_name(request.reward)
	return "%s と %dG" % [item, request.gold]

func progress(request: Dictionary) -> int:
	if REQUESTS[request.id].kind == "bring": return mini(_carried(REQUESTS[request.id].target).size(), request.need)
	return mini(int(request.have), request.need)

func is_ready(request: Dictionary) -> bool:
	return progress(request) >= request.need

func progress_text(request: Dictionary) -> String:
	if is_ready(request): return "渡しに行く" if REQUESTS[request.id].kind == "bring" else "報告に行く"
	if REQUESTS[request.id].kind == "scout": return "まだ"
	return "%d/%d" % [progress(request), request.need]

func giver_text(request: Dictionary) -> String:
	var text = "%s（%s）" % [request.giver_name, request.place]
	if main.current_floor > 0 or main._world_player_pos == request.village: return text
	return text + "　" + main.world_objects._direction_text(main._world_player_pos, request.village)

func details(request: Dictionary) -> String:
	var text = "%s\n" % task_text(request)
	if where_text(request) != "": text += "場所：%s\n" % where_text(request)
	return text + "お礼：%s" % reward_text(request)

func _carried(item_id: String) -> Array:
	var found = []
	var equipment = main.player.equipment_component if is_instance_valid(main.player) else null
	if equipment == null or equipment.bag_data == null: return found
	for item in equipment.bag_data.items:
		if str(item.id).split("_generated_")[0] == item_id: found.append(item)
	return found

# ------------------------------------------------------------------ progress

func on_enemy_defeated(enemy):
	if enemy.has_meta("townsfolk"): return
	_advance("hunt", str(enemy.enemy_id))
	for id in enemy.growth.get("from", []): _advance("hunt", id) # it is still the one that was asked for

func on_gathered(kind: String):
	_advance("gather", kind)

func _advance(kind: String, target: String):
	for request in active:
		var spec = REQUESTS[request.id]
		if spec.kind != kind or spec.target != target or request.have >= request.need: continue
		request.have += 1
		_report_progress(request)

func _report_progress(request: Dictionary):
	if is_ready(request):
		_log("%sを果たした。%sに知らせよう。" % [short_title(request), giver_text(request)], UiPalette.GOOD)
	else:
		_log("%s　%s" % [short_title(request), progress_text(request)], UiPalette.INFO)

# Looks at where the player is; called a few times a second between actions.
func tick():
	if _loading or main._current_game_state != main.TurnPhase.PLAYER_TURN or main._is_processing_action: return
	var area = [main._world_player_pos, main.current_floor, main._current_branch, main._is_on_world_map]
	if area == _last_area: return
	_last_area = area
	if main._is_on_world_map: return
	if main.current_floor > 0:
		for request in active:
			var spec = REQUESTS[request.id]
			if spec.kind == "scout" and request.have < request.need and main._current_branch == spec.branch and main.current_floor >= spec.floors[0]:
				request.have = request.need
				_report_progress(request)
	else:
		_find_new_givers()

# Between these two the map is being rebuilt from a save.
func unsettle():
	_loading = true

func settle():
	_loading = false
	_last_area = null

# A village is laid out anew after loading a save made elsewhere, with new
# people in it. Someone there knows about the favour and takes it over.
func _find_new_givers():
	var residents = _residents()
	var by_tag = {}
	for npc in residents: by_tag[npc.owner_tag] = npc
	# People of the same trade first, then whoever is left.
	for same_trade in [true, false]:
		for request in active:
			if request.village != main._world_player_pos or by_tag.has(request.giver): continue
			for npc in residents:
				if same_trade and npc.enemy_name != request.giver_name: continue
				if not _can_give(npc) or not active_from(npc).is_empty(): continue
				if npc.owner_tag == "": npc.owner_tag = VillageLife._new_tag()
				offers.erase(npc.owner_tag)
				by_tag[npc.owner_tag] = npc
				request.giver = npc.owner_tag
				request.giver_name = str(npc.enemy_name)
				request.place = _place_name()
				break

# The person who asked died, turned on the player, or joined them.
func on_giver_lost(npc, joined: bool = false):
	if npc.owner_tag == "": return
	offers.erase(npc.owner_tag)
	var request = active_from(npc)
	if request.is_empty(): return
	if joined and is_ready(request):
		_complete(npc, request)
		return
	active.erase(request)
	if joined:
		_log("%s：「頼みごとはもういいんだ。一緒に行こう。」" % npc.enemy_name, UiPalette.TEXT_DIM)
	else:
		_log("%sからの頼まれごと（%s）は、もう果たせない。" % [request.giver_name, short_title(request)], UiPalette.BAD)

func withdraw(request: Dictionary):
	if not active.has(request): return
	active.erase(request)
	rest_until[request.giver] = campaign.elapsed_turns + DECLINED_REST
	_log("%sからの頼まれごと（%s）を降りた。" % [request.giver_name, short_title(request)], UiPalette.TEXT_DIM)

func _complete(npc, request: Dictionary):
	var spec = REQUESTS[request.id]
	if spec.kind == "bring":
		var items = _carried(spec.target)
		for i in request.need: main.player.equipment_component.bag_data.remove_item(items[i])
		_log("%sを%dつ渡した。" % [_item_name(spec.target), request.need], UiPalette.TEXT)
	active.erase(request)
	fulfilled += 1
	rest_until[request.giver] = campaign.elapsed_turns + REST_TURNS
	npc.affection = clampi(npc.affection + GOODWILL, -100, 100)
	_log("%s：「助かったよ、ありがとう。これはお礼だ。」" % npc.enemy_name, UiPalette.GOOD)
	main.player.gold += request.gold
	_log("%dG を受け取った。" % request.gold, Color.GOLD)
	var item = main.world_objects._random_gear(1 + spec.tier * 2) if request.reward == "gear" else ItemDatabase.get_item_by_id(request.reward)
	if item:
		if main.player.equipment_component.add_to_bag(item):
			_log("%s を受け取った。" % item.name, Color.GOLD)
		else:
			main.spawn_world_item(item, main.player.position)
			_log("%s は鞄に入らず、足元に置いてもらった。" % item.name, Color.GOLD)
	main.player.gain_exp(REWARD_EXP[spec.tier])

# ------------------------------------------------------------------ talking

# The greeting may change with the favour; "" keeps the usual one.
func greeting(npc) -> String:
	var request = active_from(npc)
	if not request.is_empty():
		return "「おお、待っていたよ。どうだった？」" if is_ready(request) else "「頼んだ件は、どんな具合だい？」"
	if campaign.won: return ResidentLore.star_greeting(ResidentLore.role_of(npc), campaign.star())
	return ResidentLore.progress_greeting(ResidentLore.role_of(npc), campaign.cores.size(), campaign.REQUIRED_CORES)

func talk_options(npc) -> Array:
	var options = []
	var request = active_from(npc)
	if not request.is_empty():
		if not is_ready(request): options.append(REVIEW)
		else: options.append(HAND_OVER if REQUESTS[request.id].kind == "bring" else REPORT)
	elif not offer_from(npc).is_empty():
		options.append(ASK)
	if ResidentLore.TOPICS.has(ResidentLore.role_of(npc)): options.append(STORY)
	return options

# One line for the IN SIGHT list: [text, colour], or [] for nothing.
func mark_for(npc) -> Array:
	if npc.is_in_group("allies") or not npc.is_npc: return []
	var request = active_from(npc)
	if not request.is_empty():
		return ["頼まれた品を渡せる" if REQUESTS[request.id].kind == "bring" else "頼まれごとを報告できる", UiPalette.GOOD] if is_ready(request) else ["頼まれごと　%s" % progress_text(request), UiPalette.TEXT_DIM]
	if campaign.open_sky.is_abed(npc): return ["眠っている", UiPalette.TEXT_DIM]
	if NpcCrime.greeting_override(main, npc) != "" or offer_from(npc).is_empty(): return []
	return ["困りごとがあるようだ", UiPalette.ACCENT]

# Returns true when the choice belonged to this conversation.
func handle_choice(npc, option: String) -> bool:
	match option:
		ASK:
			var request = offer_from(npc)
			if request.is_empty(): return _end_talk()
			if active.size() >= MAX_ACTIVE:
				_say(npc, "「頼みたいことはあるんだが……もう手一杯のようだね。」\n頼まれごとは%dつまで。" % MAX_ACTIVE, [LEAVE])
			else:
				_say(npc, "%s\n\n%s" % [REQUESTS[request.id].ask, details(request)], [ACCEPT, DECLINE])
		ACCEPT:
			var request = offer_from(npc)
			if not request.is_empty() and active.size() < MAX_ACTIVE:
				offers.erase(npc.owner_tag)
				active.append(request)
				_log("%sの頼みを引き受けた：%s" % [request.giver_name, task_text(request)], UiPalette.ACCENT)
				_last_area = null
			_end_talk()
		REVIEW:
			_say(npc, "%s\n今の具合：%s" % [details(active_from(npc)), progress_text(active_from(npc))], [LEAVE, WITHDRAW])
		REPORT, HAND_OVER:
			var request = active_from(npc)
			if not request.is_empty() and is_ready(request): _complete(npc, request)
			_end_talk()
		WITHDRAW:
			withdraw(active_from(npc))
			_end_talk()
		STORY, MORE_STORY:
			_tell_story(npc)
		DECLINE, LEAVE:
			_end_talk()
		_:
			return false
	return true

func _tell_story(npc):
	var role = ResidentLore.role_of(npc)
	var topics: Array = ResidentLore.TOPICS.get(role, [])
	if topics.is_empty():
		_end_talk()
		return
	var step = int(_story_step.get(role, 0)) % topics.size()
	_story_step[role] = step + 1
	var topic = topics[step]
	if not heard.has(topic.id): heard.append(topic.id)
	_say(npc, "「%s」" % campaign.told(topic.line), [MORE_STORY, LEAVE] if step + 1 < topics.size() else [LEAVE])

func _say(npc, text: String, options: Array):
	main._talk_choice_npc = npc
	var game_ui = main.get_node_or_null("/root/GameUI")
	if game_ui: game_ui.show_dialog_menu("[%s]\n%s" % [npc.enemy_name, text], options)

func _end_talk() -> bool:
	main._end_player_turn(main._floor_epoch, "talk")
	return true

func _log(text: String, color: Color):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
