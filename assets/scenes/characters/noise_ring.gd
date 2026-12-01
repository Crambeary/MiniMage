class_name NoiseRing
extends Node2D
## Draws the sentries' hearing radius around the player while the player moves
## fast enough to be heard, so the noise rule is readable on screen.

@export var color := Color(1.0, 1.0, 1.0, 0.35)
@export var line_width: float = 1.0

var radius: float = 80.0
var speed_threshold: float = 80.0
var is_noisy: bool = false

var _previous_position: Vector2


func _ready() -> void:
	show_behind_parent = true
	_previous_position = global_position
	var sentry := get_tree().get_first_node_in_group("sentry")
	if sentry and "hearing_radius" in sentry:
		radius = sentry.hearing_radius
		speed_threshold = sentry.noise_speed_threshold


func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	var speed := global_position.distance_to(_previous_position) / delta
	_previous_position = global_position
	var noisy := speed >= speed_threshold
	if noisy != is_noisy:
		is_noisy = noisy
		queue_redraw()


func _draw() -> void:
	if is_noisy and radius > 0.0:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, color, line_width)
