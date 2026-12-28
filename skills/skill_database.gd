class_name SkillDatabase
extends RefCounted

const SKILL_TYPE_SELF = "self"
const SKILL_TYPE_TARGET_ENEMY = "target_enemy" # Requires selecting a target
const SKILL_TYPE_DIRECTION = "direction" # Requires selecting a direction
const SKILL_TYPE_POINT = "point" # Requires selecting a grid tile

static func get_all_skills() -> Array[Dictionary]:
	return [
		{
			"id": "explosion",
			"name": "爆裂魔法",
			"mp_cost": 8,
			"type": SKILL_TYPE_POINT,
			"range": 5,
			"radius": 1, # 1 means center + 1 tile radius (3x3)
			"damage": 10,
			"is_magic": true,
			"elements": ["magic"],
			"description": "指定した地点で大爆発を起こす。\n[color=cyan]魔法[/color]: 威力は知力によって増加する。"
		},
		{
			"id": "meteor",
			"name": "星落とし",
			"mp_cost": 15,
			"type": SKILL_TYPE_POINT,
			"range": 6,
			"radius": 2, # 2 means 5x5 radius
			"damage": 25,
			"is_magic": true,
			"elements": ["fire", "blunt", "magic"],
			"description": "星を落とし、広範囲に絶大な炎と物理ダメージを与える。\n[color=cyan]魔法[/color]: 威力は知力によって増加する。"
		},
		{
			"id": "fireball",
			"name": "火炎球",
			"mp_cost": 3,
			"type": SKILL_TYPE_DIRECTION,
			"cooldown": 0,
			"damage": 5,
			"range": 6,
			"is_magic": true,
			"elements": ["fire", "magic"],
			"description": "前方へ火の玉を放つ。当たった敵は炎上する。\n落ちた所に草・木・花・油などがあれば火がつき、隣り合う燃えるものへターンごとに燃え広がる。\n[color=cyan]魔法[/color]: 威力は知力によって増加する。",
			"effect": "burn"
		},
		{
			"id": "iceball",
			"name": "氷雪球",
			"mp_cost": 3,
			"type": SKILL_TYPE_DIRECTION,
			"cooldown": 0,
			"damage": 5,
			"range": 6,
			"is_magic": true,
			"elements": ["ice", "magic"],
			"description": "前方へ氷の玉を放つ。当たった敵は約3割の確率で凍りつき、2ターン動けない。\n凍った敵は、氷以外の攻撃を当てると砕けて1.5倍のダメージ。\n[color=cyan]魔法[/color]: 威力は知力によって増加する。",
			"effect": "freeze"
		},
		{
			"id": "heal",
			"name": "癒やしの光",
			"mp_cost": 4,
			"type": SKILL_TYPE_SELF,
			"cooldown": 10,
			"heal_amount": 8,
			"is_magic": true,
			"elements": ["magic"],
			"description": "聖なる光でHPを回復する。深手は治せない。\n[color=cyan]魔法[/color]: 回復量は知力によって増加する。"
		},
		{
			"id": "teleport",
			"name": "瞬間移動",
			"mp_cost": 5,
			"type": SKILL_TYPE_SELF,
			"cooldown": 20,
			"is_magic": true,
			"elements": ["magic"],
			"description": "ランダムな場所へ瞬時に移動する。"
		},
		{
			"id": "lightning",
			"name": "紫電",
			"mp_cost": 6,
			"type": SKILL_TYPE_DIRECTION, # Use direction-based targeting (same pipeline as fireball)
			"range": 5,
			"damage": 8,
			"is_magic": true,
			"elements": ["electric", "magic"],
			"description": "前方へ雷を放つ。隣り合う者へ次々に伝わり（自分にも）、伝わった相手は約3割の確率で麻痺する。\n[color=cyan]魔法[/color]: 威力は知力によって増加する。"
		},
		{
			"id": "charge",
			"name": "猛牛突進",
			"mp_cost": 4,
			"type": SKILL_TYPE_DIRECTION,
			"range": 4,
			"damage": 1.2,
			"knockback": true,
			"elements": ["blunt"],
			"description": "[牛頭鬼] 前方へ猛突進し、敵を吹き飛ばす。"
		},
		{
			"id": "acid_puddle",
			"name": "酸の水溜まり",
			"mp_cost": 3,
			"type": SKILL_TYPE_SELF,
			"description": "[粘液] 周囲に腐食性の酸を撒き散らす。"
		},
		{
			"id": "mug",
			"name": "強奪",
			"mp_cost": 2,
			"type": SKILL_TYPE_TARGET_ENEMY, # Need implementation for explicit targeting if not adjacent
			"range": 1,
			"damage": 1.0,
			"steal_gold": true,
			"elements": ["normal"],
			"description": "[小鬼] 攻撃と同時に金を盗む。"
		},
		{
			"id": "web_shot",
			"name": "蜘蛛の糸",
			"mp_cost": 4,
			"type": SKILL_TYPE_DIRECTION,
			"range": 5,
			"damage": 0.8,
			"effect": "paralyze",
			"elements": ["normal"],
			"description": "[土蜘蛛] 粘着く糸を放ち、当たった敵を約3割の確率で麻痺させる。"
		},
		{
			"id": "blank_shot",
			"name": "空砲",
			"mp_cost": 2,
			"type": SKILL_TYPE_DIRECTION,
			"range": 4,
			"damage": 1.0,
			"is_magic": false,
			"elements": ["normal"],
			"description": "無属性の遠距離攻撃。\nMP消費が少なく、安定したダメージを与える。"
		},
		{
			"id": "arrow_shot",
			"name": "射撃",
			"mp_cost": 0, # Enemy skill, cost irrelevant? or use cost
			"type": SKILL_TYPE_DIRECTION,
			"range": 5,
			"damage": 3,
			"elements": ["pierce"],
			"description": "矢を放つ。"
		},
		{
			"id": "scramble",
			"name": "いたずら",
			"mp_cost": 0,
			"type": SKILL_TYPE_DIRECTION,
			"range": 5,
			"damage": 0,
			"effect": "scramble",
			"description": "インベントリをかき回す。"
		},
		{
			"id": "clairvoyance",
			"name": "千里眼",
			"mp_cost": 0,
			"type": "passive",
			"description": "草むらに潜む敵を遠くからでも発見できる。"
		},
		{
			"id": "blood_beam",
			"name": "血閃",
			"mp_cost": 0,
			"hp_cost": 5,
			"type": SKILL_TYPE_DIRECTION,
			"range": 7,
			"damage": 1.4,
			"is_magic": false,
			"int_scaling": 1.5,
			"blind_chance": 0.4,
			"transfer_status": true,
			"elements": ["normal"],
			"turned": true, # a ray, not a missile: crystal floor sends it back
			"description": "自分のHPを[color=red]5[/color]消費して血の光線を放つ。\n知力(INT)の[color=magenta]1.5倍[/color]の威力を加算する。\n[color=crimson]盲目[/color]: 40%の確率で敵の視界を奪う。\n[color=orchid]転移[/color]: 自身の状態異常を敵にも付与する。"
		},
		{
			"id": "freeze",
			"name": "氷結",
			"mp_cost": 5,
			"type": SKILL_TYPE_POINT,
			"range": 4,
			"radius": 1,
			"damage": 6,
			"is_magic": true,
			"effect": "freeze",
			"elements": ["ice", "magic"],
			"description": "指定した範囲の水を凍らせ、中の敵も約3割の確率で凍りつかせる。\n[color=cyan]魔法[/color]: 氷床は歩行可能になる。凍った敵は2ターン動けない。"
		},
		{
			"id": "collapse",
			"name": "崩壊",
			"mp_cost": 20,
			"type": SKILL_TYPE_DIRECTION,
			"range": 5,
			"is_magic": false,
			"description": "対象までの5マスに存在する床以外のすべてを消滅させる。\n[color=red]代償[/color]: 5ターン後に[color=yellow]睡眠[/color](10ターン)状態になる。\n(睡眠中ダメージを受けると90%の確率で目覚める)"
		},
		{
			"id": "wall",
			"name": "土壁",
			"mp_cost": 5,
			"type": SKILL_TYPE_POINT,
			"range": 4,
			"damage": 6,
			"is_magic": true,
			"elements": ["magic"],
			"description": "指定したマスに壁を生成する。\nそのマスにいる生物はダメージを受けて周囲の空きマスに逃れるが、逃げ場がない場合は消滅する。"
		},
		{
			"id": "helm_splitter",
			"name": "兜割り",
			"mp_cost": 3,
			"type": SKILL_TYPE_TARGET_ENEMY,
			"range": 1,
			"damage": 1.5,
			"is_magic": false,
			"str_scaling": 1.2,
			"elements": ["blunt"],
			"description": "隣接する敵に強力な一撃を叩き込み、相手の防御力を60%貫通する物理攻撃。\n[color=pink]力依存[/color]: 力(STR)の1.2倍の威力を加算する。"
		},
		{
			"id": "super_seoi_nage",
			"name": "超背負投",
			"mp_cost": 4,
			"cooldown": 4,
			"type": SKILL_TYPE_TARGET_ENEMY,
			"range": 1,
			"throw_distance": 5,
			"landing_damage": 6,
			"collision_damage": 12,
			"str_scaling": 0.6,
			"is_magic": false,
			"elements": ["blunt"],
			"description": "隣接する対象を使用者の反対方向へ最大5マス投げ飛ばす。落下時にダメージを与え、壁や生物へ激突すると追加ダメージ。巻き込まれた生物もダメージを受ける。"
		},
		{
			"id": "gale_thrust",
			"name": "烈風突き",
			"mp_cost": 4,
			"type": SKILL_TYPE_DIRECTION,
			"range": 3,
			"damage": 1.2,
			"is_magic": false,
			"dex_scaling": 1.0,
			"elements": ["pierce"],
			"description": "前方の敵全員を貫通してダメージを与え、1マス押し戻す(ノックバック)物理攻撃。\n[color=pink]技量依存[/color]: 技(DEX)の1.0倍の威力を加算する。"
		},
		{
			"id": "cyclone_slash",
			"name": "回転斬り",
			"mp_cost": 5,
			"type": SKILL_TYPE_SELF,
			"damage": 1.1,
			"is_magic": false,
			"str_scaling": 0.8,
			"dex_scaling": 0.4,
			"elements": ["slash"],
			"description": "自身の周囲8マスの敵全員を薙ぎ払う範囲物理攻撃。\n[color=pink]力・技量依存[/color]: STRの0.8倍、DEXの0.4倍の威力を加算する。"
		},
		{
			"id": "grass_snipe",
			"name": "草陰撃ち",
			"mp_cost": 4,
			"cooldown": 4, # three turns of waiting: the turn of the shot itself is counted too
			"type": SKILL_TYPE_DIRECTION,
			"range": 6,
			"damage": 1.3,
			"is_magic": false,
			"dex_scaling": 1.5,
			"elements": ["pierce"],
			"description": "草むらから敵を射抜く遠距離物理攻撃。\n[color=pink]技量依存[/color]: 技(DEX)の1.5倍の威力を加算する。\n[color=green]隠密[/color]: 自分が草むらにいる時に使用するとダメージが[color=yellow]2倍[/color]になる。\n[color=red]制約[/color]: 隣接する敵(1マス先)には当たらない。撃ったあと3ターンは使えない。"
		},
		{
			"id": "water_gun",
			"name": "水鉄砲",
			"mp_cost": 4,
			"type": SKILL_TYPE_DIRECTION,
			"range": 6,
			"damage": 1.3,
			"is_magic": false,
			"dex_scaling": 1.0,
			"elements": ["water"],
			"requires_water": true,
			"description": "水を高圧で噴射する遠距離水属性攻撃。\n[color=pink]技量依存[/color]: 技(DEX)の1.0倍の威力を加算する。\n[color=red]制約[/color]: [color=cyan]水中でのみ[/color]使用できる。"
		},
		{
			"id": "water_escape",
			"name": "水遁",
			"mp_cost": 5,
			"type": SKILL_TYPE_POINT,
			"range": 5,
			"radius": 0,
			"damage": 8,
			"is_magic": true,
			"elements": ["water", "magic"],
			"description": "指定した座標に水を噴出し、水属性ダメージを与える。\nその場所に水たまりを生成する。\n[color=cyan]魔法[/color]: 威力は知力によって増加する。"
		},
		# "delay": it goes off after so many more turns (see world/delayed_arts.gd)
		{
			"id": "rune_mark",
			"name": "刻印",
			"mp_cost": 6,
			"type": SKILL_TYPE_POINT,
			"delay": 2,
			"range": 6,
			"radius": 1,
			"damage": 10,
			"int_scaling": 0.5,
			"is_magic": true,
			"elements": ["fire", "magic"],
			"description": "指定した場所に印を刻み、2ターン後に3×3マスを爆発させる。\n敵が動いた後に発動する。草や木、油に火がつき、自分も巻き込まれる。\n[color=cyan]魔法[/color]: 威力は知力によって大きく増加する。"
		},
		{
			"id": "pull_vortex",
			"name": "引き渦",
			"mp_cost": 4,
			"type": SKILL_TYPE_POINT,
			"delay": 1,
			"range": 6,
			"radius": 2,
			"is_magic": true,
			"elements": ["magic"],
			"description": "次の行動の後、指定した場所へ周囲2マスの敵を引き寄せる。\nダメージはない。穴や溶岩、水の上にも仕掛けられる。\n重すぎる敵は動かない。技と知力が高いほど重い敵を動かせる。"
		},
		{
			"id": "recall",
			"name": "時戻し",
			"mp_cost": 5,
			"type": SKILL_TYPE_SELF,
			"delay": 3,
			"cooldown": 8,
			"is_magic": true,
			"elements": ["magic"],
			"description": "3ターン後、使った場所へ自動で戻る。\n戻るのは位置だけで、HPは戻らない。眠りや麻痺の間も発動する。\n根付いていると戻れない。別の階や土地へ移ると消える。"
		},
		{
			"id": "place_swap",
			"name": "位置替え",
			"mp_cost": 4,
			"type": SKILL_TYPE_POINT,
			"range": 6,
			"cooldown": 4,
			"is_magic": true,
			"elements": ["magic"],
			"description": "見えている敵か仲間と、自分の場所を入れ替える。\n入れ替わった先の足元（刻印・油・水・罠など）は、そのまま相手に効く。\n番人のような大物や根を張った敵、自分が立てない所にいる相手には効かない。"
		},
		# Two uses to one skill; see world/terrain_scoop.gd (stage) for the second.
		{
			"id": "terrain_scoop",
			"name": "地形すくい",
			"short": "すくう",
			"mp_cost": 3,
			"type": SKILL_TYPE_POINT,
			"range": 1,
			"throw_range": 4,
			"is_magic": true,
			"elements": ["magic"],
			"description": "隣か足元のものを1つ持ち上げ、もう一度使うと4マス先まで投げる（MP不要）。\n水や溶岩から壁・床・品物・生き物まで、ほぼ何でも持てる。\n生き物は3ターンのうちに投げないと暴れ、攻撃力ぶんのダメージを与えて隣に飛び出す。\n[color=cyan]魔法[/color]: 威力は知力によって増加する。"
		}
	]

# The first line of what a skill does, without colour tags.
static func summary(skill_id: String) -> String:
	return first_line(str(get_skill_by_id(skill_id).get("description", "")))

static func first_line(description: String) -> String:
	var tags := RegEx.new()
	tags.compile("\\[[^\\]]*\\]")
	return tags.sub(description, "", true).strip_edges().split("\n")[0].strip_edges()

static func get_skill_by_id(skill_id: String) -> Dictionary:
	for skill in get_all_skills():
		if skill["id"] == skill_id:
			return skill
	return {}
