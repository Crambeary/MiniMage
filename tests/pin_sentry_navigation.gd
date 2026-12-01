extends SceneTree

## Pins sentry navigation around objects (#37):
## - investigating, a sentry walks around a wall of crates to the spot, never through it
## - chasing to a last known position inside the crates, it stops at the nearest
##   reachable point and searches there, never entering them
## - a player behind the crates in the sentry's sight arc is not seen
## - the pots that had no collision shape now have one
## Each scenario is its own small level, far apart, all on one navigation map.
## Run: godot --headless --path . -s tests/pin_sentry_navigation.gd   (exit 0 = pass)

const SENTRY_SCENE := "res://assets/scenes/characters/sentry.tscn"
const TILESET_SCENE := "res://assets/scenes/tilesets/castle_tileset.tscn"
const FLOOR_TILE := Vector2i(17, 19)
const CRATE_TILE := Vector2i(17, 4)
const POT_TILES: Array[Vector2i] = [Vector2i(19, 13), Vector2i(20, 13), Vector2i(19, 15)]
const FLOOR_SIZE := Vector2i(20, 10)
const CRATE_COLUMN := 10
const CRATE_ROWS := Vector2i(2, 8)  # rows 2..7
const TIMEOUT := 20.0

var _tile_set: TileSet
var _elapsed := 0.0
var _failures := PackedStringArray()
var _far_player: Node2D

var _investigate_origin := Vector2(0, 0)
var _investigator: Node2D
var _investigate_done := false

var _chase_origin := Vector2(0, 1000)
var _chaser: Node2D
var _chase_done := false

var _sight_origin := Vector2(0, 2000)
var _watcher: Node2D
var _sight_player: Node2D
var _sight_done := false
var _sight_alertness := -1.0

var _deepest := {}


func _init() -> void:
	call_deferred("_setup")


func _setup() -> void:
	_tile_set = ((load(TILESET_SCENE) as PackedScene).instantiate() as TileMapLayer).tile_set
	for tile in POT_TILES:
		var data := _tile_data(tile)
		if data == null or data.get_collision_polygons_count(0) == 0:
			_failures.append("pot tile %s has no collision shape" % tile)

	var holder := Node2D.new()
	root.add_child(holder)
	_far_player = Node2D.new()
	_far_player.position = Vector2(-50000, -50000)
	holder.add_child(_far_player)

	_build_level(holder, _investigate_origin)
	_build_level(holder, _chase_origin)
	_build_level(holder, _sight_origin)

	# Investigate a spot straight across the crates.
	_investigator = _add_sentry(holder, _investigate_origin + Vector2(100, 80), _far_player)
	_investigator.player_last_known_position = _investigate_origin + Vector2(240, 80)
	_investigator.idle_task = _investigator.IdleTasks.INVESTIGATE_LKP

	# Chase to a last known position in the middle of the crates (unreachable).
	_chaser = _add_sentry(holder, _chase_origin + Vector2(100, 80), _far_player)
	_chaser.alertness_value = 1.0
	_chaser.chase_memory = 0.0
	_chaser.search_duration = 60.0
	_chaser._start_chase()
	_chaser.player_last_known_position = _crate_rect(_chase_origin).get_center()

	# Watch a player standing behind the crates, dead ahead.
	_sight_player = Node2D.new()
	_sight_player.position = _sight_origin + Vector2(220, 80)
	holder.add_child(_sight_player)
	_watcher = _add_sentry(holder, _sight_origin + Vector2(100, 80), _sight_player)
	_watcher.set_vision_direction(Vector2.RIGHT)


func _tile_data(tile: Vector2i) -> TileData:
	var source := _tile_set.get_source(0) as TileSetAtlasSource
	return source.get_tile_data(tile, 0) if source.has_tile(tile) else null


