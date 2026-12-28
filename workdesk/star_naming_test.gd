extends SceneTree

# The star at the bottom is given its name: the page itself, what the name is
# used for afterwards, and the memory of it in later journeys. Everything is
# written to files of the test's own.

const NamedStars = preload("res://world/named_stars.gd")
const OWN := "user://star_naming_own.cfg"
const AUTO := "user://star_naming_auto.cfg"
const OLD := "user://star_naming_before.cfg"
const MIDWAY := "user://star_naming_midway.cfg"
const STARS := "user://star_naming_stars.cfg"

var fails := 0
var main
var campaign
var player
var saver
var log_ui

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, seen := ""):
	print("%s %s%s" % ["PASS" if ok else "FAIL", what, "" if ok or seen == "" else " -> " + seen])
	if not ok: fails += 1

func clean_up():
	for path in [OWN, AUTO, OLD, MIDWAY, STARS]: if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func frames(count := 3): for i in count: await process_frame

func key(code: int, letter := "", echo := false):
	for pressed in [true, false]:
		var event = InputEventKey.new()
		event.keycode = code; event.physical_keycode = code; event.pressed = pressed; event.echo = echo and pressed
		if letter != "" and pressed: event.unicode = letter.unicode_at(0)
		root.push_input(event)

func write(text: String): for letter in text: key(OS.find_keycode_from_string(letter.to_upper()) if letter.unicode_at(0) < 128 else KEY_UNKNOWN, letter)

func words(node: Node) -> String:
	return "\n".join(node.find_children("*", "", true, false).filter(func(n): return n is Label or n is Button).map(func(n): return n.text))

func button(node: Node, caption: String) -> Button:
	for found in node.find_children("*", "Button", true, false): if found.text == caption: return found
	return null

func said() -> String: return log_ui.log_rich_label.get_parsed_text()
func stored() -> Array: return main.named_stars.records()

func start(keep := ""):
	if is_instance_valid(main):
		main.queue_free()
		await frames(2)
	log_ui.log_history.clear(); log_ui._update_display()
	root.get_node("GameState").resume_path = keep
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	campaign = main.campaign; player = main.player
	campaign.victory_saver = func(): saver.save_game(player, main, OWN) # never where the player keeps theirs
	if keep == "": player.exp_to_next_level = 1 << 40 # no choices to make in between
	await frames(4)
	for i in 400:
		if not paused: break
		await process_frame
	main.set_process(false)

func go_to_bottom():
	campaign.cores.assign([0, 2, 4])
	campaign.enter_final()
	await frames(2)

func beat_it():
	var foe = campaign._find_enemy("furnace_guardian")
	foe.last_attacker = player; foe.hp = 0; foe.die()
	await frames(2)

func open():
	player.position = Vector2(campaign.FURNACE + Vector2i.DOWN) * 32
	key(KEY_ENTER)
	await process_frame
	if campaign.naming: campaign.naming.pace = 0.0

func finish_words():
	for i in 12:
		if campaign.naming == null: break
		await frames(3)
		key(KEY_ENTER)

func call_it(name: String):
	await open()
	campaign.naming.field.text = name
	campaign.naming._weigh()
	campaign.naming.decide.pressed.emit()
	button(campaign.naming, "そう呼ぶ").pressed.emit()
	await finish_words()
	await frames(2)

