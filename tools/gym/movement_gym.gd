extends Node2D

const LEVEL: PackedScene = preload("res://assets/scenes/levels/main.tscn")
const FLOATING_STICK: PackedScene = preload("res://assets/scenes/ui/touch/floating_joystick/floating_joystick.tscn")
const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]

var player: CharacterBody2D
var mover: TopDownCharacterMover
var stick: FloatingJoystick
var sentries: Array[Node] = []
var sentry_speeds: Array[float] = []
var sentry_run_speeds: Array[float] = []
var defaults: Dictionary = {}
var input_deadzone_defaults: Dictionary = {}
var sliders: Dictionary = {}
var labels: Dictionary = {}


func _ready() -> void:
	TouchControls.set_suspended(true)
	var level := LEVEL.instantiate()
	add_child(level)
	player = level.get_node("Player")
	mover = player.get_node("TopDownCharacterMover")
	stick = FLOATING_STICK.instantiate()
	stick.activation_area = Rect2(0.0, 0.0, 0.55, 1.0)
	add_child(stick)
	for sentry in get_tree().get_nodes_in_group("sentry"):
		if level.is_ancestor_of(sentry):
			sentries.append(sentry)
			sentry_speeds.append(sentry.speed)
			sentry_run_speeds.append(sentry.run_speed)
	for action in ACTIONS:
		input_deadzone_defaults[action] = InputMap.action_get_deadzone(action)
	defaults = {
		"Stick radius": stick.radius,
		"Stick deadzone": stick.deadzone,
		"Input deadzone": input_deadzone_defaults[ACTIONS[0]],
		"Acceleration time": mover.time_to_reach_max_speed,
		"Stop time": mover.time_to_stop_from_max_speed,
		"Player speed": mover.max_move_speed,
		"NPC speed multiplier": 1.0,
	}
	_build_ui()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 110
	add_child(layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.anchor_left = 0.55
	layer.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var title := Label.new()
	title.text = "Movement gym\nDrag left to move. Scroll to tune."
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	_add_slider(box, "Stick radius", 1.0, maxf(300.0, defaults["Stick radius"] * 2.0), 1.0)
	_add_slider(box, "Stick deadzone", 0.0, 0.9, 0.01)
	_add_slider(box, "Input deadzone", 0.0, 0.9, 0.01)
	_add_slider(box, "Acceleration time", 0.01, maxf(1.0, defaults["Acceleration time"] * 2.0), 0.01)
	_add_slider(box, "Stop time", 0.01, maxf(1.0, defaults["Stop time"] * 2.0), 0.01)
	_add_slider(box, "Player speed", 1.0, maxf(300.0, defaults["Player speed"] * 2.0), 1.0)
	_add_slider(box, "NPC speed multiplier", 0.0, 3.0, 0.05)
	var reset := Button.new()
	reset.text = "Reset to level defaults"
	reset.pressed.connect(_reset)
	box.add_child(reset)


func _add_slider(box: VBoxContainer, key: String, low: float, high: float, step: float) -> void:
	var label := Label.new()
	box.add_child(label)
	labels[key] = label
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(120, 35)
	slider.value = defaults[key]
	slider.value_changed.connect(func(value: float) -> void: _set_value(key, value))
	box.add_child(slider)
	sliders[key] = slider
	_update_label(key, defaults[key])


func _set_value(key: String, value: float) -> void:
	match key:
		"Stick radius": stick.radius = value
		"Stick deadzone": stick.deadzone = value
		"Input deadzone":
			for action in ACTIONS:
				InputMap.action_set_deadzone(action, value)
		"Acceleration time": mover.time_to_reach_max_speed = value
		"Stop time": mover.time_to_stop_from_max_speed = value
		"Player speed": mover.max_move_speed = value
		"NPC speed multiplier":
			for i in sentries.size():
				if is_instance_valid(sentries[i]):
					sentries[i].speed = sentry_speeds[i] * value
					sentries[i].run_speed = sentry_run_speeds[i] * value
	_recalculate_mover()
	_update_label(key, value)


func _recalculate_mover() -> void:
	mover.recalculate_movement()

func _update_label(key: String, value: float) -> void:
	labels[key].text = "%s: %.2f" % [key, value]


func _reset() -> void:
	for key in sliders:
		sliders[key].value = defaults[key]
		_set_value(key, defaults[key])
	for action in ACTIONS:
		InputMap.action_set_deadzone(action, input_deadzone_defaults[action])


func _exit_tree() -> void:
	for action in input_deadzone_defaults:
		InputMap.action_set_deadzone(action, input_deadzone_defaults[action])
	TouchControls.set_suspended(false)
