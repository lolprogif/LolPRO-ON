extends Node3D
# Visual prototype only: keep X Bot's tested combat rig untouched until this
# assembly is inspected and its clothing can be properly skin-weighted.
const BODY_OPTIONS := ["res://free_rigged_male_basemesh.glb","res://male_base_mesh_t-_poserigged.glb"]
const OUTFIT_OPTIONS := ["res://kimono.glb","res://medieval_clothing_free.glb","res://black_leather_coat_3d_model.glb"]
const HAIR_OPTIONS := ["res://free_21_realtime_man_hairstyles_collection.glb","res://free_male_fashion_hair_collection_01_lowpoly.glb","res://hair_pack_part_1.glb"]
var body: Node3D
var outfit: Node3D
var hair: Node3D
var source_body := ""

func _ready() -> void:
	build()

func load_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path): return null
	var packed := load(path) as PackedScene
	if packed == null: return null
	return packed.instantiate() as Node3D

func bounds(root_node: Node3D) -> AABB:
	var merged := AABB()
	var found := false
	for item in root_node.find_children("*","MeshInstance3D",true,false):
		var m := item as MeshInstance3D
		if m.mesh == null: continue
		var box: AABB = (root_node.global_transform.affine_inverse()*m.global_transform)*m.get_aabb()
		merged = merged.merge(box) if found else box
		found = true
	return merged

func fit(node: Node3D, size: Vector3, center_bottom: Vector3, stretch: bool = false) -> bool:
	var a := bounds(node)
	if minf(a.size.x,minf(a.size.y,a.size.z)) < 0.0001: return false
	var ratio := size/a.size
	var f := minf(ratio.x,minf(ratio.y,ratio.z))
	var scaling := ratio if stretch else Vector3.ONE*f
	node.scale = scaling
	node.position = center_bottom-Vector3(a.get_center().x,a.position.y,a.get_center().z)*scaling
	return true

func build() -> void:
	for path in BODY_OPTIONS:
		var candidate := load_model(path)
		if candidate == null: continue
		add_child(candidate)
		var skinned := false
		for item in candidate.find_children("*","MeshInstance3D",true,false):
			var mesh := item as MeshInstance3D
			if mesh.skin != null: skinned = true
		if skinned and fit(candidate,Vector3(2.15,1.82,0.65),Vector3.ZERO):
			body = candidate
			source_body = path
			break
		remove_child(candidate)
		candidate.free()
	if body == null:
		push_error("No compatible skinned human body for prototype")
		return
	body.name = "HumanBody"
	# A fully clothed first appearance: the supplied kimono is the preferred
	# garment; fallback options are used only if it cannot be imported.
	for path in OUTFIT_OPTIONS:
		var candidate := load_model(path)
		if candidate == null: continue
		add_child(candidate)
		if fit(candidate,Vector3(1.72,1.34,0.48),Vector3(0,0.18,0),true):
			outfit = candidate
			outfit.name = "HumanOutfit"
			print("HUMAN OUTFIT ",path)
			break
		remove_child(candidate)
		candidate.free()
	# Individual meshes from a hairstyle pack may be reused without placing
	# the complete display collection on the head.
	for path in HAIR_OPTIONS:
		var collection := load_model(path)
		if collection == null: continue
		add_child(collection)
		var candidates := collection.find_children("*","MeshInstance3D",true,false)
		if candidates.size() > 1:
			for item in candidates:
				var m := item as MeshInstance3D
				if m.mesh == null: continue
				var a := m.get_aabb()
				if a.size.y < 0.0001 or a.size.x < 0.0001 or a.size.z < 0.0001: continue
				var copy := MeshInstance3D.new()
				copy.mesh = m.mesh
				for i in range(m.mesh.get_surface_count()):
					var material := m.get_active_material(i)
					if material != null: copy.set_surface_override_material(i,material)
				hair = Node3D.new()
				hair.name = "HumanHair"
				add_child(hair)
				hair.add_child(copy)
				if fit(hair,Vector3(0.26,0.23,0.30),Vector3(0,1.64,0),false):
					print("HUMAN HAIR ",path," ",m.name)
					break
				remove_child(hair)
				hair.free()
				hair = null
		remove_child(collection)
		collection.free()
		if hair != null: break
	print("HUMAN PROTOTYPE ",source_body," outfit=",outfit != null," hair=",hair != null)
