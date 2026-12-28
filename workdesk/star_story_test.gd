extends "res://workdesk/staffs_test.gd"

# The story of the fallen stars: its words are the same everywhere, nothing
# shown still speaks of the furnace, the letters are all in the font, and a save
# from before it is read with the names of today.

const OldNames = preload("res://world/old_names.gd")
const Heat = preload("res://world/furnace_heat.gd")
const Defs = preload("res://world/world_object_defs.gd")
const OLD := ["グミ", "千里眼の巻物", "路傍の祠", "ウォリアー", "メイジ", "ローグ", "見習いの測量士", "炉の", "深層の炉", "炉心", "封印", "の核」", "礎の核", "潮の核", "芽の核", "熾の核", "晶の核", "増幅装置", "熱を帯びた", "里の灯", "始まりの里", "冒険手帳", "試しの塔", "前の旅で倒れた", "接続反応", "最終迷宮", "守護者"]
# Files whose sentences are read line by line; the first part of a line alone
# would miss what is put together from pieces.
const FOLDERS := ["res://world", "res://ui", "res://actors", "res://actors/enemy", "res://items", "res://skills", "res://autoloads", "res://items/data"]
const KEEPS_OLD := ["old_names.gd"] # which has to know them

func shown_lines() -> Dictionary:
	var out = {}
	var word = RegEx.create_from_string("\"([^\"]*[^\\x00-\\x7f][^\"]*)\"")
	for folder in FOLDERS:
		for file in DirAccess.get_files_at(folder):
			if not file.get_extension() in ["gd", "tscn", "tres"] or file in KEEPS_OLD: continue
			var text = FileAccess.get_file_as_string(folder + "/" + file)
			for found in word.search_all(text): out["%s: %s" % [file, found.get_string(1)]] = found.get_string(1)
	return out

func words(node: Node) -> String:
	var out = ""
	for label in node.find_children("*", "Label", true, false) + node.find_children("*", "Button", true, false): out += label.text + "\n"
	for label in node.find_children("*", "RichTextLabel", true, false): out += label.get_parsed_text() + "\n"
	return out

