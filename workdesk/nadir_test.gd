extends "res://workdesk/staffs_test.gd"

# The bottom of the sky: what is said on the way in and out, how the place is
# named, that it is seen and heard as starlight and not as fire, and that the
# star is dark, bright or warm at the right times. How it fights is not touched.

const Guardian = preload("res://world/furnace_guardian.gd")
const Look = preload("res://world/terrain_look.gd")
const Strike = preload("res://world/strike_effect.gd")
const OldNames = preload("res://world/old_names.gd")

var campaign
var log_ui

func said_since(mark: int) -> String: return "\n".join(log_ui.log_history.slice(mark).map(func(entry): return str(entry)))

func star(): return campaign._find_enemy("furnace_guardian")

func picture(look: String) -> PackedByteArray: return AsciiArtGenerator.create_star_sprite(look).get_image().get_data()

func shown() -> PackedByteArray: return star().get_node("Sprite2D").texture.get_image().get_data()

func run():
	main = load("res://world/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 8: await process_frame
	main.set_process(false)
	player = main.player
	campaign = main.campaign
	log_ui = root.get_node("LogUI")
	campaign.cores.assign([0, 2, 5])

	# --- going there
	var mark = log_ui.log_history.size()
	campaign.enter_final()
	for i in 6: await process_frame
	var said = said_since(mark)
	check("the way in is told in words of its own", "道しるべの星をたどり、空のいちばん底へ。" in said and not "洞窟" in said and not "地下1階" in said, said)
	check("what lies ahead is told as light, with what helps against it", "床の数字は、光が何ターン後に来るか" in said and "名なし星の光は炎と同じ。炎に強い装備で和らぐ。" in said and not "炎が何ターン" in said, said)
	check("every line there bears the name of the place alone", "天底 / T" in said and not "1階 / T" in said, said)
	check("the map's heading", main.minimap_controller._floor_label.text == "天底", main.minimap_controller._floor_label.text)
	check("the card has the name and nothing under it", main.area_display_name() == ["天底", ""] and main.area_title._name.text == "天底" and not main.area_title._kicker.visible, str(main.area_display_name()))
	check("elsewhere the floors are counted as ever", MapDefinitions.floor_label(1, 90) == "天底" and MapDefinitions.floor_label(3, 2) == "水の迷宮 地下3階" and MapDefinitions.floor_label(4, MapDefinitions.TOWER) == "星図にない塔 4階")
	check("so it reads in older records", OldNames.renewed("深層の炉 地下1階") == "天底" and OldNames.renewed("石の迷宮 地下1階") == "石の迷宮 地下1階")

	# --- its look and its sounds
	check("the floor is still water", main.terrain_look.seen_material.get_shader_parameter("floor_kind") == Look.Floor.MIRROR)
	var colors = Look.colors_of(90)
	check("blue under foot and in the walls", [Look.FLOOR, Look.WALL].all(func(kind): return colors[kind].z > colors[kind].y and colors[kind].y > colors[kind].x), str([colors[Look.FLOOR], colors[Look.WALL]]))
	var light = main._area_lighting()
	check("lit in pale blue, as bright as everywhere", light.slice(0, 2).all(func(c): return c.b > c.g and c.g > c.r) and light[2] == main.VISION_LIGHT_ENERGY and absf(light[1].get_luminance() - main.VISION_LIGHT_COLOR.get_luminance()) < 0.03, str(light))
	check("the sound is the quiet one of the crystals", Ambience.kind_for(main) == "crystal")
	var dust = AreaMotes.KINDS.nadir
	check("star dust in the air, not half as much as sparks", AreaMotes.kind_for(main) == "nadir" and main.motes.kind == "nadir" and dust.density <= AreaMotes.KINDS.fire.density * 0.5 and dust.color.b >= dust.color.r and dust.to.b > dust.to.r)
	check("rising more slowly than those", dust.drift.y < 0.0 and dust.drift.length() < AreaMotes.KINDS.fire.drift.length() * 0.5)
	main._current_branch = 4
	check("the volcano keeps its own", Ambience.kind_for(main) == "fire" and AreaMotes.kind_for(main) == "fire")
	main._current_branch = 90

	# --- the star itself
	var guardian = campaign.guardian
	check("three looks and the one when its light is out", ["dark", "bare", "named", "calm"].all(func(a): return ["dark", "bare", "named", "calm"].all(func(b): return a == b or picture(a) != picture(b))))
	check("it is dark at first", shown() == picture("dark"))
	guardian.bare = 3
	check("and bright as long as its core lies bare", star().core_bare and shown() == picture("bare"))
	var kept = guardian.pack()
	guardian.bare = 0
	check("then dark again", shown() == picture("dark"))
	guardian.unpack(kept)
	check("a save read in that moment shows it bright", shown() == picture("bare"))
	guardian.reset()
	check("starting afresh it is dark", shown() == picture("dark"))
	check("seen by its own light", star().get_node("Sprite2D").material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED)

	# --- its blows: other words and another light, the same tiles and the same harm
	var words = "".join(Guardian.NAMES.values())
	check("none of its blows is called fire", not ["火", "炎", "熱"].any(func(sign): return sign in words) and Guardian.NAMES.size() == 8, words)
	player.max_hp = 500; player.hp = 500
	for kind in ["cross", "ring"]:
		var from = main.tile_map.local_to_map(star().position)
		player.position = Vector2(from + Vector2i(0, 3)) * 32
		main._calculate_fov()
		guardian.queue = [guardian._pattern(kind, from, from + Vector2i(0, 3))]
		var aim = guardian.queue[0].cells.duplicate()
		guardian._show_marks()
		mark = log_ui.log_history.size()
		var before = player.hp
		guardian._strike(star())
		var flash = get_nodes_in_group("strike_effects").back()
		check("%s: falls as light on what was marked" % kind, flash.kind == ("star" if kind == "cross" else "starburst") and flash.cells.all(func(cell): return cell in aim) and "%sが降りそそいだ！" % Guardian.NAMES[kind] in said_since(mark), said_since(mark))
		check("%s: and hurts as fire does" % kind, player.hp < before and ("ffd27a" == Guardian.WARNING.to_html(false)), "%d -> %d" % [before, player.hp])
	for kind in ["star", "starburst"]: check("%s has all a blow needs" % kind, Strike.COLORS[kind].size() == 4 and Strike.HEIGHT.has(kind) and Strike.PITCH.has(kind))
	mark = log_ui.log_history.size()
	guardian.soften(star(), 40, player)
	guardian.burn_with_fists(star(), player)
	said = said_since(mark)
	check("its veil and its fists are light too", "光の帳が、遠くからの攻撃を散らした。" in said and "重い光がのしかかる！" in said, said)
	player.position = Vector2(campaign.PYLON_CELLS[0] + Vector2i(0, 1)) * 32
	mark = log_ui.log_history.size()
	campaign.interact()
	check("so is what a satellite takes with it", "光も弱まった！" in said_since(mark), said_since(mark))

	# --- and out again
	mark = log_ui.log_history.size()
	main._change_floor(0, 0, true)
	for i in 6: await process_frame
	said = said_since(mark)
	check("the way out is told in words of its own", "天底をあとにした。" in said and not "洞窟を抜け" in said, said)
	mark = log_ui.log_history.size()
	main._change_floor(1, 2)
	for i in 6: await process_frame
	check("the other caves are entered as ever", "洞窟の入口をくぐり、水の迷宮 地下1階へ。" in said_since(mark) and "1階 / T" in said_since(mark), said_since(mark))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
