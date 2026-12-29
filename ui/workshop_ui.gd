extends "res://ui/trade_ui.gd"

# What a villager can do for money, in the frame of the trade screen. At the
# smith's: the player's gear on the left, what can be done to the chosen piece
# on the right, and what would come of it below, before anything is paid. With
# a teacher: what they teach on the left, what the player knows on the right.
# VillageWorks (campaign.works) decides what there is and what it costs.

const PIECES = BUY
const JOBS = SELL
const PORT_RING = Color("fff3cf")

var teaching := false
var works

func open(owner_main, villager):
	main = owner_main
	npc = villager
	works = main.campaign.works
	teaching = works.TEACHERS.has(ResidentLore.role_of(npc))
	side = PIECES
	index = [0, 0]
	_dealt = false
	VillageTrade.open_shop(main, npc)
	title.text = npc.enemy_name
	hint.text = ("↑↓ 選ぶ　　Enter・クリック 教わる　　%s 終える" if teaching else "↑↓ 選ぶ　　← 装備　→ 仕事　　Enter・クリック 決める　　%s 終える") % InputManager.cancel_key()
	visible = true
	update_layout()
	refresh()
	if current().is_empty(): note.text = "手を入れられる装備を持っていない"

func refresh():
	rows[PIECES] = _lesson_rows() if teaching else _piece_rows()
	index[PIECES] = clampi(index[PIECES], 0, maxi(0, rows[PIECES].size() - 1))
	rows[JOBS] = _known_rows() if teaching else _job_rows()
	_show_standing()
	headings[0].text = "教わる技" if teaching else "あなたの装備"
	headings[1].text = ("身についている技" if teaching else "できる仕事") + "　　所持金 %dG" % main.player.gold
	for i in 2: _fill(i, ["教われる技はない" if teaching else "装備がない", "まだない" if teaching else "この品にできることはない"][i])
	_choose(side if _can_enter(side) else PIECES, index[side])

# Another piece on the bench: only the work on the right is laid out anew.
func _lay_out_jobs():
	rows[JOBS] = _job_rows()
	index[JOBS] = 0
	scrolls[JOBS].scroll_vertical = 0
	_fill(JOBS, "この品にできることはない")

func _piece_rows() -> Array:
	return works.pieces().map(func(piece): return {"item": piece.item, "caption": piece.item.name, "tag": "装備中" if piece.worn else "鞄", "refusal": "", "piece": piece, "count": 1, "price": 0})

func _job_rows() -> Array:
	var chosen = bench()
	if chosen.is_empty(): return []
	return works.jobs(npc, chosen.item).map(func(job): return {"item": job.item, "caption": job.title, "tag": "%dG" % job.price, "refusal": works.job_refusal(job), "job": job, "count": 1, "price": job.price})

func _lesson_rows() -> Array:
	return works.lessons(npc).map(func(lesson): return {"item": null, "caption": lesson.skill.name, "tag": "%dG" % lesson.price, "refusal": works.lesson_refusal(lesson), "lesson": lesson, "count": 1, "price": lesson.price})

func _known_rows() -> Array:
	return main.player.known_skills.map(func(id): return {"item": null, "caption": SkillDatabase.get_skill_by_id(id).get("name", id), "tag": "", "refusal": "", "count": 1, "price": 0})

func bench() -> Dictionary: return rows[PIECES][index[PIECES]].piece if not teaching and index[PIECES] < rows[PIECES].size() else {}

func _caption(row: Dictionary) -> String: return row.caption
func _price_tag(_which: int, row: Dictionary) -> String: return row.tag

# The pieces wait for a click: the pointer passes over them on its way to the work.
func _hover(which: int, n: int):
	if which == PIECES and not teaching or not _can_enter(which): return
	_choose(which, n)

func _can_enter(which: int) -> bool: return not rows[which].is_empty() and not (teaching and which == JOBS)

func _choose(which: int, n: int):
	if not _can_enter(which): which = PIECES
	var another = not teaching and which == PIECES and n != index[PIECES]
	side = which
	index[which] = n
	if another: _lay_out_jobs()
	_mark_rows()
	if not teaching and side == JOBS: _style_row(lists[PIECES].get_child(index[PIECES]), true) # what it is about stays marked
	var row = current()
	art.queue_redraw()
	for label in [item_name, item_text, price_label, note]: label.text = ""
	if row.is_empty(): return
	item_name.text = row.caption
	if teaching: _tell_lesson(row)
	elif side == PIECES:
		item_text.text = "\n".join(GearSwap.facts(row.item))
		price_label.text = "→ で仕事を選ぶ" if not rows[JOBS].is_empty() else ""
	else: _tell_job(row)
	note.add_theme_color_override("font_color", UiPalette.BAD if row.refusal != "" else UiPalette.TEXT_DIM)
	_reveal(which, n)

func _tell_lesson(row: Dictionary):
	var skill = row.lesson.skill
	var cost = "消費MP %d" % skill.get("mp_cost", 0)
	if int(skill.get("cooldown", 0)) > 0: cost += "　待ち %dターン" % skill.cooldown
	item_text.text = cost + "\n" + SkillDatabase.plain(str(skill.get("description", "")))
	var gap = works.missing_for(row.lesson.id)
	price_label.text = "%dG で教わる" % row.price if not main.player.base_known_skills.has(row.lesson.id) else ""
	note.text = row.refusal if row.refusal != "" else ("自力で覚えるには、あと%d足りない" % gap if gap > 0 else "")

func _tell_job(row: Dictionary):
	var lines = []
	if row.job.kind == "reforge":
		lines = ["いま　" + GearSwap.facts(bench().item)[0], "あと　" + GearSwap.facts(row.item)[0]]
	elif row.job.port.color == ConnectorRules.PRISM: lines = ["虹の端子は、どの色ともつながる。一つの品に一つまで。"]
	else: lines = ["%sの端子どうしが向き合うと、%sが上がる。" % [ConnectorRules.NAMES[row.job.port.color], ConnectorRules.ROLES[row.job.port.color]]]
	if bench().worn:
		var changes = works.outcome(bench(), row.job).map(func(change): return change.text)
		lines.append("いまの並びでは　" + ("、".join(changes) if not changes.is_empty() else "変わらない"))
	item_text.text = "\n".join(lines)
	price_label.text = "%dG で頼む" % row.price
	note.text = row.refusal

func _draw_art():
	if teaching: return
	super()
	var row = current()
	if row.is_empty() or not row.has("job") or row.job.port.is_empty(): return
	# Which port it is about.
	var extent = Vector2(row.item.get_width(), row.item.get_height())
	var cell = _art_cell(extent)
	var port = row.job.port
	var center = (Vector2(port.cell) + Vector2(0.5, 0.5) + Vector2(port.direction) * 0.5) * cell + ((art.size - extent * cell) / 2.0).round()
	art.draw_arc(center, cell * 0.36, 0.0, TAU, 24, PORT_RING, 1.5, true)

func deal() -> bool:
	var row = current()
	if row.is_empty(): return false
	if not teaching and side == PIECES:
		if not rows[JOBS].is_empty(): _choose(JOBS, index[JOBS])
		return false
	if row.refusal != "": return false
	if not (works.learn(npc, row.lesson) if teaching else works.do_job(npc, bench(), row.job)): return false
	_dealt = true
	main.player.play_pickup_sound()
	refresh()
	return true
