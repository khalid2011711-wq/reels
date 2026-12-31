extends Node3D

var player_id: int = 0
var slot: int = 1
var character_name: String = "Nour"
var actor_color: Color = Color(0.2, 0.8, 1.0)
var target_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	target_position = position
	_build_actor()


func _process(delta: float) -> void:
	var weight: float = clampf(delta * 12.0, 0.0, 1.0)
	position = position.lerp(target_position, weight)


func set_target_position(value: Vector3) -> void:
	target_position = value


func snap_to(value: Vector3) -> void:
	position = value
	target_position = value


func _build_actor() -> void:
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.38
	body_mesh.bottom_radius = 0.46
	body_mesh.height = 1.05
	body_mesh.radial_segments = 12
	body_mesh.rings = 1
	_add_shape(body_mesh, _material(actor_color), Vector3(0.0, 0.55, 0.0))

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.32
	head_mesh.height = 0.64
	head_mesh.radial_segments = 12
	head_mesh.rings = 6
	_add_shape(head_mesh, _material(Color(0.98, 0.82, 0.62)), Vector3(0.0, 1.45, 0.0))

	var lantern_mesh := SphereMesh.new()
	lantern_mesh.radius = 0.16
	lantern_mesh.height = 0.32
	lantern_mesh.radial_segments = 10
	lantern_mesh.rings = 5
	var lantern_material := _material(Color(1.0, 0.75, 0.15))
	lantern_material.emission_enabled = true
	lantern_material.emission = Color(1.0, 0.55, 0.05)
	lantern_material.emission_energy_multiplier = 1.4
	_add_shape(lantern_mesh, lantern_material, Vector3(0.55, 0.85, 0.0))

	var name_label := Label3D.new()
	name_label.text = character_name
	name_label.font_size = 32
	name_label.pixel_size = 0.005
	name_label.position = Vector3(0.0, 2.05, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.modulate = Color(1.0, 1.0, 0.9)
	add_child(name_label)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	return material


func _add_shape(mesh: Mesh, material: Material, offset: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	add_child(instance)
