extends Node3D

var bounds := Rect2(-13.0, -9.0, 26.0, 18.0)
var spawn_points: Array = [
	Vector3(-10.0, 0.0, -6.0),
	Vector3(-10.0, 0.0, 6.0),
	Vector3(10.0, 0.0, -6.0),
	Vector3(10.0, 0.0, 6.0),
]
var lantern_positions: Array = [
	Vector3(-8.0, 0.0, -4.0),
	Vector3(-3.0, 0.0, -6.0),
	Vector3(5.0, 0.0, -5.0),
	Vector3(9.0, 0.0, 0.0),
	Vector3(5.0, 0.0, 5.0),
	Vector3(-4.0, 0.0, 6.0),
	Vector3(-9.0, 0.0, 3.0),
	Vector3(0.0, 0.0, -3.0),
]
var obstacles: Array = [
	{"position": Vector2(-4.0, -1.0), "radius": 1.1},
	{"position": Vector2(3.0, 1.0), "radius": 1.3},
	{"position": Vector2(-7.0, 4.0), "radius": 1.0},
	{"position": Vector2(7.0, -3.0), "radius": 1.0},
	{"position": Vector2(0.0, 5.0), "radius": 1.2},
	{"position": Vector2(0.0, 0.0), "radius": 1.5},
]
var lantern_visuals: Dictionary = {}
var beacon_material: StandardMaterial3D
var _built: bool = false


func _ready() -> void:
	build_map()


func build_map() -> void:
	if _built:
		return
	_built = true
	_add_box(Vector3(28.0, 0.5, 20.0), Vector3(0.0, -0.25, 0.0), Color(0.76, 0.62, 0.38))
	_add_box(Vector3(28.0, 1.4, 0.6), Vector3(0.0, 0.7, -10.0), Color(0.35, 0.29, 0.24))
	_add_box(Vector3(28.0, 1.4, 0.6), Vector3(0.0, 0.7, 10.0), Color(0.35, 0.29, 0.24))
	_add_box(Vector3(0.6, 1.4, 20.0), Vector3(-14.0, 0.7, 0.0), Color(0.35, 0.29, 0.24))
	_add_box(Vector3(0.6, 1.4, 20.0), Vector3(14.0, 0.7, 0.0), Color(0.35, 0.29, 0.24))
	_add_box(Vector3(4.0, 0.04, 18.0), Vector3(-2.0, 0.02, 0.0), Color(0.84, 0.72, 0.48))
	_add_box(Vector3(18.0, 0.04, 3.0), Vector3(1.0, 0.02, 1.0), Color(0.84, 0.72, 0.48))
	for obstacle in obstacles:
		_add_rock(obstacle)
	for index in range(lantern_positions.size()):
		_add_lantern(index, lantern_positions[index])
	_add_beacon()
	_add_palm(Vector3(-13.2, 0.0, -8.2))
	_add_palm(Vector3(13.2, 0.0, 8.2))
	_add_palm(Vector3(-13.2, 0.0, 8.2))
	_add_palm(Vector3(13.2, 0.0, -8.2))


func reset_visuals() -> void:
	for lantern_id in lantern_visuals.keys():
		set_lantern_collected(int(lantern_id), false)
	set_game_complete(false)


func set_lantern_collected(lantern_id: int, collected: bool) -> void:
	if not lantern_visuals.has(lantern_id):
		return
	var visual: Dictionary = lantern_visuals[lantern_id]
	var root: Node3D = visual["root"]
	root.visible = not collected


func set_game_complete(is_complete: bool) -> void:
	if beacon_material == null:
		return
	if is_complete:
		beacon_material.albedo_color = Color(1.0, 0.9, 0.35)
		beacon_material.emission = Color(1.0, 0.65, 0.08)
		beacon_material.emission_energy_multiplier = 2.0
	else:
		beacon_material.albedo_color = Color(0.35, 0.65, 0.62)
		beacon_material.emission = Color(0.1, 0.35, 0.3)
		beacon_material.emission_energy_multiplier = 0.5


