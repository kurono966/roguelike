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
