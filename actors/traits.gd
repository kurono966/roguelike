extends RefCounted

# 特性: what always holds for a hero and is never "used": to swim, to see far.
# Some are born with the trade, some lent by gear for as long as it is worn (a
# key of the same name in the item's effects). They are no skills: they take no
# key, stand in no list of skills and cost no MP.

const KINDS = {
	"can_swim": {"name": "泳ぎ", "detail": "水の上を移動できる", "tint": "8fa3b8"},
	"clairvoyance": {"name": "千里眼", "detail": "草むらに隠れた相手が、遠くからでも見える", "tint": "8cab8c"},
	"knockback": {"name": "吹き飛ばし", "detail": "攻撃した敵を弾き飛ばす", "tint": "c2a37a"},
	"adaptive": {"name": "適応力", "detail": "敵が視界内にいる時、前と異なる行動でMP+1", "tint": "8fa3b8"},
	"battle_instinct": {"name": "闘争本能", "detail": "隣接敵1体につき攻撃+40%、最大+120%", "tint": "c2a37a"},
	"grass_eye": {"name": "草眼", "detail": "草むらに隠れた相手が、3マス先まで見える", "tint": "8cab8c"},
	"fire_half": {"name": "炎耐性", "detail": "炎ダメージ半減", "tint": "c2a37a"},
}
const OF_CLASS = {0: ["adaptive"], 1: ["battle_instinct"], 2: ["grass_eye"], 3: ["fire_half"]}
const WERE_SKILLS = ["clairvoyance"] # and still are, in older saves

# Those that gear can lend, as they hold now; swimming may also be one's own.
static func lent(player) -> Array:
	var ids = []
	if player.can_swim: ids.append("can_swim")
	if player.has_clairvoyance: ids.append("clairvoyance")
	if player.has_knockback: ids.append("knockback")
	return ids

static func of_class(player_class: int) -> Array: return OF_CLASS.get(player_class, [])

static func line(id: String) -> String:
	return "[color=#%s]%s（%s）[/color]" % [KINDS[id].tint, KINDS[id].name, KINDS[id].detail]
