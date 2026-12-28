extends Control
const InputManager = preload("res://autoloads/input_manager.gd")

var panel: Panel
var left_rich_label: RichTextLabel
var right_rich_label: RichTextLabel
var close_button: Button
var _dim: ColorRect

func _ready():
	# Make it cover the screen but with margins
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	
	_dim = ColorRect.new()
	_dim.color = UiPalette.DIM
	add_child(_dim)

	# Background Panel
	panel = Panel.new()
	add_child(panel)
	panel.add_theme_stylebox_override("panel", UiPalette.modal_style())
	
	# Title
	var title = Label.new()
	panel.add_child(title)
	UiPalette.style_heading(title, "CHARACTER STATUS")
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 26
	title.offset_left = 48
	var rule := ColorRect.new()
	panel.add_child(rule)
	rule.color = UiPalette.LINE_SOFT
	rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	rule.offset_top = 56
	rule.offset_bottom = 57
	rule.offset_left = 48
	rule.offset_right = -48
	
	# HBoxContainer for 2 columns
	var hbox = HBoxContainer.new()
	panel.add_child(hbox)
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 48
	hbox.offset_top = 76
	hbox.offset_right = -48
	hbox.offset_bottom = -100
	hbox.add_theme_constant_override("separation", 60)
	
	# Left Column (RichTextLabel)
	left_rich_label = RichTextLabel.new()
	hbox.add_child(left_rich_label)
	left_rich_label.bbcode_enabled = true
	left_rich_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_rich_label.scroll_active = true
	
	# Right Column (RichTextLabel)
	right_rich_label = RichTextLabel.new()
	hbox.add_child(right_rich_label)
	right_rich_label.bbcode_enabled = true
	right_rich_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_rich_label.scroll_active = true
	
	# Close Button
	close_button = Button.new()
	panel.add_child(close_button)
	close_button.text = "閉じる (%s)" % InputManager.cancel_key()
	close_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	close_button.custom_minimum_size = Vector2(180, 40)
	close_button.offset_left = -90
	close_button.offset_right = 90
	close_button.offset_top = -64
	close_button.offset_bottom = -24
	UiPalette.style_button(close_button)
	
	close_button.pressed.connect(close)
	
	get_viewport().size_changed.connect(update_layout)
	update_layout()

func update_layout():
	var viewport_size = get_viewport_rect().size
	panel.size = Vector2(
		min(1100.0, max(480.0, viewport_size.x - 40.0)),
		min(700.0, max(360.0, viewport_size.y - 40.0))
	)
	panel.position = (viewport_size - panel.size) / 2
	if _dim:
		_dim.position = Vector2.ZERO
		_dim.size = viewport_size

func open():
	visible = true
	update_status_info()
	update_layout() # Ensure correct position when opening
	close_button.grab_focus()

func close():
	visible = false

func _input(event):
	if not visible:
		return
		
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
		
	# Also toggle off if @ key is pressed again
	if event is InputEventKey and event.pressed and not event.is_echo():
		if event.keycode == KEY_AT or event.unicode == 64:
			close()
			get_viewport().set_input_as_handled()
			return

