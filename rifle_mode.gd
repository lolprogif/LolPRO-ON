extends RefCounted
# Separate animation library; the original unarmed clips are never replaced.
const DIRECTIONS = ["forward","forward right","right","backward right","backward","backward left","left","forward left"]
const PACK = "res://assets/animations/rifle/"
const M4_PROP = "res://assets/weapons/M4ThirdPerson.glb"
var clip_cache: Dictionary = {}
const MAG_CAPACITY := 30
const RELOAD_MS := 1800
var ammo := MAG_CAPACITY
var reserve := 120
var reload_until := 0
var shot_until := 0

func reloading() -> bool:
	return reload_until > 0

func start_reload() -> bool:
	if reloading() or ammo >= MAG_CAPACITY or reserve <= 0: return false
	reload_until = Time.get_ticks_msec()+RELOAD_MS
	return true

func cancel_reload(bot: Node3D) -> void:
	reload_until = 0
	if is_instance_valid(bot):
		bot.set_meta("m4_reload_until",0)
		var prop := bot.get_node_or_null("RiflePreview/M4Model")
		if prop != null:
			for node in prop.find_children("*","AnimationPlayer",true,false):
				var ap := node as AnimationPlayer
				if ap.has_animation("RESET"): ap.play("RESET")
				else: ap.stop()

func finish_reload() -> void:
	if not reloading(): return
	var amount := mini(MAG_CAPACITY-ammo,reserve)
	ammo += amount
	reserve -= amount
	reload_until = 0

func consume_round() -> bool:
	if reloading() or ammo <= 0: return false
	ammo -= 1
	return true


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
			var prop = load(M4_PROP) if ResourceLoader.exists(M4_PROP) else null
			if prop is PackedScene:
				var rifle := prop.instantiate() as Node3D
				rifle.name = "M4Model"
				visual.add_child(rifle)
			else:
				push_warning("Modelo M4 não preparado; execute tools/extract_rifle_pack.py antes de importar.")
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
		if enabled and is_instance_valid(visual): update_visual(bot,sk,visual)

func play_prop_animation(bot: Node3D, clip_name: String, duration: float) -> bool:
	if not is_instance_valid(bot): return false
	var prop := bot.get_node_or_null("RiflePreview/M4Model")
	if prop == null: return false
	for node in prop.find_children("*","AnimationPlayer",true,false):
		var ap := node as AnimationPlayer
		for clip in ap.get_animation_list():
			if String(clip).to_lower().get_file() != clip_name.to_lower(): continue
			var anim := ap.get_animation(clip)
			ap.play(clip,0.0,anim.length/maxf(duration,0.05))
			ap.seek(0.0,true)
			return true
	return false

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
	# Use palm centers when the Mixamo finger bones exist, rather than wrist origins.
	var rm := sk.find_bone("mixamorig_RightHandMiddle1")
	var lm := sk.find_bone("mixamorig_LeftHandMiddle1")
	if rm >= 0: grip = grip.lerp(sk.to_global(sk.get_bone_global_pose(rm).origin),0.65)
	if lm >= 0: support = support.lerp(sk.to_global(sk.get_bone_global_pose(lm).origin),0.65)
	var palm_distance := grip.distance_to(support)
	var forward := support-grip
	if forward.length_squared()<0.00001: return
	forward = forward.normalized()
	var side := Vector3.UP.cross(forward).normalized()
	if side.length_squared()<0.00001: return
	var up := forward.cross(side).normalized()
	# Source model reference palms differ slightly in height. Align their axis.
	var source_forward := Vector3(-0.002,0.060,0.295).normalized()
	var source_side := Vector3.UP.cross(source_forward).normalized()
	var source_up := source_forward.cross(source_side).normalized()
	# Keep one stable visual scale rather than stretching the weapon on every gait frame.
	var fit := 0.9
	var basis := (Basis(side,up,forward)*Basis(source_side,source_up,source_forward).inverse()).scaled(Vector3.ONE*fit)
	var now := Time.get_ticks_msec()
	var recoil := clampf(float(int(bot.get_meta("m4_shot_until",0))-now)/120.0,0.0,1.0)
	var end := int(bot.get_meta("m4_reload_until",0))
	var phase := clampf(1.0-float(end-now)/float(RELOAD_MS),0.0,1.0) if end > now else 0.0
	var reload_blend := sin(phase*PI)
	basis = Basis(side,-0.18*reload_blend)*basis
	visual.global_transform = Transform3D(basis,grip+side*0.014+up*0.012-forward*0.012*recoil)
	var model := visual.get_node_or_null("M4Model")
	if model == null: return
	# If the original weapon-part animation exists, it owns the magazine and bolt transforms.
	if not model.find_children("*","AnimationPlayer",true,false).is_empty(): return
	var mags := model.find_children("*Mag1*","MeshInstance3D",true,false)
	if not mags.is_empty():
		var mag := mags[0] as Node3D
		if not mag.has_meta("m4_rest"): mag.set_meta("m4_rest",mag.position)
		var rest: Vector3 = mag.get_meta("m4_rest")
		mag.position = rest + Vector3(0,-0.16*reload_blend,0)
		mag.visible = not (phase>0.38 and phase<0.62)

