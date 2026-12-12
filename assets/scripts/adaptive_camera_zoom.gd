class_name AdaptiveCameraZoom
extends Camera2D

## Keeps the visible world area roughly constant as the viewport changes shape,
## so a narrow phone viewport zooms in instead of showing tiny tiles.

@export var reference_viewport: Vector2 = Vector2(1152.0, 648.0)
@export var reference_zoom: float = 3.0
@export var min_zoom: float = 2.0
@export var max_zoom: float = 8.0
## Extra zoom on touch devices: phone screens are small, so art needs to be bigger.
@export var touch_zoom_boost: float = 1.2


func _ready() -> void:
	get_viewport().size_changed.connect(_update_zoom)
	_update_zoom()


func _update_zoom() -> void:
	var size: Vector2 = get_viewport_rect().size
	var area_ratio: float = (size.x * size.y) / (reference_viewport.x * reference_viewport.y)
	var fitted: float = reference_zoom * sqrt(area_ratio)
	if DisplayServer.is_touchscreen_available():
		fitted *= touch_zoom_boost
	var value: float = clampf(fitted, min_zoom, max_zoom)
	zoom = Vector2(value, value)
