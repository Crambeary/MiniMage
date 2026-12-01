extends SceneTree

## Pins the off-screen sight range (#34 prototype, Marc: "fair and fun"):
## - an on-screen sentry spots a player at mid range
## - an off-screen sentry does not spot a player at that same range
## - an off-screen sentry still spots a player right next to it
## The camera sits on the on-screen sentry; the other two are far outside its view.
## Sentries are freed once checked: a catch would pause the tree (caught moment).
## Run: godot --headless --path . -s tests/pin_sentry_off_screen.gd   (exit 0 = pass)

const SENTRY_SCENE := "res://assets/scenes/characters/sentry.tscn"
const MID_RANGE := 150.0
const CHECK_AFTER := 0.5

var _level: Node2D
var _elapsed := 0.0
var _failures := PackedStringArray()
var _on_screen: Node2D
var _off_screen_far: Node2D
var _off_screen_near: Node2D
var _readings := {}


func _init() -> void:
	call_deferred("_setup")


func _setup() -> void:
	_level = Node2D.new()
	root.add_child(_level)

	var camera := Camera2D.new()
	camera.position = Vector2.ZERO
	_level.add_child(camera)
	camera.make_current()

	_on_screen = _add_sentry(Vector2.ZERO, _add_player(Vector2(MID_RANGE, 0)))
	_off_screen_far = _add_sentry(Vector2(4000, 0), _add_player(Vector2(4000 + MID_RANGE, 0)))
	_off_screen_near = _add_sentry(Vector2(8000, 0), Vector2.ZERO)
	_off_screen_near.player = _add_player(
		Vector2(8000 + _off_screen_near.off_screen_sight_range * 0.5, 0)
	)
	_off_screen_near._player_previous_position = _off_screen_near.player.global_position


func _add_player(at: Vector2) -> Node2D:
	var player := Node2D.new()
	player.position = at
	_level.add_child(player)
	return player


func _add_sentry(at: Vector2, player_or_zero) -> Node2D:
	var sentry: Node2D = (load(SENTRY_SCENE) as PackedScene).instantiate()
	sentry.position = at
	sentry.idle_task = sentry.IdleTasks.WAIT
	_level.add_child(sentry)
	(sentry.get_node("RigidBody2D") as RigidBody2D).freeze = true
	sentry.set_vision_direction(Vector2.RIGHT)
	if player_or_zero is Node2D:
		sentry.player = player_or_zero
		sentry._player_previous_position = player_or_zero.global_position
	return sentry


func _physics_process(delta: float) -> bool:
	if _on_screen == null:
		return false
	_elapsed += delta
	if _elapsed < CHECK_AFTER:
		return false

	_readings = {
		"on_screen": [_on_screen.is_on_screen(), _on_screen.alertness_value],
		"off_far": [_off_screen_far.is_on_screen(), _off_screen_far.alertness_value],
		"off_near": [_off_screen_near.is_on_screen(), _off_screen_near.alertness_value],
	}
	for sentry in [_on_screen, _off_screen_far, _off_screen_near]:
		sentry.queue_free()

	if not _readings.on_screen[0]:
		_failures.append("sentry under the camera did not count as on screen")
	if _readings.off_far[0] or _readings.off_near[0]:
		_failures.append("sentry far from the camera counted as on screen")
	if _readings.on_screen[1] <= 0.0:
		_failures.append("on-screen sentry did not spot a player %.0f px away" % MID_RANGE)
	if _readings.off_far[1] > 0.0:
		_failures.append(
			"off-screen sentry spotted a player %.0f px away (alertness %.3f)"
			% [MID_RANGE, _readings.off_far[1]]
		)
	if _readings.off_near[1] <= 0.0:
		_failures.append("off-screen sentry did not spot a player right next to it")

	print("OFFSCREEN %s" % _readings)
	if _failures.is_empty():
		quit(0)
	else:
		push_error(", ".join(_failures))
		quit(1)
	return true
