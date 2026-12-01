extends SceneTree

## Pins the #34 detection prototype (Dishonored/Hitman style):
## - a fast-moving player is heard from behind; a slow one is not
## - a moving player fills the sight meter faster than a still one
## - a chase that loses sight runs to the last known position, not the live one,
##   searches there, then returns to patrol agitated
## - an agitated sentry fills its sight meter faster
## Each scenario sits far from the others and gives its sentry its own player.
## Sentries are freed once checked: a catch would pause the tree (caught moment).
## Run: godot --headless --path . -s tests/pin_sentry_hearing_search.gd   (exit 0 = pass)

const SENTRY_SCENE := "res://assets/scenes/characters/sentry.tscn"
const FAST := 90.0
const SLOW := 40.0

var _level: Node2D
var _elapsed := 0.0
var _failures := PackedStringArray()

# Hearing
var _hear_sentry: Node2D
var _hear_player: Node2D
var _quiet_sentry: Node2D
var _quiet_player: Node2D
var _heard_signal := false

# Movement visibility
var _still_sentry: Node2D
var _still_player: Node2D
var _moving_sentry: Node2D
var _moving_player: Node2D
var _visibility_checked := false
var _still_alertness := 0.0
var _moving_alertness := 0.0

# Lose track and search
var _chase_sentry: Node2D
var _chase_player: Node2D
var _chase_origin := Vector2(0, 4000)
var _hide_at: Vector2
var _move_on_to: Vector2
var _hid := false
var _moved_on := false
var _saw_search := false
var _closest_to_new_spot := INF
var _search_spot := Vector2.INF
var _chase_done := false

# Agitation
var _calm_sentry: Node2D
var _calm_player: Node2D
var _agitated_sentry: Node2D
var _agitated_player: Node2D
var _agitation_checked := false
var _calm_alertness := 0.0
var _agitated_alertness := 0.0


func _init() -> void:
	call_deferred("_setup")


func _setup() -> void:
	_level = Node2D.new()
	root.add_child(_level)

	# Player behind the sentry (sentry looks right), inside hearing range.
	_hear_player = _add_player(Vector2(-50, -23))
	_hear_sentry = _add_sentry(Vector2.ZERO, Vector2.RIGHT, _hear_player)
	_hear_sentry.player_heard.connect(_on_heard)
	_quiet_player = _add_player(Vector2(950, -23))
	_quiet_sentry = _add_sentry(Vector2(1000, 0), Vector2.RIGHT, _quiet_player)

	# Players straight ahead at the same distance; one stays still.
	_still_player = _add_player(Vector2(2120, 0))
	_still_sentry = _add_sentry(Vector2(2000, 0), Vector2.RIGHT, _still_player)
	_moving_player = _add_player(Vector2(3115, 0))
	_moving_sentry = _add_sentry(Vector2(3000, 0), Vector2.RIGHT, _moving_player)

	# An alerted sentry chasing a player it can see.
	_chase_player = _add_player(_chase_origin + Vector2(60, 0))
	_chase_sentry = _add_sentry(_chase_origin, Vector2.RIGHT, _chase_player)
	_chase_sentry.chase_memory = 0.3
	_chase_sentry.search_duration = 1.0
	_chase_sentry.alertness_value = 1.0
	_hide_at = _chase_origin + Vector2(0, -400)
	_move_on_to = _chase_origin + Vector2(600, 600)

	_calm_player = _add_player(Vector2(5120, 0))
	_calm_sentry = _add_sentry(Vector2(5000, 0), Vector2.RIGHT, _calm_player)
	_agitated_player = _add_player(Vector2(6120, 0))
	_agitated_sentry = _add_sentry(Vector2(6000, 0), Vector2.RIGHT, _agitated_player)
	_agitated_sentry.is_agitated = true


func _add_player(at: Vector2) -> Node2D:
	var player := Node2D.new()
	player.position = at
	_level.add_child(player)
	return player


func _add_sentry(at: Vector2, facing: Vector2, player: Node2D) -> Node2D:
	var sentry: Node2D = (load(SENTRY_SCENE) as PackedScene).instantiate()
	sentry.position = at
	sentry.idle_task = sentry.IdleTasks.WAIT
	_level.add_child(sentry)
	(sentry.get_node("RigidBody2D") as RigidBody2D).freeze = true
	sentry.set_vision_direction(facing)
	sentry.player = player
	sentry._player_previous_position = player.global_position
	return sentry


## Moves a player back and forth along axis at a steady speed around its start.
func _jitter(player: Node2D, origin: Vector2, axis: Vector2, speed: float, amplitude: float) -> void:
	var travel := fmod(_elapsed * speed, amplitude * 4.0)
	var offset := travel if travel < amplitude * 2.0 else amplitude * 4.0 - travel
	player.global_position = origin + axis * (offset - amplitude)


