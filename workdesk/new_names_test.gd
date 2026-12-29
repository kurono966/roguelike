extends "res://workdesk/staffs_test.gd"

# Sugar stars, the chart of whoever came before, the shrine and the trades by
# their new names: on the things themselves, wherever a name decides what
# happens, and in saves from before. What a player called something stays.

const OldNames = preload("res://world/old_names.gd")
const Defs = preload("res://world/world_object_defs.gd")
const Names = preload("res://autoloads/game_state.gd")
const THINGS := {"gummy": "金平糖", "silver_gummy": "銀の金平糖", "golden_gummy": "黄金の金平糖", "scroll_mapping": "先人の測量図"}
const WAS := {"gummy": "グミ", "silver_gummy": "銀のグミ", "golden_gummy": "黄金のグミ", "scroll_mapping": "千里眼の巻物"}
const TRADES := {0: "見習い測量士", 1: "元兵士", 2: "元盗人", 3: "星読み", 4: "素潜り", -1: "自由人"}
const TRADES_WERE := {0: "冒険者", 1: "戦士", 2: "盗賊", 3: "魔術師", 4: "泳ぎ手"}

var log_ui
var game_ui

func said_since(mark: int) -> String: return "\n".join(log_ui.log_history.slice(mark).map(func(entry): return str(entry)))

func in_bag(id: String) -> int: return player.equipment_component.bag_data.items.filter(func(item): return item.id == id).size()

