extends SceneTree

# The floating stick starts from a press anywhere on screen, not only the left side.

const SCENE_PATH := "res://assets/scenes/ui/touch/floating_joystick/floating_joystick.tscn"

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var stick: FloatingJoystick = (load(SCENE_PATH) as PackedScene).instantiate()
	root.add_child(stick)
	var safe: Rect2 = ScreenLayout.get_safe_rect()
	for fraction: Vector2 in [Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.9, 0.9), Vector2(0.5, 0.5)]:
		var point: Vector2 = safe.position + safe.size * fraction
		var down := InputEventScreenTouch.new()
		down.pressed = true
		down.position = point
		stick._input(down)
		var drag := InputEventScreenDrag.new()
		drag.position = point + Vector2(stick.radius, 0.0)
		stick._input(drag)
		if not Input.is_action_pressed(&"move_right"):
			_failures.append("press at %s did not start the stick" % fraction)
		var up := InputEventScreenTouch.new()
		up.pressed = false
		stick._input(up)
	for failure in _failures:
		printerr("FAIL: ", failure)
	print("pin_floating_area: ", "FAIL" if not _failures.is_empty() else "PASS")
	quit(1 if not _failures.is_empty() else 0)