func _physics_process(delta: float) -> bool:
	if _chase_sentry == null:
		return false
	_elapsed += delta
	_jitter(_hear_player, Vector2(-50, -8), Vector2.DOWN, FAST, 15.0)
	_jitter(_quiet_player, Vector2(950, -8), Vector2.DOWN, SLOW, 15.0)
	_jitter(_moving_player, Vector2(3120, 0), Vector2.RIGHT, FAST, 5.0)

	if not _visibility_checked and _elapsed >= 0.4:
		_visibility_checked = true
		_still_alertness = _still_sentry.alertness_value
		_moving_alertness = _moving_sentry.alertness_value
		_still_sentry.queue_free()
		_moving_sentry.queue_free()
		if _moving_sentry.alertness_value <= _still_sentry.alertness_value:
			_failures.append(
				(
					"moving player alertness %.3f not above still player %.3f"
					% [_moving_sentry.alertness_value, _still_sentry.alertness_value]
				)
			)
	if not _agitation_checked and _elapsed >= 0.4:
		_agitation_checked = true
		_calm_alertness = _calm_sentry.alertness_value
		_agitated_alertness = _agitated_sentry.alertness_value
		_calm_sentry.queue_free()
		_agitated_sentry.queue_free()
		if _agitated_sentry.alertness_value <= _calm_sentry.alertness_value * 1.3:
			_failures.append(
				(
					"agitated alertness %.3f not clearly above calm %.3f"
					% [_agitated_sentry.alertness_value, _calm_sentry.alertness_value]
				)
			)

	_step_chase()

	if _elapsed >= 1.0 and not _hear_checked:
		_check_quiet()
	if _chase_done and _hear_checked:
		_finish()
		return true
	if _elapsed > 12.0:
		_failures.append(
			(
				"chase scenario did not finish: task=%s search_seen=%s pos=%s"
				% [_chase_sentry.idle_task, _saw_search, _chase_sentry.global_position]
			)
		)
		_finish()
		return true
	return false


var _hear_checked := false
var _heard_alertness := 0.0


## The first time it hears the player the sentry must jump to suspicious.
func _on_heard(_listener: Node, _at: Vector2) -> void:
	if _heard_signal:
		return
	_heard_signal = true
	_heard_alertness = _hear_sentry.alertness_value
	if _heard_alertness < _hear_sentry.suspicion_threshold:
		_failures.append("hearing left alertness at %.3f, below suspicion" % _heard_alertness)
	_hear_sentry.queue_free.call_deferred()


func _check_quiet() -> void:
	_hear_checked = true
	if not _heard_signal:
		_failures.append("fast player behind the sentry was never heard")
	if _quiet_sentry.alertness_value != 0.0:
		_failures.append(
			"slow player behind the sentry was noticed, alertness %.3f" % _quiet_sentry.alertness_value
		)


func _step_chase() -> void:
	if _chase_done:
		return
	var s := _chase_sentry
	if not _hid and _elapsed >= 0.2:
		_hid = true
		if s.idle_task != s.IdleTasks.CHASE:
			_failures.append("alerted sentry was not chasing, task=%s" % s.idle_task)
		_chase_player.global_position = _hide_at
	if _hid and not _moved_on and _elapsed >= 0.2 + s.chase_memory + 0.2:
		_moved_on = true
		_chase_player.global_position = _move_on_to
	if _moved_on:
		_closest_to_new_spot = minf(_closest_to_new_spot, s.global_position.distance_to(_move_on_to))
	if s.idle_task == s.IdleTasks.SEARCH and not _saw_search:
		_saw_search = true
		_search_spot = s.global_position
	if _saw_search and s.idle_task == s.IdleTasks.PATROL:
		_chase_done = true
		if _search_spot.distance_to(_hide_at) > 2.0:
			_failures.append("searched at %s, not the last known %s" % [_search_spot, _hide_at])
		if _closest_to_new_spot < 500.0:
			_failures.append("sentry homed in on the player's new spot (%.1f px)" % _closest_to_new_spot)
		if not s.is_agitated:
			_failures.append("sentry not agitated after its search")
		if s.alertness_value >= s.suspicion_threshold:
			_failures.append("alertness %.3f still suspicious after the search" % s.alertness_value)
		if s.alertness_state != s.AlertnessState.IDLE:
			_failures.append("sentry state %s after the search, expected IDLE" % s.alertness_state)


func _finish() -> void:
	print(
		(
			"HEARING heard=%.3f quiet=%.3f | VIS still=%.3f moving=%.3f | AGIT calm=%.3f agitated=%.3f"
			+ " | CHASE search=%s closest_new=%.1f agitated=%s"
		)
		% [
			_heard_alertness,
			_quiet_sentry.alertness_value,
			_still_alertness,
			_moving_alertness,
			_calm_alertness,
			_agitated_alertness,
			_search_spot,
			_closest_to_new_spot,
			_chase_sentry.is_agitated
		]
	)
	if _failures.is_empty():
		quit(0)
	else:
		push_error(", ".join(_failures))
		quit(1)
