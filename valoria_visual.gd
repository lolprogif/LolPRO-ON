extends RefCounted
# Pure visual changes: no collision shapes, NPC placement or map coordinates.
var materials: Dictionary = {}
var imported_models: Dictionary = {}

func texture_for(asset: String, kind: String) -> Texture2D:
	var quality := "mobile" if OS.has_feature("mobile") else "pc"
	var path := "res://assets/valoria_materials/"+quality+"/"+asset+"_"+kind+".jpg"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

func material(asset: String, tint: Color, tiling: float) -> StandardMaterial3D:
	var key := asset+str(tint)+str(tiling)
	if materials.has(key): return materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.92
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * tiling
	mat.albedo_texture = texture_for(asset,"albedo")
	var normal := texture_for(asset,"normal")
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.24
	var rough := texture_for(asset,"rough")
	if rough != null: mat.roughness_texture = rough
	materials[key] = mat
	return mat

func for_box(label: String, color: Color) -> StandardMaterial3D:
	if label in ["Courtyard","TempleRoad","RoadTile"]:
		var paving := material("volcanic_rock_tiles",Color(0.92,0.94,1.0),0.28)
		paving.roughness_texture = null
		paving.roughness = 0.30
		paving.metallic_specular = 0.65
		paving.normal_scale = 0.15
		return paving
	if label in ["TempleStep","TempleFoundation","CourtyardWall","LanternStand","HallFloor","HallWall","HallColumn","HallCeiling"]:
		return material("stone_block_wall",Color(0.85,0.85,0.85),0.42)
	if label in ["TempleBackWall","TempleLeftWall","TempleRightWall","TownHouse","GateBeam","WelcomeSign"]:
		return material("medieval_wood",Color(0.78,0.67,0.57),0.65)
	if label in ["TempleColumn","GatePost","ToriiPillar","ToriiTopBeam"]:
		return material("medieval_wood",Color(0.67,0.25,0.22),0.8)
	if label in ["PagodaRoof","RaisedEave","RoofSlope","RoofRib","HouseRoof","GateRoof"]:
		return material("grey_roof_01",Color(0.82,0.85,0.89),0.65)
	if label in ["ColumnBase","GateFoot","ToriiFoot"]:
		return material("stone_block_wall",Color(0.81,0.75,0.61),0.8)
	return null

func mountain_height(x: float, z: float, noise: FastNoiseLite) -> float:
	var h := 0.0
	var warp := noise.get_noise_2d(x*0.45,z*0.45)*12.0
	for peak in [Vector3(-118,62,-148),Vector3(-83,76,-139),Vector3(-52,56,-157),Vector3(-12,35,-171),Vector3(25,53,-164),Vector3(61,78,-145),Vector3(96,64,-132),Vector3(132,58,-151)]:
		var p: Vector3 = peak
		var dist := Vector2((x-p.x+warp)/51.0,(z-p.z+warp*0.5)/39.0).length()
		var fall := 1.0-smoothstep(0.10,1.0,dist)
		h = maxf(h,p.y*fall)
	var detail := noise.get_noise_2d(x*1.5,z*1.5)
	var ridge := 1.0-absf(noise.get_noise_2d(x*2.6,z*2.6))
	return maxf(-0.5,h*(0.86+0.18*detail+0.11*ridge)-0.5)

