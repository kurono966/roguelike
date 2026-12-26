class_name ResidentLore
extends RefCounted

# What the residents know about the goal: why the light is failing, what the
# furnace and the seals are, and hints that match how the game really works.
# Each telling leaves a short note in the journal.

const ROLE_BY_NAME = {"鍛冶屋": "smith", "宿の主人": "innkeeper", "農夫": "farmer", "村の魔道士": "mage"}
const ROLE_BY_ID = {
	"elder": "elder", "guard": "guard", "merchant": "merchant", "villager": "villager",
	"stray_mage": "wandering_mage", "wanderer_swordsman": "swordsman",
}

# role -> tellings in order. "note" is the line kept in the journal.
const TOPICS = {
	"elder": [
		{"id": "flame", "line": "里の灯は、ただの火ではない。遠い昔、地の底の『深層の炉』から分けてもらった火じゃ。どの村の灯も、元をたどれば同じ炉につながっておる。",
			"note": "村々の灯は、地の底の『深層の炉』から分けられた火。"},
		{"id": "wake", "line": "その炉が、ある夜ふいに目を覚ました。分けた火を、地の底へ吸い戻しておるのじゃ。灯は夜ごとに細っていく。すっかり消えれば、わしらは冬を越せまい。",
			"note": "炉が目を覚まし、分けた火を吸い戻している。だから灯が細っていく。"},
		{"id": "seals", "line": "昔の者は、五つの封印核で炉を眠らせた。核は五つの迷宮に納めてある。三つを持ち寄れば、炉への道が開く。壊すのではないぞ。もう一度、眠らせてやっておくれ。",
			"note": "封印核を三つ集めると炉への道が開く。炉は壊さず、眠らせる。"},
	],
	"guard": [
		{"id": "warden", "line": "核の前には『封印守』がいる。どの迷宮でも地下四階だ。長く番をするうちに、何を守っているのかも忘れたらしい。話は通じんぞ。",
			"note": "封印核は各迷宮の地下4階で、封印守が守っている。"},
		{"id": "stone_core", "line": "石の迷宮の『礎の核』を持っていけば、炉の守護者は足元が揺らいで、いくらか脆くなる。守備隊に代々伝わる話だ。",
			"note": "礎の核があると、炉の守護者の体力が下がる。"},
	],
	"smith": [
		{"id": "cold_forge", "line": "近ごろは、いくら風を送っても鉄が赤くならん。火の芯が、どこかへ抜けていくみたいでな。灯が細ったのと同じ頃からだ。",
			"note": "鍛冶場の火も弱っている。灯が細ったのと同じ頃から。"},
		{"id": "bellows", "line": "深層の炉には、火をあおる装置が二つあるそうだ。火山の迷宮の『熾の核』を持っていれば、片方は初めから止まる。もう片方は、隣に立って自分の手で止めるんだな。",
			"note": "炉の増幅装置は二つ。隣に立てば止められ、止めると守護者の護りが薄れる。熾の核があれば一つは動かない。"},
	],
	"innkeeper": [
		{"id": "window", "line": "前は、夜になるとこの窓の灯を目当てに旅人が来たもんさ。今じゃ暗くなる前に、みんな戸を閉めちまう。寂しいもんだよ。",
			"note": "灯が細ってから、宿を訪れる旅人が減った。"},
		{"id": "tide_core", "line": "水の迷宮から戻った客が言ってたよ。『潮の核』は、炉の熱波をやわらげてくれるんだとさ。",
			"note": "潮の核があると、炉の熱波が弱まる。"},
	],
	"farmer": [
		{"id": "cold_soil", "line": "灯が細ってから、土まで冷えちまった。芽は出るんだが、伸びる前にしおれるんだ。このままじゃ、来年まく種も残らねえ。",
			"note": "土が冷え、作物が育たなくなっている。"},
		{"id": "sprout_core", "line": "森の迷宮の『芽の核』は、命を芽吹かせるんだと。初めて炉の間に踏み込んだとき、傷も疲れもすっかり癒えるって話だ。",
			"note": "芽の核があると、初めて炉の間に入ったときに全回復する。"},
	],
	"mage": [
		{"id": "stairs", "line": "五つの迷宮は、どれも地上に一つずつ口を開けている。入口の階段には色があってね。水は青、森は緑、火山は赤、結晶は紫。石の迷宮だけは、ただの石段だよ。",
			"note": "五つの迷宮は、地上に入口が一つずつ。階段の色は水が青、森が緑、火山が赤、結晶が紫。"},
		{"id": "crystal_core", "line": "結晶の迷宮の『晶の核』は、硬いものの継ぎ目を見抜く。炉の守護者の装甲も、いくらか薄く感じるはずだ。",
			"note": "晶の核があると、炉の守護者の防御が下がる。"},
	],
	"merchant": [
		{"id": "shortcut", "line": "一度入口を見つけた迷宮なら、始まりの里からまっすぐ向かえるよ。冒険手帳を開いてごらん。商人は近道に目がなくてね。",
			"note": "一度着いた迷宮へは、始まりの里で冒険手帳から直接行ける。"},
		{"id": "way_home", "line": "潜る前に、帰りの足を考えておきな。『帰郷の巻物』なら、どこからでも里へ帰れる。なければ、地下六階の村まで降りるか、来た道を登るかだ。",
			"note": "帰郷の巻物なら、どこからでも始まりの里へ帰れる。地下6階の村からも帰れる。"},
		{"id": "dark_road", "line": "灯が細ると、夜道の魔物が増えるんだ。隊商も来たがらない。商いも、灯があってこそさ。",
			"note": "夜道が危うくなり、隊商も来なくなった。"},
	],
	"villager": [
		{"id": "child", "line": "うちの子が、夜が怖いと言うんです。前は、里の灯が窓いっぱいに明るかったのに。",
			"note": "灯が細り、夜を怖がる子がいる。"},
		{"id": "hope", "line": "灯を取り戻しに、迷宮へ行かれるんですか。どうか、ご無事で。戻ってこられたら、温かいものを用意しますね。",
			"note": "村の人たちは、灯が戻るのを待っている。"},
	],
	"swordsman": [
		{"id": "dodge", "line": "炉の守護者が熱を溜めたら、赤く染まった床から離れることだ。床の数字を読んで、先の先まで足場を決めろ。炉心を開き始めたら、柱の陰へ走れ。撃ち終えた直後が斬り時だ。",
			"note": "守護者の炎は床の数字の順に来る。炉心が開く時は柱の陰へ。撃ち終えた直後が攻め時。"},
	],
	"wandering_mage": [
		{"id": "sleeper", "line": "炉は敵ではないよ。寝ぼけて、毛布を引き寄せているだけさ。守護者を倒したら、炉のそばに立って静めてやるといい。",
			"note": "守護者を倒したあと、炉の隣に立って静める。"},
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

# Residents notice how far the player has come.
static func progress_greeting(role: String, cores: int, required: int) -> String:
	if cores <= 0: return ""
	if cores >= required:
		match role:
			"elder": return "「核が三つ揃うたか……。炉への道が開いておる。始まりの里から向かうがよい。」"
			"guard": return "「炉へ行くんだな。村のことは任せておけ。」"
			"villager": return "「もうすぐ灯が戻るって、みんな話しているんですよ。」"
		return ""
	match role:
		"elder": return "「封印核を手にしたか。灯の細りが、少し緩んだようじゃ。」"
		"villager": return "「気のせいかしら。灯が、ほんの少し明るくなったような……。」"
		"innkeeper": return "「あんた、封印守を倒したんだって？ 今夜はその話で持ちきりだよ。」"
	return ""
