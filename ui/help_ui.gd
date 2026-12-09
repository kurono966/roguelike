extends Control

var panel: Panel
var rich_label: RichTextLabel
var close_button: Button
var _dim: ColorRect

func _ready():
	# Make it cover the screen but with margins
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	
	_dim = ColorRect.new()
	_dim.color = UiPalette.DIM
	add_child(_dim)

	# Background Panel (sized from the viewport in update_layout)
	panel = Panel.new()
	panel.add_theme_stylebox_override("panel", UiPalette.modal_style())
	add_child(panel)
	
	# Title
	var title = Label.new()
	UiPalette.style_heading(title, "HELP — 操作方法")
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 26
	title.offset_left = 40
	panel.add_child(title)
	var rule := ColorRect.new()
	rule.color = UiPalette.LINE_SOFT
	rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	rule.offset_top = 56
	rule.offset_bottom = 57
	rule.offset_left = 40
	rule.offset_right = -40
	panel.add_child(rule)
	
	# Close Button
	close_button = Button.new()
	close_button.text = "閉じる (Esc)"
	close_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	close_button.custom_minimum_size = Vector2(180, 40)
	close_button.offset_left = -90
	close_button.offset_right = 90
	close_button.offset_top = -64
	close_button.offset_bottom = -24
	UiPalette.style_button(close_button)
	close_button.pressed.connect(close)
	panel.add_child(close_button)
	
	# Content
	rich_label = RichTextLabel.new()
	rich_label.bbcode_enabled = true
	rich_label.scroll_active = true
	rich_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	rich_label.offset_left = 40
	rich_label.offset_top = 76
	rich_label.offset_right = -40
	rich_label.offset_bottom = -80
	rich_label.add_theme_constant_override("line_separation", 6)
	
	var help_text = """
[b]移動:[/b] 矢印キー, テンキー (斜め移動対応)
[b]行動予告:[/b] マウスを地形に合わせると可視範囲の経路と既知の危険を表示。照準中は消費HP/MPと範囲を表示。
[b]攻撃:[/b] 敵に体当たり / Sキー / Tabキー (隣接時)
[b]足踏み(待機):[/b] Space, テンキー5

[b]アイテムを拾う:[/b] G
[b]ブッチャー（死体解体）:[/b] B（最大30ターン。力で短縮、技で成功率、知力で上質な肉の確率が上昇。Esc/Bで中断）
[b]インベントリ:[/b] I (Escで閉じる)
[b]冒険手帳:[/b] J（目的と進行を確認。初回は現地で探索、訪問済みの入口のみ里から再訪可能）
[b]最終迷宮の装置・炉:[/b] 隣でEnter
[b]ステータス詳細:[/b] @ (Escで閉じる)
[b]スキルメニュー:[/b] K
[b]休憩 (HP/MP回復):[/b] Q
[b]レベルアップ:[/b] 力・技・知力から1つ、続いて赤・青・黄・紫から1色を選択（数字 / ↑↓とEnter）

[b]遠距離攻撃:[/b] F (射撃モード -> クリック/Fで発射)
[b]投げる:[/b] T (投擲モード -> クリック/Enterで投げる)
[b]決定/行動:[/b] Enter, F, 左クリック
[b]キャンセル:[/b] Esc, 右クリック, Space

[b]設定 (音量調整):[/b] O (Escで閉じる)
[b]ログ表示切替:[/b] L（通常 → 拡大 → 非表示）
[b]ヘルプ:[/b] ? / H
[b]画面の拡大/縮小:[/b] マウスホイール, テンキー+ / -
[b]元のサイズに戻す:[/b] 0, テンキー0, ホイールクリック

[color=#888888]--- デバッグ機能 ---[/color]
[color=#aaaaaa]F1: 強化
F2: 次の階層へジャンプ
F5: セーブ
F9: ロード
F12: God Mode切替[/color]
"""
	# Bold keys read as quiet accent labels rather than heavy bold text.
	help_text = help_text.replace("[b]", "[color=#c2ad85]").replace("[/b]", "[/color]")
	rich_label.text = UiPalette.mute_bbcode(help_text.strip_edges())
	panel.add_child(rich_label)
	get_viewport().size_changed.connect(update_layout)
	update_layout()

func update_layout():
	var viewport_size = get_viewport_rect().size
	_dim.position = Vector2.ZERO
	_dim.size = viewport_size
	panel.size = Vector2(
		min(900.0, max(480.0, viewport_size.x - 80.0)),
		min(680.0, max(360.0, viewport_size.y - 60.0))
	)
	panel.position = (viewport_size - panel.size) / 2

func open():
	update_layout()
	visible = true
	# Pause game? Ideally yes, but depends on game structure. 
	# Since input is handled by InputHandler, we just overlay this.
	
func close():
	visible = false

func _input(event):
	if not visible:
		return
		
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
