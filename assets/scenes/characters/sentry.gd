extends Node2D

signal player_detected(detector, detection_level)
signal player_detection_lost(detector)
signal player_caught(catcher)
signal player_surprised(surpriser)

enum IdleTasks { PATROL, WAIT, INVESTIGATE_LKP, CHASE, SEARCH }
enum AlertnessState { IDLE, SUSPICIOUS, ALERTED }

const STATUS_BAR_SCENE: PackedScene = preload("res://assets/scenes/ui/status_bar.tscn")
const STATUS_BAR_Y_OFFSET_FROM_SPRITE_TOP: float = -10.0
const PADDING_BELOW_EMOTE: float = 2.0
const IDLE_COLOR := Color.WHITE
const SUSPICIOUS_COLOR := Color.YELLOW
const ALERTED_COLOR := Color.RED
const SURPRISED_COLOR := Color.ORANGE
const CATCH_DISTANCE: float = 8.0
# Centre of the sentry's body capsule, measured from its feet.
const BODY_CENTER_OFFSET := Vector2(0.0, -8.0)

## The route this sentry patrols. Edit it in the 2D viewport.
@export var patrol_path: PatrolPath2D
@export var idle_task = IdleTasks.PATROL
@export var alertness_state = AlertnessState.IDLE
@export_range(0.0, 1.0, 0.01) var alertness_value: float = 0.0:
	set(value):
		var new_value = clampf(value, 0.0, 1.0)
		if alertness_value == new_value:
			return
		alertness_value = new_value
		if is_instance_valid(status_bar_instance):
			status_bar_instance.update_status(alertness_value, 1.0)
@export_range(0.0, 1.0, 0.05) var suspicion_threshold: float = 0.3
@export_range(0.0, 1.0, 0.05) var alertness_threshold: float = 0.7
@export var initial_alertness_increase_rate: float = 0.2
@export var alertness_increase_rate: float = 0.5
@export_range(1.0, 5.0, 0.1) var center_speed_multiplier: float = 2.0
@export_range(0.0, 1.0, 0.05) var turn_delay: float = 0.7
@export_range(1.0, 5.0, 0.1) var facing_speed_multiplier: float = 2.5
@export_range(0.1, 10.0, 0.1) var turn_speed: float = 3.0
@export var idle_cooldown_delay: float = 2.0
@export var idle_cooldown_rate: float = 0.1
@export var suspicious_cooldown_delay: float = 5.0
@export var suspicious_cooldown_rate: float = 0.05
@export var obstacle_collision_mask: int = 1
## Walking pace on patrol and while investigating, in px/s.
@export var speed: float = 50.0
## Running pace while chasing the player, in px/s.
@export var run_speed: float = 75.0

@export_group("Detection Distance")
## Detection speed multiplier when the player is right next to the sentry.
@export_range(0.0, 5.0, 0.05) var near_detection_multiplier: float = 2.0
## Detection speed multiplier at the edge of sight (VisionManager.cant_see_past_dist).
@export_range(0.0, 5.0, 0.05) var far_detection_multiplier: float = 0.5
## Optional override: x is distance / sight range (0..1), y is the multiplier.
@export var detection_distance_curve: Curve

@export_group("Navigation")
## Walk around walls and objects using the level's LevelNavigation (#37).
## Without one (tests, bare scenes) sentries walk straight as before.
@export var use_navigation: bool = true
## Seconds between path re-plans while the target stays put.
@export_range(0.05, 2.0, 0.05) var nav_replan_interval: float = 0.25
## Re-plan at once when the target moves this far, in px.
@export_range(1.0, 64.0, 1.0) var nav_replan_distance: float = 8.0
## A target this close to the walkable area is walked to exactly; one further
## inside an object is given up at the nearest reachable point.
@export_range(0.0, 32.0, 1.0) var nav_target_slack: float = 8.0

@export_group("Off Screen")
## Sight range in px for a sentry the player can't see on screen. Keep it below
## half the screen height (about 108 px) so an off-screen sentry only spots a
## player right next to it; raise it to make off-screen sentries sharper.
@export_range(0.0, 500.0, 4.0) var off_screen_sight_range: float = 96.0
## A sentry counts as on screen once its centre is this far inside the view edge.
@export_range(0.0, 64.0, 1.0) var on_screen_margin: float = 8.0

