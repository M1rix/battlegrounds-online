extends Node3D
## Original placeholder meshes, presentation only. No collisions or damage.
const COLORS: Dictionary={116:Color("#83dfff"),205:Color("#83dfff"),133:Color("#ff8a36"),143:Color("#ff8a36"),7268:Color("#d6a4ff")}
var _nodes: Dictionary={}
var _rows: Dictionary={}
var observed: Dictionary={}

static func fraction(row: Dictionary,render_tick: float) -> float:
	return clampf((render_tick-float(row["launch_tick"]))/maxf(1.0,float(row["due_tick"])-float(row["launch_tick"])),0.0,1.0)

func sync(rows: Array,tick: int) -> void:
	var seen: Dictionary={}
	for row: Variant in rows:
		if not row is Dictionary or not row.has_all(["id","spell","source","target","launch_tick","due_tick","x","z"]):
			continue
		var id: int=int(row["id"])
		var spell: int=int(row["spell"])
		if id<=0 or not COLORS.has(spell) or int(row["launch_tick"])>tick or int(row["due_tick"])<=tick or int(row["due_tick"])<=int(row["launch_tick"]):
			continue
		seen[id]=true
		_rows[id]=row.duplicate(true)
		if not _nodes.has(id):
			var node: Node3D=_make_visual(spell)
			node.hide()
			add_child(node)
			_nodes[id]=node
	for id: Variant in _nodes.keys():
		if not seen.has(id):
			_nodes[id].hide()
			_nodes[id].queue_free()
			_nodes.erase(id)
			_rows.erase(id)

func _make_visual(spell: int) -> Node3D:
	# Godot 4.3 dummy renderer cannot own/free real mesh resources.
	# Headless tests exercise identical synchronization and transform math
	# using an ordinary Node3D; WASM exercises real mesh rendering.
	if DisplayServer.get_name()=="headless":
		return Node3D.new()
	var node: MeshInstance3D=MeshInstance3D.new()
	var sphere: SphereMesh=SphereMesh.new()
	sphere.radius=0.18
	sphere.height=0.36
	sphere.radial_segments=8
	sphere.rings=4
	node.mesh=sphere
	var material: StandardMaterial3D=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=COLORS[spell]
	node.material_override=material
	return node

func render(render_tick: float,heroes: Dictionary) -> void:
	for id: Variant in _nodes:
		var row: Dictionary=_rows[id]
		var node: Node3D=_nodes[id]
		var target: String=str(row["target"])
		if not heroes.has(target) or render_tick>=float(row["due_tick"]):
			node.hide()
			continue
		var actor: Node3D=heroes[target]
		if not actor.visible:
			node.hide()
			continue
		var start: Vector3=Vector3(float(row["x"]),1.25,float(row["z"]))
		node.position=start.lerp(actor.position+Vector3(0,1.0,0),fraction(row,render_tick))
		node.show()
		observed[str(row["spell"])]=int(row["launch_tick"])

func active_count() -> int:
	return _nodes.size()
