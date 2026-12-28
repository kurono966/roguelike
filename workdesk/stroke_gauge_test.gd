extends SceneTree

# The strokes must never say more or less than the figures beside them.

const Gauge = preload("res://ui/stroke_gauge.gd")
const M = Gauge.Mark

var fails := 0

func check(what: String, ok: bool, detail := ""):
	print(("PASS " if ok else "FAIL ") + what + ("" if ok or detail == "" else " -> " + detail))
	if not ok: fails += 1

func _initialize(): call_deferred("run")

func row(gauge) -> Array: return range(gauge.strokes()).map(func(i): return gauge.mark_of(i))

func run():
	var gauge = Gauge.new()
	root.add_child(gauge)
	await process_frame
	check("thirty strokes fit", gauge.strokes() == 30, str(gauge.strokes()))
	var wrong = []
	for most in [1, 7, 10, 15, 37, 100, 999]:
		gauge.max_value = most
		for now in most + 1:
			gauge.value = now
			var marks = row(gauge)
			if (now == most) != marks.all(func(m): return m == M.WHOLE): wrong.append("%d/%d full" % [now, most])
			if (now == 0) != marks.all(func(m): return m == M.SPENT): wrong.append("%d/%d empty" % [now, most])
			for i in range(1, marks.size()): if marks[i] > marks[i - 1]: wrong.append("%d/%d order" % [now, most])
	check("full only when full, empty only when empty", wrong.is_empty(), str(wrong.slice(0, 5)))
	wrong = []
	for most in [10, 15, 37, 100]:
		gauge.max_value = most
		for deep in range(1, int(most * 0.4) + 1):
			for now in range(1, most - deep + 1):
				gauge.value = now
				gauge.sealed = deep
				var marks = row(gauge)
				if marks[-1] != M.SEALED: wrong.append("%d-%d/%d hidden" % [now, deep, most])
				if now < most - deep and marks.count(M.SEALED) > ceili(30.0 * deep / most): wrong.append("%d-%d/%d too long" % [now, deep, most])
	check("a deep wound always shows at the end", wrong.is_empty(), str(wrong.slice(0, 5)))
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
