extends RefCounted
# Valoria scenery, terrain collision and castle architecture.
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
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if OS.has_feature("mobile") else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * tiling
	mat.albedo_texture = texture_for(asset,"albedo")
	var normal: Texture2D = null if OS.has_feature("mobile") else texture_for(asset,"normal")
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.24
	var rough: Texture2D = null if OS.has_feature("mobile") else texture_for(asset,"rough")
	if rough != null: mat.roughness_texture = rough
	materials[key] = mat
	return mat

func for_box(label: String, color: Color) -> StandardMaterial3D:
	if label == "BossMapFloor":
		return material("burned_ground_01",Color(0.85,0.80,0.76),0.24)
	if label in ["Courtyard","TempleRoad","RoadTile"]:
		var floor_asset := "stone_tiles" if texture_for("stone_tiles","albedo") != null else "volcanic_rock_tiles"
		var paving := material(floor_asset,Color(0.84,0.86,0.89),0.16)
		paving.roughness_texture = null
		paving.roughness = 0.63
		paving.metallic_specular = 0.35
		paving.normal_scale = 0.08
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
	# Fade the outer rim into the actual valley elevation instead of floating above it.
	var edge := minf(150.0-absf(x),minf(z+188.0,-102.0-z))
	var join := smoothstep(0.0,9.0,edge)
	var corridor_edge := smoothstep(12.0,32.0,absf(x))
	return valley_height(x,z)-0.12+maxf(0.0,h*(0.86+0.18*detail+0.11*ridge))*join*corridor_edge

