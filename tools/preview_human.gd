extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("202735")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c8d0e3")
	env.environment.ambient_light_energy = 0.8
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40,-35,0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	stage.add_child(sun)
	var fill := OmniLight3D.new()
	fill.light_color = Color("ffd09b")
	fill.light_energy = 1.1
	fill.omni_range = 5.0
	stage.add_child(fill)
	fill.position = Vector3(-2,2,3)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8,8)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("343943")
	floor_mesh.material_override = floor_mat
	stage.add_child(floor_mesh)
	floor_mesh.position.y = -0.02
	var actor = load("res://characters/ValoriaHuman.tscn").instantiate()
	stage.add_child(actor)
	if actor.body == null or actor.outfit == null:
		push_error("Human body or outfit not assembled")
		quit(1)
		return
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	camera.fov = 37.0
	root.size = Vector2i(1000,850)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://preview-human"))
	for shot in [[Vector3(0,1.2,3.9),Vector3(0,0.95,0),"01-frente"],[Vector3(2.8,1.3,-2.8),Vector3(0,0.95,0),"02-costas"]]:
		camera.global_position = shot[0]
		camera.look_at(shot[1])
		for i in range(4):
			await process_frame
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img == null or img.is_empty() or img.save_png("res://preview-human/"+str(shot[2])+".png") != OK:
			quit(1)
			return
		print("HUMAN PREVIEW CAPTURED ",shot[2])
	quit(0)
