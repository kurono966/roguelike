extends CanvasLayer

# Over the starting village: a small pale star for each one that was ever named,
# high in the view. They hang still, keep clear of the panels and the goal lines,
# and nothing can be clicked or read through them.

const HIGH := 0.27     # how far down the view the sky reaches, and in pixels at most
const DEEPEST := 280.0
const APART := 15.0
const PALE := [Color("efe6c8"), Color("d9e2ee"), Color("f0d9b8")]

var campaign
var places: Array = [] # [position, size, colour] in the order they were named
var _sky: Control
var _laid_for := []

func _ready():
	layer = 1 # over the land, under every panel and word
	_sky = Control.new()
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.draw.connect(_draw_stars)
	add_child(_sky)
	visible = false
	get_viewport().size_changed.connect(refresh)

# Pale by day and behind clouds, but never quite gone.
func dim():
	if _sky and campaign.open_sky: _sky.modulate.a = lerpf(1.0, 0.45, campaign.open_sky.daylight()) * (1.0 if campaign.open_sky.weather() in ["", "clear", "stars"] else 0.5)

func is_due() -> bool: return campaign.in_home() and campaign.goal_lines.visible

func refresh():
	if not is_instance_valid(campaign) or not is_inside_tree(): return
	visible = is_due()
	if not visible: return
	var stars = campaign.main.named_stars.records()
	var view = get_viewport().get_visible_rect().size
	var key = [view, stars.map(func(star): return star.run)]
	if key == _laid_for: return
	_laid_for = key
	_lay_out(stars, view)
	_sky.queue_redraw()

# Each has a place of its own, which only the shape of the window moves.
func _lay_out(stars: Array, view: Vector2):
	places.clear()
	var taken = _covered(view)
	for star in stars:
		var dice = RandomNumberGenerator.new()
		dice.seed = hash(star.run)
		var spot = Vector2.ZERO
		for attempt in 400:
			spot = Vector2(dice.randf_range(6, view.x - 6), dice.randf_range(5, clampf(view.y * HIGH, 60, DEEPEST))).round()
			var gap = APART if attempt < 200 else APART / 2.0
			if not taken.any(func(rect): return rect.has_point(spot)) and not places.any(func(other): return other[0].distance_to(spot) < gap): break
		places.append([spot, 3 if dice.randf() < 0.3 else 2, Color(PALE[dice.randi() % PALE.size()], dice.randf_range(0.5, 0.75))])

# Where the status panel, the goal with the lines under it, and the map stand.
# Not asked of the panels themselves, which grow and shrink: the stars stay put.
static func _covered(view: Vector2) -> Array:
	return [Rect2(0, 0, 282, view.y), Rect2(282, 12, 626, 84), Rect2(view.x - 188, 74, 188, view.y)]

func _draw_stars():
	for star in places:
		_sky.draw_rect(Rect2(star[0], Vector2.ONE * star[1]), star[2])
		if star[1] > 2:
			for way in [Vector2(-2, 1), Vector2(4, 1), Vector2(1, -2), Vector2(1, 4)]: _sky.draw_rect(Rect2(star[0] + way, Vector2.ONE), Color(star[2], star[2].a * 0.5))