@export_group("Player Movement")
## The player's top speed in px/s; movement visibility scales against it.
@export var player_reference_speed: float = 100.0
## Sight meter multiplier when the player stands still.
@export_range(0.0, 3.0, 0.05) var still_visibility_multiplier: float = 0.5
## Sight meter multiplier when the player moves at player_reference_speed.
@export_range(0.0, 3.0, 0.05) var full_speed_visibility_multiplier: float = 1.25

@export_group("Chase And Search")
## Seconds a chasing sentry keeps tracking the player after losing sight.
@export_range(0.0, 5.0, 0.05) var chase_memory: float = 0.75
## Seconds spent searching at the last known position before giving up.
@export_range(0.0, 30.0, 0.5) var search_duration: float = 5.0
## How far the view sweeps to each side while searching, in degrees.
@export_range(0.0, 180.0, 5.0) var search_sweep_degrees: float = 60.0
## Sweeps per second while searching (one sweep = left and back).
@export_range(0.0, 3.0, 0.05) var search_sweeps_per_second: float = 0.5
## Sight meter multiplier for the rest of the level once a sentry has searched.
@export_range(1.0, 5.0, 0.05) var agitated_detection_multiplier: float = 1.5

@export_group("Surprise")
## Player within this distance of the sentry's body counts as touching it.
@export_range(0.0, 64.0, 0.5) var touch_distance: float = 12.0
## Seconds the sentry stays surprised after a touch before it alerts.
@export_range(0.0, 5.0, 0.05) var surprise_duration: float = 1.0
## Player still within this distance when the surprise ends gets the sentry alerted.
@export_range(0.0, 128.0, 0.5) var surprise_reach_distance: float = 24.0

var player: Node2D
var status_bar_instance: StatusBar
var waypoints: Array[Waypoint2D] = []
var current_index: int = 0
var dir: Vector2
var cooldown_timer: float = 0.0
var is_in_cooldown: bool = false
var was_player_seen: bool = false
var player_last_known_position: Vector2 = Vector2.ZERO
var _player_was_visible_last_frame: bool = false
var _last_movement_dir: Vector2 = Vector2.DOWN
var _has_caught_player: bool = false
var _detection_time: float = 0.0
var _has_started_turning: bool = false
var _surprise_time_left: float = 0.0
var _patrol_step: int = 1
## True once this sentry has lost the player after a chase; it stays sharper.
var is_agitated: bool = false
var _chase_memory_left: float = 0.0
var _search_time_left: float = 0.0
var _search_base_rotation: float = 0.0
var _player_previous_position: Vector2 = Vector2.ZERO
var _player_speed: float = 0.0
var _nav_path := PackedVector2Array()
var _nav_path_target := Vector2.INF
var _nav_replan_left: float = 0.0
## True while the level's navigation hasn't synced; a ZERO step then isn't arrival.
var _nav_waiting: bool = false

@onready var vision_manager: VisionManager = $VisionManager
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var question_mark: Node2D = $Emotes/QuestionMark
@onready var exclamation: Node2D = $Emotes/Exclamation
@onready var emote_node: Node2D = $Emotes


func get_current_waypoint():
	return waypoints[current_index] as Marker2D


func handle_waypoint_action(wp):
	match wp.action:
		"wait":
			idle_task = IdleTasks.WAIT
			await get_tree().create_timer(wp.wait_time, false).timeout
			if idle_task == IdleTasks.WAIT:
				idle_task = IdleTasks.PATROL
		_:
			pass


func set_vision_direction(direction: Vector2) -> void:
	direction = direction * -1
	vision_manager.rotation = direction.angle()


