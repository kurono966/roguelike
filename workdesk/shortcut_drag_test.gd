extends SceneTree

# The nine shortcuts change places by being dragged onto one another, with the
# events a real mouse sends.

const SAVE := "user://shortcut_drag_test.cfg"

var fails := 0
var main
var ui
var player
var saver

func _initialize(): call_deferred("run")

func check(what: String, ok: bool, seen := ""):
	print("%s %s%s" % ["PASS" if ok else "FAIL", what, "" if ok or seen == "" else " -> " + seen])
	if not ok: fails += 1

func frames(count := 3): for i in count: await process_frame

func mouse(pos: Vector2, pressed = null, held := false):
	var event
	if pressed == null:
		event = InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT; event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = pos; event.global_position = pos
	root.push_input(event)

func at(key: int) -> Vector2: return ui.skill_bar_container.get_child(key - 1).get_global_rect().get_center()
func shown() -> Array: return ui.skill_bar_container.get_children().map(func(slot): return slot.get_node("SkillName").text)
func keys() -> Array: return player.skills_on_keys()

func lift(from: Vector2, to: Vector2):
	mouse(from); mouse(from, true)
	for step in 5: mouse(from.lerp(to, (step + 1) / 5.0), null, true)
	await process_frame

func drag(from: int, to: int):
	await lift(at(from), at(to))
	mouse(at(to), false)
	await frames()

func press(number: int):
	for pressed in [true, false]:
		var event = InputEventKey.new()
		event.keycode = KEY_0 + number; event.physical_keycode = KEY_0 + number; event.pressed = pressed
		root.push_input(event)

func fill(list: Array) -> Array:
	var out = list.duplicate()
	while out.size() < 9: out.append("")
	return out

