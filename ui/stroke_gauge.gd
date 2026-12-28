extends ProgressBar

# HP, MP and experience as a row of strokes, the way one would write them down:
# a stroke for what is there, a dot like the floor's for what is spent, and a
# short stroke for the part that rest does not bring back (a deep wound).
# Flat colours only; the figures beside it say the rest.

const PITCH := 4
const STROKE := 2
const SPENT := Color(0.31, 0.30, 0.28)

enum Mark { SPENT, HALF, WHOLE, SEALED }

var ink := Color.WHITE
var sealed_ink := Color.WHITE
var sealed := 0.0: # how much of the maximum is out of reach, counted from the end
	set(amount):
		sealed = amount
		queue_redraw()

func _init():
	show_percentage = false
	custom_minimum_size = Vector2(120, 14)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for part in ["background", "fill"]: add_theme_stylebox_override(part, StyleBoxEmpty.new())

func strokes() -> int: return maxi(1, int((size.x + PITCH - STROKE) / PITCH))

# Whoever has anything left shows at least one stroke, and the row is full only
# when nothing is missing.
func mark_of(i: int) -> Mark:
	var count = strokes()
	var most = maxf(max_value, 0.001)
	var reach = clampf(value / most, 0.0, 1.0) * count
	if i + 1 <= reach + 0.001 or (i == 0 and value > 0.0): return Mark.WHOLE
	if sealed > 0.0 and i >= mini(ceili(count - sealed / most * count - 0.001), count - 1): return Mark.SEALED
	if i < reach - 0.001: return Mark.HALF
	return Mark.SPENT

func _draw():
	var middle = floorf(size.y * 0.5)
	for i in strokes():
		var x = i * PITCH
		match mark_of(i):
			Mark.WHOLE: draw_rect(Rect2(x, middle - 6, STROKE, 12), ink)
			Mark.HALF: draw_rect(Rect2(x, middle - 6, STROKE, 12), ink.darkened(0.5))
			Mark.SEALED: draw_rect(Rect2(x, middle - 3, STROKE, 6), sealed_ink)
			Mark.SPENT: draw_rect(Rect2(x, middle - 1, STROKE, 2), SPENT)