func update_alertness():
	if (
		alertness_value < suspicion_threshold
		and alertness_state != AlertnessState.IDLE
		and idle_task != IdleTasks.INVESTIGATE_LKP
	):
		update_alert_state(AlertnessState.IDLE)
		idle_task = IdleTasks.PATROL
		question_mark.visible = false
		exclamation.visible = false
	elif (
		alertness_value >= suspicion_threshold
		and alertness_value < alertness_threshold
		and alertness_state != AlertnessState.SUSPICIOUS
	):
		update_alert_state(AlertnessState.SUSPICIOUS)

		if is_instance_valid(player):
			var space_state = get_world_2d().direct_space_state
			if space_state:
				var query_params = PhysicsRayQueryParameters2D.create(
					global_position, player.global_position, obstacle_collision_mask
				)
				query_params.collide_with_areas = true
				query_params.collide_with_bodies = true

				var result = space_state.intersect_ray(query_params)

				if not result:
					player_last_known_position = player.global_position

			else:
				player_last_known_position = player.global_position
		else:
			player_last_known_position = global_position

		idle_task = IdleTasks.WAIT
		question_mark.visible = true
		exclamation.visible = false
		call_deferred("_start_investigation_after_surprise")
	elif alertness_value >= alertness_threshold and alertness_state != AlertnessState.ALERTED:
		update_alert_state(AlertnessState.ALERTED)
		question_mark.visible = false
		exclamation.visible = true


func _update_status_bar_color() -> void:
	if not is_instance_valid(status_bar_instance):
		return

	match alertness_state:
		AlertnessState.IDLE:
			status_bar_instance.set_fill_color(IDLE_COLOR)
		AlertnessState.SUSPICIOUS:
			status_bar_instance.set_fill_color(SUSPICIOUS_COLOR)
		AlertnessState.ALERTED:
			status_bar_instance.set_fill_color(ALERTED_COLOR)
		_:
			status_bar_instance.set_fill_color(Color.WHITE)


func _start_investigation_after_surprise() -> void:
	if alertness_state != AlertnessState.SUSPICIOUS:
		return
	await get_tree().create_timer(1.0).timeout

	if alertness_state == AlertnessState.SUSPICIOUS:
		idle_task = IdleTasks.INVESTIGATE_LKP
	else:
		return


func update_alert_state(new_state: AlertnessState) -> void:
	if alertness_state == new_state:
		return

	alertness_state = new_state

	print("Sentry alertness_state changed to: ", AlertnessState.find_key(alertness_state))

	_update_status_bar_color()

	match alertness_state:
		AlertnessState.IDLE:
			question_mark.visible = false
			exclamation.visible = false
		AlertnessState.SUSPICIOUS:
			question_mark.visible = true
			exclamation.visible = false
		AlertnessState.ALERTED:
			question_mark.visible = false
			exclamation.visible = true
			_start_chase()


func _ready() -> void:
	if patrol_path:
		waypoints = patrol_path.get_waypoints()
	else:
		push_warning("Sentry %s has no patrol_path; it will stand still." % name)

	print("Sentry _ready: Attempting to initialize status bar.")
	if STATUS_BAR_SCENE == null:
		push_error("Sentry _ready: STATUS_BAR_SCENE is null! Preload failed.")
		return
	print("Sentry _ready: STATUS_BAR_SCENE loaded successfully.")

	player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player):
		_player_previous_position = player.global_position
	# The sight ray starts on the sentry's own body; never let that body block it.
	vision_manager.ray_cast_2d.add_exception($RigidBody2D)

	if STATUS_BAR_SCENE:
		status_bar_instance = STATUS_BAR_SCENE.instantiate() as StatusBar
		if status_bar_instance == null:
			push_error(
				"Sentry _ready: Failed to instantiate STATUS_BAR_SCENE! status_bar_instance is null."
			)

		else:
			print("Sentry _ready: status_bar_instance created successfully: ", status_bar_instance)

		add_child(status_bar_instance)

		status_bar_instance.update_status(alertness_value, 1.0)

		_update_status_bar_color()
	else:
		push_error("Sentry _ready: STATUS_BAR_SCENE was unexpectedly null after initial check.")

	player_last_known_position = global_position


func _play_idle_animation() -> void:
	if abs(_last_movement_dir.x) > abs(_last_movement_dir.y):
		animated_sprite_2d.play("idle_side")
		animated_sprite_2d.flip_h = _last_movement_dir.x < 0
	else:
		if _last_movement_dir.y > 0:
			animated_sprite_2d.play("idle_down")
		else:
			animated_sprite_2d.play("idle_up")


func is_surprised() -> bool:
	return _surprise_time_left > 0.0


func _distance_to_player_body() -> float:
	return (global_position + BODY_CENTER_OFFSET).distance_to(player.global_position)


