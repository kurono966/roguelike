extends Node2D

const InputManager = preload("res://autoloads/input_manager.gd")
const GridVisualMotion = preload("res://actors/grid_visual_motion.gd")
const Mimic = preload("res://actors/enemy/mimic.gd")
const FurnaceHeat = preload("res://world/furnace_heat.gd")
const DeepWound = preload("res://actors/deep_wound.gd")
const JourneyRecord = preload("res://world/journey_record.gd")
const SealWardens = preload("res://world/seal_wardens.gd")
const TurnbackStatue = preload("res://actors/enemy/turnback_statue.gd")
const TrialMonsters = preload("res://actors/enemy/trial_monsters.gd")
const FallenHeroes = preload("res://world/fallen_heroes.gd")
const SpellFocus = preload("res://world/spell_focus.gd")
const Holding = preload("res://actors/holding.gd")
const BlowEffect = preload("res://world/blow_effect.gd")
const CrystalWard = preload("res://world/crystal_ward.gd")
const TerrainScoop = preload("res://world/terrain_scoop.gd")
const PlaceSwap = preload("res://world/place_swap.gd")
const StarLamps = preload("res://world/star_lamps.gd")
const InLava = preload("res://world/in_lava.gd")
const Placement = preload("res://world/placement.gd")
const Furnishing = preload("res://world/furnishing.gd")
const Doors = preload("res://world/doors.gd")
const Household = preload("res://world/household.gd")
const Countryside = preload("res://world/countryside.gd")
const OldNames = preload("res://world/old_names.gd")

const WHITE_TILE_SOURCE_ID = 2
const LAYER_VISIBLE = 0
const LAYER_MEMORY = 1
const LAYER_DEBUG = 2

enum TurnPhase { PLAYER_TURN, ENEMY_TURN, TARGETING }
const BASE_CAMERA_ZOOM = 0.66
const CAMERA_HEIGHT_ZOOM_STEP = 0.06
const VIEW_ZOOM_MIN = 0.5
const VIEW_ZOOM_MAX = 2.5
const VIEW_ZOOM_STEP = 1.15
var _view_zoom := 1.0 # Player-chosen magnification on top of the base camera zoom.
var _world_turn_epoch: int = -1 # The floor epoch while the world takes its turn (see Credit).
var _floor_epoch: int = 0 # Invalidates action/turn continuations from an earlier floor.
var _current_game_state = TurnPhase.PLAYER_TURN
var _current_target_enemy = null  # 現在ターゲット中の敵

@onready var player = $Player
@onready var tile_map = $TileMap
var memory_tile_map: TileMap
@onready var camera = $Camera2D
@onready var hit_sound_player = $HitSoundPlayer

const Epithets = preload("res://actors/enemy/epithets.gd")
const Evolution = preload("res://actors/enemy/evolution.gd")
const Habits = preload("res://actors/enemy/habits.gd")
const Traits = preload("res://actors/traits.gd")
const EnemyScene = preload("res://actors/enemy/enemy.tscn")  # 全エネミー共通シーン
const WorldItemScene = preload("res://items/world_item.tscn")
const ItemDatabase = preload("res://items/item_database.gd")
const TorchScene = preload("res://items/torch.tscn")
# const ItemTexture = preload("res://assets/placeholder_bait.png")

const TILE_SIZE = MapDefinitions.TILE_SIZE  # 1タイルのサイズ（ピクセル）
const MAP_WIDTH = MapDefinitions.MAP_WIDTH   # マップの幅（タイル数）
const MAP_HEIGHT = MapDefinitions.MAP_HEIGHT  # マップの高さ（タイル数）

const TileOverlays = preload("res://world/tile_overlays.gd")
const FOV_RADIUS = 8 # Field of View radius below ground (see OpenSky.sight for the surface)
const VISION_LIGHT_COLOR = Color(1.0, 0.80, 0.58, 1.0)
const VISION_LIGHT_ENERGY = 1.22
const LAMP_SCALE = 3.2 # of the player's light, to reach FOV_RADIUS tiles
const VISION_AMBIENT_COLOR = Color(0.26, 0.26, 0.33, 1.0)

const MAX_ENEMIES_PER_ROOM = 2

# Enemy Stats Table (ID -> Stats)
# Used to configure spawned enemies

const CellType = MapDefinitions.CellType
var _map_data = []
var _height_data: Array = []
var _liquid_state: Dictionary = {}
var liquid_manager
var _elevation_overlay: Node2D
var _elevation_blur: Node2D
var _terrain_foreground: Node2D
var _current_branch = 0 # Which dungeon, see MapDefinitions.DUNGEON_NAMES.
var _dungeon_sites := {} # Where each sealed dungeon lies on the world map (DungeonSites).
var current_floor = 0 # Start on floor 0 (Overworld)
var _is_on_world_map: bool = false
var _world_map_data: Array = []
var _saved_allies: Array = []
var _world_player_pos: Vector2i = Vector2i.ZERO
var _ascii_map_layer: CanvasLayer = null
var _ascii_map_label: RichTextLabel = null
var _starting_village_pos: Vector2i = Vector2i.ZERO
var _floor_caches = {} # Caches for all floors: floor_key -> cache_dict
var _fallen_items = {} # Things that fell down a pit, by the floor they are waiting on (FallenItems).
var _overworld_preview_maps = {} # Terrain-only local overworld previews around the current area.
var _village_data = {} # Buildings of the village just generated, waiting for their residents.
var _visible_tiles = [] # Stores current visibility state
var _explored_tiles = [] # Stores tiles the player has seen
var _rooms = []
var _astar_grid = ElevationPathGrid.new()
var _astar_grid_swim = ElevationPathGrid.new()
var _astar_grid_fly = ElevationPathGrid.new()
var combat_manager: CombatManager
var turn_manager: TurnManager
var visibility_manager: VisibilityManager
var tileset_manager: TilesetManager
var shadow_manager: ShadowManager
var shadow_clone_manager: ShadowCloneManager
var input_handler: InputHandler
var target_manager: TargetManager
var hazard_manager: HazardManager

var _is_auto_moving = false
var _auto_move_direction = Vector2.ZERO
var _auto_move_initial_mask = 0
var _last_player_grid_pos: Vector2i = Vector2i.ZERO
var _pending_pit_warning_grid: Vector2i = Vector2i(-1, -1)

# Resting state
var _is_resting = false
var _rest_target_hp: bool = false
var _rest_target_mp: bool = false

var _is_processing_action = false # Lock to prevent async re-entry in _process

# マウスクリックによる経路移動
var _is_path_following = false
var _current_path: Array = []
var _path_index: int = 0
var _path_stop_on_new_enemy: bool = true
var _path_continue_after_attack: bool = false
var _is_auto_exploring: bool = false
var _auto_explore_path: Array = []
var _auto_explore_index: int = 0
const AUTO_MOVE_DELAY: float = 0.02
var _auto_move_cooldown: float = 0.0
var _enemies_at_path_start: int = 0  # 経路開始時の敵の数
var _path_generation: int = 0  # キャンセル・移動先変更のたびに進める（実行中コルーチンの打ち切り判定用）
var _pending_path_target: Vector2i = Vector2i.ZERO  # 保留中のクリック移動先
var _has_pending_path_target: bool = false
var _web_audio_initialized: bool = false
var _hazards: Dictionary = {} # { Vector2i: {type, duration, damage} }
var _burning_grass: Dictionary = {} # { Vector2i: {turns_remaining} } - Tracks burning grass tiles
var _frozen_tiles: Dictionary = {} # { Vector2i: {turns_remaining} } - Frozen water tiles
var _steam_tiles: Dictionary = {} # { Vector2i: {turns_remaining} } - Steam obscuring vision
var _steam_exposure: Dictionary = {} # { instance_id: consecutive turns in steam }
var _traps: Dictionary = {} # { Vector2i: {type, is_revealed} } - Traps on the floor
var _trap_visuals: Dictionary = {} # { Vector2i: Sprite2D } - Visuals for revealed traps
var _poison_gas_tiles: Dictionary = {} # { Vector2i: {turns_remaining, density} } - Poison gas obscuring vision and damaging
var _poison_gas_exposure: Dictionary = {} # { instance_id: consecutive turns in poison gas }
var _jammed_doors: Dictionary = {} # { Vector2i: true } - Doors with broken locks that cannot be picked
var _furnished: Dictionary = {} # {"done": true} once the houses here have their furniture (Furnishing)
# Belongs to one floor: stays there when the player leaves (see _pack_floor_state).
var _between_floors := false
var _doors: Dictionary = {} # { Vector2i: "wood" or "iron" } (Doors)
const FLOOR_STATE = ["_traps", "_poison_gas_tiles", "_hazards", "_jammed_doors", "_furnished", "_doors"]
var _elevation_map: Array = [] # 2D array of elevation values (0.0-1.0) for overworld maps

var _turn_count: int = 0
var run_id: int = 0 # tells one journey's records from another's
var land_seed: int = 0 # with the world map, all that decides the lay of the land (Countryside)
var _country # see countryside()
var _condition_refresh: float = 0.0
var _is_ice_sliding := false # True while resolving the extra step on ice.
var _ice_slide_origin := Vector2i(-1, -1) # Ice tile the last slide started from.
var _path_ice_reroutes := 0 # Guards click paths that ice keeps knocking off course.
var travel: RefCounted # going far on foot, from the world map (world/travel.gd)
# Walking along by itself, in whichever way: with quick steps, and never into anything by force.
var _walks_by_itself: bool:
	get: return _is_auto_moving or _is_path_following or _is_auto_exploring or (travel != null and travel.walking)
var _swimmer_cooldown: bool = false # Tracks swimmer bonus action state
const SPAWN_INTERVAL: int = 50
const MAX_ACTIVE_ENEMIES: int = 105

var minimap_controller: MinimapController

# New controllers for refactored systems
var map_controller: MapController
var player_controller: PlayerController
var skill_executor: SkillExecutor
var enemy_manager: EnemyManager
var corpse_manager
var world_objects # wilderness objects of the current surface area
var terrain_features # cracked floor, shallows and oil laid over the ground
var area_title # the place's name on arrival (ui/area_title.gd)
var ambience # the place's background sound (world/ambience.gd)
var sight_edge # how far one sees in poor light (world/sight_edge.gd)
var sky_veil # rain, snow, fog (world/sky_veil.gd)
var motes # specks in the air around the player (world/area_motes.gd)
var next_door # what can be seen of the areas around (world/next_door.gd)
var terrain_look # stone, soil and water under the tiles' glyphs (world/terrain_look.gd)
var _area_names := {} # world cell -> the name of the settlement there
var item_manager: ItemManager
var npc_manager: NPCManager
var world_map_manager: WorldMapManager
var save_manager_extended: SaveManagerExtended
var campaign
var named_stars: RefCounted # those given a name, in this journey and before (named_stars.gd)

func _ready():
	RenderingServer.set_default_clear_color(Color(0.02, 0.02, 0.03, 1.0))
	randomize()
	run_id = randi() + 1
	# Before the first word about the place one starts in.
	named_stars = preload("res://world/named_stars.gd").new(self)
	var beginning = get_node_or_null("/root/GameState")
	if not beginning or beginning.resume_path == "": named_stars.look_up()
	add_to_group("main")
	player = get_node_or_null("Player")
	if not is_instance_valid(player):
		push_error("Player node is missing or invalid.")
		return
	
	combat_manager = CombatManager.new()
	combat_manager.setup(self)
	add_child(combat_manager)
	
	turn_manager = TurnManager.new()
	turn_manager.setup(self)
	add_child(turn_manager)
	
	visibility_manager = VisibilityManager.new()
	visibility_manager.setup(self)
	add_child(visibility_manager)
	
	input_handler = InputHandler.new()
	input_handler.setup(self)
	add_child(input_handler)
	
	target_manager = TargetManager.new()
	target_manager.setup(self)
	travel = preload("res://world/travel.gd").new(self)
	var action_preview = preload("res://world/action_preview.gd").new()
	action_preview.name = "ActionPreview"
	add_child(action_preview)
	action_preview.setup(self)
	add_child(target_manager)
	
	hazard_manager = HazardManager.new()
	hazard_manager.setup(self)
	liquid_manager = preload("res://world/liquid_manager.gd").new()
	liquid_manager.main = self
	add_child(hazard_manager)
	
	tileset_manager = TilesetManager.new()
	tileset_manager.setup(self)
	add_child(tileset_manager)

	shadow_manager = ShadowManager.new()
	shadow_manager.name = "ShadowManager"
	add_child(shadow_manager)
	
	shadow_clone_manager = ShadowCloneManager.new()
	shadow_clone_manager.name = "ShadowCloneManager"
	shadow_clone_manager.setup(self)
	add_child(shadow_clone_manager)
	
	minimap_controller = MinimapController.new()
	add_child(minimap_controller)
	
	# Initialize new controllers
	map_controller = MapController.new()
	map_controller.setup(self)
	add_child(map_controller)
	
	player_controller = PlayerController.new()
	player_controller.setup(self)
	add_child(player_controller)
	
	skill_executor = SkillExecutor.new()
	skill_executor.setup(self)
	add_child(skill_executor)
	
	enemy_manager = EnemyManager.new()
	enemy_manager.setup(self)
	add_child(enemy_manager)
	
	corpse_manager = preload("res://world/corpse_manager.gd").new()
	corpse_manager.setup(self)
	add_child(corpse_manager)

	world_objects = preload("res://world/world_object_manager.gd").new()
	world_objects.setup(self)
	add_child(world_objects)

	# Drawn with the ground: right above the tile map, under fire and actors.
	terrain_features = preload("res://world/terrain_features.gd").new()
	terrain_features.setup(self)
	add_child(terrain_features)
	move_child(terrain_features, tile_map.get_index() + 1)

	area_title = preload("res://ui/area_title.gd").new()
	add_child(area_title)
	area_title.setup(self)
	ambience = preload("res://world/ambience.gd").new()
	add_child(ambience)
	ambience.setup()
	motes = preload("res://world/area_motes.gd").new()
	add_child(motes)
	motes.setup(self)
	sight_edge = preload("res://world/sight_edge.gd").new()
	add_child(sight_edge)
	sight_edge.setup(self)
	sky_veil = preload("res://world/sky_veil.gd").new()
	add_child(sky_veil)
	sky_veil.setup(self)

	item_manager = ItemManager.new()
	item_manager.setup(self)
	add_child(item_manager)
	
	# Force unmute master bus just in case
	var master_bus = AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_volume_db(master_bus, 0.0)
		AudioServer.set_bus_mute(master_bus, false)
	
	if hit_sound_player:
		# Trying to use stream if available in scene, otherwise load generic
		if not hit_sound_player.stream:
			if ResourceLoader.exists("res://assets/sounds/shoot.mp3"):
				hit_sound_player.stream = load("res://assets/sounds/shoot.mp3")

	if is_instance_valid(player) and player.has_signal("turn_end_triggered"):
		player.turn_end_triggered.connect(func(): await _end_player_turn())
		
	if tileset_manager:
		tileset_manager.create_tileset()
		# Force tileset refresh
		tile_map.tile_set = tile_map.tile_set
		
	# Setup memory_tile_map
	memory_tile_map = TileMap.new()
	memory_tile_map.name = "MemoryTileMap"
	memory_tile_map.tile_set = tile_map.tile_set
	memory_tile_map.modulate = Color(0.32, 0.32, 0.36, 1.0)
	add_child(memory_tile_map)
	move_child(memory_tile_map, tile_map.get_index())
	terrain_look = preload("res://world/terrain_look.gd").new()
	add_child(terrain_look)
	terrain_look.setup(self)
	next_door = preload("res://world/next_door.gd").new()
	next_door.setup(self)
	add_child(next_door)
	
	if visibility_manager:
		visibility_manager.memory_tile_map = memory_tile_map
		
	# DEBUG starts at floor 4
	var global_gs = get_node_or_null("/root/GameState")
	if global_gs and global_gs.player_class == 99:
		current_floor = 4
		if PlayerUi:
			PlayerUi.update_floor(current_floor, _current_branch)
			
	if current_floor == 0:
		_init_world_map()
	else:
		_generate_map()
		_setup_pathfinding() # Setup A* grid
	
	# Now that map is generated, update visibility_manager references
	if visibility_manager:
		visibility_manager.map_data = _map_data
		visibility_manager.visible_tiles = _visible_tiles
		visibility_manager.explored_tiles = _explored_tiles
		visibility_manager.burning_grass = _burning_grass
		visibility_manager.frozen_tiles = _frozen_tiles
		visibility_manager.steam_tiles = _steam_tiles
		visibility_manager.draw_map()
	
	# Setup layers
	# Ensure we have enough layers
	while tile_map.get_layers_count() < 3:
		tile_map.add_layer(-1)
	
	# Set dim color for memory layer (dark blue-gray, low saturation)
	tile_map.set_layer_modulate(LAYER_MEMORY, Color(0.25, 0.28, 0.35, 1.0))
	# Normal color for visible layer
	tile_map.set_layer_modulate(LAYER_VISIBLE, Color(0.95, 0.95, 0.95, 1.0))
	
	_update_lighting_for_map_type()
	
	# プレイヤーを最初の部屋の中心に配置
	if not _rooms.is_empty():
		player = get_node_or_null("Player")
		if not is_instance_valid(player):
			push_error("Player node was freed before initial placement.")
			return
		var first_room_center = _rooms[0].get_center()
		var spawn_pos = _get_center_spawn_pos(first_room_center)
		
		# 中心が水なら周囲を探す
		# Skipped water check for testing
		
		player.position = Vector2(spawn_pos) * TILE_SIZE
		_last_player_grid_pos = spawn_pos
		
		if player.has_method("update_on_grass"):
			player.update_on_grass(_map_data[spawn_pos.x][spawn_pos.y] == CellType.GRASS)
		
		# カメラを設定
		camera.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		camera.make_current()
		camera.zoom = Vector2.ONE * BASE_CAMERA_ZOOM * _view_zoom
		camera.position_smoothing_speed = 5.0
	
	if current_floor == 0:
		_spawn_village_npcs()
	else:
		_spawn_enemies()
		_spawn_items()
		_spawn_traps()
	_spawn_torches()
	_current_game_state = TurnPhase.PLAYER_TURN
	
	if visibility_manager:
		visibility_manager.calculate_fov()
		visibility_manager.draw_map()

	
	if PlayerUi:
		PlayerUi.update_floor(current_floor, _current_branch)
	announce_area()
	
	# プレイヤーのHPをUIに反映
	if PlayerUi and player:
		PlayerUi.update_hp(player.hp, player.max_hp)

	minimap_controller.setup(self)
	_refresh_map_header()
	_draw_height_overlay()
	if is_instance_valid(sight_edge): sight_edge.queue_redraw()
	minimap_controller.update_minimap()





	campaign = preload("res://world/campaign_manager.gd").new()
	add_child(campaign)
	campaign.setup(self)
	_furnish_houses() # in the first village, which was there before the campaign
	campaign.call_deferred("on_area_changed", false, false)
	if global_gs and global_gs.resume_path != "":
		var record_path = global_gs.resume_path
		global_gs.resume_path = ""
		_resume(record_path)
	elif global_gs and not global_gs.next_journey.is_empty():
		var carried = global_gs.next_journey
		global_gs.next_journey = {}
		campaign.begin_again(carried)

# 「つづきから」: the record is read behind a curtain, with the world held still.
func _resume(record_path: String):
	var curtain = preload("res://ui/loading_curtain.gd").new()
	add_child(curtain)
	get_tree().paused = true
	await get_tree().process_frame
	var ok = await _load_game(record_path)
	get_tree().paused = false
	if not ok:
		get_tree().change_scene_to_file.call_deferred("res://ui/start_menu.tscn")
		return
	curtain.lift()

# Nothing is under way: a good moment to write a record.
func is_at_rest() -> bool:
	return _current_game_state == TurnPhase.PLAYER_TURN and not _is_processing_action and not _is_ice_sliding and is_instance_valid(player) and not player.is_moving

func _record_journey():
	var saver = get_node_or_null("/root/SaveManager")
	if saver: saver.autosave(self)

func get_random_floor_position() -> Vector2:
	for i in range(100):
		var x = randi_range(1, MAP_WIDTH - 2)
		var y = randi_range(1, MAP_HEIGHT - 2)
		var cell = _map_data[x][y]
		if cell == CellType.FLOOR or cell == CellType.GRASS or cell == CellType.ASH or cell == CellType.VOLCANIC_ASH or cell == CellType.CRYSTAL_FLOOR or cell == CellType.PLANK_FLOOR or cell == CellType.ICE:
			var grid_pos = Vector2i(x, y)
			
			# Check if occupied by player or other entities
			var occupied = false
			if player:
				var p_grid = tile_map.local_to_map(player.position)
				if p_grid == grid_pos:
					occupied = true
			if not occupied:
				if not get_tree():
					continue
				for entity in get_tree().get_nodes_in_group("entities"):
					if is_instance_valid(entity) and not entity.is_queued_for_deletion():
						var ent_grid = tile_map.local_to_map(entity.position)
						if ent_grid == grid_pos:
							occupied = true
							break
			if not occupied:
				return Vector2(x, y) * TILE_SIZE
	return Vector2.ZERO

func _get_center_spawn_pos(fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	var center = Vector2i(MAP_WIDTH / 2, MAP_HEIGHT / 2)
	# On the surface, where the ways of the area meet.
	if current_floor == 0 and not _rooms.is_empty(): center = _rooms[0].get_center()
	if _is_local_spawn_tile(center):
		return center

	var max_radius = maxi(MAP_WIDTH, MAP_HEIGHT)
	for radius in range(1, max_radius):
		for x in range(center.x - radius, center.x + radius + 1):
			for y in range(center.y - radius, center.y + radius + 1):
				if x != center.x - radius and x != center.x + radius and y != center.y - radius and y != center.y + radius:
					continue
				var pos = Vector2i(x, y)
				if _is_local_spawn_tile(pos):
					return pos

	if _is_local_spawn_tile(fallback):
		return fallback
	return center

func _is_local_spawn_tile(pos: Vector2i) -> bool:
	if pos.x < 0 or pos.x >= MAP_WIDTH or pos.y < 0 or pos.y >= MAP_HEIGHT:
		return false
	if _map_data.is_empty() or pos.x >= _map_data.size() or pos.y >= _map_data[pos.x].size():
		return false
	var cell = _map_data[pos.x][pos.y]
	return cell == CellType.FLOOR or \
			cell == CellType.GRASS or \
			cell == CellType.ASH or \
			cell == CellType.VOLCANIC_ASH or \
			cell == CellType.CRYSTAL_FLOOR or cell == CellType.PLANK_FLOOR or \
			cell == CellType.ICE or \
			cell == CellType.STAIRS or \
			cell == CellType.STAIRS_UP or \
			cell == CellType.STAIRS_BLUE or \
			cell == CellType.STAIRS_GREEN or \
			cell == CellType.STAIRS_RED or \
			cell == CellType.STAIRS_PURPLE or \
			cell == CellType.STAIRS_GOLD or \
			cell == CellType.DOOR_OPEN or \
			cell == CellType.DOOR_CLOSED



	

		












func _try_attack_adjacent_enemy() -> bool:
	
	var player_grid = tile_map.local_to_map(player.position)
	
	# 1. ターゲット中の敵が隣接していれば優先して攻撃
	if _current_target_enemy and is_instance_valid(_current_target_enemy):
		var target = _current_target_enemy
		var is_friendly = target.is_in_group("allies") or (target.is_in_group("npcs") and not target.is_in_group("enemies"))
		if not is_friendly:
			var target_grid = tile_map.local_to_map(target.position)
			var diff = target_grid - player_grid
			if _can_player_recognize_entity(target) and abs(diff.x) <= 1 and abs(diff.y) <= 1 and (abs(diff.x) + abs(diff.y) > 0):
				await _handle_attack(player, target)
				return true

	# 2. その他の隣接する敵を攻撃
	var directions = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, 
					  Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	
	for dir in directions:
		var check_pos = player_grid + dir
		
		# Check both enemies and npcs
		if not get_tree():
			continue
		var targets = get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("npcs")
		
		for child in targets:
			if not is_instance_valid(child) or child.is_queued_for_deletion(): continue
			if not (child is Node2D): continue
			var is_friendly = child.is_in_group("allies") or (child.is_in_group("npcs") and not child.is_in_group("enemies"))
			if is_friendly: continue
			
			var enemy_grid = tile_map.local_to_map(child.position)
			
			if enemy_grid == check_pos:
				if not _can_player_recognize_entity(child):
					continue
				# 視界内のターゲットのみ攻撃可能
				if check_pos.x >= 0 and check_pos.x < MAP_WIDTH and \
				   check_pos.y >= 0 and check_pos.y < MAP_HEIGHT and \
				   _visible_tiles[check_pos.x][check_pos.y]:
					await _handle_attack(player, child)
					return true
	
	return false

func _try_target_next_enemy():
	var visible_enemies = _get_visible_enemies()
	if visible_enemies.is_empty():
		_current_target_enemy = null
		return

	if _current_target_enemy == null:
		_current_target_enemy = visible_enemies[0]
	else:
		var index = visible_enemies.find(_current_target_enemy)
		if index == -1 or index == visible_enemies.size() - 1:
			_current_target_enemy = visible_enemies[0]
		else:
			_current_target_enemy = visible_enemies[index + 1]
	
	print("Targeted: ", _current_target_enemy.name)

func _start_auto_move(direction: Vector2):
	_is_auto_moving = true
	_auto_move_direction = direction
	
	# Record current environment (walkable neighbors)
	var current_grid = tile_map.local_to_map(player.position)
	_auto_move_initial_mask = _get_walkable_mask(current_grid)
	
	_continue_auto_move()

func _get_walkable_mask(grid_pos: Vector2i) -> int:
	var mask = 0
	var dirs = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for i in range(dirs.size()):
		if _is_walkable(grid_pos + dirs[i]):
			mask |= (1 << i)
	return mask

func _handle_mouse_click(screen_pos: Vector2):
	request_move_to_tile(tile_map.local_to_map(get_global_mouse_position()))

# クリックされた移動先への移動要求。
# ターン進行中(敵ターン等)や自動移動中は保留し、実行可能なタイミングで経路移動を開始する。
func request_move_to_tile(target_grid: Vector2i) -> void:
	# 移動できない場所をクリックした場合は現在の移動を止めない
	var can_swim = player.can_swim if (player and "can_swim" in player) else false
	if not _can_click_move_to(target_grid, can_swim):
		_log_move_denied()
		return

	# 進行中の自動移動は新しい移動先で上書きする（移動中にもクリックで目的地を変更できる）
	_cancel_active_auto_movement()
	_pending_path_target = target_grid
	_has_pending_path_target = true
	_drain_pending_path_target()

# 保留中のクリック移動を、実行可能なタイミングで開始する
func _drain_pending_path_target() -> bool:
	if not _has_pending_path_target:
		return false
	if _current_game_state != TurnPhase.PLAYER_TURN:
		return false
	if _is_processing_action or _auto_move_cooldown > 0.0:
		return false
	_has_pending_path_target = false
	return _start_path_to(_pending_path_target)

# 自動移動・経路追従・休憩・自動探索を停止し、実行中のコルーチンを打ち切る
func _cancel_active_auto_movement() -> void:
	if travel: travel.pause()
	_is_auto_moving = false
	_stop_path_following_state()
	_is_resting = false
	if _is_auto_exploring:
		_stop_auto_explore()
	_path_generation += 1

# 経路追従の状態をクリアする（実行中のコルーチンは _path_generation の不一致で退出を検知する）
func _stop_path_following_state() -> void:
	_is_path_following = false
	_current_path.clear()
	_path_continue_after_attack = false

# 指定タイルへの経路を計算して経路追従を開始する
func _start_path_to(target_grid: Vector2i) -> bool:
	if not is_instance_valid(player):
		return false
	var can_swim = player.can_swim if "can_swim" in player else false
	if not _can_click_move_to(target_grid, can_swim):
		_log_move_denied()
		return false

	var player_grid = tile_map.local_to_map(player.position)
	if player_grid == target_grid:
		return false

	# 経路計算前にパスファインディンググリッドを更新（凍結タイルなどの変更を反映）
	_setup_pathfinding()
	var path = _get_click_move_path(player_grid, target_grid)

	if path.size() <= 1:
		_log_move_denied()
		return false

	_enemies_at_path_start = _get_enemies_of_concern().size()
	_path_ice_reroutes = 0
	_ice_slide_origin = Vector2i(-1, -1)
	# Always set full path. Safety stop is handled in _continue_path_following
	_current_path = path
	_path_index = 1
	_path_stop_on_new_enemy = true
	_path_continue_after_attack = false
	_is_path_following = true
	return true

# Click paths may extend into the neighboring terrain shown beside the active chunk.
func _can_click_move_to(pos: Vector2i, can_swim: bool) -> bool:
	if Rect2i(0, 0, MAP_WIDTH, MAP_HEIGHT).has_point(pos):
		return _is_walkable(pos, can_swim)
	if current_floor != 0 or _is_on_world_map:
		return false
	if not Rect2i(-MAP_WIDTH, -MAP_HEIGHT, MAP_WIDTH * 3, MAP_HEIGHT * 3).has_point(pos):
		return false
	var player_grid = tile_map.local_to_map(player.position)
	return _is_overworld_preview_visible(player_grid, pos) and _is_click_path_tile_walkable(pos, can_swim)

func _is_click_path_tile_walkable(pos: Vector2i, can_swim: bool) -> bool:
	var chunk = Vector2i(floori(float(pos.x) / MAP_WIDTH), floori(float(pos.y) / MAP_HEIGHT))
	var local = pos - chunk * Vector2i(MAP_WIDTH, MAP_HEIGHT)
	if chunk == Vector2i.ZERO:
		return MapController._can_path_through(_map_data[pos.x][pos.y], _frozen_tiles.has(pos), can_swim, false) and not _is_revealed_trap(pos)
	var world_pos = _world_player_pos + chunk
	var preview = _get_overworld_preview_map(world_pos)
	if preview.is_empty() or _world_map_data[world_pos.x][world_pos.y] in [WorldCell.SEA, WorldCell.MOUNTAIN]:
		return false
	var cache: Dictionary = _floor_caches.get("local_overworld_%d_%d" % [world_pos.x, world_pos.y], {})
	var frozen = cache.get("frozen_tiles", {}).has(local)
	var trap: Dictionary = cache.get("traps", {}).get(local, {})
	var cell: int = preview["map_data"][local.x][local.y]
	return cell != CellType.DOOR_CLOSED and MapController._can_path_through(cell, frozen, can_swim, false) and not trap.get("is_revealed", false)

func _get_click_move_path(from: Vector2i, target: Vector2i) -> Array:
	return InLava.route(self, target) if InLava.holds(self, player) else _land_route(from, target)

func _land_route(from: Vector2i, target: Vector2i) -> Array:
	if Rect2i(0, 0, MAP_WIDTH, MAP_HEIGHT).has_point(target):
		var grid = _astar_grid_swim if not _is_on_world_map and player.can_swim else _astar_grid
		# Numpad steps may cut past wall corners, so click routes may too;
		# otherwise pockets entered diagonally (e.g. some stairs) are unreachable.
		grid.allow_corner_cutting = true
		var path = Array(grid.get_id_path(from, target))
		grid.allow_corner_cutting = false
		return path
	# Keep the normal actor navigation grids local; expand only this click's route.
	var grid = AStarGrid2D.new()
	var start = Vector2i(mini(0, target.x), mini(0, target.y))
	var end = Vector2i(maxi(MAP_WIDTH, target.x + 1), maxi(MAP_HEIGHT, target.y + 1))
	grid.region = Rect2i(start, end - start)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS # same corner rule as numpad steps
	grid.update()
	for x in range(start.x, end.x):
		for y in range(start.y, end.y):
			var pos = Vector2i(x, y)
			grid.set_point_solid(pos, not _is_click_path_tile_walkable(pos, player.can_swim))
	return Array(grid.get_id_path(from, target))

# 経路上のタイルに敵が残っているか（前進しなかった原因が攻撃かどうかの判定用）
func _has_hostile_on_tile(grid_pos: Vector2i) -> bool:
	if not get_tree():
		return false
	for child in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not (child is Node2D) or child == player:
			continue
		if not _is_hostile(player, child):
			continue
		if tile_map.local_to_map(child.position) == grid_pos:
			return true
	return false

func _log_move_denied() -> void:
	if has_node("ActionPreview"):
		get_node("ActionPreview").show_notice("そこへは移動できない。")
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("そこへは移動できない。", Color(0.7, 0.7, 0.7))

func _log_path_stopped(reason: String) -> void:
	if has_node("ActionPreview"):
		get_node("ActionPreview").show_notice(reason)
	var log_ui = get_tree().root.get_node_or_null("LogUI") if get_tree() else null
	if log_ui and log_ui.has_method("add_log"):
		log_ui.add_log(reason, Color(1.0, 0.8, 0.4))

func _get_visible_enemies() -> Array:
	var visible_enemies = []
	if not get_tree():
		return visible_enemies
	var enemies = get_tree().get_nodes_in_group("enemies")
	
	for enemy in enemies:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			if _can_player_recognize_entity(enemy):
				visible_enemies.append(enemy)
	
	return visible_enemies

# Those that are reason enough to stop walking or resting (OpenSky.is_of_concern).
func _get_enemies_of_concern() -> Array:
	return _get_visible_enemies().filter(func(enemy): return campaign == null or campaign.open_sky.is_of_concern(enemy))

func _get_visible_entities() -> Array:
	var visible_entities = []
	if not get_tree():
		return visible_entities
	var entities = get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("npcs")
	
	for entity in entities:
		if is_instance_valid(entity) and not entity.is_queued_for_deletion():
			if _can_player_recognize_entity(entity):
				visible_entities.append(entity)
	
	return visible_entities

func _can_player_recognize_entity(entity) -> bool:
	if not visibility_manager: return false
	return visibility_manager.is_entity_visible_to_player(entity)

# 強制移動（ノックバック・投げ飛ばし）の着地時に、穴へ落下するかを処理する。
# 通常移動では既存の移動処理がプレイヤーの落下を処理するため、ここでは強制移動だけから呼び出す。
func _resolve_forced_landing(entity, landing_grid: Vector2i) -> bool:
	if not is_instance_valid(entity) or not _is_grid_in_bounds(landing_grid):
		return false
	if _map_data[landing_grid.x][landing_grid.y] != CellType.PIT:
		return false
	if "is_flying" in entity and entity.is_flying:
		return false
	if entity != player and TerrainTactics.is_key_enemy(entity):
		return false

	if entity == player:
		var damage_amount = _fall_damage()
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("落とし穴に落ちて %d のダメージを受けた！" % damage_amount, Color(0.9, 0.2, 0.2))
		if player.has_method("play_fall_sound"):
			player.play_fall_sound()
		player.take_damage(damage_amount, null, ["normal"])
		if is_instance_valid(player) and player.hp > 0:
			_fall_to_floor_below()
	else:
		var entity_name = entity.enemy_name if "enemy_name" in entity else entity.name
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s は落とし穴に落ちた！" % entity_name, Color.ORANGE)
		if entity.has_method("ensure_inventory_initialized"):
			entity.ensure_inventory_initialized()
			for item in entity.inventory_items: FallenItems.drop(self, item, landing_grid, true)
		entity.queue_free()

	return true

# [name, kicker] of where the player is: a dungeon and its floor, the
# settlement or kind of land on the surface, nothing on the world map.
func area_display_name() -> Array:
	if _is_on_world_map: return ["", ""]
	if current_floor > 0:
		return [MapDefinitions.dungeon_name(_current_branch), MapDefinitions.floor_text(current_floor, _current_branch)]
	if _world_map_data.is_empty() or not _is_grid_in_bounds(_world_player_pos): return ["地上", ""]
	var cell = _world_map_data[_world_player_pos.x][_world_player_pos.y]
	if _world_player_pos == _starting_village_pos: return ["見上げの里", "地上"]
	if cell == WorldCell.VILLAGE:
		return [_area_names.get(_world_player_pos, "里"), "地上"]
	if cell == WorldCell.DUNGEON:
		return ["%sの入口" % MapDefinitions.dungeon_name(dungeon_at(_world_player_pos)), "地上"]
	var biome = BiomeDefinitions.get_biome_name(cell)
	return [biome if biome != "Unknown" else "地上", "地上"]

# The view comes up out of black and the place's name shows for a moment.
# One quiet line of what the place feels like, the first time you arrive.
# Cycled per kind so the same line does not come twice in a row.
const ARRIVAL_LINES = {
	"cave": ["湿った石の匂いがする。", "どこかで水滴の落ちる音がする。", "冷たい空気が足元を流れていく。", "壁の奥から、低い軋みが聞こえた気がした。", "灯りの届かない先は、深い闇に沈んでいる。"],
	"water": ["水の匂いが濃い。足元の石が濡れている。", "湿った風が頬を撫でていく。", "遠くで水が岩を打つ音が響いている。", "天井から雫が垂れ、水面に小さな輪を描く。"],
	"forest_cave": ["根と土の匂いが立ちこめている。", "天井を這う根の間で、何かが葉を揺らした。", "胞子が灯りの中をゆっくり漂っている。", "湿った苔が足音を吸い込んでいく。"],
	"fire": ["熱気が肌を刺す。", "灰の匂いが喉に絡みつく。", "遠くで岩の弾ける音がした。", "足元の石がほのかに温かい。"],
	"crystal": ["結晶が灯りを受けて、淡く光を返している。", "澄んだ冷気が漂っている。", "どこかで、硝子の触れ合うような音がした。", "足音が結晶の壁に幾重にも反響する。"],
	"furnace": ["いちばん底なのに、夜空の下に立っているようだ。", "奥で、小さな光が瞬いている。"],
	"tower": ["見たことのない足跡が、上へ続いている。", "壁の向こうで、何かが数を数えている。", "窓のない塔に、風の音だけが降りてくる。"],
	"village": ["炊事の煙が細く立ちのぼっている。", "どこかで犬が吠えた。", "軒先で、誰かが話し込んでいる。"],
	"village_night": ["家々の窓から灯りが漏れている。", "どこかで犬が吠えた。", "寝静まった通りに、足音だけが響く。"],
	"wild": ["風が草を渡っていく。", "雲がゆっくりと流れていく。", "土と草の匂いがする。"],
	"wild_night": ["夜風が草を渡っていく。", "虫の声が草むらに満ちている。", "見上げると、星のない空がどこまでも広い。"],
}
var _arrived_areas := {}
var _arrival_turn := {}

func _arrival_line() -> String:
	if _is_on_world_map: return ""
	var key = "%s|%d|%d" % [_world_player_pos, current_floor, _current_branch]
	if _arrived_areas.has(key): return ""
	_arrived_areas[key] = true
	var kind = Ambience.kind_for(self)
	if current_floor > 0 and _current_branch == 90: kind = "furnace"
	elif in_tower(): kind = "tower"
	elif kind in ["wild", "village"] and campaign:
		if not campaign.open_sky.weather() in ["clear", "cloud", "stars"]: return "" # the weather speaks for itself
		if campaign.open_sky.is_night(): kind += "_night"
	var lines: Array = ARRIVAL_LINES.get(kind, [])
	if lines.is_empty(): return ""
	var index = int(_arrival_turn.get(kind, randi() % lines.size()))
	_arrival_turn[kind] = index + 1
	return lines[index % lines.size()]

# Out on the surface the map panel names the place, as the card does.
func _refresh_map_header() -> void:
	if current_floor != 0 or _is_on_world_map or not minimap_controller: return
	var place = area_display_name()
	if place[0] != "": minimap_controller.update_floor_label(place[0])

func announce_area() -> void:
	if not is_instance_valid(area_title): return
	var place = area_display_name()
	area_title.announce(place[0], place[1])
	var arrival = _arrival_line()
	if arrival != "" and has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log(arrival, UiPalette.TEXT_DIM)
	_settle_into_area()

# What goes with a place without a word being said: its name over the map, its
# sounds and what is in its air.
func _settle_into_area() -> void:
	_dress_those_in_lava.call_deferred() # once everybody is in their place
	_refresh_map_header()
	air_changed()
	_furnish_houses()
	if campaign: campaign.open_sky.tell()

func _furnish_houses() -> void:
	if _between_floors or _is_on_world_map: return
	Doors.see_to(self)
	if not Furnishing.see_to(self): return
	_calculate_fov()
	_draw_map()

# What is to be heard and what hangs in the air, here and at this hour.
func air_changed() -> void:
	var over_us = campaign.open_sky.weather() if campaign and campaign.open_sky.is_outside() else ""
	if is_instance_valid(ambience): ambience.set_kind(Ambience.air_for(self))
	if is_instance_valid(motes): motes.set_kind(AreaMotes.kind_for(self) if over_us in ["", "clear", "cloud"] else "")
	if is_instance_valid(sky_veil): sky_veil.show_weather(over_us)
	if is_instance_valid(sight_edge): sight_edge.queue_redraw()

# Out on the surface the light goes with the sun, and the player's lamp reaches
# as far as one can see.
func light_the_sky() -> void:
	if _is_on_world_map or not is_instance_valid(player): return
	var p_light = player.get_node_or_null("PointLight2D")
	if p_light: _apply_floor_lighting(p_light, get_node_or_null("CanvasModulate"))

func _dress_those_in_lava() -> void: InLava.dress_all(self)

func _standing_on_crumbling_floor() -> bool:
	return terrain_features != null and is_instance_valid(player) and terrain_features.is_crumbling(tile_map.local_to_map(player.position))

# Falling a floor hurts (15% of max HP + 2, from 3 up to 10) but never kills.
func _fall_damage() -> int:
	var damage = clampi(int(round(player.max_hp * 0.15)) + 2, 3, 10)
	return clampi(damage, 0, maxi(0, player.hp - 1))

# プレイヤーのターン終了処理
func _end_player_turn(action_floor_epoch: int = -1, action_id: String = ""):
	if action_floor_epoch >= 0 and action_floor_epoch != _floor_epoch: return
	if _is_on_world_map:
		var pending_action = player.take_pending_action()
		player.record_action(action_id if action_id != "" else pending_action, false)
		_current_game_state = TurnPhase.PLAYER_TURN
		return
		
	if turn_manager:
		await turn_manager.end_player_turn(action_id)
	else:
		push_error("TurnManager not initialized")

func _try_spawn_periodic_enemy():
	if _current_branch == 90 or (campaign and campaign.is_finished()): return
	# Skip periodic spawn in deep village (Floor 6) or overworld villages (Floor 0)
	if current_floor == 6:
		return
	if current_floor == 0:
		var world_cell = _world_map_data[_world_player_pos.x][_world_player_pos.y]
		if world_cell == WorldCell.VILLAGE:
			return
		if campaign and campaign.hordes.is_here(): return # crowd enough
		
	if not get_tree():
		return
	var current_enemies = get_tree().get_nodes_in_group("enemies").size()
	if current_enemies >= MAX_ACTIVE_ENEMIES:
		return

	var enemy_types = FurnaceHeat.kinds_at(self)
	if enemy_types.is_empty(): return
	
	# Try to find a valid spawn position (not visible to player)
	var spawn_pos = Vector2.ZERO
	var success = false
	var player_grid = tile_map.local_to_map(player.position)
	
	for i in range(20): # Try 20 times
		spawn_pos = get_random_floor_position()
		if spawn_pos == Vector2.ZERO: continue
		
		# Check visibility - Don't spawn in plain sight
		var grid_pos = tile_map.local_to_map(spawn_pos)
		if _visible_tiles[grid_pos.x][grid_pos.y]:
			continue
			
		# Check if position is occupied by another entity
		var occupied = false
		if not get_tree():
			continue
		for entity in get_tree().get_nodes_in_group("entities"):
			if is_instance_valid(entity) and not entity.is_queued_for_deletion():
				var ent_grid = tile_map.local_to_map(entity.position)
				if ent_grid == grid_pos:
					occupied = true
					break
		if occupied:
			continue
			
		# Optional: Check distance from player (not too close)
		if Vector2(player_grid).distance_to(Vector2(grid_pos)) < 10:
			continue
			
		success = true
		break
	
	if success:
		var type = campaign.heat.draw_kind(enemy_types) if campaign else enemy_types.pick_random()
		var enemy = EnemyScene.instantiate()
		enemy.apply_definition(type)
		if campaign and not type.get("is_npc", false):
			campaign.heat.warm(enemy)
			campaign.heat.send(enemy)
			Epithets.maybe(enemy, self)

		enemy.position = spawn_pos
		
		# Assign groups based on is_npc property
		if type.get("is_npc", false):
			enemy.is_npc = true
			enemy.add_to_group("npcs")
		else:
			enemy.add_to_group("enemies")
			
		enemy.add_to_group("entities")
		add_child(enemy)
		print("Periodic Spawn: ", enemy.enemy_name, " at ", spawn_pos)

func _is_hostile(a, b) -> bool:
	if a == player and b.is_in_group("enemies"): return true
	if b == player and a.is_in_group("enemies"): return true
	if a.is_in_group("enemies") and b.is_in_group("npcs"): return true
	if a.is_in_group("npcs") and b.is_in_group("enemies"): return true
	return false

# 根付き状態（rooted）判定
func _is_rooted(character) -> bool:
	if not is_instance_valid(character):
		return false
	if character.has_method("has_status_effect"):
		return character.has_status_effect("rooted")
	if "status_effects" in character:
		return character.status_effects.has("rooted")
	return false


func _try_move_character(character, direction: Vector2):
	if character == player:
		player.set_pending_action("")
		if direction != Vector2.ZERO: player.gaze = Vector2i(direction)
		
	# On the world map one points at where to go (Travel); nobody walks on it.
	if _is_on_world_map and character == player: return false
	
	# Prevent moving while animating to avoid coordinate drift (Anti-Wall-Clip)
	# BUT allow auto-moving to be fast (handled by move_to_grid fast tween)
	var is_fast_move = _walks_by_itself
	if character == player and ("is_moving" in player and player.is_moving) and not is_fast_move and not _is_ice_sliding:
		return false

	# Manual grid calculation for consistent behavior across platforms (especially Web)
	var char_center = character.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var current_grid_pos = Vector2i(int(char_center.x / TILE_SIZE), int(char_center.y / TILE_SIZE))
	var target_grid_pos = current_grid_pos + Vector2i(direction)
	
	if target_grid_pos.x < 0 or target_grid_pos.x >= MAP_WIDTH or \
	   target_grid_pos.y < 0 or target_grid_pos.y >= MAP_HEIGHT:
		if current_floor == 0 and not _is_on_world_map and character == player:
			var exit_dir = Vector2i.ZERO
			var new_local_pos = target_grid_pos
			
			if target_grid_pos.x < 0:
				exit_dir.x = -1
				new_local_pos.x = MAP_WIDTH - 1
			elif target_grid_pos.x >= MAP_WIDTH:
				exit_dir.x = 1
				new_local_pos.x = 0
			
			if target_grid_pos.y < 0:
				exit_dir.y = -1
				new_local_pos.y = MAP_HEIGHT - 1
			elif target_grid_pos.y >= MAP_HEIGHT:
				exit_dir.y = 1
				new_local_pos.y = 0
				
			if exit_dir != Vector2i.ZERO:
				var target_world_pos = _world_player_pos + exit_dir
				if target_world_pos.x >= 0 and target_world_pos.x < MAP_WIDTH and \
				   target_world_pos.y >= 0 and target_world_pos.y < MAP_HEIGHT:
					var cell = _world_map_data[target_world_pos.x][target_world_pos.y]
					if cell != WorldCell.SEA and cell != WorldCell.MOUNTAIN:
						# Validate the exact visible destination before changing any world state.
						var destination = _get_overworld_preview_map(target_world_pos)
						var destination_cell: int = destination["map_data"][new_local_pos.x][new_local_pos.y]
						var frozen = _floor_caches.get("local_overworld_%d_%d" % [target_world_pos.x, target_world_pos.y], {}).get("frozen_tiles", {}).has(new_local_pos)
						if not MapController._can_path_through(destination_cell, frozen, player.can_swim, false) or destination_cell == CellType.DOOR_CLOSED:
							return false
						var chunk_shift = Vector2(exit_dir * Vector2i(MAP_WIDTH, MAP_HEIGHT)) * TILE_SIZE
						var previous_camera_center = camera.get_screen_center_position()
						# 1. Gather all active allies BEFORE clearing entities so they follow the player
						var moving_allies = []
						for ally in get_tree().get_nodes_in_group("allies"):
							if is_instance_valid(ally) and not ally.is_queued_for_deletion():
								moving_allies.append(_pack_ally(ally))
								ally.remove_from_group("allies")
								ally.remove_from_group("entities")
								if ally.is_in_group("enemies"): ally.remove_from_group("enemies")
								if ally.is_in_group("npcs"): ally.remove_from_group("npcs")
								ally.queue_free()

						# 2. Save current floor with OLD position
						var old_cache_key = "local_overworld_%d_%d" % [_world_player_pos.x, _world_player_pos.y]
						_save_current_floor_to_cache_with_key(old_cache_key)

						# 3. Update world position
						var grid_shift = exit_dir * Vector2i(MAP_WIDTH, MAP_HEIGHT)
						for path_step in range(_current_path.size()):
							_current_path[path_step] = Vector2i(_current_path[path_step]) - grid_shift
						if _has_pending_path_target:
							_pending_path_target -= grid_shift
						# The place in the world and the place in the area belong together:
						# whatever looks or draws from here on has to find the player there.
						_world_player_pos = target_world_pos
						player.position = Vector2(new_local_pos) * TILE_SIZE
						var cache_key = "local_overworld_%d_%d" % [_world_player_pos.x, _world_player_pos.y]
						
						# 4. Clear current screen entities
						if not get_tree():
							return false
						for enemy in get_tree().get_nodes_in_group("enemies"):
							if is_instance_valid(enemy): enemy.queue_free()
						for npc in get_tree().get_nodes_in_group("npcs"):
							if is_instance_valid(npc): npc.queue_free()
						for item in get_tree().get_nodes_in_group("items"):
							if is_instance_valid(item): item.queue_free()
						for torch in get_tree().get_nodes_in_group("torches"):
							if is_instance_valid(torch): torch.queue_free()
							
						# 5. Load or generate destination chunk
						if not _load_floor_from_cache(cache_key, false, true):
							_explored_tiles.clear()
							_explored_tiles.resize(MAP_WIDTH)
							for x in range(MAP_WIDTH):
								_explored_tiles[x] = []
								_explored_tiles[x].resize(MAP_HEIGHT)
								for y in range(MAP_HEIGHT):
									_explored_tiles[x][y] = false
							
							_generate_map(cell)
							_setup_pathfinding()
							
							if cell == WorldCell.VILLAGE:
								_spawn_village_npcs()
							else:
								_spawn_enemies()
								_spawn_items()
								_spawn_traps()
							_spawn_torches()
						
						# Rebase coordinates, then take the same animated step as inside a chunk.
						player.position = Vector2(current_grid_pos) * TILE_SIZE - chunk_shift
						player.move_to_grid(new_local_pos, is_fast_move)
						_last_player_grid_pos = new_local_pos
						_pending_pit_warning_grid = Vector2i(-1, -1)

						if player.has_method("update_terrain_info"):
							var is_grass = _map_data[new_local_pos.x][new_local_pos.y] == CellType.GRASS
							var is_water = _map_data[new_local_pos.x][new_local_pos.y] == CellType.WATER
							var is_crystal = _map_data[new_local_pos.x][new_local_pos.y] == CellType.CRYSTAL_FLOOR
							player.update_terrain_info(is_grass, is_water, is_crystal)
						
						# 8. Re-spawn companions near the player at the new chunk!
						for adata in moving_allies:
							_spawn_ally_near_player(adata)
						
						if visibility_manager:
							visibility_manager.map_data = _map_data
							visibility_manager.visible_tiles = _visible_tiles
							visibility_manager.explored_tiles = _explored_tiles
							visibility_manager.calculate_fov()
							visibility_manager.draw_map()
						else:
							_calculate_fov()
							_draw_map()
							
						# Keep the displayed world fixed during the coordinate rebase.
						camera.position = previous_camera_center - chunk_shift
						camera.reset_smoothing()
						camera.force_update_scroll()
						# Player._process resumes normal camera tracking on the next frame.
						_settle_into_area()
						return true
					else:
						if has_node("/root/LogUI"):
							get_node("/root/LogUI").add_log("そちらは海か山で進めない！", Color(0.9, 0.2, 0.2))
		return false

	if not can_step_height(current_grid_pos, target_grid_pos):
		return false

	# AI movement must respect known traps even when bypassing A* (flee/wander).
	if character != player and _is_revealed_trap(target_grid_pos) and not (campaign and campaign.lamps.drawn == character):
		return false
	if character == player and _walks_by_itself and campaign and campaign.lamps.is_risky(current_grid_pos, target_grid_pos):
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log("光の橋がもうすぐ消える。渡るなら、自分の足で。", Color(1.0, 0.7, 0.4))
		return false
	var cell_type = _map_data[target_grid_pos.x][target_grid_pos.y]
	if character == player and cell_type != CellType.PIT:
		_pending_pit_warning_grid = Vector2i(-1, -1)
	if cell_type == CellType.TREE_FRUIT and character == player and _burning_grass.has(target_grid_pos):
		get_node("/root/LogUI").add_log("木が燃えていて、果実に手が届かない。", Color.ORANGE)
		return false
	if cell_type == CellType.TREE_FRUIT:
		if character == player:
			var item_db = load("res://items/item_database.gd")
			var item = item_db.get_item_by_id("berry")
			if item:
				var target_item = item.duplicate(true)
				var added = player.pickup_item(target_item)
				if not added:
					place_item_at_player(target_item)
			player.set_pending_action("harvest")
			_map_data[target_grid_pos.x][target_grid_pos.y] = CellType.TREE
			_draw_map()
			return true
		else:
			var is_fly = character.is_flying if "is_flying" in character else false
			if not is_fly:
				return false
				
	if cell_type in [CellType.TREE, CellType.ROCK, CellType.FURNITURE]:
		var is_fly = character.is_flying if "is_flying" in character else false
		if not is_fly:
			return false

	if cell_type in [CellType.WALL, CellType.WOOD_WALL]:
		return false
	# Into lava only from inside it: whoever fell in may wade through.
	var in_lava = InLava.holds(self, character)
	if cell_type == CellType.LAVA and not in_lava:
		var is_fly = character.is_flying if "is_flying" in character else false
		if not is_fly:
			return false
	if cell_type == CellType.PIT:
		if character == player:
			if _walks_by_itself:
				return false
			if _pending_pit_warning_grid != target_grid_pos:
				_pending_pit_warning_grid = target_grid_pos
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("足元の先は空洞です。もう一度同じ方向へ移動すると落ちます。", Color(0.45, 0.62, 1.0))
				return false
			_pending_pit_warning_grid = Vector2i(-1, -1)
		else:
			var is_fly = character.is_flying if "is_flying" in character else false
			if not is_fly:
				return false
	
	# ---- 扉インタラクション ----
	if cell_type == CellType.DOOR_CLOSED:
		if character == player:
			# プレイヤーは扉を開ける（1ターン消費）
			_map_data[target_grid_pos.x][target_grid_pos.y] = CellType.DOOR_OPEN
			_update_shadow_cell(target_grid_pos)
			_update_astar_tile(target_grid_pos, false) # 開けたので通行可能に
			_calculate_fov()
			_draw_map()
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("扉を開けた。", Color(0.85, 0.65, 0.30))
			if player.has_method("play_door_open_sound"):
				player.play_door_open_sound()
			player.set_pending_action("open_door" if cell_type == CellType.DOOR_CLOSED else "unlock_door")
			return true
		else:
			# 敵は intelligence >= 1 の場合のみ扉を開けられる
			var intel = character.intelligence if "intelligence" in character else 0
			var at_home = Household.may_open(character, target_grid_pos)
			if at_home: character.set_meta("opened", target_grid_pos) # to be shut again
			if intel >= 1 or at_home or (corpse_manager and corpse_manager.drawn_on == character):
				_map_data[target_grid_pos.x][target_grid_pos.y] = CellType.DOOR_OPEN
				_update_shadow_cell(target_grid_pos)
				_update_astar_tile(target_grid_pos, false)
				_calculate_fov()
				_draw_map()
				# 開けた後、移動は次の行で継続する（fall through）
			else:
				# 知能が低い敵は扉を通れない
				return false
	
	if cell_type == CellType.DOOR_LOCKED:
		if character == player:
			# Check if door is already jammed
			if _jammed_doors.has(target_grid_pos):
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("鍵が壊れていて解錠できない！", Color(0.9, 0.4, 0.4))
				return false
			
			# プレイヤーは鍵のかかった扉を解錠しようとする
			if player.has_method("play_lockpick_sound"):
				player.play_lockpick_sound()
			NpcCrime.on_house_harmed(self, target_grid_pos, "錠前をこじ開けようとする")
				
			var dex = player.dexterity if "dexterity" in player else 10
			var success_chance = _calculate_lockpick_chance(dex)
			var roll = randi() % 100
			if roll < success_chance:
				# 解錠成功
				_map_data[target_grid_pos.x][target_grid_pos.y] = CellType.DOOR_OPEN
				_update_shadow_cell(target_grid_pos)
				_update_astar_tile(target_grid_pos, false)
				_calculate_fov()
				_draw_map()
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("鍵を解除した！", Color(0.3, 0.9, 0.3))
				if player.has_method("play_door_open_sound"):
					# Wait a tiny bit or play concurrently
					player.play_door_open_sound()
				player.set_pending_action("unlock_door")
				return true
			else:
				# 解錠失敗 - chance to jam the door
				var jam_chance = 25 # 25% chance to jam on failure
				if randi() % 100 < jam_chance:
					_jammed_doors[target_grid_pos] = true
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("鍵が壊れてしまった！解錠できなくなった...", Color(0.9, 0.2, 0.2))
				else:
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("鍵の解除に失敗した...", Color(0.9, 0.4, 0.4))
				# 失敗しても解錠を試みた分のターンは消費する。
				# オート移動で同じ扉に毎ターン挑み続けないよう、ここで止める。
				_is_auto_moving = false
				player.set_pending_action("unlock_door")
				return true
		else:
			# 敵は鍵のかかった扉を開けられない
			return false
	
	# Can walk on water if character can swim OR if it is frozen (ICE)
	var is_frozen = _frozen_tiles.has(target_grid_pos) or cell_type == CellType.ICE
	if cell_type == CellType.WATER and not is_frozen:
		# 泳げるキャラクターは自動移動・経路移動中も水中を通行できる
		if not ("can_swim" in character and character.can_swim):
			if _walks_by_itself:
				return false
			elif character != player:
				return false
			# プレイヤーは手動操作なら水に入れる（溺れる可能性あり）

	for child in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not (child is Node2D):
			continue
		# Manual grid calculation
		var child_center = child.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		var child_grid = Vector2i(int(child_center.x / TILE_SIZE), int(child_center.y / TILE_SIZE))
		if child != character and child_grid == target_grid_pos:
			if child.is_in_group("items"):
				# Allow walking over items for now
				continue
				
			if character == player and Mimic.is_hidden(child):
				if _is_path_following or travel.walking:
					_has_pending_path_target = false
					_cancel_active_auto_movement()
				Mimic.touch(child, self)
				player.set_pending_action("move")
				return true
			# Whoever has forgotten the player only stumbles against them.
			if child == player and StarLamps.LampMarks.forgets(character): return false
			if _is_hostile(character, child):
					await _handle_attack(character, child)
					# Ensure visibility and map redraw after combat resolution so entities aren't drawn at stale positions
					# 攻撃後に敵の位置が即座に更新されないことがある問題への対処
					if visibility_manager and is_instance_valid(child):
						visibility_manager.update_single_entity_visibility(child)

					if visibility_manager:
						visibility_manager.update_entity_visibility()
					# Also refresh FOV and map rendering
					_calculate_fov()
					_draw_map()
					return true
			elif character == player and (child.is_in_group("npcs") or child.is_in_group("allies")):
				# A position swap must not force the friendly actor onto a known trap.
				if _is_revealed_trap(current_grid_pos):
					return false
				# 根付き状態では入れ替え（移動）できない
				if _is_rooted(character):
					return false
				# Out of lava nobody pulls a friend in: they make room instead.
				if in_lava and cell_type != CellType.LAVA and not child.is_flying:
					if TerrainScoop._step_aside(self, target_grid_pos, child):
						continue
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("%s が塞いでいて、ここからは上がれない。" % child.enemy_name, Color(1.0, 0.6, 0.3))
					return false
				# Swap positions with friendly actors.
				var npc = child
				var npc_name = "NPC"
				if "enemy_name" in npc: npc_name = npc.enemy_name
				
				var player_old_pos = player.position
				var npc_old_pos = npc.position
				_last_player_grid_pos = current_grid_pos
				
				# Animate swap
				var tween = GridVisualMotion.slide(player, npc_old_pos, 0.12)
				GridVisualMotion.slide(npc, player_old_pos, 0.12)
				await tween.finished
				
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("%s と入れ替わった" % npc_name, Color(0.8, 1.0, 0.8))
				
				# Update FOV after swap
				_calculate_fov()
				_draw_map()
				if visibility_manager:
					visibility_manager.update_single_entity_visibility(npc)
				player.set_pending_action("move")
				return true
			else:
				return false

	if character == player: player.set_pending_action("move")
	# 根付き状態: 空きタイルへの移動はできないが、ターンは消費する
	if _is_rooted(character):
		if character == player and has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("足が大地に根付いて動けない！", Color.YELLOW)
		return true # 行動済み扱い（ターン消費）するが移動はしない

	if character.has_method("move_to_grid"):
		var is_fast = _walks_by_itself if character == player else false
		if character == player:
			_last_player_grid_pos = current_grid_pos
		character.move_to_grid(target_grid_pos, is_fast)
	else:
		if character == player:
			_last_player_grid_pos = current_grid_pos
		character.move(direction)
	
	var new_cell_type = _map_data[target_grid_pos.x][target_grid_pos.y]
	if character == player and new_cell_type != CellType.PIT:
		_pending_pit_warning_grid = Vector2i(-1, -1)
	if character != player and "grass_ignition_chance" in character and character.grass_ignition_chance > 0.0:
		_try_enemy_grass_ignition(character, target_grid_pos)
		
	if character != player and _is_wet_tile(target_grid_pos) and "enemy_id" in character and character.enemy_id == "spark_slime":
		_electrify_water(target_grid_pos)
	
	if character == player and player.has_method("update_terrain_info"):
		var is_grass = new_cell_type == CellType.GRASS
		var is_water = new_cell_type == CellType.WATER
		var is_crystal = new_cell_type == CellType.CRYSTAL_FLOOR
		player.update_terrain_info(is_grass, is_water, is_crystal)
	if character == player and is_instance_valid(ambience) and not _is_on_world_map:
		ambience.footstep(Ambience.surface_for(self, target_grid_pos))
	
	if in_lava: InLava.after_step(self, character)
	# Cure burn if moving into water
	if new_cell_type == CellType.WATER and character.has_method("remove_effect"):
		character.remove_effect("burn")
	# Cracked floor starts to give way, shallows douse, burning feet light oil.
	if terrain_features:
		terrain_features.on_enter(character, target_grid_pos)
		
	# Check for traps
	if hazard_manager and _traps.has(target_grid_pos):
		var is_fly = character.is_flying if "is_flying" in character else false
		if not is_fly:
			hazard_manager.trigger_trap(target_grid_pos, character)
		
	if character == player:
		# Check for items at new position
		for child in get_tree().get_nodes_in_group("items"):
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if not (child is Node2D):
				continue
			var item_center = child.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
			var child_grid_pos = Vector2i(int(item_center.x / TILE_SIZE), int(item_center.y / TILE_SIZE))
			if child_grid_pos == target_grid_pos:
				if _is_auto_exploring and child.item_data and child.item_data.auto_pickup_ignored:
					continue
				if VillageLife.is_owned(child.item_data):
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("%s がある（%s の持ち物。G で拾える）" % [child.item_data.name, VillageLife.owner_name_of(child.item_data)], Color(0.85, 0.8, 0.6))
					break
				# Attempt to pick up
				if player.pickup_item(child.item_data):
					child.queue_free()
				break
				
		if new_cell_type == CellType.PIT:
			var damage_amount = _fall_damage()
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("落とし穴に落ちて %d のダメージを受けた！" % damage_amount, Color(0.9, 0.2, 0.2))
			if player.has_method("play_fall_sound"):
				player.play_fall_sound()
			player.take_damage(damage_amount, null, ["normal"])
			
			if is_instance_valid(player) and player.hp > 0:
				_fall_to_floor_below()

		_calculate_fov()
		_draw_map()
	
	# Swimmer Speed Bonus: If Swimmer class (4) + swimming item + on water, grant bonus action
	if character == player:
		if new_cell_type == CellType.WATER:
			var gs = get_node_or_null("/root/GameState")
			# Class 4 = Swimmer
			# Check water_step_cooldown to prevent infinite turns
			if gs and gs.player_class == 4 and player.is_using_swim_gear():
				if not _swimmer_cooldown:
					# Grant bonus action
					player.bonus_action_available = true
					if has_node("/root/LogUI"):
						pass # Log handled in _end_turn
				else:
					pass # Cooldown active
	
	# 影の行動記録（移動）。氷で滑った分は同じ行動の一部なので記録しない。
	if shadow_clone_manager and not _is_ice_sliding:
		shadow_clone_manager.record(character, {"type": "move", "dir": Vector2i(direction)})

	# 氷の上に乗ったら、同じ方向へもう1マス滑る（追加のターン消費なし）
	if character == player and not _is_ice_sliding and new_cell_type == CellType.ICE and is_instance_valid(player) and player.hp > 0:
		await _try_ice_slide(target_grid_pos, Vector2i(direction))

	if character == player: player.set_pending_action("move")
	return true

# 滑った先に入れるか。壁・扉・水・溶岩・穴・他のキャラクターがあれば氷の上で止まる。
func _can_ice_slide_to(from: Vector2i, to: Vector2i) -> bool:
	if not _is_grid_in_bounds(to) or not can_step_height(from, to):
		return false
	var cell = _map_data[to.x][to.y]
	if cell in [CellType.DOOR_CLOSED, CellType.DOOR_LOCKED]:
		return false
	if not MapController._can_path_through(cell, _frozen_tiles.has(to), false, false):
		return false
	for child in get_tree().get_nodes_in_group("entities"):
		if child == player or not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not (child is Node2D) or child.is_in_group("items"):
			continue
		var child_center = child.position + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0)
		if Vector2i(int(child_center.x / TILE_SIZE), int(child_center.y / TILE_SIZE)) == to:
			return false
	return true

func _try_ice_slide(from: Vector2i, dir: Vector2i) -> void:
	if dir == Vector2i.ZERO or ("is_flying" in player and player.is_flying):
		return
	if not _can_ice_slide_to(from, from + dir):
		return
	_is_ice_sliding = true
	_ice_slide_origin = from
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("氷の上で滑った！", Color(0.62, 0.84, 0.95))
	await _try_move_character(player, Vector2(dir))
	_is_ice_sliding = false

func _process(delta):
	_update_height_camera(delta)
	_prepare_next_area()
	# Tooltip Logic
	_update_tooltip()

	if _auto_move_cooldown > 0.0:
		_auto_move_cooldown -= delta

	if PlayerUi and player:
		PlayerUi.update_hp(player.hp, player.max_hp)
		PlayerUi.update_level(player.level)
		PlayerUi.update_gold(player.gold)
		PlayerUi.update_exp(player.exp, player.exp_to_next_level)
		PlayerUi.update_hunger(player.hunger, player.max_hunger)
		PlayerUi.update_drowsiness(player.drowsiness, player.Drowsiness.LIMIT, player.Drowsiness.band(player))
		PlayerUi.update_turns(player.turn_counter)
		_condition_refresh -= delta
		if _condition_refresh <= 0.0:
			_condition_refresh = 0.1
			PlayerUi.update_conditions(Conditions.list(player, self))
			if campaign: campaign.refresh_requests()
	
	# 保留中のクリック移動を開始する
	_drain_pending_path_target()

	if _is_auto_moving and _current_game_state == TurnPhase.PLAYER_TURN:
		_continue_auto_move()
	
	if _is_path_following and _current_game_state == TurnPhase.PLAYER_TURN:
		_continue_path_following()

	if _is_auto_exploring and _current_game_state == TurnPhase.PLAYER_TURN:
		_continue_auto_explore()
	
	if _is_resting and _current_game_state == TurnPhase.PLAYER_TURN:
		_continue_rest()

	if travel.walking and _current_game_state == TurnPhase.PLAYER_TURN:
		travel.step(delta)

func _update_tooltip():
	if not GameUI: return
	
	var grid_pos: Vector2i
	if target_manager and target_manager.is_active():
		grid_pos = target_manager.keyboard_target_grid
		
		# Set GameUI tooltip position override
		var global_pos = target_manager.get_target_pos_global()
		var screen_pos = get_global_transform_with_canvas() * global_pos
		GameUI.tooltip_override_position = screen_pos
	else:
		if GameUI.is_visible or GameUI.is_skill_visible:
			GameUI.hide_tooltip()
			return
		var mouse_pos = get_global_mouse_position()
		grid_pos = tile_map.local_to_map(mouse_pos)
		GameUI.tooltip_override_position = null

	if _is_on_world_map:
		if _is_grid_in_bounds(grid_pos): GameUI.show_tooltip(_world_cell_tooltip(grid_pos))
		else: GameUI.hide_tooltip()
		return

	# Check if tile matches any entity
	# Only if visible or explored? Typically only if visible in FOV.
	
	# Note: vector equality search in arrays can be slow if many entities,
	# but for < 100 entities it's fine.
	
	var tooltip_text = ""
	
	# Check Enemies, Allies, NPCs (avoiding duplicates)
	var targets = []
	for g in ["enemies", "allies", "npcs"]:
		for node in get_tree().get_nodes_in_group(g):
			if is_instance_valid(node) and not targets.has(node):
				targets.append(node)
				
	for child in targets:
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not (child is Node2D):
			continue
		if not _can_player_recognize_entity(child): continue
		var ent_grid = tile_map.local_to_map(child.position)
		if ent_grid == grid_pos:
			var name_str = child.name
			if "enemy_name" in child: name_str = child.enemy_name
			
			var hp_str = ""
			if "hp" in child and "max_hp" in child: # If max hp known
				hp_str = "HP: %d/%d" % [child.hp, child.max_hp]
			elif "hp" in child:
				hp_str = "HP: %d" % child.hp
				
			var status = ""
			var conditions = Conditions.of_creature(child, self)
			if not conditions.is_empty():
				status = " [%s]" % "・".join(conditions.map(func(c): return c.name))
				
			var weak_str = ""
			var resist_str = ""
			if "weaknesses" in child and child.weaknesses.size() > 0:
				weak_str = "\n弱点: " + ", ".join(child.weaknesses)
			if "resistances" in child and child.resistances.size() > 0:
				resist_str = "\n耐性: " + ", ".join(child.resistances)

			if "warden" in child and SealWardens.is_one(child):
				resist_str += "\n" + SealWardens.NATURE[SealWardens.branch_of(child)]

			var npc_debug_str = ""
			var is_npc_character = child.is_in_group("npcs") \
				or child.is_in_group("allies") \
				or ("is_hostile_to_player_only" in child and child.is_hostile_to_player_only)
			if input_handler and input_handler.debug_mode and is_npc_character:
				npc_debug_str = "\n[DEBUG] 好感度: %d / 恐怖: %d" % [
					child.affection if "affection" in child else 0,
					child.fear if "fear" in child else 0
				]
			
			tooltip_text = "%s\n%s%s%s%s%s" % [name_str, hp_str, status, weak_str, resist_str, npc_debug_str]
			# 日本語表記に変換
			var t_dict = {"fire":"炎", "ice":"氷", "electric":"雷", "water":"水", "blunt":"打撃", "pierce":"刺突", "magic":"魔法"}
			for en_key in t_dict.keys():
				tooltip_text = tooltip_text.replace(en_key, t_dict[en_key])
			if not child.is_in_group("allies") and Habits.describe(child) != "": tooltip_text += "\n" + Habits.describe(child)
			if Epithets.is_titled(child): tooltip_text += "\n" + Epithets.describe(child)
			if "growth" in child and Evolution.describe(child, self) != "": tooltip_text += "\n" + Evolution.describe(child, self)
			if "enemy_id" in child and child.enemy_id == FallenHeroes.ID: tooltip_text += "\n" + FallenHeroes.describe_risen(child)
			if campaign and campaign.open_sky.is_abed(child): tooltip_text += "\n眠っている（話しかけると起きるが、少し機嫌を損ねる）"
			if "enemy_id" in child and TrialMonsters.is_one(child): tooltip_text += "\n" + TrialMonsters.describe(child)
			if "enemy_id" in child and child.enemy_id == TurnbackStatue.ID: tooltip_text += "\n" + TurnbackStatue.describe(child)
			if "enemy_id" in child and child.enemy_id == Mimic.ID and Mimic.prize(child): tooltip_text += "\n倒すと %s を落とす" % Mimic.prize(child).name
			if "enemy_id" in child and child.enemy_id == "candle_eater":
				tooltip_text += "\n火・松明を食べる：蓄火 %d/3（攻撃＋%d）\n死亡時：%s" % [child.flame_charge, child.flame_charge * 2, "残り火なし" if child.flame_charge == 0 else "周囲%dマスに残り火" % (2 if child.flame_charge == 3 else 1)]
			break
	
	# Check Items if no enemy found
	if tooltip_text == "":
		for child in get_tree().get_nodes_in_group("items"):
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if not (child is Node2D):
				continue
			# visible check? Items might be visible if in memory?
			# Usually we assume items are visible if rendered.
			if not child.visible: continue
			
			var item_grid = tile_map.local_to_map(child.position)
			if item_grid == grid_pos:
				if "item_data" in child:
					tooltip_text = child.item_data.name
					if VillageLife.is_owned(child.item_data):
						tooltip_text += "（%sの持ち物）" % VillageLife.owner_name_of(child.item_data)
					tooltip_text += _restore_line(child.item_data)
					break

	if tooltip_text == "":
		for fake in Mimic.hidden_in(self):
			if fake.visible and tile_map.local_to_map(fake.position) == grid_pos: tooltip_text = Mimic.false_name(Mimic.prize(fake)) + _restore_line(Mimic.prize(fake)) # or the missing line would give it away

	if tooltip_text == "" and corpse_manager:
		for corpse in corpse_manager.corpses:
			if corpse.death_grid == grid_pos and corpse.visible:
				tooltip_text = corpse_manager.describe(corpse)
				break

	if world_objects:
		var object_here = world_objects.object_at(grid_pos)
		if object_here and object_here.visible:
			if tooltip_text == "": tooltip_text = world_objects.describe(object_here)
			elif WorldObjectDefs.is_fixed(object_here.get_kind()): tooltip_text += "\n" + world_objects.describe(object_here) # the warden may lie in its gate

	if tooltip_text == "" and terrain_features and _is_grid_in_bounds(grid_pos) and _explored_tiles[grid_pos.x][grid_pos.y]:
		tooltip_text = terrain_features.describe(grid_pos)

	# Check stairs if no entity or item found
	if tooltip_text == "" and _is_grid_in_bounds(grid_pos):
		if _explored_tiles[grid_pos.x][grid_pos.y]:
			var cell_type = _map_data[grid_pos.x][grid_pos.y]
			if _is_stairs_cell(cell_type):
				tooltip_text = _get_stairs_tooltip(cell_type)
			else:
				# Show terrain info for non-stairs tiles
				tooltip_text = Doors.describe(self, grid_pos) if Doors.is_door(cell_type) else _get_terrain_tooltip(cell_type)
			if ElevationMap.ENABLED and tooltip_text != "" and not _is_on_world_map:
				if cell_type in [CellType.WATER, CellType.ICE]:
					tooltip_text += "\n底の高さ: %d / 水面: %.2f" % [get_tile_height(grid_pos), get_surface_height(grid_pos)]
				else:
					tooltip_text += "\n高さ: %s" % ["低地 (0)", "通常 (1)", "高地 (2)"][get_tile_height(grid_pos)]
	
	if campaign and not _is_on_world_map and _is_grid_in_bounds(grid_pos) and _explored_tiles[grid_pos.x][grid_pos.y]:
		var light_here = campaign.lamps.describe(grid_pos)
		if light_here != "": tooltip_text += ("\n" if tooltip_text != "" else "") + light_here

	if target_manager and target_manager.is_attack_targeting():
		if tooltip_text == "": tooltip_text = "照準"
		tooltip_text += "\n%s：%d / %dマス" % [
			"射程外・届きません" if target_manager.is_target_out_of_range() else "射程内",
			target_manager.get_target_distance(), target_manager.targeting_range
		]
	if tooltip_text != "":
		GameUI.show_tooltip(tooltip_text)
	else:
		GameUI.hide_tooltip()

func _continue_auto_move():
	var action_floor_epoch = _floor_epoch
	if _auto_move_cooldown > 0.0: return
	if _is_processing_action: return

	# Wait for animation to finish before moving input
	if player and ("is_moving" in player and player.is_moving):
		return
		
	_is_processing_action = true

	# Stop if enemies are visible
	var enemies_in_view = _get_enemies_of_concern()
	if enemies_in_view.size() > 0:
		_is_auto_moving = false
		_is_processing_action = false
		print("Auto-move stopped: Enemy in sight")
		_log_path_stopped("敵を発見したため移動を停止しました。")
		return

	# 2. Check if the NEXT tile has a different environment
	var current_grid = tile_map.local_to_map(player.position)
	var next_grid = current_grid + Vector2i(_auto_move_direction)
	
	if _is_walkable(next_grid) and not InLava.holds(self, player):
		# 1. Terrain Type Change Check (Water edge, etc.)
		var current_cell_type = _map_data[current_grid.x][current_grid.y]
		var next_cell_type = _map_data[next_grid.x][next_grid.y]
		
		if current_cell_type != next_cell_type:
			_is_auto_moving = false
			_is_processing_action = false
			print("Auto-move stopped: Terrain changed")
			_log_path_stopped("地形が変わるため移動を停止しました。")
			return

		# 2. Walkable Mask Check (Restore past condition: Corners, Intersections)
		var next_mask = _get_walkable_mask(next_grid)
		if next_mask != _auto_move_initial_mask:
			_is_auto_moving = false
			_is_processing_action = false
			print("Auto-move stopped: Environment changed (Mask)")
			_log_path_stopped("曲がり角・分岐のため移動を停止しました。")
			return

	var moved = await _try_move_character(player, _auto_move_direction)
	if not moved:
		_is_auto_moving = false
		_is_processing_action = false
		print("Auto-move stopped: Blocked")
		_log_path_stopped("進路が塞がれたため移動を停止しました。")
		return
	
	# 3. Stop if we stepped on something interesting
	var new_grid = tile_map.local_to_map(player.position)
	var cell = _map_data[new_grid.x][new_grid.y]
	if cell == CellType.LAVA:
		_is_auto_moving = false # no running on through it
	if _is_stairs_cell(cell):
		_is_auto_moving = false
		_is_processing_action = false
		print("Auto-move stopped: Reached stairs")
		_log_path_stopped("階段に到着しました。")
		return
		
	# Check for items at new position
	for child in get_tree().get_nodes_in_group("items"):
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if not (child is Node2D):
			continue
		if tile_map.local_to_map(child.position) == new_grid:
			_is_auto_moving = false
			_is_processing_action = false
			print("Auto-move stopped: Found item")
			_log_path_stopped("足元にアイテムがあります。")
			break

	await _end_player_turn(action_floor_epoch)
	_auto_move_cooldown = AUTO_MOVE_DELAY
	_is_processing_action = false



func _is_walkable(grid_pos: Vector2i, can_swim: bool = false) -> bool:
	if grid_pos.x < 0 or grid_pos.x >= MAP_WIDTH or grid_pos.y < 0 or grid_pos.y >= MAP_HEIGHT:
		return false
	if _is_on_world_map:
		var cell = _world_map_data[grid_pos.x][grid_pos.y]
		return cell != WorldCell.SEA and cell != WorldCell.MOUNTAIN
		
	var cell = _map_data[grid_pos.x][grid_pos.y]
	# DOOR_CLOSED is now walkable for auto-move (will be opened automatically)
	# DOOR_LOCKED is not walkable (requires lock picking)
	# ICE is walkable (frozen water)
	if cell in [CellType.WALL, CellType.WOOD_WALL, CellType.FURNITURE] or cell == CellType.DOOR_LOCKED or cell == CellType.LAVA or cell == CellType.PIT:
		return false
	if cell == CellType.WATER and not _frozen_tiles.has(grid_pos) and not can_swim:
		return false
	return true

func _calculate_lockpick_chance(dex: int) -> int:
	# Calculate lockpick success chance based on DEX
	# Base chance: 20%
	# Each point of DEX above 10 adds 5%
	# Each point of DEX below 10 subtracts 5%
	# Cap between 5% and 95%
	var base_chance = 20
	var dex_modifier = (dex - 10) * 5
	var chance = base_chance + dex_modifier
	return clamp(chance, 5, 95)

func _continue_path_following():
	var action_floor_epoch = _floor_epoch
	if _auto_move_cooldown > 0.0: return
	if _is_processing_action: return
	
	if player and ("is_moving" in player and player.is_moving):
		return
	
	if _path_index >= _current_path.size():
		_stop_path_following_state()
		return

	_is_processing_action = true
	# 実行中にキャンセル・移動先変更されたら、この経路の後処理をしない
	var path_gen = _path_generation

	# Stop if new enemies are visible compared to start of path
	var enemies_in_view = _get_enemies_of_concern()
	# Filter out invisible enemies (just in case _get_visible_enemies doesn't check .visible property?)
	# Whatever _get_visible_enemies returns should be trusted if implemented correctly.
	if _path_stop_on_new_enemy and enemies_in_view.size() > _enemies_at_path_start:
		_stop_path_following_state()
		_is_processing_action = false
		print("Path following stopped: New enemy in sight")
		_log_path_stopped("敵を発見したため移動を停止しました。")
		return

	var current_grid = tile_map.local_to_map(player.position)
	var slid_from = _ice_slide_origin
	_ice_slide_origin = Vector2i(-1, -1)

	# Advance past every waypoint reached; ice can carry the player more than one.
	var reached = _current_path.find(current_grid, _path_index)
	if reached >= 0:
		_path_index = reached + 1
	elif _path_index > 0 and _path_index < _current_path.size() and current_grid != Vector2i(_current_path[_path_index - 1]):
		# Slid off the planned route.
		var goal_grid = Vector2i(_current_path[_current_path.size() - 1])
		if slid_from == goal_grid:
			_stop_path_following_state()
			_is_processing_action = false
			_log_path_stopped("氷で滑って目的地を通り過ぎました。")
			return
		_path_ice_reroutes += 1
		var rerouted: Array = _get_click_move_path(current_grid, goal_grid) if _path_ice_reroutes <= 8 else []
		if rerouted.size() <= 1:
			_stop_path_following_state()
			_is_processing_action = false
			_log_path_stopped("氷で滑って目的地に止まれません。")
			return
		_current_path = rerouted
		_path_index = 1
		
	if _path_index >= _current_path.size():
		_stop_path_following_state()
		_is_processing_action = false
		return

	var next_grid = Vector2i(_current_path[_path_index])
	var diff = next_grid - current_grid
	
	# If the AStar path has a gap or we drifted out of sync, immediately rebuild to avoid wall clipping
	if abs(diff.x) > 1 or abs(diff.y) > 1:
		var goal_grid = Vector2i(_current_path[_current_path.size() - 1])
		var rebuilt: Array = _get_click_move_path(current_grid, goal_grid)
		if rebuilt.size() > 1:
			_current_path = rebuilt
			_path_index = 1
			next_grid = Vector2i(_current_path[_path_index])
			diff = next_grid - current_grid
		else:
			_stop_path_following_state()
			_is_processing_action = false
			print("Path following stopped: Invalid gap")
			_log_path_stopped("経路が不正なため移動を停止しました。")
			return
			
	var direction = Vector2(diff)
	
	var hp_before = player.hp if player else 0
	
	# Try move
	var moved = await _try_move_character(player, direction)

	if path_gen != _path_generation:
		# 移動先が変更された/キャンセルされた:移動が済んでいればターンのみ消費して新しい経路を優先する
		if moved:
			await _end_player_turn(action_floor_epoch)
		_is_processing_action = false
		return

	var end_grid = tile_map.local_to_map(player.position)

	if moved:
		# 扉を開けた等、その場で消費したターンは前進しないが経路は継続する。
		# 経路上に敵が残って攻撃した場合のみ停止する。
		if current_grid == end_grid and not _path_continue_after_attack and _has_hostile_on_tile(next_grid):
			_stop_path_following_state()
			_log_path_stopped("敵が経路上にいるため移動を停止しました。")

		await _end_player_turn(action_floor_epoch)

		if path_gen != _path_generation:
			_is_processing_action = false
			return
		if player and player.hp < hp_before:
			_stop_path_following_state()
			_is_processing_action = false
			_log_path_stopped("ダメージを受けたため自動移動を停止しました。")
			return
	else:
		# Blocked - recalculate path if we're doing a long distance auto movement
		var goal_grid = Vector2i(_current_path[_current_path.size() - 1])

		var rebuilt: Array = _get_click_move_path(current_grid, goal_grid)
		if rebuilt.size() > 1 and Vector2i(rebuilt[1]) != current_grid + Vector2i(direction):
			# Found an alternative route to avoid dynamic obstacle
			_current_path = rebuilt
			_path_index = 1 # Start towards new first step
			await _end_player_turn(action_floor_epoch) # Costs a turn to recalculate / wait
			if path_gen != _path_generation:
				_is_processing_action = false
				return
			if player and player.hp < hp_before:
				_stop_path_following_state()
				_is_processing_action = false
				_log_path_stopped("ダメージを受けたため自動移動を停止しました。")
				return
		else:
			_stop_path_following_state()
			_is_processing_action = false
			print("Path following stopped: Blocked permanently")
			_log_path_stopped("進路が塞がれたため移動を停止しました。")
	
	_auto_move_cooldown = AUTO_MOVE_DELAY
	_is_processing_action = false

func _start_auto_explore():
	if _current_game_state != TurnPhase.PLAYER_TURN:
		return
	if _is_processing_action:
		return

	# Keep only one auto-action mode active at a time.
	_is_auto_moving = false
	_is_path_following = false
	_current_path.clear()
	_path_continue_after_attack = false
	_is_resting = false

	var enemies_in_view = _get_enemies_of_concern()
	if enemies_in_view.size() > 0:
		var log_ui0 = get_tree().root.get_node_or_null("LogUI")
		if log_ui0 and log_ui0.has_method("add_log"):
			log_ui0.add_log("敵が見えている。自動探索はできない。", Color(1.0, 0.6, 0.3))
		return
	if _held_up_by_lava("探索できない"): return

	var start_grid = tile_map.local_to_map(player.position)
	_auto_explore_path = _find_auto_explore_target_path(start_grid)
	if _auto_explore_path.size() <= 1:
		var log_ui1 = get_tree().root.get_node_or_null("LogUI")
		if log_ui1 and log_ui1.has_method("add_log"):
			log_ui1.add_log("探索可能な未探索エリアが見つかりません。", Color(0.8, 0.8, 0.8))
		return

	_auto_explore_index = 1
	_is_auto_exploring = true
	var log_ui2 = get_tree().root.get_node_or_null("LogUI")
	if log_ui2 and log_ui2.has_method("add_log"):
		log_ui2.add_log("自動探索を開始します。", Color(0.7, 0.9, 1.0))

	_continue_auto_explore()

func _stop_auto_explore(reason: String = ""):
	var was_running = _is_auto_exploring
	_is_auto_exploring = false
	_auto_explore_path.clear()
	_auto_explore_index = 0
	if was_running and is_instance_valid(player):
		GridVisualMotion.reset(player)
	if was_running and reason != "":
		if has_node("ActionPreview"):
			get_node("ActionPreview").show_notice(reason)
		var log_ui = get_tree().root.get_node_or_null("LogUI")
		if log_ui and log_ui.has_method("add_log"):
			log_ui.add_log(reason, Color(1.0, 0.8, 0.4))

func _continue_auto_explore():
	var action_floor_epoch = _floor_epoch
	if not _is_auto_exploring:
		return
	if _auto_move_cooldown > 0.0:
		return
	if _current_game_state != TurnPhase.PLAYER_TURN:
		return
	if _is_processing_action:
		return
	if player and ("is_moving" in player and player.is_moving):
		return

	_is_processing_action = true

	var enemies_in_view = _get_enemies_of_concern()
	if enemies_in_view.size() > 0:
		_stop_auto_explore("敵を発見したため自動探索を停止しました。")
		_is_processing_action = false
		return

	var current_grid = tile_map.local_to_map(player.position)

	# Rebuild path when exhausted or when position got out-of-sync.
	var need_repath = _auto_explore_path.is_empty() or _auto_explore_index >= _auto_explore_path.size()
	if not need_repath and _auto_explore_index > 0:
		var expected_grid = Vector2i(_auto_explore_path[_auto_explore_index - 1])
		need_repath = expected_grid != current_grid

	if need_repath:
		_auto_explore_path = _find_auto_explore_target_path(current_grid)
		if _auto_explore_path.size() <= 1:
			_stop_auto_explore("未探索エリアの探索を完了しました。")
			_is_processing_action = false
			return
		_auto_explore_index = 1

	var next_grid = Vector2i(_auto_explore_path[_auto_explore_index])
	var direction = Vector2(next_grid - current_grid)
	var hp_before = player.hp

	var moved = await _try_move_character(player, direction)
	if not moved:
		# Dynamic obstacle (entity) etc. Retry from current position next frame.
		_auto_explore_path = _find_auto_explore_target_path(current_grid)
		_auto_explore_index = 1
		if _auto_explore_path.size() <= 1:
			_stop_auto_explore("未探索エリアへの経路が見つからないため停止しました。")
		_auto_move_cooldown = AUTO_MOVE_DELAY
		_is_processing_action = false
		return

	var start_grid = current_grid
	var end_grid = tile_map.local_to_map(player.position)
	var attacked_in_place = start_grid == end_grid
	if not attacked_in_place:
		_auto_explore_index += 1

	# Auto-pickup items at feet
	_auto_pickup_items_at_feet()

	await _end_player_turn(action_floor_epoch)

	if player.hp < hp_before:
		_stop_auto_explore("ダメージを受けたため自動探索を停止しました。")
	elif attacked_in_place:
		_stop_auto_explore("会敵したため自動探索を停止しました。")
	elif _get_enemies_of_concern().size() > 0:
		_stop_auto_explore("敵を発見したため自動探索を停止しました。")

	_auto_move_cooldown = AUTO_MOVE_DELAY
	_is_processing_action = false

func _auto_pickup_items_at_feet():
	if not player: return
	var player_grid = tile_map.local_to_map(player.position)
	for wi in get_tree().get_nodes_in_group("items"):
		if is_instance_valid(wi) and not wi.is_queued_for_deletion() and wi is Node2D:
			if tile_map.local_to_map(wi.position + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0)) == player_grid:
				if "item_data" in wi and wi.item_data:
					if wi.item_data.auto_pickup_ignored:
						continue
					if player.pickup_item(wi.item_data):
						wi.queue_free()

func _is_auto_explore_walkable(grid_pos: Vector2i) -> bool:
	if grid_pos.x < 0 or grid_pos.x >= MAP_WIDTH or grid_pos.y < 0 or grid_pos.y >= MAP_HEIGHT:
		return false
	var cell = _map_data[grid_pos.x][grid_pos.y]
	if cell in [CellType.WALL, CellType.WOOD_WALL] or cell == CellType.DOOR_LOCKED or cell == CellType.LAVA or cell == CellType.PIT or cell == CellType.TREE or cell == CellType.TREE_FRUIT or cell == CellType.ROCK or cell == CellType.FURNITURE:
		return false
	# DOOR_CLOSED is now walkable for auto-explore (will be opened automatically)
	# ICE is walkable (frozen water)
	# WATER is walkable only if frozen (never walk in unfrozen water during auto-explore even if player can swim)
	if cell == CellType.WATER and not _frozen_tiles.has(grid_pos):
		return false

	# Avoid burning tiles for auto-explore if the player is not fire immune
	if _burning_grass.has(grid_pos):
		if not _is_fire_immune(player):
			return false

	# Avoid revealed traps
	if _traps.has(grid_pos) and _traps[grid_pos].get("is_revealed", false):
		return false

	return true

func _find_auto_explore_target_path(start_grid: Vector2i) -> Array:
	var item_path = _find_path_to_nearest_visible_item(start_grid)
	if item_path.size() > 1:
		return item_path
	return _find_path_to_nearest_unexplored(start_grid)

func _find_path_to_nearest_visible_item(start_grid: Vector2i) -> Array:
	if not _is_auto_explore_walkable(start_grid):
		return []
	var best_path: Array = []
	for item in get_tree().get_nodes_in_group("items") + Mimic.hidden_in(self):
		if not is_instance_valid(item) or item.is_queued_for_deletion():
			continue
		if not (item is Node2D):
			continue
		if "item_data" in item and item.item_data and item.item_data.auto_pickup_ignored:
			continue
		# Match movement pickup: older placements include a -4px visual offset.
		var item_grid = tile_map.local_to_map(item.position + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0))
		if not _is_grid_in_bounds(item_grid):
			continue
		if visibility_manager and not visibility_manager.explored_tiles[item_grid.x][item_grid.y]:
			continue
		if not _is_auto_explore_walkable(item_grid):
			continue
		var path: Array = Array(_astar_grid.get_id_path(start_grid, item_grid))
		if path.size() <= 1:
			continue
		if best_path.is_empty() or path.size() < best_path.size():
			best_path = path
	return best_path

func _is_stairs_cell(cell_type: int) -> bool:
	return cell_type == CellType.STAIRS or cell_type == CellType.STAIRS_BLUE or cell_type == CellType.STAIRS_GREEN or cell_type == CellType.STAIRS_RED or cell_type == CellType.STAIRS_PURPLE or cell_type == CellType.STAIRS_GOLD

func _is_grid_in_bounds(grid_pos: Vector2i) -> bool:
	return grid_pos.x >= 0 and grid_pos.x < MAP_WIDTH and grid_pos.y >= 0 and grid_pos.y < MAP_HEIGHT

func _restore_line(item: BaseItem) -> String:
	if item.charge_text() != "": return "\n残り：" + item.charge_text()
	return "\n回復：" + item.restore_text() if item.restore_text() != "" else ""

func _get_stairs_tooltip(cell_type: int) -> String:
	if current_floor == 0:
		var branch = _dungeon_behind(cell_type)
		return "%sの入口\n%s" % [MapDefinitions.dungeon_name(branch), DungeonSites.ABOUT.get(branch, "")]
	if cell_type == CellType.STAIRS_GOLD:
		return "出口\n地上へ戻ります。"
	return ("上り階段\n%s へ登ります。" if in_tower() else "下り階段\n%s へ降ります。") % MapDefinitions.floor_label(current_floor + 1, _current_branch)

func _world_cell_tooltip(cell: Vector2i) -> String: return _world_cell_about(cell) + (campaign.hordes.tooltip(cell) if campaign else "") + travel.tooltip(cell)

func _world_cell_about(cell: Vector2i) -> String:
	if cell == _starting_village_pos: return "見上げの里\n%sの入口があります。" % MapDefinitions.dungeon_name(10)
	if _world_map_data[cell.x][cell.y] == WorldCell.DUNGEON:
		var branch = dungeon_at(cell)
		return "%sの入口\n%s" % [MapDefinitions.dungeon_name(branch), DungeonSites.ABOUT.get(branch, "")]
	return BiomeDefinitions.get_biome_name(_world_map_data[cell.x][cell.y])

func _get_terrain_tooltip(cell_type: int) -> String:
	match cell_type:
		CellType.WOOD_WALL:
			return "木製の壁\n炎で燃え、5ターン後に床になります。"
		CellType.WALL:
			return "壁\n通過できません。"
		CellType.FLOOR:
			return "床\n通常の地面です。"
		CellType.WATER:
			return "水\n泳がないと通過できません。\n水棲の敵が出現します。"
		CellType.GRASS:
			return "草むら\n敵に見つかりにくくなります。\n一部の敵は草むらで強化されます。\n炎で燃え、5ターン後に地面になります。"
		CellType.ICE:
			return "氷\n凍った地面です。\n乗ると同じ方向へもう1マス滑ります。"
		CellType.LAVA:
			return "溶岩\n歩いては入れません。\n突き飛ばされて落ちると、大きなダメージを受けて燃え上がります。\n動いて陸に上がるまで、中にいるターンごとに炎のダメージを受けます。\n敵を突き落とすこともできます。"
		CellType.ASH:
			return "街道\n舗装された道路です。\n通常の移動が可能です。"
		CellType.VOLCANIC_ASH:
			return "火山灰の道\n火山灰で覆われた道路です。\n通常の移動が可能です。"
		CellType.PLANK_FLOOR:
			return "板張りの床\n家屋の床です。"
		CellType.FURNITURE:
			return "家具\n通過できません。向こうは見え、矢や魔法も通ります。"
		CellType.CRYSTAL_FLOOR:
			return "結晶床\n上にいる者への魔法や、火・氷・雷・水などの力を、放った側へ跳ね返します。敵も味方も同じです。\n殴打や矢、投げた物は防げません。\n自分が乗ると毎ターンMPが1回復し、攻撃魔法の威力が1.5倍になります。"
		CellType.PIT:
			return "穴\n落ちるとダメージを受け、下の階に出ます。物を落とすと下の階に落ちます。\n飛行能力がないと通過できません。"
		CellType.TREE:
			return "木\n通過できません。\n果実がなることがあります。\n炎で燃え、8ターン後に地面になります。"
		CellType.TREE_FRUIT:
			return "果実のなる木\n通過できません。\n果実を取ると回復できます。\n炎で燃え、8ターン後に地面になります。"
		CellType.ROCK:
			return "岩\n通過できません。\n破壊することはできません。"
	return ""

# `up`: look for the stairs up instead of down. Known traps are walked around.
func _find_path_to_nearest_stairs(start_grid: Vector2i, up := false, avoid_traps := true) -> Array:
	if start_grid.x < 0 or start_grid.x >= MAP_WIDTH or start_grid.y < 0 or start_grid.y >= MAP_HEIGHT:
		return []

	var can_swim = player and player.can_swim
	
	var dirs = [
		Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT,
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)
	]
	
	var queue: Array = [start_grid]
	var visited := {}
	var came_from := {}
	visited[start_grid] = true

	var target_stairs = null

	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()

		var here = _map_data[current.x][current.y]
		if here == CellType.STAIRS_UP if up else _is_stairs_cell(here):
			target_stairs = current
			break

		for dir in dirs:
			var nxt = current + dir
			if visited.has(nxt):
				continue
				
			if nxt.x < 0 or nxt.x >= MAP_WIDTH or nxt.y < 0 or nxt.y >= MAP_HEIGHT:
				continue
				
			if not _explored_tiles[nxt.x][nxt.y]:
				continue
				
			var cell = _map_data[nxt.x][nxt.y]
			# E-key Auto-move pathfinder should never route through water tiles (even if the player has can_swim)
			# DOOR_OPEN is treated as floor. DOOR_CLOSED is now walkable (will be opened automatically).
			# DOOR_LOCKED is not walkable (requires lock picking).
			# ICE is walkable (frozen water).
			var is_walkable = (cell == CellType.FLOOR or cell == CellType.STAIRS or cell == CellType.STAIRS_UP or cell == CellType.GRASS or cell == CellType.ASH or cell == CellType.VOLCANIC_ASH or cell == CellType.CRYSTAL_FLOOR or cell == CellType.PLANK_FLOOR or cell == CellType.STAIRS_BLUE or cell == CellType.STAIRS_GREEN or cell == CellType.STAIRS_RED or cell == CellType.STAIRS_PURPLE or cell == CellType.STAIRS_GOLD or cell == CellType.DOOR_OPEN or cell == CellType.DOOR_CLOSED or cell == CellType.ICE or _frozen_tiles.has(nxt))
			
			if not is_walkable:
				continue
			if avoid_traps and _is_revealed_trap(nxt):
				continue

			# Diagonal check (prevent clipping corners of walls)
			if abs(dir.x) == 1 and abs(dir.y) == 1:
				var neighbor_x = _map_data[current.x + dir.x][current.y]
				var neighbor_y = _map_data[current.x][current.y + dir.y]
				if neighbor_x in [CellType.WALL, CellType.WOOD_WALL] or neighbor_y in [CellType.WALL, CellType.WOOD_WALL]:
					continue

			if not can_step_height(current, nxt):
				continue
			visited[nxt] = true
			came_from[nxt] = current
			queue.push_back(nxt)

	if target_stairs != null:
		return _reconstruct_grid_path(came_from, start_grid, target_stairs)

	return []

func _count_explored_tiles() -> int:
	var count = 0
	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			if _explored_tiles[x][y]:
				count += 1
	return count

# Z walks to the nearest known stairs down, Shift+Z (`up`) to the stairs up.
func _start_auto_move_to_stairs(up := false):
	if _current_game_state != TurnPhase.PLAYER_TURN:
		return
	if _is_processing_action:
		return

	# Keep only one auto-action mode active at a time.
	_is_auto_moving = false
	_is_path_following = false
	_current_path.clear()
	_path_continue_after_attack = false
	_is_resting = false
	_stop_auto_explore()

	var enemies_in_view = _get_enemies_of_concern()
	if enemies_in_view.size() > 0:
		var log_ui0 = get_tree().root.get_node_or_null("LogUI")
		if log_ui0 and log_ui0.has_method("add_log"):
			log_ui0.add_log("敵が見えているので、階段への自動移動をやめた。", Color(1.0, 0.6, 0.3))
		return
	if _held_up_by_lava("先を急げない"): return

	var start_grid = tile_map.local_to_map(player.position)
	var kind = "上り階段" if up != in_tower() else "下り階段"
	if up and current_floor == 0:
		var log_ui_surface = get_tree().root.get_node_or_null("LogUI")
		if log_ui_surface and log_ui_surface.has_method("add_log"):
			log_ui_surface.add_log("地上に上り階段はない。", Color(0.8, 0.8, 0.8))
		return
	var here = _map_data[start_grid.x][start_grid.y]
	if here == CellType.STAIRS_UP if up else _is_stairs_cell(here):
		var log_ui1 = get_tree().root.get_node_or_null("LogUI")
		if log_ui1 and log_ui1.has_method("add_log"):
			log_ui1.add_log("もう階段の上にいる。", Color(0.8, 0.8, 0.8))
		return

	# 経路計算前にパスファインディンググリッドを更新（凍結タイルなどの変更を反映）
	_setup_pathfinding()
	
	var path = _find_path_to_nearest_stairs(start_grid, up)
	if path.size() <= 1:
		var log_ui2 = get_tree().root.get_node_or_null("LogUI")
		if log_ui2 and log_ui2.has_method("add_log"):
			if _find_path_to_nearest_stairs(start_grid, up, false).size() > 1:
				log_ui2.add_log("%sへの道は罠でふさがれている。" % kind, Color(1.0, 0.6, 0.3))
			else:
				log_ui2.add_log("たどり着ける既知の%sがない。" % kind, Color(0.8, 0.8, 0.8))
		return

	_enemies_at_path_start = 0
	_path_ice_reroutes = 0
	_ice_slide_origin = Vector2i(-1, -1)
	_current_path = path
	_path_index = 1
	_path_stop_on_new_enemy = true
	_path_continue_after_attack = false
	_is_path_following = true
	
	# 経路の詳細をログ出力（デバッグ用）
	print("Path to stairs calculated: ")
	for i in range(min(path.size(), 10)):
		print("  [", i, "] ", path[i])
	if path.size() > 10:
		print("  ... and ", path.size() - 10, " more points")

	var log_ui3 = get_tree().root.get_node_or_null("LogUI")
	if log_ui3 and log_ui3.has_method("add_log"):
		var goal = "迷宮の入口" if current_floor == 0 else kind
		if current_floor > 0 and _map_data[path.back().x][path.back().y] == CellType.STAIRS_GOLD: goal = "出口の階段"
		log_ui3.add_log("%sへ向かう（%d歩）" % [goal, path.size() - 1], Color(0.7, 0.9, 1.0))

func _find_path_to_nearest_unexplored(start_grid: Vector2i) -> Array:
	if not _is_auto_explore_walkable(start_grid):
		return []

	var dirs = [
		Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT,
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)
	]
	var queue: Array = [start_grid]
	var visited := {}
	var came_from := {}
	visited[start_grid] = true

	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()

		if current != start_grid and not _explored_tiles[current.x][current.y]:
			return _reconstruct_grid_path(came_from, start_grid, current)

		for dir in dirs:
			var nxt = current + dir
			if visited.has(nxt):
				continue
			if not _is_auto_explore_walkable(nxt):
				continue
			if not can_step_height(current, nxt):
				continue
			visited[nxt] = true
			came_from[nxt] = current
			queue.push_back(nxt)

	return []

func _reconstruct_grid_path(came_from: Dictionary, start: Vector2i, goal: Vector2i) -> Array:
	var path: Array = [goal]
	var cur = goal
	while cur != start:
		if not came_from.has(cur):
			return []
		cur = came_from[cur]
		path.push_front(cur)
	return path

func _held_up_by_lava(what: String) -> bool:
	var why = InLava.refusal(self, what)
	if why != "" and has_node("/root/LogUI"): get_node("/root/LogUI").add_log(why, Color(1.0, 0.6, 0.3))
	return why != ""

func _start_rest():
	# Start resting only if currently player's turn
	if _current_game_state != TurnPhase.PLAYER_TURN:
		return
	
	# Do not start if enemies are already visible
	var enemies_in_view = _get_enemies_of_concern()
	if enemies_in_view.size() > 0:
		var log_ui = get_tree().root.get_node_or_null("LogUI")
		if log_ui and log_ui.has_method("add_log"):
			log_ui.add_log("敵が近くにいるので休憩できない...", Color(1.0, 0.6, 0.3))
		return
	
	if _standing_on_crumbling_floor():
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("足元が崩れかけていて休めない！", Color(0.95, 0.6, 0.35))
		return
	if _held_up_by_lava("休めない"): return
	# Remember which resources we want to recover
	_rest_target_hp = player and player.hp < DeepWound.ceiling(player)
	_rest_target_mp = player and player.mp < player.max_mp
	if player and not _rest_target_hp and not _rest_target_mp and DeepWound.now(player) > 0:
		player.deep_wound_told = false
		DeepWound.tell(player)
		return
	_is_resting = true
	# With nothing to recover one waits for the hour to change.
	_rest_phase = campaign.open_sky.phase() if campaign and player and not _rest_target_hp and not _rest_target_mp else ""
	var log_ui2 = get_tree().root.get_node_or_null("LogUI")
	if log_ui2 and log_ui2.has_method("add_log"):
		log_ui2.add_log("休憩を開始した..." if _rest_phase == "" else "時が移るのを待つことにした。（いま%s。あと約%dターン）" % [campaign.open_sky.hour_text(), campaign.open_sky.turns_to_next_phase()], Color(0.8, 0.9, 1.0))
	
	_continue_rest()

var _rest_phase := ""

func _log_wait_over():
	var log_ui = get_node_or_null("/root/LogUI")
	if log_ui: log_ui.add_log("%sになった。待つのをやめた。" % campaign.open_sky.PHASES[campaign.open_sky.phase()], Color(0.7, 1.0, 0.7))

func _continue_rest():
	var action_floor_epoch = _floor_epoch
	if not _is_resting:
		return
	if _current_game_state != TurnPhase.PLAYER_TURN:
		return
	if _is_processing_action: return
	
	_is_processing_action = true
	
	# Stop if enemies become visible
	var enemies_in_view = _get_enemies_of_concern()
	if enemies_in_view.size() > 0:
		_is_resting = false
		_is_processing_action = false
		var log_ui = get_tree().root.get_node_or_null("LogUI")
		if log_ui and log_ui.has_method("add_log"):
			log_ui.add_log("敵の気配を感じて休憩をやめた。", Color(1.0, 0.6, 0.3))
		return
	
	# Stop based on what we intended to recover at start
	if player:
		var hp_full = player.hp >= DeepWound.ceiling(player)
		var mp_full = player.mp >= player.max_mp
		var should_stop = false
		# 両方減っていた場合: どちらかが満タンになったら停止
		if _rest_target_hp and _rest_target_mp:
			should_stop = hp_full or mp_full
		# 片方だけ減っていた場合: その片方が満タンになるまで続ける
		elif _rest_target_hp:
			should_stop = hp_full
		elif _rest_target_mp:
			should_stop = mp_full
		elif _rest_phase != "" and campaign and campaign.open_sky.phase() != _rest_phase:
			_is_resting = false
			_is_processing_action = false
			_log_wait_over()
			return
		if should_stop:
			_is_resting = false
			_is_processing_action = false
			var log_ui2 = get_tree().root.get_node_or_null("LogUI")
			if log_ui2 and log_ui2.has_method("add_log"):
				log_ui2.add_log("十分に休憩した。", Color(0.7, 1.0, 0.7))
			return
	
	# Stop if hunger is getting dangerous (残り10%以下)
	if player and player.max_hunger > 0:
		var hunger_ratio = float(player.hunger) / float(player.max_hunger)
		if hunger_ratio <= 0.1:
			_is_resting = false
			_is_processing_action = false
			var log_ui3 = get_tree().root.get_node_or_null("LogUI")
			if log_ui3 and log_ui3.has_method("add_log"):
				log_ui3.add_log("お腹が減ってきたので休憩をやめた。", Color(1.0, 0.8, 0.4))
			return
	
	var hp_before = player.hp if player else 0
	
	# Consume one turn as a wait action
	var log_ui4 = get_tree().root.get_node_or_null("LogUI")
	if _rest_phase == "" and log_ui4 and log_ui4.has_method("add_log"):
		log_ui4.add_log("休憩中...", Color(0.6, 0.8, 1.0))
	await _end_player_turn(action_floor_epoch, "wait")
	
	if player and player.hp < hp_before:
		_is_resting = false
		_is_processing_action = false
		var log_ui = get_tree().root.get_node_or_null("LogUI")
		if log_ui and log_ui.has_method("add_log"):
			log_ui.add_log("ダメージを受けたため休憩をやめた。", Color(1.0, 0.8, 0.4))
		return
		
	_is_processing_action = false

func _handle_attack(attacker, defender):
	if attacker == player:
		player.look_toward(tile_map.local_to_map(defender.position))
		player.set_pending_action("attack")
		# 攻撃で敵が倒れたり移動した場合も、元のクリック経路へ前進しない。
		if _is_path_following or travel.walking:
			_has_pending_path_target = false
			_cancel_active_auto_movement()
	# 影の行動記録（近接攻撃）
	if shadow_clone_manager:
		shadow_clone_manager.record(attacker, {"type": "attack", "target_ref": defender})
	if combat_manager:
		await combat_manager.handle_attack(attacker, defender)
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("Error: CombatManager not initialized", Color.RED)
		
	# Spark Slime Water Electrification on attack
	if is_instance_valid(attacker) and "enemy_id" in attacker and attacker.enemy_id == "spark_slime":
		var att_grid = tile_map.local_to_map(attacker.position)
		if _is_wet_tile(att_grid):
			_electrify_water(att_grid)

func _spawn_enemies():
	enemy_manager.spawn_enemies_for_floor(current_floor, _current_branch, _rooms)

var _is_butchering = false

# Hunger does not stop work on the dead by itself: the player says whether to go
# on, once, as soon as it is certain to cost HP before the work is done.
func _works_on_starving(work: String, turns: int) -> bool:
	var harm = player.starvation_within(turns)
	var deadly = harm >= player.hp
	return await ask_which("[空腹のままの%s]\n終わるまで、あと%dターン。\n空腹でHPが最大%d減る（今のHP %d）。%s" % [work, turns, harm, player.hp,
		"\n終わる前に倒れるおそれがある。" if deadly else ""], ["続ける"], deadly) == 0

func _handle_butcher():
	if _is_processing_action or _current_game_state != TurnPhase.PLAYER_TURN: return
	var action_floor_epoch = _floor_epoch
	var corpse = corpse_manager.find_butcher_target() if corpse_manager else null
	if corpse == null:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("足元や隣に解体できる死体がない。", Color.GRAY)
		return
	if _standing_on_crumbling_floor():
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("足元が崩れかけている！ まず離れよう。", Color(0.95, 0.6, 0.35))
		return
	var stats = corpse_manager.get_butchery_stats(player, corpse)
	var origin = player.position
	var log_ui = get_node_or_null("/root/LogUI")
	if log_ui:
		if corpse.person or corpse.hero != "":
			log_ui.add_log("%s：%dターン。%sで中断" % ["弔いを始めた" if corpse.hero != "" else "埋葬開始", stats.turns, InputManager.cancel_key()], Color(0.7, 0.7, 0.75))
		else:
			log_ui.add_log("解体開始：%dターン、成功率%d%%。狙える部位：%s %d%%（成功時）。%sで中断" % [stats.turns, roundi(stats.success * 100), corpse_manager.special_item(corpse).name, roundi(stats.special * 100), InputManager.cancel_key()], Color(0.8, 0.65, 0.45))
	_is_butchering = true
	_is_processing_action = true
	var completed = 0
	var starving_on = false
	for step in range(stats.turns):
		if not _is_butchering or action_floor_epoch != _floor_epoch: break
		if not is_instance_valid(player) or player.hp <= 0 or player.position != origin: break
		if not is_instance_valid(corpse) or not corpse_manager.corpses.has(corpse): break
		if not starving_on and player.starvation_within(stats.turns - step) > 0:
			starving_on = await _works_on_starving(corpse_manager.action_name(corpse), stats.turns - step)
			if action_floor_epoch != _floor_epoch: return
			if not starving_on: break
		var hp_before = player.hp
		var starved_before = player.starved_away
		_current_game_state = TurnPhase.ENEMY_TURN
		await _end_player_turn(action_floor_epoch, "butcher")
		if action_floor_epoch != _floor_epoch: return
		if not is_instance_valid(player) or player.hp <= 0 or player.position != origin: break
		if player.hp + player.starved_away - starved_before < hp_before: break # harm other than hunger's
		completed = step + 1
		if completed < stats.turns:
			var hp_before_pause = player.hp
			await get_tree().create_timer(0.08).timeout
			if not is_instance_valid(player) or player.hp < hp_before_pause: break
	if action_floor_epoch != _floor_epoch: return
	if _is_butchering and completed == stats.turns:
		corpse_manager.finish_butchering(corpse, stats)
	elif log_ui:
		log_ui.add_log("%sを中断した。" % corpse_manager.action_name(corpse), Color.GRAY)
	_is_butchering = false
	_is_processing_action = false
	if is_instance_valid(player) and player.hp > 0:
		_current_game_state = TurnPhase.PLAYER_TURN

# A companion on the way from one place to another.
func _pack_ally(ally) -> Dictionary:
	return {
		"enemy_id": ally.enemy_id,
		"enemy_name": ally.enemy_name,
		"hp": ally.hp,
		"max_hp": ally.max_hp,
		"attack": ally.attack_power,
		"defense": ally.defense,
		"attack_range": ally.attack_range,
		"sprite_path": ally.sprite_path,
		"is_flying": ally.is_flying,
		"is_ally": true,
		"affection": ally.affection,
		"fear": ally.fear,
		"trade_items": ally.trade_items.duplicate(true),
		"inventory_items": ally.inventory_items.duplicate(true),
		"level": ally.level if "level" in ally else 1,
		"xp_value": ally.xp_value if "xp_value" in ally else 10,
		"stood_at": tile_map.local_to_map(ally.position),
	}

func _spawn_ally_near_player(data: Dictionary):
	if not player or not is_instance_valid(player):
		return
	
	var player_grid = tile_map.local_to_map(player.position)
	var spawn_positions = []
	
	# Retrieve database definition to check if this ally can swim
	var can_swim_check = false
	var ally_id = data.get("enemy_id", "zakomushi")
	var db_def = EnemyDatabase.get_enemy_def(ally_id)
	if not db_def.is_empty() and db_def.get("swim", false):
		can_swim_check = true
	
	# Find valid spawn positions around the player
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			if dx == 0 and dy == 0: continue
			var test_pos = player_grid + Vector2i(dx, dy)
			if test_pos.x >= 0 and test_pos.x < MAP_WIDTH and test_pos.y >= 0 and test_pos.y < MAP_HEIGHT:
				var cell = _map_data[test_pos.x][test_pos.y]
				var is_walkable = cell == CellType.FLOOR or \
							  cell == CellType.GRASS or \
							  cell == CellType.ASH or \
							  cell == CellType.VOLCANIC_ASH or \
							  cell == CellType.CRYSTAL_FLOOR or cell == CellType.PLANK_FLOOR or \
							  cell == CellType.ICE or \
							  cell == CellType.DOOR_OPEN or \
								  cell == CellType.STAIRS or \
								  cell == CellType.STAIRS_BLUE or \
								  cell == CellType.STAIRS_GREEN or \
								  cell == CellType.STAIRS_RED or \
								  cell == CellType.STAIRS_PURPLE or \
								  cell == CellType.STAIRS_GOLD
				
				if cell == CellType.WATER and can_swim_check:
					is_walkable = true
					
				if is_walkable:
					# Check if position is not occupied
					var occupied = false
					for entity in get_tree().get_nodes_in_group("entities"):
						if is_instance_valid(entity) and entity != player:
							var entity_grid = tile_map.local_to_map(entity.position)
							if entity_grid == test_pos:
								occupied = true
								break
					if not occupied:
						var dist = test_pos.distance_to(player_grid)
						spawn_positions.append({"pos": test_pos, "dist": dist})
	
	# Sort by distance and pick closest
	spawn_positions.sort_custom(func(a, b): return a.dist < b.dist)
	
	var spawn_pos = player_grid
	if spawn_positions.size() > 0:
		spawn_pos = spawn_positions[0].pos
	if _back_from_map and data.has("stood_at"): spawn_pos = data.stood_at
		
	var ally = EnemyScene.instantiate()
	
	ally.enemy_name = data.get("enemy_name", "仲間")
	ally.enemy_id = data.get("enemy_id", "zakomushi")
	if ally.enemy_id == "zakomushi" and ally.enemy_name != "仲間":
		ally.enemy_id = ally.enemy_name
		
	var def = EnemyDatabase.get_enemy_def(ally.enemy_id)
	if not def.is_empty():
		ally.enemy_name = def.name
		ally.hp = data.get("hp", int(def.hp))
		ally.max_hp = data.get("max_hp", int(def.hp))
		ally.attack_power = data.get("attack", int(def.atk))
		if "color" in def: ally.base_color = def.color
		if "swim" in def: ally.can_swim = def.swim
		if "sprite_path" in data and data["sprite_path"] != "":
			ally.sprite_path = data["sprite_path"]
		elif "sprite" in def:
			ally.sprite_path = def.sprite
		else:
			ally.sprite_path = ""
		if "weak" in def: ally.weaknesses = def.weak
		if "resist" in def: ally.resistances = def.resist
		if "fire_immune" in def: ally.fire_immune = def.fire_immune
		if "on_hit" in def: ally.on_hit_effects = def.on_hit
		if "penetration" in def: ally.penetration_rate = def.penetration
		if "intelligence" in def: ally.intelligence = def.intelligence
		if "knockback" in def: ally.has_knockback = def.knockback
		if "loot" in def: ally.loot_table = def.loot
		if "trade_items" in def: ally.trade_items = def.trade_items.duplicate()
	else:
		ally.hp = data.get("hp", 10)
		ally.max_hp = data.get("max_hp", 10)
		ally.attack_power = data.get("attack", 5)
		if "sprite_path" in data:
			ally.sprite_path = data["sprite_path"]
		else:
			ally.sprite_path = ""
		
	ally.defense = data.get("defense", 0)
	ally.attack_range = data.get("attack_range", 1.5)
	
	if "is_flying" in data:
		ally.is_flying = data["is_flying"]
	if "affection" in data and "affection" in ally:
		ally.affection = data["affection"]
	if "fear" in data and "fear" in ally:
		ally.fear = data["fear"]
	if "inventory_items" in data and "inventory_items" in ally:
		ally.inventory_items.assign(data["inventory_items"].duplicate(true))
	if "trade_items" in data and "trade_items" in ally:
		ally.trade_items = data["trade_items"].duplicate(true)
	if "level" in data and "level" in ally:
		ally.level = data["level"]
	if "xp_value" in data and "xp_value" in ally:
		ally.xp_value = data["xp_value"]
		
	ally.is_npc = true
	ally.add_to_group("allies")
	ally.add_to_group("npcs")
	ally.add_to_group("entities")
	
	ally.position = Vector2(spawn_pos) * TILE_SIZE
	add_child(ally)
	
	# Set ally AI and appearance AFTER add_child so sprite node is initialized
	ally.set_ally(player)
	ally.visible = false

func _spawn_village_npcs():
	var npc_types = EnemyDatabase.get_npc_definitions(current_floor)
	if npc_types.is_empty(): return
	
	# Residents first: each building's owner and their belongings.
	var village = _village_data
	_village_data = {}
	var residents = VillageLife.populate(self, village)
	var npc_count = randi_range(1, 3) if residents > 0 else randi_range(3, 8)
	var spawned = 0
	
	# 通行可能タイルの定義
	var is_walkable = func(cell: int) -> bool:
		return cell == CellType.FLOOR or cell == CellType.GRASS or cell == CellType.ASH or cell == CellType.VOLCANIC_ASH or cell == CellType.CRYSTAL_FLOOR or cell == CellType.PLANK_FLOOR

	var entrance = tile_map.local_to_map(player.position) if is_instance_valid(player) else Vector2i(-1, -1)
	var walked_in = current_floor == 0 and not Rect2i(2, 2, MAP_WIDTH - 4, MAP_HEIGHT - 4).has_point(entrance)
	# 村全体の通行可能エリアからランダムに位置を選んでスポーン
	for i in range(npc_count):
		var success = false
		for attempt in range(100):
			var rx = randi_range(4, MAP_WIDTH - 5)
			var ry = randi_range(4, MAP_HEIGHT - 5)
			
			# Nobody turns up out of nothing before the eyes of someone walking in over the border.
			if walked_in and Vector2(rx, ry).distance_to(Vector2(entrance)) < campaign.open_sky.unseen_from(): continue
			if is_walkable.call(_map_data[rx][ry]):
				# 他のエンティティと重なっていないかチェック
				var occupied = false
				for entity in get_tree().get_nodes_in_group("entities"):
					if is_instance_valid(entity):
						var e_grid = tile_map.local_to_map(entity.position)
						if e_grid == Vector2i(rx, ry):
							occupied = true
							break
				if not occupied:
					var type = npc_types.pick_random()
					# Every village has someone who deals in everything, shop or not.
					var peddler = i == 0 and not get_tree().get_nodes_in_group("npcs").any(func(n): return not n.is_queued_for_deletion() and n.is_npc and n.enemy_id == "merchant")
					if peddler: type = EnemyDatabase.get_enemy_def("merchant")
					var npc = _spawn_single_npc(type, Vector2(rx, ry) * TILE_SIZE)
					if peddler: npc.enemy_name = "行商人"
					spawned += 1
					success = true
					break
		if not success:
			print("Village NPC Spawn: Failed to find valid position for NPC #", i)
	
	if has_node("/root/LogUI"):
		if village.has("name"): _area_names[_world_player_pos] = str(village["name"])
		var arrival = "%sに辿り着いた。" % village["name"] if village.has("name") else "平穏な里に辿り着いた。"
		get_node("/root/LogUI").add_log(arrival, Color(0.1, 1.0, 0.5))

func _spawn_single_npc(type: Dictionary, pos: Vector2) -> Node:
	var npc = EnemyScene.instantiate()
	npc.enemy_name = type.name
	npc.enemy_id = type.get("id", type.name)
	npc.hp = int(type.hp)
	npc.max_hp = int(type.hp)
	npc.attack_power = int(type.atk)
	npc.exp_reward = 0
	if "color" in type: npc.base_color = type.color
	if "can_swim" in npc: npc.can_swim = type.get("swim", false)
	if "sprite" in type: npc.sprite_path = type.sprite
	if "skill" in type:
		npc.skill_id = type.skill
		npc.attack_range = type.get("range", 1)
		npc.max_skill_cooldown = type.get("cooldown", 5)
		npc.skill_cooldown = 0
	if "trade_items" in type:
		npc.trade_items = type.trade_items.duplicate()
	npc.is_npc = true
	npc.position = pos
	npc.add_to_group("npcs")
	npc.add_to_group("entities")
	add_child(npc)
	npc.visible = false
	return npc

func _generate_map(local_type: int = -1):
	if corpse_manager: corpse_manager.clear_all()
	_clear_floor_state()
	_liquid_state.clear()
	var preview_key = "local_overworld_%d_%d" % [_world_player_pos.x, _world_player_pos.y]
	if current_floor == 0 and _overworld_preview_maps.has(preview_key):
		var preview = _overworld_preview_maps[preview_key]
		_map_data = preview["map_data"].duplicate(true)
		_height_data = ElevationMap.normalize(preview.get("height_data", []), MAP_WIDTH, MAP_HEIGHT)
		_rooms = preview["rooms"].duplicate(true)
		_village_data = preview.get("village", {}).duplicate(true)
		if world_objects: world_objects.load_generated(preview.get("world_objects", []))
		if terrain_features: terrain_features.load_generated(preview.get("terrain_features", []))
		_overworld_preview_maps.erase(preview_key)
		_visible_tiles.resize(MAP_WIDTH)
		_explored_tiles.resize(MAP_WIDTH)
		for x in range(MAP_WIDTH):
			_visible_tiles[x] = []
			_visible_tiles[x].resize(MAP_HEIGHT)
			_explored_tiles[x] = []
			_explored_tiles[x].resize(MAP_HEIGHT)
			for y in range(MAP_HEIGHT):
				_visible_tiles[x][y] = false
				_explored_tiles[x][y] = preview.get("explored_cells", {}).has(Vector2i(x, y))
		return

	var is_starting = current_floor == 0 and local_type == WorldCell.VILLAGE and _world_player_pos == _starting_village_pos
	var result = map_controller.generate_map(current_floor, _current_branch, local_type, is_starting)
	_village_data = result.get("village", {})
	if world_objects: world_objects.load_generated(result.get("world_objects", []))
	if terrain_features: terrain_features.load_generated(result.get("terrain_features", []))
	_map_data = map_controller.map_data
	_height_data = ElevationMap.generate(_map_data)
	_rooms = map_controller.rooms
	
	_visible_tiles.resize(MAP_WIDTH)
	_explored_tiles.resize(MAP_WIDTH)
	for x in range(MAP_WIDTH):
		_visible_tiles[x] = []
		_visible_tiles[x].resize(MAP_HEIGHT)
		_explored_tiles[x] = []
		_explored_tiles[x].resize(MAP_HEIGHT)
		for y in range(MAP_HEIGHT):
			_visible_tiles[x][y] = false
			_explored_tiles[x][y] = false

func _setup_pathfinding():
	map_controller.setup_pathfinding()
	_astar_grid = map_controller.astar_grid
	_astar_grid_swim = map_controller.astar_grid_swim
	_astar_grid_fly = map_controller.astar_grid_fly

# The one table of which tile picture shows which ground; everything that draws
# the map asks here.
func _get_map_cell_atlas_coords(map_data: Array, x: int, y: int) -> Vector2i:
	var cell_type = map_data[x][y]
	var atlas_coords = Vector2i(0, 0)
	match cell_type:
		CellType.WALL:
			var mask = 0
			if y > 0 and map_data[x][y-1] in [CellType.WALL, CellType.WOOD_WALL]: mask |= 1
			if x < MAP_WIDTH - 1 and map_data[x+1][y] in [CellType.WALL, CellType.WOOD_WALL]: mask |= 2
			if y < MAP_HEIGHT - 1 and map_data[x][y+1] in [CellType.WALL, CellType.WOOD_WALL]: mask |= 4
			if x > 0 and map_data[x-1][y] in [CellType.WALL, CellType.WOOD_WALL]: mask |= 8
			atlas_coords.x = mask
		CellType.WOOD_WALL:
			atlas_coords.x = 90
		CellType.FLOOR:
			atlas_coords.x = 16
		CellType.STAIRS:
			atlas_coords.x = 17
		CellType.WATER:
			var mask = 0
			if y > 0 and map_data[x][y-1] == CellType.WATER: mask |= 1
			if x < MAP_WIDTH - 1 and map_data[x+1][y] == CellType.WATER: mask |= 2
			if y < MAP_HEIGHT - 1 and map_data[x][y+1] == CellType.WATER: mask |= 4
			if x > 0 and map_data[x-1][y] == CellType.WATER: mask |= 8
			atlas_coords.x = 18 + mask
		CellType.GRASS:
			atlas_coords.x = 34
		CellType.STAIRS_BLUE:
			atlas_coords.x = 16
		CellType.STAIRS_GREEN:
			atlas_coords.x = 16
		CellType.STAIRS_RED:
			atlas_coords.x = 16
		CellType.STAIRS_PURPLE:
			atlas_coords.x = 16
		CellType.LAVA:
			atlas_coords.x = 40
		CellType.ASH:
			atlas_coords.x = 41
		CellType.VOLCANIC_ASH:
			atlas_coords.x = 42
		CellType.PLANK_FLOOR, CellType.FURNITURE:
			atlas_coords.x = MapDefinitions.PLANK_ATLAS
		CellType.CRYSTAL_FLOOR:
			var mask = 0
			if y > 0 and map_data[x][y-1] == CellType.CRYSTAL_FLOOR: mask |= 1
			if x < MAP_WIDTH - 1 and map_data[x+1][y] == CellType.CRYSTAL_FLOOR: mask |= 2
			if y < MAP_HEIGHT - 1 and map_data[x][y+1] == CellType.CRYSTAL_FLOOR: mask |= 4
			if x > 0 and map_data[x-1][y] == CellType.CRYSTAL_FLOOR: mask |= 8
			atlas_coords.x = 46 + mask
		CellType.STAIRS_GOLD:
			atlas_coords.x = 79
		CellType.DOOR_CLOSED:
			atlas_coords.x = Doors.picture(self, map_data, Vector2i(x, y), 36)
		CellType.DOOR_OPEN:
			atlas_coords.x = Doors.picture(self, map_data, Vector2i(x, y), 37)
		CellType.DOOR_LOCKED:
			atlas_coords.x = Doors.picture(self, map_data, Vector2i(x, y), 38)
		CellType.ICE:
			atlas_coords.x = 39
		CellType.PIT:
			var mask = 0
			if y > 0 and map_data[x][y-1] == CellType.PIT: mask |= 1
			if x < MAP_WIDTH - 1 and map_data[x+1][y] == CellType.PIT: mask |= 2
			if y < MAP_HEIGHT - 1 and map_data[x][y+1] == CellType.PIT: mask |= 4
			if x > 0 and map_data[x-1][y] == CellType.PIT: mask |= 8
			atlas_coords.x = MapDefinitions.PIT_ATLAS_START + mask
		CellType.STAIRS_UP:
			atlas_coords.x = 77
		CellType.TREE:
			atlas_coords.x = 80
		CellType.TREE_FRUIT:
			atlas_coords.x = 81
		CellType.ROCK:
			atlas_coords.x = 82
	# The tower's next floor lies above, and so does its first one seen from outside.
	if cell_type == CellType.STAIRS and (in_tower() or (current_floor == 0 and dungeon_at(_world_player_pos) == MapDefinitions.TOWER)): atlas_coords.x = 77
	elif cell_type == CellType.STAIRS_UP and in_tower(): atlas_coords.x = 17
	return atlas_coords

# The country all surface areas are cut out of.
func countryside():
	if land_seed == 0: land_seed = absi(hash(_world_map_data)) % 1000000007 + 1 # a journey begun before there was one
	if _country == null or _country.key != land_seed or not is_same(_country.world, _world_map_data):
		_country = Countryside.new(_world_map_data, land_seed)
	return _country

# What is kept of an area while nobody walks there: how it was left, or what was
# made of it when it was first looked at. Empty if neither.
func land_beyond(area: Vector2i) -> Dictionary:
	var key = "local_overworld_%d_%d" % [area.x, area.y]
	return _floor_caches[key] if _floor_caches.has(key) else _overworld_preview_maps.get(key, {})

static func is_explored_in(land: Dictionary, local: Vector2i) -> bool:
	return land.explored_tiles[local.x][local.y] if land.has("explored_tiles") else land.get("explored_cells", {}).has(local)

# Both for a tile next door, counted on from this area's own.
func is_known_beyond(pos: Vector2i) -> bool:
	var step = Vector2i(floori(float(pos.x) / MAP_WIDTH), floori(float(pos.y) / MAP_HEIGHT))
	var land = land_beyond(_world_player_pos + step)
	return not land.is_empty() and is_explored_in(land, pos - step * Vector2i(MAP_WIDTH, MAP_HEIGHT))

func is_seen_beyond(pos: Vector2i) -> bool: return _beyond_seen_from == _world_player_pos and _beyond_sight.has(pos)

# The nearest area that may soon come into sight is laid out a little every
# frame, so that the first look over the border does not hold up the game.
const LOOK_AHEAD = 18
const COLUMNS_A_FRAME = 2

func _prepare_next_area():
	travel.prepare(COLUMNS_A_FRAME)
	if current_floor != 0 or _is_on_world_map or not is_instance_valid(player): return
	var at = tile_map.local_to_map(player.position)
	if not _is_grid_in_bounds(at): return
	var far = Vector2i(MAP_WIDTH - 1, MAP_HEIGHT - 1) - at
	for reach in [LOOK_AHEAD / 2, LOOK_AHEAD]:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0 or maxi([0, far.x, at.x][dx], [0, far.y, at.y][dy]) > reach: continue
				var area = _world_player_pos + Vector2i(dx, dy)
				if not Rect2i(0, 0, MAP_WIDTH, MAP_HEIGHT).has_point(area) or not land_beyond(area).is_empty(): continue
				if countryside().prepare(area, COLUMNS_A_FRAME): return

func _get_overworld_preview_map(chunk_pos: Vector2i) -> Dictionary:
	if chunk_pos.x < 0 or chunk_pos.x >= MAP_WIDTH or chunk_pos.y < 0 or chunk_pos.y >= MAP_HEIGHT:
		return {}
	var cache_key = "local_overworld_%d_%d" % [chunk_pos.x, chunk_pos.y]
	if _floor_caches.has(cache_key):
		return {
			"map_data": _floor_caches[cache_key]["map_data"],
			"rooms": _floor_caches[cache_key]["rooms"],
			"height_data": _floor_caches[cache_key].get("height_data", []),
			"liquid_state": _floor_caches[cache_key].get("liquid_state", {})
		}
	if _overworld_preview_maps.has(cache_key):
		return _overworld_preview_maps[cache_key]
	var previous_world_pos = _world_player_pos
	_world_player_pos = chunk_pos
	var cell = _world_map_data[chunk_pos.x][chunk_pos.y]
	var generator = DungeonGenerator.new()
	var is_starting = cell == WorldCell.VILLAGE and chunk_pos == _starting_village_pos
	var result = generator.generate_map(0, _current_branch, cell, self, is_starting)
	generator.free()
	_world_player_pos = previous_world_pos
	
	_overworld_preview_maps[cache_key] = {
		"map_data": result["map_data"].duplicate(true),
		"rooms": result["rooms"].duplicate(true),
		"height_data": ElevationMap.generate(result["map_data"]),
		"village": result.get("village", {}).duplicate(true),
		"world_objects": result.get("world_objects", []).duplicate(true),
		"terrain_features": result.get("terrain_features", []).duplicate(true)
	}
	return _overworld_preview_maps[cache_key]

# What is in sight beyond the edge of this area, counted on from its own tiles,
# and the area it was seen from. Looking (_look_beyond_border, part of working
# out the view) is all that adds to what is remembered of the land next door.
# Drawing only shows it: it is called from many places, and at times when the
# player's position and the area do not belong together yet.
var _beyond_sight := {}
var _beyond_seen_from := Vector2i(-1, -1)

func _look_beyond_border(from: Vector2i, radius: int):
	_beyond_sight.clear()
	_beyond_seen_from = _world_player_pos
	if current_floor != 0 or _is_on_world_map or not _is_grid_in_bounds(from): return
	if Rect2i(0, 0, MAP_WIDTH, MAP_HEIGHT).encloses(Rect2i(from - Vector2i.ONE * radius, Vector2i.ONE * (radius * 2 + 1))): return
	for x in range(from.x - radius, from.x + radius + 1):
		for y in range(from.y - radius, from.y + radius + 1):
			var pos = Vector2i(x, y)
			if _is_grid_in_bounds(pos) or Vector2(from).distance_to(Vector2(pos)) > radius: continue
			if _has_overworld_preview_line_of_sight(from, pos) and _remember_beyond_border(pos): _beyond_sight[pos] = true

# Returns false where the world ends.
func _remember_beyond_border(pos: Vector2i) -> bool:
	var chunk = Vector2i(floori(float(pos.x) / MAP_WIDTH), floori(float(pos.y) / MAP_HEIGHT))
	var local = pos - chunk * Vector2i(MAP_WIDTH, MAP_HEIGHT)
	var area = _world_player_pos + chunk
	var preview = _get_overworld_preview_map(area)
	if preview.is_empty(): return false
	var key = "local_overworld_%d_%d" % [area.x, area.y]
	var known: Dictionary = _floor_caches[key] if _floor_caches.has(key) else preview
	if _floor_caches.has(key):
		if known.explored_tiles[local.x][local.y]: return true
		known.explored_tiles[local.x][local.y] = true
	else:
		if not known.has("explored_cells"): known["explored_cells"] = {}
		if known.explored_cells.has(local): return true
		known.explored_cells[local] = true
	known.erase("packed") # what was put ready for the save no longer holds (JourneyRecord)
	return true

func _get_overworld_preview_cell(display_pos: Vector2i) -> int:
	var chunk_delta = Vector2i.ZERO
	if display_pos.x < 0:
		chunk_delta.x = -1
	elif display_pos.x >= MAP_WIDTH:
		chunk_delta.x = 1
	if display_pos.y < 0:
		chunk_delta.y = -1
	elif display_pos.y >= MAP_HEIGHT:
		chunk_delta.y = 1
	var local_pos = display_pos - Vector2i(chunk_delta.x * MAP_WIDTH, chunk_delta.y * MAP_HEIGHT)
	if local_pos.x < 0 or local_pos.x >= MAP_WIDTH or local_pos.y < 0 or local_pos.y >= MAP_HEIGHT:
		return CellType.WALL
	if chunk_delta == Vector2i.ZERO:
		return _map_data[local_pos.x][local_pos.y]
	var preview = _get_overworld_preview_map(_world_player_pos + chunk_delta)
	if preview.is_empty():
		return CellType.WALL
	var preview_map = preview["map_data"]
	return preview_map[local_pos.x][local_pos.y]

func _has_overworld_preview_line_of_sight(from_grid: Vector2i, to_grid: Vector2i) -> bool:
	if not _has_height_line_of_sight(from_grid, to_grid, _get_preview_surface_height): return false
	var line_points = _get_line_points(from_grid, to_grid)
	for p in line_points:
		if p == from_grid or p == to_grid:
			continue
		if _steam_tiles.has(p): return false
		var cell = _get_overworld_preview_cell(p)
		if cell in [CellType.WALL, CellType.WOOD_WALL] or cell == CellType.DOOR_CLOSED or cell == CellType.DOOR_LOCKED or cell == CellType.TREE or cell == CellType.TREE_FRUIT or cell == CellType.ROCK:
			return false
	return true

func _is_overworld_preview_visible(player_grid: Vector2i, tile_coords: Vector2i) -> bool:
	if (tile_coords - player_grid).length() > visibility_manager.current_fov_radius:
		return false
	return _has_overworld_preview_line_of_sight(player_grid, tile_coords)

func _draw_overworld_preview_map(preview_map: Array, offset: Vector2i) -> void:
	var chunk_pos = _world_player_pos + Vector2i(offset.x / MAP_WIDTH, offset.y / MAP_HEIGHT)
	var key = "local_overworld_%d_%d" % [chunk_pos.x, chunk_pos.y]
	var cached: Dictionary = _floor_caches.get(key, {})
	var glimpsed: Dictionary = _overworld_preview_maps.get(key, {}).get("explored_cells", {})
	if cached.is_empty() and glimpsed.is_empty(): return
	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			if not (glimpsed.has(Vector2i(x, y)) if cached.is_empty() else cached["explored_tiles"][x][y]): continue
			var tile_coords = Vector2i(x, y) + offset
			var visible_now = is_seen_beyond(tile_coords)
			var atlas_coords = _get_map_cell_atlas_coords(preview_map, x, y)
			if Doors.is_door(preview_map[x][y]): atlas_coords.x = Doors.as_known(cached.get("floor_state", {}).get("_doors", {}).get(Vector2i(x, y), ""), atlas_coords.x)
			if visible_now:
				tile_map.set_cell(LAYER_VISIBLE, tile_coords, 0, atlas_coords)
			elif is_instance_valid(memory_tile_map):
				memory_tile_map.set_cell(0, tile_coords, 0, atlas_coords)
			else:
				tile_map.set_cell(LAYER_MEMORY, tile_coords, 0, atlas_coords)

func _draw_overworld_neighbor_previews() -> void:
	if current_floor != 0 or _is_on_world_map:
		return
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var chunk_pos = _world_player_pos + Vector2i(dx, dy)
			# Nothing of it can be shown before it was looked at, and looking made it.
			var key = "local_overworld_%d_%d" % [chunk_pos.x, chunk_pos.y]
			if not _floor_caches.has(key) and not _overworld_preview_maps.has(key): continue
			var preview = _get_overworld_preview_map(chunk_pos)
			_draw_overworld_preview_map(preview["map_data"], Vector2i(dx * MAP_WIDTH, dy * MAP_HEIGHT))

# Keep atmospheric effects above elevation/grass (1) and fire (2),
# below items (4) and actors (5). Shared by both map renderers.
func _draw_gases_at(pos: Vector2i):
	for gas in [[TileOverlays.STEAM, _steam_tiles], [TileOverlays.POISON, _poison_gas_tiles]]:
		var tiles: Dictionary = gas[1]
		if not tiles.has(pos): continue
		var overlay = TileOverlays.gas(pos, gas[0], int(tiles[pos].get("density", 1)), _gas_beyond.bind(tiles))
		overlay.z_index = 3
		overlay.add_to_group("fire_overlays")
		overlay.add_to_group("gas_overlays")
		add_child(overlay)

# What the player can tell of a gas on this tile. Out of sight there may be more
# of it or not: that must look the same.
func _gas_beyond(pos: Vector2i, tiles: Dictionary) -> int:
	if not _is_grid_in_bounds(pos): return TileOverlays.ENDS
	if _visible_tiles[pos.x][pos.y]: return TileOverlays.GOES_ON if tiles.has(pos) else TileOverlays.ENDS
	var walled = _explored_tiles[pos.x][pos.y] and _map_data[pos.x][pos.y] in [CellType.WALL, CellType.WOOD_WALL]
	return TileOverlays.ENDS if walled else TileOverlays.UNSEEN

func _draw_map():
	tile_map.clear_layer(LAYER_VISIBLE)
	tile_map.clear_layer(LAYER_MEMORY)
	if is_instance_valid(memory_tile_map):
		memory_tile_map.clear()
	
	
	# Clear old fire overlays and blood decals
	get_tree().call_group("fire_overlays", "queue_free")
	get_tree().call_group("blood_decals", "queue_free")
	get_tree().call_group("world_village_icons", "queue_free")
	_draw_overworld_neighbor_previews()
	
	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			if _explored_tiles[x][y]:
				var cell_type = _map_data[x][y]
				var tile_coords = Vector2i(x, y)
				var atlas_coords = _get_map_cell_atlas_coords(_map_data, x, y)
				
				if _visible_tiles[x][y]:
					tile_map.set_cell(LAYER_VISIBLE, tile_coords, 0, atlas_coords)
					
					var pos = Vector2i(x, y)
					
					if cell_type in MapDefinitions.COLORED_STAIRS: _draw_colored_stairs_at(cell_type, tile_coords, true)

					# Tint burning grass tiles red
					if _burning_grass.has(pos):
						var fire_overlay = preload("res://world/fire_tile_overlay.gd").on(self, pos)
						fire_overlay.add_to_group("fire_overlays")
						add_child(fire_overlay)
					
					# Tint frozen tiles light blue
					if _frozen_tiles.has(pos):
						var frost_overlay = TileOverlays.frost(tile_coords)
						frost_overlay.add_to_group("fire_overlays") # Repurposing group for easy clearing
						add_child(frost_overlay)
						
					_draw_gases_at(pos)

					_draw_trap_at(pos, tile_coords, true)
				else:
					if is_instance_valid(memory_tile_map):
						memory_tile_map.set_cell(0, tile_coords, 0, atlas_coords)
					else:
						tile_map.set_cell(LAYER_MEMORY, tile_coords, 0, atlas_coords)
					
					if cell_type in MapDefinitions.COLORED_STAIRS: _draw_colored_stairs_at(cell_type, tile_coords, false)
					_draw_trap_at(Vector2i(x, y), tile_coords, false)

	_draw_height_overlay()
	if is_instance_valid(sight_edge): sight_edge.queue_redraw()
	minimap_controller.update_minimap()



# ---- 扉を閉じる処理 ----
# プレイヤーの隣接マス（斜め含む）にある開いた扉を探して閉じる
func _handle_close_door():
	var action_floor_epoch = _floor_epoch
	if not is_instance_valid(player): return
	var player_grid = tile_map.local_to_map(player.position)
	var dirs = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]
	for dir in dirs:
		var check = player_grid + dir
		if check.x < 0 or check.x >= MAP_WIDTH or check.y < 0 or check.y >= MAP_HEIGHT:
			continue
		if _map_data[check.x][check.y] == CellType.DOOR_OPEN:
			# 扉の位置にエンティティがいれば閉じられない
			var blocked_by_entity = false
			for entity in get_tree().get_nodes_in_group("entities"):
				if not is_instance_valid(entity): continue
				var eg = tile_map.local_to_map(entity.position)
				if eg == check:
					blocked_by_entity = true
					break
			if blocked_by_entity:
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("扉を閉じられない（何かが邪魔している）", Color(0.85, 0.65, 0.30))
				continue
			_map_data[check.x][check.y] = CellType.DOOR_CLOSED
			_update_shadow_cell(check)
			_update_astar_tile(check, true) # 閉じたので通行不可に
			_calculate_fov()
			_draw_map()
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("扉を閉じた。", Color(0.85, 0.65, 0.30))
			if player.has_method("play_door_close_sound"):
				player.play_door_close_sound()
			await _end_player_turn(action_floor_epoch, "close_door")
			return
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("閉じられる扉が隣にない。", Color(0.6, 0.6, 0.6))

# ---- 壁を掘る処理 ----
func _handle_dig(target_grid: Vector2i):
	var action_floor_epoch = _floor_epoch
	if not is_instance_valid(player): return
	
	if player.hunger <= 0:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("空腹で壁を掘る力がない...", Color(0.85, 0.3, 0.3))
		return
	
	if target_grid.x <= 0 or target_grid.x >= MAP_WIDTH - 1 or target_grid.y <= 0 or target_grid.y >= MAP_HEIGHT - 1:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("外周の硬い壁は掘れません。", Color(0.85, 0.3, 0.3))
		return
		
	if _map_data[target_grid.x][target_grid.y] in [CellType.WALL, CellType.WOOD_WALL]:
		# STRに応じた満腹度（hunger）の消費計算（STRが低いほど消費が多い）
		var str_val = player.get_total_strength() if player.has_method("get_total_strength") else player.strength
		var hunger_cost = int(max(1, ceil(15.0 / float(max(1, str_val)))))
		
		# 満腹度を消費（下限は0）
		player.hunger = max(player.hunger - hunger_cost, 0)
		NpcCrime.on_house_harmed(self, target_grid, "壁を壊す")
		
		_map_data[target_grid.x][target_grid.y] = CellType.FLOOR
		_update_shadow_cell(target_grid)
		_update_astar_tile(target_grid, false) # 床にしたので通行可能に
		_calculate_fov()
		_draw_map()
		
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("壁を掘った（満腹度 -%d）。" % hunger_cost, Color(0.85, 0.65, 0.30))
			
		if hit_sound_player:
			hit_sound_player.pitch_scale = randf_range(0.8, 0.9)
			hit_sound_player.play()
			
		await _end_player_turn(action_floor_epoch, "dig")
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("そこに掘れる壁はない。", Color(0.6, 0.6, 0.6))

# ---- AStarグリッドの単タイル更新 ----
# 扉の開閉のたびに全グリッドを再構築しないための最適化
func _update_astar_tile(pos: Vector2i, make_solid: bool):
	map_controller.update_pathfinding_tile(pos, make_solid)


func _handle_reload():
	var action_floor_epoch = _floor_epoch
	if not player: return
	
	var ranged_weapon = player._get_ranged_weapon() if player.has_method("_get_ranged_weapon") else null
	if not ranged_weapon:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("遠距離武器を装備していません", Color.GRAY)
		return
		
	var magazine_size = ranged_weapon.effects.get("magazine_size", 0)
	if magazine_size <= 0:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("この武器は装填できない。", Color.GRAY)
		return
		
	if player.ranged_weapon_shots_fired <= 0:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("弾倉は満タンです", Color.YELLOW)
		return
		
	# 予備弾薬チェック
	if player.ammo_inventory <= 0:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("予備の弾がない。", Color.RED)
		return

	# Reload Logic
	var reload_type = ranged_weapon.effects.get("reload_type", "single")
	var loaded_amount = 0
	
	var needed = 0
	if reload_type == "full":
		needed = player.ranged_weapon_shots_fired
	else:
		needed = 1
		
	# 実際に補充できる量
	loaded_amount = min(needed, player.ammo_inventory)
	
	player.ranged_weapon_shots_fired -= loaded_amount
	player.ammo_inventory -= loaded_amount
	
	if PlayerUi:
		PlayerUi.update_ammo(player.ammo_inventory)
	
	print("Reload! Loaded: ", loaded_amount, " Remaining Reserve: ", player.ammo_inventory)
		
	var current_bullets = magazine_size - player.ranged_weapon_shots_fired
	
	print("Reload action. Current bullets: ", current_bullets, "/", magazine_size)
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("弾を%d発補充した（%d/%d）。" % [loaded_amount, current_bullets, magazine_size], Color(0.6, 1.0, 0.6))
	
	# Play reload sound
	if player.has_method("play_reload_sound"):
		player.play_reload_sound()
	
	await _end_player_turn(action_floor_epoch, "reload")

func _calculate_fov():
	if visibility_manager:
		visibility_manager.calculate_fov()
	else:
		push_error("VisibilityManager missing in _calculate_fov")

func _update_entity_visibility():
	if visibility_manager:
		visibility_manager.update_entity_visibility()
		
	# Update Torch Visibility
	for torch in get_tree().get_nodes_in_group("torches"):
		var grid_pos = tile_map.local_to_map(torch.position)
		if grid_pos.x >= 0 and grid_pos.x < MAP_WIDTH and grid_pos.y >= 0 and grid_pos.y < MAP_HEIGHT:
			torch.visible = _visible_tiles[grid_pos.x][grid_pos.y]
		else:
			torch.visible = false

func _update_single_entity_visibility(entity):
	if visibility_manager:
		visibility_manager.update_single_entity_visibility(entity)

func _cast_light_octant(origin: Vector2i, row: int, start_slope: float, end_slope: float, xx: int, xy: int, yx: int, yy: int):
	if start_slope < end_slope:
		return

	var new_start_slope = start_slope
	var blocked = false
	
	for col in range(row, FOV_RADIUS + 1):
		var current_pos = origin + Vector2i(col * xx + 0 * xy, col * yx + 0 * yy) # Placeholder for col/row transform
		
		var dx = -col
		for dy in range(-col, 1):
			var current_x = origin.x + dx * xx + dy * xy
			var current_y = origin.y + dx * yx + dy * yy
			
			var left_slope = (dy - 0.5) / (dx + 0.5)
			var right_slope = (dy + 0.5) / (dx - 0.5)
			
			if new_start_slope < right_slope:
				continue
			elif end_slope > left_slope:
				break
			
			# Check bounds and set visibility
			if current_x >= 0 and current_x < MAP_WIDTH and current_y >= 0 and current_y < MAP_HEIGHT:
				if (Vector2i(current_x, current_y) - origin).length() <= FOV_RADIUS:
					_visible_tiles[current_x][current_y] = true
					_explored_tiles[current_x][current_y] = true

					if blocked: # Previous cell was blocked
						if _map_data[current_x][current_y] in [CellType.WALL, CellType.WOOD_WALL] or _steam_tiles.has(Vector2i(current_x, current_y)):
							new_start_slope = right_slope
							continue
						else:
							blocked = false
							new_start_slope = right_slope
					else:
						var is_blocking = _map_data[current_x][current_y] in [CellType.WALL, CellType.WOOD_WALL] or _steam_tiles.has(Vector2i(current_x, current_y))
						if is_blocking and col < FOV_RADIUS:
							blocked = true
							_cast_light_octant(origin, col + 1, new_start_slope, left_slope, xx, xy, yx, yy)
							new_start_slope = right_slope
			else: # Out of bounds
				break
				
func _get_transform(octant: int) -> Transform2D:
	# Returns a transform for mapping coordinates to each octant
	match octant:
		0: return Transform2D(Vector2(1, 0),  Vector2(0, 1), Vector2.ZERO)
		1: return Transform2D(Vector2(0, 1),  Vector2(1, 0), Vector2.ZERO)
		2: return Transform2D(Vector2(0, -1), Vector2(1, 0), Vector2.ZERO)
		3: return Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2.ZERO)
		4: return Transform2D(Vector2(-1, 0), Vector2(0, -1), Vector2.ZERO)
		5: return Transform2D(Vector2(0, -1), Vector2(-1, 0), Vector2.ZERO)
		6: return Transform2D(Vector2(0, 1),  Vector2(-1, 0), Vector2.ZERO)
		7: return Transform2D(Vector2(1, 0),  Vector2(0, -1), Vector2.ZERO)
	return Transform2D() # Should not happen


func _pack_floor_state() -> Dictionary:
	var state = {}
	for key in FLOOR_STATE: state[key] = get(key).duplicate(true)
	return state

func _restore_floor_state(state: Dictionary):
	for key in FLOOR_STATE: set(key, state.get(key, {}).duplicate(true))
	_poison_gas_exposure.clear()
	_steam_exposure.clear()
	if is_inside_tree(): get_tree().call_group("hazard_visuals", "queue_free")
	for pos in _hazards: _spawn_hazard_visual(pos, _hazards[pos].type)

# Nothing from the floor just left may turn up on the next one.
func _clear_floor_state():
	_restore_floor_state({})
	if campaign:
		campaign.arts.clear()
		campaign.lamps.clear()
	for tiles in [_burning_grass, _frozen_tiles, _steam_tiles]: tiles.clear()

# The map as it is kept: without the bridges of light, which are kept by themselves.
func lasting_map() -> Array:
	var map = _map_data.duplicate(true)
	if campaign: campaign.lamps.bare(map)
	return map

func _save_current_floor_to_cache_with_key(floor_key: String):
	# Save with the provided key instead of generating one
	var items_data = []
	for item in get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item) and not item.is_queued_for_deletion():
			var item_center = item.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
			var grid_pos = Vector2i(int(item_center.x / TILE_SIZE), int(item_center.y / TILE_SIZE))
			items_data.append({
				"grid_pos": grid_pos,
				"item_data": item.item_data
			})
			
	var enemies_data = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			if enemy.is_in_group("allies"):
				continue
			enemies_data.append({
				"flame_charge": enemy.flame_charge,
				"mimic": Mimic.pack(enemy),
				"heat": FurnaceHeat.pack(enemy),
				"titles": Epithets.pack(enemy),
				"enemy_id": enemy.enemy_id,
				"enemy_name": enemy.enemy_name,
				"hp": enemy.hp,
				"max_hp": enemy.max_hp,
				"attack": enemy.attack_power if "attack_power" in enemy else 5,
				"defense": enemy.defense,
				"attack_range": enemy.attack_range if "attack_range" in enemy else 1.5,
				"sprite_path": enemy.sprite_path if "sprite_path" in enemy else "",
				"is_flying": enemy.is_flying if "is_flying" in enemy else false,
				"grid_pos": Vector2i(enemy.position / TILE_SIZE),
				"fear": enemy.fear if "fear" in enemy else 0,
				"affection": enemy.affection if "affection" in enemy else 0,
				"xp_value": enemy.exp_reward,
				"noticed_player": enemy.noticed_player if "noticed_player" in enemy else false,
				"unseen_turns": enemy.unseen_turns if "unseen_turns" in enemy else 0
			})
			
	var npcs_data = []
	for npc in get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion():
			if npc.is_in_group("allies"):
				continue
			npcs_data.append({
				"enemy_id": npc.enemy_id if "enemy_id" in npc else "zakomushi",
				"enemy_name": npc.enemy_name,
				"hp": npc.hp,
				"max_hp": npc.max_hp,
				"attack": npc.attack_power if "attack_power" in npc else 5,
				"defense": npc.defense,
				"attack_range": npc.attack_range if "attack_range" in npc else 1.5,
				"sprite_path": npc.sprite_path if "sprite_path" in npc else "",
				"is_flying": npc.is_flying if "is_flying" in npc else false,
				"grid_pos": Vector2i(npc.position / TILE_SIZE),
				"fear": npc.fear if "fear" in npc else 0,
				"affection": npc.affection if "affection" in npc else 0,
				"trade_items": npc.trade_items.duplicate(true) if "trade_items" in npc else [],
				"inventory_items": npc.inventory_items.duplicate(true) if "inventory_items" in npc else [],
				"inventory_initialized": npc._inventory_initialized if "_inventory_initialized" in npc else false,
				"owner_tag": npc.owner_tag if "owner_tag" in npc else "",
				"theft_anger": npc.theft_anger if "theft_anger" in npc else 0.5,
				"home_rect": npc.home_rect if "home_rect" in npc else Rect2i(),
				"thefts_seen": int(npc.get_meta("thefts_seen", 0)),
				"trade_state": npc.trade_state.duplicate() if "trade_state" in npc else {}
			})
			
	_floor_caches[floor_key] = {
		"map_data": lasting_map(),
		"height_data": _height_data.duplicate(true),
		"liquid_state": _liquid_state.duplicate(true),
		"rooms": _rooms.duplicate(true),
		"explored_tiles": _explored_tiles.duplicate(true),
		"burning_grass": _burning_grass.duplicate(),
		"torches": _serialize_torch_positions(),
		"frozen_tiles": _frozen_tiles.duplicate(),
		"steam_tiles": _steam_tiles.duplicate(),
		"floor_state": _pack_floor_state(),
		"world_objects": world_objects.serialize() if world_objects else [],
		"terrain_features": terrain_features.serialize() if terrain_features else [],
		"items": items_data,
		"enemies": enemies_data,
		"npcs": npcs_data,
		"player_exit_grid": Vector2i.ZERO  # Not used for seamless chunk transitions
	}

func _floor_key(level: int, branch: int) -> String:
	if level == 0: return "local_overworld_%d_%d" % [_world_player_pos.x, _world_player_pos.y]
	return "dungeon_%d_floor_%d" % [branch, level]

# ------------------------------------------------------------ dungeons & stairs
# Each dungeon has one entrance on the surface; inside, stairs and pits only
# lead to the next floor of the same dungeon.

# Whether the player is inside the tower, where the next floor lies above.
func in_tower() -> bool: return current_floor > 0 and _current_branch == MapDefinitions.TOWER

# The world map cell a dungeon opens onto. The beginner dungeon and the
# furnace are reached from the starting village.
func dungeon_entrance(branch: int) -> Vector2i:
	return _dungeon_sites.get(branch, _starting_village_pos)

# The dungeon entered from a world map cell, or -1.
func dungeon_at(world_pos: Vector2i) -> int:
	for branch in _dungeon_sites:
		if _dungeon_sites[branch] == world_pos: return branch
	return 10 if world_pos == _starting_village_pos else -1

# Where a stair on the surface leads: the dungeon of this place, else by colour.
func _dungeon_behind(cell: int) -> int:
	var branch = dungeon_at(_world_player_pos)
	if branch >= 0: return branch
	var by_colour = DungeonSites.STAIRS.find_key(cell)
	return by_colour if by_colour != null else DungeonSites.FIRST

# The stairs to put at the entrance of the dungeon at a world map cell.
func entrance_stairs(world_pos: Vector2i) -> int:
	return DungeonSites.STAIRS.get(dungeon_at(world_pos), CellType.STAIRS)

func take_stairs(cell: int) -> bool:
	if cell == CellType.STAIRS_UP: _change_floor(current_floor - 1, _current_branch, true)
	elif not _is_stairs_cell(cell): return false
	elif current_floor == 0: _change_floor(1, _dungeon_behind(cell))
	elif cell == CellType.STAIRS_GOLD: _change_floor(0, 0, true) # the way out at the bottom of the beginner dungeon
	else: _change_floor(current_floor + 1, _current_branch)
	return true

# [floor, branch] under this one; a hole on the surface opens into the nearest dungeon.
func floor_beneath() -> Array:
	if in_tower(): return [maxi(1, current_floor - 1), _current_branch]
	if current_floor > 0: return [current_floor + 1, _current_branch]
	var nearest = DungeonSites.FIRST
	for branch in _dungeon_sites:
		if branch == DungeonSites.TOWER: continue # that one goes up
		if _world_player_pos.distance_squared_to(_dungeon_sites[branch]) < _world_player_pos.distance_squared_to(dungeon_entrance(nearest)): nearest = branch
	return [1, nearest]

func _fall_to_floor_below() -> void:
	var below = floor_beneath()
	_change_floor(below[0], below[1], false, true)

func _save_current_floor_to_cache():
	var floor_key = _floor_key(current_floor, _current_branch)
	
	var items_data = []
	for item in get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item) and not item.is_queued_for_deletion():
			var item_center = item.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
			var grid_pos = Vector2i(int(item_center.x / TILE_SIZE), int(item_center.y / TILE_SIZE))
			items_data.append({
				"grid_pos": grid_pos,
				"item_data": item.item_data
			})
			
	var enemies_data = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			if enemy.is_in_group("allies"):
				continue
			var enemy_center = enemy.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
			var grid_pos = Vector2i(int(enemy_center.x / TILE_SIZE), int(enemy_center.y / TILE_SIZE))
			enemies_data.append({
				"flame_charge": enemy.flame_charge,
				"mimic": Mimic.pack(enemy),
				"heat": FurnaceHeat.pack(enemy),
				"titles": Epithets.pack(enemy),
				"grid_pos": grid_pos,
				"enemy_id": enemy.enemy_id if "enemy_id" in enemy else "zakomushi",
				"enemy_name": enemy.enemy_name,
				"sprite_path": enemy.sprite_path if "sprite_path" in enemy else "",
				"hp": enemy.hp,
				"max_hp": enemy.max_hp,
				"fear": enemy.fear if "fear" in enemy else 0,
				"affection": enemy.affection if "affection" in enemy else 0,
				"is_hostile_to_player_only": enemy.is_hostile_to_player_only if "is_hostile_to_player_only" in enemy else false,
				"noticed_player": enemy.noticed_player if "noticed_player" in enemy else false,
				"unseen_turns": enemy.unseen_turns if "unseen_turns" in enemy else 0,
				"attack": enemy.attack_power if "attack_power" in enemy else 5,
				"defense": enemy.defense,
				"skill_id": enemy.skill_id if "skill_id" in enemy else "",
				"attack_range": enemy.attack_range if "attack_range" in enemy else 1,
				"skill_cooldown": enemy.skill_cooldown if "skill_cooldown" in enemy else 0,
				"max_skill_cooldown": enemy.max_skill_cooldown if "max_skill_cooldown" in enemy else 5,
				"level": enemy.level if "level" in enemy else 1,
				"xp_value": enemy.exp_reward
			})
			
	var npcs_data = []
	for npc in get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(npc) and not npc.is_queued_for_deletion():
			if npc.is_in_group("allies"):
				continue
			var npc_center = npc.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
			var grid_pos = Vector2i(int(npc_center.x / TILE_SIZE), int(npc_center.y / TILE_SIZE))
			npcs_data.append({
				"grid_pos": grid_pos,
				"enemy_id": npc.enemy_id if "enemy_id" in npc else "villager",
				"enemy_name": npc.enemy_name,
				"sprite_path": npc.sprite_path if "sprite_path" in npc else "",
				"hp": npc.hp,
				"max_hp": npc.max_hp,
				"fear": npc.fear if "fear" in npc else 0,
				"affection": npc.affection if "affection" in npc else 0,
				"trade_items": npc.trade_items.duplicate(true) if "trade_items" in npc else [],
				"inventory_items": npc.inventory_items.duplicate(true) if "inventory_items" in npc else [],
				"inventory_initialized": npc._inventory_initialized if "_inventory_initialized" in npc else false,
				"owner_tag": npc.owner_tag if "owner_tag" in npc else "",
				"theft_anger": npc.theft_anger if "theft_anger" in npc else 0.5,
				"home_rect": npc.home_rect if "home_rect" in npc else Rect2i(),
				"thefts_seen": int(npc.get_meta("thefts_seen", 0)),
				"trade_state": npc.trade_state.duplicate() if "trade_state" in npc else {}
			})
			
	_floor_caches[floor_key] = {
		"map_data": lasting_map(),
		"height_data": _height_data.duplicate(true),
		"liquid_state": _liquid_state.duplicate(true),
		"rooms": _rooms.duplicate(true),
		"explored_tiles": _explored_tiles.duplicate(true),
		"burning_grass": _burning_grass.duplicate(),
		"torches": _serialize_torch_positions(),
		"frozen_tiles": _frozen_tiles.duplicate(),
		"steam_tiles": _steam_tiles.duplicate(),
		"floor_state": _pack_floor_state(),
		"world_objects": world_objects.serialize() if world_objects else [],
		"terrain_features": terrain_features.serialize() if terrain_features else [],
		"items": items_data,
		"enemies": enemies_data,
		"npcs": npcs_data,
		"player_exit_grid": Vector2i(player.position / TILE_SIZE) if is_instance_valid(player) else Vector2i.ZERO
	}

# Whoever falls comes out under the hole, not at the stairs. Once everything on
# the floor is in its place, so that they land on none of it.
func _land_under(hole: Vector2i):
	var cell = Placement.under(self, hole)
	var ground = _map_data[cell.x][cell.y]
	player.position = Vector2(cell) * TILE_SIZE
	_last_player_grid_pos = cell
	player.update_terrain_info(ground == CellType.GRASS, ground == CellType.WATER, ground == CellType.CRYSTAL_FLOOR)
	camera.position = player.position
	camera.reset_smoothing()

# `hole`: the tile the player fell through above, if that is how they come.
func _load_floor_from_cache(floor_key: String, is_upward: bool, is_seamless: bool = false, prefer_center_spawn: bool = false, hole = null) -> bool:
	if not _floor_caches.has(floor_key):
		return false
		
	if corpse_manager: corpse_manager.clear_all()
	if campaign:
		campaign.arts.clear()
		campaign.lamps.clear()
	var cache = _floor_caches[floor_key]
	_map_data = cache["map_data"].duplicate(true)
	_height_data = ElevationMap.normalize(cache.get("height_data", []), MAP_WIDTH, MAP_HEIGHT)
	_liquid_state = cache.get("liquid_state", {}).duplicate(true)
	_rooms = cache["rooms"].duplicate(true)
	_explored_tiles = cache["explored_tiles"].duplicate(true)
	_burning_grass = cache["burning_grass"].duplicate()
	_frozen_tiles = cache["frozen_tiles"].duplicate()
	_steam_tiles = cache["steam_tiles"].duplicate()
	_restore_floor_state(cache.get("floor_state", {}))
	if world_objects: world_objects.restore(cache.get("world_objects", []))
	if terrain_features: terrain_features.restore(cache.get("terrain_features", []))
	
	_visible_tiles.resize(MAP_WIDTH)
	for x in range(MAP_WIDTH):
		_visible_tiles[x] = []
		_visible_tiles[x].resize(MAP_HEIGHT)
		for y in range(MAP_HEIGHT):
			_visible_tiles[x][y] = false
			
	var ally_data = []
	if not is_seamless:
		var allies = get_tree().get_nodes_in_group("allies")
		for ally in allies:
			if is_instance_valid(ally) and not ally.is_queued_for_deletion():
				ally_data.append(_pack_ally(ally))
				# Immediately remove from groups and queue free
				ally.remove_from_group("allies")
				ally.remove_from_group("entities")
				if ally.is_in_group("enemies"):
					ally.remove_from_group("enemies")
				if ally.is_in_group("npcs"):
					ally.remove_from_group("npcs")
				ally.queue_free()
				
		# Append saved allies from the world map
		for saved_ally in _saved_allies:
			ally_data.append(saved_ally)
		_saved_allies.clear()
			
	# Safely remove old entities from scene tree and groups immediately
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemies")
			enemy.remove_from_group("entities")
			enemy.queue_free()
			
	for npc in get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(npc):
			npc.remove_from_group("npcs")
			npc.remove_from_group("entities")
			npc.queue_free()
			
	for item in get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item):
			item.remove_from_group("items")
			item.remove_from_group("entities")
			item.queue_free()
			
	for torch in get_tree().get_nodes_in_group("torches"):
		if is_instance_valid(torch):
			torch.remove_from_group("torches")
			torch.queue_free()
	
	_setup_pathfinding()
	
	player = get_node_or_null("Player")
	if is_instance_valid(player):
		if not is_seamless:
			var spawn_pos = cache["player_exit_grid"]
			if prefer_center_spawn:
				spawn_pos = _get_center_spawn_pos(spawn_pos)
			elif not _back_from_map: # else on the very tile they left it from
				# Reposition player on matching stairs when returning
				# Downward (is_upward == false) -> Place on STAIRS_UP
				# Upward (is_upward == true) -> Return to the exact stair the player
				#   descended from (this floor's player_exit_grid).
				#   Falls back to the generic stair search below if the exit tile
				#   is not a downward stair.
				# This also preserves the gold entrance when returning to the village.
				var use_exit_stair := false
				if is_upward:
					var exit_pos: Vector2i = cache["player_exit_grid"]
					if exit_pos.x >= 0 and exit_pos.x < MAP_WIDTH and exit_pos.y >= 0 and exit_pos.y < MAP_HEIGHT and _is_stairs_cell(_map_data[exit_pos.x][exit_pos.y]):
						spawn_pos = exit_pos
						use_exit_stair = true
				var target_stair_type = CellType.STAIRS if is_upward else CellType.STAIRS_UP
				if current_floor == 0:
					target_stair_type = entrance_stairs(_world_player_pos)
					
				if not use_exit_stair:
					var found_stair = false
					for x in range(MAP_WIDTH):
						for y in range(MAP_HEIGHT):
							if _map_data[x][y] == target_stair_type:
								spawn_pos = Vector2i(x, y)
								found_stair = true
								break
						if found_stair: break
				
			player.position = Vector2(spawn_pos) * TILE_SIZE
			_last_player_grid_pos = spawn_pos
			camera.position = player.position
			camera.reset_smoothing()
		# For seamless chunk transitions, position will be set by the caller
			
		if player.has_method("update_terrain_info"):
			var current_grid_pos = Vector2i(player.position / TILE_SIZE)
			if current_grid_pos.x >= 0 and current_grid_pos.x < MAP_WIDTH and current_grid_pos.y >= 0 and current_grid_pos.y < MAP_HEIGHT:
				var is_grass = _map_data[current_grid_pos.x][current_grid_pos.y] == CellType.GRASS
				var is_water = _map_data[current_grid_pos.x][current_grid_pos.y] == CellType.WATER
				player.update_terrain_info(is_grass, is_water)
		
	var item_scene = load("res://items/world_item.tscn")
	for idata in cache["items"]:
		var item_node = item_scene.instantiate()
		item_node.position = Vector2(idata["grid_pos"]) * TILE_SIZE
		item_node.item_data = idata["item_data"]
		item_node.add_to_group("items")
		item_node.add_to_group("entities")
		add_child(item_node)
		
	var enemy_scene = load("res://actors/enemy/enemy.tscn")
	for edata in cache["enemies"]:
		var enemy_node = enemy_scene.instantiate()
		enemy_node.enemy_id = edata["enemy_id"]
		enemy_node.enemy_name = OldNames.renewed(str(edata["enemy_name"]))
		if "sprite_path" in edata and edata["sprite_path"] != "":
			enemy_node.sprite_path = edata["sprite_path"]
		enemy_node.hp = edata["hp"]
		enemy_node.flame_charge = clampi(int(edata.get("flame_charge", 0)), 0, 3)
		enemy_node.max_hp = edata["max_hp"]
		enemy_node.fear = int(edata.get("fear", 0))
		enemy_node.affection = int(edata.get("affection", 0))
		enemy_node.noticed_player = bool(edata.get("noticed_player", false))
		enemy_node.unseen_turns = int(edata.get("unseen_turns", 0))
		enemy_node.is_hostile_to_player_only = bool(edata.get("is_hostile_to_player_only", false))
		if "attack_power" in enemy_node:
			enemy_node.attack_power = edata["attack"]
		if "defense" in enemy_node:
			enemy_node.defense = edata["defense"]
		enemy_node.skill_id = str(edata.get("skill_id", ""))
		enemy_node.attack_range = int(edata.get("attack_range", 1))
		enemy_node.skill_cooldown = int(edata.get("skill_cooldown", 0))
		enemy_node.max_skill_cooldown = int(edata.get("max_skill_cooldown", 5))
		if "level" in enemy_node:
			enemy_node.level = edata["level"]
		if "exp_reward" in enemy_node:
			enemy_node.exp_reward = edata["xp_value"]
		var definition = EnemyDatabase.get_enemy_def(enemy_node.enemy_id)
		if not definition.is_empty():
			enemy_node.apply_behavior_definition(definition)
		Mimic.unpack(enemy_node, edata.get("mimic", {}))
		FurnaceHeat.unpack(enemy_node, edata.get("heat", {}), self)
		Epithets.unpack(enemy_node, edata.get("titles", {}))
		enemy_node.position = Vector2(edata["grid_pos"]) * TILE_SIZE
		enemy_node.add_to_group("enemies")
		enemy_node.add_to_group("entities")
		add_child(enemy_node)
		
	var npc_scene = load("res://actors/enemy/enemy.tscn")
	for ndata in cache["npcs"]:
		var npc_node = npc_scene.instantiate()
		npc_node.enemy_id = ndata["enemy_id"]
		npc_node.enemy_name = ndata["enemy_name"]
		if "sprite_path" in ndata and ndata["sprite_path"] != "":
			npc_node.sprite_path = ndata["sprite_path"]
		npc_node.hp = ndata["hp"]
		npc_node.max_hp = ndata["max_hp"]
		npc_node.fear = int(ndata.get("fear", 0))
		npc_node.affection = int(ndata.get("affection", 0))
		npc_node.is_npc = true
		npc_node.trade_items = ndata["trade_items"]
		npc_node.inventory_items.assign(ndata.get("inventory_items", []))
		npc_node._inventory_initialized = ndata.get("inventory_initialized", false)
		npc_node.trade_state = ndata.get("trade_state", {}).duplicate()
		npc_node.owner_tag = str(ndata.get("owner_tag", ""))
		npc_node.theft_anger = float(ndata.get("theft_anger", 0.5))
		npc_node.home_rect = ndata.get("home_rect", Rect2i())
		npc_node.base_color = EnemyDatabase.get_enemy_def(npc_node.enemy_id).get("color", npc_node.base_color)
		if int(ndata.get("thefts_seen", 0)) > 0:
			npc_node.set_meta("thefts_seen", int(ndata.get("thefts_seen", 0)))
		npc_node.position = Vector2(ndata["grid_pos"]) * TILE_SIZE
		npc_node.add_to_group("npcs")
		npc_node.add_to_group("entities")
		add_child(npc_node)
		
	if hole != null: _land_under(hole)
	if not is_seamless:
		for adata in ally_data:
			_spawn_ally_near_player(adata)
		
	_spawn_torches(cache.get("torches", null))
	_update_lighting_for_map_type()
	
	# Sync VisibilityManager references for the loaded floor
	if visibility_manager:
		visibility_manager.map_data = _map_data
		visibility_manager.visible_tiles = _visible_tiles
		visibility_manager.explored_tiles = _explored_tiles
		visibility_manager.burning_grass = _burning_grass
		visibility_manager.frozen_tiles = _frozen_tiles
		visibility_manager.steam_tiles = _steam_tiles
		if not is_seamless:
			visibility_manager.calculate_fov()
			visibility_manager.draw_map()
	else:
		if not is_seamless:
			_calculate_fov()
			_draw_map()
	return true

func _change_floor(target_floor: int, target_branch: int = 0, is_upward: bool = false, is_pit: bool = false, target_world_pos = null):
	if campaign:
		if campaign.is_finished(): return
		if target_branch == 90 and (not campaign.final_unlocked() or campaign.won or target_floor != 1): return
		if _current_branch == 90 and target_floor > 0 and target_branch != 90: return
	# Keep stairs, falls and other transitions inside the beginner dungeon.
	if _current_branch == 10 and target_floor > 0:
		target_branch = 10
		if target_floor > 3:
			return
	if target_branch == MapDefinitions.TOWER and (target_floor > MapDefinitions.TOWER_TOP or (is_pit and current_floor <= 1)): return
	_floor_epoch += 1
	_is_butchering = false
	if corpse_manager: corpse_manager.clear_all()
	player.take_pending_action()
	player.record_action("stairs", false)
	# Arrival starts a fresh player decision; discard actions from the old map.
	_cancel_active_auto_movement()
	_has_pending_path_target = false
	_current_game_state = TurnPhase.PLAYER_TURN
	_is_processing_action = false
	# Save current floor
	_save_current_floor_to_cache()
	if target_world_pos is Vector2i:
		_world_player_pos = target_world_pos
	# However a dungeon was entered, the way back up comes out at its own entrance.
	if target_floor > 0:
		_world_player_pos = dungeon_entrance(target_branch)

	# 階層が変わったら根付き状態と影の分身を解除する
	if shadow_clone_manager:
		shadow_clone_manager.clear_all()
	if is_instance_valid(player) and player.has_method("remove_effect"):
		player.remove_effect("rooted")

	if target_floor == 0:
		target_branch = 0
	
	var hole = tile_map.local_to_map(player.position) if is_pit else null
	var left_tower = in_tower()
	var left_nadir = _current_branch == 90 and current_floor > 0
	current_floor = target_floor
	_current_branch = target_branch
	
	# One quiet line; the name card (announce_area) does the announcing.
	var msg = ""
	if is_pit:
		msg = "足元が崩れ、穴の底へ落ち"
	elif left_nadir and current_floor == 0:
		msg = "天底をあとにした。"
	elif target_branch == 90:
		msg = "道しるべの星をたどり、空のいちばん底へ。"
	elif is_upward:
		msg = ("塔を出て" if left_tower else "洞窟を抜け") if current_floor == 0 else "階段を下り" if in_tower() else "階段を上り"
	else:
		msg = ("塔の扉をくぐり" if in_tower() else "洞窟の入口をくぐり") if current_floor == 1 else "階段を上り" if in_tower() else "階段を下り"
		
	print(msg, " Floor: ", current_floor)
	if has_node("/root/LogUI"):
		var color = UiPalette.INFO
		if is_pit: color = UiPalette.BAD
		elif is_upward: color = UiPalette.GOOD
		var where = "地上" if current_floor == 0 else MapDefinitions.floor_label(current_floor, target_branch)
		get_node("/root/LogUI").add_log(msg if msg.ends_with("。") else "%s、%sへ。" % [msg, where], color)
	
	if PlayerUi:
		PlayerUi.update_floor(current_floor, _current_branch)
	_between_floors = true # the name goes up while the old floor is still there
	announce_area()
	_between_floors = false
		
	if player and player.has_method("replenish_ammo"):
		player.replenish_ammo(20)
		
	var floor_key = _floor_key(current_floor, _current_branch)
		
	if _load_floor_from_cache(floor_key, is_upward, false, false, hole):
		FallenItems.deliver(self)
		_furnish_houses()
		if campaign: campaign.on_area_changed(false)
		_record_journey.call_deferred()
		return
		
	# Cache not found, generate new map
	var ally_data = []
	var allies = get_tree().get_nodes_in_group("allies")
	for ally in allies:
		if is_instance_valid(ally) and not ally.is_queued_for_deletion():
			ally_data.append({
				"enemy_id": ally.enemy_id if "enemy_id" in ally else "zakomushi",
				"enemy_name": ally.enemy_name if "enemy_name" in ally else "仲間",
				"hp": ally.hp if "hp" in ally else 10,
				"max_hp": ally.max_hp if "max_hp" in ally else 10,
				"attack": ally.attack_power if "attack_power" in ally else 5,
				"defense": ally.defense if "defense" in ally else 0,
				"attack_range": ally.attack_range if "attack_range" in ally else 1.5,
				"sprite_path": ally.sprite_path if "sprite_path" in ally else "",
				"is_flying": ally.is_flying if "is_flying" in ally else false,
				"is_ally": true
			})
	
	for ally in allies:
		if is_instance_valid(ally):
			ally.remove_from_group("allies")
			ally.remove_from_group("entities")
			if ally.is_in_group("npcs"):
				ally.remove_from_group("npcs")
			ally.queue_free()
	
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemies")
			enemy.remove_from_group("entities")
			enemy.queue_free()
	for npc in get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(npc):
			npc.remove_from_group("npcs")
			npc.remove_from_group("entities")
			npc.queue_free()
	for item in get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item):
			item.remove_from_group("items")
			item.remove_from_group("entities")
			item.queue_free()
	for torch in get_tree().get_nodes_in_group("torches"):
		if is_instance_valid(torch):
			torch.remove_from_group("torches")
			torch.queue_free()
	
	if current_floor == 0:
		var cell_type = _world_map_data[_world_player_pos.x][_world_player_pos.y]
		_generate_map(cell_type)
	else:
		_generate_map()
	_setup_pathfinding()
	
	if visibility_manager:
		visibility_manager.map_data = _map_data
		visibility_manager.visible_tiles = _visible_tiles
		visibility_manager.explored_tiles = _explored_tiles
		visibility_manager.burning_grass = _burning_grass
		visibility_manager.frozen_tiles = _frozen_tiles
		visibility_manager.steam_tiles = _steam_tiles

	if not _rooms.is_empty():
		player = get_node_or_null("Player")
		if is_instance_valid(player):
			var spawn_pos = _rooms[0].get_center()
			
			if current_floor == 0:
				spawn_pos = _get_center_spawn_pos(spawn_pos)
				
			if current_floor >= 1:
				var target_stair = CellType.STAIRS if is_upward else CellType.STAIRS_UP
				var found_stair = false
				for x in range(MAP_WIDTH):
					for y in range(MAP_HEIGHT):
						if _map_data[x][y] == target_stair:
							spawn_pos = Vector2i(x, y)
							found_stair = true
							break
					if found_stair: break
					
			player.position = Vector2(spawn_pos) * TILE_SIZE
			_last_player_grid_pos = spawn_pos
			if player.has_method("update_terrain_info"):
				var is_grass = _map_data[spawn_pos.x][spawn_pos.y] == CellType.GRASS
				var is_water = _map_data[spawn_pos.x][spawn_pos.y] == CellType.WATER
				player.update_terrain_info(is_grass, is_water)
			camera.position = player.position
			camera.reset_smoothing()

	if current_floor == 0 and _world_map_data[_world_player_pos.x][_world_player_pos.y] == WorldCell.VILLAGE:
		_spawn_village_npcs()
	else:
		_spawn_enemies()
		_spawn_items()
		_spawn_traps()
		if hole != null: _land_under(hole)
		FallenItems.deliver(self)
		
	for data in ally_data:
		_spawn_ally_near_player(data)

	_spawn_torches()
	_furnish_houses()
	# フロア遷移時にライティングを更新（地上/地下/ロード状態で同じ視界明度に揃える）
	_update_lighting_for_map_type()
	_calculate_fov()
	_draw_map()

	if campaign: campaign.on_area_changed(true)
	_record_journey.call_deferred()

func _serialize_torch_positions() -> Array:
	var positions = []
	for torch in get_tree().get_nodes_in_group("torches"):
		if is_instance_valid(torch) and not torch.is_queued_for_deletion(): positions.append(torch.position)
	return positions

func _spawn_torches(saved_positions = null):
	if saved_positions is Array:
		for torch_position in saved_positions:
			var torch = TorchScene.instantiate()
			torch.position = torch_position
			torch.add_to_group("torches")
			torch.visible = false
			add_child(torch)
		return
	var torch_scene = load("res://items/torch.tscn")
	if not torch_scene: return
	
	# Place torches on walls occasionally
	# Scan for walls that have floor adjacent to them (so the torch is visible)
	# For simplicity, let's just pick random spots in rooms and place them on walls?
	# Or, iterate through all map tiles. Since map is small-ish (60x40), iterating is fine.
	
	for x in range(1, MAP_WIDTH - 1):
		for y in range(1, MAP_HEIGHT - 1):
			if _map_data[x][y] in [CellType.WALL, CellType.WOOD_WALL]:
				# Check neighbors for floor
				var has_floor_neighbor = false
				if _map_data[x+1][y] == CellType.FLOOR or \
				   _map_data[x-1][y] == CellType.FLOOR or \
				   _map_data[x][y+1] == CellType.FLOOR or \
				   _map_data[x][y-1] == CellType.FLOOR:
					has_floor_neighbor = true
				
				if has_floor_neighbor:
					# 5% chance to spawn a torch on suitable wall
					if randf() < 0.05:
						var torch = torch_scene.instantiate()
						torch.position = Vector2(x, y) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
						torch.add_to_group("torches")
						torch.visible = false # Start hidden, reveal in FOV update
						add_child(torch)
	_draw_map()

func _spawn_items():
	print("Spawning items...")
	var items_spawned = 0
	
	# Beginner branch 3F: Spawn guaranteed special treasures in the last room
	if _current_branch == 10 and current_floor == 3:
		var last_room = _rooms.back()
		var guaranteed_items = ["long_sword", "golden_gummy", "potion_str"]
		for item_id in guaranteed_items:
			var attempts = 20
			while attempts > 0:
				var x = randi_range(last_room.position.x, last_room.position.x + last_room.size.x - 1)
				var y = randi_range(last_room.position.y, last_room.position.y + last_room.size.y - 1)
				if _map_data[x][y] == CellType.FLOOR or _map_data[x][y] == CellType.GRASS:
					var item = WorldItemScene.instantiate()
					item.position = Vector2(x, y) * TILE_SIZE
					
					var item_data = ItemDatabase.get_item_by_id(item_id)
					if item_data:
						item.set_item(item_data)
						item.add_to_group("items")
						item.add_to_group("entities")
						add_child(item)
						print("Guaranteed treasure spawned: ", item_id, " at ", item.position)
						items_spawned += 1
						break
				attempts -= 1

	if in_tower() and current_floor == MapDefinitions.TOWER_TOP: _lay_tower_treasure()
	var walkable = Placement.on_foot(self)
	for i in range(1, _rooms.size()):
		var room = _rooms[i]
		
		# If this is beginner branch 3F, skip random item spawns in the last room since we placed treasures
		if _current_branch == 10 and current_floor == 3 and i == _rooms.size() - 1:
			continue
			
		var spawn_chance = 50 - (current_floor * 1)
		spawn_chance = clamp(spawn_chance, 20, 90)
		
		if randi_range(0, 100) < spawn_chance:
			var spot = Placement.item_cell(self, room, walkable)
			if spot == Placement.NOWHERE:
				continue
			var item = WorldItemScene.instantiate()
			item.position = Vector2(spot) * TILE_SIZE
			
			var item_data
			if _current_branch == 10:
				item_data = ItemDatabase.get_beginner_item(current_floor)
			else:
				item_data = ItemDatabase.get_random_item(FurnaceHeat.depth_of(self))
				
			item.set_item(item_data)
			item.add_to_group("items")
			item.add_to_group("entities")
			add_child(item)
			items_spawned += 1
	Mimic.place(self)
	if campaign: campaign.works.lay_finds()
	print("Total items spawned: ", items_spawned)

# At the top of the tower: worth the climb, but nothing one could not do without.
func _lay_tower_treasure():
	var walkable = Placement.on_foot(self)
	for item in [ItemDatabase.get_fine_gear(5, 2), ItemDatabase.get_fine_gear(5, 1), ItemDatabase.get_item_by_id("high_potion")]:
		var spot = Placement.item_cell(self, _rooms.back(), walkable)
		if spot != Placement.NOWHERE and item: spawn_world_item(item, Vector2(spot) * TILE_SIZE + Vector2(TILE_SIZE, TILE_SIZE) / 2.0)

func _spawn_traps():
	if current_floor == 0 or _rooms.size() <= 1:
		return
		
	var traps_spawned = 0
	var trap_chance = 20 + (current_floor * 2)
	trap_chance = clamp(trap_chance, 10, 50)
	
	for i in range(1, _rooms.size()):
		var room = _rooms[i]
		if randi_range(0, 100) < trap_chance:
			var attempts = 10
			while attempts > 0:
				var x = randi_range(room.position.x, room.position.x + room.size.x - 1)
				var y = randi_range(room.position.y, room.position.y + room.size.y - 1)				
				if _map_data[x][y] == CellType.FLOOR or _map_data[x][y] == CellType.GRASS:
					var pos = Vector2i(x, y)
					if not _traps.has(pos):
						hazard_manager.spawn_trap(pos, "poison_gas")
						traps_spawned += 1
						break
				attempts -= 1
	print("Total traps spawned: ", traps_spawned)


func _get_traps() -> Dictionary:
	return _traps

func _is_revealed_trap(pos: Vector2i) -> bool:
	return _traps.has(pos) and _traps[pos].get("is_revealed", false)

# Targeting variables
var _targeting_item = null
var _targeting_skill = null
var _targeting_line: Line2D
var _targeting_is_ranged_weapon: bool = false
var _keyboard_target_grid: Vector2i = Vector2i.ZERO

func start_ranged_attack(weapon_item):
	var range_val = 6
	if weapon_item.effects.has("range"): range_val = weapon_item.effects["range"]
	target_manager.start_targeting(player.position, range_val, weapon_item, null, true, 0, true)
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("射撃ターゲットを選択してください (左クリックで発射)", Color.YELLOW)

const THROW_RANGE = 6

func start_throw_targeting(item):
	target_manager.start_targeting(player.position, THROW_RANGE, item, null, false, 0, true)
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("ターゲットを選択してください (左クリックで決定, 右クリックでキャンセル)", Color.YELLOW)

func start_skill_targeting(skill_data):
	var scooping = skill_data.get("id", "") == TerrainScoop.ID and not skill_data.has("throws")
	var first = TerrainScoop.first_choice(self) if scooping else null
	if scooping and first == null:
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log("まわりに" + TerrainScoop.NOTHING_HERE, Color.GRAY)
		return
	var range_val = skill_data.get("range", 6)
	var aoe = skill_data.get("radius", 0)
	var type = skill_data.get("type", "target")
	var is_line = (type != "point") 
	target_manager.start_targeting(player.position, range_val, null, skill_data, false, aoe, is_line)
	if first != null: target_manager.point_at(first)
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("%s のターゲットを選択してください" % skill_data["name"], Color.CYAN)

func start_look_mode():
	if not target_manager: return
	target_manager.start_look_targeting(player.position)
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("観察モード (方向キーで移動, %sまたはXでキャンセル)" % InputManager.cancel_key(), Color.YELLOW)

func _execute_directional_attack(direction: Vector2) -> bool:
	if not player or ("is_moving" in player and player.is_moving):
		return false
		
	# Prevent attacking while already moving/acting
	if _walks_by_itself or _is_resting:
		return false
		
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = player_grid + Vector2i(direction)
	
	if target_grid.x < 0 or target_grid.x >= MAP_WIDTH or target_grid.y < 0 or target_grid.y >= MAP_HEIGHT:
		return false
		
	# Check if there is an entity at the target tile
	var target_entity = null
	for child in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if child == player or child.is_in_group("items"):
			continue
		if not (child is Node2D):
			continue
		var child_grid = tile_map.local_to_map(child.position)
		if child_grid == target_grid:
			target_entity = child
			break
				
	if target_entity:
		if not _is_hostile(player, target_entity) and not target_entity.is_in_group("npcs"):
			if has_node("/root/LogUI"):
				var entity_name = target_entity.enemy_name if "enemy_name" in target_entity else "味方"
				get_node("/root/LogUI").add_log("%s は攻撃できない。" % entity_name, Color.GRAY)
			return false
		
		# Attack the hostile entity!
		await _handle_attack(player, target_entity)
		player.set_pending_action("attack")
		return true
		
	# If no entity, perform a swing in empty space/grass
	var cell_type = _map_data[target_grid.x][target_grid.y]
	
	# Use the same canonical sprite origin as combat and hit reactions.
	var tween = GridVisualMotion.bump(player, direction, 16.0, 0.05, 0.05)
	await tween.finished

	# Log the swing
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("空振りした。", Color(0.7, 0.7, 0.7))
		
	# Fire-Grass Synergy: Ignite if grass and player's weapon has fire/burn attribute
	if _is_flammable_tile(target_grid):
		var is_fire_attack = false
		if player.has_method("get_on_hit_effects"):
			for effects in player.get_on_hit_effects():
				if effects.has("burn"):
					is_fire_attack = true
					break
		
		if is_fire_attack:
			_ignite_grass(target_grid)
			
	# Water Electrification Synergy: Electrify if water and player has spark core
	elif _is_wet_tile(target_grid):
		var is_electric_attack = false
		if player.has_method("_check_equipment_effect") and player._check_equipment_effect("spark_core_effect"):
			is_electric_attack = true
			
		if is_electric_attack:
			_electrify_water(target_grid)
			
	player.set_pending_action("attack")
	return true

func _start_targeting_visuals():
	if not _targeting_line:
		_targeting_line = Line2D.new()
		_targeting_line.width = 2
		_targeting_line.default_color = Color(1, 0, 0, 0.7)
		add_child(_targeting_line)
	_targeting_line.visible = true
	
	# Initialize keyboard cursor:
	# Priority 1: Nearest Visible Enemy
	var enemies = _get_visible_enemies()
	var nearest_enemy = null
	var min_dist = 9999.0
	var player_pos = tile_map.local_to_map(player.position)
	
	for enemy in enemies:
		var e_pos = tile_map.local_to_map(enemy.position)
		var dist = Vector2(player_pos).distance_squared_to(Vector2(e_pos))
		if dist < min_dist:
			min_dist = dist
			nearest_enemy = enemy
			
	if nearest_enemy:
		_keyboard_target_grid = tile_map.local_to_map(nearest_enemy.position)
	else:
		# Fallback: Player position
		_keyboard_target_grid = player_pos
	
	# Initial Draw
	_draw_targeting_line()

func _cancel_targeting():
	_current_game_state = TurnPhase.PLAYER_TURN
	_targeting_item = null
	_targeting_skill = null
	_targeting_is_ranged_weapon = false
	if _targeting_line:
		_targeting_line.visible = false
	print("Targeting canceled")

func _update_targeting_cursor():
	if _current_game_state != TurnPhase.TARGETING: return
	
	# If using mouse, update keyboard grid to mouse pos
	var mouse_pos = get_global_mouse_position()
	var mouse_grid = tile_map.local_to_map(mouse_pos)
	
	# Only update if mouse actually moved to a different tile to avoid overwriting keyboard input constantly?
	# For simplicity, let's prioritize keyboard if function called via keyboard, or mouse if mouse motion event.
	# But here we are called from _input which differentiates.
	# So this function is primarily for MOUSE motion updates.
	
	_keyboard_target_grid = mouse_grid
	_draw_targeting_line()

func _move_targeting_cursor(direction: Vector2i):
	_keyboard_target_grid += direction
	_draw_targeting_line()

func _draw_targeting_line():
	if not _targeting_line: return
	
	var player_center = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var target_center = Vector2(_keyboard_target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	_targeting_line.clear_points()
	_targeting_line.add_point(player_center)
	_targeting_line.add_point(target_center)

func _execute_ranged_attack(target_pos: Vector2):
	var action_floor_epoch = _floor_epoch
	if not target_manager.targeting_item: return
	var _targeting_item = target_manager.targeting_item
	
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	
	# Range Check
	var range_limit = 6
	if _targeting_item.effects.has("range"):
		range_limit = _targeting_item.effects["range"]
		
	if MapDefinitions.steps(player_grid, target_grid) > range_limit:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("射程外だ！", Color.GRAY)
		return

	player.look_toward(target_grid)
	# Play Shoot Sound
	if hit_sound_player:
		hit_sound_player.pitch_scale = randf_range(0.95, 1.05)
		hit_sound_player.play()
		
	var line_points = _get_line_points(player_grid, target_grid)
	var height_obstacle = _get_height_occluder(player_grid, target_grid)
	
	var hit_pos = target_grid
	var hit_entity = null
	var stopped_by = null # the solid tile the shot ran into
	var mana_shot = LinkEffects.take_mana_shot(player, _targeting_item)
	
	# Trace
	for i in range(1, line_points.size()):
		var p = line_points[i]
		# Check Bounds
		if p.x < 0 or p.x >= MAP_WIDTH or p.y < 0 or p.y >= MAP_HEIGHT:
			hit_pos = line_points[i-1]
			break
			
		if p == height_obstacle:
			hit_pos = p
			break

		# Check Wall or Door
		if _map_data[p.x][p.y] in [CellType.WALL, CellType.WOOD_WALL] or _map_data[p.x][p.y] == CellType.DOOR_CLOSED or _map_data[p.x][p.y] == CellType.DOOR_LOCKED:
			hit_pos = line_points[i-1]
			stopped_by = p
			break
			
		# Check Enemy
		var enemy_hit = false
		for enemy in get_tree().get_nodes_in_group("entities"):
			if is_instance_valid(enemy) and enemy != player and enemy.has_method("take_damage"):
				var e_grid = tile_map.local_to_map(enemy.position)
				if e_grid == p:
					hit_entity = enemy
					hit_pos = p
					enemy_hit = true
					break
		if enemy_hit: break
		
		hit_pos = p
		
	# Animation (Arrow-like)
	var projectile_sprite = Sprite2D.new()
	var img = Image.create(16, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.8, 0.7, 0.5)) # Wood color
	projectile_sprite.texture = ImageTexture.create_from_image(img)
	add_child(projectile_sprite)
	projectile_sprite.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	# Rotate towards target
	projectile_sprite.look_at(Vector2(hit_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0))
	
	var target_world_pos = Vector2(hit_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var tween = create_tween()
	tween.tween_property(projectile_sprite, "position", target_world_pos, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(projectile_sprite.queue_free)
	await tween.finished
	
	# Apply Damage
	if hit_entity:
		# Calculate accuracy: Base 70% + (dexterity * 3%)
		var base_accuracy = 0.70
		var dex_bonus = player.dexterity * 0.03
		var total_accuracy = clamp(base_accuracy + dex_bonus - TerrainTactics.footing_penalty(self, player), 0.0, 0.95)
		# An unaware target is a sitting duck.
		var ambush = TerrainTactics.is_unaware(hit_entity)
		
		# Check if hit
		if ambush or randf() < total_accuracy:
			var dmg = _targeting_item.attack + player.dexterity
			
			# Critical Check
			var is_crit = false
			if player and "crit_rate" in player:
				if randf() < player.crit_rate:
					is_crit = true
					dmg *= 2
			if ambush:
				dmg = TerrainTactics.ambush_damage(dmg)
					
			if has_node("/root/LogUI"):
				var e_name = hit_entity.name
				if is_instance_valid(hit_entity) and "enemy_name" in hit_entity: e_name = hit_entity.enemy_name
				var crit_text = (" (会心!)" if is_crit else "") + (" (不意打ち!)" if ambush else "")
				get_node("/root/LogUI").add_log("%s を撃って %s に %d ダメージ！%s" % [_targeting_item.name, e_name, dmg, crit_text], Color.ORANGE)
			if is_instance_valid(hit_entity):
				hit_entity.take_damage(dmg, player, ["normal"], is_crit)
				await LinkEffects.on_shot_hit(self, player, hit_entity, hit_pos, dmg, ambush)
				if action_floor_epoch != _floor_epoch: return
		else:
			# Miss
			if has_node("/root/LogUI"):
				var e_name = hit_entity.name
				if "enemy_name" in hit_entity: e_name = hit_entity.enemy_name
				get_node("/root/LogUI").add_log("矢は %s を外れた！" % e_name, Color.GRAY)
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("矢は虚しく飛んでいった。", Color.GRAY)

	LinkEffects.on_shot_end(self, player, hit_pos, stopped_by)

	# Apply cooldown or magazine system
	var magazine_size = _targeting_item.effects.get("magazine_size", 0)
	
	if mana_shot:
		pass # paid with MP: the weapon itself stays as empty as it was
	elif magazine_size > 0:
		# Magazine-based weapon (Magnum, Pistol)
		player.ranged_weapon_shots_fired += 1
		
		if player.ranged_weapon_shots_fired >= magazine_size:
			# Magazine empty
			# If cooldown is 0, it means manual reload required.
			var weapon_cooldown = _targeting_item.effects.get("cooldown", 0)
			
			if weapon_cooldown > 0:
				# Automatic cooldown/reload system
				player.ranged_weapon_cooldown = weapon_cooldown
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("弾切れ！ 再充填中...", Color.YELLOW)
			else:
				# Manual reload required
				player.ranged_weapon_cooldown = 0
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("弾倉が空になった！ リロード(R)が必要", Color.RED)
		else:
			# Still have shots left
			var remaining = magazine_size - player.ranged_weapon_shots_fired
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("残弾: %d" % remaining, Color(0.7, 0.7, 1.0))
	else:
		# Cooldown-based weapon (Bow)
		var weapon_cooldown = 2 # Default cooldown
		if _targeting_item.effects.has("cooldown"):
			weapon_cooldown = _targeting_item.effects["cooldown"]
		player.ranged_weapon_cooldown = weapon_cooldown
	
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "ranged_attack")

func _execute_throw(target_pos: Vector2):
	var action_floor_epoch = _floor_epoch
	if not target_manager.targeting_item: return
	var _targeting_item = target_manager.targeting_item
	
	# 1. Calculate path
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	
	player.look_toward(target_grid)
	# Simple Raycast on grid
	var line_points = _get_line_points(player_grid, target_grid)
	
	var hit_pos = target_grid
	var hit_entity = null
	
	# Trace line to find first obstacle
	for i in range(1, line_points.size()): # Skip start (player)
		if i > THROW_RANGE: break # it comes down there
		var p = line_points[i]
		if p.x < 0 or p.x >= MAP_WIDTH or p.y < 0 or p.y >= MAP_HEIGHT:
			hit_pos = line_points[i-1]
			break
			
		if _map_data[p.x][p.y] in [CellType.WALL, CellType.WOOD_WALL] or _map_data[p.x][p.y] == CellType.DOOR_CLOSED or _map_data[p.x][p.y] == CellType.DOOR_LOCKED:
			hit_pos = line_points[i-1] # Stop before obstacle
			print("Hit wall or door at ", p)
			break
			
		# Check for enemies
		var enemy_hit = false
		for enemy in get_tree().get_nodes_in_group("entities"):
			if is_instance_valid(enemy) and enemy != player and enemy.has_method("take_damage"):
				var e_grid = tile_map.local_to_map(enemy.position)
				if e_grid == p:
					hit_entity = enemy
					hit_pos = p
					enemy_hit = true
					break
		if enemy_hit: break
		
		hit_pos = p # Continue path
	
	# 2. Visual Animation
	var projectile_sprite = Sprite2D.new()
	projectile_sprite.texture = ItemLooks.texture_of(_targeting_item)
	add_child(projectile_sprite)
	projectile_sprite.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	var target_world_pos = Vector2(hit_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var tween = create_tween()
	tween.tween_property(projectile_sprite, "position", target_world_pos, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(projectile_sprite.queue_free)
	
	await tween.finished
	
	# 3. Apply Effect
	_thrown_item_lands(_targeting_item, hit_pos, hit_entity)

	# 4. Remove from inventory
	if player.equipment_component.bag_data.remove_item(_targeting_item):
		pass # Removed from bag
	elif player.equipment_component.equipment_data.remove_item(_targeting_item):
		pass # Removed from equipment
		
	# 5. End Turn
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "throw:" + _targeting_item.id)

# What a thrown thing does where it comes down, or to whom it hits.
func _thrown_item_lands(_targeting_item: BaseItem, hit_pos: Vector2i, hit_entity):
	if StarLamps.is_lamp(_targeting_item) and StarLamps.grains(_targeting_item) > 0:
		campaign.lamps.shatter(_targeting_item, hit_pos)
		return
	if hit_entity:
		Mimic.reveal(hit_entity) # whatever was thrown, it felt that
		print("Hit entity: ", hit_entity.name)
		
		# Check for potion/consumable effects
		# Potion / High Potion
		if _targeting_item.id == "potion" or _targeting_item.id == "high_potion":
			if hit_entity.has_method("heal"):
				var amount = 10
				if _targeting_item.id == "high_potion": amount = 30
				if hit_entity == player: player.heal(amount, true)
				else: hit_entity.heal(amount)
				if has_node("/root/LogUI"):
					var entity_name = hit_entity.name
					if "enemy_name" in hit_entity: entity_name = hit_entity.enemy_name
					get_node("/root/LogUI").add_log("%s は %s に当たって砕けた！ %s のHPが回復した。" % [_targeting_item.name, entity_name, entity_name], Color.GREEN)
			else:
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("%s は当たって砕けた。" % _targeting_item.name, Color.GRAY)
					
		# Warp Grass (Teleport Enemy)
		elif _targeting_item.id == "warp_grass":
			var pos = get_random_floor_position()
			if pos != Vector2.ZERO:
				hit_entity.position = pos
				if has_node("/root/LogUI"):
					var entity_name = hit_entity.name
					if "enemy_name" in hit_entity: entity_name = hit_entity.enemy_name
					get_node("/root/LogUI").add_log("%s は %s に当たった！ %s は何処かへ消え去った！" % [_targeting_item.name, entity_name, entity_name], Color.PURPLE)
		
		# Strength Potion (怪力の薬) - 当たった相手が怪力になる。仲間に投げるための使い道
		elif _targeting_item.id == "potion_str":
			var mighty = Might.give(hit_entity)
			if has_node("/root/LogUI"):
				var mn = hit_entity.enemy_name if "enemy_name" in hit_entity else hit_entity.name
				get_node("/root/LogUI").add_log("%s は %s に当たって砕けた！%s" % [_targeting_item.name, mn, " %s は怪力になった！" % mn if mighty else ""], Color(0.95, 0.75, 0.4))

		# Root Potion (根付きの薬) - 投げ当てると相手を根付かせる
		elif _targeting_item.id == "potion_root":
			if hit_entity.has_method("add_effect"):
				hit_entity.add_effect("rooted", 5)
			elif hit_entity.has_method("apply_effect"):
				hit_entity.apply_effect("rooted", {"duration": 5})
			if has_node("/root/LogUI"):
				var rn = hit_entity.name
				if "enemy_name" in hit_entity: rn = hit_entity.enemy_name
				get_node("/root/LogUI").add_log("%s は %s に当たって砕けた！ %s は根付いて動けなくなった！" % [_targeting_item.name, rn, rn], Color(0.4, 0.8, 0.4))

		# Double Potion (二重の薬) - 投げ当てた相手の影が動き出す
		elif _targeting_item.id == "potion_double":
			if shadow_clone_manager:
				shadow_clone_manager.spawn_clone(hit_entity, 20)
			if has_node("/root/LogUI"):
				var dn = hit_entity.name
				if "enemy_name" in hit_entity: dn = hit_entity.enemy_name
				get_node("/root/LogUI").add_log("%s は %s に当たって砕けた！ %s の影が動き出した！" % [_targeting_item.name, dn, dn], Color(0.6, 0.6, 1.0))

		else:
			# Normal Thrown Damage
			var damage = 1
			if "attack" in _targeting_item and _targeting_item.attack > 0:
				# Weapons and offensive parts
				damage = _targeting_item.attack + player.strength + Might.of(player)
			elif "defense" in _targeting_item and _targeting_item.defense > 0:
				# Shields and armor
				damage = _targeting_item.defense * 2 + int((player.strength + Might.of(player)) * 0.5)
			elif _targeting_item.id in ["ring", "life_ring", "hunter_ring"]:
				# Rings / accessories
				damage = 2 + int(player.dexterity * 0.3)
			else:
				# Default light/soft items
				damage = 1
				
			damage = max(1, damage)
			
			# Critical Check
			var is_crit = false
			if player and "crit_rate" in player:
				if randf() < player.crit_rate:
					is_crit = true
					damage *= 2
			
			
			if has_node("/root/LogUI"):
				var entity_name = hit_entity.name
				if "enemy_name" in hit_entity: entity_name = hit_entity.enemy_name
				var crit_text = " (会心!)" if is_crit else ""
				get_node("/root/LogUI").add_log("%s を投げて %s に %d ダメージ！%s" % [_targeting_item.name, entity_name, damage, crit_text], Color.ORANGE)
			if is_instance_valid(hit_entity):
				hit_entity.take_damage(damage, player, ["normal"], is_crit)
	elif FallenItems.is_pit(self, hit_pos):
		spawn_world_item(_targeting_item, Vector2(hit_pos) * TILE_SIZE)
	else:
		# Drop item on ground
		var world_item = WorldItemScene.instantiate()
		world_item.position = Vector2(hit_pos) * TILE_SIZE
		world_item.set_item(_targeting_item)
		world_item.add_to_group("items")
		world_item.add_to_group("entities")
		add_child(world_item)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s が地面に落ちた。" % _targeting_item.name, Color.GRAY)
			
		# Trigger trap if item is thrown onto it
		if hazard_manager and _traps.has(hit_pos):
			hazard_manager.trigger_trap(hit_pos, world_item)

func _handle_pickup():
	var action_floor_epoch = _floor_epoch
	if not player: return
	
	var picked_any = false
	var items_at_feet = []
	var world_items = get_tree().get_nodes_in_group("items")
	var p_pos = player.position
	
	for wi in world_items:
		if is_instance_valid(wi) and not wi.is_queued_for_deletion() and wi is Node2D:
			if wi.position.distance_to(p_pos) < 16.0:
				if "item_data" in wi and wi.item_data:
					items_at_feet.append(wi)
	
	if items_at_feet.is_empty():
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("足元には何もない", Color.GRAY)
		return
		
	for wi in items_at_feet:
		if not is_instance_valid(wi) or wi.is_queued_for_deletion():
			continue
		if player.pickup_item(wi.item_data):
			wi.queue_free()
			picked_any = true
	
	if picked_any:
		await _end_player_turn(action_floor_epoch, "pickup")
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("インベントリがいっぱいで拾えない", Color.RED)

func _handle_talk():
	var npcs = get_tree().get_nodes_in_group("npcs") + get_tree().get_nodes_in_group("allies")
	var has_visible_npc = false
	
	for npc in npcs:
		if is_instance_valid(npc) and npc != player:
			# NPC/Ally is visible (within vision)
			if _can_player_recognize_entity(npc):
				has_visible_npc = true
				break
				
	if not has_visible_npc:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("話しかける相手が周りにいません。", Color.GRAY)
		return
		
	if target_manager:
		target_manager.start_talk_targeting(player.position)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("話しかける相手を選択してください (方向キー/クリックで指定, ENTER/Vキー/左クリックで決定, %s/右クリックでキャンセル)" % InputManager.cancel_key(), Color.YELLOW)

func _execute_talk_at(target_grid: Vector2i):
	var action_floor_epoch = _floor_epoch
	# Find npc or ally at target_grid
	var target_entity = null
	for entity in get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(entity) and not entity.is_in_group("items") and _can_player_recognize_entity(entity):
			var e_grid = tile_map.local_to_map(entity.position)
			if e_grid == target_grid:
				target_entity = entity
				break
				
	if not target_entity:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("そこには誰もいません。", Color.GRAY)
		return

	var entity_name = "誰か"
	if "enemy_name" in target_entity:
		entity_name = target_entity.enemy_name
	
	if target_entity.is_in_group("npcs") or target_entity.is_in_group("allies"):
		# Check if NPC is already an ally
		if target_entity.is_in_group("allies"):
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("%s: 「もう仲間だよ！」" % entity_name, Color(0.8, 1.0, 0.8))
			await _end_player_turn(action_floor_epoch, "talk")
			return
		
		# Check if NPC is weakened (HP <= 40%)
		var is_weakened = false
		if "hp" in target_entity and "max_hp" in target_entity:
			if target_entity.hp <= target_entity.max_hp * 0.4:
				is_weakened = true
				
		var npc_id = target_entity.enemy_id if "enemy_id" in target_entity else "default"
		var greeting = ""
		if is_weakened:
			match npc_id:
				"wanderer_swordsman", "放浪の剣士": greeting = "「ううっ、不覚にも魔物にやられてしまった... 傷が深くて動けん...」"
				"stray_mage", "はぐれ魔道士": greeting = "「あたた... 魔力も体力も底をついてしまった... 誰か助けてくれ...」"
				"villager", "村人": greeting = "「痛い、痛いよぉ……誰か、霊薬か癒やしの光で助けてください……」"
				"merchant", "商人": greeting = "「うう、商品も体もボロボロだ... 誰か助けてくれたら、お礼はするよ...」"
				"elder", "村の長老": greeting = "「ごほっ、ごほっ... 年寄りにはこの寒さは堪える... 誰か助けておくれ...」"
				"guard", "村の守備隊": greeting = "「くっ... 守備隊の誇りにかけて倒れるわけにはいかんが... もう限界だ...」"
				_: greeting = "「うう... 傷が痛む... 助けてくれ...」"
		else:
			match npc_id:
				"wanderer_swordsman", "放浪 of 剣士", "放浪の剣士": greeting = "「私は世界を旅する剣士だ。腕の立つ仲間を探しているのかい？」"
				"stray_mage", "はぐれ魔道士": greeting = "「私ははぐれ魔道士。何か用かい？ 魔法の研究で忙しいのだがね。」"
				"villager", "村人": greeting = "「こんにちは、旅の方。このあたりは魔物が多くて危険ですよ。」"
				"merchant", "商人": greeting = "「いらっしゃい！ 良い品が揃っているよ。見ていくだけでも歓迎さ！」"
				"elder", "村の長老": greeting = "「おお、旅の者よ。何か困ったことはないかね？」"
				"guard", "村の守備隊": greeting = "「ここは村の境界だ。警戒を怠るわけにはいかん。」"
				_: greeting = "「何か用かね？」"
				
		var cold = NpcCrime.greeting_override(self, target_entity)
		if cold != "" and not is_weakened:
			greeting = cold
		elif not is_weakened and campaign:
			var word = campaign.requests.greeting(target_entity)
			if word != "": greeting = word
		var roused = campaign.open_sky.rouse(target_entity) if campaign else ""
		if roused != "" and cold == "" and not is_weakened: greeting = roused
		# Build options array
		var options = []
		if is_weakened:
			options.append("助ける")
		else:
			# Those who distrust the player only settle what was already agreed.
			if campaign and (cold == "" or not campaign.requests.active_from(target_entity).is_empty()):
				options.append_array(campaign.requests.talk_options(target_entity))
			if VillageTrade.is_shopkeeper(self, target_entity): options.push_front(VillageTrade.OPTION)
			elif VillageTrade.can_trade(self, target_entity): options.append(VillageTrade.OPTION)
			if campaign and cold == "":
				for offer in campaign.works.offers(target_entity): options.insert(1 if VillageTrade.is_shopkeeper(self, target_entity) else 0, offer)
				options = campaign.open_sky.inn_offers(target_entity) + options
			options.append("仲間にする")
		options.append("やめておく")
		
		# Show dialog with customized title/greeting and options
		_talk_choice_npc = target_entity
		var game_ui = get_node_or_null("/root/GameUI")
		if game_ui and game_ui.has_method("show_dialog_menu"):
			# Format dialog title to show NPC Name & Greeting
			var dialog_title = "[%s]\n%s" % [entity_name, greeting]
			game_ui.show_dialog_menu(dialog_title, options)
		return
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s は話しかけられても反応しない..." % entity_name, Color(0.8, 0.8, 0.8))
	
	await _end_player_turn(action_floor_epoch, "talk")

var _talk_choice_npc = null

func _handle_dialog_choice(option: String):
	var action_floor_epoch = _floor_epoch
	if not _talk_choice_npc:
		return
	
	var npc = _talk_choice_npc
	_talk_choice_npc = null
	
	var entity_name = npc.enemy_name if "enemy_name" in npc else "誰か"
	
	if campaign and is_instance_valid(npc) and campaign.requests.handle_choice(npc, option):
		return
	if campaign and is_instance_valid(npc) and option in campaign.open_sky.inn_offers(npc):
		if campaign.open_sky.takes_bed(option): await campaign.slumber.stay(npc)
		return
	if campaign and is_instance_valid(npc) and option in campaign.works.offers(npc):
		if campaign.works.take(npc, option): await _end_player_turn(action_floor_epoch, "talk")
		return
	if option == VillageTrade.OPTION and is_instance_valid(npc):
		var trade_ui = get_node_or_null("/root/GameUI")
		if trade_ui: trade_ui.open_trade(self, npc)
	elif option == "仲間にする":
		_show_recruitment_demand(npc)
	elif option == "助ける":
		_help_npc(npc)
	elif option in ["100G払う", "80G払う", "30G払う", "150G払う", "120G払う", "50G払う"]:
		var cost = 50
		if option == "100G払う": cost = 100
		elif option == "80G払う": cost = 80
		elif option == "30G払う": cost = 30
		elif option == "150G払う": cost = 150
		elif option == "120G払う": cost = 120
		
		if player.gold >= cost:
			player.gold -= cost
			if PlayerUi:
				PlayerUi.update_gold(player.gold)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("%d ゴールドを支払いました。" % cost, Color.YELLOW)
			_recruit_npc(npc)
		else:
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("ゴールドが足りません！", Color.RED)
			await _end_player_turn(action_floor_epoch, "talk")
	elif option == "霊水を渡す":
		_recruit_with_item(npc, "ether", "霊水")
	elif option == "銀の金平糖を渡す":
		_recruit_with_item(npc, "silver_gummy", "銀の金平糖")
	elif option == "霊薬を渡す":
		var item_to_remove = null
		if player.equipment_component and player.equipment_component.bag_data:
			for item in player.equipment_component.bag_data.items:
				if item.id == "potion" or item.id == "high_potion":
					item_to_remove = item
					break
		if item_to_remove:
			player.equipment_component.bag_data.remove_item(item_to_remove)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("%s を渡した。" % item_to_remove.name, Color.YELLOW)
			_recruit_npc(npc)
		else:
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("癒やしの霊薬を持っていない。", Color.RED)
			await _end_player_turn(action_floor_epoch, "talk")
	elif option in ["キャンセル", "やめておく"]: # Esc sends キャンセル
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("話を切り上げた。", UiPalette.TEXT_DIM)
		await _end_player_turn(action_floor_epoch, "talk")

func _show_recruitment_demand(npc):
	var entity_name = npc.enemy_name if "enemy_name" in npc else "誰か"
	var npc_id = npc.enemy_id if "enemy_id" in npc else "default"
	
	_talk_choice_npc = npc # Save it again for the next dialog choice
	
	var demand_text = ""
	var options = []
	var refusal = NpcCrime.recruit_refusal(self, npc)
	if refusal != "":
		var refuse_ui = get_node_or_null("/root/GameUI")
		if refuse_ui and refuse_ui.has_method("show_dialog_menu"):
			refuse_ui.show_dialog_menu("[%s]
%s" % [entity_name, refusal], ["やめておく"])
		return
	
	match npc_id:
		"wanderer_swordsman", "放浪 of 剣士", "放浪の剣士":
			demand_text = "「私を雇うには 100 ゴールドが必要だが、払えるかい？」"
			options = ["100G払う", "やめておく"]
		"stray_mage", "はぐれ魔道士":
			demand_text = "「私を連れていきたいなら、研究資金として 80 ゴールド、あるいは「霊水」を1個譲ってほしいね。」"
			options = ["80G払う", "霊水を渡す", "やめておく"]
		"villager", "村人":
			demand_text = "「旅のお供をするには、支度金として 30 ゴールドか「銀の金平糖」をいただけないでしょうか？」"
			options = ["30G払う", "銀の金平糖を渡す", "やめておく"]
		"merchant", "商人":
			demand_text = "「商売を休んでお前さんについていくからには、保証金として 150 ゴールドもらうよ。」"
			options = ["150G払う", "やめておく"]
		"guard", "村の守備隊":
			demand_text = "「任務外で同行するとなれば、手当として 120 ゴールド必要だ。」"
			options = ["120G払う", "やめておく"]
		"elder", "村の長老":
			demand_text = "「老いた体を動かすのは骨が折れる。50 ゴールドか「癒やしの霊薬」を分けてくれんかのぉ？」"
			options = ["50G払う", "霊薬を渡す", "やめておく"]
		_:
			demand_text = "「旅のお供をするには、50 ゴールド必要じゃ。」"
			options = ["50G払う", "やめておく"]
			
	var game_ui = get_node_or_null("/root/GameUI")
	if game_ui and game_ui.has_method("show_dialog_menu"):
		var dialog_title = "[%s]\n%s" % [entity_name, demand_text]
		game_ui.show_dialog_menu(dialog_title, options)

func _recruit_with_item(npc, item_id: String, item_name: String):
	var action_floor_epoch = _floor_epoch
	var item_to_remove = null
	if player.equipment_component and player.equipment_component.bag_data:
		for item in player.equipment_component.bag_data.items:
			if item.id == item_id:
				item_to_remove = item
				break
	if item_to_remove:
		player.equipment_component.bag_data.remove_item(item_to_remove)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s を渡した。" % item_name, Color.YELLOW)
		_recruit_npc(npc)
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s を持っていません！" % item_name, Color.RED)
		await _end_player_turn(action_floor_epoch, "talk")

func _help_npc(npc):
	var action_floor_epoch = _floor_epoch
	var entity_name = npc.enemy_name if "enemy_name" in npc else "誰か"
	
	# Check for Potion / High Potion
	var potion_item = null
	if player.equipment_component and player.equipment_component.bag_data:
		for item in player.equipment_component.bag_data.items:
			if item.id == "potion" or item.id == "high_potion":
				potion_item = item
				break
				
	# Check for Heal Skill & MP
	var has_heal_skill = player.known_skills.has("heal")
	var has_enough_mp = player.mp >= 5
	
	var helped = false
	var method_used = ""
	
	if potion_item:
		# Consume potion
		player.equipment_component.bag_data.remove_item(potion_item)
		helped = true
		method_used = "potion"
	elif has_heal_skill and has_enough_mp:
		# Consume MP
		player.mp -= 5
		if PlayerUi:
			PlayerUi.update_mp(player.mp, player.max_mp)
		player._update_skill_ui()
		helped = true
		method_used = "heal"
		
	if helped:
		# Heal the NPC to full
		npc.heal(npc.max_hp - npc.hp)
		if campaign: campaign.requests.on_giver_lost(npc, true)
		
		# Make them an ally
		npc.add_to_group("allies")
		if npc.is_in_group("npcs"):
			npc.remove_from_group("npcs")
		if npc.has_method("set_ally"):
			npc.set_ally(player)
			
		# Log the result
		if has_node("/root/LogUI"):
			if method_used == "potion":
				get_node("/root/LogUI").add_log("癒やしの霊薬で %s を手当てした。" % entity_name, Color(0.3, 1.0, 0.3))
			else:
				get_node("/root/LogUI").add_log("癒やしの光で %s を手当てした。" % entity_name, Color(0.3, 1.0, 0.3))
			get_node("/root/LogUI").add_log("%s が仲間になった！" % entity_name, Color(0.0, 1.0, 0.5))
			
		# Visual effect on the NPC
		_spawn_skill_particles(npc.position + Vector2(16, 16), "heal", 0.6)
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s: 「うう……霊薬か、癒やしの光があれば……」" % entity_name, Color(0.8, 0.8, 0.8))
			get_node("/root/LogUI").add_log("手当ての手段（癒やしの霊薬か、癒やしの光とMP5）がない。", Color.RED)
			
	await _end_player_turn(action_floor_epoch, "talk")

func _recruit_npc(npc):
	var action_floor_epoch = _floor_epoch
	var entity_name = npc.enemy_name if "enemy_name" in npc else "誰か"
	
	# Check if NPC is already an ally
	if npc.is_in_group("allies"):
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s はすでに仲間だ" % entity_name, Color.GRAY)
		await _end_player_turn(action_floor_epoch, "talk")
		return
	
	if campaign: campaign.requests.on_giver_lost(npc, true)
	# Add NPC to allies group
	npc.add_to_group("allies")
	
	# Remove from npcs group if present
	if npc.is_in_group("npcs"):
		npc.remove_from_group("npcs")
	
	# Change NPC behavior to follow player
	if npc.has_method("set_ally"):
		npc.set_ally(player)
	
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("%s を仲間にした！" % entity_name, Color(0.0, 1.0, 0.5))
	
	await _end_player_turn(action_floor_epoch, "talk")


func _execute_skill(target_pos: Vector2):
	if not target_manager.targeting_skill: return
	var _targeting_skill = target_manager.targeting_skill
	player.look_toward(tile_map.local_to_map(target_pos))
	
	# Block input and hide line immediately
	_current_game_state = TurnPhase.ENEMY_TURN
	if target_manager and target_manager.path_line:
		target_manager.path_line.visible = false

	# CHARGE Logic
	if _targeting_skill.get("id", "") == "charge":
		_execute_charge_skill(target_pos)
		return
	
	# EXPLOSION / POINT Skill Logic
	if _targeting_skill.get("type", "") == "point":
		await _execute_point_skill(target_pos, _targeting_skill)
		return

	# DIRECTIONAL/PROJECTILE Skill Logic
	await _execute_directional_skill(target_pos, _targeting_skill)

func _get_line_points(start: Vector2i, end: Vector2i) -> Array:
	var points = []
	var x1 = start.x
	var y1 = start.y
	var x2 = end.x
	var y2 = end.y
	
	var dx = abs(x2 - x1)
	var dy = abs(y2 - y1)
	var sx = 1 if x1 < x2 else -1
	var sy = 1 if y1 < y2 else -1
	var err = dx - dy
	
	while true:
		points.append(Vector2i(x1, y1))
		if x1 == x2 and y1 == y2: break
		var e2 = 2 * err
		if e2 > -dy:
			err -= dy
			x1 += sx
		if e2 < dx:
			err += dx
			y1 += sy
	return points


func _create_star_texture(size: int = 8) -> Texture2D:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center = (size - 1) / 2.0
	for x in range(size):
		for y in range(size):
			var dx = abs(x - center)
			var dy = abs(y - center)
			# Star shape: narrow arms along axes, plus small center diamond
			if dx + dy <= center * 0.7 or (dx < 1.0 and dy < center) or (dy < 1.0 and dx < center):
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)

func _create_leaf_texture(size: int = 8) -> Texture2D:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center = (size - 1) / 2.0
	for x in range(size):
		for y in range(size):
			var dx = abs(x - center)
			var dy = abs(y - center)
			# Leaf / Almond shape: diamond with slightly tapered horizontal/vertical edges
			if dx + dy <= center * 1.25 and (dx <= center * 0.7 and dy <= center * 0.7):
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


func _create_plus_texture(size: int = 8) -> Texture2D:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center = (size - 1) / 2.0
	for x in range(size):
		for y in range(size):
			var dx = abs(x - center)
			var dy = abs(y - center)
			# Plus symbol shape
			if (dx < 1.5 and dy < center * 0.8) or (dy < 1.5 and dx < center * 0.8):
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)

func _create_diamond_texture(size: int = 8) -> Texture2D:
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center = (size - 1) / 2.0
	for x in range(size):
		for y in range(size):
			var dx = abs(x - center)
			var dy = abs(y - center)
			# Sharp diamond shape
			if dx + dy <= center:
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


func _spawn_skill_particles(pos: Vector2, particle_type: String, duration: float = 0.5):
	var particles = CPUParticles2D.new()
	particles.position = pos
	particles.emitting = true
	particles.one_shot = true
	particles.explosiveness = 0.8
	particles.amount = 25
	particles.lifetime = duration
	
	# Create fade-out gradient so particles dissolve beautifully
	var fade_gradient = Gradient.new()
	fade_gradient.set_color(0, Color(1, 1, 1, 1))
	fade_gradient.set_color(1, Color(1, 1, 1, 0))
	particles.color_ramp = fade_gradient
	
	match particle_type:
		"meteor":
			particles.color = Color(1.0, 0.2, 0.0, 1) # Bright red/orange
			particles.texture = _create_diamond_texture(8)
			particles.amount = 80
			particles.spread = 180.0
			particles.gravity = Vector2(0, -100)
			particles.initial_velocity_min = 150.0
			particles.initial_velocity_max = 300.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 4.0
			particles.explosiveness = 0.95
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -150.0
			particles.angular_velocity_max = 150.0
		"fire":
			particles.color = Color(1, 0.4, 0, 1) # Orange/Red
			particles.texture = _create_diamond_texture(8)
			particles.spread = 180.0
			particles.gravity = Vector2(0, -60)
			particles.initial_velocity_min = 40.0
			particles.initial_velocity_max = 80.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 2.5
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -120.0
			particles.angular_velocity_max = 120.0
		"lightning":
			particles.color = Color(1, 1, 0.5, 1) # Yellow white
			particles.texture = _create_star_texture(8)
			particles.amount = 30
			particles.spread = 180.0
			particles.gravity = Vector2.ZERO
			particles.initial_velocity_min = 100.0
			particles.initial_velocity_max = 150.0
			particles.scale_amount_min = 0.5
			particles.scale_amount_max = 2.0
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -400.0
			particles.angular_velocity_max = 400.0
		"crystal_reflect":
			particles.color = Color(0.4, 0.95, 1.0, 1.0)
			particles.texture = _create_star_texture(8)
			particles.amount = 35
			particles.spread = 180.0
			particles.gravity = Vector2.ZERO
			particles.initial_velocity_min = 60.0
			particles.initial_velocity_max = 140.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 3.0
			particles.explosiveness = 0.95
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -300.0
			particles.angular_velocity_max = 300.0
		"ice":
			particles.color = Color(0.7, 1.0, 1.0, 1) # Ice cyan
			particles.texture = _create_diamond_texture(8)
			particles.amount = 20
			particles.spread = 180.0
			particles.gravity = Vector2(0, 40)
			particles.initial_velocity_min = 20.0
			particles.initial_velocity_max = 50.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 2.5
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -100.0
			particles.angular_velocity_max = 100.0
		"water":
			particles.color = Color(0.2, 0.6, 1.0, 1) # Water blue
			particles.texture = _create_diamond_texture(8)
			particles.amount = 25
			particles.spread = 150.0
			particles.gravity = Vector2(0, 60)
			particles.initial_velocity_min = 60.0
			particles.initial_velocity_max = 120.0
			particles.scale_amount_min = 0.8
			particles.scale_amount_max = 2.0
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -150.0
			particles.angular_velocity_max = 150.0
		"web":
			particles.color = Color(0.9, 0.9, 0.9, 0.7) # Web white
			particles.texture = _create_diamond_texture(6)
			particles.amount = 15
			particles.spread = 180.0
			particles.gravity = Vector2(0, 0)
			particles.initial_velocity_min = 10.0
			particles.initial_velocity_max = 30.0
			particles.scale_amount_min = 0.8
			particles.scale_amount_max = 2.0
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -80.0
			particles.angular_velocity_max = 80.0
		"heal":
			particles.color = Color(0.6, 1.0, 0.6, 1) # Life green
			particles.texture = _create_plus_texture(10)
			particles.amount = 30
			particles.spread = 180.0
			particles.gravity = Vector2(0, -30)
			particles.initial_velocity_min = 30.0
			particles.initial_velocity_max = 60.0
			particles.scale_amount_min = 0.8
			particles.scale_amount_max = 2.0
			particles.explosiveness = 0.5 # Constant rise
			particles.angle_min = -45.0
			particles.angle_max = 45.0
			particles.angular_velocity_min = -60.0
			particles.angular_velocity_max = 60.0
		"hit_physical":
			particles.color = Color(1.0, 0.9, 0.4, 1.0) # Bright yellow spark
			particles.texture = _create_diamond_texture(8)
			particles.amount = 15
			particles.spread = 180.0
			particles.gravity = Vector2(0, 150) # Fall down slightly
			particles.initial_velocity_min = 80.0
			particles.initial_velocity_max = 140.0
			particles.scale_amount_min = 0.8
			particles.scale_amount_max = 2.0
			particles.explosiveness = 0.9
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -300.0
			particles.angular_velocity_max = 300.0
		"hit_player":
			particles.color = Color(1.0, 0.2, 0.2, 1.0) # Crimson sparks
			particles.texture = _create_diamond_texture(8)
			particles.amount = 12
			particles.spread = 180.0
			particles.gravity = Vector2(0, 180)
			particles.initial_velocity_min = 70.0
			particles.initial_velocity_max = 120.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 2.5
			particles.explosiveness = 0.95
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -250.0
			particles.angular_velocity_max = 250.0
		"levelup":
			particles.color = Color(1.0, 0.85, 0.2, 1.0) # Majestic golden glow stars
			particles.texture = _create_star_texture(12)
			particles.amount = 40
			particles.spread = 360.0 # Multi-directional spray
			particles.gravity = Vector2(0, -100) # Floating skywards
			particles.initial_velocity_min = 60.0
			particles.initial_velocity_max = 160.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 3.0
			particles.explosiveness = 0.35 # Spray fountain
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -250.0
			particles.angular_velocity_max = 250.0
		"blood":
			particles.color = Color(0.75, 0.0, 0.08, 1.0) # Dark crimson blood drops
			particles.texture = _create_diamond_texture(8)
			particles.amount = 30
			particles.spread = 130.0
			particles.gravity = Vector2(0, 120) # Fall downward like drops
			particles.initial_velocity_min = 60.0
			particles.initial_velocity_max = 110.0
			particles.scale_amount_min = 0.8
			particles.scale_amount_max = 2.2
			particles.explosiveness = 0.9
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -150.0
			particles.angular_velocity_max = 150.0
		"void":
			particles.color = Color(0.12, 0.05, 0.22, 1.0) # Very dark purple/black
			particles.texture = _create_diamond_texture(10)
			particles.amount = 40
			particles.spread = 360.0
			particles.gravity = Vector2(0, 0) # Dissolve in place
			particles.initial_velocity_min = 20.0
			particles.initial_velocity_max = 70.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 3.5
			particles.explosiveness = 0.8
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -100.0
			particles.angular_velocity_max = 100.0
		"dust":
			particles.color = Color(0.48, 0.38, 0.28, 1.0) # Dusty dirt brown
			particles.texture = _create_diamond_texture(10)
			particles.amount = 25
			particles.spread = 180.0
			particles.gravity = Vector2(0, -50) # Rise slowly
			particles.initial_velocity_min = 30.0
			particles.initial_velocity_max = 90.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 3.0
			particles.explosiveness = 0.85
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -120.0
			particles.angular_velocity_max = 120.0
		"leaf":
			particles.color = Color(0.2, 0.7, 0.3, 1.0) # Forest Green
			particles.texture = _create_leaf_texture(12)
			particles.amount = 25
			particles.spread = 120.0
			particles.gravity = Vector2(0, 80) # Float down slightly
			particles.initial_velocity_min = 40.0
			particles.initial_velocity_max = 90.0
			particles.scale_amount_min = 1.0
			particles.scale_amount_max = 2.5
			particles.explosiveness = 0.8
			particles.angle_min = -180.0
			particles.angle_max = 180.0
			particles.angular_velocity_min = -300.0
			particles.angular_velocity_max = 300.0
			
	add_child(particles)
	# Use a timer to clean up the particle node after it finishes
	get_tree().create_timer(duration + 0.5).timeout.connect(particles.queue_free)

# 血痕デカールを指定グリッドマスの床に描画する
# is_caster: プレイヤー側(true)はやや大きめ、着弾側(false)は標準サイズ
# persist: フロア遷移時に残り続けるかどうか
func _spawn_blood_decal(grid_pos: Vector2i, is_caster: bool, persist: bool = false) -> void:
	if grid_pos.x < 0 or grid_pos.x >= MAP_WIDTH or grid_pos.y < 0 or grid_pos.y >= MAP_HEIGHT:
		return

	var size = TILE_SIZE  # 32x32 ピクセル
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	# 背景は透明
	img.fill(Color(0, 0, 0, 0))

	var rng = RandomNumberGenerator.new()
	rng.randomize()

	# メインの血溜まり（中央に楕円状の大きな染み）
	var cx = size / 2.0
	var cy = size / 2.0
	var main_rx = rng.randf_range(7.0, 11.0) if is_caster else rng.randf_range(5.0, 9.0)
	var main_ry = rng.randf_range(5.0, 8.0)  if is_caster else rng.randf_range(3.5, 6.5)

	for px in range(size):
		for py in range(size):
			var dx = float(px) - cx
			var dy = float(py) - cy
			# 楕円判定
			if (dx * dx) / (main_rx * main_rx) + (dy * dy) / (main_ry * main_ry) <= 1.0:
				var alpha = rng.randf_range(0.75, 0.92)
				img.set_pixel(px, py, Color(0.55, 0.0, 0.05, alpha))

	# 飛び散った小さな血しぶき（3〜5 個）
	var splat_count = rng.randi_range(3, 5)
	for _i in range(splat_count):
		var sx = rng.randf_range(3.0, float(size) - 3.0)
		var sy = rng.randf_range(3.0, float(size) - 3.0)
		var sr = rng.randf_range(1.5, 3.5)
		for px in range(size):
			for py in range(size):
				var dx = float(px) - sx
				var dy = float(py) - sy
				if dx * dx + dy * dy <= sr * sr:
					var alpha = rng.randf_range(0.55, 0.80)
					img.set_pixel(px, py, Color(0.5, 0.0, 0.04, alpha))

	var decal = Sprite2D.new()
	decal.texture = ImageTexture.create_from_image(img)
	# タイルの中心に配置
	decal.position = Vector2(grid_pos) * TILE_SIZE + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0)
	# ランダムな回転で毎回異なる形に見せる
	decal.rotation = rng.randf_range(0.0, TAU)
	# 床レイヤーの上・エンティティの下
	decal.z_index = 1
	# フロア遷移時に一括削除できるようグループに追加
	if persist:
		decal.add_to_group("persistent_blood_decals")
	else:
		decal.add_to_group("blood_decals")
	add_child(decal)

func shake_camera(intensity: float, duration: float):
	if not camera: return
	
	# Shaking camera offset is clean and stable since it doesn't affect camera global coordinates follow-path logic
	var tween = create_tween()
	var shake_count = max(1, int(duration / 0.05))
	var shake_duration = duration / shake_count
	
	for i in range(shake_count):
		var offset = Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		tween.tween_property(camera, "offset", offset, shake_duration)
		
	# Smoothly return to center
	tween.tween_property(camera, "offset", Vector2.ZERO, shake_duration)



func reveal_map():
	# Reveal all tiles on the current floor (for mapping scroll)
	if _map_data.is_empty():
		return
	
	# Ensure visibility/exploration arrays are initialized
	if _visible_tiles.is_empty():
		_visible_tiles.resize(MAP_WIDTH)
		for x in range(MAP_WIDTH):
			_visible_tiles[x] = []
			_visible_tiles[x].resize(MAP_HEIGHT)
	if _explored_tiles.is_empty():
		_explored_tiles.resize(MAP_WIDTH)
		for x in range(MAP_WIDTH):
			_explored_tiles[x] = []
			_explored_tiles[x].resize(MAP_HEIGHT)
	
	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			_visible_tiles[x][y] = true
			_explored_tiles[x][y] = true
	
	_update_entity_visibility()
	_draw_map()

# --- Hazard & Special Skill System ---

func create_hazard(type: String, world_pos: Vector2):
	hazard_manager.create_hazard(type, world_pos)

func _spawn_hazard_visual(grid_pos: Vector2i, type: String):
	hazard_manager.spawn_hazard_visual(grid_pos, type)

func _process_hazards():
	hazard_manager.process_hazards()

func _remove_hazard_visual(grid_pos: Vector2i):
	hazard_manager.remove_hazard_visual(grid_pos)

func _execute_charge_skill(target_pos: Vector2):
	var action_floor_epoch = _floor_epoch
	# 根付き状態では突進（移動系スキル）を使えない
	if _is_rooted(player):
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("根付いて突進できない！", Color.YELLOW)
		if target_manager:
			target_manager.cancel_targeting()
		return
	var _targeting_skill = target_manager.targeting_skill
	# Charge Logic: Move player along path until hit
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	var line_points = _get_line_points(player_grid, target_grid)
	
	var stop_pos = player_grid
	var hit_entity = null
	var hit_wall = false
	
	var max_range = _targeting_skill.get("range", 4)
	
	for i in range(1, line_points.size()):
		if i > max_range: break
		
		var p = line_points[i]
		if p.x < 0 or p.x >= MAP_WIDTH or p.y < 0 or p.y >= MAP_HEIGHT: break
		
		if _map_data[p.x][p.y] in [CellType.WALL, CellType.WOOD_WALL] or _map_data[p.x][p.y] == CellType.DOOR_CLOSED or _map_data[p.x][p.y] == CellType.DOOR_LOCKED:
			hit_wall = true
			break
			
		# Check Enemy
		for enemy in get_tree().get_nodes_in_group("enemies"):
			var e_grid = tile_map.local_to_map(enemy.position)
			if e_grid == p:
				hit_entity = enemy
				break
		
		if hit_entity: break
		
		stop_pos = p # Valid step
	
	# Move Player
	var pixel_pos = Vector2(stop_pos) * TILE_SIZE
	
	# Animate Dash
	var tween = GridVisualMotion.slide(player, pixel_pos, 0.2)
	
	# Dust particles during dash
	_spawn_skill_particles(player.position, "web", 0.3) # Using web as dust
	
	await tween.finished
	
	# Impact particles if hit something
	if hit_entity or hit_wall:
		_spawn_skill_particles(pixel_pos + (Vector2(target_grid - stop_pos) * 16), "web", 0.4)
	
	# Update player internals (position already set by tween, but ensure snap?)
	player.position = pixel_pos
	_calculate_fov()
	_draw_map()
	
	# 影の行動記録（突進スキル）
	if shadow_clone_manager:
		shadow_clone_manager.record(player, {"type": "skill", "kind": "charge", "target_grid": stop_pos})
	
	# Apply Hit
	if hit_entity and is_instance_valid(hit_entity):
		var dmg = _calculate_skill_damage(_targeting_skill, hit_entity)
		hit_entity.take_damage(dmg, player)
		
		# The charge carries the target two tiles; walls and creatures in the
		# way take the impact, and the ground decides where it ends up.
		if _targeting_skill.get("knockback", false) and is_instance_valid(hit_entity) and hit_entity.hp > 0:
			var hit_grid = tile_map.local_to_map(hit_entity.position)
			var knock_dir = Vector2i(signi(hit_grid.x - player_grid.x), signi(hit_grid.y - player_grid.y))
			if knock_dir != Vector2i.ZERO and not _is_rooted(hit_entity):
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("%s を体当たりで吹っ飛ばした！" % (hit_entity.enemy_name if "enemy_name" in hit_entity else hit_entity.name), Color.ORANGE)
				await TerrainTactics.push(self, hit_entity, knock_dir, 2, player, TerrainTactics.SLAM_BASE + int(TerrainTactics.strength_of(player) / 2))
				if action_floor_epoch != _floor_epoch: return

	# MP Cost
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(_targeting_skill, false)

	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:charge")

func report_player_crime(crime_type: String, victim, perpetrator):
	if crime_type != "assault_neutral" or perpetrator != player:
		return

	var victim_grid = tile_map.local_to_map(victim.position)
	var witnesses = 0
	for witness in get_tree().get_nodes_in_group("npcs"):
		if not is_instance_valid(witness) or witness == victim:
			continue
		if not witness.is_npc or witness.is_in_group("allies"):
			continue
		if witness.has_method("is_blinded") and witness.is_blinded():
			continue

		var witness_grid = tile_map.local_to_map(witness.position)
		var vision_range = 3 if _steam_tiles.has(witness_grid) else 8
		if Vector2(witness_grid).distance_to(Vector2(victim_grid)) > vision_range:
			continue
		if not _has_line_of_sight(witness_grid, victim_grid):
			continue

		witness.fear = clampi(witness.fear + 15, 0, 100)
		witness.affection = clampi(witness.affection - 10, -100, 100)
		if witness.affection <= -50 and witness.has_method("_make_hostile"):
			witness._make_hostile()
		witnesses += 1

	if witnesses > 0 and has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log(
			"%d人の中立NPCがあなたの暴行を目撃した。" % witnesses,
			Color(1.0, 0.55, 0.2)
		)

func _has_line_of_sight(from_grid: Vector2i, to_grid: Vector2i) -> bool:
	if not _is_grid_in_bounds(from_grid) or not _is_grid_in_bounds(to_grid): return false
	var line_points = _get_line_points(from_grid, to_grid)
	if _get_height_occluder(from_grid, to_grid, Callable(), line_points) != Vector2i(-1, -1): return false
	for p in line_points:
		if p == from_grid or p == to_grid: continue
		if _map_data[p.x][p.y] in [CellType.WALL, CellType.WOOD_WALL] or _map_data[p.x][p.y] == CellType.DOOR_CLOSED or _map_data[p.x][p.y] == CellType.DOOR_LOCKED or _map_data[p.x][p.y] in [CellType.TREE, CellType.TREE_FRUIT, CellType.ROCK] or _steam_tiles.has(p):
			return false
	return true

func _execute_enemy_skill(enemy, target_grid: Vector2i):
	var skill_id = enemy.skill_id
	# Basic skill lookup
	var skill_data = SkillDatabase.get_skill_by_id(skill_id)
	if skill_data.is_empty(): return
	
	enemy.skill_cooldown = enemy.max_skill_cooldown
	
	print(enemy.name, " uses ", skill_data.name)
	if has_node("/root/LogUI"):
		var e_name = enemy.name
		if "enemy_name" in enemy: e_name = enemy.enemy_name
		get_node("/root/LogUI").add_log("%s が %s を放った！" % [e_name, skill_data.name], Color.RED)

	# Projectile Animation
	var start_pos = enemy.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var end_pos = Vector2(target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	var projectile = Sprite2D.new()
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var color = Color.MAGENTA
	if skill_id == "web_shot": color = Color.WHITE
	elif skill_id == "fireball": color = Color.RED
	elif skill_id == "arrow_shot": color = Color.BROWN
	
	img.fill(rect_circle(8,8, 4, color)) 
	# Actually rect_circle returns color? helper needed or just fill
	img.fill(color)
	
	projectile.texture = ImageTexture.create_from_image(img)
	projectile.position = start_pos
	add_child(projectile)
	
	var tween = create_tween()
	tween.tween_property(projectile, "position", end_pos, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tween.finished
	projectile.queue_free()
	
	# Particles
	var p_type = "fire"
	if skill_id == "web_shot": p_type = "web"
	elif skill_id == "lightning": p_type = "lightning"
	
	_spawn_skill_particles(end_pos, p_type, 0.4)
	
	# Apply Damage
	var dmg = skill_data.get("damage", 0)
	player.take_damage(dmg, enemy)
	
	# Apply Effect
	var effect = skill_data.get("effect", "")
	if effect == "paralyze":
		if player.has_method("apply_status_effect"):
			player.apply_status_effect("paralysis", 3)
	elif effect == "burn":
		# Player burn logic
		if player.has_method("take_damage"):
			player.take_damage(1) # Immediate burn dmg? Or status?
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("炎に包まれた！", Color.ORANGE)
	elif effect == "scramble":
		if player.equipment_component and player.equipment_component.equipment_data:
			if player.equipment_component.equipment_data.has_method("scramble"):
				var dropped = player.equipment_component.equipment_data.scramble()
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("インベントリをかき回された！", Color.VIOLET)
					
				for item in dropped:
					spawn_world_item(item, player.position)
					
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("%s が溢れて地面に落ちた！" % item.name, Color.RED)

func rect_circle(cx, cy, r, color) -> Color:
	return color

func _get_visible_enemies_check() -> Array:
	var visible_enemies = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if _can_player_recognize_entity(enemy):
			visible_enemies.append(enemy)
	return visible_enemies

func _load_game(target_path: String = "") -> bool:
	var start_time = Time.get_ticks_msec()
	print("[Load] Start load_game")
	var save_mgr = get_node_or_null("/root/SaveManager")
	if not save_mgr:
		print("[Load] Error: SaveManager not found")
		return false
	var save_data = save_mgr.load_game() if target_path == "" else save_mgr.load_game(target_path)
	if save_data.is_empty():
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("ロードに失敗しました", Color.RED)
		print("[Load] Error: Save data is empty")
		return false
	
	print("[Load] Clearing existing game state... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	if corpse_manager: corpse_manager.clear_all()
	# Clear existing game state
	get_tree().call_group("enemies", "queue_free")
	get_tree().call_group("npcs", "queue_free")
	get_tree().call_group("allies", "queue_free")
	get_tree().call_group("items", "queue_free")
	get_tree().call_group("torches", "queue_free")
	get_tree().call_group("hazard_visuals", "queue_free")
	
	# Wait one frame for queue_free cleanup to register
	await get_tree().process_frame
	print("[Load] Existing state cleared. (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	
	# Load world state
	var world_data = save_data.get("world", {})
	if campaign:
		campaign.restore(world_data.get("campaign", {}))
		campaign.requests.unsettle()
	current_floor = int(world_data.get("current_floor", 1))
	_current_branch = int(world_data.get("current_branch", 0))
	_is_on_world_map = world_data.get("is_on_world_map", false)
	_world_map_data = _deserialize_world_map(world_data.get("world_map_data", []))
	_world_player_pos = Vector2i(
		world_data.get("world_player_pos_x", 0),
		world_data.get("world_player_pos_y", 0)
	)
	_starting_village_pos = Vector2i(
		world_data.get("starting_village_pos_x", 0),
		world_data.get("starting_village_pos_y", 0)
	)
	
	_beyond_sight.clear()
	print("[Load] Deserializing map data... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	# Deserialize map
	_map_data = _deserialize_map(world_data.get("map_data", []), false)
	DungeonSites.restore(self, world_data.get("dungeon_sites", null))
	run_id = int(world_data.get("run_id", run_id))
	land_seed = int(world_data.get("land_seed", 0))
	JourneyRecord.unpack(self, world_data.get("journey", {}), campaign.elapsed_turns if campaign else 0)
	_height_data = ElevationMap.normalize(world_data.get("height_data", []), MAP_WIDTH, MAP_HEIGHT)
	_liquid_state.clear()
	for entry in world_data.get("liquid_state", []):
		var pos = Vector2i(int(entry.x), int(entry.y))
		if _is_grid_in_bounds(pos):
			_liquid_state[pos] = {"kind": int(entry.kind), "volume": int(entry.volume), "ground": int(entry.ground)}
	var compressed_explored = world_data.get("explored_tiles", [])
	if save_mgr and save_mgr.has_method("decompress_explored_tiles"):
		_explored_tiles = save_mgr.decompress_explored_tiles(compressed_explored, MAP_WIDTH, MAP_HEIGHT)
	else:
		_explored_tiles = _deserialize_map(compressed_explored, true)
	
	# Initialize visibility
	_visible_tiles = []
	_visible_tiles.resize(MAP_WIDTH)
	for x in range(MAP_WIDTH):
		_visible_tiles[x] = []
		_visible_tiles[x].resize(MAP_HEIGHT)
		for y in range(MAP_HEIGHT):
			_visible_tiles[x][y] = false
	
	print("[Load] Deserializing player stats... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	# Load player state
	var player_data = save_data.get("player", {})
	_deserialize_player(player, player_data)
	
	# Setup pathfinding with loaded map; paths keep clear of the traps already found
	_restore_floor_state(world_data.get("floor_state", {}))
	if campaign: campaign.lamps.lay_again()
	_setup_pathfinding()
	
	await get_tree().process_frame
	print("[Load] Spawning enemies... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	
	# Load enemies
	var enemies = world_data.get("enemies", [])
	for i in range(enemies.size()):
		_deserialize_enemy(enemies[i])
		await get_tree().process_frame

	print("[Load] Spawning NPCs... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	# Load NPCs
	var npcs = world_data.get("npcs", [])
	for i in range(npcs.size()):
		var npc_data = npcs[i]
		npc_data["is_npc"] = true
		_deserialize_enemy(npc_data)
		await get_tree().process_frame
	
	print("[Load] Spawning items on ground... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	if corpse_manager: corpse_manager.restore(world_data.get("corpses", []), world_data.get("fallen_corpses", {}))
	if world_objects: world_objects.restore(world_data.get("world_objects", []))
	if terrain_features: terrain_features.restore(world_data.get("terrain_features", []))

	# Load world items
	FallenItems.restore(self, world_data.get("fallen_items", []))
	var items = world_data.get("items", [])
	for i in range(items.size()):
		_deserialize_world_item(items[i])
		await get_tree().process_frame

	print("[Load] Spawning torches... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	# Load torches
	for torch_data in world_data.get("torches", []):
		var torch = TorchScene.instantiate()
		torch.position = Vector2(torch_data.x, torch_data.y)
		torch.add_to_group("torches")
		torch.visible = false 
		add_child(torch)
	
	print("[Load] Loading hazards... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	# Hazards of older saves; newer ones keep them in floor_state
	for hazard_data in world_data.get("hazards", []):
		var grid_pos = Vector2i(int(hazard_data["x"]), int(hazard_data["y"]))
		_hazards[grid_pos] = {
			"type": hazard_data["type"],
			"duration": int(hazard_data["duration"]),
			"damage": int(hazard_data["damage"])
		}
		_spawn_hazard_visual(grid_pos, hazard_data["type"])
	
	# Load environmental effects
	_burning_grass.clear()
	for data in world_data.get("burning_grass", []):
		var pos = Vector2i(int(data["x"]), int(data["y"]))
		var entry = data.duplicate()
		entry.erase("x")
		entry.erase("y")
		_burning_grass[pos] = entry
	
	_frozen_tiles.clear()
	for data in world_data.get("frozen_tiles", []):
		var pos = Vector2i(int(data["x"]), int(data["y"]))
		var entry = data.duplicate()
		entry.erase("x")
		entry.erase("y")
		_frozen_tiles[pos] = entry
	
	_steam_tiles.clear()
	for data in world_data.get("steam_tiles", []):
		var pos = Vector2i(int(data["x"]), int(data["y"]))
		var entry = data.duplicate()
		entry.erase("x")
		entry.erase("y")
		_steam_tiles[pos] = entry
	
	await get_tree().process_frame
	print("[Load] Redrawing map and lighting... (Elapsed: %d ms)" % (Time.get_ticks_msec() - start_time))
	
	# Update visibility manager with loaded references
	if visibility_manager:
		visibility_manager.map_data = _map_data
		visibility_manager.visible_tiles = _visible_tiles
		visibility_manager.explored_tiles = _explored_tiles
		visibility_manager.burning_grass = _burning_grass
		visibility_manager.frozen_tiles = _frozen_tiles
		visibility_manager.steam_tiles = _steam_tiles
		visibility_manager.calculate_fov()
		visibility_manager.draw_map()

	# Update visuals
	_update_lighting_for_map_type()

	# ロード直後の安全対策: ローカルマップだけ視界の明るさを揃える
	if not _is_on_world_map and is_instance_valid(player):
		var p_light = player.get_node_or_null("PointLight2D")
		if p_light:
			p_light.visible = true
			if "enabled" in p_light:
				p_light.enabled = true
			_apply_floor_lighting(p_light, get_node_or_null("CanvasModulate"))
			await get_tree().process_frame
			# フレーム後に再度適用（レンダリング初期化のタイミング問題対策）
			p_light.visible = true
			if "enabled" in p_light:
				p_light.enabled = true
			_apply_floor_lighting(p_light, get_node_or_null("CanvasModulate"))

	if _is_on_world_map:
		_draw_world_map()
	else:
		_calculate_fov()
		_draw_map()

	# Update UI
	if PlayerUi:
		if _is_on_world_map:
			PlayerUi.update_floor("ワールド")
		else:
			PlayerUi.update_floor(current_floor, _current_branch)
		PlayerUi.update_hp(player.hp, player.max_hp)
		PlayerUi.update_mp(player.mp, player.max_mp)
		PlayerUi.update_level(player.level)
		if ("ammo_inventory" in player and player.ammo_inventory != null):
			PlayerUi.update_ammo(player.ammo_inventory)
	
	# Force camera update
	camera.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	camera.reset_smoothing()
	announce_area()
	
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("ゲームをロードしました", Color.CYAN)
	
	_current_game_state = TurnPhase.PLAYER_TURN
	if _is_on_world_map: travel.open()
	print("[Load] Load complete! (Total Time: %d ms)" % (Time.get_ticks_msec() - start_time))
	player.call_deferred("_show_growth_selection")
	if campaign: campaign.call_deferred("after_load")
	return true

func _deserialize_map(map_array: Array, is_bool_map: bool = false) -> Array:
	var map = []
	map.resize(MAP_WIDTH)
	for x in range(MAP_WIDTH):
		map[x] = []
		map[x].resize(MAP_HEIGHT)
		for y in range(MAP_HEIGHT):
			if x < map_array.size() and y < map_array[x].size():
				var val = map_array[x][y]
				if is_bool_map:
					# Force to boolean
					if val is bool:
						map[x][y] = val
					else:
						map[x][y] = bool(val)
				else:
					# Force to integer (enum)
					map[x][y] = int(val)
			else:
				# Default values if missing
				if is_bool_map:
					map[x][y] = false
				else:
					map[x][y] = CellType.WALL
	return map

func _deserialize_player(p, data: Dictionary):
	if is_instance_valid(p._growth_selection): p._growth_selection.close()
	p.pending_growth_choices = maxi(0, int(data.get("pending_growth_choices", 0)))
	p.last_action_id = str(data.get("last_action_id", ""))
	p._pending_action_id = ""
	p.pending_connector_choices = maxi(0, int(data.get("pending_connector_choices", p.pending_growth_choices)))
	var saved_affinity = data.get("connector_affinity", {})
	for color in ["red", "blue", "yellow", "purple"]:
		p.connector_affinity[color] = maxi(0, int(saved_affinity.get(color, 0)))
	if "is_moving" in p:
		p.is_moving = false
	# 0. Load Class
	var gs = p.get_node_or_null("/root/GameState")
	if gs and data.has("player_name"): gs.player_name = str(data["player_name"])
	if gs and data.has("custom_growth_rates"): gs.custom_growth_rates = data["custom_growth_rates"].duplicate()
	for stat in p._growth_accumulators: p._growth_accumulators[stat] = float(data.get("growth_accumulators", {}).get(stat, 0.0))
	if gs and data.has("player_class"):
		gs.player_class = data["player_class"]
		if p.has_method("_load_class_sprite"):
			p._load_class_sprite()
			
	# 1. Basic Stats
	p.strength = data.get("strength", 1)
	p.dexterity = data.get("dexterity", 1)
	p.intelligence = data.get("intelligence", 1)
	p.level = data.get("level", 1)
	p.exp = data.get("exp", 0)
	p.exp_to_next_level = data.get("exp_to_next_level", 10)
	p.gold = data.get("gold", 0)
	p.hunger = data.get("hunger", 100)
	p.max_hunger = data.get("max_hunger", 100)
	p.drowsiness = clampi(int(data.get("drowsiness", 0)), 0, p.Drowsiness.LIMIT)
	p.nodding = clampi(int(data.get("nodding", p.Drowsiness.NODS_AFTER)), 1, p.Drowsiness.NODS_AFTER)
	p.asleep = ""
	p.position = Vector2(data.get("position_x", 0), data.get("position_y", 0))
	p.level_hp_bonus = data.get("level_hp_bonus", 0)
	p.level_mp_bonus = data.get("level_mp_bonus", 0)
	p.initial_hp_bonus = data.get("initial_hp_bonus", 0)
	p.initial_mp_bonus = data.get("initial_mp_bonus", 0)
	p._base_can_swim = data.get("base_can_swim", false)
	p.turn_counter = data.get("turn_counter", 0)
	p.notoriety = int(data.get("notoriety", 0))
	# Before the equipment goes on: what it makes must already count as known.
	p.discovered_reactions.clear()
	for id in data.get("discovered_reactions", []): p.discovered_reactions.append(str(id))
	p.link_state = data.get("link_state", {}).duplicate(true)
	p.turns_since_damage = data.get("turns_since_damage", 0)
	p.status_effects = data.get("status_effects", {}).duplicate(true)
	p.skill_cooldowns = data.get("skill_cooldowns", {}).duplicate(true)
	p.ranged_weapon_cooldown = data.get("ranged_weapon_cooldown", 0)
	p.bonus_action_available = data.get("bonus_action_available", false)
	p.ranged_weapon_shots_fired = data.get("ranged_weapon_shots_fired", 0)
	
	# 2. Skills (Typed Array)
	p.base_known_skills.clear()
	var saved_skills = data.get("base_known_skills", [])
	for skill_id in saved_skills:
		if not skill_id in Traits.WERE_SKILLS: p.base_known_skills.append(skill_id)
	p.shortcuts.clear() # older saves have none: the keys then follow the order of learning, as they did
	for id in data.get("shortcuts", []): if p.shortcuts.size() < p.SHORTCUT_KEYS: p.shortcuts.append("" if str(id) in Traits.WERE_SKILLS else str(id))
	p.skill_goal = str(data.get("skill_goal", ""))
	p.scooped = data.get("scooped", {})
	if p.scooped.has("name"): p.scooped.name = OldNames.of_thing(str(p.scooped.name)) if p.scooped.kind in [TerrainScoop.ITEM, TerrainScoop.OBJECT] else OldNames.renewed(str(p.scooped.name))
	
	# 3. Equipment (Load this BEFORE setting HP/MP to ensure max caps are up to date)
	if p.equipment_component:
		var equipment_data = data.get("equipment", {})
		var bag_data = data.get("bag", {})
		
		# Clear existing
		p.equipment_component.equipment_data.clear()
		p.equipment_component.bag_data.size.x = clampi(int(data.get("bag_columns", 10)), 10, 16)
		p.equipment_component.bag_data.clear()
		
		# Load equipment items
		var unequippable_items: Array[BaseItem] = []
		for item_dict in equipment_data.get("items", []):
			var item = _deserialize_item(item_dict)
			if item:
				if not item.is_equippable():
					unequippable_items.append(item)
				else:
					p.equipment_component.equipment_data.add_item(item)
		
		# Load bag items
		for item_dict in bag_data.get("items", []):
			var item = _deserialize_item(item_dict)
			if item:
				p.equipment_component.bag_data.add_item(item)
		# Preserve existing bag placements before returning formerly equipped consumables.
		for item in unequippable_items:
			item.grid_position = Vector2i(-1, -1)
			if not p.equipment_component.add_to_bag(item):
				spawn_world_item(item, p.position)
	
	# 4. HP/MP (Set LAST so intermediate equipment changes don't cap them incorrectly)
	p.max_hp = data.get("max_hp", 10)
	p.hp = data.get("hp", p.max_hp)
	p.deep_wound = data.get("deep_wound", 0)
	p.max_mp = data.get("max_mp", 5)
	p.mp = data.get("mp", p.max_mp)
	
	if p.has_method("_update_ui_weapon"):
		p._update_ui_weapon()

func _deserialize_item(item_dict: Dictionary) -> BaseItem:
	# Get shape from dict and convert to Vector2i array
	var raw_shape = item_dict.get("shape", [])
	var shape: Array[Vector2i] = []
	var width = 1
	var height = 1
	
	if raw_shape is Array:
		var max_x = 0
		var max_y = 0
		for cell in raw_shape:
			var v = Vector2i(-1, -1)
			if cell is Vector2i:
				v = cell
			elif cell is Dictionary and cell.has("x") and cell.has("y"):
				v = Vector2i(int(cell.x), int(cell.y))
			elif cell is Array and cell.size() >= 2:
				v = Vector2i(int(cell[0]), int(cell[1]))
			
			if v != Vector2i(-1, -1):
				shape.append(v)
				max_x = max(max_x, v.x)
				max_y = max(max_y, v.y)
				
		width = max_x + 1
		height = max_y + 1
	
	var item = BaseItem.new(
		item_dict.get("id", ""),
		OldNames.of_thing(str(item_dict.get("name", ""))),
		null,
		item_dict.get("equipment_type", item_dict.get("type", -1)),  # Support both old and new format
		width,
		height,
		OldNames.about_thing(str(item_dict.get("description", ""))),
		shape
	)
	
	item.attack = item_dict.get("attack", 0)
	item.defense = item_dict.get("defense", 0)
	item.grid_position = Vector2i(item_dict.get("grid_x", -1), item_dict.get("grid_y", -1))
	item.strength = item_dict.get("strength", 0)
	item.dexterity = item_dict.get("dexterity", 0)
	item.intelligence = item_dict.get("intelligence", 0)
	item.max_hp = item_dict.get("max_hp", 0)
	item.max_mp = item_dict.get("max_mp", 0)
	item.value = item_dict.get("value", 0)
	item.rarity = item_dict.get("rarity", 0)
	item.prefix_name = item_dict.get("prefix_name", "")
	item.suffix_name = item_dict.get("suffix_name", "")
	item.generated_level = item_dict.get("generated_level", 0)
	item.auto_pickup_ignored = bool(item_dict.get("auto_pickup_ignored", false))
	item.effects = item_dict.get("effects", {}).duplicate(true)
	
	# Proper handling for typed array Arary[String]
	item.granted_skills.clear()
	var skills = item_dict.get("granted_skills", [])
	for s in skills:
		if str(s) in Traits.WERE_SKILLS: item.effects[str(s)] = true
		else: item.granted_skills.append(str(s))

	# Older generators mistook consumable effects for equipment affixes.
	var base_id = item.id.split("_generated_")[0]
	var definition = ItemDatabase.get_item_by_id(base_id)
	if definition:
		item.equipment_type = definition.equipment_type
		# What a consumable does is not stored with it, so neither is the text about it.
		if not definition.is_equippable(): item.description = definition.description
		if not definition.is_equippable() and item.id != base_id:
			var saved_position = item.grid_position
			var ignored = item.auto_pickup_ignored
			item = definition.duplicate(true) as BaseItem
			item.grid_position = saved_position
			item.auto_pickup_ignored = ignored
	# Nor is how much it restores, which older saves may have wrong.
	var stored = {} if definition and not definition.is_equippable() else item_dict
	item.heal = int(stored.get("heal", definition.heal if definition else 0))
	item.restore_mp = int(stored.get("restore_mp", definition.restore_mp if definition else 0))
	item.restore_hunger = int(stored.get("restore_hunger", definition.restore_hunger if definition else 0))
	if item_dict.has("connectors"):
		item.connectors.assign(item_dict["connectors"].duplicate(true))
		item.connectors_initialized = true
		item.ensure_connectors() # Also strips any invalid consumable connectors.
	else:
		# Old saves lack connector layouts. Reconstruct them consistently, once.
		var legacy_rng = RandomNumberGenerator.new()
		legacy_rng.seed = hash("%s|%s|%s" % [item.id, str(item.shape), str(item.grid_position)])
		item.ensure_connectors(legacy_rng)
	if str(item_dict.get("stolen_at", "")) != "":
		item.set_meta(VillageLife.STOLEN_AT, str(item_dict.stolen_at))
	if str(item_dict.get("owner_tag", "")) != "":
		VillageLife.mark_owned(item, str(item_dict.owner_tag), str(item_dict.get("owner_name", "誰か")))
	
	return item

func _deserialize_enemy(enemy_data: Dictionary):
	var saved_is_npc = enemy_data.get("is_npc", false) == true
	var enemy_id = str(enemy_data.get("enemy_id", enemy_data.get("enemy_name", "")))
	if enemy_id == "":
		enemy_id = "NPC" if saved_is_npc else "雑魚虫"
	
	# 全エネミーに共通のシーンを使用（ステータスはDBから読み込む）
	var enemy_scene = EnemyScene
	var enemy = enemy_scene.instantiate()
	
	# Restore Static Data from Database first (Sprites, Colors, etc.)
	var def = EnemyDatabase.get_enemy_def(enemy_id)
	if not def.is_empty():
		enemy.apply_definition(def)
	else:
		enemy.enemy_name = str(enemy_data.get("enemy_name", "NPC" if saved_is_npc else "雑魚虫"))
		enemy.enemy_id = enemy_id
		if saved_is_npc:
			enemy.sprite_path = ""
	
	# Restore sprite_path from save data if present
	if "sprite_path" in enemy_data and enemy_data["sprite_path"] != "":
		enemy.sprite_path = enemy_data["sprite_path"]
	
	# Restore Dynamic Data from Save
	enemy.position = Vector2(enemy_data.get("position_x", 0), enemy_data.get("position_y", 0))
	
	if "attack" in enemy_data: enemy.attack_power = int(enemy_data["attack"])
	if "defense" in enemy_data: enemy.defense = int(enemy_data["defense"])
	if "hp" in enemy_data: enemy.hp = enemy_data["hp"]
	enemy.flame_charge = clampi(int(enemy_data.get("flame_charge", 0)), 0, 3)
	Mimic.unpack(enemy, enemy_data.get("mimic", {}), _deserialize_item)
	if not saved_is_npc: FurnaceHeat.unpack(enemy, enemy_data.get("heat", {}), self)
	if "max_hp" in enemy_data: enemy.max_hp = enemy_data["max_hp"] # Persist max hp changes
	if "fear" in enemy_data: enemy.fear = int(enemy_data["fear"])
	enemy.noticed_player = bool(enemy_data.get("noticed_player", false))
	enemy.unseen_turns = int(enemy_data.get("unseen_turns", 0))
	if "affection" in enemy_data: enemy.affection = int(enemy_data["affection"])
	if "is_hostile_to_player_only" in enemy_data:
		enemy.is_hostile_to_player_only = bool(enemy_data["is_hostile_to_player_only"])
	if "status_effects" in enemy_data: enemy.status_effects = enemy_data["status_effects"].duplicate(true)
	enemy.owner_tag = str(enemy_data.get("owner_tag", ""))
	enemy.theft_anger = float(enemy_data.get("theft_anger", 0.5))
	enemy.home_rect = enemy_data.get("home_rect", Rect2i())
	if int(enemy_data.get("thefts_seen", 0)) > 0: enemy.set_meta("thefts_seen", int(enemy_data.thefts_seen))
	if "skill_cooldown" in enemy_data: enemy.skill_cooldown = enemy_data["skill_cooldown"]
	if "skill_id" in enemy_data: enemy.skill_id = str(enemy_data["skill_id"])
	if "attack_range" in enemy_data: enemy.attack_range = int(enemy_data["attack_range"])
	if "max_skill_cooldown" in enemy_data:
		enemy.max_skill_cooldown = int(enemy_data["max_skill_cooldown"])
	
	if not def.is_empty():
		enemy.apply_behavior_definition(def)
		enemy.enemy_id = str(def.get("id", enemy_id))
		if not saved_is_npc: Epithets.unpack(enemy, enemy_data.get("titles", {}))

	enemy.is_npc = saved_is_npc
	if saved_is_npc:
		# The trade someone follows shows in their name (鍛冶屋, 宿の主人), not in their id.
		if str(enemy_data.get("enemy_name", "")) != "": enemy.enemy_name = str(enemy_data.enemy_name)
		enemy.trade_state = enemy_data.get("trade_state", {}).duplicate()
		if not enemy.trade_state.is_empty():
			enemy._inventory_initialized = true
			for goods in enemy_data.get("goods", []): enemy.inventory_items.append(_deserialize_item(goods))
		enemy.add_to_group("npcs")
	else:
		enemy.add_to_group("enemies")
	enemy.add_to_group("entities")
	add_child(enemy)
	if enemy_data.get("is_ally", false) == true:
		enemy.add_to_group("allies")
		if enemy.has_method("set_ally") and player:
			enemy.set_ally(player)
	# Trigger visibility update immediately? Handled by next frame FOV calc.
	return enemy

func _deserialize_world_item(item_data: Dictionary):
	var world_item = WorldItemScene.instantiate()
	world_item.position = Vector2(item_data.get("position_x", 0), item_data.get("position_y", 0))
	
	var item = _deserialize_item(item_data.get("item", {}))
	# Older saves may hold things hovering over a pit.
	var grid = FallenItems.grid_of(world_item)
	if FallenItems.is_pit(self, grid) and FallenItems.drop(self, item, grid):
		world_item.free()
		return
	world_item.position = Vector2(grid) * TILE_SIZE # older saves are a few pixels off
	world_item.set_item(item)
	
	world_item.add_to_group("items")
	world_item.add_to_group("entities")
	add_child(world_item)

func get_item_at_player_position():
	"""Check if there's already an item at player's current position"""
	var player_grid = tile_map.local_to_map(player.position)
	for world_item in get_tree().get_nodes_in_group("items"):
		if not is_instance_valid(world_item) or world_item.is_queued_for_deletion():
			continue
		if not (world_item is Node2D):
			continue
		var item_grid = tile_map.local_to_map(world_item.position)
		if item_grid == player_grid:
			return world_item
	return null

func get_item_at_grid(grid_pos: Vector2i) -> Node2D:
	for item in get_tree().get_nodes_in_group("items"):
		if not is_instance_valid(item) or item.is_queued_for_deletion():
			continue
		if not (item is Node2D):
			continue
		var item_pos = tile_map.local_to_map(item.position)
		if item_pos == grid_pos:
			return item
	return null

# The free tile for a dropped thing: the one asked for, else the closest one that
# can be walked to from there, so that nothing ends up behind a wall.
func find_nearest_empty_cell(start_grid: Vector2i, max_radius: int = 3) -> Vector2i:
	var seen = {start_grid: true}
	var queue: Array[Vector2i] = [start_grid]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if _is_grid_valid_for_item(cell) and get_item_at_grid(cell) == null:
			return cell
		for step in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT]:
			var next: Vector2i = cell + step
			if seen.has(next) or not _is_grid_in_bounds(next): continue
			if maxi(absi(next.x - start_grid.x), absi(next.y - start_grid.y)) > max_radius: continue
			if _map_data[next.x][next.y] in [CellType.WALL, CellType.WOOD_WALL, CellType.DOOR_LOCKED, CellType.ROCK, CellType.TREE, CellType.TREE_FRUIT, CellType.FURNITURE]: continue
			seen[next] = true
			queue.append(next)
	return start_grid # everything around is full: lie on top of what is there

func _is_grid_valid_for_item(pos: Vector2i) -> bool:
	if pos.x < 0 or pos.x >= MAP_WIDTH or pos.y < 0 or pos.y >= MAP_HEIGHT:
		return false
	var cell = _map_data[pos.x][pos.y]
	# Allow Floor, Grass, Stairs (though stairs might be annoying, better than losing item)
	return cell not in [CellType.WALL, CellType.WOOD_WALL, CellType.FURNITURE] and cell != CellType.WATER and cell != CellType.LAVA and cell != CellType.PIT and cell != CellType.TREE and cell != CellType.TREE_FRUIT and cell != CellType.ROCK

func spawn_world_item(item: BaseItem, world_pos: Vector2):
	var grid_pos = tile_map.local_to_map(world_pos)
	if FallenItems.is_pit(self, grid_pos) and FallenItems.drop(self, item, grid_pos): return
	var target_grid = find_nearest_empty_cell(grid_pos)
	
	var world_item = WorldItemScene.instantiate()
	world_item.position = Vector2(target_grid) * TILE_SIZE
	world_item.set_item(item)
	world_item.add_to_group("items")
	world_item.add_to_group("entities")
	add_child(world_item)

func place_item_at_player(item: BaseItem):
	"""Place an item at the player's current position (with smart placement)"""
	if not player: return
	spawn_world_item(item, player.position)
	print("Placed item at player position: ", item.name)

func _electrify_water(start_pos: Vector2i, damage_val: int = -1):
	hazard_manager.electrify_water(start_pos, damage_val)

func _ignite_grass(pos: Vector2i):
	hazard_manager.ignite_grass(pos)

# Water lightning can run through: open water and shallows.
func _is_wet_tile(pos: Vector2i) -> bool:
	if not _is_grid_in_bounds(pos): return false
	if _map_data[pos.x][pos.y] == CellType.WATER and not _frozen_tiles.has(pos): return true
	return terrain_features != null and terrain_features.is_shallow(pos)

# Ground fire can take hold of: grass, trees, wooden walls and doors, oil, and what grows
# or is made of wood and stands there. Not in the shallows.
func _is_flammable_tile(pos: Vector2i) -> bool:
	if not _is_grid_in_bounds(pos): return false
	if terrain_features != null and terrain_features.is_shallow(pos): return false
	return terrain_features != null and terrain_features.is_oil(pos) or not hazard_manager.fuel_at(pos).is_empty()

# P: shove an adjacent enemy one tile. Free if nothing can be shoved.
func _handle_shove(direction: Vector2i) -> void:
	var action_floor_epoch = _floor_epoch
	if _is_on_world_map or not is_instance_valid(player): return
	if await TerrainTactics.shove(self, direction):
		await _end_player_turn(action_floor_epoch, "shove")

func _process_burning_grass():
	hazard_manager.process_burning_grass()

func _is_fire_immune(entity) -> bool:
	return hazard_manager.is_fire_immune(entity)

func _try_enemy_grass_ignition(enemy, grid_pos: Vector2i):
	hazard_manager.try_enemy_grass_ignition(enemy, grid_pos)

func _flame_scatter_has_grass(enemy, radius: int = 2) -> bool:
	return hazard_manager.flame_scatter_has_grass(enemy, radius)

func _get_grass_preferred_direction(enemy, desired_dir: Vector2) -> Vector2:
	return hazard_manager.get_grass_preferred_direction(enemy, desired_dir)

func _execute_enemy_fireball(enemy, target_grid_pos: Vector2i):
	var action_floor_epoch = _floor_epoch
	await hazard_manager.execute_enemy_fireball(enemy, target_grid_pos)
	if action_floor_epoch != _floor_epoch: return

func _execute_flame_scatter(enemy):
	var action_floor_epoch = _floor_epoch
	hazard_manager.execute_flame_scatter(enemy)

func _update_burning_grass_visual(pos: Vector2i):
	hazard_manager.update_burning_grass_visual(pos)

func _create_steam(pos: Vector2i):
	hazard_manager.create_steam(pos)

func _freeze_water(pos: Vector2i, freeze_adjacent: bool = true):
	hazard_manager.freeze_water(pos, freeze_adjacent)

func _process_steam():
	hazard_manager.process_steam()

func _process_poison_gas():
	hazard_manager.process_poison_gas()


func _process_frozen_tiles():
	hazard_manager.process_frozen_tiles()

# ------------------------------------------------------------------------------
# New Skills Implementation
# ------------------------------------------------------------------------------

func _execute_enemy_skill_v2(enemy, target_grid_pos: Vector2i):
	var action_floor_epoch = _floor_epoch
	var skill_id = enemy.skill_id
	var log_ui = get_node_or_null("/root/LogUI")
	var damage = enemy.attack_power
	
	if skill_id == "fireball":
		if log_ui:
			log_ui.add_log("%s は火球を放った！" % enemy.enemy_name, Color.ORANGE_RED)
		await _handle_ranged_attack(enemy, target_grid_pos, damage, "fire")
		if action_floor_epoch != _floor_epoch: return

	elif skill_id == "lightning":
		if "intelligence" in enemy:
			damage += enemy.intelligence

		if log_ui: log_ui.add_log("%s は雷を呼び寄せた！" % enemy.enemy_name, Color.YELLOW)
		
		# Visual effect at target location
		var target_world_pos = Vector2(target_grid_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		_spawn_skill_particles(target_world_pos, "lightning", 0.6)
		
		var initial_target = null
		var entities = get_tree().get_nodes_in_group("entities")
		print("DEBUG: Executing Lightning. Entities in group: ", entities.size())
		
		for ent in entities:
			# Fix: Use center of sprite to avoid floating point boundary issues
			var ent_pos = tile_map.local_to_map(ent.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0))
			if ent_pos == target_grid_pos:
				initial_target = ent
				break
				
		BlowEffect.bolt(self, enemy.position + Vector2.ONE * TILE_SIZE / 2.0, target_world_pos, true)
		if initial_target:
			print("DEBUG: Initial target hit: ", initial_target.name)
			_apply_chain_lightning(enemy, initial_target, damage, 4, [])
		else:
			print("DEBUG: No target found at ", target_grid_pos)
			
	elif skill_id == "arrow_shot":
		if log_ui: log_ui.add_log("%s は矢を放った！" % enemy.enemy_name, Color.WHITE)
		await _handle_ranged_attack(enemy, target_grid_pos, damage, "arrow")
		if action_floor_epoch != _floor_epoch: return

	elif skill_id == "web_shot":
		if log_ui: log_ui.add_log("%s は糸を吐いた！" % enemy.enemy_name, Color.WHITE)
		await _handle_ranged_attack(enemy, target_grid_pos, damage, "web")
		if action_floor_epoch != _floor_epoch: return
		
	elif skill_id == "paralyze_touch":
		if log_ui: log_ui.add_log("%s は麻痺攻撃を繰り出した！" % enemy.enemy_name, Color.VIOLET)
		await _handle_ranged_attack(enemy, target_grid_pos, damage, "paralyze")
		if action_floor_epoch != _floor_epoch: return

	elif skill_id == "freeze":
		if log_ui: log_ui.add_log("%s は凍結魔法を唱えた！" % enemy.enemy_name, Color.CYAN)
		await _execute_freeze_skill(enemy, target_grid_pos)
		if action_floor_epoch != _floor_epoch: return

	elif skill_id == "scramble":
		# Check if target is player
		var player_grid = tile_map.local_to_map(player.position)
		if target_grid_pos != player_grid:
			# Target is not player, don't affect player's inventory
			if log_ui: log_ui.add_log("%s は何かを企んでいる..." % enemy.enemy_name, Color.VIOLET)
			return
		
		if log_ui: log_ui.add_log("%s はニヤリと笑い、インベントリをかき回した！" % enemy.enemy_name, Color.VIOLET)
		
		# Visual cue on enemy
		var tween = create_tween()
		tween.tween_property(enemy, "scale", Vector2(1.2, 1.2), 0.1)
		tween.tween_property(enemy, "scale", Vector2(1.0, 1.0), 0.1)
		
		# Visual cue on player (Confetti/Confusion particles)
		var particles = CPUParticles2D.new()
		particles.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		particles.amount = 20
		particles.lifetime = 1.0
		particles.explosiveness = 0.9
		particles.direction = Vector2(0, -1)
		particles.spread = 180.0
		particles.initial_velocity_min = 60.0
		particles.initial_velocity_max = 120.0
		particles.scale_amount_min = 3.0
		particles.scale_amount_max = 6.0
		particles.color = Color.VIOLET
		particles.one_shot = true
		particles.emitting = true
		add_child(particles)
		var timer = get_tree().create_timer(2.0)
		timer.timeout.connect(particles.queue_free)
		
		if player.equipment_component and player.equipment_component.equipment_data:
			var dropped = player.equipment_component.equipment_data.scramble()
			
			if not dropped.is_empty():
				if log_ui: log_ui.add_log("反動でアイテムが溢れてしまった！", Color.RED)
				for item in dropped: spawn_world_item(item, player.position)

	if is_instance_valid(enemy):
		enemy.skill_cooldown = enemy.max_skill_cooldown

func _execute_freeze_skill(enemy, target_grid_pos: Vector2i):
	var freeze_skill_data = SkillDatabase.get_skill_by_id("freeze")
	_apply_freeze_area(enemy, target_grid_pos, freeze_skill_data)
	return

	var log_ui = get_node_or_null("/root/LogUI")
	var skill_data = SkillDatabase.get_skill_by_id("freeze")
	var radius = skill_data.get("radius", 1)
	
	var tiles_to_freeze = []
	
	# Get all tiles in the radius
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var pos = target_grid_pos + Vector2i(dx, dy)
			if pos.x < 0 or pos.x >= MAP_WIDTH or pos.y < 0 or pos.y >= MAP_HEIGHT:
				continue
			if _map_data[pos.x][pos.y] == CellType.WATER:
				tiles_to_freeze.append(pos)
	
	# Freeze the water tiles
	for freeze_pos in tiles_to_freeze:
		_map_data[freeze_pos.x][freeze_pos.y] = CellType.ICE
		_frozen_tiles[freeze_pos] = {
			"permanent": true  # Ice no longer melts automatically
		}
	
	if tiles_to_freeze.size() > 0:
		if log_ui:
			log_ui.add_log("[氷] 水が凍結した！ (%d タイル)" % tiles_to_freeze.size(), Color.CYAN)
		
		# Visual effect - ice particles
		var particles = CPUParticles2D.new()
		particles.position = Vector2(target_grid_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		particles.amount = 30
		particles.lifetime = 1.5
		particles.explosiveness = 0.8
		particles.direction = Vector2(0, -1)
		particles.spread = 360.0
		particles.initial_velocity_min = 40.0
		particles.initial_velocity_max = 80.0
		particles.scale_amount_min = 2.0
		particles.scale_amount_max = 4.0
		particles.color = Color(0.8, 0.9, 1.0)
		particles.one_shot = true
		particles.emitting = true
		add_child(particles)
		var timer = get_tree().create_timer(2.0)
		timer.timeout.connect(particles.queue_free)
		
		# Update map and pathfinding
		_setup_pathfinding()
		_calculate_fov()
		_draw_map()
	else:
		if log_ui:
			log_ui.add_log("凍結できる水がなかった。", Color(0.6, 0.6, 0.6))

func _execute_freeze_skill_player(target_grid: Vector2i):
	var action_floor_epoch = _floor_epoch
	var freeze_skill_data = SkillDatabase.get_skill_by_id("freeze")
	_apply_freeze_area(player, target_grid, freeze_skill_data)
	
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(freeze_skill_data, false)
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:freeze")
	return

	var log_ui = get_node_or_null("/root/LogUI")
	var skill_data = SkillDatabase.get_skill_by_id("freeze")
	var radius = skill_data.get("radius", 1)
	
	var tiles_to_freeze = []
	
	# Get all tiles in the radius
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var pos = target_grid + Vector2i(dx, dy)
			if pos.x < 0 or pos.x >= MAP_WIDTH or pos.y < 0 or pos.y >= MAP_HEIGHT:
				continue
			if _map_data[pos.x][pos.y] == CellType.WATER:
				tiles_to_freeze.append(pos)
	
	# Freeze the water tiles
	for freeze_pos in tiles_to_freeze:
		_map_data[freeze_pos.x][freeze_pos.y] = CellType.ICE
		_frozen_tiles[freeze_pos] = {
			"permanent": true  # Ice no longer melts automatically
		}
	
	if tiles_to_freeze.size() > 0:
		if log_ui:
			log_ui.add_log("[氷] 水が凍結した！ (%d タイル)" % tiles_to_freeze.size(), Color.CYAN)
		
		# Visual effect - ice particles
		var target_center = Vector2(target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		var particles = CPUParticles2D.new()
		particles.position = target_center
		particles.amount = 30
		particles.lifetime = 1.5
		particles.explosiveness = 0.8
		particles.direction = Vector2(0, -1)
		particles.spread = 360.0
		particles.initial_velocity_min = 40.0
		particles.initial_velocity_max = 80.0
		particles.scale_amount_min = 2.0
		particles.scale_amount_max = 4.0
		particles.color = Color(0.8, 0.9, 1.0)
		particles.one_shot = true
		particles.emitting = true
		add_child(particles)
		var timer = get_tree().create_timer(2.0)
		timer.timeout.connect(particles.queue_free)
		
		# Update map and pathfinding
		_setup_pathfinding()
		_calculate_fov()
		_draw_map()
	else:
		if log_ui:
			log_ui.add_log("凍結できる水がなかった。", Color(0.6, 0.6, 0.6))
	
	# Consume MP & End
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(skill_data, false)
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:freeze")

func _apply_freeze_area(caster, target_grid: Vector2i, skill_data: Dictionary):
	var log_ui = get_node_or_null("/root/LogUI")
	var radius = skill_data.get("radius", 1)
	var damage = skill_data.get("damage", 0)
	if skill_data.get("is_magic", false): damage += SpellFocus.power(caster, skill_data)
	
	var tiles_to_freeze = []
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var pos = target_grid + Vector2i(dx, dy)
			if pos.x < 0 or pos.x >= MAP_WIDTH or pos.y < 0 or pos.y >= MAP_HEIGHT:
				continue
			if _map_data[pos.x][pos.y] == CellType.WATER:
				tiles_to_freeze.append(pos)
	
	for freeze_pos in tiles_to_freeze:
		_map_data[freeze_pos.x][freeze_pos.y] = CellType.ICE
		_frozen_tiles[freeze_pos] = {
			"permanent": true
		}
	
	var damaged_count = 0
	var ward = CrystalWard.new(self, caster, damage, ["ice"])
	for entity in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(entity) or not entity.has_method("take_damage"):
			continue
		var entity_grid = tile_map.local_to_map(entity.position)
		if abs(entity_grid.x - target_grid.x) <= radius and abs(entity_grid.y - target_grid.y) <= radius:
			if ward.turns(entity): continue
			entity.take_damage(damage, caster, ["ice"])
			if caster == player: SpellFocus.freeze(caster, entity)
			damaged_count += 1
			_spawn_skill_particles(entity.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0), "ice", 0.5)
	
	var target_center = Vector2(target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	_spawn_skill_particles(target_center, "ice", 1.2)
	
	if log_ui:
		if tiles_to_freeze.size() > 0:
			log_ui.add_log("水が凍結した！ (%d タイル)" % tiles_to_freeze.size(), Color.CYAN)
		if damaged_count > 0:
			log_ui.add_log("凍結魔法が %d 体に命中した！" % damaged_count, Color.CYAN)
	
	_setup_pathfinding()
	_calculate_fov()
	_draw_map()

# One discharge uses a single position snapshot and resolves before actors move.
func _capture_lightning_positions() -> Dictionary:
	var positions = {}
	for entity in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(entity) or entity.is_queued_for_deletion(): continue
		if not entity is Node2D or not entity.has_method("take_damage"): continue
		positions[entity] = entity.position + Vector2.ONE * TILE_SIZE / 2.0
	return positions

func _find_chain_neighbors_by_pos(center_pos: Vector2, hit_list: Array, ignore_ent = null, positions: Dictionary = {}, source = null) -> Array:
	var snapshot = positions if not positions.is_empty() else _capture_lightning_positions()
	var neighbors = []
	var origin = tile_map.local_to_map(center_pos)
	for entity in snapshot:
		if not is_instance_valid(entity) or entity.is_queued_for_deletion(): continue
		if entity == ignore_ent or hit_list.has(entity): continue
		var cell = tile_map.local_to_map(snapshot[entity])
		# Direct neighbors only, including diagonals, unless a staff of thunder
		# carries it further. Water conduction is separate.
		if SpellFocus.leaps(self, source, origin, cell, entity):
			neighbors.append(entity)
	return neighbors

func _apply_chain_lightning(source, current_target, damage: int, chain_left: int, hit_list: Array, positions: Dictionary = {}, ward = null):
	if chain_left < 0 or hit_list.has(current_target): return
	if not is_instance_valid(current_target) or current_target.is_queued_for_deletion(): return
	var snapshot = positions if not positions.is_empty() else _capture_lightning_positions()
	if not snapshot.has(current_target): return
	var target_pos_center: Vector2 = snapshot[current_target]
	hit_list.append(current_target)
	if ward == null: ward = _lightning_ward(source, damage)
	if ward.turns(current_target): return # it goes no further from there
	# Select neighbors before damage, death reactions, or knockback can change them.
	var neighbors = _find_chain_neighbors_by_pos(target_pos_center, hit_list, current_target, snapshot, source)
	_spawn_skill_particles(target_pos_center, "lightning", 0.4)
	var target_name = current_target.enemy_name if "enemy_name" in current_target else current_target.name
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("[雷] %s に電撃が走る！ (%d)" % [target_name, damage], Color.YELLOW)
	current_target.take_damage(damage, source, ["electric"])
	Holding.bind(current_target, 2)
	# Particle lifetimes supply the animation; damage never waits across turns.
	for neighbor in neighbors:
		if chain_left > 0 and not hit_list.has(neighbor): BlowEffect.bolt(self, target_pos_center, snapshot[neighbor])
		_apply_chain_lightning(source, neighbor, damage, chain_left - 1, hit_list, snapshot, ward)

# One discharge comes back to its source once, wherever crystal turned it.
func _lightning_ward(source, damage: int):
	return CrystalWard.new(self, source, damage, ["electric"], func(who): Holding.bind(who, 2))

# 飛び道具が当たる相手（そのマスにいるキャラクター）。アイテムと射手自身は除く。
func _get_projectile_blocker_at(grid: Vector2i, attacker) -> Node2D:
	for ent in get_tree().get_nodes_in_group("entities"):
		if ent == attacker or not is_instance_valid(ent) or ent.is_queued_for_deletion():
			continue
		if not (ent is Node2D) or ent.is_in_group("items"):
			continue
		if tile_map.local_to_map(ent.position + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0)) == grid:
			return ent
	return null

func _handle_ranged_attack(attacker, target_grid: Vector2i, damage: int, type: String, is_reflected_depth: int = 0):
	var action_floor_epoch = _floor_epoch
	# Stop at solid walls (including burning ones), or at the first creature in the way:
	# arrows and fireballs hit whoever stands between the shooter and the target.
	var shot_start = tile_map.local_to_map(attacker.position)
	var height_obstacle = _get_height_occluder(shot_start, target_grid)
	for point in _get_line_points(shot_start, target_grid).slice(1):
		if not _is_grid_in_bounds(point):
			return
		if point == height_obstacle or _map_data[point.x][point.y] in [CellType.WALL, CellType.WOOD_WALL]:
			target_grid = point
			break
		if _get_projectile_blocker_at(point, attacker) != null:
			target_grid = point
			break
	# 影の行動記録（遠距離攻撃）
	if shadow_clone_manager and is_reflected_depth == 0:
		shadow_clone_manager.record(attacker, {"type": "ranged", "target_grid": target_grid, "damage": damage, "ptype": type})
	# 弾道の視覚化
	var start_pos = attacker.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var end_pos = Vector2(target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	# 弾道の色とサイズを設定
	var projectile_color = Color.WHITE
	var projectile_size = 16
	var trail_enabled = true
	
	match type:
		"arrow":
			projectile_color = Color(0.7, 0.5, 0.3) # 茶色（矢）
			projectile_size = 20
		"web":
			projectile_color = Color(0.9, 0.9, 0.9, 0.8) # 白（蜘蛛の糸）
			projectile_size = 12
		"paralyze":
			projectile_color = Color(0.8, 0.3, 0.8) # 紫（麻痺）
			projectile_size = 14
		"fire":
			projectile_color = Color.ORANGE_RED
			projectile_size = 14
	
	# 弾道スプライトを作成
	var projectile = Sprite2D.new()
	var img = Image.create(projectile_size, projectile_size, false, Image.FORMAT_RGBA8)
	
	# 円形の弾道を描画
	var center = Vector2(projectile_size / 2.0, projectile_size / 2.0)
	var radius = projectile_size / 2.0 - 2
	for x in range(projectile_size):
		for y in range(projectile_size):
			var dist = Vector2(x, y).distance_to(center)
			if dist <= radius:
				# グラデーション効果
				var alpha = 1.0 - (dist / radius) * 0.3
				var color = Color(projectile_color.r, projectile_color.g, projectile_color.b, alpha)
				img.set_pixel(x, y, color)
	
	projectile.texture = ImageTexture.create_from_image(img)
	projectile.position = start_pos
	
	# 弾道の向きを設定
	var direction = (end_pos - start_pos).normalized()
	projectile.rotation = direction.angle()
	
	add_child(projectile)
	
	# 軌跡（トレイル）エフェクト
	var trail_line = Line2D.new()
	trail_line.width = 3
	trail_line.default_color = Color(projectile_color.r, projectile_color.g, projectile_color.b, 0.5)
	trail_line.add_point(start_pos)
	trail_line.add_point(start_pos)
	add_child(trail_line)
	
	# アニメーション
	var tween = create_tween()
	tween.set_parallel(true)
	
	# 弾道の移動
	tween.tween_property(projectile, "position", end_pos, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	
	# 軌跡の更新
	tween.tween_property(trail_line, "points", PackedVector2Array([start_pos, end_pos]), 0.25)
	
	await tween.finished
	if action_floor_epoch != _floor_epoch:
		projectile.queue_free()
		trail_line.queue_free()
		return
	
	# ターゲットへのダメージ適用（着弾時に即座に適用）
	var target = _get_projectile_blocker_at(target_grid, attacker)
			
	# --- Crystal Floor Magic Reflection Check ---
	var is_magic_projectile = (type in ["fire", "ice", "paralyze", "lightning", "magic"])
	if is_magic_projectile and is_reflected_depth == 0 and is_instance_valid(attacker) and CrystalWard.guards(self, target):
		CrystalWard.announce(self, target, attacker)
		# Calculate reflection path back to attacker (limited by original range or distance)
		var attacker_grid = tile_map.local_to_map(attacker.position)
		projectile.queue_free()
		trail_line.call_deferred("queue_free")
		
		# Execute reflected attack back towards attacker once
		await _handle_ranged_attack(target, attacker_grid, damage, type, 1)
		return
			
	if target:
		if target.has_method("take_damage"):
			var elements = ["fire"] if type == "fire" else ["normal"]
			if has_node("/root/LogUI"):
				var t_name = target.name
				if "enemy_name" in target: t_name = target.enemy_name
				elif target == player: t_name = "あなた"
				get_node("/root/LogUI").add_log("%s に命中！ (%d)" % [t_name, damage], Color.WHITE)
			target.take_damage(damage, attacker, elements)
		if type == "web": Holding.bind(target, 3, "糸を振りほどいた")
		if type == "paralyze": Holding.bind(target, 2, "痺れずに済んだ")
		if type == "fire" and target.has_method("apply_effect") and not _is_fire_immune(target):
			target.apply_effect("burn", {"duration": 3, "damage": 1, "creeping": true})
	if type == "fire" and target_grid.x >= 0 and target_grid.x < MAP_WIDTH and target_grid.y >= 0 and target_grid.y < MAP_HEIGHT:
		hazard_manager.land_fire(target_grid)
	
	# 着弾パーティクル
	var impact_particles = CPUParticles2D.new()
	impact_particles.position = end_pos
	impact_particles.amount = 12
	impact_particles.lifetime = 0.4
	impact_particles.explosiveness = 0.9
	impact_particles.spread = 180.0
	impact_particles.initial_velocity_min = 40.0
	impact_particles.initial_velocity_max = 80.0
	impact_particles.scale_amount_min = 2.0
	impact_particles.scale_amount_max = 4.0
	impact_particles.color = projectile_color
	impact_particles.one_shot = true
	impact_particles.emitting = true
	add_child(impact_particles)
	
	# クリーンアップ（バックグラウンドで実行）
	projectile.queue_free()
	trail_line.call_deferred("queue_free")
	get_tree().create_timer(0.5).timeout.connect(impact_particles.queue_free)

func _check_drowning() -> bool:
	if not player: return false
	
	var grid_pos = tile_map.local_to_map(player.position)
	if grid_pos.x < 0 or grid_pos.x >= MAP_WIDTH or grid_pos.y < 0 or grid_pos.y >= MAP_HEIGHT:
		return false
		
	var cell = _map_data[grid_pos.x][grid_pos.y]
	
	var is_frozen = _frozen_tiles.has(grid_pos)
	if cell == CellType.WATER and not is_frozen and not player.can_swim:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("溺れている！(HP,MP,経験値減少)", Color(0.4, 0.6, 1.0))
			
		var hp_dmg = max(1, player.max_hp / 10)
		var mp_dmg = max(1, player.max_mp / 10)
		var exp_loss = max(1, int(player.exp * 0.1)) # Lose 10% of current exp
		
		player.take_damage(hp_dmg)
		player.mp = max(0, player.mp - mp_dmg)
		player.exp = max(0, player.exp - exp_loss)
		
		if PlayerUi: 
			PlayerUi.update_hp(player.hp, player.max_hp)
			PlayerUi.update_mp(player.mp, player.max_mp)
			PlayerUi.update_exp(player.exp, player.exp_to_next_level)
			
		return true
	
	return false

var _stairs_texture_cache: Dictionary = {}
var _stairs_memory_material: CanvasItemMaterial

func _create_ascii_stairs_texture(color: Color) -> Texture2D:
	if _stairs_texture_cache.has(color):
		return _stairs_texture_cache[color]
	var img = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bitmap = _get_stairs_bitmap()
	var scale = 4
	var origin = Vector2i(6, 2)
	for y in range(bitmap.size()):
		for x in range(bitmap[y].length()):
			if bitmap[y].substr(x, 1) == "#":
				for dx in range(scale):
					for dy in range(scale):
						img.set_pixel(origin.x + x * scale + dx, origin.y + y * scale + dy, color)
	var texture = ImageTexture.create_from_image(img)
	_stairs_texture_cache[color] = texture
	return texture

func _get_stairs_bitmap() -> Array:
	return [".....", "....#", "...##", "..###", ".####", ".....", "....."]

# The coloured stairs have the floor as their tile and are drawn over it;
# remembered ones are darker and without particles.
func _draw_colored_stairs_at(cell_type: int, grid_pos: Vector2i, in_view: bool):
	match cell_type:
		CellType.STAIRS_GREEN:
			_draw_custom_stairs(grid_pos, Color(0.1, 1.0, 0.1) if in_view else Color(0.2, 0.6, 0.2), in_view)
		CellType.STAIRS_BLUE:
			_draw_custom_stairs(grid_pos, Color(0.1, 0.4, 1.0) if in_view else Color(0.2, 0.3, 0.7), in_view)
		CellType.STAIRS_RED:
			_draw_custom_stairs(grid_pos, Color(1.0, 0.2, 0.05) if in_view else Color(0.6, 0.18, 0.08), in_view)
		CellType.STAIRS_PURPLE:
			_draw_custom_stairs(grid_pos, Color(0.65, 0.25, 1.0) if in_view else Color(0.35, 0.18, 0.55), in_view)

func _draw_custom_stairs(grid_pos: Vector2i, color: Color, with_particles: bool):
	var sprite = Sprite2D.new()
	
	# Create ASCII-style stairs texture
	var tex = _create_ascii_stairs_texture(color)
	sprite.texture = tex
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.modulate = Color(1, 1, 1)
	sprite.position = Vector2(grid_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	if not with_particles:
		# For out-of-sight (memory) stairs, use Unshaded material to bypass CanvasModulate
		if _stairs_memory_material == null:
			_stairs_memory_material = CanvasItemMaterial.new()
			_stairs_memory_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		sprite.material = _stairs_memory_material
		# Dim the color slightly since it won't be darkened by CanvasModulate
		sprite.modulate = sprite.modulate * Color(0.35, 0.35, 0.40, 1.0)
		
	sprite.add_to_group("fire_overlays")
	add_child(sprite)

	if with_particles:
		var particles = CPUParticles2D.new()
		particles.position = sprite.position
		particles.amount = 20
		particles.lifetime = 1.0
		particles.preprocess = 1.0
		particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		particles.emission_rect_extents = Vector2(10, 10)
		particles.gravity = Vector2(0, -30)
		particles.scale_amount_min = 2.0
		particles.scale_amount_max = 5.0
		particles.color = color.lightened(0.2)
		particles.add_to_group("fire_overlays")
		add_child(particles)

func _calculate_skill_damage(skill: Dictionary, target_entity) -> int:
	var base_dmg = skill.get("damage", 0)
	var dmg = 0
	
	if skill.get("is_magic", false):
		dmg = base_dmg
		if player:
			dmg += SpellFocus.power(player, skill)
	else:
		# 物理スキル: 通常攻撃力に倍率を掛ける
		if player:
			var multiplier = skill.get("damage", 1.0)
			dmg = int(player.attack_power * multiplier)
		else:
			dmg = int(base_dmg)
	
	if skill.has("int_scaling") and player:
		var int_val = player.get_total_intelligence() if player.has_method("get_total_intelligence") else player.intelligence
		dmg += int(int_val * skill.get("int_scaling", 1.0))
		
	if skill.has("str_scaling") and player:
		var str_val = player.get_total_strength() if player.has_method("get_total_strength") else player.strength
		dmg += int(str_val * skill.get("str_scaling", 1.0))
		
	if skill.has("dex_scaling") and player:
		var dex_val = player.get_total_dexterity() if player.has_method("get_total_dexterity") else player.dexterity
		dmg += int(dex_val * skill.get("dex_scaling", 1.0))

	# Crystal Floor Magic Power Boost (+50% magic skill damage when standing on Crystal Floor)
	if skill.get("is_magic", false) and player:
		var p_grid = tile_map.local_to_map(player.position)
		if _is_grid_in_bounds(p_grid) and _map_data[p_grid.x][p_grid.y] == CellType.CRYSTAL_FLOOR:
			dmg = int(dmg * 1.5)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("[*] 結晶床の魔力共鳴で威力が上昇した！ (+50%)", Color(0.4, 0.9, 1.0))

	# Grass Snipe double damage when standing in Grass
	if skill.get("id", "") == "grass_snipe" and player:
		var p_grid = tile_map.local_to_map(player.position)
		if _is_grid_in_bounds(p_grid) and _map_data[p_grid.x][p_grid.y] == CellType.GRASS:
			dmg *= 2

	# 物理スキルの防御力減算
	if not skill.get("is_magic", false) and is_instance_valid(target_entity) and target_entity != player:
		var def = 0
		if "defense_power" in target_entity:
			def = target_entity.defense_power
		elif "defense" in target_entity:
			def = target_entity.defense
			
		if skill.get("id", "") == "helm_splitter":
			def = int(def * 0.4)
			
		dmg = max(1, dmg - def)
		
	return dmg

func _get_skill_elements(skill: Dictionary) -> Array:
	var elems = skill.get("elements", [])
	if elems.is_empty():
		elems = ["normal"]
	return elems

func _execute_wall_skill(target_grid: Vector2i, _targeting_skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	if not _is_grid_in_bounds(target_grid):
		return
		
	var hit_entity = null
	for entity in get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(entity):
			if not "hp" in entity:
				continue
			var e_grid = tile_map.local_to_map(entity.position)
			if e_grid == target_grid:
				hit_entity = entity
				break
				
	# Whoever stands on crystal keeps the ground under them as it is.
	if CrystalWard.new(self, player, int(_targeting_skill.get("damage", 6)) + player.get_total_intelligence(), ["magic"]).turns(hit_entity):
		player.on_skill_executed(_targeting_skill, false)
		target_manager.cancel_targeting()
		await _end_player_turn(action_floor_epoch, "skill:wall")
		return

	var target_center = Vector2(target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	_spawn_skill_particles(target_center, "dust", 0.5)
	
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("大地の壁が隆起した！", Color.GOLD)
		
	_map_data[target_grid.x][target_grid.y] = CellType.WALL
	_update_shadow_cell(target_grid)
	
	# Item bury
	for item in get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item) and not item.is_queued_for_deletion():
			var i_grid = tile_map.local_to_map(item.position)
			if i_grid == target_grid:
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("%s は壁に埋もれて消滅した。" % item.item_data.name if "item_data" in item else "アイテム", Color.GRAY)
				item.queue_free()
				
	if hit_entity:
		var base_dmg = _targeting_skill.get("damage", 6)
		var dmg = base_dmg
		if _targeting_skill.get("is_magic", false) and player:
			var int_val = player.get_total_intelligence() if player.has_method("get_total_intelligence") else player.intelligence
			dmg += int_val
			
		var e_name = hit_entity.name
		if "enemy_name" in hit_entity: e_name = hit_entity.enemy_name
		elif hit_entity == player: e_name = "あなた"
		
		if hit_entity.has_method("take_damage"):
			hit_entity.take_damage(dmg, player, ["magic"])
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("%s は壁の隆起に巻き込まれ、%d ダメージ！" % [e_name, dmg], Color.ORANGE)
				
		if is_instance_valid(hit_entity) and (hit_entity == player or (hit_entity.hp > 0 if "hp" in hit_entity else false)):
			var valid_moves = []
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nxt = target_grid + Vector2i(dx, dy)
					if not _is_grid_in_bounds(nxt):
						continue
						
					var is_walkable = false
					var cell = _map_data[nxt.x][nxt.y]
					if cell == CellType.FLOOR or cell == CellType.GRASS or cell == CellType.ASH or cell == CellType.VOLCANIC_ASH or cell == CellType.CRYSTAL_FLOOR or cell == CellType.PLANK_FLOOR or cell == CellType.STAIRS or cell == CellType.STAIRS_BLUE or cell == CellType.STAIRS_GREEN or cell == CellType.STAIRS_RED or cell == CellType.STAIRS_PURPLE or cell == CellType.STAIRS_GOLD or cell == CellType.DOOR_OPEN or cell == CellType.ICE or _frozen_tiles.has(nxt):
						is_walkable = true
						
					if is_walkable:
						var occupied = false
						for other in get_tree().get_nodes_in_group("entities"):
							if is_instance_valid(other) and other != hit_entity:
								if not "hp" in other:
									continue
								var o_grid = tile_map.local_to_map(other.position)
								if o_grid == nxt:
									occupied = true
									break
						if not occupied:
							valid_moves.append(nxt)
							
			if valid_moves.size() > 0:
				var rng = RandomNumberGenerator.new()
				rng.randomize()
				var dest = valid_moves[rng.randi() % valid_moves.size()]
				
				var dest_world_pos = Vector2(dest) * TILE_SIZE
				GridVisualMotion.slide(hit_entity, dest_world_pos, 0.15)
				
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("%s は周囲の安全なマスに吹き飛ばされた！" % e_name, Color.YELLOW)
			else:
				if has_node("/root/LogUI"):
					get_node("/root/LogUI").add_log("%s は逃げ場がなく、壁に押し潰されて消滅した！" % e_name, Color.RED)
				if hit_entity == player:
					player.take_damage(9999, player)
				else:
					hit_entity.queue_free()

	_setup_pathfinding()
	_calculate_fov()
	_draw_map()
	
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(_targeting_skill, false)
		
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:wall")

func _apply_water_escape(target_grid: Vector2i, skill: Dictionary) -> bool:
	var player_grid = tile_map.local_to_map(player.position)
	var failure = ""
	if LinkEffects.blood_price(player, skill.get("mp_cost", 5)) < 0:
		failure = "MPが足りない"
	elif not _is_grid_in_bounds(target_grid):
		failure = "そこには水遁を使えない"
	elif MapDefinitions.steps(player_grid, target_grid) > skill.get("range", 5):
		failure = "射程が足りない！"
	elif not _visible_tiles[target_grid.x][target_grid.y] or not _has_line_of_sight(player_grid, target_grid):
		failure = "そこは見えない！"
	elif _map_data[target_grid.x][target_grid.y] not in [CellType.FLOOR, CellType.GRASS, CellType.ASH, CellType.VOLCANIC_ASH, CellType.WATER]:
		failure = "水たまりを作れる地面を指定してください"
	if failure != "":
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log(failure, Color.GRAY)
		return false

	var damage = _calculate_skill_damage(skill, null)
	var elements = _get_skill_elements(skill)
	_spawn_skill_particles(tile_map.map_to_local(target_grid), "water", 0.6)
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("水遁！ 水が噴き出し、水たまりができた。", Color(0.3, 0.7, 1.0))
	for entity in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(entity) or entity.is_queued_for_deletion(): continue
		if tile_map.local_to_map(entity.position) == target_grid and entity.has_method("take_damage"):
			entity.take_damage(damage, player, elements)
	_map_data[target_grid.x][target_grid.y] = CellType.WATER
	_burning_grass.erase(target_grid)
	_frozen_tiles.erase(target_grid)
	_setup_pathfinding()
	_calculate_fov()
	_draw_map()
	player.on_skill_executed(skill, false)
	return true

func _execute_water_escape(target_grid: Vector2i, skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	if not _apply_water_escape(target_grid, skill):
		_current_game_state = TurnPhase.PLAYER_TURN
		if target_manager: target_manager._update_visuals()
		return
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:water_escape")

# One that only goes off some turns later (see world/delayed_arts.gd).
func _execute_delayed_skill(target_grid: Vector2i, skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	if LinkEffects.blood_price(player, skill.mp_cost) < 0 or not campaign.arts.cast(skill, target_grid):
		_current_game_state = TurnPhase.PLAYER_TURN
		if target_manager: target_manager._update_visuals()
		return
	player.on_skill_executed(skill, false)
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:" + str(skill.id))

# Those that move creatures or ground about: each in a file of its own, with
# refusal(), promise() and perform().
func place_art(skill: Dictionary):
	return {TerrainScoop.ID: TerrainScoop, PlaceSwap.ID: PlaceSwap, StarLamps.ID: StarLamps}.get(skill.get("id", ""))

# Puts up a choice beside the player and waits for it: the number of the one
# picked, -1 for none. The labels have to differ. `wary`: Enter alone picks none.
func ask_which(title: String, labels: Array, wary := false) -> int:
	var game_ui = get_node_or_null("/root/GameUI")
	if game_ui == null: return 0
	target_manager.range_label.hide() # the choice comes up over it
	game_ui.dialog_menu.show_dialog(title, labels + ["やめる"], true)
	if wary: game_ui.dialog_menu.option_buttons.back().grab_focus()
	return labels.find(await game_ui.dialog_menu.option_selected)

func _execute_place_art(target_grid: Vector2i, skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var art = place_art(skill)
	var why: String = art.refusal(self, skill, target_grid)
	if why == "" and LinkEffects.blood_price(player, skill.mp_cost) < 0: why = "MPが足りない！"
	if why != "":
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log(why, Color.GRAY)
		_current_game_state = TurnPhase.PLAYER_TURN
		target_manager._update_visuals()
		return
	if art == TerrainScoop and not await TerrainScoop.choose(self, skill, target_grid):
		_current_game_state = TurnPhase.PLAYER_TURN
		target_manager._update_visuals()
		return
	target_manager.hide_cursor()
	await art.perform(self, skill, target_grid)
	if art != StarLamps: player.on_skill_executed(skill, false) # a lamp takes a grain, not MP
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:" + str(skill.id) if art != StarLamps else "item:" + skill.lamp.id)

# Takes aim with a star lamp; false when there is nothing to aim.
func aim_lamp(item: BaseItem) -> bool:
	var why = "地図を広げている間は、それは使えない。" if _is_on_world_map else "%s には、もう粒が残っていない。" % item.name if StarLamps.grains(item) <= 0 else ""
	if why != "":
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log(why, Color.GRAY)
		return false
	start_skill_targeting(campaign.lamps.skill_for(item))
	var first = campaign.lamps.first_cell(item)
	if first != null: target_manager.point_at(first)
	return true

# The quick key: the lamp used last, and while aiming one the next in the bag.
func aim_next_lamp():
	var skill = target_manager.targeting_skill
	var aiming = skill is Dictionary and skill.has("lamp")
	var next = campaign.lamps.next_to_aim(skill.lamp if aiming else null)
	if next == null:
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log("空の星灯しかない。星屑の降る夜か、魔道士のところで粒が入る。" if not campaign.lamps.carried().is_empty() else "星灯を持っていない。", Color.GRAY)
	elif aiming:
		target_manager.targeting_skill = campaign.lamps.skill_for(next)
		target_manager.targeting_range = target_manager.targeting_skill.range
		target_manager._update_visuals()
	else: aim_lamp(next)

func _execute_point_skill(target_pos: Vector2, _targeting_skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var target_grid = tile_map.local_to_map(target_pos)
	if _targeting_skill.get("id", "") == "water_escape":
		await _execute_water_escape(target_grid, _targeting_skill)
		return
	if place_art(_targeting_skill) != null:
		await _execute_place_art(target_grid, _targeting_skill)
		return
	if _targeting_skill.has("delay"):
		await _execute_delayed_skill(target_grid, _targeting_skill)
		return
	
	# Nothing is spent on a spot out of reach; one may go on aiming.
	var player_grid = tile_map.local_to_map(player.position)
	var failure = ""
	if MapDefinitions.steps(player_grid, target_grid) > _targeting_skill.get("range", 5): failure = "射程が足りない！"
	elif not _has_line_of_sight(player_grid, target_grid): failure = "そこは見えない！"
	if failure != "":
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log(failure, Color.GRAY)
		_current_game_state = TurnPhase.PLAYER_TURN
		if target_manager: target_manager._update_visuals()
		return
	
	# Handle freeze skill specially
	if _targeting_skill.get("id", "") == "freeze":
		await _execute_freeze_skill_player(target_grid)
		return
	elif _targeting_skill.get("id", "") == "wall":
		await _execute_wall_skill(target_grid, _targeting_skill)
		return
	
	# Visual Animation
	var target_center = Vector2(target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var is_meteor = _targeting_skill.get("id", "") == "meteor"
	var tween = create_tween()
	
	if is_meteor:
		# Flashy Meteor Animation
		var meteor_sprite = Sprite2D.new()
		var m_img = Image.create(32, 32, false, Image.FORMAT_RGBA8)
		var center = Vector2(16, 16)
		for mx in range(32):
			for my in range(32):
				if Vector2(mx, my).distance_to(center) <= 16:
					m_img.set_pixel(mx, my, Color.DARK_RED)
					if Vector2(mx, my).distance_to(center) <= 8:
						m_img.set_pixel(mx, my, Color.ORANGE)
		meteor_sprite.texture = ImageTexture.create_from_image(m_img)
		add_child(meteor_sprite)
		
		var start_pos = target_center + Vector2(200, -400) # Diagonal drop
		meteor_sprite.position = start_pos
		meteor_sprite.scale = Vector2(2.0, 2.0)
		
		var tail = CPUParticles2D.new()
		tail.emitting = true
		tail.amount = 40
		tail.lifetime = 0.4
		tail.gravity = Vector2.ZERO
		tail.color = Color.ORANGE
		tail.scale_amount_min = 2.0
		tail.scale_amount_max = 6.0
		meteor_sprite.add_child(tail)
		
		tween.tween_property(meteor_sprite, "position", target_center, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		await tween.finished
		meteor_sprite.queue_free()
		
		# Huge Explosion flash!
		var flash = ColorRect.new()
		flash.color = Color(1.0, 0.8, 0.6)
		flash.size = Vector2(4000, 4000)
		flash.position = target_center - Vector2(2000, 2000)
		flash.z_index = 100
		add_child(flash)
		
		var flash_tween = create_tween()
		flash_tween.tween_property(flash, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		flash_tween.tween_callback(flash.queue_free)
		
		_spawn_skill_particles(target_center, "meteor", 1.0)
		
		# Screen Shake effect simulation
		shake_camera(12.0, 0.5)
	else:
		# Normal Explosion
		var explosion = Sprite2D.new()
		var img = Image.create(TILE_SIZE * 3, TILE_SIZE * 3, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 0.4, 0.0, 0.6)) # Orange semi-transparent
		explosion.texture = ImageTexture.create_from_image(img)
		explosion.position = target_center
		add_child(explosion)
		
		explosion.scale = Vector2(0.1, 0.1)
		tween.tween_property(explosion, "scale", Vector2(1.0, 1.0), 0.2).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(explosion, "modulate:a", 0.0, 0.2)
		tween.tween_callback(explosion.queue_free)
		
		_spawn_skill_particles(explosion.position, "fire", 0.8)
		await tween.finished
	
	# Apply Damage in Radius
	var radius = _targeting_skill.get("radius", 1)
	var base_dmg = _targeting_skill.get("damage", 10)
	var dmg = _calculate_skill_damage(_targeting_skill, null)
		
	# Critical Check
	var is_crit = false
	if player and "crit_rate" in player:
		# Magic Crit could have a penalty or be harder? 
		# For now, use same rate for simplicity.
		if randf() < player.crit_rate:
			is_crit = true
			dmg *= 2
		
	var hit_count = _burst_at(target_grid, radius, dmg, _targeting_skill, is_crit)

	# 影の行動記録（範囲スキル）
	if shadow_clone_manager:
		shadow_clone_manager.record(player, {"type": "skill", "kind": "burst", "target_grid": target_grid, "damage": dmg, "radius": radius, "elements": _get_skill_elements(_targeting_skill), "turned": CrystalWard.is_turned(_targeting_skill), "particle": "fire"})

	if hit_count == 0:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("爆発は虚しく響いた。", Color.GRAY)

	# Consueme MP & End
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(_targeting_skill, false)
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:" + str(_targeting_skill.get("id", "point")))

# A blast of the player's: fire takes hold, ice melts and everyone on those
# tiles is hurt, the player too. Returns how many were hit.
func _burst_at(target_grid: Vector2i, radius: int, dmg: int, _targeting_skill: Dictionary, is_crit: bool) -> int:
	var hit_count = 0
	var ward = CrystalWard.new(self, player, dmg, _get_skill_elements(_targeting_skill))
	
	for x in range(target_grid.x - radius, target_grid.x + radius + 1):
		for y in range(target_grid.y - radius, target_grid.y + radius + 1):
			var check_pos = Vector2i(x, y)
			if not _is_grid_in_bounds(check_pos):
				continue
			if "fire" in _get_skill_elements(_targeting_skill) or _targeting_skill.get("effect", "") == "burn" or _targeting_skill.get("id", "") in ["explosion", "meteor"]:
				_ignite_grass(check_pos)
			
			# Melt ice if fire skill
			if _map_data[check_pos.x][check_pos.y] == CellType.ICE and _frozen_tiles.has(check_pos):
				var skill_id = _targeting_skill.get("id", "")
				if skill_id in ["explosion", "meteor", "fireball", "rune_mark"]:
					_map_data[check_pos.x][check_pos.y] = CellType.WATER
					_frozen_tiles.erase(check_pos)
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("[炎] 氷が溶けた！", Color.ORANGE)
			
			# Check Entities
			for entity in get_tree().get_nodes_in_group("entities"):
				if not is_instance_valid(entity): continue
				var e_grid = tile_map.local_to_map(entity.position)
				if e_grid == check_pos:
					if is_instance_valid(entity) and entity.has_method("take_damage"):
						var elems = _get_skill_elements(_targeting_skill)
						
						if CrystalWard.is_turned(_targeting_skill) and ward.turns(entity): continue
							
						entity.take_damage(dmg, player, elems)
						hit_count += 1
						if entity == player:
							if has_node("/root/LogUI"):
								get_node("/root/LogUI").add_log("自分も爆発に巻き込まれた！(%dダメ)" % dmg, Color.RED)
						elif is_instance_valid(entity):
							var e_name = entity.name
							if "enemy_name" in entity: e_name = entity.enemy_name
							if has_node("/root/LogUI"):
								var crit_text = " (会心!)" if is_crit else ""
								get_node("/root/LogUI").add_log("%s に爆発が命中！(%dダメ)%s" % [e_name, dmg, crit_text], Color.ORANGE)
	return hit_count

func _execute_collapse_skill(target_pos: Vector2, _targeting_skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	var line_points = _get_line_points(player_grid, target_grid)
	
	var max_range = _targeting_skill.get("range", 5)
	var affected_points = []
	
	for i in range(1, line_points.size()):
		if i > max_range:
			break
		var p = line_points[i]
		if p.x < 0 or p.x >= MAP_WIDTH or p.y < 0 or p.y >= MAP_HEIGHT:
			break
		affected_points.append(p)
		
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("「崩壊」が発動した！空間が歪み始める...", Color.PURPLE)
	
	var map_changed = false
	
	for p in affected_points:
		if _map_data[p.x][p.y] in [CellType.WALL, CellType.WOOD_WALL, CellType.DOOR_CLOSED, CellType.DOOR_OPEN, CellType.DOOR_LOCKED]:
			NpcCrime.on_house_harmed(self, p, "家を壊す")
			break # one matter, however much of it goes
	
	for p in affected_points:
		# Effect
		var world_pos = Vector2(p) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
		_spawn_skill_particles(world_pos, "void", 0.5)
		
		# Terrain erase
		var cell = _map_data[p.x][p.y]
		if cell in [CellType.WALL, CellType.WOOD_WALL] or cell == CellType.DOOR_CLOSED or cell == CellType.DOOR_OPEN or cell == CellType.DOOR_LOCKED:
			Doors.gone(self, p)
			_map_data[p.x][p.y] = CellType.FLOOR
			map_changed = true
			
		# Overlays erase
		if _burning_grass.has(p):
			_burning_grass.erase(p)
		if _frozen_tiles.has(p):
			_frozen_tiles.erase(p)
		if _steam_tiles.has(p):
			_steam_tiles.erase(p)
			
		# Entity erase
		for entity in get_tree().get_nodes_in_group("entities"):
			if is_instance_valid(entity) and entity != player:
				var e_grid = tile_map.local_to_map(entity.position)
				if e_grid == p:
					var e_name = entity.name
					if "enemy_name" in entity: e_name = entity.enemy_name
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("%s は崩壊に巻き込まれ、消滅した！" % e_name, Color.RED)
					if entity.has_method("take_damage"):
						entity.take_damage(9999, player)
					else:
						entity.queue_free()
						
		# Item erase
		for item in get_tree().get_nodes_in_group("items"):
			if is_instance_valid(item) and not item.is_queued_for_deletion():
				var i_grid = tile_map.local_to_map(item.position)
				if i_grid == p:
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("%s は塵となって消え去った。" % item.item_data.name if "item_data" in item else "アイテム", Color.GRAY)
					item.queue_free()

	if map_changed:
		_setup_pathfinding()
		_calculate_fov()
		_draw_map()
		
	# Sleep timer
	player.decay_sleep_timer = 5
	
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(_targeting_skill, false)
		
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:collapse")

func _execute_gale_thrust_skill(target_pos: Vector2, skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	var line_points = _get_line_points(player_grid, target_grid)
	
	var max_range = skill.get("range", 3)
	var affected_points = []
	var direction = Vector2(target_grid - player_grid).sign()
	
	for i in range(1, line_points.size()):
		if i > max_range:
			break
		var p = line_points[i]
		if p.x < 0 or p.x >= MAP_WIDTH or p.y < 0 or p.y >= MAP_HEIGHT:
			break
		if _map_data[p.x][p.y] in [CellType.WALL, CellType.WOOD_WALL] or _map_data[p.x][p.y] == CellType.DOOR_CLOSED or _map_data[p.x][p.y] == CellType.DOOR_LOCKED:
			break
		affected_points.append(p)
		
	var projectile_sprite = Sprite2D.new()
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var center = Vector2(8, 8)
	for x in range(16):
		for y in range(16):
			if Vector2(x, y).distance_to(center) <= 5:
				img.set_pixel(x, y, Color(0.6, 0.9, 1.0, 0.8))
	projectile_sprite.texture = ImageTexture.create_from_image(img)
	add_child(projectile_sprite)
	projectile_sprite.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	var last_pos = target_grid if affected_points.is_empty() else affected_points.back()
	var target_world_pos = Vector2(last_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var tween = create_tween()
	tween.tween_property(projectile_sprite, "position", target_world_pos, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(projectile_sprite.queue_free)
	
	_spawn_skill_particles(target_world_pos, "ice", 0.4)
	await tween.finished
	
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("「烈風突き」を放った！", Color.GOLD)
		
	# Farthest first, so a line of enemies is driven back together.
	var struck_points = affected_points.duplicate()
	struck_points.reverse()
	for p in struck_points:
		for entity in get_tree().get_nodes_in_group("entities"):
			if is_instance_valid(entity) and entity != player and "hp" in entity:
				var e_grid = tile_map.local_to_map(entity.position)
				if e_grid == p:
					var dmg = _calculate_skill_damage(skill, entity)
					var e_name = entity.name
					if "enemy_name" in entity: e_name = entity.enemy_name
					
					entity.take_damage(dmg, player, ["normal"])
					if has_node("/root/LogUI"):
						get_node("/root/LogUI").add_log("%s に %d ダメージ！" % [e_name, dmg], Color.ORANGE)
						
					if is_instance_valid(entity) and entity.hp > 0 and not _is_rooted(entity):
						# One tile back; a wall or a creature behind turns it into a slam.
						var dex = player.get_total_dexterity() if player.has_method("get_total_dexterity") else 0
						await TerrainTactics.push(self, entity, Vector2i(direction), 1, player, TerrainTactics.SLAM_BASE + int(dex / 2))
						if action_floor_epoch != _floor_epoch: return

	if player.has_method("on_skill_executed"):
		player.on_skill_executed(skill, false)
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:gale_thrust")

func _execute_cyclone_slash(skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var player_grid = tile_map.local_to_map(player.position)
	
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0: continue
			var p = player_grid + Vector2i(dx, dy)
			var w_pos = Vector2(p) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
			_spawn_skill_particles(w_pos, "dust", 0.3)
			
	if has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log("「回転斬り」を繰り出した！", Color.GOLD)
		
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0: continue
			var p = player_grid + Vector2i(dx, dy)
			
			for entity in get_tree().get_nodes_in_group("entities"):
				if is_instance_valid(entity) and entity != player and "hp" in entity:
					var e_grid = tile_map.local_to_map(entity.position)
					if e_grid == p:
						var dmg = _calculate_skill_damage(skill, entity)
						var e_name = entity.name
						if "enemy_name" in entity: e_name = entity.enemy_name
						
						entity.take_damage(dmg, player, ["normal"])
						if has_node("/root/LogUI"):
							get_node("/root/LogUI").add_log("%s に %d ダメージ！" % [e_name, dmg], Color.ORANGE)
							
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:cyclone_slash")

func _execute_helm_splitter_skill(target_pos: Vector2, skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	
	# Range Check (adjacent only)
	var diff = (target_grid - player_grid).abs()
	if diff.x > 1 or diff.y > 1 or target_grid == player_grid:
		target_manager.cancel_targeting()
		return
		
	var hit_entity = null
	for entity in get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(entity) and "hp" in entity:
			var e_grid = tile_map.local_to_map(entity.position)
			if e_grid == target_grid:
				hit_entity = entity
				break
				
	var target_world_pos = Vector2(target_grid) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	# Visual: Vertical split slash
	var slash_sprite = Sprite2D.new()
	var img = Image.create(6, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 0.9, 0.3, 0.9)) # Bright yellow vertical cut
	slash_sprite.texture = ImageTexture.create_from_image(img)
	add_child(slash_sprite)
	slash_sprite.position = target_world_pos + Vector2(0, -16)
	slash_sprite.scale = Vector2(1.0, 0.1)
	
	var tween = create_tween()
	tween.tween_property(slash_sprite, "scale", Vector2(1.0, 1.2), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(slash_sprite, "position", target_world_pos + Vector2(0, 8), 0.08)
	tween.tween_property(slash_sprite, "modulate:a", 0.0, 0.08)
	tween.tween_callback(slash_sprite.queue_free)
	
	# Sparks and screen shake
	_spawn_skill_particles(target_world_pos, "hit_physical", 0.4)
	shake_camera(5.0, 0.15)
	
	await tween.finished
	
	if hit_entity:
		var dmg = _calculate_skill_damage(skill, hit_entity)
		var e_name = hit_entity.name
		if "enemy_name" in hit_entity: e_name = hit_entity.enemy_name
		
		hit_entity.take_damage(dmg, player, ["normal"])
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("「兜割り」が決まった！ %s に %d ダメージ！" % [e_name, dmg], Color.ORANGE)
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("兜割りは空を切った。", Color.GRAY)
			
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(skill, false)
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:helm_splitter")

func _execute_super_seoi_nage_skill(target_pos: Vector2, skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var user_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	var offset = target_grid - user_grid

	if target_grid == user_grid or abs(offset.x) > 1 or abs(offset.y) > 1:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("超背負投は隣接する対象にしか使えない。", Color.GRAY)
		target_manager.cancel_targeting()
		return

	var target_entity = null
	for entity in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(entity) or entity == player or not entity.has_method("take_damage"):
			continue
		if tile_map.local_to_map(entity.position) == target_grid:
			target_entity = entity
			break

	if not is_instance_valid(target_entity):
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("投げる対象がいない。", Color.GRAY)
		target_manager.cancel_targeting()
		return

	var throw_direction = -offset
	var throw_distance = int(skill.get("throw_distance", 5))
	var landing_grid = user_grid
	var hit_wall = false
	var collision_entity = null
	var flown_distance = 0

	for distance in range(1, throw_distance + 1):
		var next_grid = user_grid + throw_direction * distance
		collision_entity = _get_throw_collision_entity(target_entity, next_grid)
		if is_instance_valid(collision_entity):
			break
		if not _can_throw_target_to(target_entity, next_grid):
			hit_wall = _is_throw_wall(next_grid)
			break
		landing_grid = next_grid
		flown_distance = distance
		if _map_data[next_grid.x][next_grid.y] == CellType.PIT:
			break

	var target_name = target_entity.name
	if "enemy_name" in target_entity:
		target_name = target_entity.enemy_name

	var user_center = player.position + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0)
	var landing_pos = Vector2(landing_grid) * TILE_SIZE
	var throw_peak = player.position + Vector2(0.0, -TILE_SIZE * 0.8)
	_spawn_skill_particles(user_center, "dust", 0.25)

	var tween = GridVisualMotion.slide(target_entity, landing_pos, 0.27, throw_peak)
	await tween.finished

	var landing_damage = _calculate_throw_damage(skill, target_entity, "landing_damage")
	target_entity.take_damage(landing_damage, player, ["blunt"])
	_spawn_skill_particles(landing_pos + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0), "hit_physical", 0.3)
	var landed_in_pit = _resolve_forced_landing(target_entity, landing_grid)

	if not landed_in_pit and hit_wall and is_instance_valid(target_entity):
		var collision_damage = _calculate_throw_damage(skill, target_entity, "collision_damage")
		target_entity.take_damage(collision_damage, player, ["blunt"])
		shake_camera(6.0, 0.18)
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log(
				"超背負投！ %s は壁に激突！ 落下%d＋衝突%dダメージ！" %
				[target_name, landing_damage, collision_damage],
				Color.RED
			)
	elif not landed_in_pit and is_instance_valid(collision_entity) and is_instance_valid(target_entity):
		var thrown_collision_damage = _calculate_throw_damage(skill, target_entity, "collision_damage")
		var struck_collision_damage = _calculate_throw_damage(skill, collision_entity, "collision_damage")
		target_entity.take_damage(thrown_collision_damage, player, ["blunt"])
		collision_entity.take_damage(struck_collision_damage, player, ["blunt"])
		_spawn_skill_particles(
			collision_entity.position + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0),
			"hit_physical",
			0.35
		)
		shake_camera(5.0, 0.15)
		var collision_name = collision_entity.name
		if "enemy_name" in collision_entity:
			collision_name = collision_entity.enemy_name
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log(
				"超背負投！ %s が %s に激突！ 両者に%d／%dダメージ！" %
				[target_name, collision_name, thrown_collision_damage, struck_collision_damage],
				Color.RED
			)
	elif landed_in_pit and has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log(
			"超背負投！ %s を落とし穴へ投げ落とした！" % target_name,
			Color.RED
		)
	elif has_node("/root/LogUI"):
		get_node("/root/LogUI").add_log(
			"超背負投！ %s を%dマス投げ飛ばし、落下で%dダメージ！" %
			[target_name, flown_distance, landing_damage],
			Color.ORANGE
		)

	if visibility_manager:
		visibility_manager.update_entity_visibility()
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(skill, false)
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:super_seoi_nage")

func _calculate_throw_damage(skill: Dictionary, target_entity, damage_key: String) -> int:
	var damage = int(skill.get(damage_key, 0))
	var strength = player.get_total_strength() if player.has_method("get_total_strength") else player.strength
	damage += int(strength * float(skill.get("str_scaling", 0.0)))

	var defense = 0
	if "defense_power" in target_entity:
		defense = target_entity.defense_power
	elif "defense" in target_entity:
		defense = target_entity.defense
	return max(1, damage - defense)

func _is_throw_wall(grid_pos: Vector2i) -> bool:
	if not _is_grid_in_bounds(grid_pos):
		return true
	var cell = _map_data[grid_pos.x][grid_pos.y]
	return cell in [
		CellType.WALL,
		CellType.WOOD_WALL,
		CellType.DOOR_CLOSED,
		CellType.DOOR_LOCKED,
		CellType.TREE,
		CellType.TREE_FRUIT,
		CellType.ROCK
	]

func _get_throw_collision_entity(thrown_entity, grid_pos: Vector2i):
	for entity in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(entity) or entity == thrown_entity or entity == player:
			continue
		if entity.is_in_group("items") or not entity.has_method("take_damage"):
			continue
		if tile_map.local_to_map(entity.position) == grid_pos:
			return entity
	return null

func _can_throw_target_to(target_entity, grid_pos: Vector2i) -> bool:
	if not _is_grid_in_bounds(grid_pos):
		return false

	var cell = _map_data[grid_pos.x][grid_pos.y]
	if cell in [
		CellType.WALL,
		CellType.WOOD_WALL,
		CellType.DOOR_CLOSED,
		CellType.DOOR_LOCKED,
		CellType.TREE,
		CellType.TREE_FRUIT,
		CellType.ROCK,
		CellType.FURNITURE,
		CellType.LAVA
	]:
		return false

	for entity in get_tree().get_nodes_in_group("entities"):
		if not is_instance_valid(entity) or entity == target_entity or entity.is_in_group("items"):
			continue
		if tile_map.local_to_map(entity.position) == grid_pos:
			return false

	return true

func _execute_directional_skill(target_pos: Vector2, _targeting_skill: Dictionary):
	var action_floor_epoch = _floor_epoch
	var current_skill_id = _targeting_skill.get("id", "")
	# Water-only gate (double-check in case terrain changed after targeting started)
	if _targeting_skill.get("requires_water", false) and player and not player.is_on_water:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("水中でないと使えない！", Color.CYAN)
		target_manager.cancel_targeting()
		_current_game_state = TurnPhase.PLAYER_TURN
		return
	if current_skill_id == "collapse":
		await _execute_collapse_skill(target_pos, _targeting_skill)
		return
	elif current_skill_id == "gale_thrust":
		await _execute_gale_thrust_skill(target_pos, _targeting_skill)
		return
	elif current_skill_id == "helm_splitter":
		await _execute_helm_splitter_skill(target_pos, _targeting_skill)
		return
	elif current_skill_id == "super_seoi_nage":
		await _execute_super_seoi_nage_skill(target_pos, _targeting_skill)
		return

	# 1. Path & Hit Calculation (Directional/Projectile)
	var player_grid = tile_map.local_to_map(player.position)
	var target_grid = tile_map.local_to_map(target_pos)
	var line_points = _get_line_points(player_grid, target_grid)
	var height_obstacle = _get_height_occluder(player_grid, target_grid)
	
	var hit_pos = target_grid
	var hit_entity = null
	
	# Range Check
	var max_range = _targeting_skill.get("range", 6)
	
	for i in range(1, line_points.size()):
		var p = line_points[i]
		
		# Limit Range
		if i > max_range:
			hit_pos = line_points[i-1]
			break
			
		if p.x < 0 or p.x >= MAP_WIDTH or p.y < 0 or p.y >= MAP_HEIGHT:
			hit_pos = line_points[i-1]
			break
		
		if p == height_obstacle:
			hit_pos = p
			break

		# Check Walls or Doors
		if _map_data[p.x][p.y] in [CellType.WALL, CellType.WOOD_WALL] or _map_data[p.x][p.y] == CellType.DOOR_CLOSED or _map_data[p.x][p.y] == CellType.DOOR_LOCKED:
			hit_pos = p if _map_data[p.x][p.y] == CellType.WOOD_WALL else line_points[i-1]
			break
		
		# Check Enemies
		for enemy in get_tree().get_nodes_in_group("entities"):
			if is_instance_valid(enemy) and enemy != player and enemy.has_method("take_damage"):
				var e_grid = tile_map.local_to_map(enemy.position)
				if e_grid == p:
					if current_skill_id == "grass_snipe" and i == 1:
						continue
					hit_entity = enemy
					hit_pos = p
					break
		if hit_entity: break
		
		hit_pos = p
	
	# 2. Visual Animation
	var projectile_color = Color.RED # Default Fireball
	if _targeting_skill.get("id", "") == "lightning": projectile_color = Color.YELLOW
	elif _targeting_skill.get("id", "") in ["iceball", "ice_bolt"]: projectile_color = Color.CYAN
	elif _targeting_skill.get("id", "") == "web_shot": projectile_color = Color.WHITE
	elif _targeting_skill.get("id", "") == "blood_beam": projectile_color = Color(0.7, 0.0, 0.1)
	elif _targeting_skill.get("id", "") == "grass_snipe": projectile_color = Color(0.1, 0.8, 0.3)
	elif _targeting_skill.get("id", "") == "water_gun": projectile_color = Color(0.2, 0.6, 1.0)
	
	var projectile_sprite = Sprite2D.new()
	var img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	
	# Create a simple circle texture
	var center = Vector2(8, 8)
	for x in range(16):
		for y in range(16):
			if Vector2(x, y).distance_to(center) <= 6:
				img.set_pixel(x, y, projectile_color)
				
	projectile_sprite.texture = ImageTexture.create_from_image(img)
	add_child(projectile_sprite)
	projectile_sprite.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	
	var target_world_pos = Vector2(hit_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	var tween = create_tween()
	tween.tween_property(projectile_sprite, "position", target_world_pos, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(projectile_sprite.queue_free)
	
	# Spawn impact particles
	var projectile_particle_type = "fire"
	if current_skill_id == "lightning":
		projectile_particle_type = "lightning"
		BlowEffect.bolt(self, player.position + Vector2.ONE * TILE_SIZE / 2.0, target_world_pos, true)
	elif current_skill_id in ["iceball", "ice_bolt"]: projectile_particle_type = "ice"
	elif current_skill_id == "web_shot": projectile_particle_type = "web"
	elif current_skill_id == "blood_beam": projectile_particle_type = "blood"
	elif current_skill_id == "grass_snipe": projectile_particle_type = "leaf"
	elif current_skill_id == "water_gun": projectile_particle_type = "water"
	
	_spawn_skill_particles(target_world_pos, projectile_particle_type, 0.4)
	
	await tween.finished
	
	# Melt ice if fire skill
	if current_skill_id in ["fireball", "explosion", "meteor"]:
		if _map_data[hit_pos.x][hit_pos.y] == CellType.ICE and _frozen_tiles.has(hit_pos):
			_map_data[hit_pos.x][hit_pos.y] = CellType.WATER
			_frozen_tiles.erase(hit_pos)
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("[炎] 氷が溶けた！", Color.ORANGE)
			_setup_pathfinding()
			_calculate_fov()
			_draw_map()
	
	var lightning_positions = _capture_lightning_positions() if current_skill_id == "lightning" else {}

	# 3. Apply Effect
	var sent_back = hit_entity != null and CrystalWard.is_turned(_targeting_skill) and CrystalWard.guards(self, hit_entity)
	if hit_entity:
		var dmg = _calculate_skill_damage(_targeting_skill, hit_entity)
			
		# Critical Check
		var is_crit = false
		if player and "crit_rate" in player:
			if randf() < player.crit_rate:
				is_crit = true
				dmg *= 2
				
		if dmg > 0 and is_instance_valid(hit_entity):
			var elems = _get_skill_elements(_targeting_skill)
			# 影の行動記録（方向スキル）
			if shadow_clone_manager:
				shadow_clone_manager.record(player, {"type": "skill", "kind": "shot", "skill_id": current_skill_id, "target_grid": hit_pos, "damage": dmg, "elements": elems, "turned": CrystalWard.is_turned(_targeting_skill), "particle": projectile_particle_type})
			if sent_back:
				CrystalWard.new(self, player, dmg, elems, func(who):
					if "fire" in elems: who.apply_effect("burn", CrystalWard.BURN.duplicate())).turns(hit_entity)
			elif has_node("/root/LogUI"):
				var e_name = hit_entity.name
				if "enemy_name" in hit_entity:
					e_name = hit_entity.enemy_name
				var crit_text = " (会心!)" if is_crit else ""
				get_node("/root/LogUI").add_log("%s が命中！ %s に %d ダメージ！%s" % [_targeting_skill.get("name", "?"), e_name, dmg, crit_text], Color.ORANGE)
			if not sent_back: hit_entity.take_damage(dmg, player, elems)
				
		var effect = _targeting_skill.get("effect", "")
		if effect != "" and not sent_back and is_instance_valid(hit_entity) and hit_entity.has_method("apply_effect"):
			if effect == "burn":
				hit_entity.apply_effect("burn", SpellFocus.burn(player)) # Strong burn
			elif effect == "freeze":
				SpellFocus.freeze(player, hit_entity)
			elif effect == "paralyze":
				Holding.bind(hit_entity, 3, "糸を振りほどいた")

		# MUG (Steal Gold)
		if _targeting_skill.get("steal_gold", false):
			var stolen = randi_range(5, 15)
			player.gold += stolen
			if has_node("/root/LogUI"):
				get_node("/root/LogUI").add_log("%d ゴールドを盗んだ！" % stolen, Color.YELLOW)

		# BLOOD BEAM: 盲目効果 + 状態異常転移 (存存チェック不要な処理)
		if current_skill_id == "blood_beam" and not sent_back:
			# 盲目効果 (40%確率)
			var blind_chance = _targeting_skill.get("blind_chance", 0.4)
			if is_instance_valid(hit_entity) and randf() < blind_chance and hit_entity.has_method("apply_effect"):
				hit_entity.apply_effect("blind", {"duration": 4})

			# 状態異常転移: プレイヤーの全状態異常を対象に付与
			if is_instance_valid(hit_entity) and _targeting_skill.get("transfer_status", false) and "status_effects" in player:
				for eff_id in player.status_effects.keys():
					if eff_id == Might.ID: continue # a boon, not an ailment
					if hit_entity.has_method("apply_effect"):
						var eff_data = player.status_effects[eff_id].duplicate()
						hit_entity.apply_effect(eff_id, eff_data)
						if has_node("/root/LogUI"):
							var e_name = hit_entity.name
							if "enemy_name" in hit_entity: e_name = hit_entity.enemy_name
							get_node("/root/LogUI").add_log("%s に %s を転移した！" % [e_name, eff_id], Color(0.8, 0.3, 0.9))
	else:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%s は何にも当たらなかった。" % _targeting_skill.get("name", "?"), Color.GRAY)

	# BLOOD BEAM: HP消費はヒット・ミスに関わらず必ず発生
	if current_skill_id == "blood_beam":
		var hp_cost = _targeting_skill.get("hp_cost", 5)
		player.hp = max(1, player.hp - hp_cost)
		# take_damage() を経由しないので自動回復カウンターを手動リセット
		player.turns_since_damage = 0
		if PlayerUi:
			PlayerUi.update_hp(player.hp, player.max_hp)
		_spawn_skill_particles(player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0), "blood", 0.5)
		# プレイヤーのいるマスに血痕を描画（永続）
		_spawn_blood_decal(tile_map.local_to_map(player.position), true, true)
		# 着弾マスにも血痕を描画（永続）
		_spawn_blood_decal(hit_pos, false, true)


	# Lightning-Water Synergy: Electrify connected water tiles
	if _targeting_skill.get("id", "") == "lightning":
		# Player Chain Lightning Logic
		if hit_entity and not sent_back: # Was hit initially
			var center_pos = Vector2(hit_pos) * TILE_SIZE + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
			var chain_dmg = _targeting_skill.get("damage", 0)
			if _targeting_skill.get("is_magic", false) and player:
				chain_dmg += SpellFocus.power(player, _targeting_skill)
			var ignore = hit_entity if is_instance_valid(hit_entity) else null
			var hit_list = []
			if ignore: hit_list.append(ignore)
			var neighbors = _find_chain_neighbors_by_pos(center_pos, hit_list, ignore, lightning_positions, player)
			var ward = _lightning_ward(player, chain_dmg)
			for n in neighbors:
				if not hit_list.has(n): BlowEffect.bolt(self, center_pos, lightning_positions[n])
				_apply_chain_lightning(player, n, chain_dmg, 3, hit_list, lightning_positions, ward)

		if _is_wet_tile(hit_pos):
			_electrify_water(hit_pos)
	
	# Fire-Grass Synergy: Ignite grass tiles
	var effect = _targeting_skill.get("effect", "")
	if not sent_back and (effect == "burn" or "fire" in _get_skill_elements(_targeting_skill)):
		var hit_cell = _map_data[hit_pos.x][hit_pos.y]
		if _is_flammable_tile(hit_pos):
			hazard_manager.land_fire(hit_pos)
		elif hit_cell == CellType.WATER:
			# Fire-Water Synergy: Create steam
			_create_steam(hit_pos)
	
	# Ice-Water Synergy: Freeze water tiles
	if _targeting_skill.get("id", "") in ["iceball", "ice_bolt"]:
		var hit_cell = _map_data[hit_pos.x][hit_pos.y]
		if hit_cell == CellType.WATER:
			_freeze_water(hit_pos, false)

	# 4. Notify Player to consume MP
	if player.has_method("on_skill_executed"):
		player.on_skill_executed(_targeting_skill, false)
		
	# 5. End Turn
	target_manager.cancel_targeting()
	await _end_player_turn(action_floor_epoch, "skill:" + str(_targeting_skill.get("id", "directional")))

# === WORLD MAP EXPANSION ===
const WorldCell = MapDefinitions.WorldCell

func _init_world_map():
	var generator = DungeonGenerator.new()
	_world_map_data = generator.generate_world_map()
	land_seed = randi() + 1
	
	var start_pos = Vector2i.ZERO
	var found_village = false
	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			if _world_map_data[x][y] == WorldCell.VILLAGE:
				start_pos = Vector2i(x, y)
				found_village = true
				break
		if found_village: break
		
	if not found_village:
		for x in range(MAP_WIDTH):
			for y in range(MAP_HEIGHT):
				if _world_map_data[x][y] == WorldCell.GRASS:
					start_pos = Vector2i(x, y)
					found_village = true
					break
			if found_village: break
			
	_world_player_pos = start_pos
	_starting_village_pos = start_pos
	_is_on_world_map = false
	
	_dungeon_sites = DungeonSites.settle(_world_map_data, start_pos)
	# There is always another village to find.
	var villages = 0
	for column in _world_map_data: villages += column.count(WorldCell.VILLAGE)
	if villages < 2:
		var taken: Array[Vector2i] = []
		taken.assign(_dungeon_sites.values())
		var spot = DungeonSites.free_spot(_world_map_data, start_pos, taken)
		_world_map_data[spot.x][spot.y] = WorldCell.VILLAGE

	# Generate local overworld for the starting village
	var result = generator.generate_map(0, 0, WorldCell.VILLAGE, self, true)
	_map_data = result["map_data"]
	_height_data = ElevationMap.generate(_map_data)
	_rooms = result["rooms"]
	_village_data = result.get("village", {})
	if world_objects: world_objects.load_generated(result.get("world_objects", []))
	if terrain_features: terrain_features.load_generated(result.get("terrain_features", []))
	generator.free()
	
	_visible_tiles.resize(MAP_WIDTH)
	_explored_tiles.resize(MAP_WIDTH)
	for x in range(MAP_WIDTH):
		_visible_tiles[x] = []
		_visible_tiles[x].resize(MAP_HEIGHT)
		_explored_tiles[x] = []
		_explored_tiles[x].resize(MAP_HEIGHT)
		for y in range(MAP_HEIGHT):
			_visible_tiles[x][y] = false
			_explored_tiles[x][y] = false

	# フロア0のマップ生成はmap_controllerを経由しないため、ここでパスファインディングを初期化する
	map_controller.map_data = _map_data
	_setup_pathfinding()

# The map is only looked at: whoever closes it finds everything as it was,
# themselves on the same tile.
var _before_map := {} # {area, corpses, arts, lamps, effects: tile -> status effects}
var _back_from_map := false # the area is just being put back like that

func _note_before_map():
	_before_map = {"area": _world_player_pos, "effects": {},
		"corpses": corpse_manager.serialize() if corpse_manager else [], "arts": campaign.arts.pack() if campaign else [], "lamps": campaign.lamps.pack() if campaign else {}}
	for group in ["enemies", "npcs"]:
		for one in get_tree().get_nodes_in_group(group):
			if not one.is_queued_for_deletion() and not one.status_effects.is_empty(): _before_map.effects[tile_map.local_to_map(one.position)] = one.status_effects.duplicate(true)

func _put_back_after_map():
	if corpse_manager: corpse_manager.restore(_before_map.corpses, corpse_manager.fallen)
	if campaign:
		campaign.arts.unpack(_before_map.arts)
		campaign.lamps.unpack(_before_map.lamps)
		campaign.lamps.lay_again()
		if not campaign.lamps.bridges.is_empty(): campaign.lamps._ground_changed(campaign.lamps.bridges.keys())
	for group in ["enemies", "npcs"]:
		for one in get_tree().get_nodes_in_group(group):
			var at = tile_map.local_to_map(one.position)
			if one.is_queued_for_deletion() or not _before_map.effects.has(at): continue
			one.status_effects = _before_map.effects[at].duplicate(true)
			one._update_status_visuals()

# M: opens the world map, and closes it again. Whoever is just walking stops first.
const MAP_PATIENCE = 1500 # ms

func toggle_world_map():
	if _is_on_world_map: return travel.close()
	if target_manager and target_manager.is_active(): return
	_cancel_active_auto_movement()
	var since = Time.get_ticks_msec()
	while not is_at_rest():
		if Time.get_ticks_msec() - since > MAP_PATIENCE: return
		await get_tree().process_frame
	_zoom_out_to_world_map()

func _zoom_out_to_world_map():
	if _is_on_world_map:
		return
	if current_floor != 0:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("ここではワールドマップを開けない！", Color(0.9, 0.4, 0.4))
		return
	if TerrainScoop.held(player) == TerrainScoop.CREATURE:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%sを抱えたままでは、遠くへ旅立てない。" % player.scooped.name, Color(0.9, 0.4, 0.4))
		return
		
	_cancel_active_auto_movement()
	# Save current local map to cache
	_note_before_map()
	if corpse_manager: corpse_manager.clear_all()
	_save_current_floor_to_cache()
	_clear_floor_state()
	if world_objects: world_objects.clear_all()
	if terrain_features: terrain_features.clear_all()
	
	# Gather allies data so they travel with the player
	_saved_allies.clear()
	# (one just won over is in no other group: left standing, it would be there twice)
	var allies = get_tree().get_nodes_in_group("allies")
	for ally in allies:
		if is_instance_valid(ally) and not ally.is_queued_for_deletion():
			_saved_allies.append(_pack_ally(ally))
			for group in ["allies", "npcs", "enemies", "entities"]: ally.remove_from_group(group)
			ally.queue_free()

	# Safely clear all entities from the active scene tree to prevent world map interaction
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemies")
			enemy.remove_from_group("entities")
			enemy.queue_free()
			
	for npc in get_tree().get_nodes_in_group("npcs"):
		if is_instance_valid(npc):
			npc.remove_from_group("npcs")
			npc.remove_from_group("entities")
			npc.queue_free()
			
	for item in get_tree().get_nodes_in_group("items"):
		if is_instance_valid(item):
			item.remove_from_group("items")
			item.remove_from_group("entities")
			item.queue_free()
			
	for torch in get_tree().get_nodes_in_group("torches"):
		if is_instance_valid(torch):
			torch.remove_from_group("torches")
			torch.queue_free()
			
	# Clear other temporary local map graphics like fire overlays, steam overlays, blood decals
	get_tree().call_group("fire_overlays", "queue_free")
	get_tree().call_group("blood_decals", "queue_free")
	
	_is_on_world_map = true
	_update_lighting_for_map_type()
	player.position = Vector2(_world_player_pos) * TILE_SIZE
	_last_player_grid_pos = _world_player_pos
	camera.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	camera.reset_smoothing()
	
	_draw_world_map()
	
	if PlayerUi:
		PlayerUi.update_floor("ワールド")
	announce_area()
		
	travel.open()

func _zoom_in_to_local_map():
	if not _is_on_world_map:
		return
	if target_manager.targeting_travel: target_manager.cancel_targeting()
		
	var cell_type = _world_map_data[_world_player_pos.x][_world_player_pos.y]
	if cell_type == WorldCell.SEA or cell_type == WorldCell.MOUNTAIN:
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("ここには進入できない！", Color(0.9, 0.2, 0.2))
		return
		
	_is_on_world_map = false
	_update_lighting_for_map_type()
	
	# Restore 2D visuals and hide ASCII overlay
	tile_map.visible = true
	if is_instance_valid(player):
		player.visible = true
	if _ascii_map_layer:
		_ascii_map_layer.visible = false
	
	var cache_key = "local_overworld_%d_%d" % [_world_player_pos.x, _world_player_pos.y]
	_back_from_map = _before_map.get("area") == _world_player_pos and _floor_caches.has(cache_key)
	if not _load_floor_from_cache(cache_key, false, false, not _back_from_map):
		# Clear old entities before generating
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy): enemy.queue_free()
		for npc in get_tree().get_nodes_in_group("npcs"):
			if is_instance_valid(npc): npc.queue_free()
		for item in get_tree().get_nodes_in_group("items"):
			if is_instance_valid(item): item.queue_free()
		for torch in get_tree().get_nodes_in_group("torches"):
			if is_instance_valid(torch): torch.queue_free()
			
		_generate_map(cell_type)
		_setup_pathfinding()
		
		var fallback_spawn = Vector2i(MAP_WIDTH / 2, MAP_HEIGHT / 2)
		if not _rooms.is_empty():
			fallback_spawn = _rooms[0].get_center()
		var spawn_pos = _get_center_spawn_pos(fallback_spawn)
		player.position = Vector2(spawn_pos) * TILE_SIZE
		_last_player_grid_pos = spawn_pos
		
		if cell_type == WorldCell.VILLAGE:
			_spawn_village_npcs()
		else:
			_spawn_enemies()
			_spawn_items()
			_spawn_traps()
		_spawn_torches()
		
		# Spawn saved allies near the player
		for adata in _saved_allies:
			_spawn_ally_near_player(adata)
		_saved_allies.clear()
		
	# Sync VisibilityManager
	if visibility_manager:
		visibility_manager.map_data = _map_data
		visibility_manager.visible_tiles = _visible_tiles
		visibility_manager.explored_tiles = _explored_tiles
		visibility_manager.calculate_fov()
		visibility_manager.draw_map()
	else:
		_calculate_fov()
		_draw_map()
		
	camera.position = player.position + Vector2(TILE_SIZE/2.0, TILE_SIZE/2.0)
	camera.reset_smoothing()
	
	if PlayerUi:
		PlayerUi.update_floor(0)
	if _back_from_map:
		_put_back_after_map()
		_back_from_map = false
		_settle_into_area()
		_draw_height_overlay()
		if has_node("/root/LogUI"): get_node("/root/LogUI").add_log("地図をしまった。", UiPalette.INFO)
	else:
		announce_area()
		if has_node("/root/LogUI"):
			get_node("/root/LogUI").add_log("%sに足を踏み入れた。" % area_display_name()[0], UiPalette.GOOD)
		_record_journey.call_deferred()
	_before_map = {}

func _draw_world_map():
	tile_map.clear_layer(LAYER_VISIBLE)
	tile_map.clear_layer(LAYER_MEMORY)
	# Remembered tiles of the local map we just left must not show through.
	if is_instance_valid(memory_tile_map): memory_tile_map.clear()
	
	# Clear old overlays
	get_tree().call_group("fire_overlays", "queue_free")
	get_tree().call_group("world_village_icons", "queue_free")
	
	# Hide all non-player entities on world map
	for entity in get_tree().get_nodes_in_group("entities"):
		if is_instance_valid(entity) and entity != player:
			entity.visible = false
	for torch in get_tree().get_nodes_in_group("torches"):
		if is_instance_valid(torch):
			torch.visible = false
			
	# Restore 2D TileMap and Player sprite (drawing ASCII tiles directly onto them!)
	tile_map.visible = true
	if is_instance_valid(player):
		player.visible = true
		
	# Hide the full-screen terminal text overlay
	if _ascii_map_layer:
		_ascii_map_layer.visible = false
		
	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			# Every land has its own look (desert, snow, rivers ...), see WorldMapTiles.
			var tile_coords = Vector2i(x, y)
			tile_map.set_cell(LAYER_VISIBLE, tile_coords, 0, WorldMapTiles.atlas_for(_world_map_data[x][y], tile_coords))
			
	_draw_height_overlay()
	if minimap_controller:
		minimap_controller.update_minimap()

func _deserialize_world_map(map_array: Array) -> Array:
	var map = []
	map.resize(MAP_WIDTH)
	for x in range(MAP_WIDTH):
		map[x] = []
		map[x].resize(MAP_HEIGHT)
		for y in range(MAP_HEIGHT):
			if x < map_array.size() and y < map_array[x].size():
				map[x][y] = int(map_array[x][y])
			else:
				map[x][y] = WorldCell.SEA
	return map

func _ensure_ascii_map_overlay():
	if _ascii_map_layer:
		return
		
	_ascii_map_layer = CanvasLayer.new()
	_ascii_map_layer.layer = 95
	add_child(_ascii_map_layer)
	
	# Solid near-black background covering the entire main screen
	var bg_panel = Panel.new()
	bg_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg_style = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.04, 0.04, 0.05, 1.0)
	bg_panel.add_theme_stylebox_override("panel", bg_style)
	_ascii_map_layer.add_child(bg_panel)
	
	# Center container to center the entire terminal layout on the screen
	var center_container = CenterContainer.new()
	center_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	center_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ascii_map_layer.add_child(center_container)
	
	# Monospace terminal view vertical layout (no floating panel/borders)
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	center_container.add_child(vbox)
	
	# Header with map info
	var header = HBoxContainer.new()
	vbox.add_child(header)
	
	var title = Label.new()
	title.text = ">> WORLD MAP >>"
	title.add_theme_color_override("font_color", Color(0.85, 0.68, 0.25))
	title.add_theme_font_size_override("font_size", 14)
	header.add_child(title)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	
	var info_lbl = Label.new()
	info_lbl.text = "方向キーで移動 | 進入可能なマスで Enter を押してズームイン"
	info_lbl.add_theme_color_override("font_color", Color(0.55, 0.55, 0.58))
	info_lbl.add_theme_font_size_override("font_size", 11)
	header.add_child(info_lbl)
	
	var sep = ColorRect.new()
	sep.color = Color(0.25, 0.25, 0.28, 0.4)
	sep.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep)
	
	_ascii_map_label = RichTextLabel.new()
	_ascii_map_label.bbcode_enabled = true
	_ascii_map_label.scroll_active = false
	_ascii_map_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ascii_map_label.custom_minimum_size = Vector2(960, 950)
	
	var mono_font = SystemFont.new()
	mono_font.font_names = PackedStringArray(["Consolas", "Courier New", "Courier", "MS Gothic", "monospace"])
	_ascii_map_label.add_theme_font_override("normal_font", mono_font)
	_ascii_map_label.add_theme_font_size_override("normal_font_size", 16)
	_ascii_map_label.add_theme_constant_override("line_separation", 3)
	vbox.add_child(_ascii_map_label)

func _update_ascii_map_text():
	if not _ascii_map_label:
		return
		
	var final_bbcode = ""
	for y in range(MAP_HEIGHT):
		for x in range(MAP_WIDTH):
			if Vector2i(x, y) == _world_player_pos:
				final_bbcode += "[color=#ffffff]@[/color] "
				continue
				
			var cell = _world_map_data[x][y]
			match cell:
				WorldCell.SEA:
					final_bbcode += "[color=#385c7d]~[/color] "
				WorldCell.GRASS:
					final_bbcode += "[color=#4a634a].[/color] "
				WorldCell.FOREST:
					final_bbcode += "[color=#2b663b]T[/color] "
				WorldCell.MOUNTAIN:
					final_bbcode += "[color=#6b5c4d]^[/color] "
				WorldCell.VILLAGE:
					final_bbcode += "[color=#d4a73b]V[/color] "
				WorldCell.DUNGEON:
					final_bbcode += "[color=#c23c3c]D[/color] "
				WorldCell.ROAD:
					final_bbcode += "[color=#57575e]#[/color] "
				_:
					final_bbcode += "  "
		final_bbcode += "\n"
		
	_ascii_map_label.text = final_bbcode

func _update_lighting_for_map_type():
	var canvas_modulate = get_node_or_null("CanvasModulate")
	var uses_shadow_occluders = not _is_on_world_map and current_floor > 0

	if shadow_manager:
		shadow_manager.visible = uses_shadow_occluders
		if uses_shadow_occluders and not _map_data.is_empty():
			shadow_manager.rebuild(_map_data)

	if _is_on_world_map:
		if canvas_modulate:
			canvas_modulate.visible = false
			canvas_modulate.color = Color(1.0, 1.0, 1.0, 1.0)
		if is_instance_valid(player):
			var world_map_light = player.get_node_or_null("PointLight2D")
			if world_map_light:
				world_map_light.visible = false
				if "enabled" in world_map_light:
					world_map_light.enabled = false
		return
	
	if canvas_modulate:
		canvas_modulate.visible = true
		canvas_modulate.color = _area_lighting()[0]
	
	if is_instance_valid(player):
		var p_light = player.get_node_or_null("PointLight2D")
		if p_light:
			p_light.visible = true
			if "enabled" in p_light:
				p_light.enabled = true
			_apply_floor_lighting(p_light, canvas_modulate)

func _apply_floor_lighting(p_light: PointLight2D, canvas_modulate):
	var lighting = _area_lighting()
	p_light.color = lighting[1]
	p_light.energy = lighting[2]
	var reach = campaign.open_sky.sight() if campaign else FOV_RADIUS
	p_light.texture_scale = LAMP_SCALE * reach / FOV_RADIUS
	
	if canvas_modulate:
		canvas_modulate.color = lighting[0]

# Each place has its own air: [darkness tint, torchlight tint]. Only the hue
# changes; brightness is matched to the shared values so every floor (and a
# loaded game) stays equally easy to see.
const AREA_TINTS = {
	"surface": [Color(0.20, 0.22, 0.30), Color(1.0, 0.80, 0.58)], # moonlit
	2: [Color(0.19, 0.23, 0.31), Color(0.94, 0.84, 0.70)], # 水
	3: [Color(0.20, 0.24, 0.23), Color(1.0, 0.83, 0.58)], # 森
	4: [Color(0.27, 0.20, 0.19), Color(1.0, 0.76, 0.52)], # 火山
	5: [Color(0.19, 0.22, 0.31), Color(0.92, 0.86, 0.80)], # 結晶
	90: [Color(0.17, 0.21, 0.34), Color(0.76, 0.86, 1.0)], # 天底: starlight
}

func _area_lighting() -> Array:
	var tint = [VISION_AMBIENT_COLOR, VISION_LIGHT_COLOR]
	if current_floor <= 0: tint = AREA_TINTS.surface
	elif AREA_TINTS.has(_current_branch): tint = AREA_TINTS[_current_branch]
	var lies = [_with_luma(tint[0], VISION_AMBIENT_COLOR), _with_luma(tint[1], VISION_LIGHT_COLOR), VISION_LIGHT_ENERGY]
	return campaign.open_sky.light(lies[0], lies[1], lies[2]) if current_floor <= 0 and campaign else lies

static func _with_luma(color: Color, reference: Color) -> Color:
	var luma = color.get_luminance()
	if luma <= 0.0: return reference
	var k = reference.get_luminance() / luma
	return Color(clampf(color.r * k, 0.0, 1.0), clampf(color.g * k, 0.0, 1.0), clampf(color.b * k, 0.0, 1.0), reference.a)

const TRAP_GLYPH = [".....", ".....", "..#..", "#.#.#", "#.#.#", "#####", "....."]
const TRAP_MARK_COLOR = Color(0.80, 0.52, 0.86)
const TRAP_MARK_MEMORY_COLOR = Color(0.42, 0.30, 0.48, 0.75)

# A revealed trap: spikes drawn in the tiles' own glyph style, dimmed like the
# rest of the memory map when out of sight. Both map renderers call this.
func _draw_trap_at(pos: Vector2i, tile_coords: Vector2i, in_sight: bool):
	if not _traps.has(pos) or not _traps[pos].get("is_revealed", false): return
	var mark = Sprite2D.new()
	mark.texture = TilesetManager.overlay_glyph(TRAP_GLYPH, TRAP_MARK_COLOR if in_sight else TRAP_MARK_MEMORY_COLOR)
	mark.centered = false
	mark.position = Vector2(tile_coords) * TILE_SIZE
	mark.z_index = 1
	mark.add_to_group("fire_overlays")
	add_child(mark)

func _update_shadow_cell(cell: Vector2i):
	if not shadow_manager or _is_on_world_map:
		return
	if cell.x < 0 or cell.x >= _map_data.size():
		return
	if cell.y < 0 or cell.y >= _map_data[cell.x].size():
		return
	var cell_type = _map_data[cell.x][cell.y]
	if cell_type in [CellType.WALL, CellType.WOOD_WALL] or cell_type == CellType.FLOOR:
		shadow_manager.rebuild(_map_data)
	else:
		shadow_manager.update_cell(cell, cell_type)

# Height remains independent of CellType; future flight/fall rules belong here.
func get_tile_height(pos: Vector2i) -> int:
	return ElevationMap.get_height(_height_data, pos)

func can_step_height(from: Vector2i, to: Vector2i) -> bool:
	return _is_on_world_map or absi(get_movement_height(from) - get_movement_height(to)) <= 1

func set_tile_height(pos: Vector2i, value: int):
	if not _is_grid_in_bounds(pos): return
	_height_data[pos.x][pos.y] = ElevationMap.NORMAL if _map_data[pos.x][pos.y] == CellType.ASH else clampi(value, ElevationMap.LOW, ElevationMap.HIGH)
	# Rebind grids after load/normalization without changing terrain obstacles.
	var navigation_heights = [] if _is_on_world_map else get_navigation_heights()
	for grid in [_astar_grid, _astar_grid_swim, _astar_grid_fly]:
		grid.heights = navigation_heights
	if visibility_manager: _calculate_fov()
	_draw_height_overlay()

func _draw_height_overlay():
	if corpse_manager: corpse_manager.refresh_visibility()
	if world_objects: world_objects.refresh_visibility()
	if next_door: next_door.refresh()
	if terrain_features: terrain_features.refresh_visibility()
	if terrain_look: terrain_look.refresh()
	if not ElevationMap.ENABLED:
		if is_instance_valid(_elevation_overlay): _elevation_overlay.hide()
		return
	if not is_instance_valid(_elevation_overlay):
		_elevation_overlay = load("res://world/elevation_overlay.gd").new()
		_elevation_overlay.main = self
		_elevation_overlay.z_index = 1
		add_child(_elevation_overlay)
	if not is_instance_valid(_elevation_blur):
		_elevation_blur = preload("res://world/elevation_blur.gd").new()
		_elevation_blur.main = self
		# Same layer, after the terrain overlay; fire/items/actors stay sharp above it.
		_elevation_overlay.add_child(_elevation_blur)
	if not is_instance_valid(_terrain_foreground):
		_terrain_foreground = preload("res://world/terrain_foreground.gd").new()
		_terrain_foreground.main = self
		# Crisp terrain markings render after height shading and its blur.
		_elevation_overlay.add_child(_terrain_foreground)
	_elevation_overlay.visible = not _is_on_world_map
	_elevation_overlay.queue_redraw()
	_elevation_blur.queue_redraw()
	_terrain_foreground.queue_redraw()

# Liquid beds and water surfaces are separate; volume is in quarter-height units.
func get_default_liquid_volume(pos: Vector2i) -> int:
	if _map_data[pos.x][pos.y] in [CellType.WATER, CellType.ICE]:
		return maxi(1, (ElevationMap.NORMAL - get_tile_height(pos)) * 4)
	return 1

func get_surface_height(pos: Vector2i) -> float:
	if not ElevationMap.ENABLED: return float(ElevationMap.NORMAL)
	var bed = float(get_tile_height(pos))
	if not _is_grid_in_bounds(pos): return bed
	if _map_data[pos.x][pos.y] in [CellType.WATER, CellType.ICE]:
		var volume = int(_liquid_state.get(pos, {}).get("volume", get_default_liquid_volume(pos)))
		return bed + float(volume) / 4.0
	return bed

func get_movement_height(pos: Vector2i) -> int:
	return clampi(roundi(get_surface_height(pos)), ElevationMap.LOW, ElevationMap.HIGH)

func get_navigation_heights() -> Array:
	var result = _height_data.duplicate(true)
	for x in range(result.size()):
		for y in range(result[x].size()):
			result[x][y] = get_movement_height(Vector2i(x, y))
	return result

func _update_height_camera(delta: float):
	if not is_instance_valid(camera) or not is_instance_valid(player): return
	var zoom_value = BASE_CAMERA_ZOOM
	if ElevationMap.ENABLED and not _is_on_world_map:
		var pos = tile_map.local_to_map(player.position)
		zoom_value += (clampf(get_surface_height(pos), 0.0, 2.0) - 1.0) * CAMERA_HEIGHT_ZOOM_STEP
	var target_zoom = Vector2.ONE * zoom_value * _view_zoom
	camera.zoom = camera.zoom.lerp(target_zoom, 1.0 - exp(-8.0 * maxf(0.0, delta)))

# 画面の拡大縮小。factor > 1 で拡大、< 1 で縮小。0 を渡すと元のサイズに戻す。
func change_view_zoom(factor: float) -> void:
	var previous = _view_zoom
	if factor <= 0.0:
		_view_zoom = 1.0
	else:
		_view_zoom = clampf(_view_zoom * factor, VIEW_ZOOM_MIN, VIEW_ZOOM_MAX)
		# Snap back to exactly 100% when a step lands next to it.
		if absf(_view_zoom - 1.0) < 0.03:
			_view_zoom = 1.0
	if has_node("ActionPreview"):
		var text = "表示倍率 %d%%" % roundi(_view_zoom * 100.0)
		if is_equal_approx(previous, _view_zoom) and factor > 0.0:
			text += "（これ以上は変えられません）"
		get_node("ActionPreview").show_notice(text)

# Eyes stand above the surface, so a ridge can hide a valley but a high
# observer can see over lower ground. Solid walls remain opaque at every height.
func _has_height_line_of_sight(from: Vector2i, to: Vector2i, height_at: Callable = Callable()) -> bool:
	return _get_height_occluder(from, to, height_at) == Vector2i(-1, -1)

func _get_height_occluder(from: Vector2i, to: Vector2i, height_at: Callable = Callable(), points: Array = []) -> Vector2i:
	if not ElevationMap.ENABLED: return Vector2i(-1, -1)
	if _is_on_world_map: return Vector2i(-1, -1)
	if not height_at.is_valid(): height_at = get_surface_height
	if points.is_empty(): points = _get_line_points(from, to)
	if points.size() <= 2: return Vector2i(-1, -1)
	var eye_start = float(height_at.call(from)) + 0.75
	var eye_end = float(height_at.call(to)) + 0.75
	for i in range(1, points.size() - 1):
		var ray_height = lerpf(eye_start, eye_end, float(i) / float(points.size() - 1))
		if float(height_at.call(points[i])) >= ray_height - 0.001: return points[i]
	return Vector2i(-1, -1)

func _get_preview_surface_height(pos: Vector2i) -> float:
	if not ElevationMap.ENABLED: return float(ElevationMap.NORMAL)
	var chunk = Vector2i(floori(float(pos.x) / MAP_WIDTH), floori(float(pos.y) / MAP_HEIGHT))
	var local = pos - chunk * Vector2i(MAP_WIDTH, MAP_HEIGHT)
	if chunk == Vector2i.ZERO: return get_surface_height(local)
	var preview = _get_overworld_preview_map(_world_player_pos + chunk)
	if preview.is_empty(): return 1.0
	var height = float(ElevationMap.get_height(preview.get("height_data", []), local))
	if preview.map_data[local.x][local.y] in [CellType.WATER, CellType.ICE]:
		var default_volume = maxi(1, (1 - int(height)) * 4)
		height += float(preview.get("liquid_state", {}).get(local, {}).get("volume", default_volume)) / 4.0
	return height
