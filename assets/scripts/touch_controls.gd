extends CanvasLayer

const SCHEME_SCENES: Dictionary = {
	"locked": "res://assets/scenes/ui/touch/locked_joystick/locked_joystick.tscn",
	"floating": "res://assets/scenes/ui/touch/floating_joystick/floating_joystick.tscn",
	"drag": "res://assets/scenes/ui/touch/drag_area/drag_area.tscn",
}
const SCHEME_LABELS: Dictionary = {"locked": "Locked", "floating": "Floating", "drag": "Drag"}
const DEFAULT_SCHEME: String = "floating"
const DISABLED_SCHEME: String = "off"
const WEB_SCHEME_QUERY: String = "new URLSearchParams(location.search).get('touch') || ''"
const ALWAYS_ON_TOP_LAYER: int = 101
const SWITCHER_MARGIN: int = 8
const SWITCHER_SPACING: int = 4
## ~44 CSS px on a small landscape iPhone, where one viewport unit is ~0.6 CSS px.
const SWITCHER_BUTTON_SIZE: Vector2 = Vector2(88, 72)
const ROTATE_HINT_TEXT: String = "Rotate your device to landscape"
const ROTATE_HINT_FONT_SIZE: int = 40
const ROTATE_HINT_BACKDROP: Color = Color(0, 0, 0, 0.85)
const SWITCHER_BUTTON_ALPHA: float = 0.7

var _current_scheme_name: String = ""
var _scheme: Node
var _scheme_buttons: Dictionary = {}
var _rotate_hint: Control


func _ready() -> void:
	layer = ALWAYS_ON_TOP_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var requested_scheme: String = _requested_scheme_name()
	if not _should_show_touch_controls(requested_scheme):
		return
	_build_switcher()
	_build_rotate_hint()
	set_mode(requested_scheme if requested_scheme in SCHEME_SCENES else DEFAULT_SCHEME)


func set_mode(scheme_name: String) -> void:
	if not SCHEME_SCENES.has(scheme_name) or scheme_name == _current_scheme_name:
		return
	if is_instance_valid(_scheme):
		_scheme.queue_free()
	_scheme = (load(SCHEME_SCENES[scheme_name]) as PackedScene).instantiate()
	add_child(_scheme)
	_current_scheme_name = scheme_name
	for button_scheme_name: String in _scheme_buttons:
		(_scheme_buttons[button_scheme_name] as Button).button_pressed = button_scheme_name == scheme_name


func _requested_scheme_name() -> String:
	if not OS.has_feature("web"):
		return DEFAULT_SCHEME
	var url_choice: Variant = JavaScriptBridge.eval(WEB_SCHEME_QUERY)
	if url_choice is String and not (url_choice as String).is_empty():
		return url_choice
	return DEFAULT_SCHEME


func _should_show_touch_controls(requested_scheme: String) -> bool:
	if requested_scheme == DISABLED_SCHEME:
		return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("web") or requested_scheme in SCHEME_SCENES


func _build_switcher() -> void:
	var safe_margin := SafeAreaMargin.new()
	safe_margin.extra_margin = SWITCHER_MARGIN
	safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe_margin)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_theme_constant_override("separation", SWITCHER_SPACING)
	safe_margin.add_child(row)
	for scheme_name: String in SCHEME_SCENES:
		var button := Button.new()
		button.text = SCHEME_LABELS[scheme_name]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = SWITCHER_BUTTON_SIZE
		button.modulate.a = SWITCHER_BUTTON_ALPHA
		button.pressed.connect(set_mode.bind(scheme_name))
		row.add_child(button)
		_scheme_buttons[scheme_name] = button


## Safari cannot lock orientation, so ask the player to rotate instead.
func _build_rotate_hint() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = ROTATE_HINT_BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	var label := Label.new()
	label.text = ROTATE_HINT_TEXT
	label.add_theme_font_size_override("font_size", ROTATE_HINT_FONT_SIZE)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	backdrop.add_child(label)
	add_child(backdrop)
	_rotate_hint = backdrop
	get_viewport().size_changed.connect(_update_rotate_hint)
	_update_rotate_hint()


func _update_rotate_hint() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	_rotate_hint.visible = size.y > size.x and DisplayServer.is_touchscreen_available()