func update_status_info():
	var player = get_tree().get_first_node_in_group("player")
	if not player:
		left_rich_label.text = "[color=red]プレイヤーが見つかりません。[/color]"
		right_rich_label.text = ""
		return
		
	var gs = get_node_or_null("/root/GameState")
	
	# Class translation
	var class_name_str = "見習い測量士"
	if gs:
		class_name_str = gs.CLASS_NAMES.get(gs.player_class, class_name_str)
			
	var player_name_str = gs.player_name if gs else "旅人"
	
	# Equipment Stats
	var eq = {
		"attack": 0,
		"defense": 0,
		"max_hp": 0,
		"max_mp": 0,
		"strength": 0,
		"dexterity": 0,
		"intelligence": 0
	}
	if player.has_method("_get_equipment_stats"):
		eq = player._get_equipment_stats()
	
	# Attributes representation
	var str_total = player.strength + eq.strength
	var dex_total = player.dexterity + eq.dexterity
	var int_total = player.intelligence + eq.intelligence
	
	var str_text = "%d" % player.strength
	if eq.strength != 0:
		str_text += " [color=green](%+d)[/color]" % eq.strength
	if Might.of(player) > 0:
		str_text += " [color=gold](怪力%+d)[/color]" % Might.of(player)
		
	var dex_text = "%d" % player.dexterity
	if eq.dexterity != 0:
		dex_text += " [color=green](%+d)[/color]" % eq.dexterity
		
	var int_text = "%d" % player.intelligence
	if eq.intelligence != 0:
		int_text += " [color=green](%+d)[/color]" % eq.intelligence

	# Active Status Effects
	var effects_text = ""
	var effect_lines = []
	for condition in Conditions.list(player, player.get_parent()):
		if condition.id in ["tidy", "messy"]: continue # has its own line above (整頓補正)
		var line = "[color=#%s]%s[/color] %s" % [Conditions.color_of(condition.kind).to_html(false), condition.name, condition.short]
		if condition.turns >= 0: line += "（あと%dターン）" % condition.turns
		effect_lines.append(line)
	effects_text = "\n".join(effect_lines) if not effect_lines.is_empty() else "[color=#888888]なし[/color]"

	# Special traits
	var traits = []
	if player.can_swim:
		traits.append("[color=cyan]・水泳可能 (水路を移動可能)[/color]")
	if player.has_knockback:
		traits.append("[color=orange]・ノックバック付与 (攻撃時敵を弾き飛ばす)[/color]")
	
	if gs and gs.player_class == 0:
		traits.append("[color=cyan]・適応力 (視界内に敵がいる時、前と異なる行動でMP+1)[/color]")
	# Check for class specific abilities
	if gs and gs.player_class == 2: # Rogue
		traits.append("[color=green]・草眼 (草むらのなかの視界が広い)[/color]")
	if gs and gs.player_class == 3: # Mage
		traits.append("[color=orange]・炎耐性 (炎ダメージ常時半減)[/color]")
	if gs and gs.player_class == 1: # Warrior
		traits.append("[color=orange]・闘争本能 (隣接敵1体につき攻撃+40%、最大+120%)[/color]")
		
	var traits_text = "\n".join(traits) if not traits.is_empty() else "[color=#888888]特になし[/color]"

	# Left Column BBCode
	var left_text = ""
	left_text += "[b][font_size=22]基本ステータス[/font_size][/b]\n"
	left_text += "[color=#aaaaaa]名前:[/color] [b]%s[/b]\n" % player_name_str
	left_text += "[color=#aaaaaa]クラス:[/color] %s\n" % class_name_str
	left_text += "[color=#aaaaaa]レベル:[/color] [color=yellow][b]%d[/b][/color]\n" % player.level
	left_text += "[color=#aaaaaa]経験値:[/color] %d / %d\n" % [player.exp, player.exp_to_next_level]
	left_text += "[color=#aaaaaa]所持金:[/color] [color=gold][b]%dG[/b][/color]\n" % player.gold
	var infamy = player.notoriety if "notoriety" in player else 0
	if infamy > 0:
		var infamy_note = "お尋ね者" if infamy >= NpcCrime.WANTED_AT else "噂が広まっている"
		left_text += "[color=#aaaaaa]悪名:[/color] [color=#ff6650][b]%d[/b][/color] （%s）\n" % [infamy, infamy_note]
	left_text += "\n"
	left_text += "[b][font_size=22]バイタル[/font_size][/b]\n"
	left_text += "[color=#aaaaaa]ＨＰ:[/color] [color=red][b]%d[/b][/color] / [color=red]%d[/color]\n" % [player.hp, player.max_hp]
	left_text += "[color=#aaaaaa]ＭＰ:[/color] [color=cyan][b]%d[/b][/color] / [color=cyan]%d[/color]\n" % [player.mp, player.max_mp]
	left_text += "[color=#aaaaaa]満腹度:[/color] %d / %d\n" % [player.hunger, player.max_hunger]
	left_text += "\n"
	left_text += "[b][font_size=22]基礎能力値[/font_size][/b]\n"
	left_text += "[color=#aaaaaa]力 (STR):[/color] %s (合計: [b]%d[/b])\n" % [str_text, str_total]
	left_text += "[color=#aaaaaa]技 (DEX):[/color] %s (合計: [b]%d[/b])\n" % [dex_text, dex_total]
	left_text += "[color=#aaaaaa]知力 (INT):[/color] %s (合計: [b]%d[/b])\n" % [int_text, int_total]
	
	left_text += "\n[b]コネクタ適性[/b]\n"
	left_text += "[color=#ff4d40]赤 %d[/color] / [color=#5599ff]青 %d[/color] / [color=#ffe04d]黄 %d[/color] / [color=#bd66ff]紫 %d[/color]\n" % [player.get_connector_affinity("red"), player.get_connector_affinity("blue"), player.get_connector_affinity("yellow"), player.get_connector_affinity("purple")]
	var per_link = ConnectorRules.COLORS.map(func(color): return ConnectorRules.format_stats(ConnectorRules.effects({color: 1}, player.connector_affinity)))
	left_text += "接続1本の効果： [color=#ff4d40]%s[/color] / [color=#5599ff]%s[/color] / [color=#ffe04d]%s[/color] / [color=#bd66ff]%s[/color]\n" % per_link
	left_text += "レベルアップで上げた色ほど、その色の接続・共鳴・混線が強くなる。\n"
	left_text += "同じ色の接続2本で共鳴Ⅰ、4本で共鳴Ⅱ。四色すべて接続すると調和。\n"
	left_text += "\n[b]習得間近のスキル（不足合計5以下）[/b]\n力・技・知力と4色の不足分を合計。レベルは別判定。\n"
	left_text += player.get_nearby_skill_unlocks_text() + "\n"
	left_text += "\n[color=#aaaaaa]すべてのスキルと、覚えるまでの道のりは K の「覚える」で図になっている。[/color]\n"
	left_rich_label.text = _quiet_headings(UiPalette.mute_bbcode(left_text))

	# Right Column (Combat Stats and Equipment)
	var right_text = ""
	right_text += "[b][font_size=22]戦闘能力値[/font_size][/b]\n"
	right_text += "[color=#aaaaaa]攻撃力:[/color] [color=orange][b]%d[/b][/color]\n" % player.attack_power
	if player.has_method("get_battle_instinct_state"):
		var _bi = player.get_battle_instinct_state()
		if float(_bi.get("bonus", 0.0)) > 0.0:
			right_text += "[color=orange]闘争本能 +%d%% (隣接%d)[/color]\n" % [int(round(float(_bi.get("bonus", 0.0)) * 100.0)), int(_bi.get("count", 0))]
	right_text += "[color=#aaaaaa]防御力:[/color] [color=green][b]%d[/b][/color]\n" % player.defense_power
	right_text += "[color=#aaaaaa]会心率:[/color] %.1f%%\n" % (player.crit_rate * 100.0)
	right_text += "[color=#aaaaaa]貫通率:[/color] %.1f%%\n" % (player.penetration_rate * 100.0)
	if player.has_method("get_overflow_penetration_bonus"):
		var _ov_pen = float(player.get_overflow_penetration_bonus())
		if _ov_pen > 0.0005:
			right_text += "[color=cyan]命中超過→貫通 +%.1f%%[/color]\n" % (_ov_pen * 100.0)
	
	right_text += "[color=#aaaaaa]命中率:[/color] %.1f%%\n" % (clamp(player.hit_rate, 0.0, 1.0) * 100.0)
	if player.has_method("get_raw_hit_rate"):
		var _raw_hit = float(player.get_raw_hit_rate())
		if _raw_hit > 1.0005:
			right_text += "[color=cyan]命中超過 +%.1f%% (半分が貫通に変換)[/color]\n" % ((_raw_hit - 1.0) * 100.0)

	# Organization density details
	var bonus_info = player.get_inventory_bonus_state() if player.has_method("get_inventory_bonus_state") else {"message": ""}
	if bonus_info.message != "":
		right_text += "[color=#aaaaaa]整頓補正:[/color]%s\n" % bonus_info.message
	
	right_text += "\n"
	right_text += "[b][font_size=22]かかっている効果 / 特性[/font_size][/b]\n"
	right_text += "[color=#aaaaaa]効果:[/color]\n%s\n" % effects_text
	right_text += "[color=#aaaaaa]特殊特性:[/color]\n%s\n" % traits_text
	right_text += "\n"
	
	# Equipment details
	right_text += "[b][font_size=22]装備中のアイテム[/font_size][/b]\n"
	var equipped_items_text = ""
	if player.equipment_component and player.equipment_component.equipment_data and not player.equipment_component.equipment_data.items.is_empty():
		var items_list = []
		for item in player.equipment_component.equipment_data.items:
			var stat_parts = []
			if item.attack != 0: stat_parts.append("攻+%d" % item.attack)
			if item.defense != 0: stat_parts.append("防+%d" % item.defense)
			if item.max_hp != 0: stat_parts.append("HP+%d" % item.max_hp)
			if item.max_mp != 0: stat_parts.append("MP+%d" % item.max_mp)
			if item.strength != 0: stat_parts.append("力+%d" % item.strength)
			if item.dexterity != 0: stat_parts.append("器+%d" % item.dexterity)
			if item.intelligence != 0: stat_parts.append("知+%d" % item.intelligence)
			
			if item.effects.get("hit_bonus", 0.0) != 0.0:
				stat_parts.append("命中+%.1f%%" % (float(item.effects["hit_bonus"]) * 100.0))
			if item.effects.get("crit_bonus", 0.0) != 0.0:
				stat_parts.append("会心+%.1f%%" % (float(item.effects["crit_bonus"]) * 100.0))
			if item.effects.get("penetration_bonus", 0.0) != 0.0:
				stat_parts.append("貫通+%.1f%%" % (float(item.effects["penetration_bonus"]) * 100.0))

			var stat_desc = ""
			if not stat_parts.is_empty():
				stat_desc = " (" + "/".join(stat_parts) + ")"
			
			items_list.append("・[color=yellow]%s[/color]%s" % [item.name, stat_desc])
		equipped_items_text = "\n".join(items_list)
	else:
		equipped_items_text = "[color=#888888]装備なし[/color]"
		
	right_text += equipped_items_text
	if player.equipment_component:
		var connector_bonus = player.equipment_component.get_connector_bonus()
		var affinity = player.equipment_component.get_connector_affinities()
		var hex = {"red": "#ff4d40", "blue": "#5599ff", "yellow": "#ffe04d", "purple": "#bd66ff"}
		right_text += "\n[color=#8fdcff]接続辺[/color]\n"
		for color in ConnectorRules.COLORS:
			var n = int(connector_bonus.get(color, 0))
			var effect = ConnectorRules.format_stats(ConnectorRules.effects({color: n}, affinity))
			var tier = ConnectorRules.resonance_tier(n)
			var tier_text = "（%s）" % ConnectorRules.resonance_name(color, tier) if tier > 0 else ""
			right_text += "[color=%s]%s %d: %s%s[/color]\n" % [hex[color], ConnectorRules.NAMES[color], n, effect if effect != "" else "効果なし", tier_text]
		if ConnectorRules.has_harmony(connector_bonus):
			right_text += "[color=gold]四色調和: %s[/color]\n" % ConnectorRules.format_stats(ConnectorRules.HARMONY)
		right_text += _reaction_record(player)
	
	right_rich_label.text = _quiet_headings(UiPalette.mute_bbcode(right_text))

