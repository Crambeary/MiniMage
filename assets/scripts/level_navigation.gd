class_name LevelNavigation
extends NavigationRegion2D

## Bakes the walkable area for sentries when the level loads (#37).
##
## The outline is the Floor layer's used rect. Every static collider on
## obstacle_collision_mask under the level's Tiles node (walls, crates, pots...)
## is cut out, grown by agent_radius, so a sentry's feet keep clear of it.
## Baking at runtime keeps the mesh in step with tile edits: no hand-drawn
## navigation polygons to forget.

## The level's Floor layer; its used rect is the walkable outline.
@export var floor_layer: TileMapLayer
## Root whose static colliders become obstacles (usually the Tiles node).
@export var obstacle_root: Node
## Physics layers that block walking.
@export_flags_2d_physics var obstacle_collision_mask: int = 1
## How far a sentry's feet stay from obstacles, in px.
@export_range(0.0, 16.0, 0.5) var agent_radius: float = 6.0


func _ready() -> void:
	bake_now()


func bake_now() -> void:
	if floor_layer == null:
		push_warning("LevelNavigation %s has no floor_layer; nothing to bake." % name)
		return
	var nav_polygon := NavigationPolygon.new()
	nav_polygon.agent_radius = agent_radius
	nav_polygon.parsed_geometry_type = NavigationPolygon.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_polygon.parsed_collision_mask = obstacle_collision_mask
	nav_polygon.add_outline(_floor_outline())

	var source := NavigationMeshSourceGeometryData2D.new()
	NavigationServer2D.parse_source_geometry_data(
		nav_polygon, source, obstacle_root if obstacle_root else floor_layer.get_parent()
	)
	NavigationServer2D.bake_from_source_geometry_data(nav_polygon, source)
	navigation_polygon = nav_polygon


## Floor used rect in this region's local space, as a closed outline.
func _floor_outline() -> PackedVector2Array:
	var cells: Rect2i = floor_layer.get_used_rect()
	var half_tile := Vector2(floor_layer.tile_set.tile_size) / 2.0
	var top_left := floor_layer.map_to_local(cells.position) - half_tile
	var bottom_right := floor_layer.map_to_local(cells.end - Vector2i.ONE) + half_tile
	var corners := [
		top_left, Vector2(bottom_right.x, top_left.y), bottom_right, Vector2(top_left.x, bottom_right.y)
	]
	var outline := PackedVector2Array()
	for corner in corners:
		outline.append(to_local(floor_layer.to_global(corner)))
	return outline
