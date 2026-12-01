extends SceneTree

## Pins that a patrolling sentry reaches each waypoint and moves on.
## A step longer than twice the arrival radius used to overshoot the
## waypoint forever, so the sentry jittered on the spot flipping direction.
## Also pins the two paces: walk (speed) on patrol, run (run_speed) in a chase.
## Run: godot --headless --path . -s tests/pin_sentry_patrol_arrival.gd   (exit 0 = pass)

const PATROL_PATH := preload("res://assets/scripts/patrol_path_2d.gd")
const WAYPOINT := preload("res://assets/scripts/Waypoint2D.gd")
# Odd distances so a fixed step cannot land on a waypoint by luck.
const ODD_ROUTE: Array[Vector2] = [Vector2(0, 0), Vector2(53, 0), Vector2(53, -37), Vector2(0, -37)]
# Sentry's route in levels/main.tscn.
const MAIN_ROUTE: Array[Vector2] = [
	Vector2(-192, 0), Vector2(-192, -64), Vector2(-112, -64), Vector2(-112, 0)
]
const SECONDS := 4.0
const SENTRY_SCENE := "res://assets/scenes/characters/sentry.tscn"
const WALK_SPEED := 50.0
const RUN_SPEED := 100.0

var _failures: PackedStringArray = PackedStringArray()


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var delta := 1.0 / float(Engine.physics_ticks_per_second)
	for route in [ODD_ROUTE, MAIN_ROUTE]:
		for speed in range(40, 205, 5):
			_check_speed(route, float(speed), delta)
	_check_scene_speeds()
	_check_chase_runs(delta)
	if _failures.is_empty():
		print("SENTRY_PATROL_ARRIVAL ok")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL ", f)
		quit(1)


func _check_speed(points: Array[Vector2], speed: float, delta: float) -> void:
	var level := Node2D.new()
	root.add_child(level)
	var path: Node2D = PATROL_PATH.new()
	for p in points:
		var wp: Marker2D = WAYPOINT.new()
		wp.position = p
		path.add_child(wp)
	level.add_child(path)

	var sentry: Node2D = (load(SENTRY_SCENE) as PackedScene).instantiate()
	sentry.patrol_path = path
	sentry.speed = speed
	sentry.position = points[0]
	sentry.set_physics_process(false)
	level.add_child(sentry)
	(sentry.get_node("RigidBody2D") as RigidBody2D).freeze = true

	# Count the waypoints the sentry moves on from, driving physics by hand.
	var arrivals := 0
	var last_index: int = sentry.current_index
	var frames := int(SECONDS / delta)
	for i in frames:
		sentry._physics_process(delta)
		if sentry.current_index != last_index:
			arrivals += 1
			last_index = sentry.current_index

	var loop_length := 0.0
	for i in points.size():
		loop_length += points[i].distance_to(points[(i + 1) % points.size()])
	# Expected stops in the time given, minus one for slack.
	var expected := int(speed * SECONDS / loop_length * points.size()) - 1
	if arrivals < expected:
		_failures.append(
			(
				"route %s speed %.0f: %d arrivals, expected at least %d"
				% [points[1], speed, arrivals, expected]
			)
		)
	level.free()


func _check_scene_speeds() -> void:
	var sentry: Node2D = (load(SENTRY_SCENE) as PackedScene).instantiate()
	if not is_equal_approx(sentry.speed, WALK_SPEED):
		_failures.append("walk speed %.1f, expected %.1f" % [sentry.speed, WALK_SPEED])
	if not is_equal_approx(sentry.run_speed, RUN_SPEED):
		_failures.append("run speed %.1f, expected %.1f" % [sentry.run_speed, RUN_SPEED])
	sentry.free()


## A chasing sentry closes on the player at run_speed, not its walking pace.
func _check_chase_runs(delta: float) -> void:
	var level := Node2D.new()
	root.add_child(level)
	var player := Node2D.new()
	player.add_to_group("player")
	player.position = Vector2(400, 0)
	level.add_child(player)

	var sentry: Node2D = (load(SENTRY_SCENE) as PackedScene).instantiate()
	sentry.idle_task = sentry.IdleTasks.CHASE
	sentry.alertness_state = sentry.AlertnessState.ALERTED
	sentry.alertness_value = 1.0
	sentry.set_physics_process(false)
	level.add_child(sentry)
	(sentry.get_node("RigidBody2D") as RigidBody2D).freeze = true
	# Out of sight, the chase runs at the player's last known position.
	sentry._start_chase()
	sentry.player_last_known_position = player.global_position

	var frames := int(1.0 / delta)
	for i in frames:
		sentry._physics_process(delta)
	var moved: float = sentry.position.x
	var expected: float = sentry.run_speed * frames * delta
	if sentry.idle_task != sentry.IdleTasks.CHASE or absf(moved - expected) > 1.0:
		_failures.append("chase moved %.1f px in 1 s, expected %.1f" % [moved, expected])
	level.free()
