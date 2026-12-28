extends RefCounted

# What crystal floor does for whoever stands on it, be that the player, a friend
# or a foe: magic and the forces of nature (fire, ice, lightning, water, clouds)
# go back to the one who sent them. Things made of stuff go through: blows,
# arrows, webs, whatever is thrown. A force nobody is behind is only kept off.
#
# One of these stands for one casting: however many of those it reaches stand on
# crystal, the caster gets it back once, and does not send it back in turn.

const TerrainTactics = preload("res://world/terrain_tactics.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const C = MapDefinitions.CellType
const TILE = MapDefinitions.TILE_SIZE

const NATURE = ["fire", "ice", "electric", "water", "steam", "magic"]
const COLOR = Color(0.4, 0.9, 1.0)
const BURN = {"duration": 3, "damage": 1, "creeping": true}
const FLIGHT = 0.18 # seconds it takes to be back
const FADE = 0.35

var main
var source
var damage := 0
var elements: Array = []
var aftermath: Callable # what else befalls the caster; called with them
var returned := false

func _init(owner_main, who, amount: int, kinds: Array, then := Callable()):
	main = owner_main
	source = who
	damage = amount
	elements = kinds
	aftermath = then

# ---------------------------------------------------------------- who and what

static func guards(main_node, victim) -> bool:
	if not is_instance_valid(victim): return false
	var cell: Vector2i = main_node.tile_map.local_to_map(victim.position)
	return main_node._is_grid_in_bounds(cell) and main_node._map_data[cell.x][cell.y] == C.CRYSTAL_FLOOR

# Whether a skill is of the kind that goes back. "turned" settles it for those
# whose elements do not tell.
static func is_turned(skill: Dictionary) -> bool:
	return skill.get("turned", skill.get("is_magic", false) or skill.get("elements", []).any(func(element): return element in NATURE))

# For the one taking aim: somebody in sight there would send it back.
static func warning(main_node, skill: Dictionary, cell: Vector2i, radius: int) -> String:
	if not is_turned(skill) or (float(skill.get("damage", 0)) <= 0.0 and not skill.has("throws")): return ""
	for who in main_node.get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(who) or who == main_node.player or not who.has_method("take_damage") or not guards(main_node, who): continue
		var gap = (main_node.tile_map.local_to_map(who.position) - cell).abs()
		if maxi(gap.x, gap.y) <= radius and not Mimic.is_hidden(who) and main_node._can_player_recognize_entity(who): return "結晶床の上の相手には跳ね返される"
	return ""

# ---------------------------------------------------------------- sending it back

# True when it does nothing to them; the caster then has it back already.
func turns(victim) -> bool:
	if not guards(main, victim): return false
	announce(main, victim, source)
	if returned or source == victim or not is_instance_valid(source) or not source.has_method("take_damage") or source.is_queued_for_deletion() or source.hp <= 0: return true
	returned = true
	_fly_back(victim)
	var seen = source == main.player or victim == main.player or _in_sight(main, source)
	if "fire" in elements:
		main.hazard_manager.land_fire(main.tile_map.local_to_map(source.position))
		if main._is_fire_immune(source):
			if seen: _log(main, "%s には跳ね返った炎が効かない。" % _name(main, source), Color.GRAY)
			return true
	if damage > 0:
		if seen: _log(main, "跳ね返った力が %s に命中！ (%d)" % [_name(main, source), damage], Color.ORANGE)
		source.take_damage(damage, victim, elements)
	if aftermath.is_valid() and is_instance_valid(source) and not source.is_queued_for_deletion() and source.hp > 0: aftermath.call(source)
	return true

static func announce(main_node, victim, who = null):
	if Mimic.is_hidden(victim): Mimic.reveal(victim)
	if is_instance_valid(who) and who == main_node.player and victim.is_in_group("enemies"): TerrainTactics.notice(victim, main_node)
	if victim != main_node.player and not _in_sight(main_node, victim): return
	main_node._spawn_skill_particles(victim.position + Vector2.ONE * TILE / 2.0, "crystal_reflect", 0.6)
	if is_instance_valid(who) and who == victim: _log(main_node, "[晶] 結晶床が輝き、自分に及ぶ力を打ち消した！", COLOR)
	else: _log(main_node, "[晶] 結晶床が輝き、%s への力を跳ね返した！" % _name(main_node, victim), COLOR)

# Fire, steam or gas around them, sent by nobody.
static func keeps_off(main_node, victim, what: String) -> bool:
	if not guards(main_node, victim): return false
	if victim == main_node.player: _log(main_node, "結晶の守り：%sを寄せつけない。" % what, COLOR)
	return true

# ---------------------------------------------------------------- showing it

func _fly_back(victim):
	var half = Vector2.ONE * TILE / 2.0
	var from: Vector2 = victim.position + half
	var to: Vector2 = source.position + half
	if victim != main.player and source != main.player and not _in_sight(main, victim): return
	var unshaded = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var ray = Line2D.new()
	ray.width = 4.0
	ray.default_color = COLOR
	ray.material = unshaded
	ray.z_index = 86
	ray.points = PackedVector2Array([from, from])
	main.add_child(ray)
	var flight = ray.create_tween()
	flight.tween_method(func(share: float): ray.set_point_position(1, from.lerp(to, share)), 0.0, 1.0, FLIGHT)
	flight.tween_property(ray, "modulate:a", 0.0, FADE)
	flight.tween_callback(ray.queue_free)

static func _in_sight(main_node, who) -> bool:
	var cell: Vector2i = main_node.tile_map.local_to_map(who.position)
	return main_node._is_grid_in_bounds(cell) and main_node._visible_tiles[cell.x][cell.y] and (who == main_node.player or main_node._can_player_recognize_entity(who))

static func _name(main_node, who) -> String:
	return "あなた" if who == main_node.player else TerrainTactics._name_of(main_node, who)

static func _log(main_node, text: String, color: Color):
	var log_ui = main_node.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
