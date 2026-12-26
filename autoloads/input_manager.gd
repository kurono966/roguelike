extends Node

# アクション名を直接使用
const ACTION_UP_LEFT = "ui_up_left"
const ACTION_UP_RIGHT = "ui_up_right"
const ACTION_DOWN_LEFT = "ui_down_left"
const ACTION_DOWN_RIGHT = "ui_down_right"
const ACTION_TARGET_ENEMY = "target_enemy"
const ACTION_TOGGLE_INVENTORY = "toggle_inventory"
const ACTION_TOGGLE_LOG = "toggle_log"
const ACTION_TOGGLE_SKILLS = "toggle_skills"

# Browsers keep Esc for themselves (it leaves the full screen), so Backspace does
# everything Esc does. This is how the key is called on screen.
static func cancel_key() -> String: return "Backspace" if OS.has_feature("web") else "Esc"

func _ready():
	print("InputManager: _ready() called")
	get_window().window_input.connect(_let_backspace_cancel)
	# 既存のアクションをクリア
	_clear_all_actions()
	
	# テンキーの斜め移動を設定
	_setup_numpad_inputs()
	
	# デバッグ用：現在のアクション一覧を表示
	print("InputMap actions: ", InputMap.get_actions())

func _clear_all_actions():
	# すべてのアクションを削除して再作成
	var actions = [
		ACTION_UP_LEFT, 
		ACTION_UP_RIGHT, 
		ACTION_DOWN_LEFT, 
		ACTION_DOWN_RIGHT, 
		ACTION_TARGET_ENEMY,
		ACTION_TOGGLE_INVENTORY,
		ACTION_TOGGLE_LOG
	]
	for action in actions:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action)

func _setup_numpad_inputs():
	print("Setting up numpad inputs...")
	
	# インベントリ切り替えキーの設定
	if not InputMap.has_action(ACTION_TOGGLE_INVENTORY):
		InputMap.add_action(ACTION_TOGGLE_INVENTORY)
	
	# Iキーをインベントリ切り替えに割り当て
	var key = InputEventKey.new()
	key.keycode = KEY_I
	InputMap.action_add_event(ACTION_TOGGLE_INVENTORY, key)
	
	# ESCキーもインベントリを閉じるために使用可能に
	var esc_key = InputEventKey.new()
	esc_key.keycode = KEY_ESCAPE
	InputMap.action_add_event(ACTION_TOGGLE_INVENTORY, esc_key)
	
	print("Inventory toggle key (I/ESC) has been set up")
	
	# ログ切り替えキーの設定
	if not InputMap.has_action(ACTION_TOGGLE_LOG):
		InputMap.add_action(ACTION_TOGGLE_LOG)
	
	# Lキーをログ切り替えに割り当て
	var log_key = InputEventKey.new()
	log_key.keycode = KEY_L
	InputMap.action_add_event(ACTION_TOGGLE_LOG, log_key)
	print("Log toggle key (L) has been set up")

	# スキル切り替えキーの設定
	if not InputMap.has_action(ACTION_TOGGLE_SKILLS):
		InputMap.add_action(ACTION_TOGGLE_SKILLS)
	
	var skill_key = InputEventKey.new()
	skill_key.keycode = KEY_K
	InputMap.action_add_event(ACTION_TOGGLE_SKILLS, skill_key)
	print("Skill toggle key (K) has been set up")
	# 既存のイベントをクリア
	for action in [ACTION_UP_LEFT, ACTION_UP_RIGHT, ACTION_DOWN_LEFT, ACTION_DOWN_RIGHT, ACTION_TARGET_ENEMY]:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
	
	# タブキーで敵をターゲット
	var target_enemy = InputEventKey.new()
	target_enemy.keycode = KEY_TAB
	target_enemy.pressed = true
	InputMap.action_add_event(ACTION_TARGET_ENEMY, target_enemy)
	
	# ブラウザでタブキーが使えないためSキーも追加
	var target_enemy_s = InputEventKey.new()
	target_enemy_s.keycode = KEY_S
	target_enemy_s.pressed = true
	InputMap.action_add_event(ACTION_TARGET_ENEMY, target_enemy_s)
	
	print("  - Mapped TAB and S to ", ACTION_TARGET_ENEMY)
	
	# テンキー7/Home: 左上
	var up_left1 = InputEventKey.new()
	up_left1.keycode = KEY_KP_7
	up_left1.pressed = true
	InputMap.action_add_event(ACTION_UP_LEFT, up_left1)
	print("  - Mapped ", OS.get_keycode_string(KEY_KP_7), " to ", ACTION_UP_LEFT)
	
	var up_left2 = InputEventKey.new()
	up_left2.keycode = KEY_HOME
	up_left2.pressed = true
	InputMap.action_add_event(ACTION_UP_LEFT, up_left2)
	print("  - Mapped ", OS.get_keycode_string(KEY_HOME), " to ", ACTION_UP_LEFT)
	
	# テンキー9/PgUp: 右上
	var up_right1 = InputEventKey.new()
	up_right1.keycode = KEY_KP_9
	up_right1.pressed = true
	InputMap.action_add_event(ACTION_UP_RIGHT, up_right1)
	print("  - Mapped ", OS.get_keycode_string(KEY_KP_9), " to ", ACTION_UP_RIGHT)
	
	var up_right2 = InputEventKey.new()
	up_right2.keycode = KEY_PAGEUP
	up_right2.pressed = true
	InputMap.action_add_event(ACTION_UP_RIGHT, up_right2)
	print("  - Mapped ", OS.get_keycode_string(KEY_PAGEUP), " to ", ACTION_UP_RIGHT)
	
	# テンキー1/End: 左下
	var down_left1 = InputEventKey.new()
	down_left1.keycode = KEY_KP_1
	down_left1.pressed = true
	InputMap.action_add_event(ACTION_DOWN_LEFT, down_left1)
	print("  - Mapped ", OS.get_keycode_string(KEY_KP_1), " to ", ACTION_DOWN_LEFT)
	
	var down_left2 = InputEventKey.new()
	down_left2.keycode = KEY_END
	down_left2.pressed = true
	InputMap.action_add_event(ACTION_DOWN_LEFT, down_left2)
	print("  - Mapped ", OS.get_keycode_string(KEY_END), " to ", ACTION_DOWN_LEFT)
	
	# テンキー3/PgDn: 右下
	var down_right1 = InputEventKey.new()
	down_right1.keycode = KEY_KP_3
	down_right1.pressed = true
	InputMap.action_add_event(ACTION_DOWN_RIGHT, down_right1)
	print("  - Mapped ", OS.get_keycode_string(KEY_KP_3), " to ", ACTION_DOWN_RIGHT)
	
	var down_right2 = InputEventKey.new()
	down_right2.keycode = KEY_PAGEDOWN
	down_right2.pressed = true
	InputMap.action_add_event(ACTION_DOWN_RIGHT, down_right2)
	print("  - Mapped ", OS.get_keycode_string(KEY_PAGEDOWN), " to ", ACTION_DOWN_RIGHT)

	_map_numpad_by_position()

	# Fullscreen Toggle (F11)
	if not InputMap.has_action("toggle_fullscreen"):
		InputMap.add_action("toggle_fullscreen")
	
	var f11_key = InputEventKey.new()
	f11_key.keycode = KEY_F11
	InputMap.action_add_event("toggle_fullscreen", f11_key)

