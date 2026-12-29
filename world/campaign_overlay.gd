extends Node2D

const Wardens = preload("res://world/seal_wardens.gd")
const TrialMonsters = preload("res://actors/enemy/trial_monsters.gd")
const Habits = preload("res://actors/enemy/habits.gd")

var campaign

# At the bottom of the sky.
const STARLIGHT := Color("dbe6ff")
const SILVER := Color("dde4ee")     # a satellite on its way round
const SILVER_OUT := Color("7f8a9d") # and one that has been calmed
const NAMED := Color("fff0d2")
const SHELTER := Color("a6e4ff")

func _ready():
	z_index = 85
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded

func _process(_delta):
	if campaign.main._is_on_world_map: campaign.hordes.prepare_looks()
	queue_redraw()

func _draw():
	if campaign.main._is_on_world_map:
		_draw_world_names()
		return
	var is_opening = campaign.guardian.countdown > 0
	var later = {}
	for i in range(1, campaign.guardian.queue.size()):
		for cell in campaign.guardian.queue[i].cells: later[cell] = str(later.get(cell, "")) + str(i + 1)
	for cell in later:
		if _visible(cell) and not campaign.warning_cells.has(cell): draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color(1, 0.62, 0.15, 0.2))
	for cell in campaign.warning_cells:
		if not _visible(cell): continue
		draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color(1, 0.25, 0.12, 0.26 if is_opening and campaign.guardian.countdown > 1 else 0.5))
		if not is_opening: draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color("fff0b3"), false, 2)
	# When there is more than one to come, every tile says in how many turns.
	if not later.is_empty():
		for cell in campaign.warning_cells: later[cell] = "1" + str(later.get(cell, ""))
		for cell in later:
			if _visible(cell): _number(cell, later[cell])
	for cell in campaign.guardian.shelter(): _shelter(Vector2(cell) * 32)
	_draw_wardens()
	campaign.hordes.draw_leaders(self)
	_draw_trials()
	_draw_habits()
	for cell in campaign.open_sky.marks: # lightning to come
		if not _visible(cell): continue
		draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color(1, 0.25, 0.12, 0.36))
		draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color("fff0b3"), false, 2)
	_draw_arts()
	if campaign.main._current_branch != campaign.FINAL_BRANCH: return
	if not campaign.guardian_defeated: _marker(campaign.FURNACE, "◎", "星の光", STARLIGHT)
	else: _draw_star()
	for index in range(campaign.PYLON_CELLS.size()):
		var turning = campaign.pylons[index] and not campaign.guardian_defeated
		_marker(campaign.PYLON_CELLS[index], "◇", "衛星 · Enter" if turning else "鎮めた衛星", SILVER if turning else SILVER_OUT)
	if not campaign.guardian_defeated: _draw_guardian()

# Two lines on black, so that a place that is spared stands out from a blue floor.
func _shelter(at: Vector2):
	draw_rect(Rect2(at + Vector2(1, 1), Vector2(30, 30)), Color(SHELTER, 0.16))
	draw_rect(Rect2(at + Vector2(4.5, 4.5), Vector2(23, 23)), Color(0, 0, 0, 0.75), false, 9)
	draw_rect(Rect2(at + Vector2(2, 2), Vector2(28, 28)), SHELTER, false, 3)
	draw_rect(Rect2(at + Vector2(7.5, 7.5), Vector2(17, 17)), SHELTER, false, 2)

# "1", "2", "13": the turns in which light comes to a tile, the next one brightest.
func _number(cell: Vector2i, turns: String):
	var font = ThemeDB.fallback_font
	var text = "·".join(Array(turns.split("")))
	var width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var pos = Vector2(cell) * 32 + Vector2(16 - width / 2.0, 23)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE if turns.begins_with("1") else Color("ffcf7a"))

# The star once it has calmed down: its light out, then lit again by its name.
var star_at := Vector2(-1, -1) # on its way to where it waits
var _star_looks := {}

func let_star_rest(from: Vector2):
	star_at = from
	create_tween().tween_property(self, "star_at", Vector2(campaign.FURNACE) * 32, 1.6).set_trans(Tween.TRANS_SINE)

