extends MultiMeshInstance3D

@export var tree_count: int = 50
@export var area_size: float = 50.0

func _ready():
	if multimesh == null:
		return

	multimesh.instance_count = tree_count

	for i in range(tree_count):
		var x = randf_range(-area_size, area_size)
		var z = randf_range(-area_size, area_size)
		var y = 0.0

		var transform = Transform3D()
		transform.origin = Vector3(x, y, z)
		transform.basis = Basis(Vector3.UP, randf_range(0, TAU)) # slumpa rotation

		var scale = randf_range(0.8, 1.2)
		transform.basis.scale(Vector3.ONE * scale)

		multimesh.set_instance_transform(i, transform)
