extends RefCounted

# Lying down to sleep. The turns go by one after the other, quickly, and the
# world goes on with them as at any other time: residents and foes go about their
# business. Foes are not seen with one's eyes shut. One that comes near may be
# heard in time, or not: then its first blow lands for certain, and wakes. How
# much of the tiredness goes depends on what one lies on; a bed takes all of it,
# but one sleeps the more soundly there.
#
# A bed belongs to whoever lives in the house. The innkeeper wants to be paid for
# theirs, and the others lend one only to somebody who has done them a favour.
# While neither they nor a guard can see it, one may lie down all the same; but
# whoever of them then finds the sleeper comes up and turns them out of it.

const Drowsiness = preload("res://actors/drowsiness.gd")
const Defs = preload("res://world/world_object_defs.gd")
const Household = preload("res://world/household.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const C = MapDefinitions.CellType

# rate: what a turn there takes off; until: no further than this; hears: how
# easily one is woken there.
const PLACES = {
	"ground": {"rate": 1, "until": 25, "hears": 1.5, "down": "その場に横になった。"},
	"campfire": {"rate": 1, "until": 10, "hears": 1.5, "down": "焚き火のそばで横になった。"},
	"hay": {"rate": 1, "until": 10, "hears": 1.0, "down": "干し草にもぐり込んだ。"},
	"bed": {"rate": 2, "until": 0, "hears": 0.6, "down": "寝床に入った。"},
	"inn": {"rate": 2, "until": 0, "hears": 0.6, "down": "宿の寝床に入った。"},
}
# The chance each turn to hear a foe, by how many steps away it is.
const HEARS = [0.25, 0.25, 0.12, 0.08, 0.04, 0.04]
const WORTH_IT = 15      # so much has to go, or one is not sleepy enough
const EATS = 5           # turns asleep that count for one to the stomach
const LENDS_AT = 20      # of regard: one favour done
const SNEAK = "こっそり眠る（見つかれば叩き起こされる）"
const SNORES = 0.004     # chance each turn to wake the owner, asleep close by
const PAUSE = 0.03
const INN_LASTS = 6.0    # seconds, about, for a whole night

var campaign
var main
var _woken_by := ""
var _dream: Node2D
var _host = null     # whose bed it is, if they know nothing of it
var _found_by = null # who has seen that

func _init(owner_campaign):
	campaign = owner_campaign
	main = campaign.main

func is_asleep() -> bool: return is_instance_valid(main.player) and main.player.asleep != ""

# ------------------------------------------------------------------ where to sleep

# Shift+Q: right here, on whatever is here.
func lie_down() -> bool:
	if main._is_on_world_map: return _no("地図を広げている間は眠れない。")
	var under = main.world_objects.object_at(_cell()) if main.world_objects else null
	if under and Defs.DEFS[under.get_kind()].has("sleep") and not main.world_objects.is_burning(under): return await lie_down_on(under)
	return await _sleep("campfire" if _campfire_near() else "ground")

func _campfire_near() -> bool:
	for thing in main.world_objects.objects:
		if thing.get_kind() == "campfire" and not main.world_objects.is_spent(thing) and MapDefinitions.steps(thing.get_grid(), _cell()) <= 1: return true
	return false

# On a bed or a heap of hay, if whoever it belongs to does not mind.
func lie_down_on(thing) -> bool:
	var place: String = Defs.DEFS[thing.get_kind()].sleep
	var bed: Vector2i = thing.get_grid()
	var other = TerrainTactics.creature_at(main, bed, main.player)
	if other != null: return _no("%sが使っている。" % other.enemy_name if "enemy_name" in other else "だれかが使っている。")
	var owner = owner_of(bed)
	var host = null
	if _is_inn(owner):
		var rented = await _rent(owner, bed)
		if rented != null: return rented
		host = owner
	var why = refusal(place)
	if why != "": return _no(why)
	if owner != null and host == null and NpcCrime.trust(main, owner) < LENDS_AT:
		host = owner
		var eyes = watchers(bed)
		if not eyes.is_empty():
			return _no("%sの%sだ。%sが見ているので使えない。（頼みごとをかなえて親しくなれば貸してもらえる）" % [owner.enemy_name, thing.get_display_name(), "本人" if owner in eyes else NpcCrime._names(eyes)])
	if _cell() != bed: # one step, like any other
		main._is_processing_action = true
		var epoch = main._floor_epoch
		await main._try_move_character(main.player, Vector2(bed - _cell()))
		main._is_processing_action = false
		if epoch != main._floor_epoch or _cell() != bed or main.player.hp <= 0: return true
		if owner != null and host == null: _log("「遠慮しないで、使っておくれ。」（%s）" % owner.enemy_name)
	return await _sleep(place, host)

func _is_inn(owner) -> bool: return owner != null and not campaign.open_sky.inn_offers(owner).is_empty()

# Who minds a stranger in that bed: the house, and the guards.
func _minds(npc, bed: Vector2i) -> bool: return npc.is_npc and npc.hp > 0 and not npc.is_in_group("allies") and NpcCrime.is_houses_or_guard(npc, bed)

# Those of them who can see the player just now.
func watchers(bed: Vector2i) -> Array: return NpcCrime._who_sees(main).filter(func(npc): return _minds(npc, bed))

# In a few words, for the lists: whose bed that is, and whether one can use it.
func whose(thing) -> String:
	if not Defs.DEFS[thing.get_kind()].has("sleep"): return ""
	var bed: Vector2i = thing.get_grid()
	var owner = owner_of(bed)
	if owner == null: return ""
	if _is_inn(owner): return "宿の寝床・支払いずみ" if campaign.open_sky.has_bed() else "宿の寝床・代金がいる"
	if NpcCrime.trust(main, owner) >= LENDS_AT: return "%sが貸してくれる" % owner.enemy_name
	var eyes = watchers(bed)
	return "%sのもの・%s" % [owner.enemy_name, "だれも見ていない" if eyes.is_empty() else "見られている"]

func owner_of(bed: Vector2i):
	for npc in main.get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion() and npc.is_npc and npc.hp > 0 and not npc.is_in_group("allies") and npc.home_rect.has_point(bed): return npc
	return null

# The inn's own offers, asked for at the bedside. What is paid for is not asked again.
# null: they would rather lie down without a word to the innkeeper.
func _rent(keeper, bed: Vector2i):
	var sky = campaign.open_sky
	var offers: Array = sky.inn_offers(keeper)
	var picked = 0
	if not sky.has_bed():
		var epoch = main._floor_epoch
		if watchers(bed).is_empty(): offers.append(SNEAK)
		main._is_processing_action = true
		picked = await main.ask_which("宿の寝床だ。使うなら代金がいる。（所持金 %dG）" % main.player.gold, offers)
		main._is_processing_action = false
		if epoch != main._floor_epoch or picked < 0: return false
		if offers[picked] == SNEAK: return null
	return sky.takes_bed(offers[picked]) and await stay(keeper, bed)

# The night, or the afternoon, that was paid for at the inn. It is slept through
# turn by turn like any other sleep.
func stay(keeper, bed := Vector2i(-1, -1)) -> bool:
	for state in ["poison", "burn"]: if main.player.has_status_effect(state): main.player.remove_status_effect(state)
	if bed.x < 0: bed = _free_bed(keeper.home_rect)
	if bed.x >= 0 and bed != _cell():
		main.player.position = Vector2(bed) * MapDefinitions.TILE_SIZE
		main.GridVisualMotion.reset(main.player)
		main._last_player_grid_pos = bed
		main.player.update_terrain_info(false, false, false)
		main.camera.position = main.player.position
		main._calculate_fov()
		main._draw_map()
	return await _sleep("inn")

func _free_bed(home: Rect2i) -> Vector2i:
	var best = Vector2i(-1, -1)
	for thing in main.world_objects.objects:
		var bed: Vector2i = thing.get_grid()
		if not home.has_point(bed) or Defs.DEFS[thing.get_kind()].get("sleep", "") != "bed" or TerrainTactics.creature_at(main, bed, main.player) != null: continue
		if best.x < 0 or MapDefinitions.steps(bed, _cell()) < MapDefinitions.steps(best, _cell()): best = bed
	return best

# Why one cannot sleep now; "" if one can.
func refusal(place: String) -> String:
	var player = main.player
	var here = _cell()
	if not main._get_enemies_of_concern().is_empty(): return "敵が近くにいるので眠れない。"
	if main._standing_on_crumbling_floor(): return "足元が崩れかけていて眠れない！"
	var lava = main.InLava.refusal(main, "眠れない")
	if lava != "": return lava
	if player.is_on_water: return "水の中では眠れない。"
	if _in_harm(here): return "こんな所で眠ったら、二度と起きられない。"
	if player.has_status_effect("burn") or player.has_status_effect("poison"): return "苦しくて眠れない。"
	if player.hunger <= 0: return "空腹で眠れない。何か食べよう。"
	var from = int(PLACES[place].until) + WORTH_IT
	if player.drowsiness < from: return "まだ眠くない。（眠気 %d。ここでは %d から眠れる）" % [player.drowsiness, from]
	return ""

func _in_harm(cell: Vector2i) -> bool:
	return main._burning_grass.has(cell) or main._poison_gas_tiles.has(cell) or main._steam_tiles.has(cell) or main._hazards.has(cell)

# ----------------------------------------------------------------------- the sleep

func _sleep(place: String, host = null) -> bool:
	if main._is_processing_action or main._current_game_state != main.TurnPhase.PLAYER_TURN or is_asleep(): return false
	var why = refusal(place) if place != "inn" else ""
	if why != "": return _no(why)
	var player = main.player
	var spec: Dictionary = PLACES[place]
	var sky = campaign.open_sky
	var at_once = maxi(1, ceili((sky.paid.until - campaign.elapsed_turns) * PAUSE / INN_LASTS)) if place == "inn" else 1 # turns to a pause
	var epoch = main._floor_epoch
	var spot = player.position
	main._cancel_active_auto_movement()
	main._is_processing_action = true
	main._is_butchering = true # whatever breaks off long work breaks off this as well
	player.asleep = place
	player.slept = 0
	_woken_by = ""
	_host = host
	_found_by = null
	_show_dream(true)
	main.visibility_manager.update_entity_visibility()
	if host != null and sky.is_abed(host): sky.stirs(host)
	_log("%s（眠気 %d%s。どのキーでも目を覚ます）" % [spec.down if host == null else "%sの寝床に、こっそりもぐり込んだ。見つかれば叩き起こされる。" % host.enemy_name, player.drowsiness, "" if spec.until == 0 else " → %dまで" % spec.until])
	while true:
		main._current_game_state = main.TurnPhase.ENEMY_TURN
		await main._end_player_turn(epoch, "sleep")
		if epoch != main._floor_epoch or not is_instance_valid(player): break
		if player.hp <= 0 or player.position != spot: break
		Drowsiness.ease_off(player, spec.rate)
		player.drowsiness = maxi(player.drowsiness, spec.until)
		if _woken_by == "": _listen(spec.hears)
		if _woken_by == "": _snore()
		if _woken_by != "" or not main._is_butchering: break
		if place == "inn":
			if not sky.has_bed():
				_woken_by = sky.slept_well()
				break
		elif player.drowsiness <= spec.until:
			_woken_by = "ぐっすり眠った。すっかり目が覚めた。" if spec.until == 0 else "ひと眠りして、頭が軽くなった。（眠気 %d）" % player.drowsiness
			break
		if player.slept % at_once != 0: continue
		await main.get_tree().create_timer(PAUSE).timeout
		if epoch != main._floor_epoch or not is_instance_valid(player): break
		if not main._is_butchering: break
	_open_eyes()
	var finder = _found_by
	_host = null
	_found_by = null
	if epoch != main._floor_epoch: return true # the new floor has set everything right by itself
	main._is_butchering = false
	main._is_processing_action = false
	if is_instance_valid(player) and player.hp > 0:
		main._current_game_state = main.TurnPhase.PLAYER_TURN
		_log(_woken_by if _woken_by != "" else "目を覚ました。（眠気 %d）" % player.drowsiness)
		if place == "inn" and sky.has_bed(): _log("宿代は払ってある。もう一度寝床に入れば、続きを眠れる。")
		if finder != null and is_instance_valid(finder): NpcCrime.on_intruder(main, finder, _cell())
	return true

# ------------------------------------------------------------------------ found out

func is_intruding() -> bool: return _host != null and is_asleep()

# A resident's turn, while the player lies where they should not. True when they
# spent it on them: coming up to the bed, and then shaking them out of it.
func found_by(npc) -> bool:
	if not _minds(npc, _cell()) or not main.turn_manager.can_actor_see(npc, main.player): return false
	if _found_by == null: _log("%sに見つかった！" % npc.enemy_name, Color(1.0, 0.55, 0.3))
	_found_by = npc
	var at: Vector2i = main.tile_map.local_to_map(npc.position)
	if MapDefinitions.steps(at, _cell()) > 1:
		var way = Household.way_to(main, npc, at, _cell())
		if not way.is_empty() and await main._try_move_character(npc, Vector2(way[0] - at)):
			if is_instance_valid(npc): main.visibility_manager.update_single_entity_visibility(npc)
			return true
	main.GridVisualMotion.bump(npc, (main.player.position - npc.position).normalized(), 16.0, 0.05, 0.05)
	_woken_by = "%sに叩き起こされた！" % npc.enemy_name
	_open_eyes()
	return true

func _snore():
	if _host == null or not is_instance_valid(_host): return
	var sky = campaign.open_sky
	if not sky.is_abed(_host) or MapDefinitions.steps(main.tile_map.local_to_map(_host.position), _cell()) > sky.STIRS_WITHIN or randf() >= SNORES: return
	sky.wake(_host)
	_log("寝息に気づいて、%sが目を覚ました！" % _host.enemy_name)

func _open_eyes():
	_show_dream(false)
	if not is_instance_valid(main.player): return
	main.player.asleep = ""
	main.visibility_manager.update_entity_visibility()

# Steps in the dark, if nothing solid is in between.
func _listen(lightly: float):
	if _in_harm(_cell()):
		_woken_by = "息苦しくて目が覚めた！"
		return
	for foe in main.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(foe) or foe.is_queued_for_deletion() or foe.is_in_group("allies") or foe.hp <= 0 or foe.is_paralyzed() or Mimic.is_hidden(foe): continue
		var at: Vector2i = main.tile_map.local_to_map(foe.position)
		var steps = MapDefinitions.steps(_cell(), at)
		if steps >= HEARS.size() or not main._has_line_of_sight(at, _cell()) or randf() >= HEARS[steps] * lightly: continue
		_woken_by = "%sの気配で目が覚めた！" % foe.enemy_name
		return

# Told by the player when something hurts. The eyes are open at once: whoever
# strikes next in the same turn no longer strikes a sleeper.
func startle(attacker = null):
	if not is_asleep(): return
	_woken_by = "寝込みを襲われた！ 痛みで飛び起きた。" if attacker != null else "痛みで目が覚めた！"
	_open_eyes()

# ------------------------------------------------------------------------ to be seen

# The world grows dim, and the same mark as over the residents asleep. Neither moves.
class Dream extends Node2D:
	func _draw():
		draw_rect(Rect2(-3000, -3000, 6000, 6000), Color(0.02, 0.02, 0.06, 0.45))
		var box = Rect2(MapDefinitions.TILE_SIZE - 12, -4, 11, 10)
		draw_rect(box.grow(1), Color(0.05, 0.05, 0.07, 0.85))
		draw_rect(box, Color(0.74, 0.82, 0.94, 0.95))
		draw_polyline(PackedVector2Array([box.position + Vector2(2.5, 2.5), box.position + Vector2(8.5, 2.5), box.position + Vector2(2.5, 7.5), box.position + Vector2(8.5, 7.5)]), Color(0.12, 0.13, 0.18), 1.6)

func _show_dream(on: bool):
	if is_instance_valid(_dream): _dream.queue_free()
	_dream = null
	if not on: return
	_dream = Dream.new()
	_dream.z_index = 80
	_dream.material = CanvasItemMaterial.new()
	_dream.material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_dream.modulate.a = 0.0
	main.player.add_child(_dream)
	_dream.create_tween().tween_property(_dream, "modulate:a", 1.0, 0.4)

func _cell() -> Vector2i: return main.tile_map.local_to_map(main.player.position)

func _no(why: String) -> bool:
	_log(why, Color(1.0, 0.72, 0.48))
	return false

func _log(text: String, color := Drowsiness.COLOR):
	var log_ui = main.get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log(text, color)