func mountains(parent: Node3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed=4108
	noise.frequency=0.065
	var step_size := 6.0 if OS.has_feature("mobile") else 2.0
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
			# Reserve a continuous walkable corridor through the mountain.
			if x < 12.0 and x+step_size > -12.0:
				continue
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
	var mat := material("rock_wall_09",Color(0.92,0.94,0.91),0.24)
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	node.material_override=mat
	parent.add_child(node)
	node.create_trimesh_collision()
	# Keep the grassy mountain corridor open to the sky.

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


# Fit imported meshes to a bounded world-space footprint; no collision or gameplay
# scripts are added by these decorative resources. Preserve original materials.
# Some decorative trees are baked into the imported Japanese house scene.
# Only filter vegetation in that asset, never the terrain or the temple.
var house_vegetation_materials: Dictionary = {}

func house_vegetation_name(value: String) -> bool:
	var clean := value.to_lower()
	for sep in ["-", ".", " ", "/", ":"]:
		clean = clean.replace(sep,"_")
	for part in clean.split("_",false):
		for word in ["tree","sakura","bonsai","foliage","leaves","leaf","bush","shrub","vegetation","branch","trunk","plant"]:
			if part.begins_with(word):
				return true
	return false

func house_green(c: Color) -> bool:
	return c.g > 0.08 and c.g > c.r * 1.18 and c.g > c.b * 1.12

func house_green_material(mat: Material) -> bool:
	if not mat is BaseMaterial3D:
		return false
	var standard := mat as BaseMaterial3D
	var key := standard.get_instance_id()
	if house_vegetation_materials.has(key):
		return bool(house_vegetation_materials[key])
	var green := house_green(standard.albedo_color)
	if not green and standard.albedo_texture != null:
		var image := standard.albedo_texture.get_image()
		if image != null and not image.is_empty():
			if not image.is_compressed() or image.decompress() == OK:
				var count := 0
				var green_count := 0
				for y in range(9):
					for x in range(9):
						var c := image.get_pixel(mini(image.get_width()-1,int((float(x)+0.5)*image.get_width()/9.0)),mini(image.get_height()-1,int((float(y)+0.5)*image.get_height()/9.0))) * standard.albedo_color
						if c.a < 0.2: continue
						count += 1
						if house_green(c): green_count += 1
				green = count > 0 and float(green_count)/float(count) >= 0.75
	house_vegetation_materials[key] = green
	return green

func hide_house_vegetation(model: Node3D, holder: Node3D, total: AABB) -> void:
	var invisible := StandardMaterial3D.new()
	invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	invisible.albedo_color = Color(0,0,0,0)
	invisible.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for item in model.find_children("*","MeshInstance3D",true,false):
		var part := item as MeshInstance3D
		if part.mesh == null: continue
		var named := house_vegetation_name(part.mesh.resource_name)
		var ancestor: Node = part
		while ancestor != null and ancestor != model:
			named = named or house_vegetation_name(str(ancestor.name))
			ancestor = ancestor.get_parent()
		if named:
			part.hide()
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			print("VALORIA REMOVED HOUSE TREE ",part.name)
			continue
		var bounds: AABB = (holder.global_transform.affine_inverse()*part.global_transform)*part.get_aabb()
		# Color fallback only for small, low, separate decorative meshes.
		var compact := bounds.size.x < total.size.x*0.65 and bounds.size.z < total.size.z*0.65 and bounds.size.y < total.size.y*0.70
		var low := bounds.end.y < total.position.y+total.size.y*0.78
		var hidden_count := 0
		for surface in range(part.mesh.get_surface_count()):
			var mat := part.get_active_material(surface)
			var surface_named := house_vegetation_name((part.mesh as ArrayMesh).surface_get_name(surface)) if part.mesh is ArrayMesh else false
			if mat != null:
				surface_named = surface_named or house_vegetation_name(mat.resource_name)
			if surface_named or (compact and low and house_green_material(mat)):
				part.set_surface_override_material(surface,invisible)
				hidden_count += 1
				print("VALORIA REMOVED HOUSE VEGETATION ",part.name," surface ",surface)
		if hidden_count == part.mesh.get_surface_count() and hidden_count > 0:
			part.hide()
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
		if OS.has_feature("mobile"):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	if file == "japanese_house.glb":
		hide_house_vegetation(model,holder,merged)
	pivot.scale = fitted
	pivot.position = -Vector3(merged.get_center().x,merged.position.y,merged.get_center().z)*fitted
	holder.position = pos
	holder.rotation.y = yaw
	return holder

func landscape_props(parent: Node3D) -> void:
	build_hill_castle(parent)
	for side in [-1.0,1.0]:
		build_mountain_waterfall(parent,float(side)*54.0,int(side))

# Sample the same triangles as the visible mountain, including mobile's coarser grid.
func mountain_surface(x: float, z: float, noise: FastNoiseLite) -> float:
	var step := 6.0 if OS.has_feature("mobile") else 2.0
	var end_x := -150.0+floorf(300.0/step)*step
	var end_z := -188.0+floorf(88.0/step)*step
	if x < -150.0 or x >= end_x or z < -188.0 or z >= end_z:
		return valley_height(x,z)
	var gx := (x+150.0)/step
	var gz := (z+188.0)/step
	var ix := floorf(gx)
	var iz := floorf(gz)
	var u := gx-ix
	var t := gz-iz
	var bx := -150.0+ix*step
	var bz := -188.0+iz*step
	var a := mountain_height(bx,bz,noise)
	var b := mountain_height(bx+step,bz,noise)
	var c := mountain_height(bx,bz+step,noise)
	var d := mountain_height(bx+step,bz+step,noise)
	if u+t<=1.0:
		return a+(b-a)*u+(c-a)*t
	return d+(c-d)*(1.0-u)+(b-d)*(1.0-t)

func waterfall_point(x: float,z: float,noise: FastNoiseLite) -> Vector3:
	# Small surface offset avoids z-fighting while remaining attached to rock.
	var y := maxf(mountain_surface(x,z,noise),valley_height(x,z))
	return Vector3(x,y+0.24,z)

func build_mountain_waterfall(parent: Node3D,x: float,side: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 4108
	noise.frequency = 0.065
	var peak_z := -150.0
	var peak_y := -INF
	for i in range(76):
		var z := -183.0+float(i)
		var h := mountain_surface(x,z,noise)
		if h>peak_y:
			peak_y=h
			peak_z=z
	# Independent falling water, placed in front of the mountain face.
	var fall_z := peak_z + 1.5
	var source := Vector3(x,peak_y+0.5,fall_z)
	var base := Vector3(x,valley_height(x,-99.0)+0.12,-99.0)
	var rows := 24 if OS.has_feature("mobile") else 64
	var columns := 4 if OS.has_feature("mobile") else 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var impacts := PackedFloat32Array()
	for row in range(rows+1):
		impacts.append(waterfall_impact_weight(source,base,float(row)/rows,noise))
	for row in range(rows):
		for col in range(columns):
			for offset in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
				var t := float(row+offset.y)/rows
				var u := float(col+offset.x)/columns
				var p := waterfall_sheet_point(source,base,t,u,noise)
				st.set_color(Color(impacts[row+offset.y],0.0,0.0,1.0))
				st.set_uv(Vector2(u,t))
				st.add_vertex(p)
	st.index()
	st.generate_normals()
	st.generate_tangents()
	var water := MeshInstance3D.new()
	water.name = "ValoriaMountainFall"+str(side)
	water.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/valoria_waterfall.gdshader")
	mat.set_shader_parameter("mobile_light",OS.has_feature("mobile"))
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.set_meta("source_point",source)
	water.set_meta("base_point",base)
	parent.add_child(water)
	var spring := waterfall_sheet_point(source,base,0.045,0.5,noise)
	add_waterfall_spray(parent,spring,"WaterfallSpringSpray"+str(side))
	# At most two additional emitters, on the strongest separated bends.
	var max_sprays := 1 if OS.has_feature("mobile") else 2
	var last_spray := -1.0
	var sprays := 0
	for i in range(3,rows-2):
		var t := float(i)/rows
		if t>0.16 and t<0.88 and impacts[i]>0.45 and t-last_spray>0.16 and sprays<max_sprays:
			add_waterfall_spray(parent,waterfall_sheet_point(source,base,t,0.5,noise),"WaterfallRockSpray"+str(side)+"_"+str(sprays))
			last_spray=t
			sprays+=1
	build_waterfall_runoff(parent,base,side)
	add_waterfall_spray(parent,Vector3(base.x,waterfall_ground_surface(base.x,base.z)+0.18,base.z),"WaterfallBaseSpray"+str(side))
	add_waterfall_mist(parent,Vector3(base.x,waterfall_ground_surface(base.x,base.z)+0.18,base.z))
	print("VALORIA WATERFALL ",side," vertical source=",source," base=",base)


# Use the same coordinates for the waterfall mesh and its whitewater emitters.
func waterfall_sheet_point(source: Vector3, base: Vector3, t: float, u: float, noise: FastNoiseLite) -> Vector3:
	var p := source.lerp(base,t)
	p.y = maxf(p.y,mountain_surface(p.x,p.z,noise)+0.35)
	p.x += (u-0.5)*lerpf(4.0,6.2,t)
	p.z += sin(u*PI)*0.7+sin(u*19.0+t*12.0)*0.12
	return p

func waterfall_impact_weight(source: Vector3, base: Vector3, t: float, noise: FastNoiseLite) -> float:
	var a := waterfall_sheet_point(source,base,maxf(0.0,t-0.035),0.5,noise)
	var b := waterfall_sheet_point(source,base,t,0.5,noise)
	var c := waterfall_sheet_point(source,base,minf(1.0,t+0.035),0.5,noise)
	var incoming := (b-a).normalized()
	var outgoing := (c-b).normalized()
	# Whitewater accumulates when the flow changes direction at a rock ledge.
	return smoothstep(0.10,0.62,(incoming-outgoing).length())*(1.0-smoothstep(0.90,1.0,t))*smoothstep(0.04,0.10,t)

func add_waterfall_spray(parent: Node3D, point: Vector3, label: String) -> void:
	var mobile := OS.has_feature("mobile")
	var spray := CPUParticles3D.new()
	spray.name = label
	spray.amount = 12 if mobile else 48
	spray.lifetime = 0.8
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(1.35,0.16,0.35)
	spray.direction = Vector3(0,0.75,0.65).normalized()
	spray.spread = 65.0
	spray.gravity = Vector3(0,-4.0,0)
	spray.initial_velocity_min = 1.1
	spray.initial_velocity_max = 3.1
	spray.scale_amount_min = 0.65
	spray.scale_amount_max = 1.45
	var quad := QuadMesh.new()
	quad.size = Vector2(0.24,0.24)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.98,0.99,1.0,0.9),Color(0.94,0.98,1.0,0.0)])
	var tex := GradientTexture2D.new()
	tex.width = 32
	tex.height = 32
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5,0.5)
	tex.fill_to = Vector2(1.0,0.5)
	mat.albedo_texture = tex
	quad.material = mat
	spray.mesh = quad
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(spray)
	spray.position = point+Vector3(0,0.12,0.4)
	spray.emitting = true