func villager():
	var one = load("res://actors/enemy/enemy.tscn").instantiate()
	one.apply_definition(EnemyDatabase.get_enemy_def("villager"))
	one.position = Vector2(HERE + Vector2i(1, 0)) * 32
	one.add_to_group("npcs"); one.add_to_group("entities")
	main.add_child(one)
	return one

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	log_ui = root.get_node("LogUI")
	game_ui = root.get_node("GameUI")
	var bag = player.equipment_component.bag_data

	# --- the things
	for id in THINGS:
		var item = ItemDatabase.get_item_by_id(id)
		var spare = ItemDatabase._get_fallback_items().filter(func(one): return one.id == id)[0]
		check("%s is called so in both places" % THINGS[id], item.name == THINGS[id] and spare.name == THINGS[id], "%s / %s" % [item.name, spare.name])
	for one in [ItemDatabase.get_item_by_id("gummy"), ItemDatabase._get_fallback_items().filter(func(i): return i.id == "gummy")[0]]:
		check("its shape puzzles the children, and it still feeds", one.description.begins_with("星を知らない子どもは、これが何の形か知らない。\n") and "お腹が膨れる" in one.description and one.restore_hunger > 0, one.description)
	for one in [ItemDatabase.get_item_by_id("scroll_mapping"), ItemDatabase._get_fallback_items().filter(func(i): return i.id == "scroll_mapping")[0]]:
		check("the chart is someone's work, and still shows it all", one.description == "前にここを測った誰かの、丁寧な線が残っている。\nマップ全体を明らかにする。", one.description)
	check("the art of far sight keeps its name", load("res://actors/traits.gd").KINDS.clairvoyance.name == "千里眼")
	check("three looks of sugar", [["gummy", "silver_gummy"], ["gummy", "golden_gummy"], ["silver_gummy", "golden_gummy"]].all(func(two): return ItemLooks.ART[two[0]] != ItemLooks.ART[two[1]]))
	for told in {"plate_armor": "元兵士", "mage_robe": "星読み", "thief_cloak": "元盗人"}:
		var trade = {"plate_armor": "元兵士", "mage_robe": "星読み", "thief_cloak": "元盗人"}[told]
		check("%s says whose first gear it is" % told, "%sの初期装備。" % trade in ItemDatabase.get_item_by_id(told).description and ItemDatabase._get_fallback_items().any(func(i): return i.id == told and "%sの初期装備。" % trade in i.description))
	check("the cloak is still a thief's", ItemDatabase.get_item_by_id("thief_cloak").name == "盗賊の外套")

	# --- eating them
	for id in ["gummy", "silver_gummy", "golden_gummy"]:
		bag.clear(); bag.add_item(ItemDatabase.get_item_by_id(id).duplicate(true))
		player.hunger = 10; player.hp = player.max_hp
		var mark = log_ui.log_history.size()
		main._current_game_state = 0; main._is_processing_action = false
		player.use_item(bag.items[0])
		check("eating %s is told by its name" % THINGS[id], "%sを食べた" % THINGS[id] in said_since(mark) and in_bag(id) == 0, said_since(mark))

	# --- a companion for a silver one: asked for, offered and taken by one and the same name
	# (the second telling of it, in npc_manager.gd, is not in use; it is set up here)
	var spare_keeper = load("res://world/npc_manager.gd").new()
	main.add_child(spare_keeper)
	spare_keeper.setup(main)
	for keeper in [main, spare_keeper]:
		var answer = "_handle_dialog_choice" if keeper == main else "handle_dialog_choice"
		hall()
		bag.clear(); bag.add_item(ItemDatabase.get_item_by_id("silver_gummy").duplicate(true))
		var one = villager()
		keeper._show_recruitment_demand(one)
		await process_frame
		var asked = game_ui.dialog_menu.find_children("*", "Label", true, false).map(func(n): return n.text) + game_ui.dialog_menu.find_children("*", "RichTextLabel", true, false).map(func(n): return n.get_parsed_text())
		var offered = game_ui.dialog_menu.find_children("*", "Button", true, false).map(func(n): return n.text)
		check("the villager asks for it by name", asked.any(func(text): return "「銀の金平糖」をいただけないでしょうか" in text), str(asked).left(300))
		check("and it can be answered so", offered.any(func(text): return "銀の金平糖を渡す" in text), str(offered))
		keeper._talk_choice_npc = one
		var mark = log_ui.log_history.size()
		main._current_game_state = 0; main._is_processing_action = false
		await keeper.call(answer, "銀の金平糖を渡す")
		check("it is handed over and they come along", one.is_in_group("allies") and in_bag("silver_gummy") == 0 and "銀の金平糖 を渡した。" in said_since(mark), said_since(mark))
		hall()
		one = villager()
		keeper._talk_choice_npc = one
		mark = log_ui.log_history.size()
		main._current_game_state = 0; main._is_processing_action = false
		await keeper.call(answer, "銀の金平糖を渡す")
		check("without one they stay", not one.is_in_group("allies") and "銀の金平糖 を持っていません！" in said_since(mark), said_since(mark))
	game_ui.dialog_menu.visible = false

	# --- trades
	check("the trades have their new names", TRADES.keys().all(func(id): return Names.CLASS_NAMES[id] == TRADES[id]), str(Names.CLASS_NAMES))
	var page = load("res://ui/character_creation.tscn").instantiate()
	root.add_child(page)
	await process_frame
	var heading = page.get_node("Panel/VBoxContainer/Title").text
	var buttons = ["BtnBalanced", "BtnWarrior", "BtnRogue", "BtnMage", "BtnSwimmer"].map(func(n): return page.get_node("Panel/VBoxContainer/ClassContainer/" + n))
	check("the page where one begins says the same", heading == "測量士になる前" and range(5).all(func(i): return buttons[i].text == TRADES[i]), "%s %s" % [heading, buttons.map(func(b): return b.text)])
	check("no name is wider than its button", buttons.all(func(b): return b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x <= b.size.x), str(buttons.map(func(b): return b.size.x)))
	page.free()

	# --- the shrine and the stones
	check("the shrine", Defs.DEFS.shrine.name == "星見の祠" and Defs.DEFS.shrine.desc == "昔の旅人が、星に無事を祈った祠。灯明がともっている。祈れば深手まで癒える。")
	check("three more words in stone", Defs.STELE_LORE.size() == 9 and ["「魔物とは、落ちた星のかけらを呑んだものなり」", "「名のない星は、呼ばれるのを待っている」", "「測った者の線は、帰らぬ後も道となる」"].all(func(line): return line in Defs.STELE_LORE))
	check("whoever is frozen in the ice was no apprentice", Defs.DEFS.frozen_traveler.name == "氷漬けの冒険者")

	# --- the font, and room for the longer names
	var font: Font = load("res://assets/fonts/WDXLLubrifontJPN-Regular.ttf")
	var letters = "".join(THINGS.values()) + "".join(TRADES.values()) + "".join(Defs.STELE_LORE) + Defs.DEFS.shrine.name + Defs.DEFS.shrine.desc + "測量士になる前"
	for id in THINGS: letters += ItemDatabase.get_item_by_id(id).description
	for words in main.campaign.LAST_WORDS.values(): letters += words
	letters += "".join(preload("res://world/furnace_guardian.gd").NAMES.values()) + "降りそそいだ！光の帳が、遠くからの攻撃を散らした。星屑を投げつけた！重い光がのしかかる！道しるべの星をたどり、空のいちばん底へ。天底をあとにした。"
	var missing = {}
	for letter in letters: if letter.unicode_at(0) > 32 and not font.has_char(letter.unicode_at(0)): missing[letter] = true
	check("the font has every letter", missing.is_empty(), str(missing.keys()))
	var grids = game_ui.find_children("*", "", true, false).filter(func(n): return n.has_method("_fit_name_in_box"))
	check("(there are grids to look at)", not grids.is_empty())
	for grid in grids:
		var small = []
		for id in THINGS:
			var fit = grid._fit_name_in_box(THINGS[id], Vector2(grid.cell_size, grid.cell_size))
			var face = grid.get_theme_font("font", "Label")
			var widest = Array(str(fit[0]).split("\n")).map(func(line): return face.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fit[1]).x).max()
			if widest > grid.cell_size - 4 or fit[1] < 9 or str(fit[0]).replace("\n", "") != THINGS[id]: small.append([id, fit, widest])
		check("the names fit one cell of the bag", small.is_empty(), str(small))

	# --- a save from before
	var saver = root.get_node("SaveManager")
	bag.clear()
	for id in THINGS: bag.add_item(ItemDatabase.get_item_by_id(id).duplicate(true))
	bag.add_item(ItemDatabase.get_item_by_id("plate_armor").duplicate(true))
	var written = JSON.parse_string(JSON.stringify(bag.items.map(func(item): return saver._serialize_item(item))))
	for entry in written:
		if WAS.has(entry.id): entry.name = WAS[entry.id]
		if entry.id == "plate_armor": entry.description = "[防具] 重厚な金属の鎧。\nウォリアーの初期装備。\n最大HPが上昇する。"
	var told_before = {"gummy": "甘いお菓子。\n少しだけお腹が膨れる。", "silver_gummy": "上質な素材で作られたグミ。\n空腹を大いに満たす。", "golden_gummy": "光り輝く伝説のグミ。\n空腹と体力を完全に回復する。", "scroll_mapping": "フロアの構造を見通す巻物。\nマップ全体を明らかにする。"}
	for entry in written: if told_before.has(entry.id): entry.description = told_before[entry.id]
	var read = written.map(func(entry): return main._deserialize_item(entry))
	check("things saved by their old names come back by the new", read.all(func(item): return not THINGS.has(item.id) or item.name == THINGS[item.id]), str(read.map(func(item): return item.name)))
	check("so does the text about gear", read.any(func(item): return item.id == "plate_armor" and "元兵士の初期装備。" in item.description and not "ウォリアー" in item.description))
	check("and what is told of the sweets and the chart", read.all(func(item): return not told_before.has(item.id) or item.description == ItemDatabase.get_item_by_id(item.id).description), str(read.map(func(item): return item.description)))
	check("they are still the same things", read.map(func(item): return item.id) == bag.items.map(func(item): return item.id))
	check("a shrine carried about, too", OldNames.of_thing("路傍の祠") == "星見の祠" and OldNames.of_thing("深層の炉") == "天底")

	var state = root.get_node("GameState")
	var path = "user://names_test.cfg"
	state.player_name = "戦士グミ"
	for id in TRADES_WERE:
		state.player_class = id
		saver.save_game(player, main, path)
		var text = FileAccess.get_file_as_string(path)
		var old = text.replace("role=\"%s\"" % TRADES[id], "role=\"%s\"" % TRADES_WERE[id])
		var file = FileAccess.open(path, FileAccess.WRITE); file.store_string(old); file.close()
		var summary = saver.read_summary(path)
		check("a record of the %s is one of the %s" % [TRADES_WERE[id], TRADES[id]], old != text and summary.role == TRADES[id] and summary.name == "戦士グミ", str(summary))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check("only a whole word is changed", OldNames.of_trade("氷漬けの冒険者") == "氷漬けの冒険者" and OldNames.of_trade("デバッグ") == "デバッグ" and OldNames.of_thing("グミの木") == "グミの木" and OldNames.renewed("氷漬けの冒険者") == "氷漬けの冒険者")
	check("nobody's own name is touched", main.campaign.heroes.title({"name": "冒険者", "class": 2, "level": 3}) == "冒険者（元盗人 Lv.3）", main.campaign.heroes.title({"name": "冒険者", "class": 2, "level": 3}))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
