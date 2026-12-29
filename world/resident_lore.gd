class_name ResidentLore
extends RefCounted

# What the residents know about the goal: how the stars came to fall, who lies
# at the bottom and why, and hints that match how the game really works.
# (In the code the nameless star is the furnace's guardian, the guiding stars
# are the cores, the moons are pylons and the depth of the night is heat.)
# Each telling leaves a short note in the journal.

const ROLE_BY_NAME = {"鍛冶屋": "smith", "宿の主人": "innkeeper", "農夫": "farmer", "村の魔道士": "mage", "旅の鍛冶": "smith"}
const ROLE_BY_ID = {
	"elder": "elder", "guard": "guard", "merchant": "merchant", "villager": "villager",
	"stray_mage": "wandering_mage", "wanderer_swordsman": "swordsman",
}

# role -> tellings in order. "note" is the line kept in the journal.
const TOPICS = {
	"elder": [
		{"id": "flame", "line": "昔は、夜になると空いっぱいに光る粒があった。星というんじゃ。旅人はみな、それを見て歩いた。",
			"note": "昔は夜空いっぱいに星があり、旅人はそれを見て歩いた。"},
		{"id": "wake", "line": "ある夜、星が残らず地の底へ落ちた。いちばん底の『天底』で、何かが呼んだのじゃ。",
			"note": "ある夜、いちばん底の『天底』で何かが呼び、星が残らず地の底へ落ちた。"},
		{"id": "seals", "line": "五つの迷宮に、道しるべの星が一つずつある。三つあれば、天底への道が分かる。呼んだ者を叱らんでやってくれ。きっと、寂しかったんじゃ。",
			"note": "五つの迷宮に一つずつある道しるべの星を三つ集めると、天底への道が分かる。"},
	],
	"guard": [
		{"id": "warden", "line": "道しるべの星の前には『星守』がいる。どの迷宮でも地下四階だ。長く番をするうちに、守っている星の名前も忘れたらしい。",
			"note": "道しるべの星は、各迷宮の地下4階で星守が守っている。"},
		{"id": "stone_core", "line": "石の迷宮の『礎星』は、決して動かない星だ。持っていけば、名なし星の足元が揺らいで、いくらか脆くなる。",
			"note": "礎星があると、名なし星の体力が下がる。"},
	],
	"smith": [
		{"id": "cold_forge", "line": "夜の仕事は、星の傾きで時を計ってたんだ。今じゃ、いつ火を落としていいか分からん。",
			"note": "星が消えて、鍛冶場では夜の時を計れなくなった。"},
		{"id": "bellows", "line": "名なし星のまわりには、衛星が二つ回ってるそうだ。『熾星』を持っていれば、片方は初めから止まる。もう片方は、隣に立って自分の手で鎮めるんだな。",
			"note": "名なし星の護りは二つの衛星が支えていて、隣に立てば鎮められ、熾星があれば一つは初めから止まっている。"},
	],
	"innkeeper": [
		{"id": "window", "line": "前は、星を見ながら夜道を来る客がいたもんさ。今じゃ暗くなる前に、みんな戸を閉めちまう。",
			"note": "星が消えてから、夜に宿を訪れる客がいなくなった。"},
		{"id": "tide_core", "line": "水の迷宮から戻った客が言ってたよ。『潮星』は、名なし星の光をやわらげてくれるんだとさ。",
			"note": "潮星があると、名なし星の光が弱まる。"},
	],
	"farmer": [
		{"id": "cold_soil", "line": "種まきの日は、星の並びで決めてたんだ。今年は当てずっぽうさ。芽が出るかどうか。",
			"note": "星の並びが見えず、種まきの日を決められなくなった。"},
		{"id": "sprout_core", "line": "森の迷宮の『芽星』は、命を芽吹かせるんだと。初めて天底に踏み込んだとき、傷も疲れもすっかり癒えるって話だ。",
			"note": "芽星があると、初めて天底に入ったときに全回復する。"},
	],
	"mage": [
		{"id": "stairs", "line": "五つの迷宮は、どれも地上に一つずつ口を開けている。入口の階段には色があってね。水は青、森は緑、火山は赤、結晶は紫。石の迷宮だけは、ただの石段だよ。",
			"note": "地上に一つずつある五つの迷宮の入口は、階段の色が水は青、森は緑、火山は赤、結晶は紫。"},
		{"id": "crystal_core", "line": "結晶の迷宮の『晶星』は、硬いものの継ぎ目を照らす。名なし星の殻も、いくらか薄く感じるはずだ。",
			"note": "晶星があると、名なし星の防御が下がる。"},
	],
	"merchant": [
		{"id": "shortcut", "line": "一度入口を見つけた迷宮なら、見上げの里からまっすぐ向かえるよ。星図帳を開いてごらん。商人は近道に目がなくてね。",
			"note": "一度着いた迷宮へは、見上げの里で星図帳から直接行ける。"},
		{"id": "way_home", "line": "潜る前に、帰りの足を考えておきな。『帰郷の巻物』なら、どこからでも里へ帰れる。なければ、地下六階の村まで降りるか、来た道を登るかだ。",
			"note": "帰郷の巻物があればどこからでも、なくても地下6階の村からなら、見上げの里へ帰れる。"},
		{"id": "dark_road", "line": "星がないと、夜道で方角を見失うんだ。隊商も来たがらない。商いも、星があってこそさ。",
			"note": "星がなくて夜道で方角を見失うので、隊商が来なくなった。"},
	],
	"villager": [
		{"id": "child", "line": "うちの子が、夜が怖いと言うんです。前は、眠るまで一緒に星を数えたのに。",
			"note": "星が消えて、夜を怖がる子がいる。"},
		{"id": "hope", "line": "星を探しに、迷宮へ行かれるんですか。どうか、ご無事で。戻ってこられたら、温かいものを用意しますね。",
			"note": "村の人たちは、星を探す旅の無事を祈っている。"},
	],
	"swordsman": [
		{"id": "dodge", "line": "名なし星が光を溜めたら、赤く染まった床から離れることだ。床の数字を読んで、先の先まで足場を決めろ。強く瞬き始めたら、柱の陰へ走れ。撃ち終えた直後が斬り時だ。",
			"note": "名なし星の光は床の数字の順に来るので、強く瞬き始めたら柱の陰へ逃げ、撃ち終えた直後に攻める。"},
	],
	"wandering_mage": [
		{"id": "sleeper", "line": "あれは敵ではないよ。名前を呼ばれたことがなくて、呼び方も知らないだけさ。落ち着かせたら、隣に立って名前をつけてやるといい。",
			"note": "名なし星を落ち着かせたら、隣に立って名前をつける。"},
	],
}