func run():
	root.size = Vector2i(1152, 648)
	saver = root.get_node("SaveManager")
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main); current_scene = main
	await frames(8)
	main.set_process(false)
	ui = root.get_node("PlayerUi"); player = main.player
	player.equipment_component.equipment_data.items.clear()
	player.shortcuts.clear()
	player.base_known_skills.assign(["heal", "fireball", "lightning"]); player._update_known_skills()
	await frames()
	check("they start in the order of learning", keys() == fill(["heal", "fireball", "lightning"]), str(keys()))

	# --- one onto another
	await drag(1, 2)
	check("the one next to it changes places with it", keys() == fill(["fireball", "heal", "lightning"]), str(keys()))
	await drag(1, 3)
	check("so does one further off, and the one between stays", keys() == fill(["lightning", "heal", "fireball"]), str(keys()))
	check("the bar shows it", shown() == fill(["紫電", "癒やし", "火炎球"]), str(shown()))
	await drag(3, 1)
	check("and back", keys() == fill(["fireball", "heal", "lightning"]), str(keys()))
	await drag(1, 7)
	check("onto an empty one it moves over", keys() == ["", "heal", "lightning", "", "", "", "fireball", "", ""], str(keys()))
	check("the order of learning is not touched", player.base_known_skills == ["heal", "fireball", "lightning"] and player.known_skills == ["heal", "fireball", "lightning"])

	# --- what is no drag, or ends nowhere
	var before = keys()
	await drag(4, 2)
	check("an empty one cannot be lifted", keys() == before and ui._drag_ghost == null)
	await lift(at(2), Vector2(500, 300))
	check("while held it follows the mouse", ui._drag_ghost != null and ui._drag_ghost.get_rect().has_point(Vector2(500, 300)))
	check("and its place is pale", ui.skill_bar_container.get_child(1).modulate.a < 0.5)
	mouse(Vector2(500, 300), false)
	await frames()
	check("let go elsewhere it goes back", keys() == before and ui._drag_ghost == null and ui.skill_bar_container.get_child(1).modulate.a == 1.0)
	await lift(at(2), at(3))
	mouse(at(4))
	await frames()
	check("let go outside the window too", keys() == before and ui._drag_ghost == null)
	await lift(at(2), at(3))
	ui.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	mouse(at(3), false)
	await frames()
	check("and when the window is left", keys() == before and ui._drag_ghost == null)
	var turns = player.turn_counter
	var mp = player.mp
	await lift(at(2), at(5))
	for step in 3: mouse(at(5).lerp(at(2), (step + 1) / 3.0), null, true)
	mouse(at(2), false)
	await frames()
	check("put back where it was it is not used", keys() == before and player.mp == mp and player.turn_counter == turns and not main.target_manager.is_active())

	# --- the keys and the click follow
	player.mp = 50; player.max_mp = 50
	press(7)
	await frames()
	check("the key uses what lies on it now", main.target_manager.is_active() and main.target_manager.targeting_skill.id == "fireball")
	main.target_manager.cancel_targeting() if main.target_manager.has_method("cancel_targeting") else main.target_manager.cancel()
	press(1)
	await frames()
	check("an empty key uses nothing", not main.target_manager.is_active() and "そのスロットにスキルはありません。" in root.get_node("LogUI").log_rich_label.get_parsed_text())
	mouse(at(7)); mouse(at(7), true); mouse(at(7), false)
	await frames()
	check("a click still uses it", main.target_manager.is_active() and main.target_manager.targeting_skill.id == "fireball")
	main.target_manager.cancel_targeting() if main.target_manager.has_method("cancel_targeting") else main.target_manager.cancel()

	# --- skills that come with gear
	var staff = ItemDatabase.get_item_by_id("ice_staff")
	player.equipment_component.equipment_data.items.append(staff); player._update_known_skills()
	await frames()
	check("a skill from gear takes the first free key", keys()[0] == "iceball", str(keys()))
	await drag(1, 9)
	check("and can be moved like the others", keys() == ["", "heal", "lightning", "", "", "", "fireball", "", "iceball"], str(keys()))
	player.equipment_component.equipment_data.items.erase(staff); player._update_known_skills()
	await frames()
	check("with the gear off its key is empty", keys()[8] == "" and shown()[8] == "")
	player.base_known_skills.append("freeze"); player._update_known_skills()
	check("a new one goes to a free key", keys()[0] == "freeze", str(keys()))
	player.equipment_component.equipment_data.items.append(staff); player._update_known_skills()
	await frames()
	check("with it on again it is where it was put", keys() == ["freeze", "heal", "lightning", "", "", "", "fireball", "", "iceball"], str(keys()))

	# --- saves
	var arranged = keys()
	check("a save keeps the order", saver.save_game(player, main, SAVE))
	await main._load_game(SAVE)
	await frames()
	check("and gives it back", keys() == arranged, str(keys()))
	var data = saver.player_data(player)
	check("it goes along on the next journey", data.shortcuts.slice(0, 9) == player.shortcuts)
	data.erase("shortcuts")
	main._deserialize_player(player, data)
	await frames()
	check("an older save has them in the order of learning", keys() == fill(["heal", "fireball", "lightning", "freeze", "iceball"]), str(keys()))

	# --- more than nine
	player.base_known_skills.assign(["heal", "fireball", "lightning", "freeze", "explosion", "arrow_shot", "charge", "mug", "water_gun", "blank_shot", "acid_puddle"])
	player.equipment_component.equipment_data.items.clear()
	player.shortcuts.clear(); player._update_known_skills()
	await frames()
	check("nine have a key", keys() == player.base_known_skills.slice(0, 9), str(keys()))
	ui.start_drag_from_menu("blank_shot")
	mouse(at(4), null, true); mouse(at(4), false)
	await frames()
	check("one from the skill menu takes the key it is dropped on", keys()[3] == "blank_shot" and not "freeze" in keys(), str(keys()))
	ui.start_drag_from_menu("heal")
	mouse(at(2), null, true); mouse(at(2), false)
	await frames()
	check("or changes places if it had one", keys().slice(0, 2) == ["fireball", "heal"], str(keys()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