## Returns true while the surprise window holds the sentry frozen in place.
func _update_surprise(delta: float) -> bool:
	if not is_instance_valid(player):
		_surprise_time_left = 0.0
		return false
	# An alerted sentry catches on contact instead; surprise must never delay that.
	if alertness_state == AlertnessState.ALERTED or alertness_value >= alertness_threshold:
		_surprise_time_left = 0.0
		return false
	if not is_surprised():
		if _distance_to_player_body() <= touch_distance:
			_start_surprise()
			return true
		return false
	_surprise_time_left -= delta
	if is_surprised():
		_play_idle_animation()
		return true
	_end_surprise(_distance_to_player_body() <= surprise_reach_distance)
	return false


func _start_surprise() -> void:
	_surprise_time_left = maxf(surprise_duration, get_physics_process_delta_time())
	player_last_known_position = player.global_position
	question_mark.visible = false
	exclamation.visible = true
	if is_instance_valid(status_bar_instance):
		status_bar_instance.set_fill_color(SURPRISED_COLOR)
	_play_idle_animation()
	player_surprised.emit(self)


func _end_surprise(player_in_reach: bool) -> void:
	_surprise_time_left = 0.0
	was_player_seen = true
	is_in_cooldown = false
	cooldown_timer = 0.0
	if player_in_reach:
		player_last_known_position = player.global_position
		alertness_value = 1.0
	else:
		alertness_value = maxf(alertness_value, suspicion_threshold)
	_update_status_bar_color()
	question_mark.visible = alertness_state == AlertnessState.SUSPICIOUS
	exclamation.visible = alertness_state == AlertnessState.ALERTED
	update_alertness()


func _physics_process(delta: float) -> void:
	_track_player_speed(delta)
	if _update_surprise(delta):
		return

	if idle_task == IdleTasks.WAIT:
		_play_idle_animation()

	elif idle_task == IdleTasks.PATROL:
		if patrol_path == null or waypoints.is_empty():
			return
		var target = get_current_waypoint().global_position
		dir = (target - global_position).normalized()

		var step_dir := Vector2.ZERO
		_nav_waiting = false
		if global_position.distance_to(target) > 0.5:
			# Never steps past the waypoint (a step longer than the arrival radius
			# would overshoot it every frame and jitter in place). ZERO means the
			# waypoint, or the nearest point it can reach, has been reached.
			step_dir = _nav_step(target, speed, delta)
		if step_dir != Vector2.ZERO:
			dir = step_dir
			if not _has_started_turning:
				set_vision_direction(dir)
			_last_movement_dir = dir

			if dir.x <= -0.5:
				animated_sprite_2d.flip_h = true
				animated_sprite_2d.play("walk_side")
			elif dir.x >= 0.5:
				animated_sprite_2d.flip_h = false
				animated_sprite_2d.play("walk_side")
			if dir.y >= 0.5:
				animated_sprite_2d.play("walk_down")
			elif dir.y <= -0.5:
				animated_sprite_2d.play("walk_up")
		elif not _nav_waiting:
			handle_waypoint_action(get_current_waypoint())
			var next := patrol_path.next(current_index, _patrol_step)
			current_index = next.x
			_patrol_step = next.y

	elif idle_task == IdleTasks.INVESTIGATE_LKP:
		var target_position = player_last_known_position

		var step_dir := _nav_step(target_position, speed, delta, 10.0)

		if step_dir != Vector2.ZERO:
			dir = step_dir
			if not _has_started_turning:
				set_vision_direction(dir)
			_last_movement_dir = dir

			if dir.x <= -0.5:
				animated_sprite_2d.flip_h = true
				animated_sprite_2d.play("walk_side")
			elif dir.x >= 0.5:
				animated_sprite_2d.flip_h = false
				animated_sprite_2d.play("walk_side")
			if dir.y >= 0.5:
				animated_sprite_2d.play("walk_down")
			elif dir.y <= -0.5:
				animated_sprite_2d.play("walk_up")
		elif not _nav_waiting:
			idle_task = IdleTasks.WAIT

	elif idle_task == IdleTasks.CHASE:
		_chase_player(delta)

	elif idle_task == IdleTasks.SEARCH:
		_search(delta)

	var player_is_currently_visible := false
	if is_instance_valid(vision_manager) and is_instance_valid(player):
		player_is_currently_visible = (
			vision_manager.can_see_point(player.global_position)
			and _is_within_sight_range(player.global_position)
		)
		_on_vision_manager_player_visibility_updated(player_is_currently_visible, delta)
		if player_is_currently_visible and idle_task == IdleTasks.SEARCH:
			_start_chase()

	_handle_alertness_cooldown(delta)
	update_alertness()


