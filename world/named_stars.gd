extends RefCounted

# The stars that were given a name, one for every journey that came that far.
# They are written down in a file of their own, outside every journey's records,
# and hang over the starting village in all the journeys after.
#
# The name of the star in this journey belongs to its save (campaign.star_name);
# this is only the memory of it.

const NAMELESS := "名なし星"
const LONGEST := 10 # letters in a name
const KEPT := 50    # the oldest go beyond this

static var path := "user://named_stars.cfg" # changed by tests
static var _unseen: RegEx
static var _edges: RegEx

var main

func _init(owner_main): main = owner_main

# --------------------------------------------------------------- the name

# As it will be kept: no line breaks or other letters nobody can see, no space
# at either end, ten letters at most. "" is no name.
static func clean(text: String) -> String:
	if _unseen == null:
		_unseen = RegEx.create_from_string("[\\p{Cc}\\p{Cf}\\p{Zl}\\p{Zp}]")
		_edges = RegEx.create_from_string("^\\p{Z}+|\\p{Z}+$")
	var name = _edges.sub(_unseen.sub(text, "", true), "", true)
	return _edges.sub(name.left(LONGEST), "", true)

# For the log, which reads [ ] as orders.
static func plain(name: String) -> String: return name.replace("[", "[lb]")

# --------------------------------------------------------------- the file

# Only a journey begun from the title reads and writes it, as with the other
# records; a scene run by itself leaves it alone.
func is_open() -> bool:
	var saver = main.get_node_or_null("/root/SaveManager")
	return saver != null and saver.autosave_enabled

# The oldest first. Whatever in the file makes no sense is passed over.
func records() -> Array:
	if not is_open() or not FileAccess.file_exists(path): return []
	var config = ConfigFile.new()
	if config.load(path) != OK: return []
	var found = config.get_value("named", "stars", [])
	return found.filter(_is_sound).slice(-KEPT) if found is Array else []

static func _is_sound(star) -> bool:
	return star is Dictionary and star.get("name") is String and star.name != "" and star.name == clean(star.name) and star.get("by") is String \
		and star.get("level") is int and star.get("loop") is int and star.get("date") is String and star.get("run") is int

# One journey names one star: named again from an older save, the later name counts.
func write_down(name: String) -> bool:
	if not is_open(): return false
	var game_state = main.get_node_or_null("/root/GameState")
	var today = Time.get_date_dict_from_system()
	var list = records().filter(func(star): return star.run != main.run_id)
	list.append({"name": name, "by": str(game_state.player_name) if game_state else "旅人", "level": int(main.player.level), "loop": int(main.campaign.heat.loop) + 1,
		"date": "%d/%d/%d" % [today.year, today.month, today.day], "run": int(main.run_id)})
	var config = ConfigFile.new()
	config.set_value("named", "stars", list.slice(-KEPT))
	if config.save(path) == OK: return true
	push_warning("Could not write down the named star: " + path)
	return false

# ------------------------------------------------------------ the next journey

# The first thing seen on setting out: one of them, still up there.
func look_up():
	var list = records()
	var log_ui = main.get_node_or_null("/root/LogUI")
	if list.is_empty() or log_ui == null: return
	var dice = RandomNumberGenerator.new() # its own, so that the land is laid out as it would be without
	dice.randomize()
	log_ui.add_log("落ちなかった星が、ひとつだけある。%sだ。" % plain(list[dice.randi_range(0, list.size() - 1)].name), UiPalette.ACCENT)