func _draw_star():
	var there = Vector2(campaign.FURNACE) * 32
	var at = star_at if star_at.x >= 0.0 else there
	var cell = Vector2i((at + Vector2(16, 16)) / 32)
	if not _visible(cell): return
	var lit = campaign.furnace_quiet
	if not _star_looks.has(lit): _star_looks[lit] = AsciiArtGenerator.create_star_sprite("named" if lit else "calm")
	if lit: _halo(at + Vector2(16, 16), NAMED, 0.016)
	if campaign.main.tile_map.local_to_map(campaign.main.player.position) != cell: draw_texture(_star_looks[lit], at)
	if at != there: return
	var caption = campaign.star() + ("" if lit else " · Enter")
	var font = ThemeDB.fallback_font
	var pos = at + Vector2(16 - font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x / 2.0, -8)
	draw_string_outline(font, pos, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color.BLACK)
	draw_string(font, pos, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, NAMED if lit else Color("c9cbd6"))

# A light that neither flickers nor grows.
func _halo(middle: Vector2, color: Color, strength: float):
	for ring in 10: draw_circle(middle, 60.0 - ring * 5.0, Color(color, strength))

# What the star is about, over its head, and the satellites that shield it, each
# tied to it by a line.
func _draw_guardian():
	var boss = campaign._find_enemy("furnace_guardian")
	if boss == null or not boss.visible: return
	var middle = boss.position + Vector2(16, 16)
	for index in range(campaign.PYLON_CELLS.size()):
		if campaign.pylons[index]: draw_line(Vector2(campaign.PYLON_CELLS[index]) * 32 + Vector2(16, 16), middle, Color(SILVER, 0.45), 2)
	if campaign.guardian.bare > 0: _halo(middle, STARLIGHT, 0.022)
	var text = campaign.guardian.mark()
	if text == "": return
	var font = ThemeDB.fallback_font
	var width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var pos = boss.position + Vector2(16 - width / 2.0, -9)
	var tint = Color("8fffc0") if campaign.guardian.bare > 0 else Color("ff8a6a") if campaign.guardian.countdown > 0 else SILVER
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, tint)

# Where a keeper's great blow will fall, framed in its dungeon's colour, and
# what its guard is doing just now, over its head.
func _draw_wardens():
	var main = campaign.main
	var font = ThemeDB.fallback_font
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not "warden" in enemy or enemy.warden.is_empty() or not Wardens.is_one(enemy): continue
		var tint: Color = DungeonSites.COLORS[Wardens.branch_of(enemy)]
		for cell in enemy.warden.get("aim", []):
			if not _visible(cell): continue
			draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color(1, 0.25, 0.12, 0.42))
			draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), tint, false, 2)
		if not enemy.visible or not _visible(main.tile_map.local_to_map(enemy.position)): continue
		var text = Wardens.mark(main, enemy)
		if text == "": continue
		var width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var pos = enemy.position + Vector2(16 - width / 2.0, -7)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, tint)

# The monsters on trial: where a hook or a blast will go, what one has to count,
# and who is being shielded by whom.
func _draw_trials():
	var main = campaign.main
	var font = ThemeDB.fallback_font
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not "enemy_id" in enemy or not TrialMonsters.is_one(enemy): continue
		for cell in enemy.warden.get("aim", []):
			if not _visible(cell): continue
			draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color(1, 0.25, 0.12, 0.36))
			draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), TrialMonsters.COLOR, false, 2)
		TrialMonsters.StarBeasts.draw(self, enemy, main)
		if not enemy.visible or not _visible(main.tile_map.local_to_map(enemy.position)): continue
		if enemy.enemy_id == TrialMonsters.SHIELD:
			for other in TrialMonsters.covered_by(main, enemy): draw_line(enemy.position + Vector2(16, 16), other.position + Vector2(16, 16), Color(TrialMonsters.KINDS[TrialMonsters.SHIELD].color, 0.6), 2)
		var text = TrialMonsters.mark(enemy)
		if text == "": continue
		var size = 22 if enemy.enemy_id == TrialMonsters.COUNTER else 16
		var width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos = enemy.position + Vector2(16 - width / 2.0, -5)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("ff8a6a") if enemy.warden.has("aim") else TrialMonsters.COLOR)

