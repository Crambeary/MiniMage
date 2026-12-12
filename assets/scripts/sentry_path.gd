@tool
class_name SentryPath
extends Node2D
## A sentry's patrol route. Children are Waypoint2D markers, in order.
## Sentry finds this node through the group named in its `path_group_name`.

enum Mode { LOOP, PING_PONG }

@export var mode: Mode = Mode.LOOP:
	set(value):
		mode = value
		queue_redraw()

@export_group("Editor")
@export var tile_size: Vector2 = Vector2(16, 16)
## Where a snapped point sits inside its tile. (8, 8) is the tile centre.
@export var snap_offset: Vector2 = Vector2(8, 8)
@export var route_color: Color = Color(1.0, 0.8, 0.2):
	set(value):
		route_color = value
		queue_redraw()
@export_tool_button("Snap all waypoints") var _snap_all_button: Callable = snap_all_waypoints

var _last_signature: int = 0


func _ready() -> void:
	set_process(Engine.is_editor_hint())


func _process(_delta: float) -> void:
	# Waypoints are moved by the stock editor too, so redraw when any change.
	var sig := get_child_count()
	for child in get_children():
		if child is Node2D:
			sig = hash([sig, child.position, child.get("wait_time")])
	if sig != _last_signature:
		_last_signature = sig
		queue_redraw()
		update_configuration_warnings()


func get_waypoints() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for child in get_children():
		if child is Node2D:
			result.append(child)
	return result


## Next patrol step. Returns Vector2i(next_index, next_direction).
## `direction` is +1 or -1; LOOP always keeps +1.
func step(index: int, direction: int, count: int = -1) -> Vector2i:
	if count < 0:
		count = get_waypoints().size()
	if count <= 1:
		return Vector2i(0, 1)
	if mode == Mode.PING_PONG:
		var next := index + direction
		if next < 0 or next >= count:
			direction = -direction
			next = index + direction
		return Vector2i(next, direction)
	return Vector2i((index + 1) % count, 1)


## Nearest tile-grid point to a position given in global space.
func snap_global(point: Vector2) -> Vector2:
	var cell := ((point - snap_offset) / tile_size).round()
	return cell * tile_size + snap_offset


func snap_all_waypoints() -> void:
	for wp in get_waypoints():
		wp.global_position = snap_global(wp.global_position)
	queue_redraw()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var named := false
	for group in get_groups():
		if not String(group).begins_with("_"):
			named = true
	if not named:
		warnings.append("Add this node to a group (e.g. Sentry1) and set it as the sentry's path_group_name.")
	if get_waypoints().size() < 2:
		warnings.append("A patrol needs at least 2 waypoints. Ctrl+click in the viewport to add them.")
	return warnings


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var points := get_waypoints()
	var count := points.size()
	if count == 0:
		return
	var font := ThemeDB.fallback_font
	for i in count:
		var a: Vector2 = points[i].position
		var is_closing := i == count - 1
		if count > 1 and (not is_closing or mode == Mode.LOOP):
			var b: Vector2 = points[(i + 1) % count].position
			var width := 1.0 if is_closing else 2.0
			var color := route_color if not is_closing else Color(route_color, 0.5)
			draw_line(a, b, color, width)
			if a != b:
				var mid := a.lerp(b, 0.5)
				var d := (b - a).normalized()
				var n := Vector2(-d.y, d.x)
				draw_colored_polygon(PackedVector2Array([mid + d * 4, mid - d * 3 + n * 3, mid - d * 3 - n * 3]), color)
		draw_circle(a, 3.0, route_color if i > 0 else Color.LIME_GREEN)
		var label := str(i + 1)
		var wait: float = points[i].get("wait_time") if points[i].get("wait_time") != null else 0.0
		if wait > 0.0:
			label += " (%.1fs)" % wait
		draw_string(font, a + Vector2(5, -5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
