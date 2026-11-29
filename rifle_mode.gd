extends RefCounted
# Separate animation library; the original unarmed clips are never replaced.
const DIRECTIONS = ["forward","forward right","right","backward right","backward","backward left","left","forward left"]
const PACK = "res://assets/animations/rifle/"
var clip_cache: Dictionary = {}

func find_bot(node: Node3D) -> Node3D:
	if not is_instance_valid(node): return null
	if node.has_meta("bot_actor"): return node
	for child in node.get_children():
		if child is Node3D and child.has_meta("bot_actor"): return child
	return null

func is_equipped(bot: Node3D) -> bool:
	return is_instance_valid(bot) and bool(bot.get_meta("rifle_equipped",false))

func equip(world: Node3D, bot: Node3D, enabled: bool) -> void:
	var aps := bot.find_children("*","AnimationPlayer",true,false)
	var sks := bot.find_children("*","Skeleton3D",true,false)
	if aps.is_empty() or sks.is_empty(): return
	var ap: AnimationPlayer = aps[0]
	var sk: Skeleton3D = sks[0]
	bot.set_meta("rifle_equipped",enabled)
	bot.set_meta("rifle_aim_until",0)
	var visual := bot.get_node_or_null("RiflePreview") as Node3D
	if enabled:
		if not is_instance_valid(visual):
			visual = Node3D.new()
			visual.name = "RiflePreview"
			bot.add_child(visual)
			# Stylized in-game placeholder; the uploaded FBX contains no rifle mesh.
			world.add_gear_detail(visual,Vector3(0,0.035,0.12),Vector3(0.09,0.11,0.42),Color("303b46"))
			world.add_gear_detail(visual,Vector3(0,0.035,0.41),Vector3(0.045,0.045,0.24),Color("202831"))
			world.add_gear_detail(visual,Vector3(0,-0.055,0.08),Vector3(0.075,0.16,0.10),Color("303b46"))
			world.add_gear_detail(visual,Vector3(0,0.03,-0.20),Vector3(0.075,0.09,0.24),Color("444d55"))
			ap.mixer_applied.connect(update_visual.bind(bot,sk,visual))
		visual.show()
	else:
		if is_instance_valid(visual): visual.hide()
	# Switch straight to a valid pose, rather than blending from the FBX rest pose.
	var next_clip := "bot_external/BotIdle"
	if enabled and ensure_clip(world,ap,sk,"idle"):
		next_clip = "rifle/idle"
	if ap.has_animation(next_clip):
		ap.play(next_clip,0.0)
		ap.seek(0.0,true)
		ap.advance(0.0)
		sk.force_update_all_bone_transforms()

func request_aim(bot: Node3D) -> void:
	if is_equipped(bot): bot.set_meta("rifle_aim_until",Time.get_ticks_msec()+700)

func set_motion(bot: Node3D, body: Node3D, velocity: Vector3, sprint: bool, airborne: bool, vertical: float) -> void:
	if not is_equipped(bot): return
	var local := body.global_basis.inverse()*Vector3(velocity.x,0,velocity.z)
	var angle := atan2(local.x,local.z)
	var index := posmod(roundi(angle/(PI/4.0)),8)
	bot.set_meta("rifle_direction",DIRECTIONS[index])
	bot.set_meta("rifle_sprint",sprint)
	var was_airborne: bool = bool(bot.get_meta("rifle_airborne",false))
	if was_airborne and not airborne: bot.set_meta("rifle_land_until",Time.get_ticks_msec()+160)
	bot.set_meta("rifle_airborne",airborne)
	bot.set_meta("rifle_vertical",vertical)

func clip_name(bot: Node3D, state: String) -> String:
	var direction: String = str(bot.get_meta("rifle_direction","forward"))
	var aim: bool = Time.get_ticks_msec()<int(bot.get_meta("rifle_aim_until",0))
	match state:
		"Death": return "death from the front"
		"Jumping":
			var vertical: float = float(bot.get_meta("rifle_vertical",2.0))
			return "jump up" if vertical>1.4 else ("jump down" if vertical< -1.4 else "jump loop")
		"CrouchWalk": return "walk crouching "+direction
		"CrouchIdle": return "idle crouching aiming" if aim else "idle crouching"
		"Walking": return "walk "+direction
		"Running": return ("sprint " if bool(bot.get_meta("rifle_sprint",false)) else "run ")+direction
	if Time.get_ticks_msec()<int(bot.get_meta("rifle_land_until",0)): return "jump down"
	return "idle aiming" if aim else "idle"

func play(world: Node3D, bot: Node3D, state: String, rate: float) -> bool:
	var aps := bot.find_children("*","AnimationPlayer",true,false)
	var sks := bot.find_children("*","Skeleton3D",true,false)
	if aps.is_empty() or sks.is_empty(): return false
	var ap: AnimationPlayer = aps[0]
	var sk: Skeleton3D = sks[0]
	var name := clip_name(bot,state)
	var path := "rifle/"+name
	if not ensure_clip(world,ap,sk,name): return false
	if bool(bot.get_meta("bot_aim_held",false)):
		var upper_name := "idle crouching aiming" if state in ["CrouchIdle","CrouchWalk"] else "idle aiming"
		if ensure_clip(world,ap,sk,upper_name): bot.set_meta("rifle_upper_aim_clip","rifle/"+upper_name)
	ap.speed_scale = clampf(rate,0.55,1.10) if state in ["Running","Walking","CrouchWalk"] else 1.0
	if ap.assigned_animation != path:
		ap.play(path,0.12)
	elif not ap.is_playing() and ap.get_animation(path).loop_mode != Animation.LOOP_NONE:
		ap.play(path,0.12)
	return true

func ensure_clip(world: Node3D, ap: AnimationPlayer, sk: Skeleton3D, name: String) -> bool:
	var path := "rifle/"+name
	if not ap.has_animation_library("rifle"): ap.add_animation_library("rifle",AnimationLibrary.new())
	var lib := ap.get_animation_library("rifle")
	if not lib.has_animation(name):
		var anim: Animation = clip_cache.get(name)
		if anim == null:
			var source := PACK+name+".fbx"
			if not ResourceLoader.exists(source): return false
			var target_root := ap.get_node_or_null(ap.root_node)
			if target_root == null: return false
			anim = world.import_bot_clip(source,name,sk,target_root)
			if anim == null: return false
			anim.loop_mode = Animation.LOOP_NONE if name.begins_with("death") or name in ["jump up","jump down"] or name.contains("turn 90") else Animation.LOOP_LINEAR
			lib.add_animation(name,anim)
			world.remove_horizontal_motion(ap,path,name.begins_with("jump"))
			clip_cache[name] = anim
		else:
			lib.add_animation(name,anim)
	return true

func update_visual(bot: Node3D, sk: Skeleton3D, visual: Node3D) -> void:
	if not is_equipped(bot) or not is_instance_valid(visual): return
	var r := sk.find_bone("mixamorig_RightHand")
	var l := sk.find_bone("mixamorig_LeftHand")
	if r<0 or l<0: return
	var grip := sk.to_global(sk.get_bone_global_pose(r).origin)
	var support := sk.to_global(sk.get_bone_global_pose(l).origin)
	var forward := support-grip
	if forward.length_squared()<0.00001: return
	forward = forward.normalized()
	var side := Vector3.UP.cross(forward).normalized()
	if side.length_squared()<0.00001: return
	var up := forward.cross(side).normalized()
	visual.global_transform = Transform3D(Basis(side,up,forward),grip)