func _build_level(holder: Node2D, origin: Vector2) -> void:
	var level := Node2D.new()
	level.position = origin
	holder.add_child(level)
	var tiles := Node2D.new()
	tiles.name = "Tiles"
	level.add_child(tiles)
	var floor := TileMapLayer.new()
	floor.tile_set = _tile_set
	tiles.add_child(floor)
	var objects := TileMapLayer.new()
	objects.tile_set = _tile_set
	tiles.add_child(objects)
	for x in FLOOR_SIZE.x:
		for y in FLOOR_SIZE.y:
			floor.set_cell(Vector2i(x, y), 0, FLOOR_TILE)
	for y in range(CRATE_ROWS.x, CRATE_ROWS.y):
		objects.set_cell(Vector2i(CRATE_COLUMN, y), 0, CRATE_TILE)
	var navigation := LevelNavigation.new()
	navigation.floor_layer = floor
	navigation.obstacle_root = tiles
	level.add_child(navigation)


## World rect of the crate column in the level at origin.
func _crate_rect(origin: Vector2) -> Rect2:
	var tile := 16.0
	return Rect2(
		origin + Vector2(CRATE_COLUMN * tile, CRATE_ROWS.x * tile),
		Vector2(tile, (CRATE_ROWS.y - CRATE_ROWS.x) * tile)
	)


func _add_sentry(holder: Node2D, at: Vector2, player: Node2D) -> Node2D:
	var sentry: Node2D = (load(SENTRY_SCENE) as PackedScene).instantiate()
	sentry.position = at
	sentry.idle_task = sentry.IdleTasks.WAIT
	holder.add_child(sentry)
	(sentry.get_node("RigidBody2D") as RigidBody2D).freeze = true
	sentry.player = player
	sentry._player_previous_position = player.global_position
	return sentry


## Records how far inside the crates a sentry's feet ever got (0 = never inside).
func _track_overlap(key: String, sentry: Node2D, origin: Vector2) -> void:
	var rect := _crate_rect(origin)
	var p: Vector2 = sentry.global_position
	var depth := 0.0
	if rect.has_point(p):
		depth = minf(
			minf(p.x - rect.position.x, rect.end.x - p.x), minf(p.y - rect.position.y, rect.end.y - p.y)
		)
	_deepest[key] = maxf(_deepest.get(key, 0.0), depth)


func _physics_process(delta: float) -> bool:
	if _investigator == null:
		return false
	_elapsed += delta

	if not _investigate_done:
		_track_overlap("investigate", _investigator, _investigate_origin)
		if _investigator.idle_task == _investigator.IdleTasks.WAIT:
			_investigate_done = true
			var gap: float = _investigator.global_position.distance_to(
				_investigator.player_last_known_position
			)
			if gap > 10.5:
				_failures.append("investigating sentry stopped %.1f px from the spot" % gap)

	if not _chase_done:
		_track_overlap("chase", _chaser, _chase_origin)
		if _chaser.idle_task == _chaser.IdleTasks.SEARCH:
			_chase_done = true
			var rect := _crate_rect(_chase_origin)
			var gap := rect.get_center().distance_to(_chaser.global_position)
			if gap > rect.size.y / 2.0 + 16.0:
				_failures.append("chasing sentry searched %.1f px from the crates, not next to them" % gap)

	if not _sight_done and _elapsed >= 0.6:
		_sight_done = true
		_sight_alertness = _watcher.alertness_value
		if _sight_alertness > 0.0:
			_failures.append("sentry saw a player behind crates (alertness %.3f)" % _sight_alertness)
		_watcher.queue_free()

	if (_investigate_done and _chase_done and _sight_done) or _elapsed >= TIMEOUT:
		if not _investigate_done:
			_failures.append("investigating sentry never arrived (at %s, task %s)" % [_investigator.global_position, _investigator.idle_task])
		if not _chase_done:
			_failures.append("chasing sentry never started searching (at %s)" % _chaser.global_position)
		for key in _deepest:
			if _deepest[key] > 0.0:
				_failures.append("%s sentry walked %.1f px into the crates" % [key, _deepest[key]])
		_finish()
		return true
	return false


func _finish() -> void:
	print(
		"NAV investigate_at=%s chase_at=%s overlap=%s sight=%.3f t=%.2f"
		% [_investigator.global_position, _chaser.global_position, _deepest, _sight_alertness, _elapsed]
	)
	if _failures.is_empty():
		quit(0)
	else:
		push_error(", ".join(_failures))
		quit(1)
