@tool
extends EditorPlugin
## Viewport handles for SentryPath: drag to move, Ctrl+click to add,
## right-click to delete. Alt disables snapping.

const HANDLE_RADIUS := 8.0

var _path: SentryPath
var _drag_index := -1
var _drag_start := Vector2.ZERO
var _hover_index := -1
var _mouse := Vector2.ZERO


func _handles(object: Object) -> bool:
	return object is SentryPath


func _edit(object: Object) -> void:
	_path = object as SentryPath
	_drag_index = -1
	_hover_index = -1
	update_overlays()


func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if _path == null or not is_instance_valid(_path):
		return false
	if event is InputEventMouseMotion:
		_mouse = event.position
		if _drag_index >= 0:
			var wps := _path.get_waypoints()
			if _drag_index < wps.size():
				wps[_drag_index].position = _to_local(event.position, event.alt_pressed)
			update_overlays()
			return true
		var hover := _hit_waypoint(event.position)
		if hover != _hover_index or event.ctrl_pressed:
			_hover_index = hover
			update_overlays()
		return false
	if event is InputEventMouseButton:
		var wps := _path.get_waypoints()
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var hit := _hit_waypoint(event.position)
				if hit >= 0:
					_drag_index = hit
					_drag_start = wps[hit].position
					return true
				if event.ctrl_pressed:
					_add_waypoint(_to_local(event.position, event.alt_pressed), event.position)
					return true
			elif _drag_index >= 0:
				_commit_drag(wps)
				return true
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var hit := _hit_waypoint(event.position)
			if hit >= 0:
				_delete_waypoint(hit)
				return true
	return false


func _forward_canvas_draw_over_viewport(overlay: Control) -> void:
	if _path == null or not is_instance_valid(_path):
		return
	var xf := _path.get_global_transform_with_canvas()
	var wps := _path.get_waypoints()
	for i in wps.size():
		var p := xf * wps[i].position
		var active := i == _drag_index or i == _hover_index
		overlay.draw_circle(p, HANDLE_RADIUS if active else HANDLE_RADIUS - 2.0, Color(1, 1, 1, 0.9 if active else 0.35))
		overlay.draw_arc(p, HANDLE_RADIUS, 0.0, TAU, 20, Color.BLACK, 1.0)
	if Input.is_key_pressed(KEY_CTRL) and _drag_index < 0:
		var ghost := xf * _to_local(_mouse, Input.is_key_pressed(KEY_ALT))
		overlay.draw_circle(ghost, 5.0, Color(0.4, 1.0, 0.4, 0.7))


func _to_local(viewport_pos: Vector2, free: bool) -> Vector2:
	var xf := _path.get_global_transform_with_canvas()
	var global_point := (xf.affine_inverse() * viewport_pos)
	global_point = _path.to_global(global_point)
	if not free:
		global_point = _path.snap_global(global_point)
	return _path.to_local(global_point)


func _hit_waypoint(viewport_pos: Vector2) -> int:
	var xf := _path.get_global_transform_with_canvas()
	var wps := _path.get_waypoints()
	for i in range(wps.size() - 1, -1, -1):
		if viewport_pos.distance_to(xf * wps[i].position) <= HANDLE_RADIUS:
			return i
	return -1


func _commit_drag(wps: Array[Node2D]) -> void:
	var index := _drag_index
	_drag_index = -1
	if index >= wps.size():
		return
	var wp := wps[index]
	var new_pos := wp.position
	if new_pos == _drag_start:
		return
	var ur := get_undo_redo()
	ur.create_action("Move sentry waypoint", UndoRedo.MERGE_DISABLE, _path)
	ur.add_do_property(wp, "position", new_pos)
	ur.add_undo_property(wp, "position", _drag_start)
	ur.commit_action()


func _insert_index_for(local_point: Vector2, viewport_pos: Vector2) -> int:
	# Index the new waypoint should take. Clicking on a leg inserts into it.
	var xf := _path.get_global_transform_with_canvas()
	var wps := _path.get_waypoints()
	var count := wps.size()
	if count < 2:
		return count
	var legs := count if _path.mode == SentryPath.Mode.LOOP else count - 1
	for i in legs:
		var a := xf * wps[i].position
		var b := xf * wps[(i + 1) % count].position
		var closest := Geometry2D.get_closest_point_to_segment(viewport_pos, a, b)
		if closest.distance_to(viewport_pos) <= HANDLE_RADIUS:
			return i + 1
	return count


func _add_waypoint(local_point: Vector2, viewport_pos: Vector2) -> void:
	var root := EditorInterface.get_edited_scene_root()
	var wp := Waypoint2D.new()
	wp.name = "Point"
	wp.position = local_point
	var index := _insert_index_for(local_point, viewport_pos)
	var ur := get_undo_redo()
	ur.create_action("Add sentry waypoint", UndoRedo.MERGE_DISABLE, _path)
	ur.add_do_method(_path, "add_child", wp, true)
	ur.add_do_method(wp, "set_owner", root)
	ur.add_do_method(_path, "move_child", wp, index)
	ur.add_do_reference(wp)
	ur.add_undo_method(_path, "remove_child", wp)
	ur.commit_action()
	update_overlays()


func _delete_waypoint(index: int) -> void:
	var wp := _path.get_waypoints()[index]
	var root := EditorInterface.get_edited_scene_root()
	var ur := get_undo_redo()
	ur.create_action("Delete sentry waypoint", UndoRedo.MERGE_DISABLE, _path)
	ur.add_do_method(_path, "remove_child", wp)
	ur.add_undo_method(_path, "add_child", wp, true)
	ur.add_undo_method(wp, "set_owner", root)
	ur.add_undo_method(_path, "move_child", wp, wp.get_index())
	ur.add_undo_reference(wp)
	ur.commit_action()
	_hover_index = -1
	update_overlays()