func _start_chase() -> void:
	idle_task = IdleTasks.CHASE
	_chase_memory_left = chase_memory
	_search_time_left = 0.0
	if is_instance_valid(player) and _player_was_visible_last_frame:
		player_last_known_position = player.global_position


## Runs at the player while it can see them (plus chase_memory seconds), then
## runs to where it last knew they were and searches there.
func _chase_player(delta: float) -> void:
	if _has_caught_player or not is_instance_valid(player):
		return
	var to_player: Vector2 = player.global_position - global_position
	if to_player.length() <= CATCH_DISTANCE:
		_has_caught_player = true
		idle_task = IdleTasks.WAIT
		player_caught.emit(self)
		return
	if _player_was_visible_last_frame:
		_chase_memory_left = chase_memory
	else:
		_chase_memory_left = maxf(_chase_memory_left - delta, 0.0)
	var target: Vector2
	var stop_short: float
	if _chase_memory_left > 0.0:
		player_last_known_position = player.global_position
		target = player.global_position
		stop_short = CATCH_DISTANCE
	else:
		target = player_last_known_position
		stop_short = 0.0
	var step_dir := _nav_step(target, run_speed, delta, stop_short)
	if step_dir == Vector2.ZERO:
		if _chase_memory_left <= 0.0 and not _nav_waiting:
			_start_search()
		return
	dir = step_dir
	set_vision_direction(dir)
	_last_movement_dir = dir
	if absf(dir.x) > absf(dir.y):
		animated_sprite_2d.flip_h = dir.x < 0.0
		animated_sprite_2d.play("walk_side")
	elif dir.y > 0.0:
		animated_sprite_2d.play("walk_down")
	else:
		animated_sprite_2d.play("walk_up")


## Moves up to move_speed * delta along a path to target, stopping stop_short
## px before its end. Returns the direction of this step, or ZERO once arrived
## (or while the level's navigation is still syncing).
func _nav_step(target: Vector2, move_speed: float, delta: float, stop_short := 0.0) -> Vector2:
	_nav_replan_left -= delta
	if (
		_nav_path.is_empty()
		or _nav_replan_left <= 0.0
		or _nav_path_target.distance_to(target) > nav_replan_distance
	):
		_nav_path = _plan_path(target)
		_nav_path_target = target
		_nav_replan_left = nav_replan_interval
	_nav_waiting = _nav_path.is_empty()
	if _nav_waiting:
		return Vector2.ZERO

	while _nav_path.size() > 1 and global_position.distance_to(_nav_path[0]) <= 0.01:
		_nav_path.remove_at(0)
	var remaining := global_position.distance_to(_nav_path[0])
	for i in range(1, _nav_path.size()):
		remaining += _nav_path[i - 1].distance_to(_nav_path[i])
	# The small tolerance stops float error leaving a sliver that never closes.
	if remaining <= maxf(stop_short, 0.5) + 0.01:
		return Vector2.ZERO

	var budget := minf(maxf(move_speed * delta, 0.0), remaining - stop_short)
	var step_dir := Vector2.ZERO
	while budget > 0.0 and not _nav_path.is_empty():
		var to_corner: Vector2 = _nav_path[0] - global_position
		var length := to_corner.length()
		if length <= 0.01:
			if _nav_path.size() == 1:
				break
			_nav_path.remove_at(0)
			continue
		if step_dir == Vector2.ZERO:
			step_dir = to_corner / length
		if length <= budget:
			global_position = _nav_path[0]
			budget -= length
			if _nav_path.size() > 1:
				_nav_path.remove_at(0)
		else:
			global_position += to_corner / length * budget
			budget = 0.0
	return step_dir


## Corners from here to target around walls and objects, ending on target when
## it is reachable. Straight to target when the level has no navigation.
func _plan_path(target: Vector2) -> PackedVector2Array:
	var straight := PackedVector2Array([target])
	if not use_navigation or not is_inside_tree():
		return straight
	var map := get_world_2d().navigation_map
	if NavigationServer2D.map_get_regions(map).is_empty():
		return straight
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return PackedVector2Array()  # Not synced yet: wait a frame, don't cut through.
	var path := NavigationServer2D.map_get_path(map, global_position, target, true)
	if path.is_empty():
		return PackedVector2Array()
	if path[path.size() - 1].distance_to(target) <= nav_target_slack:
		path.append(target)
	return path