func _add_box(box_size: Vector3, box_position: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = box_position
	add_child(instance)


func _add_rock(obstacle: Dictionary) -> void:
	var center: Vector2 = obstacle["position"]
	if center.length_squared() < 0.01:
		return
	var radius: float = float(obstacle["radius"])
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.36, 0.31)
	material.roughness = 1.0
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = Vector3(center.x, radius * 0.45, center.y)
	add_child(instance)


func _add_lantern(lantern_id: int, lantern_position: Vector3) -> void:
	var root := Node3D.new()
	root.position = lantern_position
	add_child(root)
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.24
	base_mesh.bottom_radius = 0.32
	base_mesh.height = 0.22
	base_mesh.radial_segments = 8
	base_mesh.rings = 1
	var base_material := StandardMaterial3D.new()
	base_material.albedo_color = Color(0.25, 0.22, 0.18)
	var base_instance := MeshInstance3D.new()
	base_instance.mesh = base_mesh
	base_instance.material_override = base_material
	base_instance.position = Vector3(0.0, 0.11, 0.0)
	root.add_child(base_instance)
	var glow_mesh := SphereMesh.new()
	glow_mesh.radius = 0.28
	glow_mesh.height = 0.56
	glow_mesh.radial_segments = 10
	glow_mesh.rings = 5
	var glow_material := StandardMaterial3D.new()
	glow_material.albedo_color = Color(1.0, 0.72, 0.16)
	glow_material.emission_enabled = true
	glow_material.emission = Color(1.0, 0.48, 0.04)
	glow_material.emission_energy_multiplier = 1.3
	var glow_instance := MeshInstance3D.new()
	glow_instance.mesh = glow_mesh
	glow_instance.material_override = glow_material
	glow_instance.position = Vector3(0.0, 0.5, 0.0)
	root.add_child(glow_instance)
	lantern_visuals[lantern_id] = {"root": root}


func _add_beacon() -> void:
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 1.3
	base_mesh.bottom_radius = 1.5
	base_mesh.height = 0.35
	base_mesh.radial_segments = 12
	base_mesh.rings = 1
	var base_material := StandardMaterial3D.new()
	base_material.albedo_color = Color(0.3, 0.4, 0.38)
	var base_instance := MeshInstance3D.new()
	base_instance.mesh = base_mesh
	base_instance.material_override = base_material
	base_instance.position = Vector3(0.0, 0.175, 0.0)
	add_child(base_instance)
	var crystal_mesh := CylinderMesh.new()
	crystal_mesh.top_radius = 0.35
	crystal_mesh.bottom_radius = 0.65
	crystal_mesh.height = 1.5
	crystal_mesh.radial_segments = 6
	crystal_mesh.rings = 1
	beacon_material = StandardMaterial3D.new()
	beacon_material.albedo_color = Color(0.35, 0.65, 0.62)
	beacon_material.emission_enabled = true
	beacon_material.emission = Color(0.1, 0.35, 0.3)
	beacon_material.emission_energy_multiplier = 0.5
	var crystal_instance := MeshInstance3D.new()
	crystal_instance.mesh = crystal_mesh
	crystal_instance.material_override = beacon_material
	crystal_instance.position = Vector3(0.0, 1.1, 0.0)
	add_child(crystal_instance)


func _add_palm(palm_position: Vector3) -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.2
	trunk_mesh.height = 2.8
	trunk_mesh.radial_segments = 7
	trunk_mesh.rings = 1
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.38, 0.25, 0.14)
	var trunk := MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.material_override = trunk_material
	trunk.position = palm_position + Vector3(0.0, 1.4, 0.0)
	add_child(trunk)
	for leaf_index in range(3):
		var leaf_mesh := SphereMesh.new()
		leaf_mesh.radius = 0.65
		leaf_mesh.height = 1.3
		leaf_mesh.radial_segments = 8
		leaf_mesh.rings = 3
		var leaf_material := StandardMaterial3D.new()
		leaf_material.albedo_color = Color(0.18, 0.48, 0.25)
		var leaf := MeshInstance3D.new()
		leaf.mesh = leaf_mesh
		leaf.material_override = leaf_material
		leaf.position = palm_position + Vector3(0.0, 2.8, 0.0)
		leaf.rotation_degrees = Vector3(0.0, float(leaf_index) * 120.0, 25.0)
		leaf.scale = Vector3(1.0, 0.25, 1.0)
		add_child(leaf)
