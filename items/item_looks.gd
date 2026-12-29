class_name ItemLooks
extends RefCounted

# What a thing looks like when it lies on the ground (and in the IN SIGHT list).
# Things are small coloured drawings like the objects of the wilds, creatures
# are single-colour glyphs, so the two are never mistaken for each other. Every
# item has a drawing of its own; a new one without any shows as a pouch.
#
# Up to 14x14, centred on 16x16 and drawn at 2x. "." is transparent, letters
# index the wilderness palette plus the few below; the dark edge is added here.

const Defs = preload("res://world/world_object_defs.gd")
const MORE_COLORS = {
	"m": Color(0.95, 0.52, 0.68), "M": Color(0.68, 0.26, 0.46), "p": Color(1.00, 0.80, 0.88),
	"V": Color(0.42, 0.24, 0.64), "O": Color(0.68, 0.32, 0.08),
}
const UNKNOWN = "pouch"

const ART = {
	"pouch": [
		"....tt....", "...wbbw...", "....bb....", "..wwwwww..", ".wwtwwwwt.",
		"wwtwwwwwtt", "wwwwwwwwtt", "wwwwwwwttt", ".wtttttt.."],
	# --- medicine: every bottle has its own form
	"potion": [
		"....tt....", "...tttt...", "....ii....", "....ii....", "...irri...", "..irrrri..",
		".irWrrrri.", ".irrrrrri.", ".irrrrrRi.", "..iRRRRi..", "...iiii..."],
	"high_potion": [
		".....qq.....", "....qqqq....", ".....ii.....", "...iiiiii...", "..irrrrrri..", ".irrrWWrrri.", ".irrrWWrrri.",
		".irWWWWWWri.", ".irWWWWWWri.", ".irrrWWrrRi.", ".iRrrWWrRRi.", "..iRRRRRRi..", "...QQQQQQ..."],
	"ether": [
		"..tt..", "..tt..", ".iiii.", "..ii..", "..ii..", ".iuui.",
		".icui.", ".icui.", ".iuui.", ".iuxi.", ".iuxi.", "..ii.."],
	"high_ether": [
		"....qqqq....", ".....qq.....", ".....ii.....", ".....ii.....", "....iuui....", "....iuui....",
		"...iucuui...", "..iucuuuui..", "..iuuuucui..", ".iuucuuuuxi.", ".iuuuuuxxxi.", "QQQQQQQQQQQQ"],
	"potion_str": [
		"...tttttt...", "....OooO....", "....OooO....", ".OO.OooO.OO.", "O..OooooO..O", "O.OofooooO.O", ".OOofooooOO.",
		"..OofooooO..", "..OoooooOO..", "..OoooooOO..", "...OooOOO...", "....OOOO....", "...OOOOOO..."],
	"potion_root": [
		"....l.......", "...lgl......", "....gtt.....", "....gggg....", "...glgggG...", "...gggggG...", "....gggG....",
		"...ggggGG...", "..glggggGG..", ".gllgggggGG.", ".gglgggggGG.", ".ggggggGGGG.", "..ggggGGGG..", "...GGGGGG..."],
	"potion_double": [
		"..tt......tt..", "..tt......tt..", "..ii......ii..", "..ii......ii..", ".ivvi....iVVi.", "ivWvvi..iVvVVi",
		"ivvvvi..iVVVVi", "ivvvviiiiVVVVi", "ivvvvvvVVVVVVi", ".ivvvvvVVVVVi.", "..iiiiiiiiii.."],
	# --- food: grains of sugar in the shape of stars, three small, two of silver, one of gold
	"gummy": [
		"......W......", "....WWWWn....", ".....WWn.....", ".....W.n.....", ".............", ".............",
		"..W.......W..", "WWWWn...WWWWn", ".WWn.....WWn.", ".W.n.....W.n."],
	"silver_gummy": [
		"...n.........", "..nhh........", "nnhhhss......", ".nhhhs.......", ".nhsss.......", ".hs.ss.......",
		".........n...", "........nhh..", "......nnhhhss", ".......nhhhs.", ".......nhsss.", ".......hs.ss."],
	"golden_gummy": [
		"......f......", ".....fqq.....", ".....fqq.....", "fffffqqqqqqqQ", ".fqqqqqqqqqQ.", "..qqqqqqqqQ..",
		"...qqqqqqQ...", "...qqqqqqQ...", "..fqqqQqqqQ..", "..qqQQ.QQqQ..", ".qQQ.....QQQ."],
	"berry": [
		"......gg....", ".....g.llg..", "....G..gg...", "...GG.......", "..G..G......", ".rrr..G.....",
		"rWrrr.rrr...", "rrrrRrWrrr..", "rrrRRrrrrR..", ".RRR.rrrRR..", "......RRR..."],
	"butchered_meat": [
		"...rrrr.....", "..rrmrrrr...", ".rrmmrrrrr..", ".rrmrrrrrR..", ".rrrrrrrrR..", ".rrrrrrrRR..",
		"..rrrrRRR...", "...RRRReE...", "........eE..", ".........eWW", "........WWWW", ".........WW."],
	"prime_meat": [
		"..WWWWWW....", ".WrrrrrrWW..", "WrrmrrrrrrW.", "WrmmrrWWrrrW", "WrrrrWeeWrrW",
		"WrrrrWeeWrmW", ".WrrrrWWrmrW", "..WWrrrrrrrW", "....WWrrrrW.", "......WWWW.."],
	"warp_grass": [
		"v.....c.....", ".....vc...v.", "..c...cv....", "...cc.cc..c.", "....cc.c.cc.", ".c...ccccc..",
		"..cc..ccc...", "...cccccC...", ".....cCC....", ".....CC.....", "......C.....", "......C....."],
	# --- star lamps: a globe with a broken ring in it, a bridge, a survey beacon, an iron weight, a paper lantern
	"lamp_forget": [
		".....hh.....", "....h..h....", ".....hh.....", "...SssssS...", "..SvvvvvvS..", ".SvvWWWvvvS.", ".SvWvvvWvvS.",
		".SvWvvvvvVS.", ".SvWvvvWvVS.", ".SvvvWWvVVS.", "..SvvvVVVS..", "...SssssS...", "....S..S...."],
	"lamp_bridge": [
		"......hh......", ".....h..h.....", "..hhhhhhhhhh..", ".scccccccccCs.", ".sccWWWWWWcCs.", ".scWWccccWWCs.",
		".scWccccccWCs.", ".sccccccccCCs.", ".ssssssssssss.", "..ss......ss..", "..ss......ss.."],
	"lamp_survey": [
		"......qq......", ".....q..q.....", "......qq......", ".....QffQ.....", ".....QffQ.....", "....QffffQ....", "....QfWWfQ....",
		"...QffWWffQ...", "...QffffffQ...", "..QffffffqqQ..", ".QQQQQQQQQQQQ.", ".Q....QQ....Q.", "Q.....QQ.....Q"],
	"lamp_weight": [
		"....SSSS....", "....S..S....", "...SSSSSS...", "..SzssssSS..", "..SwwaawtS..", ".SzwaffawtS.", ".SzwaffawtS.",
		".SzwwaawttS.", "SzssssssssSS", "SzsssssssSSS", "SSSSSSSSSSSS"],
	"lamp_lure": [
		"....bb....", "...dddd...", "..mmmmmm..", ".mpppppMm.", ".MMMMMMMM.", "mppWWppMmm", "MMMMMMMMMM", "mppWWppMmm",
		".MMMMMMMM.", ".mpppppMm.", "..mmmmmm..", "...dddd...", "....y.....", "....yy...."],
	# --- scrolls: a spread map, a sheet with an eye, a tied roll, a sheet with a house
	"scroll_mapping": [
		"EaaaaaaaaaaE", "EaaaaaaaaaaE", ".eeeeeeeeee.", ".ebbbeeerre.", ".ebebeeerre.", ".ebebbbbbee.",
		".ebeeebeebe.", ".ebbbbbebbe.", ".eeeeebebee.", ".eeeeeebbbe.", "EaaaaaaaaaaE", "EaaaaaaaaaaE"],
	"scroll_observation": [
		"Ea........aE", "EaeeeeeeeeaE", "EaeeeeeeeeaE", "EaeeddddeeaE", "EaedWuuWdeaE", "EadWudduWdaE",
		"EaedWuuWdeaE", "EaeeddddeeaE", "EaeeeeeeeeaE", "EaeeeeeeeeaE", "Ea........aE"],
	"scroll_return": [
		"Ea........aE", "EaeeerreeeaE", "EaeerrrreeaE", "EaerrrrrreaE", "EaeebbbbeeaE", "EaeebyybeeaE",
		"EaeebyybeeaE", "EaeeeeeeeeaE", "EaeeeeeeeeaE", "Ea........aE"],
	"scroll_teleport": [
		".........aaa", "........aeEa", ".......aeeea", "......aeeea.", ".....vveea..", "....avvva...",
		"...aeevv....", "..aeeea.....", ".aeeea......", "aeeea.......", "aEea........", "aaa........."],
	# --- weapons
	"rusty_sword": [
		"...tw...", "..stw...", "..sts...", "..ttw...", "..stt...", "...tw...",
		"..stw...", "..sst...", ".BBBBBB.", "...BB...", "...BB...", "...tt..."],
	"long_sword": [
		"............hn", "...........hnh", "..........hnh.", ".........hnh..", "........hnh...", ".......hnh....", "......hnh.....",
		".q...hnh......", ".qq.hnh.......", "..qqnh........", "...qq.........", "..bbqq........", ".bb..qq.......", "qb............"],
	"fire_sword": [
		"......y.....", "...o..yy....", "...oo.yf.o..", "....oyffoo..", "....rffyo...", "...rofffy...", "....offyor..",
		"....rffyo...", "...oofffor..", "....rffo....", "..QQQQQQQQ..", "..Q..bb..Q..", ".....bb.....", ".....QQ....."],
	"fire_staff": [
		"....y.......", "...yf..r....", "...ffo.o....", "..offfoo....", "..rofffo.r..", ".Qrofffor.Q.", ".QQrrorr.QQ.",
		"..QQQQQQQQ..", "....QttQ....", ".....bt.....", ".....bt.....", ".....bt.....", ".....bt.....", ".....QQ....."],
	"ice_staff": [
		".....n......", "..c..n..c...", "...c.n.c....", "....cnc.....", "nnnnnWnnnnn.", "....cnc.....", "...c.n.c....",
		"..c..n..c...", ".....x......", ".....xu.....", ".....xu.....", ".....xu.....", ".....xu.....", ".....hh....."],
	"thunder_staff": [
		"q........q..", "qq..yy..qq..", ".qq.yf.qq...", "..q.fy.q....", "..qqyyqq....", "....vV......", "...vV.......",
		"....vV......", ".....vV.....", "....vV......", "...vV.......", "....vV......", ".....vV.....", "......QQ...."],
	"ge_claw": [
		"h...h...h..", "hn..hn..hn.", "hn..hn..hn.", "hh..hh..hh.", ".hh.hh.hh..", ".SSSSSSSS..", ".bwwwwwwb..", ".bwwwwwwbb.", ".bwwwwwwbwb", ".bbwwwwbbb.", "..bwwwwb...", "..qqqqqq...", "..bbbbbb..."],
	"wooden_bow": [
		"....tt......", "...W.wt.....", "...W..wt....", "...W...wt...", "...W....wt..", "...W....wt..", "hhhWttttwwth",
		"...W....wt..", "...W....wt..", "...W...wt...", "...W..wt....", "...W.wt.....", "....tt......"],
	"pistol": [
		"SSSSSSSSs...", "hhhhhhhhSs..", "SSSSSSSbbb..", "....Q.bbbb..", "....Q.bbtb..", ".....QQbbb..", ".......bbbb.", ".......bbb.."],
	"magnum": [
		"hh..........", "hSsssssss...", "dSnnnnnnSs..", "dSssssssSSS.", "dSSSSSSSSsSq", "hSqSSSSSbbb.",
		"hh..Q..Qbtb.", "....Q..Qbtbb", ".....QQ.bttb", "........bbbb", "........bbb."],
	# --- armour
	"leather_armor": [
		".tt......tt.", "ttwt....twtt", "twwwttttwwwt", "twwwwwwwwwwt", "tttwwwwwwttt", "..twwbbwwt..",
		"..twwwwwwt..", "..twwbbwwt..", "..BBBBBBBB..", "..twwwwwwt..", "..twwttwwt..", "..tttbbttt.."],
	"plate_armor": [
		"...hS..Sh...", "..hnhSShhh..", "hhhnhhhhhhhh", "hnshnhhhhsns", "hhshnhhhhshs", ".S.hnhhhs.S.", "...hnhhhs...", "...qqqqqq...", "...hnhhhs...", "..hhnhhhhs..", "..hS.hS.hS.."],
	"l_armor": [
		"vv..........", "vVv.........", "vvVvvv......", "vvvvvVv.....", "VvvyvvV.....", "vvvvvvV.....", "VvvvvV......",
		"vvvvvV......", "Vvyvvvvvvv..", "vvvvvvVvvvv.", "VvvvvvvvyvvV", ".VVVVVvvvvvV", ".....VVVVVV."],
	"mage_robe": [
		"....xuux....", "...xuyyux...", "..xuuyyuux..", ".xuuuyyuuux.", "xuuuuyyuuuux", "xux.uyyu.xux", "uu..uyyu..uu",
		"...xuyyux...", "...xuyyux...", "..xuuyyuux..", "..xufyyufx..", ".xuuuyyuuux.", ".xuuuyyuuux.", "xxxxxxxxxxxx"],
	"thief_cloak": [
		"....GGGG....", "...GzzzzG...", "..GzddddzG..", "..GzddddzG..", "..GzddddzG..", "...GzddzG...", "..GGzqqzGG..",
		".GzzzGGzzzG.", ".GzzGzzGzzG.", "GzzzGzzGzzzG", "GzzGzzzzGzzG", "GzzGzzzzGzzG", "GGGGGGGGGGGG"],
	"swimsuit": [
		"..cc....cc..", "..cu....uc..", "..cu....uc..", "..cuuccuuc..", "...cuuuuc...", "...cuuuuc...",
		"...cWWWWc...", "...cuuuuc...", "..cuuuuuuc..", "..cuuuuuuc..", "...ccuucc...", ".....cc....."],
	"round_shield": [
		"....ssss....", "..sswwwwss..", ".sttwwwwtts.", ".swttwwttws.", "swwwhhhhwwws", "swwwhnnhwwws",
		"swwwhnshwwws", "swwwhsshwwws", ".swttwwttws.", ".sttwwwwtts.", "..sswwwwss..", "....ssss...."],
	"cross_shield": [
		"WWWWWqqWWWWW", "WnnnnqqnnnNW", "WnnnnqqnnnNW", "WnnnnqqnnnNW", "qqqqqqqqqqqq", "qqqqqqqqqqqq", "WnnnnqqnnnNW",
		".WnnnqqnnNW.", ".WnnnqqnnNW.", "..WnnqqnNW..", "...WnqqNW...", "....WqqW....", ".....QQ....."],
	# --- rings
	"ring": [
		"...hhhh...", "..hnsshs..", ".hn....ss.", ".hs....hs.", "hn......hs",
		"hs......hs", ".hs....hs.", ".hh....ss.", "..shhhss..", "...ssss..."],
	"life_ring": [
		"..rr..rr..", ".rmmrrrrr.", ".rmrrrrrR.", "..rrrrrR..", "...qrrq...", "..qq.RQQ..",
		".qq....QQ.", ".qq....QQ.", ".qq....QQ.", "..qq..QQ..", "...qqQQ..."],
	"hunter_ring": [
		".....ll.....", "....lggl....", "...lggggl...", "....lggl....", "...ttggtt...", "..tt.GG.tt..",
		".tt......bb.", ".tt......bb.", ".tt......bb.", "..tt....bb..", "...ttttbb..."],
	# --- parts of monsters
	"slime_leg": [
		"...cc.......", "..cnnc......", "..cCCc...c..", "...cc...cCc.", ".........c..",
		"....cccc....", "..ccncccCC..", ".ccncccccCC.", "ccccccccCCCC", "CCCCCCCCCCCC"],
	"minotaur_horn": [
		"n...........", "nn..........", "eee.........", "eeE.........", ".eeE........", ".eeeE.......", "..eeeEE.....",
		"..aeeeeEE...", "...aeeeeeEE.", "....aaeeeee.", "......aabbb.", "........bBb.", ".........bb."],
	"goblin_arm": [
		"..l.l.l.....", "..g.g.g.l...", "..g.g.g.g...", "..gggggg....", "..ggggGG....", "...gggG.....", "...gggG.....",
		"....gggG....", "....gggG....", ".....gggG...", ".....gggG...", ".....eEEe...", "......re...."],
	"spider_leg": [
		"....tt......", "...tbbt.....", "..tb..bt....", "..tb...bt...", ".tb.....bt..", ".tb......bt.",
		".tb......tb.", "tb........tb", "tb........bb", "b..........b", "b...........", "B..........."],
	"spark_core": [
		".......yy...", "......yfy...", ".....yfy....", "..u.yfy..u..", "...yffyyyy..", "..yffffffy..",
		"..yyyyffy...", ".u...yfy..u.", "....yfy.....", "....yfy.....", "...yfy......", "...yy......."],
	"mantis_sickle": [
		"....llll....", "..llnnnnll..", ".lnnh..hnnl.", ".nh......nl.", ".h.......gl.", "........ggl.",
		".......ggG..", "......ggG...", ".....ggG....", "....ggG.....", "...ggG......", "...gG......."],
	"bat_ear": [
		".....V......", "....VvV.....", "....VmvV....", "...VvmmV....", "...VmppvV...", "..VvmpmvV...",
		"..VmpmmmvV..", "..VmpmMmvV..", "..VvmMMmvV..", "...VvmMvVV..", "....VvvVV...", ".....VV....."],
	"ember_sac": [
		".....OO.....", ".....oO.....", "....oOOo....", "...OoffoO...", "..OoffffoO..", "..OofWWfoO..",
		"..OofWWfoRO.", "..OooffooRO.", "...OooooRO..", "....ORRRO...", ".....OOO...."],
	"kuragen_tentacle": [
		"..uu........", ".uccu.......", ".ucuu.......", "..uccu......", "...ucnu.....", "....uccu....",
		"....uncu....", "...uccu..uu.", "...ucnu.ucu.", "....uccuccu.", ".....uuuuu..", "......xxx..."],
	"zakomushi_shell": [
		"...GG.GG...", "..GlgGlgG..", ".GllgGllgG.", ".GlggGlggG.", "GlgggGlgggG",
		"GlgggGlgggG", "GgggG.GgggG", "GgggG.GgggG", ".GgG...GgG.", ".GG.....GG."],
}
# A left and a right one of the same thing.
const MIRRORED = {"mirrored_ge_claw": "ge_claw"}