func _start_search() -> void:
	idle_task = IdleTasks.SEARCH
	_search_time_left = search_duration
	_search_base_rotation = vision_manager.rotation
	_play_idle_animation()


## Stands at the last known position sweeping its view, then gives up.
func _search(delta: float) -> void:
	_search_time_left -= delta
	var elapsed := search_duration - _search_time_left
	var sweep := sin(elapsed * TAU * search_sweeps_per_second)
	vision_manager.rotation = _search_base_rotation + deg_to_rad(search_sweep_degrees) * sweep
	_play_idle_animation()
	if _search_time_left <= 0.0:
		_end_search()


func _end_search() -> void:
	_search_time_left = 0.0
	is_agitated = true
	# Let the leftover meter cool off normally once it is back on patrol.
	was_player_seen = true
	is_in_cooldown = false
	cooldown_timer = 0.0
	# Drop just under suspicion so update_alertness() returns it to its patrol.
	alertness_value = maxf(suspicion_threshold - 0.01, 0.0)
	idle_task = IdleTasks.PATROL
	update_alertness()
	emit_signal("player_detection_lost", self)


func _track_player_speed(delta: float) -> void:
	if not is_instance_valid(player) or delta <= 0.0:
		_player_speed = 0.0
		return
	var moved := player.global_position.distance_to(_player_previous_position)
	_player_previous_position = player.global_position
	_player_speed = moved / delta


## The player's speed in px/s as this sentry saw it over the last physics step.
func get_player_speed() -> float:
	return _player_speed


func get_movement_visibility_multiplier() -> float:
	if player_reference_speed <= 0.0:
		return full_speed_visibility_multiplier
	var t := clampf(_player_speed / player_reference_speed, 0.0, 1.0)
	return lerpf(still_visibility_multiplier, full_speed_visibility_multiplier, t)


func _on_vision_manager_player_visibility_updated(p_is_visible: bool, delta: float) -> void:
	if p_is_visible:
		is_in_cooldown = false
		cooldown_timer = 0.0
		was_player_seen = true
		_detection_time += delta
		if _detection_time >= turn_delay:
			_has_started_turning = true
			_turn_toward_player(delta)

		var detection_multiplier: float = (
			_get_detection_speed_multiplier()
			* get_distance_detection_multiplier()
			* get_movement_visibility_multiplier()
			* (agitated_detection_multiplier if is_agitated else 1.0)
		)

		if alertness_value < suspicion_threshold:
			alertness_value = min(
				alertness_value + (initial_alertness_increase_rate * detection_multiplier * delta),
				1.0
			)
		else:
			alertness_value = min(
				alertness_value + (alertness_increase_rate * detection_multiplier * delta), 1.0
			)

		if not _player_was_visible_last_frame:
			emit_signal("player_detected", self, alertness_value)

	else:
		_detection_time = 0.0
		_has_started_turning = false
		if _player_was_visible_last_frame:
			emit_signal("player_detection_lost", self)

		if was_player_seen and !is_in_cooldown:
			cooldown_timer += delta

			var active_cooldown_delay: float = idle_cooldown_delay
			if alertness_state == AlertnessState.SUSPICIOUS:
				active_cooldown_delay = suspicious_cooldown_delay

			if cooldown_timer >= active_cooldown_delay:
				is_in_cooldown = true
				cooldown_timer = 0.0

	_player_was_visible_last_frame = p_is_visible


func _get_detection_speed_multiplier() -> float:
	if _has_started_turning:
		return facing_speed_multiplier

	var direction_to_player: Vector2 = player.global_position - vision_manager.global_position
	if direction_to_player.is_zero_approx():
		return center_speed_multiplier

	var facing_angle: float = absf(
		vision_manager.get_forward_vector().angle_to(direction_to_player.normalized())
	)
	var half_arc: float = deg_to_rad(vision_manager.sight_arc / 2.0)
	if half_arc <= 0.0:
		return 1.0
	var center_weight: float = 1.0 - clampf(facing_angle / half_arc, 0.0, 1.0)
	return lerpf(1.0, center_speed_multiplier, center_weight)


