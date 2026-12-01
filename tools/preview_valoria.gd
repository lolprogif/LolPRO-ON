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
	if not world.city_sky_material is ShaderMaterial or not world.city_sky_material.get_shader_parameter("has_hdr"):
		push_error("Valoria HDRI did not load")
		quit(1)
		return
	if not is_instance_valid(world.get_node_or_null("ValoriaOwnTemple")):
		push_error("Original temple failed to build")
		quit(1)
		return
	for expected in ["ValoriaHouse"+str(-1)+"_0","ValoriaMountainFall"+str(-1)]:
		if not is_instance_valid(world.get_node_or_null(expected)):
			push_error("Missing imported visual: "+expected)
			quit(1)
			return
	for removed in ["CourtyardWall","GatePost","ValoriaMarket-1","ValoriaMarket1","ValoriaLake","ValoriaRiverChannel","ValoriaWaterfall","WaterfallFoam","ValoriaJapaneseShrine","Courtyard","TempleRoad","HallFloor","HallWall","HallColumn","HallCeiling","ToriiPillar","ToriiTopBeam","LanternStand"]:
		if is_instance_valid(world.get_node_or_null(removed)):
			push_error("Removed object still present: "+removed)
			quit(1)
			return
	for node in world.get_children():
		if str(node.name).begins_with("ValoriaSakura"):
			push_error("Tree still present: "+str(node.name))
			quit(1)
			return
		if str(node.name).begins_with("ValoriaStoneLantern"):
			push_error("Freestanding lantern still present: "+str(node.name))
			quit(1)
			return
	for side in [-1,1]:
		var fall: MeshInstance3D = world.get_node_or_null("ValoriaMountainFall"+str(side))
		if fall == null or fall.mesh == null or not fall.has_meta("base_point"):
			push_error("Missing fitted waterfall "+str(side))
			quit(1)
			return
		var top: Vector3 = fall.get_meta("source_point")
		var bottom: Vector3 = fall.get_meta("base_point")
		var ground_y: float = world.valoria_visual.valley_height(bottom.x,bottom.z)
		if top.y-bottom.y < 10.0 or absf(bottom.y-ground_y)>0.6:
			push_error("Waterfall does not reach valley "+str(side)+" "+str(top)+" "+str(bottom))
			quit(1)
			return
		print("VALORIA WATERFALL REACHES GROUND ",side," ",bottom)
		var stream: MeshInstance3D = world.get_node_or_null("ValoriaWaterRunoff"+str(side))
		if stream == null or stream.mesh == null or not stream.has_meta("flow_end"):
			push_error("Missing lateral mountain stream "+str(side))
			quit(1)
			return
		var stream_bounds: AABB = stream.mesh.get_aabb()
		var stream_end: Vector3 = stream.get_meta("flow_end")
		if stream_bounds.size.x < 70.0 or stream_bounds.size.z > 12.0 or float(side)*(stream_end.x-bottom.x) < 70.0:
			push_error("Runoff must follow the mountain outward, not the central field: "+str(stream_bounds))
			quit(1)
			return
		print("VALORIA LATERAL STREAM PASS ",side," ",stream_bounds)
	# Confirm the new ground is actually collidable below the former map edge.
	await physics_frame
	var terrain: StaticBody3D = world.get_node_or_null("ValoriaTerrain")
	if not is_instance_valid(terrain) or not is_instance_valid(terrain.get_node_or_null("RealValleyCollision")):
		push_error("Real terrain collision missing")
		quit(1)
		return
	var query := PhysicsRayQueryParameters3D.create(Vector3(125,10,115),Vector3(125,-9,115))
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.get("collider") != terrain or hit["position"].y > -1.0 or hit["position"].y < -8.0:
		push_error("Walkable valley raycast failed: "+str(hit))
		quit(1)
		return
	print("VALORIA VALLEY COLLISION PASS ",hit["position"])
	var grass_query := PhysicsRayQueryParameters3D.create(Vector3(7,5,8),Vector3(7,-2,8))
	var grass_hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(grass_query)
	if grass_hit.is_empty() or grass_hit.get("collider") != terrain:
		push_error("Grass plaza collision failed: "+str(grass_hit))
		quit(1)
		return
	print("VALORIA GRASS PLAZA PASS ",grass_hit["position"])
	# Sample a walkable route through the mountain corridor to the castle.
	var prior_y: float = world.valoria_visual.valley_height(0.0,-50.0)
	for i in range(1,41):
		var road_z := -50.0-float(i)*5.0
		var height: float = world.valoria_visual.valley_height(0.0,road_z)
		if absf(height-prior_y)>3.6:
			push_error("Castle approach too steep at "+str(road_z))
			quit(1)
			return
		var road_query := PhysicsRayQueryParameters3D.create(Vector3(0,height+3.0,road_z),Vector3(0,height-3.0,road_z))
		var road_hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(road_query)
		if road_hit.is_empty():
			push_error("Castle approach collision missing at "+str(road_z))
			quit(1)
			return
		prior_y=height
	print("VALORIA CASTLE APPROACH PASS")

	# Check that the rear of the hill has real geometry rather than a sky gap.
	var previous_height := 100.0
	for z in [-320.0,-350.0,-390.0,-430.0,-470.0]:
		var hill_query := PhysicsRayQueryParameters3D.create(Vector3(0,110,z),Vector3(0,-10,z))
		var hill_hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(hill_query)
		if hill_hit.is_empty() or hill_hit.get("collider") != terrain:
			push_error("Missing castle hillside at "+str(z))
			quit(1)
			return
		var y: float = hill_hit["position"].y
		if y > previous_height+0.1 or absf(y-world.valoria_visual.valley_height(0,z)) > 0.5:
			push_error("Castle hillside discontinuity at "+str(z)+" "+str(y))
			quit(1)
			return
		previous_height = y
	print("VALORIA CASTLE HILL CONTINUOUS PASS")
	world.player.position=Vector3(0,0.1,-2)
	world.player.rotation.y=PI
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current=true
	cam.fov=64.0
	root.size=Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://preview-valoria"))
	var shots := [[Vector3(0,3.0,6),Vector3(0,6.0,-34),"01-templo"],[Vector3(16,5,5),Vector3(0,6,-34),"02-praca"],[Vector3(125,4,115),Vector3(0,2,0),"03-vale-jogavel"],[Vector3(0,3,5),Vector3(0,2,70),"04-praca-verde-sem-bloco"],[Vector3(15,10,-72),Vector3(54,24,-141),"05-cachoeira-lateral"],[Vector3(125,28,-345),Vector3(0,48,-290),"06-morro-castelo-lateral"],[Vector3(0,55,-220),Vector3(0,76,-277),"07-entrada-castelo"]]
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
