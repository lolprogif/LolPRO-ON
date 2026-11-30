extends SceneTree
var stage: Node3D
var camera: Camera3D
var report: Array[String] = []

func _initialize() -> void:
	call_deferred("capture")

func bounds_of(node: Node3D) -> AABB:
	var result := AABB()
	var found := false
	for item in node.find_children("*","MeshInstance3D",true,false):
		var m := item as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree(): continue
		var box: AABB = (node.global_transform.affine_inverse()*m.global_transform)*m.get_aabb()
		result = result.merge(box) if found else box
		found = true
	return result

func piece(file: String, label: String, parent: Node3D) -> Node3D:
	var packed := load("res://"+file) as PackedScene
	if packed == null: return null
	var holder := Node3D.new()
	holder.name = label
	parent.add_child(holder)
	holder.add_child(packed.instantiate())
	for n in holder.find_children("*","AnimationPlayer",true,false):
		(n as AnimationPlayer).stop()
	for n in holder.find_children("*","Camera3D",true,false):
		(n as Camera3D).current = false
	for n in holder.find_children("*","Light3D",true,false):
		(n as Light3D).hide()
	report.append(label+" "+file+" bounds="+str(bounds_of(holder))+" skeletons="+str(holder.find_children("*","Skeleton3D",true,false).size()))
	print(report.back())
	return holder

func fit(node: Node3D, center: Vector3, size: Vector3, uniform: bool = true) -> bool:
	if node == null: return false
	var bb := bounds_of(node)
	if bb.size.length() < 0.001: return false
	var f := size / Vector3(maxf(bb.size.x,0.001),maxf(bb.size.y,0.001),maxf(bb.size.z,0.001))
	if uniform: f = Vector3.ONE*minf(f.x,minf(f.y,f.z))
	node.scale = f
	node.position = center-bb.get_center()*f
	report.append(str(node.name)+" fit="+str(f))
	return true

func light_at(p: Vector3, c: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = 12.0
	stage.add_child(l)
	l.position = p

func shot(name: String,p: Vector3,look: Vector3) -> bool:
	camera.position = p
	camera.look_at(look)
	for frame in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty(): return false
	var ok := img.save_png("res://preview-skin/"+name+".png")==OK
	print("SKIN CAPTURE ",name," ",ok)
	return ok

func capture() -> void:
	root.size = Vector2i(1280,900)
	stage = Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("262a32")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("dbe3f2")
	env.environment.ambient_light_energy = 0.8
	stage.add_child(env)
	light_at(Vector3(2,3,4),Color("ffe5c3"),2.6)
	light_at(Vector3(-3,2,2),Color("aecbff"),1.9)
	light_at(Vector3(0,3,-3),Color("e5ccff"),2.4)
	camera = Camera3D.new()
	camera.fov = 32.0
	stage.add_child(camera)
	camera.current = true
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20,20)
	floor.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("343943")
	fm.roughness = 0.85
	floor.material_override = fm
	stage.add_child(floor)
	floor.position.y = -0.03
	var bot := piece("assets/X Bot.fbx","XBotReference",stage)
	if bot == null: quit(1); return
	var bb := bounds_of(bot)
	if bb.size.y <= 0.01: quit(1); return
	var size := bb.size*(1.78/bb.size.y)
	fit(bot,Vector3(0,0.89,0),size)
	bot.hide()
	var assembly := Node3D.new()
	assembly.name = "SkinFitPrototype"
	stage.add_child(assembly)
	var body := piece("free_rigged_male_basemesh.glb","HumanFitGuide",assembly)
	if not fit(body,Vector3(0,0.89,0),Vector3(maxf(size.x,1.4),1.78,maxf(size.z,0.35))): quit(1); return
	body.hide()
	var clothes := piece("medieval_clothing_free.glb","Clothing",assembly)
	var coat := piece("black_leather_coat_3d_model.glb","LeatherCoat",assembly)
	if not fit(clothes,Vector3(0,0.82,0),Vector3(maxf(size.x,1.4),1.45,maxf(size.z,0.36)),false): quit(1); return
	if not fit(coat,Vector3(0,1.08,0),Vector3(maxf(size.x,1.4)*1.04,1.04,maxf(size.z,0.40)),false): quit(1); return
	var head := piece("male_head_textured.glb","Head",assembly)
	if not fit(head,Vector3(0,1.59,0),Vector3(0.25,0.30,0.26)): quit(1); return
	var hair := piece("free_male_fashion_hair_collection_01_lowpoly.glb","Hair",assembly)
	if hair != null:
		var items := hair.find_children("*","MeshInstance3D",true,false)
		var choice: MeshInstance3D
		var best := -1.0
		for item in items:
			var mi := item as MeshInstance3D
			if mi.mesh == null: continue
			var box := mi.get_aabb()
			var score := 1.0/(0.1+absf(box.size.y/maxf(box.size.x,0.001)-0.70))
			if score > best:
				choice = mi
				best = score
		for item in items:
			(item as MeshInstance3D).visible = item==choice
		if choice != null:
			report.append("Hair selected: "+str(choice.name))
			fit(hair,Vector3(0,1.69,0),Vector3(0.28,0.20,0.28))
	camera.current = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://preview-skin"))
	var ok := await shot("01-skin-frente",Vector3(0,1.0,4.0),Vector3(0,0.95,0))
	ok = (await shot("02-skin-costas",Vector3(0,1.0,-4.0),Vector3(0,0.95,0))) and ok
	assembly.hide()
	bot.show()
	ok = (await shot("03-xbot-original",Vector3(0,1.0,4.0),Vector3(0,0.95,0))) and ok
	var f := FileAccess.open("res://preview-skin/inspecao.txt",FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(report))
		f.close()
	quit(0 if ok else 1)
