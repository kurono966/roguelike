extends "res://workdesk/staffs_test.gd"

# A keeper that falls calls its star by its name, once, before the star is
# taken; and each of the five bears the sign of its star, on the map and in the
# list of what is in sight.

const SAID := {
	0: "礎の星守は、もう動かなくてよくなった。「……礎星」",
	2: "潮の星守は、最後に思い出した。「……潮星」",
	3: "芽の星守は、枯れた手を開いた。「……芽星」",
	4: "熾の星守は、やっと息をついた。「……熾星」",
	5: "晶の星守は、自分の名のように呼んだ。「……晶星」",
}

const StarGate = preload("res://world/star_gate.gd")

var campaign
var log_ui

func lines_since(mark: int) -> Array: return log_ui.log_history.slice(mark).map(func(entry): return str(entry))

func where(lines: Array, words: String) -> int:
	for i in lines.size(): if words in lines[i]: return i
	return -1

func keeper(branch: int, at := HERE + Vector2i(3, 0)):
	var one = campaign._spawn("seal_warden_%d" % branch, at)
	main._calculate_fov()
	return one

func fell(one):
	one.last_attacker = player
	one.hp = 0
	one.die()
	for i in 3: await process_frame

func drawn(one) -> Image: return one.get_node("Sprite2D").texture.get_image()

# How many pixels differ within a part of the picture.
func differs(a: Image, b: Image, part: Rect2i) -> int:
	var n = 0
	for x in range(part.position.x, part.end.x): for y in range(part.position.y, part.end.y): if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)): n += 1
	return n

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	player.exp_to_next_level = 1 << 40
	campaign = main.campaign
	log_ui = root.get_node("LogUI")
	preload("res://actors/enemy/epithets.gd").chance = 0.0

	# --- what they say
	check("each has words of its own", campaign.LAST_WORDS == SAID, str(campaign.LAST_WORDS))
	for branch in SAID:
		hall()
		main._current_branch = branch
		main.current_floor = 4
		var mark = log_ui.log_history.size()
		await fell(keeper(branch))
		var lines = lines_since(mark)
		var word = where(lines, SAID[branch])
		var found = where(lines, "%sを見つけた。" % campaign.DOMAINS[branch].core)
		check("%s: it remembers, then the star is found" % campaign.DOMAINS[branch].core, word >= 0 and found == word + 1 and campaign.cores.has(branch), "\n".join(lines))
		check("%s: a gate opens where it fell" % campaign.DOMAINS[branch].core, "星の門が開いた" in lines[found + 1] and StarGate.on_floor(main).get_grid() == HERE + Vector2i(3, 0))
		main.world_objects.clear_all()
		mark = log_ui.log_history.size()
		await fell(keeper(branch))
		check("%s: it is said only the first time" % campaign.DOMAINS[branch].core, where(lines_since(mark), "「……") < 0 and where(lines_since(mark), "を見つけた。") < 0, "\n".join(lines_since(mark)))
	campaign.cores.clear()
	hall()
	main._current_branch = 2
	main.current_floor = 3
	var before = log_ui.log_history.size()
	await fell(keeper(2))
	check("nor anywhere but where its star lies", where(lines_since(before), "「……") < 0 and campaign.cores.is_empty())

	# --- how they are told apart
	hall()
	var all = {}
	var i = 0
	for branch in SAID:
		all[branch] = keeper(branch, HERE + Vector2i(i * 2 - 4, -3))
		i += 1
	var plate = AsciiArtGenerator.SIGN_PLATE
	check("the sign lies between the face and the health bar", plate.position.y >= 14 and plate.end.y <= 26 and Rect2i(2, 2, 24, 28).encloses(plate), str(plate))
	var shapes = {}
	for branch in SAID:
		var rows = AsciiArtGenerator.WARDEN_SIGNS[branch]
		shapes["".join(rows)] = true
		check("%d: seven by five" % branch, rows.size() == 5 and rows.all(func(row): return row.length() == 7))
	check("five signs, no two alike", shapes.size() == 5)
	# In one colour they must still differ, by a good part of the plate.
	var close = []
	for a in SAID: for b in SAID:
		if a >= b: continue
		var n = differs(AsciiArtGenerator.create_warden_sprite(Color.WHITE, a).get_image(), AsciiArtGenerator.create_warden_sprite(Color.WHITE, b).get_image(), plate)
		if n < 24: close.append([a, b, n])
	check("told apart by shape and not by colour alone", close.is_empty(), str(close))
	var body = AsciiArtGenerator.create_ascii_sprite("Y", Color.WHITE).get_image()
	var signed = AsciiArtGenerator.create_warden_sprite(Color.WHITE, 0).get_image()
	check("the body is the one they had", differs(body, signed, Rect2i(0, 0, 32, 14)) == 0 and differs(body, signed, Rect2i(0, 26, 32, 6)) == 0 and differs(body, signed, Rect2i(21, 0, 11, 32)) == 0)
	for branch in SAID:
		var one = all[branch]
		check("%s shows its own" % one.enemy_name, drawn(one).get_data() == AsciiArtGenerator.create_warden_sprite(one.base_color.lightened(0.25), branch).get_image().get_data() and one._get_ascii_char() == "Y")
	var list = root.get_node("GameUI").entity_list_ui
	list.refresh_list()
	await process_frame
	var shown = list.find_children("*", "TextureRect", true, false).map(func(pic): return pic.texture)
	check("and so does the list of what is in sight", SAID.keys().all(func(branch): return all[branch].get_node("Sprite2D").texture in shown), str(shown.size()))
	var signs = list.find_children("*", "TextureRect", true, false).filter(func(pic): return "StarSign" in pic.name).map(func(pic): return pic.texture.get_image().get_data())
	check("which has the sign beside the name as well", signs.size() == 5 and SAID.keys().all(func(branch): return AsciiArtGenerator.create_warden_sign(all[branch].base_color.lightened(0.25), branch).get_image().get_data() in signs), str(signs.size()))
	check("on the map it is seen by its own light, on the plate", SAID.keys().all(func(branch):
		var lit = all[branch].get_node("Sprite2D/StarSign")
		return lit.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED and Rect2(plate).encloses(Rect2(lit.position + Vector2(16, 16), lit.texture.get_size()))))
	all[4].fevered = true
	check("(only ever one of them)", all[4].get_node("Sprite2D").get_children().filter(func(n): return "StarSign" in n.name).size() == 1)
	check("one that has swallowed a star keeps its sign", differs(drawn(all[4]), AsciiArtGenerator.create_ascii_sprite("Y", Color.WHITE).get_image(), plate) > 60)
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
