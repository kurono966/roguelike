class_name UiPalette
extends RefCounted

## Shared, restrained UI palette: ink-dark surfaces, hairline borders,
## warm off-white text and one muted brass accent used sparingly.

const BG := Color(0.043, 0.043, 0.047)
const PANEL := Color(0.066, 0.064, 0.062, 0.9)
const PANEL_SOLID := Color(0.078, 0.075, 0.072, 0.97)
const SURFACE := Color(0.105, 0.101, 0.096, 1.0)
const LINE := Color(0.21, 0.2, 0.19, 1.0)
const LINE_SOFT := Color(0.21, 0.2, 0.19, 0.55)
const TEXT := Color(0.87, 0.85, 0.81)
const TEXT_DIM := Color(0.56, 0.54, 0.51)
const TEXT_FAINT := Color(0.36, 0.35, 0.33)
const ACCENT := Color(0.76, 0.68, 0.52)
const GOOD := Color(0.55, 0.67, 0.55)
const BAD := Color(0.74, 0.42, 0.38)
const INFO := Color(0.56, 0.64, 0.72)

const HUD_AUTOLOADS := ["PlayerUi", "LogUI", "GameUI"]

static var _spaced_font: FontVariation
static var _hud_hide_requests := 0


static func panel_style(margin: int = 12, solid: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_SOLID if solid else PANEL
	style.set_border_width_all(1)
	style.border_color = LINE
	style.set_corner_radius_all(2)
	style.set_content_margin_all(margin)
	return style


static func line_style(color: Color = LINE, left_only: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	if left_only:
		style.border_width_left = 2
	else:
		style.set_border_width_all(1)
	style.border_color = color
	return style


## Small, letter-spaced section heading (replaces the old ">> TITLE >>" style).
static func style_heading(label: Label, text: String, size: int = 13) -> void:
	label.text = text
	label.add_theme_color_override("font_color", ACCENT)
	label.add_theme_font_size_override("font_size", size)
	var font := spaced_font()
	if font:
		label.add_theme_font_override("font", font)


static func spaced_font() -> FontVariation:
	if _spaced_font == null:
		var base = ThemeDB.fallback_font
		var theme_res = load("res://ui/themes/main_theme.tres")
		if theme_res and theme_res.default_font:
			base = theme_res.default_font
		_spaced_font = FontVariation.new()
		_spaced_font.base_font = base
		_spaced_font.spacing_glyph = 2
	return _spaced_font


## Hide or show the in-game HUD autoloads (used by title/creation screens).
static func set_hud_visible(tree: SceneTree, shown: bool) -> void:
	if tree == null:
		return
	for autoload_name in HUD_AUTOLOADS:
		var node = tree.root.get_node_or_null(autoload_name)
		if node and "visible" in node:
			node.visible = shown


## Screens that should not show the HUD call push on enter and pop on exit.
## Counting keeps it correct whatever order scene enter/exit happen in.
static func push_hud_hidden(tree: SceneTree) -> void:
	_hud_hide_requests += 1
	set_hud_visible(tree, false)


static func pop_hud_hidden(tree: SceneTree) -> void:
	_hud_hide_requests = maxi(0, _hud_hide_requests - 1)
	if _hud_hide_requests == 0:
		set_hud_visible(tree, true)


# --- Modal screens -------------------------------------------------------

const DIM := Color(0.02, 0.02, 0.022, 0.72)

## Muted connector hues: still distinct from each other, never neon.
const CONNECTOR := {
	"red": Color(0.77, 0.42, 0.37),
	"blue": Color(0.49, 0.59, 0.74),
	"yellow": Color(0.8, 0.72, 0.47),
	"purple": Color(0.63, 0.51, 0.74),
}

## Bright BBCode colors used across the game text, mapped to the palette.
const _BBCODE_COLORS := {
	"red": "#c27a70", "green": "#8cab8c", "lime": "#8cab8c", "yellow": "#d1bf8a",
	"gold": "#c2ad85", "cyan": "#8fa3b8", "aqua": "#8fa3b8", "orange": "#c9a07a",
	"magenta": "#a58fb0", "purple": "#a58fb0", "pink": "#c49aa0", "blue": "#7d97bd",
	"white": "#ded9cf", "gray": "#8f8a82", "grey": "#8f8a82",
	"#aaaaaa": "#8f8a82", "#888888": "#6b6760", "#ff4d40": "#c46a5e",
	"#5599ff": "#7d97bd", "#ffe04d": "#cdb877", "#bd66ff": "#a083bd",
	"#8fdcff": "#8fa3b8", "#ffd700": "#c2ad85", "#ff0000": "#c27a70",
	"#00ff00": "#8cab8c", "#ffff00": "#d1bf8a", "#00ffff": "#8fa3b8",
}

static var _bbcode_regex: RegEx


static func mute_bbcode(text: String) -> String:
	if _bbcode_regex == null:
		_bbcode_regex = RegEx.new()
		_bbcode_regex.compile("\\[color=([#A-Za-z0-9_]+)\\]")
	var out := ""
	var last := 0
	for m in _bbcode_regex.search_all(text):
		out += text.substr(last, m.get_start() - last)
		var key := m.get_string(1).to_lower()
		out += "[color=%s]" % _BBCODE_COLORS.get(key, key)
		last = m.get_end()
	return out + text.substr(last)


## Pull a bright gameplay color toward the palette while keeping its hue.
static func mute(color: Color, saturation: float = 0.5, max_value: float = 0.78) -> Color:
	return Color.from_hsv(color.h, color.s * saturation, minf(color.v, max_value), color.a)


static func modal_style(margin: int = 24) -> StyleBoxFlat:
	return panel_style(margin, true)


static func style_button(button: Button, emphasis: bool = false) -> void:
	var normal := panel_style(0, true)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	if emphasis:
		normal.border_color = Color(ACCENT, 0.55)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.125, 0.118, 0.108, 0.97)
	hover.border_color = ACCENT if emphasis else Color(0.5, 0.45, 0.36)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", ACCENT if emphasis else TEXT_DIM)
	button.add_theme_color_override("font_hover_color", TEXT)
	button.add_theme_color_override("font_focus_color", TEXT)