## True when the player's camera shows this sentry, or when there is no camera.
func is_on_screen() -> bool:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return true
	var view_size: Vector2 = camera.get_viewport_rect().size / camera.zoom
	var view := Rect2(camera.get_screen_center_position() - view_size / 2.0, view_size)
	return view.grow(-on_screen_margin).has_point(global_position)


## How far this sentry can see right now: its full range on screen, less off it.
func get_sight_range() -> float:
	if is_on_screen():
		return vision_manager.cant_see_past_dist
	return minf(off_screen_sight_range, vision_manager.cant_see_past_dist)


func _is_within_sight_range(point: Vector2) -> bool:
	var sight_range := get_sight_range()
	return vision_manager.global_position.distance_squared_to(point) <= sight_range * sight_range


func get_distance_detection_multiplier() -> float:
	if not is_instance_valid(player):
		return 1.0
	var sight_range: float = vision_manager.cant_see_past_dist
	if sight_range <= 0.0:
		return near_detection_multiplier
	var distance: float = vision_manager.global_position.distance_to(player.global_position)
	var normalized_distance: float = clampf(distance / sight_range, 0.0, 1.0)
	if detection_distance_curve:
		return maxf(detection_distance_curve.sample_baked(normalized_distance), 0.0)
	return lerpf(
		near_detection_multiplier,
		far_detection_multiplier,
		smoothstep(0.0, 1.0, normalized_distance)
	)


func _turn_toward_player(delta: float) -> void:
	var direction_to_player: Vector2 = player.global_position - vision_manager.global_position
	if direction_to_player.is_zero_approx():
		return
	var desired_rotation: float = (
		direction_to_player.angle() - vision_manager.get_local_forward_vector().angle()
	)
	var current_rotation: float = vision_manager.global_rotation
	# rotate_toward steps linearly, so aim at the shortest-arc equivalent of the target.
	var target_rotation: float = (
		current_rotation + angle_difference(current_rotation, desired_rotation)
	)
	vision_manager.global_rotation = rotate_toward(
		current_rotation, target_rotation, turn_speed * delta
	)


func _handle_alertness_cooldown(delta: float) -> void:
	# A sentry on your trail holds its alert until its search ends.
	if idle_task == IdleTasks.CHASE or idle_task == IdleTasks.SEARCH:
		return
	if is_in_cooldown:
		var active_cooldown_rate: float = idle_cooldown_rate
		if alertness_value >= suspicion_threshold:
			active_cooldown_rate = suspicious_cooldown_rate
		alertness_value = max(alertness_value - (active_cooldown_rate * delta), 0.0)

		if alertness_value <= 0.0:
			alertness_value = 0.0
			was_player_seen = false
			is_in_cooldown = false

			emit_signal("player_detection_lost", self)


func _process(_delta: float) -> void:
	if is_instance_valid(status_bar_instance):
		var status_bar_pos: Vector2 = Vector2.ZERO

		status_bar_pos.x = -status_bar_instance.size.x / 2.0

		if is_instance_valid(emote_node) and emote_node.visible:
			var emote_height: float = 0.0
			if emote_node.has_method("get_rect"):
				emote_height = emote_node.get_rect().size.y * emote_node.scale.y
			elif emote_node is Sprite2D and emote_node.texture:
				emote_height = emote_node.texture.get_height() * emote_node.scale.y

			var emote_bottom_y: float = emote_node.position.y + emote_height
			status_bar_pos.y = emote_bottom_y + PADDING_BELOW_EMOTE
		elif is_instance_valid(animated_sprite_2d):
			var sprite_top_y: float = 0.0
			if animated_sprite_2d.sprite_frames and animated_sprite_2d.animation:
				var current_anim_name: StringName = animated_sprite_2d.animation
				if animated_sprite_2d.sprite_frames.has_animation(current_anim_name):
					var frame_texture: Texture2D = (
						animated_sprite_2d
						. sprite_frames
						. get_frame_texture(current_anim_name, animated_sprite_2d.frame)
					)
					if frame_texture:
						sprite_top_y = (
							-frame_texture.get_height() / 2.0 * animated_sprite_2d.scale.y
						)
			status_bar_pos.y = sprite_top_y + STATUS_BAR_Y_OFFSET_FROM_SPRITE_TOP

		status_bar_instance.position = status_bar_pos