# The numpad works the same with NumLock on or off. With NumLock off Windows
# and browsers report the keys as arrows / Home / PageUp / Insert ..., with it
# on as KP digits; both share one physical key, so every direction action also
# listens to the numpad by position.
const NUMPAD_ACTIONS = {
	"ui_up": KEY_KP_8, "ui_down": KEY_KP_2, "ui_left": KEY_KP_4, "ui_right": KEY_KP_6,
	ACTION_UP_LEFT: KEY_KP_7, ACTION_UP_RIGHT: KEY_KP_9,
	ACTION_DOWN_LEFT: KEY_KP_1, ACTION_DOWN_RIGHT: KEY_KP_3,
}

func _map_numpad_by_position():
	for action in NUMPAD_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var ev = InputEventKey.new()
		ev.physical_keycode = NUMPAD_ACTIONS[action]
		var already = false
		for existing in InputMap.action_get_events(action):
			if existing is InputEventKey and existing.physical_keycode == ev.physical_keycode:
				already = true
		if not already:
			InputMap.action_add_event(action, ev)

# Comes before anything in the game sees the key, menus that pop up included.
func _let_backspace_cancel(event: InputEvent):
	if not event is InputEventKey or event.keycode != KEY_BACKSPACE or event.get_modifiers_mask() != 0 or _is_typing(): return
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.key_label = KEY_ESCAPE
	event.unicode = 0

# In a field for text it goes on deleting letters.
func _is_typing() -> bool:
	for window in [get_window()] + get_window().get_embedded_subwindows():
		var focus = window.gui_get_focus_owner() if window.visible else null
		if focus is LineEdit or focus is TextEdit: return true
	return false

func _input(event):
	if event.is_action_pressed("toggle_fullscreen") or (event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_F11):
		var mode = DisplayServer.window_get_mode()
		if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()