static var _cache := {}

# Enhanced equipment keeps the look of what it was made from.
static func key_of(item: BaseItem) -> String:
	var id = item.id.split("_generated_")[0] if item else ""
	return id if ART.has(id) or MIRRORED.has(id) else UNKNOWN

static func texture_of(item: BaseItem) -> Texture2D:
	var key = key_of(item)
	if not _cache.has(key): _cache[key] = ImageTexture.create_from_image(_draw(key))
	return _cache[key]

static func _draw(key: String) -> Image:
	var rows: Array = ART[MIRRORED.get(key, key)]
	var origin = Vector2i((16 - str(rows[0]).length()) / 2, (16 - rows.size()) / 2)
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in str(rows[y]).length():
			var ch = rows[y][x]
			if ch != ".": img.set_pixelv(origin + Vector2i(x, y), MORE_COLORS.get(ch, Defs.PALETTE.get(ch, Color.MAGENTA)))
	var edge = []
	for y in 16:
		for x in 16:
			if img.get_pixel(x, y).a > 0.0: continue
			for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				var p = Vector2i(x, y) + step
				if Rect2i(0, 0, 16, 16).has_point(p) and img.get_pixelv(p).a > 0.0:
					edge.append(Vector2i(x, y))
					break
	for p in edge: img.set_pixelv(p, Defs.PALETTE.k)
	if MIRRORED.has(key): img.flip_x()
	img.resize(32, 32, Image.INTERPOLATE_NEAREST)
	return img
