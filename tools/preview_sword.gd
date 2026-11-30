extends SceneTree

func _initialize():
	call_deferred("capture")

func capture():
	var world = load("res://World.tscn").instantiate()
	root.add_child(world)
	for i in range(8):
		await process_frame
	world.set_physics_process(false)
	for child in world.get_children():
		if child is CanvasLayer: child.hide()
		if child == world.net: child.set_process(false)
	var actor: Node3D = world.models.get("Avatar")
	if not is_instance_valid(actor): quit(1); return
	var ap: AnimationPlayer = actor.find_children("*","AnimationPlayer",true,false)[0]
	var sk: Skeleton3D = actor.find_children("*","Skeleton3D",true,false)[0]
	world.show_gear(world.player,{"gear":{"sword":1},"weapon":0})
	if not world.sword_equipped(actor): quit(1); return
	actor.show()
	world.player.position = Vector3(0,0.04,0)
	world.player.rotation.y = 0.0
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 37.0
	cam.global_position = actor.global_position + Vector3(-3.0,1.55,3.4)
	cam.look_at(actor.global_position+Vector3(0,0.86,0))
	root.size = Vector2i(1280,720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://preview"))
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var cases := [["01-agachado","BotSwordCrouchIdle",0.25],["02-andando-agachado","BotSwordCrouchWalk",0.45],["03-golpe-1","BotSwordStrike1",0.45],["04-golpe-3","BotSwordStrike3",0.45]]
	for item in cases:
		var clip := "bot_external/"+str(item[1])
		if not ap.has_animation(clip): quit(1); return
		ap.play(clip,0.0)
		ap.seek(ap.get_animation(clip).length*float(item[2]),true)
		ap.advance(0.0)
		sk.force_update_all_bone_transforms()
		for frame in range(3):
			await process_frame
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img == null or img.is_empty(): quit(1); return
		if img.save_png("res://preview/"+str(item[0])+".png") != OK: quit(1); return
		print("PREVIEW CAPTURED ", item[0])
	quit(0)
