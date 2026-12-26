extends RefCounted

# Fitting the bag's things together again: when something no longer finds a gap
# although there are cells enough, and on request (T in the inventory).
# Things are turned only if they do not fit as they lie.

const TRIES := 48 # orders tried before giving up

# Room for one more thing, moving the others about if that is what it takes.
static func put(bag, item: BaseItem) -> bool:
	var plan = _plan(bag, item)
	if plan.is_empty(): return false
	_apply(bag, plan)
	return true

static func can_put(bag, item: BaseItem) -> bool:
	return not _plan(bag, item).is_empty()

# Everything close together at the left; true if anything moved.
static func tidy(bag) -> bool:
	if bag.items.is_empty(): return false
	var before = bag.items.map(func(i): return [i, i.grid_position, i.shape.duplicate()])
	var plan = _best(bag, bag.items.duplicate())
	if plan.is_empty() or _width(plan) > _width_now(bag): return false
	_apply(bag, plan)
	return before.any(func(b): return b[0].grid_position != b[1] or b[0].shape != b[2])

static func _plan(bag, extra: BaseItem) -> Array:
	var things = bag.items.duplicate()
	things.append(extra)
	var cells = 0
	for item in things: cells += item.shape.size()
	if cells > bag.size.x * bag.size.y: return []
	return _best(bag, things, true)

# [{item, turns, pos}] for all of `things`; the first that fits, or the tightest.
static func _best(bag, things: Array, first := false) -> Array:
	var forms = {}
	for item in things: forms[item] = _forms(bag, item)
	var rng = RandomNumberGenerator.new()
	rng.seed = 1 # the same bag always packs the same way
	var best = []
	for turning in ([1, 4] if first else [1]):
		for attempt in TRIES:
			var order = things.duplicate()
			var shake = {}
			for item in order: shake[item] = rng.randf() * attempt * 0.12
			order.sort_custom(func(a, b):
				var x = a.shape.size() + shake[a]
				var y = b.shape.size() + shake[b]
				if not is_equal_approx(x, y): return x > y
				return a.id + a.name < b.id + b.name)
			var plan = _lay(bag, order, forms, turning)
			if plan.is_empty(): continue
			if first: return plan
			if best.is_empty() or _width(plan) < _width(best): best = plan
	return best

# Cells are bits of one number, so that trying many orders stays quick.
static func _forms(bag, item: BaseItem) -> Array:
	var out = []
	var seen = {}
	for turns in 4:
		var shape = item.shape if turns == 0 else ConnectorRules.rotated_copy(item, turns).shape
		var spots = []
		for x in bag.size.x:
			for y in bag.size.y:
				var mask = 0
				for cell in shape:
					var at = cell + Vector2i(x, y)
					if at.x < 0 or at.y < 0 or at.x >= bag.size.x or at.y >= bag.size.y:
						mask = 0
						break
					mask |= 1 << (at.y * bag.size.x + at.x)
				if mask != 0: spots.append([mask, Vector2i(x, y)])
		var key = str(shape)
		if seen.has(key): continue
		seen[key] = true
		out.append({"turns": turns, "spots": spots, "right": shape.reduce(func(m, c): return maxi(m, c.x), 0)})
	return out

static func _lay(bag, order: Array, forms: Dictionary, turning: int) -> Array:
	var taken = 0
	var plan = []
	for item in order:
		var found = {}
		for form in forms[item]:
			if turning == 1 and form.turns != 0: continue
			for spot in form.spots:
				if taken & spot[0]: continue
				if found.is_empty() or spot[1].x + form.right < found.right:
					found = {"item": item, "turns": form.turns, "pos": spot[1], "mask": spot[0], "right": spot[1].x + form.right}
				break
		if found.is_empty(): return []
		taken |= found.mask
		plan.append(found)
	return plan

static func _width(plan: Array) -> int:
	return plan.reduce(func(m, p): return maxi(m, p.right), 0)

static func _width_now(bag) -> int:
	var right = 0
	for item in bag.items:
		for cell in item.shape: right = maxi(right, item.grid_position.x + cell.x)
	return right

static func _apply(bag, plan: Array):
	bag.set_block_signals(true)
	for p in plan:
		if bag.items.has(p.item): bag.remove_item(p.item)
	for p in plan:
		for i in p.turns: p.item.rotate()
		bag.place_item(p.item, p.pos.x, p.pos.y)
	bag.set_block_signals(false)
	bag.grid_changed.emit()