func run():
	seed(5)
	root.size = Vector2i(1152, 648)
	saver = root.get_node("SaveManager"); log_ui = root.get_node("LogUI")
	saver.own_path = OWN; saver.auto_path = AUTO; saver.old_auto_path = OLD
	NamedStars.path = STARS
	clean_up()
	saver.autosave_enabled = true
	root.get_node("GameState").player_name = "旅の[b]人"
	var star_line = "落ちなかった星が、ひとつだけある。"

	# --- the name of whoever gives it
	var creation = load("res://ui/character_creation.tscn").instantiate()
	root.add_child(creation)
	await process_frame
	creation.name_edit.get_parent().show(); creation.name_edit.text = ""; creation.name_edit.grab_focus()
	await process_frame
	write("lil")
	check("an l is a letter where names are written", creation.name_edit.text == "lil" and log_ui.display_mode == log_ui.DisplayMode.NORMAL, creation.name_edit.text)
	creation.free()

	# --- what counts as a name
	check("edges and line breaks go", NamedStars.clean("　 ほ し\n\r　\t") == "ほ し", NamedStars.clean("　 ほ し\n\r　\t"))
	check("nothing is no name", ["", "   ", "　　", "\n", "\u200b\u200b", "\u3000\u00a0"].all(func(text): return NamedStars.clean(text) == ""))
	check("ten letters at most, and no space left at the cut", NamedStars.clean("あいうえおかきくけこさし") == "あいうえおかきくけこ" and NamedStars.clean("あいうえおかきくけ　こ") == "あいうえおかきくけ")

	# --- the first journey ever: no file
	await start()
	check("without a file it starts like any other", campaign.in_home() and not star_line in said() and stored().is_empty())
	check("under a sky with nothing in it", campaign.sky.places.is_empty())
	await go_to_bottom()
	check("a scene from before it is calm has no page", not campaign.guardian_defeated)
	player.position = Vector2(campaign.FURNACE + Vector2i.DOWN) * 32
	campaign.interact()
	check("nor does a restless star listen", campaign.naming == null and not paused)
	var kills = campaign.kills
	var exp_before = player.exp + player.level * 1000
	await beat_it()
	check("the star is not struck dead", "名なし星は、光るのをやめて、こちらを見ている。" in said() and not "倒した" in said(), said())
	check("and leaves no body", main.corpse_manager.corpses.is_empty() and campaign._find_enemy("furnace_guardian") == null)
	check("though the fight counts as it did", campaign.kills == kills + 1 and player.exp + player.level * 1000 > exp_before)
	await create_timer(1.8).timeout
	check("it waits at its place", campaign.world_overlay.star_at == Vector2(campaign.FURNACE) * 32)
	check("the goal says what to do", "隣でEnterを押して名前をつける" in campaign.objective.text)

	# --- the page, and going back
	await open()
	var page = campaign.naming
	check("Enter beside it opens the page", page != null and paused and "この星には、まだ名前がない。" in words(page))
	check("with both choices", button(page, "この名前で呼ぶ") != null and button(page, "まだ考える") != null)
	check("an empty name cannot be chosen", page.decide.disabled and page.field.has_focus() and page.field.is_editing())
	key(KEY_ENTER)
	check("nor with Enter", campaign.naming == page and page.stage == page.WRITING and page.field.has_focus())
	write("lijkm hq@")
	check("the game's keys are only letters here", page.field.text == "lijkm hq@" and log_ui.display_mode == log_ui.DisplayMode.NORMAL and not is_instance_valid(campaign.modal) and not root.get_node("GameUI").is_visible, page.field.text)
	page.field.text = "　 　"; page._weigh()
	check("spaces are no name", page.decide.disabled)
	page._ask()
	check("whichever way it is asked", page.stage == page.WRITING)
	key(KEY_ESCAPE)
	await frames(2)
	check("Esc leaves all as it was", campaign.naming == null and not paused and not campaign.furnace_quiet and campaign.star_name == "" and stored().is_empty() and not campaign.has_way_home())
	check("and the other screens hear again", log_ui.process_mode == Node.PROCESS_MODE_ALWAYS and root.get_node("GameUI").process_mode == Node.PROCESS_MODE_ALWAYS)
	await open()
	button(campaign.naming, "まだ考える").pressed.emit()
	await frames(2)
	check("so does thinking it over", campaign.naming == null and not paused and not campaign.furnace_quiet)

	# --- left in the middle, and taken up again
	await open()
	write("half")
	check("a save can be made with the page open", saver.save_game(player, main, MIDWAY))
	campaign._close_naming()
	await start(MIDWAY)
	check("it comes back to the same scene", main._current_branch == campaign.FINAL_BRANCH and campaign.guardian_defeated and not campaign.furnace_quiet and campaign._find_enemy("furnace_guardian") == null)
	check("with no word of an earlier star", not star_line in said())
	await open()
	page = campaign.naming
	check("where the star still has no name", page != null and page.field.text == "")

	# --- long names, and the Enter that settles Japanese letters
	write("ほしのこどもたちはねむる")
	check("no more than ten letters go in", page.field.text == "ほしのこどもたちはね", page.field.text)
	page.field.text = "ひかり"; page._weigh()
	page._was_composing = true; page._watch_composing()
	key(KEY_ENTER)
	check("the Enter that settles letters does nothing else", page.stage == page.WRITING and page.field.has_focus())
	key(KEY_ESCAPE)
	check("nor the Esc that takes them back", campaign.naming == page)
	page._composed_at = -100000; page._was_composing = false
	key(KEY_ENTER, "", true)
	check("nor one held down", page.field.has_focus())
	key(KEY_ENTER)
	check("a plain Enter leads to the choice, without making it", page.stage == page.WRITING and page.decide.has_focus())

	# --- the second question, letters that mean something elsewhere, and the answer
	var odd = "[b]%s\"\\[/"
	page.field.text = odd; page._weigh()
	key(KEY_ENTER)
	await process_frame
	check("it is asked once more", page.stage == page.ASKING and "この星を「%s」と呼ぶ。" % odd in words(page), words(page))
	check("with going back first at hand", button(page, "もう一度考える").has_focus())
	key(KEY_ESCAPE)
	check("back to the letters as they were", page.stage == page.WRITING and page.field.text == odd and not campaign.furnace_quiet)
	page.decide.pressed.emit()
	button(page, "そう呼ぶ").pressed.emit()
	check("the star answers", page.stage == page.ANSWERED and page.step == 0 and page._said.map(func(l): return l.text) == ["――%s。" % odd, "星は、はじめて返事をした。", "引き寄せられていた星が、ひとつずつ昇っていく。"], str(page._said.map(func(l): return l.text)))
	for expected in [1, 2]:
		await frames(3)
		key(KEY_ENTER)
		check("line after line (%d)" % expected, page.step == expected and not campaign.furnace_quiet)
	key(KEY_ESCAPE)
	check("and nothing breaks it off", campaign.naming == page and page.step == 2)
	await finish_words()
	await frames(2)
	check("only then is it named", campaign.naming == null and not paused and campaign.furnace_quiet and campaign.star_name == odd and campaign.has_way_home() and not campaign.won)
	check("the log says it letter by letter", "星に「%s」と名前をつけた。" % odd in said(), said())
	check("and the goal", odd in campaign.objective.text)
	var first_run = main.run_id
	check("it is written down", stored().size() == 1 and stored()[0].name == odd and stored()[0].by == "旅の[b]人" and stored()[0].level == player.level and stored()[0].loop == 1 and stored()[0].run == first_run and stored()[0].date.count("/") == 2, str(stored()))
	check("and in the journey's own record", saver.read_summary(AUTO).get("star", "") == odd)
	campaign.interact()
	check("it is asked no second time", campaign.naming == null)

	# --- home
	campaign.return_home()
	await frames(2)
	var shown = words(campaign.modal)
	check("the victory speaks its name", campaign.won and "いちばん明るいのが、%sだ。" % odd in shown and "名前をつけた星：%s" % odd in shown and not "名なし星" in shown, shown)
	check("so does the record", campaign.record.star == odd and "星：%s" % odd in saver.describe({"kind": "", "summary": saver._summarize(player, main, root.get_node("GameState"))})[0])
	campaign.go_on()
	await frames(2)
	for role in ["elder", "guard", "villager", "innkeeper"]:
		var greeting = ResidentLore.star_greeting(role, campaign.star())
		check("the %s calls it that" % role, odd in greeting and greeting.begins_with("「") and greeting.ends_with("」"), greeting)
	var person = campaign._spawn("villager", main.tile_map.local_to_map(player.position) + Vector2i(1, 0))
	person.is_npc = true; person.owner_tag = "nobody"
	check("whoever is spoken to", campaign.requests.greeting(person) == ResidentLore.star_greeting("villager", odd), campaign.requests.greeting(person))
	person.queue_free()
	campaign.requests.heard.assign(["bellows"])
	campaign.show_journal()
	shown = words(campaign.modal)
	check("the journal has a list of them", "名前をつけた星" in shown and "・%s　旅の[b]人（Lv.%d・1周目）" % [odd, player.level] in shown, shown)
	check("and no nameless star any more", not "名なし星" in shown, shown)
	campaign.close_journal()
	check("it hangs over the village", campaign.sky.visible and campaign.sky.places.size() == 1)
	check("kept in an ordinary save", saver.save_game(player, main, OWN))
	campaign.restore({})
	check("(a new campaign has none)", campaign.star() == "名なし星")
	campaign.restore(saver.load_game(OWN).world.campaign)
	check("and read again", campaign.star_name == odd and campaign.furnace_quiet and campaign.won)

	# --- the same journey from the older save, with another name
	await start(MIDWAY)
	check("the older save is the same journey", main.run_id == first_run and campaign.star_name == "")
	await call_it("  ポチ　")
	check("named again, it takes the place of the first", stored().size() == 1 and stored()[0].name == "ポチ" and campaign.star_name == "ポチ", str(stored()))

	# --- a new journey
	await start()
	check("a new journey begins with it", "%sポチだ。" % star_line in said(), said())
	var lines = Array(said().split("\n")).filter(func(line): return line != "")
	check("before anything else", star_line in lines[0], str(lines))
	check("the star itself has no name here", campaign.star_name == "" and campaign.star() == "名なし星" and main.run_id != first_run)
	await go_to_bottom()
	check("no stars down there", not campaign.sky.visible)
	await beat_it()
	await call_it("タマ")
	check("another journey adds another", stored().map(func(star): return star.name) == ["ポチ", "タマ"], str(stored()))

	# --- fifty at most
	var many = []
	for i in 53: many.append({"name": "星%d" % i, "by": "旅人", "level": 3, "loop": 1, "date": "2026/12/28", "run": 1000 + i})
	var config = ConfigFile.new()
	config.set_value("named", "stars", many); config.save(STARS)
	check("no more than fifty are remembered", stored().size() == 50 and stored()[0].name == "星3")
	main.named_stars.write_down("いちばん")
	check("the oldest makes room", stored().size() == 50 and stored()[0].name == "星4" and stored()[-1].name == "いちばん")
	await start()
	campaign.sky.refresh()
	var places = campaign.sky.places
	check("fifty small stars", campaign.sky.visible and places.size() == 50)
	var view = root.get_visible_rect().size
	check("high up, apart from each other", places.all(func(p): return p[0].y < view.y * 0.3 and p[0].x < view.x and places.all(func(q): return p == q or p[0].distance_to(q[0]) >= 7.0)), "%s %s" % [view, places.map(func(p): return p[0])])
	check("pale", places.all(func(p): return p[2].a <= 0.75))
	var written = campaign.goal_lines.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and l.text != "").map(func(l): return l.get_global_rect())
	check("beside the words, not on them", not written.is_empty() and not places.any(func(p): return written.any(func(rect): return rect.has_point(p[0]))))
	check("and in nobody's way", campaign.sky._sky.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var before = places.duplicate(true)
	campaign.sky._laid_for = []; campaign.sky.refresh()
	check("each at its own place", campaign.sky.places == before)
	campaign.show_journal()
	check("the list holds them all, the latest first", words(campaign.modal).find("・いちばん") in range(0, words(campaign.modal).find("・星52")) and "・星4　" in words(campaign.modal))
	campaign.close_journal()

	# --- a file that is broken, or holds something else
	for junk in ["[named\nstars=[{", "\u0001\u0002not a file at all", "[named]\n\nstars=\"nothing\"\n", "[named]\n\nstars=[1, null, {\"name\": 3}, {\"name\": \"\", \"by\": \"a\", \"level\": 1, \"loop\": 1, \"date\": \"\", \"run\": 1}]\n", ""]:
		var file = FileAccess.open(STARS, FileAccess.WRITE); file.store_string(junk); file.close()
		check("nothing is made of %s" % junk.left(14).c_escape(), stored().is_empty())
	await start()
	check("and the journey starts all the same", campaign.in_home() and not paused and not star_line in said() and campaign.sky.places.is_empty())
	check("the next name mends it", main.named_stars.write_down("なおった") and stored().size() == 1)

	# --- saves from before there were names
	var past = campaign.serialize()
	past.erase("star_name")
	past.merge({"cores": [0, 2, 3], "guardian_defeated": true, "furnace_quiet": true, "won": true, "going_on": true}, true)
	campaign.restore(past)
	check("a star already at peace stays nameless", campaign.furnace_quiet and campaign.star_name == "" and campaign.star() == "名なし星")
	check("people call it that", "名なし星" in ResidentLore.star_greeting("elder", campaign.star()))
	campaign.show_journal()
	check("the journal reads as it did", "名なし星に名前がつき、空に星が戻った。" in words(campaign.modal))
	campaign.close_journal()
	campaign.won = false; campaign.going_on = false
	main._current_branch = campaign.FINAL_BRANCH; main.current_floor = 1
	player.position = Vector2(campaign.FURNACE + Vector2i.DOWN) * 32
	check("and nobody asks for a name", campaign.interact() and campaign.naming == null and not paused and campaign.has_way_home())
	past.furnace_quiet = false; past.won = false; past.going_on = false
	campaign.restore(past)
	check("one that only lay beaten can be named still", campaign.interact() and campaign.naming != null)
	campaign._close_naming()
	main.corpse_manager.restore([{"enemy_id": "furnace_guardian", "enemy_name": "炉の守護者", "x": 25, "y": 23}])
	check("and lies there dead no longer", main.corpse_manager.corpses.is_empty())

	# --- run by itself, a scene writes nothing down
	saver.autosave_enabled = false
	main.named_stars.write_down("だれか")
	check("only a journey from the title is remembered", stored().is_empty())
	saver.autosave_enabled = true
	check("the file is as it was", stored().map(func(star): return star.name) == ["なおった"])
	clean_up()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
