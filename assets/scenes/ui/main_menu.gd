extends MarginContainer

@onready var button: Button = get_node_or_null("SafeAreaMargin/VBoxContainer/HBoxContainer/Button")


func _on_button_button_up() -> void:
	get_tree().change_scene_to_file("res://assets/scenes/levels/main.tscn")
