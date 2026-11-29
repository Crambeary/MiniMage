extends AnimatedSprite2D

var move_vec: Vector2
var last_move_vec: Vector2 = Vector2.DOWN


func _process(_delta: float) -> void:
	if move_vec != Vector2.ZERO:
		# Use the dominant axis; exact diagonals face horizontally.
		if absf(move_vec.x) >= absf(move_vec.y):
			last_move_vec = Vector2.RIGHT if move_vec.x > 0.0 else Vector2.LEFT
		else:
			last_move_vec = Vector2.DOWN if move_vec.y > 0.0 else Vector2.UP

	var direction: String
	match last_move_vec:
		Vector2.LEFT:
			direction = "left"
		Vector2.RIGHT:
			direction = "right"
		Vector2.UP:
			direction = "up"
		_:
			direction = "down"
	play(("idle_" if move_vec == Vector2.ZERO else "move_") + direction)
