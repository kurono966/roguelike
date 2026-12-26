# Corpses and gravekeepers

- `world/corpse_manager.gd` owns the current floor's traces. They are separate
  from terrain, items, and combat entities, so they do not block movement,
  pathfinding, FOV, or projectiles.
- `enemy.die()` records original ID, name, grid tile, and world position once.
  Unseen deaths do not reveal themselves. Discovered remains persist dimly in
  explored terrain. Inspection displays the original enemy's name.
- Only the active floor's save section stores corpses. Floor caches never store
  them. Actual floor/chunk/world-map transitions clear the registry.
- Gravekeepers spawn on normal floors 2–9. They choose the nearest reachable
  corpse they can currently see using the shared NPC perception rules. This
  takes priority over attacking the player. With no recognized corpse they use
  their normal aggressive AI.
- Arrival and consumption are separate turns. One action consumes one corpse:
  50% attack +2, 50% resurrection using the original enemy definition at full HP.
  Occupied or impassable spawn cells are skipped; if no valid resurrection
  cell/definition exists, absorption is used. New enemies begin acting next turn.
- Attack gains are included in ordinary enemy saves and floor caches.
- `add_corpse`, `remove_corpse`, `resurrect`, `serialize`, and `restore` are
  independent entry points for future corpse consumers and item conversion.

- Butchering (B) yields `butchered_meat` and, on the special roll, the part named
  by the enemy's `butcher_part` (else `prime_meat`). The odds are in
  `get_butchery_stats(player, corpse)`. Parts have no other source: keep them out
  of `loot`, and list them in `ItemDatabase.MONSTER_PARTS` and `VillageTrade.PARTS`.
  Set `butcher_part` both in `actors/enemy/data/*.tres` and in
  `EnemyDatabase.ENEMIES`, which exported builds fall back to.

- Heroes of earlier journeys (`world/fallen_heroes.gd`, `campaign.heroes`): on
  death `player._trigger_game_over()` writes the hero to
  `user://fallen_heroes.cfg` (at most 8, one per `run_id`, only in journeys begun
  from the title). In other journeys the body lies on the floor where they fell.
  What became of it there is in `places`, part of the campaign's save section,
  not in the corpse section: such traces have `hero` set to the floor key.
  Burying (B, 8 turns) leaves one keepsake. For 30 turns it is
  left alone; then gravekeepers, will-o'-the-wisps and reapers (`RAISERS`) go
  looking for it from anywhere on the floor, through closed doors but not locked
  ones, and always raise it, as `fallen_hero` ("〇〇の亡者"); its strength is
  the hero's own, held within limits set by the floor's usual foes
  (`_give_strength`), its way of fighting comes from `skill`. Beaten, it leaves up
  to three keepsakes and no body.

Verification: `--headless --path . --script workdesk/gravekeeper_test.gd`
and `workdesk/butcher_parts_test.gd`, `workdesk/fallen_heroes_test.gd`.
