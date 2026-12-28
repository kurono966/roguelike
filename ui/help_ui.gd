extends Control
const InputManager = preload("res://autoloads/input_manager.gd")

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
	close_button.text = "閉じる (%s)" % InputManager.cancel_key()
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
	rich_label.focus_mode = Control.FOCUS_ALL # the arrow keys and Page Up / Down turn it
	rich_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	rich_label.offset_left = 40
	rich_label.offset_top = 76
	rich_label.offset_right = -40
	rich_label.offset_bottom = -80
	rich_label.add_theme_constant_override("line_separation", 6)
	
	var help_text = """
[b]移動:[/b] 矢印キー, テンキー (斜め移動対応)
[b]自動で歩く:[/b] E（未踏の場所を探索）／Z（見つけた下り階段へ。地上では迷宮の入口へ）／Shift+Z（見つけた上り階段へ）／クリック（その場所へ）。途中で何かキーを押すと止まる
[b]行動予告:[/b] マウスを地形に合わせると可視範囲の経路と既知の危険を表示。照準中は消費HP/MPと範囲を表示。
[b]見渡す:[/b] X（矢印でカーソルを動かし、敵・物・地形を調べる。世界地図では離れた土地や迷宮の入口も見られる。ターンは進まない。X か {cancel} で終わる）
[b]世界地図:[/b] M（地上でだけ開ける。矢印で隣の土地へ旅をし、M か Enter でその土地に降りる。どこへも行かずに閉じれば、元の場所に戻るだけでターンは進まない）。地上の土地はひとつながりで、歩いて端を越えても、そのまま隣の土地へ続く
[b]攻撃:[/b] 敵に体当たり / Sキー / Tabキー (隣接時)
[b]足踏み(待機):[/b] Space, テンキー5
[b]押す:[/b] P（隣の敵を1マス押す。壁や敵にぶつけると激突ダメージ。穴・溶岩・水・炎・罠・氷へ押し込める。重い敵は力が要る。怪力の薬を飲んでいる間は3マス飛ばせる）
[b]不意打ち:[/b] 気付いていない敵（頭上に「…」）への攻撃は必中で1.5倍。草むらや曲がり角に潜んで待ち伏せる
[b]見つめる:[/b] 最後に動いた・攻撃した方を向いている。待機すると全方向を見る。背後の相手は見ていない（見返り地蔵はその隙に動き、歩いて逃げる相手には追いすがって殴る）
[b]怪しい品:[/b] 名前が1文字だけ違う品は、品に化けた魔物かもしれない。離れて物を投げるか撃てば先手を取れる
[b]迷宮:[/b] 始まりの迷宮は里の中、ほかの五つは世界地図（M）に一つずつ入口がある。中の階段は同じ迷宮の上下の階にだけつながる。一度入れば里の星図帳（J）から直接行ける
[b]星図にない塔:[/b] 里の近くに建つ寄り道の塔（世界地図に入口）。登らなくても星に名前はつけられる。上へ続く階段もZ、戻る階段はShift+Z。本編に出すか未定の試作の魔物だけが棲み、マウスを合わせるかXで見ると癖と破り方が分かる
[b]二つ名の敵:[/b] まれに「俊足の」「・炎」のような二つ名を持つ強い敵が現れる（頭に冠）。二つ名ごとに性能が違い、マウスを合わせるかXで見ると内容が分かる。倒すと経験値が多く、必ず装備を落とす
[b]夜の深さ:[/b] 1000ターンごとに深まり、新しく会う敵が強くなって、迷宮の決まりが1つずつ変わる。星に名前をつけるまで戻らない。今の段階は画面の上、内容は星図帳（J）で見られる
[b]防御:[/b] 敵の近接攻撃を防御の分だけ減らす。ただし、どれだけ固めても攻撃の4分の1は貫通する
[b]敵の強さ:[/b] 同じ種類の敵でも、深い階ほど、道しるべの星を多く持つほどHPと攻撃が高くなる（弱い種類ほど伸びが大きい。弓や術を使う敵は打たれ弱い）。魔法の威力は知力とレベルで伸びる
[b]深手:[/b] 貫通した分は深手になり、待っても休んでも、癒やしの光でも治らない（HPバーの右端の色が違う部分）。霊薬・黄金の金平糖・薬草・蜂蜜・焚き火・祠は、深手から先に治す。レベルが上がると全快する。深手は最大HPの4割まで
[b]動きを止める攻撃:[/b] 凍結・麻痺・糸は、当たっても約3割の確率でしか効かない（敵の攻撃も同じ。ダメージは必ず入る）
[b]凍結:[/b] 氷雪球か氷結が効いた敵は2ターン動けない。氷以外の攻撃を当てると砕けて1.5倍のダメージになるが、敵は動けるようになる。解けたあと4ターンは凍らない。星守と名なし星は凍らない
[b]杖:[/b] 炎・氷・雷の杖は知力を上げ、技も1つ使えるようになる。同じ属性の魔法には知力が1.5倍乗り、炎は知力が高いほど炎上が痛くなり、氷は長く凍って砕くと2倍、雷は2マス先の敵まで跳んで自分には当たらない。村の魔道士が売り、迷宮にも落ちている
[b]星守（ほしもり）:[/b] 迷宮ごとに守りの癖があり、破り方も違う（カーソルを合わせると分かる）。大技は1ターン前に赤いマスで予告されるので、離れてかわす
[b]地形:[/b] ひび割れた床は踏むと次のターンの終わりに崩落／穴に落ちると下の階の真下に着く（立てない所なら、いちばん近い床）。穴に入った物や死体も下の階に落ちている／浅瀬は命中低下・雷が伝わる・火が消える／油だまりは引火すると一気に燃える／草・木・木の壁・油のほか、花・切り株・倒木・茂み・薬草・道標なども燃え、ターンごとに隣へ燃え広がる。燃え尽きた物はなくなる。流れ星や名なし星の炎でも火がつく／溶岩に落ちると、自分で動いて陸に上がるまで、中にいるターンごとに炎のダメージを受ける（敵も仲間も同じ）

[b]話す:[/b] V（相手を選んで決定）。落ちた星の話を聞いたり、困りごとを引き受けたり（同時に3つまで）、仲間に誘ったりできる
[b]売り買い:[/b] 住民と話して「売り買いする」。何を扱い何を買い取るかは人それぞれ。信用されると安くなり、盗みや悪評で渋くなる。盗んだ品はその村では売れない
[b]アイテムを拾う:[/b] G
[b]解体:[/b] B（最大30ターン。力で短縮、技で成功率、知力で特別な品の確率が上昇。特別な品は、固有の部位がある敵ならその部位、ない敵なら上質な肉。部位は解体でしか手に入らない。{cancel}/Bで中断。空腹でHPが減るときは、続けるかやめるかを選べる）
[b]亡骸:[/b] 帰らなかった測量士は、倒れた階に横たわっている。隣で B を押して弔うと、形見を1つ残す。着いて30ターンたつと墓守・人魂・死神が探し始め（閉じた扉も開ける）、先に見つかると「〇〇の亡者」になって蘇る。生前の戦い方をする強敵だが、倒せば形見は多め（3つまで）。誰がどこにいるかは星図帳（J）に載る
[b]インベントリ:[/b] I ({cancel}で閉じる)。装備は R か右クリックのメニューで回せる（ドラッグ中は R / ホイール）。その場で続けて何度回しても1ターン
[b]鞄の整理:[/b] インベントリで T。拾うときに形が合わなければ、自動で詰め直す
[b]装備の入れ替え:[/b] E かダブルクリックで装備・外す、1～3 で右の比較欄の番号のとおりに装備。M で持って矢印で動かし Enter で置く（{cancel}でやめる）。装備の上に重ねて置くと入れ替わる。どれも1ターン
[b]装備の比較:[/b] 品を選ぶと、装備したあとの攻撃・防御・接続・星座の変化が右の欄に出る
[b]装備の端子:[/b] 同じ色を向かい合わせると接続（赤=攻撃 青=防御 黄=命中 紫=会心、虹はどの色とも）。同色2本で共鳴Ⅰ・4本で共鳴Ⅱ、四色そろうと調和。レベルアップで上げた色（適性）ほど、その色の接続・共鳴・混線が強くなる
[b]星座:[/b] つなぐ装備の「性質」の組み合わせで星座ができ、固有の効果が生まれる（例：炎×盾で、殴ってきた敵が燃える）。違う色を向かい合わせた「混線」は数値が伸びない代わりに変わった効果が出る。輪や長い連なりにも効果がある。見つけた星座は @ の記録に残る
[b]星図帳:[/b] J（目的と進行を確認。初回は現地で探索、訪問済みの入口のみ里から再訪可能）
[b]里へ帰る:[/b] 帰郷の巻物を読めば、どこからでも見上げの里へ帰れる（一度きり。商人が売り、迷宮にも落ちている）。巻物がなくても、地下6階の村、星守を倒した地下4階、星に名前をつけたあとの天底からは星図帳（J）で帰れる。ほかの場所からは階段と世界地図を歩いて戻る
[b]クリアのあと:[/b] 勝利画面から、そのまま旅を続けるか、レベル・装備・持ち物を持って次の周の世界へ旅立つかを選べる。続けた場合も、見上げの里の星図帳（J）からいつでも次の周へ行ける。次の周は夜の深さ 5 から始まり、敵が強く、どの階も3階ぶん深い敵と品が出る
[b]天底（てんてい）の衛星・名なし星:[/b] 隣でEnter（衛星は鎮める。落ち着いた名なし星には、10文字までの名前をつける）
[b]名なし星:[/b] 衛星（◇）が回っているあいだは傷を負いにくく、遠くからの攻撃はほとんど通らない。床の数字は光が来る順番。光は炎と同じで、炎に強い装備で和らぐ。強く瞬き始めたら柱の陰（青い枠）へ。撃ち終えてむき出しになった芯には2倍入る。衛星はあとで1つずつ回り直す。
一撃のうち50を超えた分は4分の1しか入らない。体力が3分の2と3分の1になった所で必ず踏みとどまり、芯を隠して次の瞬きに入る
[b]野外の物を使う:[/b] 上か隣でEnter（宝箱・薬草・焚き火・祠・道標・石碑など。マウスを合わせると説明。消費したものは時間で戻るものもある）
[b]ステータス詳細:[/b] @ ({cancel}で閉じる)
[b]ショートカット:[/b] 1～9、または右下の欄をクリック。マスをドラッグ・アンド・ドロップすると、2つのキーの中身が入れ替わる。空いているマスにも移せる
[b]スキルメニュー:[/b] K。Tab か ←→ で「覚える」に切り替えると、どの能力と色を上げれば何を覚えるかが図で分かる。Enter で目標に決めると、レベルアップのときに選ぶべきものへ印（◆）が付く
[b]時間差の技:[/b] 刻印・引き渦・時戻しは、仕掛けてから決まったターン後に、敵が動いた直後に発動する。自分の印は青、敵の予告は赤。印の数字は、発動までに自分が行動できる回数。同じ種類は1つまで。同時に発動するときは、引き渦→時戻し→刻印の順
[b]場所を変える技:[/b] 位置替えは、見えている敵か仲間と自分の場所を入れ替える。足元の刻印・油・水は、そのまま相手に効く。地形すくいは、隣か足元にあるものを1つ持ち上げ、もう一度使うと4マス先まで投げられる。水や溶岩から、壁・扉・置き物・品物・死体・罠・生き物まで、穴と階段のほかはほとんど持てる（同じマスにいくつもあれば選ぶ）。床をすくうと穴があき、壁や床を穴・水・溶岩に投げると埋まる。草や火山灰は敵に当てると3ターン視界を奪う。生き物は3ターンのうちに投げないと、暴れて攻撃力ぶんのダメージを与え、隣に飛び出す
[b]休憩 (HP/MP回復):[/b] Q
[b]レベルアップ:[/b] 力・技・知力から1つ、続いて赤・青・黄・紫から1色を選択（数字 / ↑↓とEnter）

[b]遠距離攻撃:[/b] F (射撃モード -> クリック/Fで発射)
[b]投げる:[/b] T (投擲モード -> クリック/Enterで投げる)
[b]決定/行動:[/b] Enter, F, 左クリック
[b]ポーズメニュー:[/b] {cancel}（ほかに閉じるものがない時に開き、ゲームが止まる。記録・読み込み・設定・操作方法・タイトルへ戻る。自動で歩いている時や休んでいる時は、まずそれを止める）
[b]キャンセル:[/b] Esc か Backspace（どの画面でも同じ働き。ブラウザ版では Backspace を使う）、右クリック。狙いをつけている時とインベントリでは Space でも。地図の上では Space は1ターン待つ、会話や星図帳では決定

[b]保存 / 読み込み:[/b] F5 / F9。ポーズメニューからは、自動の記録も選んで読み込める
場所を移るときと窓を閉じるときは、自動でも記録される。タイトルの「つづきから」で選べる。

[b]設定 (音量調整):[/b] O ({cancel}で閉じる)
[b]ログ表示切替:[/b] L（通常 → 拡大 → 非表示）
[b]ヘルプ:[/b] ? / H
[b]画面の拡大/縮小:[/b] マウスホイール, テンキー+ / -
[b]元のサイズに戻す:[/b] 0, テンキー0, ホイールクリック

[color=#888888]--- デバッグ機能 ---[/color]
[color=#aaaaaa]F1: 強化
F2: 次の階層へジャンプ
F12: God Mode切替[/color]
""".replace("{cancel}", InputManager.cancel_key())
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
	rich_label.grab_focus()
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
