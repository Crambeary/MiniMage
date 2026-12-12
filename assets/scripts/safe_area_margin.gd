class_name SafeAreaMargin
extends MarginContainer

## Pads its children so they stay inside the device safe area.

@export var extra_margin: int = 0


func _ready() -> void:
	get_viewport().size_changed.connect(_apply_insets)
	_apply_insets()


func _apply_insets() -> void:
	var insets: Vector4 = SafeArea.get_insets(get_viewport().get_visible_rect().size)
	add_theme_constant_override("margin_left", roundi(insets.x) + extra_margin)
	add_theme_constant_override("margin_top", roundi(insets.y) + extra_margin)
	add_theme_constant_override("margin_right", roundi(insets.z) + extra_margin)
	add_theme_constant_override("margin_bottom", roundi(insets.w) + extra_margin)
