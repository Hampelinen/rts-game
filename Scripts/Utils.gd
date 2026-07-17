#Utils.gd
extends Node

static func raycast_from_mouse(camera: Camera3D, exclude: Array = []) -> Dictionary:
	var mouse_pos = camera.get_viewport().get_mouse_position()
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 1000

	var space_state = camera.get_world_3d().direct_space_state
	var ray_params = PhysicsRayQueryParameters3D.new()
	ray_params.from = from
	ray_params.to = to
	ray_params.exclude = exclude

	return space_state.intersect_ray(ray_params)
