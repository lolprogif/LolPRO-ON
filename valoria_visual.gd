extends RefCounted
# Pure visual changes: no collision shapes, NPC placement or map coordinates.
var materials: Dictionary = {}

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
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * tiling
	mat.albedo_texture = texture_for(asset,"albedo")
	var normal := texture_for(asset,"normal")
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.85
	var rough := texture_for(asset,"rough")
	if rough != null: mat.roughness_texture = rough
	materials[key] = mat
	return mat

func for_box(label: String, color: Color) -> StandardMaterial3D:
	if label in ["Courtyard","TempleRoad","RoadTile","TempleStep","TempleFoundation","CourtyardWall","LanternStand","HallFloor","HallWall","HallColumn","HallCeiling"]:
		return material("stone_block_wall",Color(0.71,0.73,0.75),0.55)
	if label in ["TempleBackWall","TempleLeftWall","TempleRightWall","TownHouse","GateBeam","WelcomeSign"]:
		return material("medieval_wood",Color(0.78,0.67,0.57),0.65)
	if label in ["TempleColumn","GatePost","ToriiPillar","ToriiTopBeam"]:
		return material("medieval_wood",Color(0.67,0.25,0.22),0.8)
	if label in ["PagodaRoof","RaisedEave","RoofSlope","RoofRib","HouseRoof","GateRoof"]:
		return material("volcanic_rock_tiles",Color(0.53,0.55,0.59),0.85)
	if label in ["ColumnBase","GateFoot","ToriiFoot"]:
		return material("stone_block_wall",Color(0.81,0.75,0.61),0.8)
	return null

func mountain_height(x: float, z: float, noise: FastNoiseLite) -> float:
	var h := 0.0
	# Layered, irregular rocky silhouettes behind the playable boundary.
	for peak in [Vector3(-113,57,-139),Vector3(-82,66,-130),Vector3(-49,50,-145),Vector3(-14,39,-150),Vector3(23,55,-146),Vector3(57,71,-132),Vector3(88,54,-122),Vector3(119,65,-143)]:
		var p: Vector3 = peak
		var dist := Vector2((x-p.x)/35.0,(z-p.z)/25.0).length()
		var fall := maxf(0.0,1.0-dist)
		h = maxf(h,p.y*pow(fall,0.72))
	if h<0.1: return -0.5
	var fine := noise.get_noise_2d(x,z)
	var ridge := 1.0-absf(noise.get_noise_2d(x*2.3,z*2.3))
	return maxf(-0.5,h*(0.79+0.28*fine+0.20*ridge))

func mountains(parent: Node3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed=4108
	noise.frequency=0.065
	var step_size := 4.0 if OS.has_feature("mobile") else 2.0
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
	var mat := material("rock_wall_09",Color(0.68,0.70,0.72),0.19)
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	node.material_override=mat
	parent.add_child(node)

func roof_details(parent: Node3D, y: float, width: float, depth: float) -> void:
	var tile := material("volcanic_rock_tiles",Color(0.57,0.58,0.61),0.95)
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