# Where one that has braced itself will run, and who is about to leap.
func _draw_habits():
	var font = ThemeDB.fallback_font
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not "habit" in enemy or enemy.habit.is_empty(): continue
		for cell in enemy.habit.get("aim", []):
			if not _visible(cell): continue
			draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Color(1, 0.25, 0.12, 0.36))
			draw_rect(Rect2(Vector2(cell) * 32 + Vector2(1, 1), Vector2(30, 30)), Habits.COLOR, false, 2)
		var text = Habits.mark(enemy)
		if text == "" or not campaign.main._can_player_recognize_entity(enemy): continue
		var pos = enemy.position + Vector2(16 - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x / 2.0, -7)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("8fffc0") if enemy.habit.get("dazed", 0) > 0 else Color("ff8a6a"))

# What the player has set to go off later: blue where a foe's marks are red
# (and so is the blast a fallen one leaves),
# with its name and the turns that are left.
func _draw_arts():
	var arts = campaign.arts
	var font = ThemeDB.fallback_font
	var above = {}
	for art in arts.pending:
		var tint: Color = arts.TINT[art.id]
		var cells = arts.cells_of(art).filter(func(cell): return campaign.main._explored_tiles[cell.x][cell.y])
		for cell in cells:
			var corner = Vector2(cell) * 32
			draw_rect(Rect2(corner, Vector2(32, 32)), Color(tint, {arts.WHIRL: 0.14, arts.BLAST: 0.42}.get(art.id, 0.24)))
			# Framed along the outside only, so that it reads as one patch.
			for side in [[Vector2i.UP, Vector2(0, 1), Vector2(32, 1)], [Vector2i.DOWN, Vector2(0, 31), Vector2(32, 31)], [Vector2i.LEFT, Vector2(1, 0), Vector2(1, 32)], [Vector2i.RIGHT, Vector2(31, 0), Vector2(31, 32)]]:
				if not cell + side[0] in cells: draw_line(corner + side[1], corner + side[2], tint, 2)
		var parts = [[arts.name_of(art) + " ", 20, tint], [str(art.turns), 30, Color.WHITE]]
		var width = 0.0
		for part in parts: width += font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, part[1]).x
		var pos = Vector2(art.cell) * 32 + Vector2(16 - width / 2.0, -7 - 27 * above.get(art.cell, 0))
		above[art.cell] = above.get(art.cell, 0) + 1
		for part in parts:
			draw_string_outline(font, pos, part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, part[1], 6, Color.BLACK)
			draw_string(font, pos, part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, part[1], part[2])
			pos.x += font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, part[1]).x

# On the world map every dungeon entrance carries its name.
func _draw_world_names():
	campaign.open_sky.draw_over_map(self)
	campaign.hordes.draw_over_map(self)
	campaign.main.travel.draw(self)
	_world_name(campaign.main._starting_village_pos, "見上げの里", DungeonSites.COLORS[10])
	for branch in campaign.main._dungeon_sites:
		var text = MapDefinitions.dungeon_name(branch) + (" ★" if campaign.cores.has(branch) else "")
		_world_name(campaign.main._dungeon_sites[branch], text, DungeonSites.COLORS[branch])

func _world_name(cell: Vector2i, text: String, color: Color):
	var font = ThemeDB.fallback_font
	var width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var pos = Vector2(cell) * 32 + Vector2(16, -9)
	pos.x = clampf(pos.x - width / 2.0, 6, MapDefinitions.MAP_WIDTH * 32 - width - 6)
	if cell.y < 2: pos.y += 68
	draw_rect(Rect2(pos + Vector2(-6, -24), Vector2(width + 12, 31)), Color(UiPalette.BG, 0.88))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, color)

func _visible(cell: Vector2i) -> bool:
	return campaign.main._is_grid_in_bounds(cell) and campaign.main._visible_tiles[cell.x][cell.y]

func _marker(cell: Vector2i, glyph: String, caption: String, color: Color):
	if not _visible(cell): return
	var pos = Vector2(cell) * 32
	var font = ThemeDB.fallback_font
	draw_string_outline(font, pos + Vector2(2, 27), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 5, Color.BLACK)
	draw_string(font, pos + Vector2(2, 27), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, color)
	draw_string_outline(font, pos + Vector2(-25, -8), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 5, Color.BLACK)
	draw_string(font, pos + Vector2(-25, -8), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, color)