# Follow the actual walkable terrain triangles so the water does not float
# above the hillside or disappear inside the coarser Android terrain.
func waterfall_ground_surface(x: float, z: float) -> float:
	var step := 10.0 if OS.has_feature("mobile") else 5.0
	var bx := -300.0+floorf((x+300.0)/step)*step
	var bz := -480.0+floorf((z+480.0)/step)*step
	var u := (x-bx)/step
	var t := (z-bz)/step
	var a := valley_height(bx,bz)
	var b := valley_height(bx+step,bz)
	var c := valley_height(bx,bz+step)
	var d := valley_height(bx+step,bz+step)
	if u+t<=1.0:
		return a+(b-a)*u+(c-a)*t
	return d+(c-d)*(1.0-u)+(b-d)*(1.0-t)

func build_waterfall_runoff(parent: Node3D, base: Vector3, side: int) -> void:
	# Turn each cascade outward along the front foot of its own mountain.
	# The former forward-running strip is deliberately not generated.
	var mobile := OS.has_feature("mobile")
	var rows := 44 if mobile else 100
	var columns := 4 if mobile else 8
	var outward := float(side)
	var start_x := base.x-outward*2.6
	var end_x := outward*147.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(rows):
		for col in range(columns):
			for offset in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
				var t := float(row+offset.y)/rows
				var u := float(col+offset.x)/columns
				var x := lerpf(start_x,end_x,t)
				# Rounded bend at the impact; the rest hugs the mountain's
				# front rim (z about -102), never projecting into the plaza.
				var center_z := base.z+0.7-1.1*smoothstep(0.04,0.28,t)+0.55*sin(t*PI*2.0)-0.8*smoothstep(0.82,1.0,t)
				var width := lerpf(5.6,3.8,t)*(1.0-0.24*smoothstep(0.91,1.0,t))
				var z := center_z+(u-0.5)*width
				var y := waterfall_ground_surface(x,z)+0.18
				st.set_uv(Vector2(u,t))
				st.add_vertex(Vector3(x,y,z))
	st.index()
	st.generate_normals()
	st.generate_tangents()
	var runoff := MeshInstance3D.new()
	runoff.name = "ValoriaWaterRunoff"+str(side)
	runoff.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/valoria_waterfall.gdshader")
	mat.set_shader_parameter("mobile_light",mobile)
	mat.set_shader_parameter("river_surface",true)
	runoff.material_override = mat
	runoff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	runoff.set_meta("flow_start",Vector3(start_x,waterfall_ground_surface(start_x,base.z),base.z))
	runoff.set_meta("flow_end",Vector3(end_x,waterfall_ground_surface(end_x,base.z),base.z))
	parent.add_child(runoff)


