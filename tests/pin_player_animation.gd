extends SceneTree

const PLAYER_PATH := "res://assets/scenes/characters/player.tscn"
const ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]
var failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var player := (load(PLAYER_PATH) as PackedScene).instantiate()
	root.add_child(player)
	var sprite: AnimatedSprite2D = player.get_node("TopDownPlayerAnimation")
	await _check(sprite, Vector2.ZERO, &"idle_down")
	await _check(sprite, Vector2(0.5, 0.0), &"move_right")
	await _check(sprite, Vector2(0.2, -0.8), &"move_up")
	await _check(sprite, Vector2(-0.8, -0.2), &"move_left")
	await _check(sprite, Vector2(-0.2, 0.8), &"move_down")
	await _check(sprite, Vector2(0.8, 0.2), &"move_right")
	await _check(sprite, Vector2.ZERO, &"idle_right")
	await _check(sprite, Vector2.LEFT, &"move_left")
	await _check(sprite, Vector2.ZERO, &"idle_left")
	await _check(sprite, Vector2.UP, &"move_up")
	await _check(sprite, Vector2.ZERO, &"idle_up")
	await _check(sprite, Vector2.DOWN, &"move_down")
	await _check(sprite, Vector2.ZERO, &"idle_down")
	await _check(sprite, Vector2(1.0, -1.0), &"move_right")
	await _check(sprite, Vector2.ZERO, &"idle_right")
	player.free()
	for failure in failures:
		printerr("FAIL: ", failure)
	print("pin_player_animation: ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)


func _check(sprite: AnimatedSprite2D, direction: Vector2, expected: StringName) -> void:
	for action in ACTIONS:
		Input.action_release(action)
	if direction.x < 0.0:
		Input.action_press(&"move_left", -direction.x)
	elif direction.x > 0.0:
		Input.action_press(&"move_right", direction.x)
	if direction.y < 0.0:
		Input.action_press(&"move_up", -direction.y)
	elif direction.y > 0.0:
		Input.action_press(&"move_down", direction.y)
	# Input, player, and sprite process in tree order; allow the vector to propagate.
	for i in 3:
		await process_frame
	if sprite.animation != expected or not sprite.is_playing():
		failures.append("%s: expected playing %s, got %s" % [direction, expected, sprite.animation])