static func role_of(npc) -> String:
	if not is_instance_valid(npc): return ""
	return ROLE_BY_NAME.get(str(npc.enemy_name), ROLE_BY_ID.get(str(npc.enemy_id), ""))

static func note_of(topic_id: String) -> String:
	for role in TOPICS:
		for topic in TOPICS[role]:
			if topic.id == topic_id: return topic.note
	return ""

# After the star came home it hangs over the village, and they call it by its name.
static func star_greeting(role: String, star: String) -> String:
	match role:
		"elder": return "「%sが、よう見える。……夜に空を見上げるのは、何年ぶりかのう。」" % star
		"guard": return "「夜番が、前より短く感じる。%sが出ているからな。」" % star
		"villager": return "「今夜も出ていますよ、%s。手を振ると、少し光るんです。」" % star
		"innkeeper": return "「窓際の席から埋まるんだよ。みんな、%sを見たがってね。」" % star
		"farmer": return "「%sが出てると、畑の端まで見えるんだ。夜道がこわくなくなった。」" % star
		"smith": return "「鉄が冷めるのを待つあいだ、%sを見てる。……つい、手が止まるな。」" % star
		"mage": return "「%sの動きを書きとめています。ほかの星と、ちゃんと並んでいますよ。」" % star
	return ""

# Residents notice how far the player has come.
static func progress_greeting(role: String, cores: int, required: int) -> String:
	if cores <= 0: return ""
	if cores >= required:
		match role:
			"elder": return "「星が三つ揃うたか……。これで天底への道が分かる。見上げの里から向かうがよい。」"
			"guard": return "「天底へ行くんだな。村のことは任せておけ。」"
			"villager": return "「もうすぐ星が戻るって、みんな話しているんですよ。」"
		return ""
	match role:
		"elder": return "「道しるべの星を見つけたか。……ああ、こんな色じゃった。」"
		"villager": return "「気のせいかしら。空の隅が、ほんの少し光ったような……。」"
		"innkeeper": return "「あんた、星守を倒したんだって？ 今夜はその話で持ちきりだよ。」"
	return ""