func mountains(parent: Node3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed=4108
	noise.frequency=0.065
	var step_size := 4.0 if OS.has_feature("mobile") else 1.5
	var nx := int(300.0/step_size)
	var nz := int(88.0/step_size)
	var heights := PackedFloat32Array()
	heights.resize((nx+1)*(nz+1))
	for iz in range(nz+1):
		for ix in range(nx+1):
			var x := -150.0+ix*step_size
			var z := -188.0+iz*step_size
			heights[iz*(nx+1)+ix]=mountain_height(x,z,noise)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(nz):
		for ix in range(nx):
			var x := -150.0+ix*step_size
			var z := -188.0+iz*step_size
			var i := iz*(nx+1)+ix
			var a := Vector3(x,heights[i],z)
			var b := Vector3(x+step_size,heights[i+1],z)
			var c := Vector3(x,heights[i+nx+1],z+step_size)
			var d := Vector3(x+step_size,heights[i+nx+2],z+step_size)
			for v in [a,b,c,b,d,c]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name="ValoriaRockyMountains"
	node.mesh=st.commit()
	var mat := material("rock_wall_09",Color(0.76,0.80,0.79),0.11)
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	node.material_override=mat
	parent.add_child(node)

func roof_details(parent: Node3D, y: float, width: float, depth: float) -> void:
	var tile := material("grey_roof_01",Color(0.82,0.85,0.89),0.65)
	# Sloped front/back tiles rise toward the ridge, with a curved eave profile.
	var strips := 7
	for side in [-1.0,1.0]:
		for i in range(strips):
			var u0 := float(i)/strips
			var u1 := float(i+1)/strips
			var z0 := float(side)*depth*0.5*u0
			var z1 := float(side)*depth*0.5*u1
			var h0 := 0.35+1.35*pow(1.0-u0,1.55)+0.18*pow(u0,5.0)
			var h1 := 0.35+1.35*pow(1.0-u1,1.55)+0.18*pow(u1,5.0)
			var slab := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size=Vector3(width*(0.91+0.09*u1),0.14,Vector2(z1-z0,h1-h0).length()+0.05)
			slab.mesh=box
			slab.material_override=tile
			slab.position=Vector3(0,y+(h0+h1)*0.5,-34+(z0+z1)*0.5)
			slab.rotation.x=-atan2(h1-h0,z1-z0) if side>0 else -atan2(h0-h1,z0-z1)
			parent.add_child(slab)

# Place the supplied shrine behind the existing accessible landing. Measure the
# actual imported mesh bounds instead of assuming units from the source file.
func install_shrine(parent: Node3D) -> bool:
	return place_model(parent,"japanese_shrine__temple.glb","ValoriaJapaneseShrine",Vector3(0,1.1,-35.5),Vector3(21.5,14.0,10.0),0.0,true) != null

# Fit imported meshes to a bounded world-space footprint; no collision or gameplay
# scripts are added by these decorative resources. Preserve original materials.
func place_model(parent: Node3D, file: String, label: String, pos: Vector3, dimensions: Vector3, yaw: float = 0.0, stretch: bool = false) -> Node3D:
	var path := "res://"+file
	if not ResourceLoader.exists(path):
		push_warning("Valoria resource missing: "+path)
		return null
	if not imported_models.has(path):
		imported_models[path] = load(path) as PackedScene
	var packed := imported_models[path] as PackedScene
	if packed == null:
		push_warning("Valoria resource is not a scene: "+path)
		return null
	var holder := Node3D.new()
	holder.name = label
	parent.add_child(holder)
	var pivot := Node3D.new()
	holder.add_child(pivot)
	var model := packed.instantiate() as Node3D
	if model == null:
		holder.queue_free()
		return null
	pivot.add_child(model)
	var merged := AABB()
	var found := false
	for item in model.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		if mesh.mesh == null: continue
		var bounds: AABB = (holder.global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
		merged = merged.merge(bounds) if found else bounds
		found = true
	# Flat meshes (animated water sheets, banners) can have zero depth.
	# Fit only the nondegenerate axes and keep a finite scale on the others.
	var ratios := Vector3.ONE
	var factor: float = INF
	var valid_axes := 0
	if found:
		for axis in range(3):
			if merged.size[axis] > 0.0001:
				ratios[axis] = dimensions[axis] / merged.size[axis]
				factor = minf(factor,ratios[axis])
				valid_axes += 1
	if not found or valid_axes < 2:
		push_warning("Valoria model has insufficient mesh bounds: "+file+" "+str(merged))
		holder.queue_free()
		return null
	for axis in range(3):
		if merged.size[axis] <= 0.0001:
			ratios[axis] = factor
	var fitted := ratios if stretch else Vector3.ONE*factor
	print("VALORIA PROP ",label," bounds=",merged," scale=",fitted)
	pivot.scale = fitted
	pivot.position = -Vector3(merged.get_center().x,merged.position.y,merged.get_center().z)*fitted
	holder.position = pos
	holder.rotation.y = yaw
	return holder

func landscape_props(parent: Node3D) -> void:
	# Trees live outside the central walkable road, in the same locations on PC and mobile.
	for side in [-1.0,1.0]:
		for i in range(2):
			var x: float = float(side)*(23.0+float(i)*4.0)
			var z := -25.0-float(i)*14.0
			place_model(parent,"cherry_blossom_trees.glb","ValoriaSakura"+str(int(side))+"_"+str(i),Vector3(x,0,z),Vector3(10,8,10),float(side)*0.65)
		var fall := place_model(parent,"looping_waterfall_bones_animation.glb","ValoriaMountainFall"+str(int(side)),Vector3(float(side)*54.0,0.2,-117.0),Vector3(9,28,4),0.0,true)
		if fall != null:
			for item in fall.find_children("*","AnimationPlayer",true,false):
				var ap := item as AnimationPlayer
				for clip in ap.get_animation_list():
					if clip == "RESET": continue
					ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
					ap.play(clip)
					break

func lantern_housing(parent: Node3D, pos: Vector3) -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("594029")
	metal.metallic = 0.55
	metal.roughness = 0.6
	for y in [-0.30,0.30]:
		lantern_piece(parent,pos+Vector3(0,y,0),Vector3(0.52,0.09,0.52),metal)
	for x in [-0.22,0.22]:
		for z in [-0.22,0.22]:
			lantern_piece(parent,pos+Vector3(x,0,z),Vector3(0.055,0.56,0.055),metal)

func lantern_piece(parent: Node3D,pos: Vector3,size: Vector3,mat: Material) -> void:
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	node.mesh=shape
	node.material_override=mat
	parent.add_child(node)
	node.position=pos
