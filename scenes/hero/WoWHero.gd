extends CharacterBody3D
## Presentation/picking only; shared deterministic motor owns positions, not this body.
var entity_id: String = ""
var team: int = 0
var _ring: MeshInstance3D
var _label: Label3D
var _normal_meshes: Array[MeshInstance3D]=[]
var _sheep: Node3D
var transform_entry: int=0

func setup(id: String, faction: int, local: bool) -> void:
	entity_id = id
	team = faction
	set_meta("entity_id", id)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color("#4fa2ed") if faction == 1 else Color("#df514b")
	var body: CapsuleMesh = CapsuleMesh.new()
	body.radius = 0.38
	body.height = 1.45
	_mesh(body, Vector3(0, 0.85, 0), material)
	var head: SphereMesh = SphereMesh.new()
	head.radius = 0.25
	head.height = 0.5
	_mesh(head, Vector3(0, 1.7, 0), material)
	var direction: BoxMesh = BoxMesh.new()
	direction.size = Vector3(0.22, 0.18, 0.48)
	var gold: StandardMaterial3D = StandardMaterial3D.new()
	gold.albedo_color = Color("#e3c788")
	_mesh(direction, Vector3(0, 1.25, -0.35), gold)
	var staff: BoxMesh = BoxMesh.new()
	staff.size = Vector3(0.10, 1.8, 0.10)
	_mesh(staff, Vector3(0.55, 0.95, 0), gold)
	for child: Node in get_children():
		if child is MeshInstance3D:
			_normal_meshes.append(child)
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.49
	torus.outer_radius = 0.60
	_ring = _mesh(torus, Vector3(0, 0.06, 0), gold)
	_ring.visible = local
	_label = Label3D.new()
	_label.text = id + (" (ты)" if local else "")
	_label.position.y = 2.2
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.pixel_size = 0.004
	_label.outline_size = 8
	add_child(_label)

func _mesh(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	add_child(instance)
	return instance

func set_selected(selected: bool, local: bool) -> void:
	_ring.visible = selected or local

func set_online(online: bool) -> void:
	_label.modulate = Color.WHITE if online else Color("#8b8e91")

# Original primitive preview mesh only. No imported WoW models or textures.
# 16372 is the pinned Spell.dbc transform creature entry, not DisplayID.
func set_transform_entry(entry: int) -> void:
	if entry==transform_entry:
		return
	transform_entry=entry
	var sheep: bool=entry==16372
	if sheep and _sheep==null:
		_sheep=Node3D.new()
		add_child(_sheep)
		var wool: StandardMaterial3D=StandardMaterial3D.new()
		wool.albedo_color=Color("#ede6d3")
		var face: StandardMaterial3D=StandardMaterial3D.new()
		face.albedo_color=Color("#524842")
		var body: SphereMesh=SphereMesh.new()
		body.radius=0.38
		body.height=0.76
		var torso: MeshInstance3D=_mesh(body,Vector3(0,0.56,0),wool)
		torso.reparent(_sheep,false)
		torso.scale=Vector3(1.0,0.9,1.4)
		var head: SphereMesh=SphereMesh.new()
		head.radius=0.21
		head.height=0.42
		_mesh(head,Vector3(0,0.73,-0.51),face).reparent(_sheep,false)
		for x: float in [-0.2,0.2]:
			for z: float in [-0.27,0.27]:
				var leg: BoxMesh=BoxMesh.new()
				leg.size=Vector3(0.12,0.35,0.12)
				_mesh(leg,Vector3(x,0.18,z),face).reparent(_sheep,false)
	if _sheep!=null:
		_sheep.visible=sheep
	for mesh: MeshInstance3D in _normal_meshes:
		mesh.visible=not sheep
