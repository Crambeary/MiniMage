extends SceneTree
## Run: godot --headless --path . -s tests/sentry_path_step.gd

var _failures := 0


func _init() -> void:
	var path := SentryPath.new()
	for i in 4:
		path.add_child(Waypoint2D.new())
	_expect(path.step(0, 1), Vector2i(1, 1), "loop advances")
	_expect(path.step(3, 1), Vector2i(0, 1), "loop wraps")
	path.mode = SentryPath.Mode.PING_PONG
	_expect(path.step(2, 1), Vector2i(3, 1), "ping-pong advances")
	_expect(path.step(3, 1), Vector2i(2, -1), "ping-pong reverses at end")
	_expect(path.step(0, -1), Vector2i(1, 1), "ping-pong reverses at start")
	_expect(path.snap_global(Vector2(-296, 5)), Vector2(-296, 8), "snap to tile centre")
	_expect(path.snap_global(Vector2(-340, -60)), Vector2(-344, -56), "snap rounds to nearest centre")
	print("sentry_path_step: ", "FAIL" if _failures else "PASS")
	quit(1 if _failures else 0)


func _expect(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		_failures += 1
		print("FAIL ", label, ": got ", actual, " expected ", expected)
