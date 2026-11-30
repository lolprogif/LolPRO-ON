extends SceneTree

func _initialize():
	call_deferred("capture")

func capture():
	var world = load("res://World.tscn").instantiate()
	root.add_child(world)
	for i in range(3):
		await process_frame
	world.set_physics_process(false)
	for child in world.get_children():
		if child is CanvasLayer: child.hide()
		if child==world.net: child.set_process(false)
	world.apply_graphics(2)
	if not world.city_sky_material is PanoramaSkyMaterial:
		push_error("Valoria HDRI did not load")
		quit(1)
		return
	if world.valoria_visual.texture_for("stone_tiles","albedo") == null:
		push_error("New stone floor texture did not load")
		quit(1)
		return
	if not is_instance_valid(world.get_node_or_null("ValoriaOwnTemple")):
		push_error("Original temple failed to build")
		quit(1)
		return
	for expected in ["ValoriaHouse"+str(-1)+"_0","ValoriaSakura"+str(-1)+"_0","ValoriaMountainFall"+str(-1)]:
		if not is_instance_valid(world.get_node_or_null(expected)):
			push_error("Missing imported visual: "+expected)
			quit(1)
			return
	for removed in ["CourtyardWall","GatePost","ValoriaMarket-1","ValoriaMarket1","ValoriaLake","ValoriaRiverChannel","ValoriaWaterfall","WaterfallFoam","ValoriaJapaneseShrine"]:
		if is_instance_valid(world.get_node_or_null(removed)):
			push_error("Removed object still present: "+removed)
			quit(1)
			return
	world.player.position=Vector3(0,0.1,-2)
	world.player.rotation.y=PI
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current=true
	cam.fov=64.0
	root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://preview-valoria"))
	var shots := [[Vector3(0,3.0,6),Vector3(0,6.0,-34),"01-templo"],[Vector3(16,5,5),Vector3(0,6,-34),"02-praca"]]
	for shot in shots:
		cam.global_position=shot[0]
		cam.look_at(shot[1])
		for i in range(3):
			await process_frame
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img==null or img.is_empty(): quit(1); return
		if img.save_png("res://preview-valoria/"+str(shot[2])+".png")!=OK: quit(1); return
		print("VALORIA PREVIEW CAPTURED ",shot[2])
	quit(0)
