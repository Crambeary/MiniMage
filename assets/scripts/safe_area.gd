class_name SafeArea
extends RefCounted

## Reports how far notches, dynamic islands and home indicators intrude on the
## screen, expressed in viewport units (the units Controls are laid out in, so
## the result stays correct under canvas_items stretch).

const WEB_INSETS_JS: String = """(function () {
	var probe = document.createElement('div');
	probe.style.cssText = 'position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
	document.body.appendChild(probe);
	var s = getComputedStyle(probe);
	var out = [parseFloat(s.paddingLeft) / innerWidth, parseFloat(s.paddingTop) / innerHeight,
		parseFloat(s.paddingRight) / innerWidth, parseFloat(s.paddingBottom) / innerHeight];
	document.body.removeChild(probe);
	return JSON.stringify(out);
})()"""


## Returns Vector4(left, top, right, bottom) in viewport units.
static func get_insets(viewport_size: Vector2) -> Vector4:
	var fractions: Vector4 = _get_inset_fractions()
	return Vector4(
		fractions.x * viewport_size.x,
		fractions.y * viewport_size.y,
		fractions.z * viewport_size.x,
		fractions.w * viewport_size.y)


static func _get_inset_fractions() -> Vector4:
	if OS.has_feature("web"):
		return _web_fractions()
	if OS.has_feature("ios") or OS.has_feature("android"):
		return _native_fractions()
	return Vector4.ZERO


static func _web_fractions() -> Vector4:
	var raw: Variant = JavaScriptBridge.eval(WEB_INSETS_JS)
	if not raw is String:
		return Vector4.ZERO
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Array or (parsed as Array).size() != 4:
		return Vector4.ZERO
	var values: Array = parsed
	return Vector4(values[0], values[1], values[2], values[3]).clamp(Vector4.ZERO, Vector4.ONE * 0.5)


static func _native_fractions() -> Vector4:
	var screen: Vector2 = Vector2(DisplayServer.screen_get_size())
	if screen.x <= 0.0 or screen.y <= 0.0:
		return Vector4.ZERO
	var safe: Rect2 = Rect2(DisplayServer.get_display_safe_area())
	return Vector4(
		safe.position.x / screen.x,
		safe.position.y / screen.y,
		(screen.x - safe.end.x) / screen.x,
		(screen.y - safe.end.y) / screen.y).clamp(Vector4.ZERO, Vector4.ONE * 0.5)
