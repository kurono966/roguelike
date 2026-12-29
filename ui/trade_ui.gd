extends Control

# Buying and selling with one villager: their goods on the left, the player's
# bag on the right, and the chosen thing explained below. VillageTrade decides
# prices and who takes what; this only shows it.

const InputManager = preload("res://autoloads/input_manager.gd")
const MARGIN = 40.0
const TOP = 50.0               # the objective line stays readable above the panel
const ROW_HEIGHT = 30.0
const DETAIL_HEIGHT = 158.0
const FOOTER_HEIGHT = 40.0
const ART_CELL = 24.0
const ART_WIDTH = 118.0
enum { BUY, SELL }

var main
var npc
var visit: Dictionary = {}   # what changed hands since opening: item -> gold
var side := BUY
var index := [0, 0]          # chosen row on each side
var rows := [[], []]         # [{item, count, price, refusal, entry}]
var _dealt := false

var _dim: ColorRect
var panel: Panel
var title: Label
var standing_label: Label
var headings: Array[Label] = []
var scrolls: Array[ScrollContainer] = []
var lists: Array[VBoxContainer] = []
var art: Control
var item_name: Label
var item_text: Label
var price_label: Label
var note: Label
var hint: Label

func _ready():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_dim = ColorRect.new()
	_dim.color = UiPalette.DIM
	add_child(_dim)
	panel = Panel.new()
	panel.add_theme_stylebox_override("panel", UiPalette.modal_style())
	add_child(panel)
	title = _label(18, UiPalette.ACCENT)
	standing_label = _label(14, UiPalette.TEXT_DIM)
	standing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in 2:
		headings.append(_label(15, UiPalette.TEXT))
		var scroll = ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.focus_mode = Control.FOCUS_NONE
		panel.add_child(scroll)
		scrolls.append(scroll)
		var list = VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 2)
		scroll.add_child(list)
		lists.append(list)
	art = Control.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_art)
	panel.add_child(art)
	item_name = _label(17, UiPalette.TEXT)
	item_text = _label(14, UiPalette.TEXT_DIM)
	item_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item_text.clip_text = true
	price_label = _label(18, UiPalette.ACCENT)
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note = _label(14, UiPalette.TEXT_DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint = _label(13, UiPalette.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "↑↓ 選ぶ　　←→ 買う／売る　　Enter・クリック 取引する　　%s 終える　　（終えるまでは同じ値段で取り消せる）" % InputManager.cancel_key()
	get_viewport().size_changed.connect(update_layout)

func _label(font_size: int, color: Color) -> Label:
	var label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return label

func update_layout():
	var view = get_viewport_rect().size
	_dim.size = view
	panel.size = Vector2(clampf(view.x - 40.0, 480.0, 1040.0), clampf(view.y - TOP - 14.0, 360.0, 720.0))
	panel.position = Vector2((view.x - panel.size.x) / 2.0, maxf(TOP, (view.y - panel.size.y) / 2.0)).round()
	var width = panel.size.x - MARGIN * 2
	var column = (width - 36.0) / 2.0
	_place(title, MARGIN, 20, width * 0.5, 28)
	_place(standing_label, MARGIN + width * 0.5, 24, width * 0.5, 24)
	var detail_top = panel.size.y - FOOTER_HEIGHT - DETAIL_HEIGHT
	for i in 2:
		var x = MARGIN + i * (column + 36.0)
		_place(headings[i], x, 60, column, 24)
		_place(scrolls[i], x, 90, column, detail_top - 104)
	_place(art, MARGIN, detail_top, ART_WIDTH, DETAIL_HEIGHT - 12)
	var text_x = MARGIN + ART_WIDTH + 16
	var price_width = 280.0
	var text_width = width - ART_WIDTH - price_width - 40
	_place(item_name, text_x, detail_top, text_width, 26)
	_place(item_text, text_x, detail_top + 28, text_width, DETAIL_HEIGHT - 40)
	_place(price_label, MARGIN + width - price_width, detail_top, price_width, 26)
	_place(note, MARGIN + width - price_width, detail_top + 30, price_width, DETAIL_HEIGHT - 42)
	_place(hint, MARGIN, panel.size.y - FOOTER_HEIGHT, width, 24)

func _place(control: Control, x: float, y: float, w: float, h: float):
	control.position = Vector2(x, y).round()
	control.size = Vector2(w, h).round()

# ------------------------------------------------------------------ open, close

func open(owner_main, villager):
	main = owner_main
	npc = villager
	visit.clear()
	side = BUY
	index = [0, 0]
	_dealt = false
	VillageTrade.open_shop(main, npc)
	title.text = npc.enemy_name
	visible = true
	update_layout()
	refresh()
	note.text = VillageTrade.greeting(npc)
	if rows[BUY].is_empty() and not rows[SELL].is_empty(): _choose(SELL, 0)

# Looking and dealing take one turn together, like any other talk.
func close():
	if not visible: return
	visible = false
	visit.clear()
	rows = [[], []]
	var action = "trade" if _dealt else "talk"
	npc = null
	if is_instance_valid(main): main._end_player_turn(main._floor_epoch, action)

# ------------------------------------------------------------------ contents

func refresh():
	rows = [_goods_rows(), _bag_rows()]
	_show_standing()
	headings[BUY].text = "%sの品　　所持金 %dG" % [npc.enemy_name, npc.trade_state.get("purse", 0)]
	headings[SELL].text = "あなたの鞄　　所持金 %dG" % main.player.gold
	for i in 2: _fill(i, "売れる品はもうない" if i == BUY else "鞄は空だ")
	_choose(side, index[side])

func _show_standing():
	var standing = VillageTrade.standing(main, npc)
	standing_label.text = standing.text
	standing_label.add_theme_color_override("font_color", UiPalette.GOOD if standing.good else UiPalette.BAD)

func _fill(which: int, when_empty: String):
	for child in lists[which].get_children():
		lists[which].remove_child(child)
		child.queue_free()
	if rows[which].is_empty():
		var empty = Label.new()
		empty.text = when_empty
		empty.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
		empty.add_theme_font_size_override("font_size", 15)
		lists[which].add_child(empty)
	for n in rows[which].size(): lists[which].add_child(_make_row(which, n))
	index[which] = clampi(index[which], 0, maxi(0, rows[which].size() - 1))

func _goods_rows() -> Array:
	var result = []
	for entry in VillageTrade.goods(main, npc):
		_add_row(result, entry.item, VillageTrade.ask_price(main, npc, entry.item, visit), VillageTrade.buy_refusal(main, npc, entry.item, visit), entry)
	return result

func _bag_rows() -> Array:
	var result = []
	for item in main.player.equipment_component.bag_data.items:
		_add_row(result, item, VillageTrade.offer_price(main, npc, item, visit), VillageTrade.sell_refusal(main, npc, item, visit), {})
	return result

# Like things at one price share a row; every piece of gear is its own.
func _add_row(result: Array, item: BaseItem, price: int, refusal: String, entry: Dictionary):
	if not item.is_equippable():
		for row in result:
			if row.item.id == item.id and row.price == price and row.refusal == refusal:
				row.count += 1
				return
	result.append({"item": item, "count": 1, "price": price, "refusal": refusal, "entry": entry})

func _make_row(which: int, n: int) -> Button:
	var row = rows[which][n]
	var button = Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = ROW_HEIGHT
	button.mouse_entered.connect(_hover.bind(which, n))
	button.pressed.connect(func():
		_choose(which, n)
		deal())
	var tint = UiPalette.TEXT_FAINT if row.refusal != "" else UiPalette.TEXT
	var caption = Label.new()
	caption.text = _caption(row)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.set_anchors_preset(Control.PRESET_FULL_RECT)
	caption.offset_left = 14
	caption.offset_right = -84
	var price = Label.new()
	price.text = _price_tag(which, row)
	price.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	price.offset_left = -80
	price.offset_right = -14
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label in [caption, price]:
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", tint)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(label)
	_style_row(button, false)
	return button

func _caption(row: Dictionary) -> String: return row.item.name + (" ×%d" % row.count if row.count > 1 else "")

# What nobody here would take has no price to speak of.
func _price_tag(which: int, row: Dictionary) -> String: return "―" if which == SELL and not _has_offer(row) else "%dG" % row.price

func _hover(which: int, n: int): _choose(which, n)

func _can_enter(which: int) -> bool: return not rows[which].is_empty()

func _has_offer(row: Dictionary) -> bool:
	return row.refusal == "" or row.refusal == VillageTrade.POOR

func _style_row(button: Button, chosen: bool):
	var style = StyleBoxFlat.new()
	style.bg_color = Color(UiPalette.ACCENT, 0.12) if chosen else Color(0, 0, 0, 0)
	if chosen:
		style.border_width_left = 2
		style.border_color = UiPalette.ACCENT
	for state in ["normal", "hover", "pressed"]: button.add_theme_stylebox_override(state, style)

# ------------------------------------------------------------------ choosing

func current() -> Dictionary:
	return rows[side][index[side]] if index[side] < rows[side].size() else {}

func _choose(which: int, n: int):
	side = which
	index[which] = n
	_mark_rows()
	var row = current()
	art.queue_redraw()
	item_name.text = row.item.name if not row.is_empty() else ""
	item_text.text = _describe(row.item) if not row.is_empty() else ""
	price_label.text = ""
	note.text = ""
	if row.is_empty(): return
	if side == BUY: price_label.text = "%dG で買う" % row.price
	elif _has_offer(row): price_label.text = "%dG で売る" % row.price
	if row.refusal != "": note.text = row.refusal
	elif visit.has(row.item): note.text = "さっきの取引を取り消す"
	elif not row.entry.is_empty() and row.entry.world_item: note.text = "家に置いてある品"
	note.add_theme_color_override("font_color", UiPalette.BAD if row.refusal != "" else UiPalette.TEXT_DIM)
	_reveal(which, n)

func _mark_rows():
	for i in 2:
		headings[i].add_theme_color_override("font_color", UiPalette.ACCENT if i == side else UiPalette.TEXT_DIM)
		for k in rows[i].size(): _style_row(lists[i].get_child(k), i == side and k == index[i])

# New rows only have their place once the list has been laid out.
func _reveal(which: int, n: int):
	await get_tree().process_frame
	if visible and side == which and index[which] == n and n < rows[which].size(): scrolls[which].ensure_control_visible(lists[which].get_child(n))

func _describe(item: BaseItem) -> String:
	var lines = []
	var stats = ConnectorRules.format_stats({"attack": item.attack, "defense": item.defense, "max_hp": item.max_hp,
		"max_mp": item.max_mp, "dexterity": item.dexterity, "intelligence": item.intelligence})
	if item.strength != 0: stats = ("力%+d " % item.strength) + stats
	if item.is_equippable():
		if stats.strip_edges() != "": lines.append(stats.strip_edges())
		var nature = LinkReactions.nature_text(item)
		if nature != "": lines.append("性質　" + nature)
	if item.charge_text() != "": lines.append("残り　" + item.charge_text())
	if item.restore_text() != "": lines.append("回復　" + item.restore_text())
	lines.append(item.description)
	return "\n".join(lines)

func _draw_art():
	var row = current()
	if row.is_empty(): return
	var item: BaseItem = row.item
	var extent = Vector2(item.get_width(), item.get_height())
	var cell = _art_cell(extent)
	art.draw_set_transform(((art.size - extent * cell) / 2.0).round())
	ItemArt.draw_body(art, item, cell)
	if not item.connectors.is_empty(): ItemArt.draw_ports(art, item, cell)
	art.draw_set_transform(Vector2.ZERO)

func _art_cell(extent: Vector2) -> float: return minf(ART_CELL, minf(art.size.x / extent.x, art.size.y / extent.y))

# ------------------------------------------------------------------ dealing

func deal() -> bool:
	var row = current()
	if row.is_empty() or row.refusal != "": return false
	var done = VillageTrade.buy(main, npc, row.entry, visit) if side == BUY else VillageTrade.sell(main, npc, row.item, visit)
	if not done: return false
	_dealt = true
	main.player.play_pickup_sound()
	refresh()
	return true

func _input(event):
	if not visible: return
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		close()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey: return
	get_viewport().set_input_as_handled() # nothing reaches the map while dealing
	if not event.pressed: return
	var step = Vector2i(InputHandler._get_numpad_direction(event))
	if step == Vector2i.ZERO:
		if event.is_action_pressed("ui_up", true): step = Vector2i.UP
		elif event.is_action_pressed("ui_down", true): step = Vector2i.DOWN
		elif event.is_action_pressed("ui_left"): step = Vector2i.LEFT
		elif event.is_action_pressed("ui_right"): step = Vector2i.RIGHT
	if step.x != 0:
		var other = BUY if step.x < 0 else SELL
		if other != side and _can_enter(other): _choose(other, index[other])
	elif step.y != 0 and not rows[side].is_empty():
		_choose(side, posmod(index[side] + step.y, rows[side].size()))
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not event.echo:
		deal()