func add_waterfall_mist(parent: Node3D, base: Vector3) -> void:
	var mist := CPUParticles3D.new()
	mist.name = "WaterfallImpactMist"
	mist.amount = 18 if OS.has_feature("mobile") else 100
	mist.lifetime = 1.8 if OS.has_feature("mobile") else 2.6
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(2.1,0.25,1.2)
	mist.direction = Vector3.UP
	mist.spread = 75.0
	mist.gravity = Vector3(0,-0.35,0)
	mist.initial_velocity_min = 0.8
	mist.initial_velocity_max = 3.4
	mist.scale_amount_min = 0.5
	mist.scale_amount_max = 1.5 if OS.has_feature("mobile") else 2.0
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0,2.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.8,0.9,1.0,0.25),Color(0.8,0.9,1.0,0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5,0.5)
	tex.fill_to = Vector2(1.0,0.5)
	mat.albedo_texture = tex
	quad.material = mat
	mist.mesh = quad
	parent.add_child(mist)
	mist.position = base + Vector3(0,0.4,0)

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

# Original modular temple: locally authored facade, illuminated shoji panels,
# curved hip roofs, exposed beams and metal trim. No old pagoda instance.
func solid_material(tint: Color, rough: float = 0.65, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metallic
	return m

func temple_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	lantern_piece(parent,pos,size,mat)

func temple_beam(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var delta := b-a
	if delta.length() < 0.001: return
	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = delta.length()
	mesh.radial_segments = 4 if OS.has_feature("mobile") else 6
	beam.mesh = mesh
	beam.material_override = mat
	parent.add_child(beam)
	beam.position = (a+b)*0.5
	beam.quaternion = Quaternion(Vector3.UP,delta.normalized())

func roof_point(side: int, s: float, t: float, width: float, depth: float, rise: float) -> Vector3:
	# Four joined roof slopes; upturned corners and concave roof pitch.
	var half_w := lerpf(width*0.5,width*0.22,t)
	var half_d := lerpf(depth*0.5,0.10,t)
	var curve := rise*pow(t,1.45)+0.55*pow(absf(s),5.0)*pow(1.0-t,3.0)
	match side:
		0: return Vector3(s*half_w,curve,half_d)
		1: return Vector3(half_w,curve,-s*half_d)
		2: return Vector3(-s*half_w,curve,-half_d)
		_: return Vector3(-half_w,curve,s*half_d)

func own_roof(parent: Node3D, y: float, width: float, depth: float, rise: float, tile: Material, edge: Material, ridge: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 8 if OS.has_feature("mobile") else 16
	var up := 4 if OS.has_feature("mobile") else 8
	var base := Vector3(0,y,0)
	for side in range(4):
		for i in range(along):
			var s0 := -1.0+2.0*float(i)/along
			var s1 := -1.0+2.0*float(i+1)/along
			for j in range(up):
				var t0 := float(j)/up
				var t1 := float(j+1)/up
				var a := base+roof_point(side,s0,t0,width,depth,rise)
				var b := base+roof_point(side,s1,t0,width,depth,rise)
				var c := base+roof_point(side,s0,t1,width,depth,rise)
				var d := base+roof_point(side,s1,t1,width,depth,rise)
				for point in [a,c,b,b,c,d]:
					surface.add_vertex(point)
		# Sculpted lip and golden outline follow each curved eave.
		for i in range(8):
			var s0 := -1.0+2.0*float(i)/8.0
			var s1 := -1.0+2.0*float(i+1)/8.0
			var a := base+roof_point(side,s0,0.0,width,depth,rise)
			var b := base+roof_point(side,s1,0.0,width,depth,rise)
			temple_beam(parent,a,b,0.105,edge)
			temple_beam(parent,a+Vector3(0,0.075,0),b+Vector3(0,0.075,0),0.035,ridge)
		for corner in [-1.0,1.0]:
			var a := base+roof_point(side,float(corner),0.0,width,depth,rise)
			var b := base+roof_point(side,float(corner),0.24,width,depth,rise)
			temple_beam(parent,a,b,0.105,edge)
	surface.index()
	surface.generate_normals()
	var shell := MeshInstance3D.new()
	shell.mesh = surface.commit()
	shell.material_override = tile
	parent.add_child(shell)
	temple_beam(parent,Vector3(-width*0.23,y+rise,0),Vector3(width*0.23,y+rise,0),0.14,edge)
	temple_beam(parent,Vector3(-width*0.23,y+rise+0.11,0),Vector3(width*0.23,y+rise+0.11,0),0.065,ridge)
	for side in [-1.0,1.0]:
		var sx: float = float(side)*width*0.23
		temple_beam(parent,Vector3(sx,y+rise,0),Vector3(sx+float(side)*0.32,y+rise+0.58,0),0.09,ridge)

func shoji_panel(parent: Node3D, pos: Vector3, width: float, height: float, wood: Material, glow: Material) -> void:
	temple_box(parent,pos,Vector3(width+0.16,height+0.16,0.16),wood)
	temple_box(parent,pos+Vector3(0,0,0.10),Vector3(width,height,0.035),glow)
	for i in range(1,5):
		temple_box(parent,pos+Vector3(-width*0.5+width*float(i)/5.0,0,0.14),Vector3(0.045,height,0.045),wood)
	for i in range(1,4):
		temple_box(parent,pos+Vector3(0,-height*0.5+height*float(i)/4.0,0.14),Vector3(width,0.045,0.045),wood)

func build_own_temple(parent: Node3D) -> void:
	var temple := Node3D.new()
	temple.name = "ValoriaOwnTemple"
	parent.add_child(temple)
	temple.position = Vector3(0,1.1,-35.0)
	var red := material("medieval_wood",Color(0.62,0.19,0.14),0.36)
	var dark := material("medieval_wood",Color(0.24,0.16,0.12),0.42)
	var plaster := solid_material(Color("58413a"))
	var gold := solid_material(Color("b58a42"),0.38,0.62)
	var tile := material("grey_roof_01",Color(0.58,0.63,0.72),0.45)
	tile.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glow := solid_material(Color("f3b268"),0.8)
	glow.emission_enabled = true
	glow.emission = Color("ffae54")
	glow.emission_energy_multiplier = 0.65
	# Each level is built as a separate facade and roof, not a stretched imported building.
	for level in range(3):
		var width: float = [19.0,13.8,9.0][level]
		var depth: float = [10.0,7.6,5.4][level]
		var bottom: float = [0.0,5.0,8.9][level]
		var height: float = [4.5,3.25,2.7][level]
		var front := depth*0.5
		temple_box(temple,Vector3(0,bottom+height*0.5,-0.28),Vector3(width-0.4,height,depth-0.65),plaster)
		temple_box(temple,Vector3(0,bottom+0.16,0),Vector3(width+0.42,0.32,depth+0.35),dark)
		temple_box(temple,Vector3(0,bottom+height-0.16,0),Vector3(width+0.80,0.38,depth+0.65),red)
		temple_box(temple,Vector3(0,bottom+height+0.08,0),Vector3(width+1.1,0.16,depth+0.9),gold)
		for i in range(7):
			var x := -width*0.48+width*0.96*float(i)/6.0
			for side in [-1.0,1.0]:
				temple_box(temple,Vector3(x,bottom+height*0.5,float(side)*(front+0.04)),Vector3(0.30,height,0.30),red)
				temple_box(temple,Vector3(x,bottom+0.14,float(side)*(front+0.04)),Vector3(0.42,0.22,0.42),gold)
		for i in range(6):
			var x := -width*0.40+width*0.80*float(i)/5.0
			if level==0 and (i==2 or i==3): continue
			shoji_panel(temple,Vector3(x,bottom+height*0.55,front+0.02),width*0.125,height*0.55,dark,glow)
		for side in [-1.0,1.0]:
			for i in range(3):
				var z := -depth*0.34+depth*0.34*float(i)
				temple_box(temple,Vector3(float(side)*width*0.48,bottom+height*0.5,z),Vector3(0.32,height,0.32),red)
		own_roof(temple,bottom+height+0.20,width+3.0,depth+3.2,[2.3,1.8,1.55][level],tile,dark,gold)
	# Wide ceremonial entry, carved-looking lintel, twin doors and shoji transom.
	temple_box(temple,Vector3(0,1.72,5.08),Vector3(3.6,3.38,0.25),dark)
	for side in [-1.0,1.0]:
		var x: float = float(side)*1.65
		temple_box(temple,Vector3(x,1.9,5.26),Vector3(0.25,3.8,0.30),red)
		temple_box(temple,Vector3(float(side)*0.24,1.65,5.28),Vector3(0.12,0.40,0.10),gold)
	temple_box(temple,Vector3(0,3.65,5.27),Vector3(4.1,0.36,0.32),gold)
	shoji_panel(temple,Vector3(0,4.10,5.16),2.8,0.55,dark,glow)
	# Warm decorative eave brackets and gold bands, keeping the central NPC landing clear.
	for x in [-8.4,-5.6,-2.8,2.8,5.6,8.4]:
		temple_box(temple,Vector3(x,4.35,5.65),Vector3(0.5,0.25,1.12),red)
		temple_box(temple,Vector3(x,4.55,5.82),Vector3(0.70,0.13,1.2),gold)
	print("VALORIA CUSTOM TEMPLE BUILT")

# Real geometry and matching collision, using the same vertices for both.
# Flat plaza, shops and portal coordinates stay unchanged. The outskirts slope
# down gently into a valley instead of ending at the old square platform.
func valley_height(x: float, z: float) -> float:
	# Continue the high castle hill behind the playable boundary and merge
	# it smoothly into the distant grassy valley. The castle and road inside
	# the existing map retain their exact elevations.
	if z < -300.0:
		var blend := smoothstep(0.0,180.0,-300.0-z)
		return lerpf(valley_height(x,-300.0),-5.8,blend)
	var outer := maxf(absf(x)-44.0,maxf(z-86.0,-z-190.0))
	var fall := smoothstep(0.0,70.0,outer)
	var detail := sin(x*0.055)*cos(z*0.048)*0.45
	# Broad hillside, not an abrupt narrow strip. Keep the summit level
	# beneath the castle and use a gentle road to its existing entrance.
	var rise := 18.0*smoothstep(45.0,95.0,-z)
	rise += 30.0*smoothstep(95.0,205.0,-z)
	rise += 20.3*smoothstep(205.0,263.0,-z)
	var shoulder := lerpf(64.0,180.0,smoothstep(95.0,260.0,-z))
	var width := lerpf(16.0,36.0,smoothstep(190.0,250.0,-z))
	var road_weight := (1.0-smoothstep(width,shoulder,absf(x)))*smoothstep(40.0,50.0,-z)
	return lerpf(-5.8*fall + detail*fall*(1.0-fall),rise,road_weight)

func build_walkable_terrain(ground: StaticBody3D) -> void:
	var step := 10.0 if OS.has_feature("mobile") else 5.0
	var count_x := int(600.0/step)
	var count_z := int(780.0/step)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(count_z):
		for ix in range(count_x):
			var x := -300.0+float(ix)*step
			var z := -480.0+float(iz)*step
			var a := Vector3(x,valley_height(x,z),z)
			var b := Vector3(x+step,valley_height(x+step,z),z)
			var c := Vector3(x,valley_height(x,z+step),z+step)
			var d := Vector3(x+step,valley_height(x+step,z+step),z+step)
			for point in [a,b,c,b,d,c]:
				st.add_vertex(point)
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	var terrain := MeshInstance3D.new()
	terrain.name = "RealValleyMesh"
	terrain.mesh = mesh
	var grass := material("grass_ground",Color(0.90,1.0,0.78),0.65)
	grass.normal_scale = 0.24
	if OS.has_feature("mobile"):
		grass.normal_enabled = false
		grass.roughness_texture = null
	terrain.material_override = grass
	ground.add_child(terrain)
	var collision := CollisionShape3D.new()
	collision.name = "RealValleyCollision"
	collision.shape = mesh.create_trimesh_shape()
	ground.add_child(collision)
	# Distant ground is also rendered 3D geometry, not a photo; it only hides
	# the far horizon outside the playable server bounds.
	var apron := MeshInstance3D.new()
	apron.name = "DistantTerrain"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800.0,1800.0)
	apron.mesh = plane
	apron.material_override = grass
	apron.position.y = -5.86
	ground.add_child(apron)
	print("VALORIA WALKABLE TERRAIN: 598m playable, continuous 600x780m terrain with castle hill extension")

# Simple collision for major architectural pieces; decorative details are visual only.
func castle_block(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, solid: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	parent.add_child(node)
	node.position = pos
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		node.add_child(body)
		body.add_child(shape)
	return node

func castle_spire(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.12
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	parent.add_child(node)
	node.position = pos

func castle_tower(parent: Node3D, x: float, z: float, width: float, height: float, stone: Material) -> void:
	# Flat stone tower tops, without pointed roofs, gold spires or glowing windows.
	castle_block(parent,Vector3(x,height*0.5,z),Vector3(width,height,width),stone)
	castle_block(parent,Vector3(x,height+0.25,z),Vector3(width+0.65,0.5,width+0.65),stone,false)

func build_hill_castle(parent: Node3D) -> void:
	var castle := Node3D.new()
	castle.name = "HillCastle"
	parent.add_child(castle)
	# Beyond the mountain range, on the high end of the existing grassy road.
	castle.position = Vector3(0,68.5,-277)
	var stone := material("stone_block_wall",Color(0.93,0.93,0.96),0.38)
	var gold := solid_material(Color(0.78,0.51,0.17),0.42,0.35)
	var glow := solid_material(Color(1.0,0.66,0.24))
	glow.emission_enabled = true
	glow.emission = Color(1.0,0.55,0.12)
	glow.emission_energy_multiplier = 1.5
	var paving := material("stone_tiles",Color(0.87,0.87,0.89),0.24)
	if OS.has_feature("mobile"):
		stone.normal_enabled = false
		paving.normal_enabled = false
	# Deep foundation follows the site without altering the terrain mesh.
	castle_block(castle,Vector3(0,-15.0,-1),Vector3(52,30,30),stone)
	castle_block(castle,Vector3(0,0.1,-1),Vector3(52,0.2,30),paving)
	# The existing grassy terrain provides the approach; no obstructing stone ramp.
	# Front wall, open central arch, side walls and rear enclosure.
	for side in [-1.0,1.0]:
		var sign_x := float(side)
		castle_block(castle,Vector3(sign_x*14,5.5,12),Vector3(20,10.6,2.0),stone)
		castle_block(castle,Vector3(sign_x*24,5.5,-1),Vector3(2,10.6,26),stone)
		for depth in [-12.0,12.0]:
			castle_tower(castle,sign_x*23,float(depth),5.0,18.0 if float(depth)>0.0 else 15.0,stone)
		# Keep only the entrance arch and its warm lamps.
		castle_block(castle,Vector3(sign_x*4.2,4.4,12),Vector3(1.4,8.4,2.5),stone)
		castle_block(castle,Vector3(sign_x*4.2,4.4,13.35),Vector3(0.4,8.2,0.25),gold,false)
		castle_block(castle,Vector3(sign_x*6,2.8,13.2),Vector3(0.7,1.6,0.32),glow,false)
		if not OS.has_feature("mobile"):
			var light := OmniLight3D.new()
			light.light_color = Color(1.0,0.68,0.30)
			light.light_energy = 2.0
			light.omni_range = 9.0
			light.shadow_enabled = false
			castle.add_child(light)
			light.position = Vector3(sign_x*6,3.2,14)
	# Segmented arch frame with a clear opening for players.
	for i in range(9):
		var theta := PI*float(i)/8.0
		var arch := castle_block(castle,Vector3(cos(theta)*4.2,8.35+sin(theta)*3.2,12),Vector3(1.65,1.45,2.5),stone,false)
		arch.rotation.z = theta-PI*0.5
		var trim := castle_block(castle,Vector3(cos(theta)*4.2,8.35+sin(theta)*3.2,13.35),Vector3(1.65,0.33,0.25),gold,false)
		trim.rotation.z = theta-PI*0.5
	castle_block(castle,Vector3(0,12.2,12),Vector3(9,1.0,2),stone)
	castle_block(castle,Vector3(0,5.5,-14),Vector3(46,10.6,2),stone)
	# Central fantasy palace rises behind the open courtyard.
	for side in [-1.0,1.0]:
		castle_tower(castle,float(side)*7.5,-9.5,5.5,23.0,stone)
	castle_block(castle,Vector3(0,9.0,-9.5),Vector3(10,17.6,7.0),stone)
	castle_tower(castle,0,-10,7.5,31.0,stone)
	print("VALORIA: hill fantasy castle built at ",castle.position)

# Open-ended rock tunnel, following the existing grassy terrain.
func build_mountain_tunnel(parent: Node3D, rock: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 16
	var rows := 44
	for row in range(rows):
		for col in range(segments):
			for offset in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
				var z := -188.0+88.0*float(row+offset.y)/rows
				var angle := PI*float(col+offset.x)/segments
				var x := cos(angle)*15.0
				var y := valley_height(x,z)-0.4+sin(angle)*13.0
				st.add_vertex(Vector3(x,y,z))
	st.index()
	st.generate_normals()
	var tunnel := MeshInstance3D.new()
	tunnel.name = "ValoriaWalkableRockTunnel"
	tunnel.mesh = st.commit()
	tunnel.material_override = rock
	parent.add_child(tunnel)
	tunnel.create_trimesh_collision()
	# Warm lights at the entrances and along the passage, without blocking it.
	var glow := solid_material(Color("ffae54"))
	glow.emission_enabled = true
	glow.emission = Color("ff8b35")
	for z in [-102.0,-130.0,-158.0,-186.0]:
		for side in [-1.0,1.0]:
			var x := float(side)*9.0
			var base := Vector3(x,valley_height(x,float(z)),float(z))
			lantern_piece(parent,base+Vector3(0,0.8,0),Vector3(0.8,1.6,0.8),rock)
			lantern_piece(parent,base+Vector3(0,1.75,0),Vector3(0.45,0.35,0.45),glow)
			var light := OmniLight3D.new()
			light.light_color = Color("ffae54")
			light.light_energy = 1.8
			light.omni_range = 13.0
			light.shadow_enabled = false
			parent.add_child(light)
			light.position = base+Vector3(0,2.1,0)