func old_in(text: String) -> Array: return OLD.filter(func(word): return word in text)

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	var campaign = main.campaign
	var ui = root.get_node("GameUI")
	preload("res://actors/enemy/epithets.gd").chance = 0.0

	# --- the words
	var lines = shown_lines()
	var stale = lines.keys().filter(func(key): return not old_in(lines[key]).is_empty())
	check("no sentence speaks of the old story", lines.size() > 1500 and stale.is_empty(), "%d read, %s" % [lines.size(), stale])
	var font: Font = load("res://assets/fonts/WDXLLubrifontJPN-Regular.ttf")
	var missing = {}
	var told = "".join(campaign.DOMAINS.values().map(func(d): return d.core + d.effect)) + "".join(Defs.STELE_LORE) + "".join(Heat.RULES.values())
	for role in ResidentLore.TOPICS: for topic in ResidentLore.TOPICS[role]: told += topic.line + topic.note
	for key in lines: if key.begins_with("campaign_manager") or key.begins_with("furnace_") or key.begins_with("resident_lore") or key.begins_with("start_menu"): told += lines[key]
	told += words(ui.help_ui)
	for letter in told: if letter.unicode_at(0) > 32 and not font.has_char(letter.unicode_at(0)): missing[letter] = true
	check("the font has every letter of it", missing.is_empty(), str(missing.keys()))
	check("the help too tells the new story", "天底（てんてい）" in told and "夜の深さ" in words(ui.help_ui) and old_in(words(ui.help_ui)).is_empty(), str(old_in(words(ui.help_ui))))
	check("the keepers and the star have their names", EnemyDatabase.get_enemy_def("seal_warden_0").name == "礎の星守" and EnemyDatabase.get_enemy_def("furnace_guardian").name == "名なし星" and EnemyDatabase.get_enemy_def("warden_sprout").name == "星守の若芽")
	check("the residents are still known by theirs", ResidentLore.ROLE_BY_NAME.size() == 4 and ResidentLore.TOPICS.values().all(func(topics): return topics.all(func(topic): return topic.line != "" and topic.note.count("。") == 1)))

	# --- the journal, from the first day to the last
	for state in [[[], false, false], [[0, 2, 3], false, false], [[0, 2, 3], true, false], [[0, 2, 3], true, true]]:
		campaign.cores.assign(state[0]); campaign.guardian_defeated = state[1]; campaign.furnace_quiet = state[2]
		campaign.refresh_objective()
		campaign.show_journal()
		var page = words(campaign.modal) + campaign.objective.text
		check("the journal with %s" % str(state), "星図帳" in page and "天底" in page and old_in(page).is_empty(), str(old_in(page)))
		campaign.close_journal()
		await process_frame
	campaign.cores.clear(); campaign.guardian_defeated = false; campaign.furnace_quiet = false

	# --- a save from before
	var saver = root.get_node("SaveManager")
	campaign.requests.restore({"active": [{"id": "ether", "giver": "own_1", "giver_name": "鍛冶屋", "village": main._starting_village_pos, "place": "始まりの里", "need": 1, "have": 0, "gold": 5, "reward": "potion"}],
		"offers": {"own_2": {"id": "ether", "giver": "own_2", "giver_name": "宿の主人", "village": main._starting_village_pos, "place": "始まりの里", "need": 1, "have": 0, "gold": 5, "reward": "potion"}}, "heard": ["flame", "seals"]})
	check("a favour asked before names the village anew", campaign.requests.active[0].place == "見上げの里" and campaign.requests.offers["own_2"].place == "見上げの里" and campaign.requests.active[0].giver_name == "鍛冶屋")
	check("tales heard before are still heard", campaign.requests.heard == ["flame", "seals"])
	var ill = {"enemy_id": "goblin", "enemy_name": "熱を帯びた小鬼", "hp": 20, "max_hp": 30, "heat": {"heat": 5, "fevered": true}, "position_x": 0, "position_y": 0}
	var foe_again = main._deserialize_enemy(ill)
	check("a foe with the fever has it by its new name, once", foe_again.enemy_name == "星を呑んだ小鬼" and foe_again.fevered, foe_again.enemy_name)
	foe_again.free()
	var ground = Vector2(player.position / 32).floor()
	main.corpse_manager.restore([{"enemy_id": "goblin", "enemy_name": "熱を帯びた小鬼", "x": ground.x, "y": ground.y}, {"enemy_id": "seal_warden_2", "enemy_name": "潮の封印守", "x": ground.x + 1, "y": ground.y}],
		{"3_0": [{"enemy_id": "goblin", "enemy_name": "熱を帯びた小鬼"}]})
	var bodies = main.corpse_manager.corpses.map(func(corpse): return corpse.enemy_name)
	check("so do the bodies, and those that fell to a floor below", bodies == ["星を呑んだ小鬼", "潮の星守"] and main.corpse_manager.fallen["3_0"][0].enemy_name == "星を呑んだ小鬼", str(bodies))
	check("which the gravekeeper raises by the plain one", Heat.plain_name(bodies[0]) == "小鬼")
	var scroll = saver._serialize_item(ItemDatabase.get_item_by_id("scroll_return"))
	scroll.description = "家の灯が描かれた巻物。\n読むと、どこからでも始まりの里へ帰れる。一度きり。"
	check("a thing in the bag reads as a new one does", main._deserialize_item(scroll).description == ItemDatabase.get_item_by_id("scroll_return").description, main._deserialize_item(scroll).description)
	check("in both places things come from", ItemDatabase._get_fallback_items().any(func(item): return item.id == "scroll_return" and item.description == ItemDatabase.get_item_by_id("scroll_return").description))
	var fell = campaign.heroes.how_they_fell({"cause": "炉の守護者", "fell_at": "深層の炉 地下1階"})
	check("where and to whom someone fell", fell == "天底で名なし星に倒れた", fell)
	check("someone's own name is left alone", campaign.heroes.title({"name": "始まりの里", "class": 1, "level": 3}).begins_with("始まりの里"))

	# --- where things are kept has not moved
	check("the saves are where they were", ProjectSettings.get_setting("application/config/name") in ["Roguelike", "RoguelikeScratchTest"])
	var kept = campaign.serialize()
	check("under the names they had", ["cores", "guardian_defeated", "furnace_quiet", "pylons", "heat_turns", "heroes", "guardian"].all(func(key): return kept.has(key)))
	var title = load("res://ui/start_menu.tscn").instantiate()
	root.add_child(title)
	await process_frame
	check("the title is the new one", title.get_node("Content/TitleLabel").text == "名なしの星の測量士" and root.title == "名なしの星の測量士")
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
