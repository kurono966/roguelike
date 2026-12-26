extends SceneTree

# Nothing on the map may be mistaken for something else: every item has a
# drawing of its own, and none looks like a creature, a person or an object.

const Defs = preload("res://world/world_object_defs.gd")
const HERO_COLORS = [Color(1.0, 0.95, 0.70), Color(0.95, 0.85, 0.60), Color(0.60, 0.95, 0.75), Color(0.75, 0.75, 1.0), Color(0.50, 0.90, 1.0)]
var fails := 0

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize():
	call_deferred("run")

func shape(img: Image) -> String:
	img = img.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != 32: img.resize(32, 32, Image.INTERPOLATE_NEAREST)
	var bits = ""
	for y in 32:
		for x in 32:
			var c = img.get_pixel(x, y)
			bits += "1" if c.a > 0.5 and c.v > 0.2 else "0"
	return bits

func look(img: Image) -> String:
	img = img.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != 32: img.resize(32, 32, Image.INTERPOLATE_NEAREST)
	return Marshalls.raw_to_base64(img.get_data())

func run():
	var creatures = {}  # shape -> who
	var people = {}     # id -> colour shown
	for id in EnemyDatabase._get_enemy_map().keys():
		var def = EnemyDatabase.get_enemy_def(id)
		var e = load("res://actors/enemy/enemy.tscn").instantiate()
		e.apply_definition(def)
		e.enemy_id = id
		e.is_npc = EnemyDatabase.get_enemy_def(id).get("is_npc", false)
		root.add_child(e)
		creatures[shape(e.get_node("Sprite2D").texture.get_image())] = id
		if def.get("is_npc", false): people[id] = def.color.lightened(0.25)
		e.free()
	creatures[shape(AsciiArtGenerator.create_ascii_sprite("@", HERO_COLORS[0], true).get_image())] = "hero"

	var objects = {}
	for kind in Defs.DEFS: objects[shape(Defs.get_texture(kind).get_image())] = kind

	var missing = []
	var taken = []
	var twins = []
	var bad_letters = []
	var seen = {}
	var items = {}
	for item in ItemDatabase.get_all_items(): items[item.id] = item
	for id in items:
		var item = items[id]
		if ItemLooks.key_of(item) != id: missing.append(id)
		var img = ItemLooks.texture_of(item).get_image()
		var s = shape(img)
		if creatures.has(s): taken.append("%s=%s" % [id, creatures[s]])
		if objects.has(s): taken.append("%s=%s" % [id, objects[s]])
		var l = look(img)
		if seen.has(l): twins.append("%s=%s" % [id, seen[l]])
		seen[l] = id
	for key in ItemLooks.ART:
		var rows = ItemLooks.ART[key]
		for row in rows:
			if row.length() != rows[0].length() or row.length() > 14 or rows.size() > 14: bad_letters.append(key + " size")
			for ch in row:
				if ch != "." and not Defs.PALETTE.has(ch) and not ItemLooks.MORE_COLORS.has(ch): bad_letters.append(key + " " + ch)
	check("there are items to look at", items.size() >= 40, str(items.size()))
	check("every item has a drawing", missing.is_empty(), str(missing))
	check("no item looks like a creature, a person or an object", taken.is_empty(), str(taken))
	check("no two items look the same", twins.is_empty(), str(twins))
	check("the drawings are well formed", bad_letters.is_empty(), str(bad_letters))

	# Residents and the hero are all "@": their colours have to do the telling.
	var close = []
	var ids = people.keys()
	for i in ids.size():
		var a: Color = people[ids[i]]
		for j in range(i + 1, ids.size()):
			var b: Color = people[ids[j]]
			if Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.2: close.append("%s/%s" % [ids[i], ids[j]])
		for h in HERO_COLORS:
			if Vector3(a.r - h.r, a.g - h.g, a.b - h.b).length() < 0.2: close.append("%s/hero %s" % [ids[i], h])
	check("residents differ from each other and from the hero in colour", close.is_empty(), str(close))

	# Enhanced gear keeps its look, and an unknown thing shows as a pouch.
	var forged = items["long_sword"].duplicate()
	forged.id = "long_sword_generated_12"
	check("enhanced gear keeps its look", ItemLooks.texture_of(forged) == ItemLooks.texture_of(items["long_sword"]))
	forged.id = "no_such_thing"
	check("an unknown item shows as a pouch", ItemLooks.key_of(forged) == "pouch")

	# What lies on the ground really shows that drawing.
	var lying = load("res://items/world_item.tscn").instantiate()
	lying.set_item(items["potion"])
	root.add_child(lying)
	check("the item on the ground shows its drawing", lying.get_node("Sprite2D").texture == ItemLooks.texture_of(items["potion"]) and not lying.get_node("Label").visible)
	lying.free()
	print("LOOKS_TEST ", "passed" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails else 0)
