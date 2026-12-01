extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := (load("res://tools/gym/movement_gym.tscn") as PackedScene).instantiate()
	root.add_child(gym)
	var baseline_player: float = gym.mover.max_move_speed
	var baseline_npc: float = gym.sentries[0].speed
	var baseline_npc_run: float = gym.sentries[0].run_speed
	var baseline_radius: float = gym.stick.radius
	assert(is_equal_approx(gym.sliders["Player speed"].value, baseline_player))
	assert(is_equal_approx(gym.sliders["Stick radius"].value, baseline_radius))
	gym._set_value("NPC speed multiplier", 2.0)
	gym._set_value("Player speed", baseline_player * 0.5)
	gym._set_value("Stick radius", baseline_radius * 0.5)
	assert(is_equal_approx(gym.sentries[0].speed, baseline_npc * 2.0))
	assert(is_equal_approx(gym.sentries[0].run_speed, baseline_npc_run * 2.0))
	gym._reset()
	assert(is_equal_approx(gym.sentries[0].speed, baseline_npc))
	assert(is_equal_approx(gym.sentries[0].run_speed, baseline_npc_run))
	assert(is_equal_approx(gym.mover.max_move_speed, baseline_player))
	assert(is_equal_approx(gym.stick.radius, baseline_radius))
	gym.free()
	print("pin_movement_gym: PASS")
	quit()
