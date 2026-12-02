extends SceneTree

## Pins what Sentry._nav_step() reports, so movement code can tell the cases apart:
## - MOVED while walking toward a target (with dir set to the heading)
## - ARRIVED once at the target (and stop_short counts as arrived)
## - WAITING while a level's navigation hasn't synced yet, without moving
## - an investigating sentry keeps investigating while navigation syncs, then
##   walks and arrives (WAITING must not read as arrived)
## Run: godot --headless --path . -s tests/pin_sentry_nav_step.gd   (exit 0 = pass)

const SENTRY_SCENE := "res://assets/scenes/characters/sentry.tscn"
const TILESET_SCENE := "res://assets/scenes/tilesets/castle_tileset.tscn"
const FLOOR_TILE := Vector2i(17, 19)
const TIMEOUT := 10.0

var _failures := PackedStringArray()
var _elapsed := 0.0
var _straight: Node2D
var _investigator: Node2D
var _saw_waiting_while_investigating := false
var _done := false


func _init() -> void:
	call_deferred("_setup")


func _setup() -> void:
	var holder := Node2D.new()
	root.add_child(holder)
	var far_player := Node2D.new()
	far_player.position = Vector2(-50000, -50000)
	holder.add_child(far_player)

	# No navigation anywhere near: straight-line steps, driven by hand.
	_straight = _add_sentry(holder, Vector2(5000, 5000), far_player)
	_straight.process_mode = Node.PROCESS_MODE_DISABLED
	_check_straight_steps()

	# A small level with navigation that has not synced yet.
	var tile_set: TileSet = ((load(TILESET_SCENE) as PackedScene).instantiate() as TileMapLayer).tile_set
	var level := Node2D.new()
	holder.add_child(level)
	var tiles := Node2D.new()
	level.add_child(tiles)
	var floor := TileMapLayer.new()
	floor.tile_set = tile_set
	tiles.add_child(floor)
	for x in 20:
		for y in 10:
			floor.set_cell(Vector2i(x, y), 0, FLOOR_TILE)
	var navigation := LevelNavigation.new()
	navigation.floor_layer = floor
	navigation.obstacle_root = tiles
	level.add_child(navigation)

	_investigator = _add_sentry(holder, Vector2(40, 80), far_player)
	var map: RID = _investigator.get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) != 0:
		_failures.append("navigation already synced at setup; WAITING not exercised")
	_investigator.player_last_known_position = Vector2(240, 80)
	_investigator.idle_task = _investigator.IdleTasks.INVESTIGATE_LKP


func _add_sentry(holder: Node2D, at: Vector2, player: Node2D) -> Node2D:
	var sentry: Node2D = (load(SENTRY_SCENE) as PackedScene).instantiate()
	sentry.position = at
	sentry.idle_task = sentry.IdleTasks.WAIT
	holder.add_child(sentry)
	(sentry.get_node("RigidBody2D") as RigidBody2D).freeze = true
	sentry.player = player
	sentry._player_previous_position = player.global_position
	return sentry


func _check_straight_steps() -> void:
	var s := _straight
	var start: Vector2 = s.global_position
	var target := start + Vector2(30, 0)
	var step = s._nav_step(target, 60.0, 0.25)
	if step != s.NavStep.MOVED:
		_failures.append("straight step reported %s, expected MOVED" % step)
	if not s.dir.is_equal_approx(Vector2.RIGHT):
		_failures.append("MOVED step left dir at %s, expected RIGHT" % s.dir)
	if not s.global_position.is_equal_approx(start + Vector2(15, 0)):
		_failures.append("straight step moved to %s, expected 15 px" % s.global_position)
	step = s._nav_step(target, 60.0, 0.25, 10.0)
	if step != s.NavStep.MOVED or not s.global_position.is_equal_approx(start + Vector2(20, 0)):
		_failures.append("stop_short step reported %s at %s" % [step, s.global_position])
	step = s._nav_step(target, 60.0, 0.25, 10.0)
	if step != s.NavStep.ARRIVED:
		_failures.append("within stop_short reported %s, expected ARRIVED" % step)
	step = s._nav_step(target, 60.0, 0.5)
	step = s._nav_step(target, 60.0, 0.5)
	if step != s.NavStep.ARRIVED or not s.global_position.is_equal_approx(target):
		_failures.append("at target reported %s at %s, expected ARRIVED" % [step, s.global_position])


func _physics_process(delta: float) -> bool:
	if _investigator == null or _done:
		return false
	_elapsed += delta
	var s := _investigator
	var map: RID = s.get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		_saw_waiting_while_investigating = true
		if s.idle_task != s.IdleTasks.INVESTIGATE_LKP:
			_failures.append("sentry left INVESTIGATE (task %s) while navigation synced" % s.idle_task)
			_finish()
			return true
		if not s.global_position.is_equal_approx(Vector2(40, 80)):
			_failures.append("sentry moved to %s before navigation synced" % s.global_position)
	if s.idle_task == s.IdleTasks.WAIT:
		var gap: float = s.global_position.distance_to(s.player_last_known_position)
		if gap > 10.5:
			_failures.append("investigator stopped %.1f px from the spot" % gap)
		_finish()
		return true
	if _elapsed >= TIMEOUT:
		_failures.append("investigator never arrived (at %s)" % s.global_position)
		_finish()
		return true
	return false


func _finish() -> void:
	_done = true
	if not _saw_waiting_while_investigating:
		_failures.append("never saw a frame with navigation unsynced")
	print("NAVSTEP investigator=%s t=%.2f" % [_investigator.global_position, _elapsed])
	if _failures.is_empty():
		quit(0)
	else:
		push_error(", ".join(_failures))
		quit(1)
