extends SceneTree

# The floating stick starts from a press anywhere on screen, not only the left side.
# Events are viewport-local: the headless window is smaller than the stretched viewport.
# Autoloads resolve through root.get_node: --script compiles before they are globals.

const SCENE_PATH := "res://assets/scenes/ui/touch/floating_joystick/floating_joystick.tscn"
const SPOTS: Array[Vector2] = [Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.9, 0.9), Vector2(0.5, 0.5)]

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var safe: Rect2 = root.get_node("ScreenLayout").get_safe_rect()
	for spot in SPOTS:
		var stick = (load(SCENE_PATH) as PackedScene).instantiate()
		root.add_child(stick)
		var point: Vector2 = safe.position + safe.size * spot
		root.push_input(_touch(point, true), true)
		var drag := InputEventScreenDrag.new()
		drag.position = point + Vector2(stick.radius, 0.0)
		root.push_input(drag, true)
		if not Input.is_action_pressed(&"move_right"):
			_failures.append("press at %s did not start the stick" % spot)
		root.push_input(_touch(point, false), true)
		stick.free()
		await process_frame
	for failure in _failures:
		printerr("FAIL: ", failure)
	print("pin_floating_area: ", "FAIL" if not _failures.is_empty() else "PASS")
	quit(1 if not _failures.is_empty() else 0)


func _touch(at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	return event