# Every link reaction: what the known ones do and half the recipe of the rest.
func _reaction_record(player) -> String:
	var known: Array = player.discovered_reactions
	var active: Array = player.equipment_component.get_link_reaction_ids()
	var ids = LinkReactions.all_ids()
	var text = "\n[b][font_size=22]星座の記録 %d/%d[/font_size][/b]\n" % [known.size(), ids.size()]
	text += "[color=#888888]装備の性質は、持ち物にマウスを合わせると分かる。[/color]\n"
	for id in ids:
		if not known.has(id): continue
		var entry = LinkReactions.info(id)
		var mark = "[color=gold]◆%s（発動中）[/color]" % entry.name if active.has(id) else "◆%s" % entry.name
		text += "%s [color=#8fdcff]%s[/color]\n　[color=#aaaaaa]%s[/color]\n" % [mark, LinkReactions.recipe_text(id), LinkReactions.effect_text(id, player.connector_affinity)]
		var growth = LinkReactions.growth_text(id)
		if growth != "": text += "　[color=#888888]%s[/color]\n" % growth
	for id in ids:
		if not known.has(id): text += "[color=#888888]◇未発見　%s[/color]\n" % LinkReactions.hint_text(id)
	return text

# Section titles become small accent text; remaining bold becomes brighter text
# (the display font's faux-bold smears at these sizes).
func _quiet_headings(text: String) -> String:
	text = text.replace("[b][font_size=22]", "[color=#c2ad85][font_size=17]").replace("[/font_size][/b]", "[/font_size][/color]")
	return text.replace("[b]", "[color=#ece7dd]").replace("[/b]", "[/color]")
