extends RefCounted

# A save keeps some names the way they were shown when it was written: of foes
# and their remains, of places, in the text of a thing. Read from an older one,
# they are put in today's words. Only what was shown ever goes through here,
# never an id or a key.

const NOW := {
	"深層の炉": "天底", "試しの塔": "星図にない塔", "始まりの里": "見上げの里",
	"天底 地下1階": "天底",
	"炉の守護者": "名なし星", "封印守": "星守", "封印の若芽": "星守の若芽", "熱を帯びた": "星を呑んだ",
}

static func renewed(text: String) -> String:
	for old in NOW: text = text.replace(old, NOW[old])
	return text

# What is only ever changed as a whole: the words are too common to look for
# inside others (a traveller frozen in the ice, a name someone chose).
const THINGS := {
	"グミ": "金平糖", "銀のグミ": "銀の金平糖", "黄金のグミ": "黄金の金平糖",
	"千里眼の巻物": "先人の測量図", "路傍の祠": "星見の祠",
}
const TRADES := {"冒険者": "見習い測量士", "戦士": "元兵士", "盗賊": "元盗人", "魔術師": "星読み", "泳ぎ手": "素潜り"}
const TOLD := { # sentences out of what is told of a thing
	"ウォリアーの初期装備": "元兵士の初期装備", "メイジの初期装備": "星読みの初期装備", "ローグの初期装備": "元盗人の初期装備",
	"甘いお菓子。": "星を知らない子どもは、これが何の形か知らない。", "上質な素材で作られたグミ。": "上質な素材で作られた金平糖。", "光り輝く伝説のグミ。": "光り輝く伝説の金平糖。",
	"付与スキル: 千里眼": "特性: 千里眼（草むらに隠れた相手が、遠くからでも見える）", "草むらに潜む敵が、": "草むらに隠れた相手が、",
	"フロアの構造を見通す巻物。": "前にここを測った誰かの、丁寧な線が残っている。",
}

static func of_thing(thing: String) -> String: return THINGS.get(thing, renewed(thing))

static func of_trade(role: String) -> String: return TRADES.get(role, role)

# The text a thing carries with it.
static func about_thing(text: String) -> String:
	for old in TOLD: text = text.replace(old, TOLD[old])
	return renewed(text)
