extends SceneTree

# Real touches arrive in window pixels and pass through the stretch transform. Resize the
# window to phone shapes, send events with push_input(event, false), and check the stick
# starts from every spot of the safe area, not only where viewport and window pixels agree.
# Autoloads resolve through root.get_node: --script compiles before they are globals.

const SCENE_PATH := "res://assets/scenes/ui/touch/floating_joystick/floating_joystick.tscn"
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(390, 844), Vector2i(844, 390)]
const SPOTS: Array[Vector2] = [
	Vector2(0.05, 0.05), Vector2(0.95, 0.05), Vector2(0.95, 0.95), Vector2(0.05, 0.95), Vector2(0.5, 0.5)
]

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var layout: Node = root.get_node("ScreenLayout")
	for window_size in WINDOW_SIZES:
		root.size = window_size
		await process_frame
		await process_frame
		var safe: Rect2 = layout.get_safe_rect()
		var to_window: Transform2D = root.get_final_transform()
		if root.size != window_size:
			_failures.append("window stayed %s, wanted %s" % [root.size, window_size])
			continue
		for spot in SPOTS:
			var viewport_point: Vector2 = safe.position + safe.size * spot
			await _check_spot(window_size, to_window * viewport_point, viewport_point, spot)
	for failure in _failures:
		printerr("FAIL: ", failure)
	print("pin_floating_window_pixels: ", "FAIL" if not _failures.is_empty() else "PASS")
	quit(1 if not _failures.is_empty() else 0)


func _check_spot(window_size: Vector2i, window_point: Vector2, viewport_point: Vector2, spot: Vector2) -> void:
	var stick = (load(SCENE_PATH) as PackedScene).instantiate()
	root.add_child(stick)
	root.push_input(_touch(window_point, true), false)
	if not (stick.get("_base_center") as Vector2).is_equal_approx(viewport_point):
		_failures.append("%s: press at %s reached the wrong viewport position" % [window_size, spot])
	var drag := InputEventScreenDrag.new()
	drag.position = window_point + Vector2(stick.radius, 0.0) * root.get_final_transform().get_scale()
	root.push_input(drag, false)
	if not Input.is_action_pressed(&"move_right"):
		_failures.append("%s: press at %s did not start the stick" % [window_size, spot])
	root.push_input(_touch(window_point, false), false)
	stick.free()
	await process_frame


func _touch(at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	return event
