extends Node3D
var free_combat := false
var click_moving := false
var auto_attack := false
var click_destination := Vector3.ZERO
var combat_target: Node3D
var selected_remote_id := ""
var target_marker: MeshInstance3D
var player := CharacterBody3D.new()
var pivot := Node3D.new()
var camera := Camera3D.new()
var models := {}
var brute_motion_paths := {}
var using_brute := false
var brute_attack_index := 0
var current := ""
var admin_animation_until: int = 0
var admin_run_percent: float = 100.0

func set_admin_run_percent(value: float) -> void:
	if is_finite(value) and value >= 0.0:
		admin_run_percent = value

var pitch := -0.25
var distance := 4.2
var jump_held := false
var jumping := false
const JUMP_GRAVITY := 10.0
const JUMP_SPEED := 4.0
const JUMP_DURATION := 2.0 * JUMP_SPEED / JUMP_GRAVITY
var yaw := 0.0
var net: Node
var touch_sensitivity := 50.0
var touch_dir := Vector2.ZERO
var touch_attack_active := false
var mouse_attack_active := false
const AIM_PITCH_LIMIT := 1.2
var last_attack_direction := Vector3.FORWARD

func camera_aim_direction() -> Vector3:
	return (Basis.from_euler(Vector3(pitch,yaw,0))*Vector3.FORWARD).normalized()

func update_attack_aim(bot: Node3D, held: bool, delta: float) -> void:
	if not is_instance_valid(bot): return
	var weight: float = float(bot.get_meta("bot_aim_weight",0.0))
	var aim_pitch: float = float(bot.get_meta("bot_aim_pitch",0.0))
	if held:
		last_attack_direction = camera_aim_direction()
		aim_pitch = pitch
		weight = 1.0
	else:
		aim_pitch = move_toward(aim_pitch,0.0,delta*5.0)
		weight = move_toward(weight,0.0,delta*8.0)
		if bool(bot.get_meta("bot_aim_held",false)) and rifle_mode.is_equipped(bot): bot.set_meta("rifle_aim_until",0)
	bot.set_meta("bot_aim_pitch",aim_pitch)
	bot.set_meta("bot_aim_weight",weight)
	bot.set_meta("bot_aim_held",held)


func begin_touch_attack() -> void:
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	if get_viewport().gui_get_focus_owner() is LineEdit: return
	# Sword keeps movement-owned facing; guns and fists keep camera aim.
	if not sword_equipped(models.get("Avatar")): player.rotation.y = yaw+PI
	touch_attack_active = true
	update_attack_aim(models.get("Avatar"),true,0.0)
	click_moving = false
	auto_attack = false
	attack(true,true) # A quick tap still starts a single combo.

func aim_touch_attack(relative: Vector2) -> void:
	if not touch_attack_active: return
	rotate_camera_drag(relative,touch_sensitivity/50.0)
	update_attack_aim(models.get("Avatar"),true,0.0)

func end_touch_attack() -> void:
	touch_attack_active = false
# A click is committed only on release, after excluding a camera drag.
const CAMERA_DRAG_THRESHOLD := 8.0
var camera_mouse_pending := false
var camera_mouse_dragging := false
var camera_mouse_origin := Vector2.ZERO
var touch_run := false
var crouching := false

func toggle_crouch():
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	crouching = not crouching

var touch_jump := false
var attack_anim_until: int = 0
var damage_anim_until: int = 0
var attack_cooldown := 0.0
var bot_combo_serial: int = 0
var rifle_mode = preload("res://rifle_mode.gd").new()
var rifle_crosshair_on_target: bool = false
const RIFLE_RANGE := 60.0
const RIFLE_AIM_ASSIST_DOT := 0.985
var portal_guard: Node3D
var boss_return_guard: Node3D
var ammo_shop_guard: Node3D
var portal_dialog: ConfirmationDialog
var current_map: String = "valoria"
var zombie_arena: Node3D
const BOSS_CENTER := Vector3(1000,0,1000)
const BOSS_HALF := 250.0
var valoria_visual = preload("res://valoria_visual.gd").new()
var city_sky_material: ShaderMaterial
var default_sky_material: ProceduralSkyMaterial
var graphics_environment: Environment
var graphics_sun: DirectionalLight3D
var graphics_quality: int = 1
var spell_system: Node
func _ready():
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.19,0.43,0.72)
	sky_mat.sky_horizon_color = Color(0.77,0.85,0.91)
	sky.sky_material = sky_mat
	default_sky_material = sky_mat
	city_sky_material = ShaderMaterial.new()
	city_sky_material.shader = preload("res://assets/valoria_sky.gdshader")
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.72,0.82,0.91)
	env.environment.fog_density = 0.003
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-35,0)
	sun.shadow_enabled = not OS.has_feature("mobile")
	add_child(sun)
	graphics_environment = env.environment
	graphics_sun = sun
	var graphics_config := ConfigFile.new()
	graphics_config.load("user://graphics.cfg")
	apply_graphics(int(graphics_config.get_value("graphics","quality",1 if OS.has_feature("mobile") else 2)))
	var ground := StaticBody3D.new()
	add_child(ground)
	create_valoria()
	create_boss_map()
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200,200)
	mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.38,0.49,0.27)
	var noise := NoiseTexture2D.new()
	noise.width = 512
	noise.height = 512
	noise.seamless = true
	var grass_noise := FastNoiseLite.new()
	grass_noise.frequency = 0.12
	noise.noise = grass_noise
	var grass_colors := Gradient.new()
	grass_colors.colors = PackedColorArray([Color(0.35,0.43,0.22),Color(0.86,0.91,0.65)])
	noise.color_ramp = grass_colors
	mat.roughness = 0.95
	mat.albedo_texture = noise
	mat.uv1_scale = Vector3(90,90,90)
	mesh.material_override = valoria_visual.material("grass_ground",Color(0.85,0.87,0.79),0.28) if valoria_visual.texture_for("grass_ground","albedo") != null else mat
	ground.add_child(mesh)
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200,1,200)
	floor_shape.shape = box
	floor_shape.position.y = -0.5
	ground.add_child(floor_shape)
	add_child(player)
	spell_system = preload("res://spell_system.gd").new()
	spell_system.name = "SpellSystem"
	add_child(spell_system)
	player.position.y = 0.65
	if get_tree().has_meta("online_token") and get_tree().has_meta("saved_world_position"):
		var saved: Array = get_tree().get_meta("saved_world_position")
		if saved.size() == 3:
			player.position = Vector3(float(saved[0]),float(saved[1]),float(saved[2]))
			player.rotation.y = float(get_tree().get_meta("saved_world_angle",0.0))
		get_tree().remove_meta("saved_world_position")
	player.floor_snap_length = 0.45
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.35
	col.shape = capsule
	col.position.y = 0.9
	player.add_child(col)
	if player.position.x > 700.0 and player.position.z > 700.0:
		current_map = "bosses"
	apply_map_atmosphere()
	# Single playable character for the clean rebuild: X Bot.
	var avatar_id := "xbot"
	var xbot_path := "res://assets/X Bot.fbx"
	var xbot_scene = load(xbot_path)
	if xbot_scene is PackedScene:
		var xbot_model: Node3D = xbot_scene.instantiate() as Node3D
		if xbot_model != null:
			xbot_model.hide()
			player.add_child(xbot_model)
			models["Avatar"] = xbot_model
			setup_bot_external_animations(xbot_model)
			using_brute = false
	else:
		push_error("X Bot não foi importado pelo Godot: " + xbot_path)
	if models.is_empty():
		push_error("Nenhum modelo FBX importado")
	add_child(pivot)
	pivot.add_child(camera)
	target_marker = MeshInstance3D.new()
	target_marker.name = "SelectedPlayerMarker"
	var marker_mesh := TorusMesh.new()
	marker_mesh.inner_radius = 0.52
	marker_mesh.outer_radius = 0.68
	target_marker.mesh = marker_mesh
	# TorusMesh already lies in the XZ plane. Rotate around Y only.
	target_marker.rotation = Vector3.ZERO
	target_marker.position.y = 0.045
	var marker_material := StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_material.albedo_color = Color(1.0,0.08,0.08,0.5)
	marker_material.emission_enabled = false
	marker_material.emission = Color(1.0,0.02,0.02)
	target_marker.material_override = marker_material
	# Moving bright arcs make rotation visible even on a circular ring.
	var sweep := ImmediateMesh.new()
	sweep.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for arc in range(3):
		for step in range(12):
			var a: float = float(arc) * TAU / 3.0 + float(step) * 0.055
			var b: float = a + 0.055
			var p0 := Vector3(cos(a)*0.54,0.105,sin(a)*0.54)
			var p1 := Vector3(cos(a)*0.68,0.105,sin(a)*0.68)
			var p2 := Vector3(cos(b)*0.68,0.105,sin(b)*0.68)
			var p3 := Vector3(cos(b)*0.54,0.105,sin(b)*0.54)
			for vertex in [p0,p1,p2,p0,p2,p3]:
				sweep.surface_add_vertex(vertex)
	sweep.surface_end()
	var sweep_node := MeshInstance3D.new()
	sweep_node.mesh = sweep
	var sweep_mat := StandardMaterial3D.new()
	sweep_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sweep_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sweep_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sweep_mat.albedo_color = Color(1.0,0.55,0.35,0.5)
	sweep_node.material_override = sweep_mat
	target_marker.add_child(sweep_node)
	target_marker.visible = false
	add_child(target_marker)
	camera.current = true
	camera.position.z = distance
	var ui = preload("res://hud.gd").new()
	ui.world = self
	add_child(ui)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	animate("Idle")
	net = preload("res://network.gd").new()
	net.world = self
	add_child(net)
func ensure_brute_motion(state: String) -> bool:
	if models.has(state):
		return true
	if not brute_motion_paths.has(state):
		return false
	# Mantém o Idle para retarget do pulo e libera a animação anterior.
	# Assim nunca ficam todos os FBX de movimento carregados ao mesmo tempo.
	for existing_state in models.keys().duplicate():
		if existing_state != "Idle" and existing_state != state:
			var previous: Node = models[existing_state]
			if is_instance_valid(previous):
				player.remove_child(previous)
				previous.queue_free()
			models.erase(existing_state)
	var motion_path := "res://assets/" + str(brute_motion_paths[state])
	var motion_scene = load(motion_path)
	if not motion_scene is PackedScene:
		push_warning("Animação não importada: " + motion_path)
		return false
	var motion_model := motion_scene.instantiate() as Node3D
	if motion_model == null:
		push_warning("Não foi possível instanciar a animação: " + motion_path)
		return false
	player.add_child(motion_model)
	motion_model.name = "Brute_" + state
	motion_model.visible = false
	models[state] = motion_model
	return true

# Importa caminhada e golpes GLB para o AnimationPlayer do Bot.
# Resolve bone names even when an exported GLB changes case or separators.
func normalize_bone_label(value: String) -> String:
	var label := value.to_lower().strip_edges()
	# GLB exporters commonly prefix bone names with a rig namespace.
	if ":" in label:
		label = label.get_slice(":", label.get_slice_count(":") - 1)
	for prefix in ["mixamorig", "armature", "root_"]:
		if label.begins_with(prefix):
			label = label.trim_prefix(prefix)
	return label.replace("_","").replace(".","").replace("-","").replace(" ","")

func find_compatible_bone(skeleton: Skeleton3D, source_name: String) -> int:
	var wanted := normalize_bone_label(source_name)
	for index in range(skeleton.get_bone_count()):
		if normalize_bone_label(String(skeleton.get_bone_name(index))) == wanted:
			return index
	# Unreal/65-bone source rig -> Mixamo and common humanoid target names.
	var aliases := {
		"root":["root","armature"],
		"pelvis":["hips","pelvis"],
		"spine01":["spine","spine1"],
		"spine02":["spine1","spine2"],
		"spine03":["spine2","spine3","chest"],
		"neck01":["neck"],
		"head":["head"],
		"claviclel":["leftshoulder","shoulderl","claviclel"],
		"clavicl er":["leftshoulder","shoulderl"],
		"upperarml":["leftarm","upperarml","leftupperarm"],
		"lowerarml":["leftforearm","forearml","leftlowerarm"],
		"handl":["lefthand","handl"],
		"clavicler":["rightshoulder","shoulderr","clavicler"],
		"upperarmr":["rightarm","upperarmr","rightupperarm"],
		"lowerarmr":["rightforearm","forearmr","rightlowerarm"],
		"handr":["righthand","handr"],
		"thighl":["leftupleg","thighl","leftthigh"],
		"calfl":["leftleg","calfl","leftlowerleg"],
		"footl":["leftfoot","footl"],
		"balll":["lefttoebase","lefttoe","balll"],
		"thighr":["rightupleg","thighr","rightthigh"],
		"calfr":["rightleg","calfr","rightlowerleg"],
		"footr":["rightfoot","footr"],
		"ballr":["righttoebase","righttoe","ballr"]
	}
	# Match source labels on the left and target labels on the right.
	var candidates: Array = aliases.get(wanted, [])
	for candidate_name in candidates:
		var candidate_normalized := normalize_bone_label(String(candidate_name))
		for index in range(skeleton.get_bone_count()):
			if normalize_bone_label(String(skeleton.get_bone_name(index))) == candidate_normalized:
				return index
	return -1

# Each strike owns a separate non-looping animation and a single impact.
# Keep the original source clip as an asset; omit the long final recovery.
# Use the native XBot idle pose for all missing channels. The external
# combo owns only upper body rotations, never bone length, scale or locomotion.
func split_sword_strikes(library: AnimationLibrary, source: Animation) -> void:
	var neutral := library.get_animation("BotIdle")
	var upper_tracks := ["spine","spine1","spine2","neck","head","rightshoulder","rightarm","rightforearm","leftshoulder","leftarm","leftforearm"]
	for index in range(SWORD_HIT_TIMES.size()):
		var begin: float = SWORD_CUTS[index]
		var finish: float = minf(SWORD_CUTS[index+1],source.length)
		if finish<=begin: continue
		var clip := Animation.new()
		clip.length = finish-begin
		clip.loop_mode = Animation.LOOP_NONE
		for track in range(source.get_track_count()):
			if source.track_get_type(track)!=Animation.TYPE_ROTATION_3D: continue
			var label := normalize_bone_label(String(source.track_get_path(track).get_concatenated_subnames()))
			if not label in upper_tracks: continue
			var copied := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(copied,source.track_get_path(track))
			clip.track_insert_key(copied,0.0,source.rotation_track_interpolate(track,begin))
			for key in range(source.track_get_key_count(track)):
				var time := source.track_get_key_time(track,key)
				if time>begin and time<finish:
					clip.track_insert_key(copied,time-begin,source.track_get_key_value(track,key))
			clip.track_insert_key(copied,clip.length,source.rotation_track_interpolate(track,finish))
		# Neutral position/scale tracks prevent partial-animation mixer from
		# stretching vertices when blending between rigs with different proportions.
		for track in range(neutral.get_track_count()):
			var kind := neutral.track_get_type(track)
			if kind not in [Animation.TYPE_POSITION_3D,Animation.TYPE_SCALE_3D,Animation.TYPE_ROTATION_3D]: continue
			if neutral.track_get_key_count(track)==0: continue
			var path := neutral.track_get_path(track)
			if clip.find_track(path,kind)>=0: continue
			var copied := clip.add_track(kind)
			clip.track_set_path(copied,path)
			var value: Variant = neutral.track_get_key_value(track,0)
			clip.track_insert_key(copied,0.0,value)
			clip.track_insert_key(copied,clip.length,value)
		library.add_animation("BotSwordStrike"+str(index+1),clip)

# Trim only the unarmed animation; retain the exact sampled boundary on
# every bone so there is no sudden pose jump from deleting the tail keys.
func trim_punch_recovery(clip: Animation) -> void:
	if clip.length<=PUNCH_ACTIVE_END: return
	for track in range(clip.get_track_count()):
		var type := clip.track_get_type(track)
		var boundary: Variant
		match type:
			Animation.TYPE_ROTATION_3D: boundary = clip.rotation_track_interpolate(track,PUNCH_ACTIVE_END)
			Animation.TYPE_POSITION_3D: boundary = clip.position_track_interpolate(track,PUNCH_ACTIVE_END)
			Animation.TYPE_SCALE_3D: boundary = clip.scale_track_interpolate(track,PUNCH_ACTIVE_END)
			_: continue
		for key in range(clip.track_get_key_count(track)-1,-1,-1):
			if clip.track_get_key_time(track,key)>=PUNCH_ACTIVE_END:
				clip.track_remove_key(track,key)
		clip.track_insert_key(track,PUNCH_ACTIVE_END,boundary)
	clip.length = PUNCH_ACTIVE_END

func setup_bot_external_animations(actor_override: Node3D = null):
	var actor: Node3D = actor_override if is_instance_valid(actor_override) else (models.get("Avatar") as Node3D)
	if not is_instance_valid(actor): return
	actor.hide()
	actor.set_meta("bot_pose_ready",false)
	var target_players := actor.find_children("*", "AnimationPlayer", true, false)
	var target_skeletons := actor.find_children("*", "Skeleton3D", true, false)
	if target_skeletons.is_empty():
		push_warning("Bot sem Skeleton3D")
		return
	var target_ap: AnimationPlayer
	if target_players.is_empty():
		target_ap = AnimationPlayer.new()
		target_ap.name = "BotAnimationPlayer"
		actor.add_child(target_ap)
		target_ap.root_node = NodePath("..")
	else:
		target_ap = target_players[0]
	target_ap.stop()
	for old_library in target_ap.get_animation_library_list():
		target_ap.remove_animation_library(old_library)
	var target_skeleton: Skeleton3D = target_skeletons[0]
	var target_root: Node = target_ap.get_node_or_null(target_ap.root_node)
	if target_root == null: target_root = actor
	var library := AnimationLibrary.new()
	var imported := 0
	var sources := {"BotIdle":"res://assets/animations/agent/Idle.fbx", "BotWalk":"res://assets/animations/agent/Walking.fbx", "BotRun":"res://assets/animations/agent/Running.fbx", "BotJabCross":"res://assets/animations/agent/Jab Cross.fbx", "BotJump":"res://assets/animations/agent/Jump.fbx.fbx", "BotCrouchIdle":"res://assets/animations/agent/Crouch Idle.fbx", "BotCrouchWalk":"res://assets/animations/agent/Crouched Walking.fbx"}
	sources["BotSwordIdle"] = "res://assets/animations/sword_pack/sword and shield idle.fbx"
	sources["BotSwordWalk"] = "res://assets/animations/sword_pack/sword and shield walk.fbx"
	sources["BotSwordRun"] = "res://assets/animations/sword_pack/sword and shield run.fbx"
	sources["BotSwordJump"] = "res://assets/animations/sword_pack/sword and shield jump.fbx"
	sources["BotSwordCrouchIdle"] = "res://assets/animations/sword_pack/sword and shield crouch idle.fbx"
	sources["BotSwordStrike1"] = "res://assets/animations/sword_pack/sword and shield slash.fbx"
	sources["BotSwordStrike3"] = "res://assets/animations/sword_pack/sword and shield slash (3).fbx"
	for clip_name in sources:
		var transferred: Animation = import_bot_clip(str(sources[clip_name]),str(clip_name),target_skeleton,target_root)
		if clip_name == "BotJump" and transferred == null:
			push_warning("Novo pulo indisponível; usando Running Jump de reserva.")
			transferred = import_bot_clip("res://assets/animations/agent/Running Jump.fbx","BotJump",target_skeleton,target_root)
		if transferred != null:
			if clip_name=="BotJabCross": trim_punch_recovery(transferred)
			library.add_animation(clip_name,transferred)
			imported += 1
	if library.has_animation("BotCrouchWalk") and library.has_animation("BotSwordCrouchIdle"):
		library.add_animation("BotSwordCrouchWalk",build_sword_crouch_walk(library.get_animation("BotCrouchWalk"),library.get_animation("BotSwordCrouchIdle")))
	if imported > 0:
		if target_ap.has_animation_library("bot_external"): target_ap.remove_animation_library("bot_external")
		target_ap.add_animation_library("bot_external", library)
		# A movimentação do personagem é controlada pela física. Remove o deslocamento
		# horizontal embutido nos FBX, mantendo o balanço vertical natural do corpo.
		for locomotion_clip in ["BotIdle", "BotWalk", "BotRun", "BotJabCross", "BotCrouchIdle", "BotCrouchWalk", "BotSwordCombo"]:
			remove_horizontal_motion(target_ap, "bot_external/" + locomotion_clip, false)
		remove_horizontal_motion(target_ap, "bot_external/BotJump", true)
		for sword_clip in ["BotSwordIdle","BotSwordWalk","BotSwordRun","BotSwordJump","BotSwordCrouchIdle","BotSwordCrouchWalk","BotSwordStrike1","BotSwordStrike3"]:
			remove_horizontal_motion(target_ap, "bot_external/" + sword_clip, sword_clip == "BotSwordJump")
		actor.set_meta("bot_actor",true)
		setup_bot_gait_layer(actor, target_ap, target_skeleton)
		print("Animações X Bot carregadas: ", imported, "/", sources.size(), "; ", library.get_animation_list())
		if target_ap.has_animation("bot_external/BotIdle"):
			target_ap.play("bot_external/BotIdle", 0.0)
			target_ap.seek(0.0, true)
			target_ap.advance(0.0)
			target_skeleton.force_update_all_bone_transforms()
			actor.set_meta("bot_pose_ready", true)
			reveal_bot_after_pose(actor,target_ap,target_skeleton)
		# Startup pose is applied before the mesh becomes visible.
		if actor == models.get("Avatar"):
			current = ""
			animate("Idle")
	else:
		push_warning("Nenhuma trilha compatível encontrada nas animações FBX do X Bot")


# Keep the mesh hidden until the skeleton and render-side skin have had time to update.
func reveal_bot_after_pose(actor: Node3D, ap: AnimationPlayer, sk: Skeleton3D) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(actor) or not is_instance_valid(ap) or not is_instance_valid(sk): return
	if not actor.is_inside_tree() or not bool(actor.get_meta("bot_pose_ready",false)): return
	ap.advance(0.0)
	sk.force_update_all_bone_transforms()
	actor.show()

# The pack's crouching.fbx is a stand-up transition, not a walk cycle.
# Keep the proven continuous crouched leg cycle and the new sword guard above the hips.
func sword_crouch_leg_track(clip: Animation, track: int) -> bool:
	var bone := normalize_bone_label(String(clip.track_get_path(track).get_concatenated_subnames()))
	return bone in ["hips","leftupleg","leftleg","leftfoot","lefttoebase","lefttoeend","rightupleg","rightleg","rightfoot","righttoebase","righttoeend"]

func build_sword_crouch_walk(gait: Animation, guard: Animation) -> Animation:
	var result := gait.duplicate(true) as Animation
	result.loop_mode = Animation.LOOP_LINEAR
	for track in range(result.get_track_count()-1,-1,-1):
		if not sword_crouch_leg_track(result,track):
			result.remove_track(track)
	for track in range(guard.get_track_count()):
		if sword_crouch_leg_track(guard,track) or guard.track_get_key_count(track)==0: continue
		var kind := guard.track_get_type(track)
		if kind not in [Animation.TYPE_ROTATION_3D,Animation.TYPE_POSITION_3D,Animation.TYPE_SCALE_3D]: continue
		var copied := result.add_track(kind)
		result.track_set_path(copied,guard.track_get_path(track))
		# Sample the guard at a stable frame; keep the weapon hand and arm pose.
		var value = guard.track_get_key_value(track,0)
		result.track_insert_key(copied,0.0,value)
		result.track_insert_key(copied,result.length,value)
	return result

func import_bot_clip(source_path: String, clip_name: String, target_skeleton: Skeleton3D, target_root: Node) -> Animation:
	var source_scene = load(source_path)
	if not source_scene is PackedScene: return null
	var source_root: Node = source_scene.instantiate()
	var source_players := source_root.find_children("*", "AnimationPlayer", true, false)
	var source_skeletons := source_root.find_children("*", "Skeleton3D", true, false)
	if source_players.is_empty() or source_skeletons.is_empty():
		push_warning("Clip GLB sem AnimationPlayer/Skeleton3D: " + source_path)
		source_root.free()
		return null
	var source_ap: AnimationPlayer = source_players[0]
	var source_skeleton: Skeleton3D = source_skeletons[0]
	# Mixamo FBX imports contain a generic "Take 001" plus the real
	# motion clip "mixamo_com". Always prefer the real motion clip.
	var source_clip: Animation = null
	var fallback_clip: Animation = null
	var fallback_key_count := -1
	for source_name in source_ap.get_animation_list():
		var clip_label := String(source_name).get_file().to_lower()
		if clip_label == "reset":
			continue
		var candidate: Animation = source_ap.get_animation(source_name)
		if clip_label == "mixamo_com":
			source_clip = candidate
			break
		var candidate_keys := 0
		for candidate_track in range(candidate.get_track_count()):
			candidate_keys += candidate.track_get_key_count(candidate_track)
		if candidate_keys > fallback_key_count:
			fallback_clip = candidate
			fallback_key_count = candidate_keys
	if source_clip == null:
		source_clip = fallback_clip
	if source_clip == null:
		push_warning("Nenhum clip de animação válido em " + source_path)
		source_root.free()
		return null
	print("X Bot: selecionado clip ", clip_name, " -> ", source_clip.resource_name, " (", source_clip.length, "s)")
	var transferred := Animation.new()
	transferred.length = source_clip.length
	var sword_pack_clip := source_path.begins_with("res://assets/animations/sword_pack/")
	transferred.loop_mode = Animation.LOOP_LINEAR if clip_name in ["BotIdle","BotWalk","BotRun","BotCrouchIdle","BotCrouchWalk","BotSwordIdle","BotSwordWalk","BotSwordRun","BotSwordCrouchIdle","BotSwordCrouchWalk"] else Animation.LOOP_NONE
	for track in range(source_clip.get_track_count()):
		var track_type := source_clip.track_get_type(track)
		if track_type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D]: continue
		if clip_name=="BotSwordCombo" and track_type!=Animation.TYPE_ROTATION_3D: continue
		var path: NodePath = source_clip.track_get_path(track)
		if path.get_subname_count() < 1: continue
		# Mixamo FBX bone paths may split "mixamorig:Hips" into NodePath subnames.
		# Resolve by normalized skeleton labels instead of exact raw find_bone().
		var source_bone_name := String(path.get_concatenated_subnames())
		var source_bone_index := find_compatible_bone(source_skeleton, source_bone_name)
		var target_bone_index := find_compatible_bone(target_skeleton, source_bone_name)
		if source_bone_index < 0 or target_bone_index < 0:
			continue
		var target_bone_name := String(target_skeleton.get_bone_name(target_bone_index))
		var source_rest: Transform3D = source_skeleton.get_bone_rest(source_bone_index)
		var target_rest: Transform3D = target_skeleton.get_bone_rest(target_bone_index)
		var rotation_correction: Basis = target_rest.basis * source_rest.basis.inverse()
		var new_track := transferred.add_track(track_type)
		transferred.track_set_path(new_track, NodePath(str(target_root.get_path_to(target_skeleton))+":"+target_bone_name))
		for key in range(source_clip.track_get_key_count(track)):
			var key_time := source_clip.track_get_key_time(track,key)
			var key_value = source_clip.track_get_key_value(track,key)
			if track_type == Animation.TYPE_ROTATION_3D:
				var source_rotation: Quaternion = key_value
				var delta_rotation := source_rest.basis.get_rotation_quaternion().inverse() * source_rotation
				# Suaviza levemente a inclinação e o recolhimento dos braços na corrida,
				# preservando a passada original e a animação de caminhada.
				var pose_weight := 1.0
				if clip_name == "BotRun":
					match normalize_bone_label(target_bone_name):
						"spine": pose_weight = 0.78
						"spine1": pose_weight = 0.82
						"spine2": pose_weight = 0.90
						"hips": pose_weight = 0.92
						"neck": pose_weight = 0.95
						"head": pose_weight = 0.96
						"leftshoulder", "rightshoulder": pose_weight = 0.94
						"leftarm", "rightarm": pose_weight = 0.92
						"leftforearm", "rightforearm": pose_weight = 0.96
				var softened_delta := Quaternion.IDENTITY.slerp(delta_rotation, pose_weight)
				var target_rotation := target_rest.basis.get_rotation_quaternion() * softened_delta
				if clip_name=="BotSwordCombo":
					var source_axes := source_skeleton.get_bone_global_rest(source_bone_index).basis.orthonormalized().get_rotation_quaternion()
					var target_axes := target_skeleton.get_bone_global_rest(target_bone_index).basis.orthonormalized().get_rotation_quaternion()
					var correction := target_axes.inverse()*source_axes
					target_rotation = target_rest.basis.get_rotation_quaternion()*correction*delta_rotation*correction.inverse()
				transferred.track_insert_key(new_track,key_time,target_rotation.normalized())
			elif track_type == Animation.TYPE_POSITION_3D:
				var source_position: Vector3 = key_value
				var delta_position := source_position - source_rest.origin
				if sword_pack_clip:
					if normalize_bone_label(target_bone_name) == "hips":
						delta_position *= target_rest.origin.length()/maxf(source_rest.origin.length(),0.001)
					else:
						delta_position = Vector3.ZERO
				transferred.track_insert_key(new_track,key_time,target_rest.origin + rotation_correction * delta_position)
			elif track_type == Animation.TYPE_SCALE_3D:
				var source_scale: Vector3 = key_value
				var source_rest_scale := source_rest.basis.get_scale()
				var target_rest_scale := target_rest.basis.get_scale()
				var ratio := Vector3(
					source_scale.x / maxf(absf(source_rest_scale.x),0.0001),
					source_scale.y / maxf(absf(source_rest_scale.y),0.0001),
					source_scale.z / maxf(absf(source_rest_scale.z),0.0001)
				)
				transferred.track_insert_key(new_track,key_time,target_rest_scale if sword_pack_clip else target_rest_scale * ratio)
	source_root.free()
	return transferred if transferred.get_track_count() > 0 else null

# Safe one-arm fallback while an external GLB clip is unavailable.
func play_bot_procedural_punch(actor: Node3D, use_right_arm: bool) -> void:
	if not is_instance_valid(actor):
		return
	for candidate in actor.find_children("*", "Skeleton3D", true, false):
		var sk := candidate as Skeleton3D
		var upper := -1
		var fore := -1
		for index in range(sk.get_bone_count()):
			var bone := normalize_bone_label(String(sk.get_bone_name(index)))
			if use_right_arm and bone in ["rightarm","upperarmr","rightupperarm","armr"]:
				upper = index
			elif not use_right_arm and bone in ["leftarm","upperarml","leftupperarm","arml"]:
				upper = index
			if use_right_arm and bone in ["rightforearm","lowerarmr","forearmr"]:
				fore = index
			elif not use_right_arm and bone in ["leftforearm","lowerarml","forearml"]:
				fore = index
		if upper >= 0 and fore >= 0:
			var tween := create_tween()
			tween.tween_method(apply_punch.bind(sk, upper, fore), 0.0, 1.0, 0.12)
			tween.tween_method(apply_punch.bind(sk, upper, fore), 1.0, 0.0, 0.20)
			tween.tween_callback(clear_punch.bind(sk, upper, fore))
			return

# Play the uploaded Jab/Cross clips directly, alternating hands on every hit.
func play_bot_punch(clip_short_name: String) -> bool:
	if not models.has("Avatar"): return false
	return play_bot_punch_on_actor(models["Avatar"],clip_short_name)

const SWORD_HIT_TIMES := [0.40,0.42,0.37]
const SWORD_CUTS := [0.0,0.72,1.43,2.12]
var sword_next_strike := 0
var sword_last_strike_ms := -10000
const PUNCH_SPEED := 1.25
const SWORD_ATTACK_SPEED := 2.208
const SWORD_AREA_RANGE := 2.4
const SWORD_AREA_DOT := 0.5 # 120 degree frontal arc
const SWORD_MONSTER_DAMAGE := 50
const SWORD_ACTIVE_STRIKES := [1,3]
# Each slash is independently committed; leave a small neutral recovery window.
const SWORD_STRIKE_GAP := 0.10
const SWORD_CHAIN_RESET_MS := 1800
const SWORD_WALK_NATIVE_SPEED := 1.62 # 1.7767m / 1.10s from the original FBX
const SWORD_CROUCH_MOVE_SPEED := 1.25
# The two impacts are at source times 0.40 and 0.67. The original
# 1.9667s clip then waits in guard; end as soon as the second retracts.
const PUNCH_ACTIVE_END := 0.84
const PUNCH_RETURN_BLEND := 0.12
const PUNCH_REACH_RATIO := 0.95

func play_bot_punch_on_actor(actor: Node3D, clip_short_name: String) -> bool:
	if not is_instance_valid(actor): return false
	var players := actor.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty(): return false
	var ap: AnimationPlayer = players[0]
	var clip_path := "bot_external/" + clip_short_name
	if not ap.has_animation(clip_path):
		for candidate in ap.get_animation_list():
			if String(candidate).get_file().to_lower() == clip_short_name.to_lower():
				clip_path = String(candidate)
				break
	if not ap.has_animation(clip_path):
		push_warning("Golpe do Bot não foi importado: " + clip_short_name)
		return false
	var clip: Animation = ap.get_animation(clip_path)
	clip.loop_mode = Animation.LOOP_NONE
	remove_horizontal_motion(ap, clip_path, false)
	if clip_short_name=="BotJabCross":
		# Avoid resetting the skeleton between locomotion and the attack.
		if ap.assigned_animation==clip_path: ap.stop(true)
		ap.speed_scale = PUNCH_SPEED
		ap.play(clip_path,0.09)
	elif clip_short_name.begins_with("BotSwordStrike"):
		if ap.assigned_animation==clip_path: ap.stop(true)
		ap.speed_scale = SWORD_ATTACK_SPEED
		ap.play(clip_path,0.07)
	else:
		ap.speed_scale = 1.0
		ap.stop()
		ap.play(clip_path,0.06)
	return true

# Retargetiza as reações GLB para os ossos compatíveis do personagem.
func ensure_damage_animations(actor: Node3D) -> AnimationPlayer:
	if not is_instance_valid(actor): return null
	var aps := actor.find_children("*", "AnimationPlayer", true, false)
	var skeletons := actor.find_children("*", "Skeleton3D", true, false)
	if aps.is_empty() or skeletons.is_empty(): return null
	var ap: AnimationPlayer = aps[0]
	if ap.has_animation("damage/Hit_Chest") and ap.has_animation("damage/Idle_Shield_Break"): return ap
	var skeleton: Skeleton3D = skeletons[0]
	var root: Node = ap.get_node_or_null(ap.root_node)
	if root == null: root = actor
	var library := AnimationLibrary.new()
	var sources := {"Hit_Chest":"res://assets/animations/agent/hit-chest.glb", "Idle_Shield_Break":"res://assets/animations/agent/shield-broken.glb", "Death":"res://assets/animations/agent/death.glb"}
	for clip_name in sources:
		var packed = load(sources[clip_name])
		if not packed is PackedScene: continue
		var source: Node = packed.instantiate()
		var source_aps := source.find_children("*", "AnimationPlayer", true, false)
		if source_aps.is_empty(): source.free(); continue
		var source_ap: AnimationPlayer = source_aps[0]
		var source_clip: Animation = null
		for source_name in source_ap.get_animation_list():
			if source_name != "RESET": source_clip = source_ap.get_animation(source_name); break
		if source_clip == null: source.free(); continue
		var copied := Animation.new()
		copied.length = source_clip.length
		copied.loop_mode = Animation.LOOP_NONE
		for track in range(source_clip.get_track_count()):
			var track_type := source_clip.track_get_type(track)
			if track_type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D]: continue
			var path: NodePath = source_clip.track_get_path(track)
			if path.get_subname_count() < 1: continue
			var source_bone_name := String(path.get_subname(path.get_subname_count()-1))
			var target_bone_index := find_compatible_bone(skeleton, source_bone_name)
			if target_bone_index < 0: continue
			var target_bone_name := String(skeleton.get_bone_name(target_bone_index))
			var new_track := copied.add_track(track_type)
			copied.track_set_path(new_track, NodePath(str(root.get_path_to(skeleton))+":"+target_bone_name))
			for key in range(source_clip.track_get_key_count(track)): copied.track_insert_key(new_track,source_clip.track_get_key_time(track,key),source_clip.track_get_key_value(track,key))
		if copied.get_track_count() > 0: library.add_animation(clip_name,copied)
		source.free()
	if library.get_animation_list().is_empty(): return null
	if ap.has_animation_library("damage"): ap.remove_animation_library("damage")
	ap.add_animation_library("damage",library)
	return ap

func play_death_animation(actor: Node3D):
	var bot: Node3D = rifle_mode.find_bot(actor)
	if is_instance_valid(bot) and rifle_mode.is_equipped(bot):
		rifle_mode.play(self,bot,"Death",1.0)

# The full Jab Cross remains untouched when standing. During a combo, the
# animation mixer applies the original upper-body attack first, then this layer
# samples the independent locomotion cycle for hips and legs only.
func setup_bot_gait_layer(actor: Node3D, ap: AnimationPlayer, sk: Skeleton3D) -> void:
	var clips := {}
	for name in ["BotIdle", "BotWalk", "BotRun", "BotJump", "BotCrouchIdle", "BotCrouchWalk", "BotSwordIdle", "BotSwordWalk", "BotSwordRun", "BotSwordJump", "BotSwordCrouchIdle", "BotSwordCrouchWalk"]:
		var path: String = "bot_external/" + str(name)
		if not ap.has_animation(path): continue
		var clip := ap.get_animation(path)
		var tracks: Array = []
		for t in range(clip.get_track_count()):
			var bone_name := String(clip.track_get_path(t).get_concatenated_subnames())
			var bone := normalize_bone_label(bone_name)
			if bone not in ["hips","leftupleg","leftleg","leftfoot","lefttoebase","lefttoeend","rightupleg","rightleg","rightfoot","righttoebase","righttoeend"]: continue
			var idx := find_compatible_bone(sk, bone_name)
			if idx >= 0 and clip.track_get_key_count(t) > 0:
				tracks.append([t,idx,clip.track_get_type(t)])
		clips[name] = {"animation":clip,"tracks":tracks}
	actor.set_meta("bot_gait_clips", clips)
	actor.set_meta("bot_gait_clip","BotRun")
	actor.set_meta("bot_gait_phase",0.0)
	actor.set_meta("bot_gait_weight",0.0)
	ap.mixer_applied.connect(apply_bot_gait_layer.bind(actor,ap,sk))
	ap.mixer_applied.connect(align_bot_attack_forward.bind(actor,ap,sk))
	ap.mixer_applied.connect(apply_sword_carry_pose.bind(actor,ap,sk))

func update_bot_gait(actor: Node3D, state: String, rate: float, delta: float) -> void:
	if not is_instance_valid(actor) or not actor.has_meta("bot_gait_clips"): return
	var clips: Dictionary = actor.get_meta("bot_gait_clips")
	var name: String = str({"Walking":"BotWalk","CrouchWalk":"BotCrouchWalk","CrouchIdle":"BotCrouchIdle","Running":"BotRun","Jumping":"BotJump"}.get(state,"BotIdle" if sword_equipped(actor) else ""))
	if sword_equipped(actor) and not name.is_empty():
		var armed_name := name.replace("Bot","BotSword")
		if clips.has(armed_name): name = armed_name
	var weight: float = float(actor.get_meta("bot_gait_weight",0.0))
	var previous: String = str(actor.get_meta("bot_gait_clip","BotRun"))
	var phase: float = float(actor.get_meta("bot_gait_phase",0.0))
	if not name.is_empty() and clips.has(name):
		var clip: Animation = clips[name]["animation"]
		var aps := actor.find_children("*","AnimationPlayer",true,false)
		if not aps.is_empty():
			var ap: AnimationPlayer = aps[0]
			if ap.current_animation == "bot_external/" + name and ap.is_playing():
				phase = ap.current_animation_position / maxf(clip.length,0.001)
			else:
				if previous != name and (name.ends_with("Jump") or previous.ends_with("Jump") or weight < 0.01):
					phase = 0.0
				phase += delta / JUMP_DURATION if name.ends_with("Jump") else delta * clampf(rate,0.55,1.90 if name.begins_with("BotSword") else 1.10) / maxf(clip.length,0.001)
		phase = clampf(phase,0.0,1.0) if name.ends_with("Jump") else fposmod(phase,1.0)
		actor.set_meta("bot_gait_clip",name)
		actor.set_meta("bot_gait_phase",phase)
		weight = move_toward(weight,1.0,delta*12.0)
	else:
		weight = move_toward(weight,0.0,delta*12.0)
	actor.set_meta("bot_gait_weight",weight)

func apply_bot_gait_layer(actor: Node3D, ap: AnimationPlayer, sk: Skeleton3D) -> void:
	var current_clip := String(ap.current_animation)
	var sword_strike := current_clip.begins_with("bot_external/BotSwordStrike")
	var sword_recovery := sword_equipped(actor) and current_clip.begins_with("bot_external/BotSword") and Time.get_ticks_msec()<int(actor.get_meta("sword_gait_return_until",0))
	if current_clip != "bot_external/BotJabCross" and not sword_strike and not sword_recovery: return
	var weight: float = float(actor.get_meta("bot_gait_weight",0.0))
	var clips: Dictionary = actor.get_meta("bot_gait_clips",{})
	var name: String = str(actor.get_meta("bot_gait_clip","BotRun"))
	if sword_strike or sword_recovery:
		# The hips and legs must stay on their continuous locomotion cycle,
		# including idle and crouch. A slash never gets to reset body height.
		if not name.begins_with("BotSword"): name = "BotSwordIdle"
		if sword_recovery and not sword_strike: name = current_clip.get_file()
		weight = 1.0
	if weight <= 0.001 or not clips.has(name): return
	var entry: Dictionary = clips[name]
	var clip: Animation = entry["animation"]
	var sample: float = clampf(float(actor.get_meta("bot_gait_phase",0.0))*clip.length,0.0,clip.length)
	for item in entry["tracks"]:
		var t: int = item[0]
		var bone: int = item[1]
		match int(item[2]):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bone,sk.get_bone_pose_rotation(bone).slerp(clip.rotation_track_interpolate(t,sample),weight))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bone,sk.get_bone_pose_position(bone).lerp(clip.position_track_interpolate(t,sample),weight))
			Animation.TYPE_SCALE_3D:
				sk.set_bone_pose_scale(bone,sk.get_bone_pose_scale(bone).lerp(clip.scale_track_interpolate(t,sample),weight))

# Forward is the same +Z direction used by the player movement and network rotation.
# Apply after the gait layer so an airborne hip pose cannot turn the punches sideways.
func bot_attack_forward(actor: Node3D, sk: Skeleton3D) -> Vector3:
	var facing: Node3D = actor.get_parent() as Node3D
	if not is_instance_valid(facing): facing = actor
	return (sk.global_basis.inverse() * facing.global_basis.z).normalized()

func bot_attack_flat(v: Vector3, up: Vector3) -> Vector3:
	return v - up * v.dot(up)

func bot_rotate_pose_yaw(sk: Skeleton3D, bone: int, from: Vector3, toward: Vector3, up: Vector3, weight: float) -> void:
	if bone < 0 or weight <= 0.001: return
	var a := bot_attack_flat(from,up)
	var b := bot_attack_flat(toward,up)
	if a.length_squared() < 0.000001 or b.length_squared() < 0.000001: return
	var angle := a.normalized().signed_angle_to(b.normalized(),up)
	var pose := sk.get_bone_global_pose(bone)
	pose.basis = Basis(up,angle*weight) * pose.basis
	sk.set_bone_global_pose(bone,pose)

# Straighten the elbow within the original arm's length, never scale bones.
func extend_bot_punch(sk: Skeleton3D, upper: int, fore: int, hand: int, weight: float) -> void:
	if fore<0 or hand<0: return
	var shoulder := sk.get_bone_global_pose(upper).origin
	var elbow := sk.get_bone_global_pose(fore).origin
	var wrist := sk.get_bone_global_pose(hand).origin
	var a := elbow-shoulder
	var b := wrist-elbow
	var upper_len := a.length()
	var lower_len := b.length()
	if upper_len<0.0001 or lower_len<0.0001: return
	var full := upper_len+lower_len
	if (wrist-shoulder).length()>=full*PUNCH_REACH_RATIO: return
	var axis := a/upper_len
	var bend := b-axis*b.dot(axis)
	if bend.length_squared()<0.0000001: return
	var desired_length := full*PUNCH_REACH_RATIO
	var cos_angle := clampf((desired_length*desired_length-upper_len*upper_len-lower_len*lower_len)/(2.0*upper_len*lower_len),-1.0,1.0)
	var desired := axis*cos_angle+bend.normalized()*sqrt(maxf(0.0,1.0-cos_angle*cos_angle))
	bot_rotate_pose_toward(sk,fore,b,desired,weight,PI)

func align_bot_attack_forward(actor: Node3D, ap: AnimationPlayer, sk: Skeleton3D) -> void:
	if String(ap.current_animation).begins_with("rifle/"):
		apply_bot_rifle_aim(actor,ap,sk)
		return
	if ap.current_animation != "bot_external/BotJabCross": return
	var forward := bot_attack_forward(actor,sk)
	var up := (sk.global_basis.inverse()*Vector3.UP).normalized()
	var left := find_compatible_bone(sk,"leftarm")
	var right := find_compatible_bone(sk,"rightarm")
	var spine := find_compatible_bone(sk,"spine")
	var head := find_compatible_bone(sk,"head")
	if left < 0 or right < 0 or spine < 0: return
	# Derive the rig's anatomical front from its rest pose, not an assumed FBX axis.
	var rest_side := sk.get_bone_global_rest(right).origin-sk.get_bone_global_rest(left).origin
	var sign_front := 1.0 if up.cross(rest_side).dot(forward) >= 0.0 else -1.0
	var side := sk.get_bone_global_pose(right).origin-sk.get_bone_global_pose(left).origin
	var chest_forward := up.cross(side)*sign_front
	# Ease the procedural pose out before the animation mixer returns to idle.
	var time := ap.current_animation_position
	var remaining := ap.current_animation_length-time
	var correction_weight := smoothstep(0.0,0.14,remaining)
	bot_rotate_pose_yaw(sk,spine,chest_forward,forward,up,0.85*correction_weight)
	if head >= 0:
		var head_local_forward := sk.get_bone_global_rest(head).basis.inverse()*forward
		var head_forward := sk.get_bone_global_pose(head).basis*head_local_forward
		bot_rotate_pose_yaw(sk,head,head_forward,forward,up,0.90*correction_weight)
	var aim_weight: float = float(actor.get_meta("bot_aim_weight",0.0))
	var aim_pitch: float = float(actor.get_meta("bot_aim_pitch",0.0))
	var desired := (forward*cos(aim_pitch)+up*sin(aim_pitch)).normalized()
	if aim_weight > 0.001:
		var tilt_axis := forward.cross(up).normalized()
		var spine_pose := sk.get_bone_global_pose(spine)
		spine_pose.basis = Basis(tilt_axis,aim_pitch*0.60*aim_weight*correction_weight)*spine_pose.basis
		sk.set_bone_global_pose(spine,spine_pose)
	# At each impact, extend the active arm and preserve its forward aim.
	for hit in [[left,"lefthand",0.40,"leftforearm"],[right,"righthand",0.67,"rightforearm"]]:
		var arm: int = hit[0]
		var hand := find_compatible_bone(sk,str(hit[1]))
		if hand < 0: continue
		var weight := (1.0-smoothstep(0.035,0.13,absf(time-float(hit[2]))))*correction_weight
		if weight <= 0.001: continue
		extend_bot_punch(sk,arm,find_compatible_bone(sk,str(hit[3])),hand,weight)
		var punch := sk.get_bone_global_pose(hand).origin-sk.get_bone_global_pose(arm).origin
		bot_rotate_pose_yaw(sk,arm,punch,forward,up,weight)
		if aim_weight > 0.001:
			punch = sk.get_bone_global_pose(hand).origin-sk.get_bone_global_pose(arm).origin
			bot_rotate_pose_toward(sk,arm,punch,desired,weight*aim_weight,PI)

func bot_rotate_pose_toward(sk: Skeleton3D, bone: int, from: Vector3, toward: Vector3, weight: float, limit: float) -> void:
	if bone < 0 or weight <= 0.001 or from.length_squared()<0.000001 or toward.length_squared()<0.000001: return
	var correction := Quaternion(from.normalized(),toward.normalized())
	var blend := minf(1.0,limit/maxf(correction.get_angle(),0.001))*clampf(weight,0.0,1.0)
	var pose := sk.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion.IDENTITY.slerp(correction,blend))*pose.basis
	sk.set_bone_global_pose(bone,pose)

func apply_bot_rifle_aim(actor: Node3D, ap: AnimationPlayer, sk: Skeleton3D) -> void:
	var weight: float = float(actor.get_meta("bot_aim_weight",0.0))
	if not rifle_mode.is_equipped(actor): return
	var reload_end := int(actor.get_meta("m4_reload_until",0))
	if reload_end>Time.get_ticks_msec():
		# Move the support arm during the original magazine clip; keep legs on their current gait.
		var phase := 1.0-float(reload_end-Time.get_ticks_msec())/float(rifle_mode.RELOAD_MS)
		var blend := sin(clampf(phase,0.0,1.0)*PI)
		var arm := find_compatible_bone(sk,"leftarm")
		var hand := find_compatible_bone(sk,"lefthand")
		var right_hand := find_compatible_bone(sk,"righthand")
		if arm>=0 and hand>=0 and right_hand>=0:
			var shoulder := sk.get_bone_global_pose(arm).origin
			var current_hand := sk.get_bone_global_pose(hand).origin
			var target := sk.get_bone_global_pose(right_hand).origin+(sk.global_basis.inverse()*Vector3.DOWN)*0.12
			bot_rotate_pose_toward(sk,arm,current_hand-shoulder,target-shoulder,blend,0.8)
		return
	if weight <= 0.001: return
	# Reuse the two-handed aim clip only on upper-body bones; legs keep their locomotion.
	var aim_path: String = str(actor.get_meta("rifle_upper_aim_clip",""))
	if ap.has_animation(aim_path):
		var clip := ap.get_animation(aim_path)
		var sample := minf(0.25,clip.length)
		for track in range(clip.get_track_count()):
			if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D or clip.track_get_key_count(track)==0: continue
			var bone_name := String(clip.track_get_path(track).get_concatenated_subnames())
			var label := normalize_bone_label(bone_name)
			if not (label.begins_with("spine") or label in ["neck","head"] or label.contains("shoulder") or label.contains("arm") or label.contains("hand")): continue
			var bone := find_compatible_bone(sk,bone_name)
			if bone >= 0:
				sk.set_bone_pose_rotation(bone,sk.get_bone_pose_rotation(bone).slerp(clip.rotation_track_interpolate(track,sample),weight))
	var spine := find_compatible_bone(sk,"spine")
	var right := find_compatible_bone(sk,"righthand")
	var left := find_compatible_bone(sk,"lefthand")
	if spine<0 or right<0 or left<0: return
	var forward := bot_attack_forward(actor,sk)
	var up := (sk.global_basis.inverse()*Vector3.UP).normalized()
	var angle: float = float(actor.get_meta("bot_aim_pitch",0.0))
	var desired := (forward*cos(angle)+up*sin(angle)).normalized()
	var grip_direction := sk.get_bone_global_pose(left).origin-sk.get_bone_global_pose(right).origin
	bot_rotate_pose_toward(sk,spine,grip_direction,desired,weight,1.55)

func sword_locomotion_rate(state: String, planar_speed: float) -> float:
	var nominal: float = 5.555556 if state=="Running" else (SWORD_CROUCH_MOVE_SPEED if state=="CrouchWalk" else SWORD_WALK_NATIVE_SPEED)
	return clampf(planar_speed/maxf(nominal,0.01),0.55,1.10 if state=="Running" else 1.90)

func play_actor_base_animation(actor: Node3D, state: String, playback_rate: float = 1.0):
	if not is_instance_valid(actor): return
	var bot: Node3D = rifle_mode.find_bot(actor)
	if is_instance_valid(bot): actor = bot
	if rifle_mode.is_equipped(actor) and rifle_mode.play(self,actor,state,playback_rate): return
	var aps := actor.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty(): return
	var ap: AnimationPlayer = aps[0]
	var clip: String = str({"Idle":"bot_external/BotIdle","Walking":"bot_external/BotWalk","Running":"bot_external/BotRun","Jumping":"bot_external/BotJump","CrouchIdle":"bot_external/BotCrouchIdle","CrouchWalk":"bot_external/BotCrouchWalk"}.get(state,"bot_external/BotIdle"))
	if sword_equipped(actor):
		var armed_clip := clip.replace("Bot","BotSword")
		if ap.has_animation(armed_clip): clip = armed_clip
	if state == "CrouchWalk" and not ap.has_animation(clip): clip = "bot_external/BotCrouchIdle"
	if not ap.has_animation(clip): clip = "bot_external/BotIdle"
	if not ap.has_animation(clip): return
	if state == "Jumping":
		ap.speed_scale = ap.get_animation(clip).length / JUMP_DURATION
		# One airborne cycle; do not restart if it finishes just before landing.
		if ap.assigned_animation == clip: return
	else:
		ap_speed_scale(ap, playback_rate if state in ["Walking", "Running"] or (state == "CrouchWalk" and sword_equipped(actor)) else 1.0)
	if ap.current_animation != clip or not ap.is_playing():
		var after_punch := ap.assigned_animation == "bot_external/BotJabCross"
		var after_sword := String(ap.assigned_animation).begins_with("bot_external/BotSwordStrike") and sword_equipped(actor)
		var after_combo := after_punch or after_sword
		if after_sword: actor.set_meta("sword_gait_return_until",Time.get_ticks_msec()+160)
		ap.play(clip,0.12 if after_sword else (PUNCH_RETURN_BLEND if after_punch else (0.24 if after_combo else 0.16)))
		if after_combo and (after_sword or state in ["Walking","Running","Jumping"]) and str(actor.get_meta("bot_gait_clip","")) == clip.get_file():
			var phase: float = float(actor.get_meta("bot_gait_phase",0.0))
			ap.seek(clampf(phase*ap.get_animation(clip).length,0.0,maxf(0.0,ap.get_animation(clip).length-0.001)),false)

func play_damage_reaction(actor: Node3D, clip_name: String = "Hit_Chest", restore_state: String = "Idle"):
	return

func preview_admin_animation(state: String):
	admin_animation_until = 0
	current = ""
	animate(state)
	admin_animation_until = Time.get_ticks_msec() + 2500

func animate(state, playback_rate: float = 1.0):
	if not models.has("Avatar"): return
	var motion: String = str(state)
	if motion not in ["Idle","Walking","Running","Jumping","CrouchIdle","CrouchWalk"]: motion = "Idle"
	var actor: Node3D = models["Avatar"]
	if not actor.get_meta("bot_pose_ready", false): return
	play_actor_base_animation(actor, motion, playback_rate)
	current = motion

# Copy only compatible skeletal rotation tracks; never display the source mesh.
func play_jump_on_selected_model() -> bool:
	if not models.has("Avatar"): return false
	var actor: Node3D = models["Avatar"]
	var aps := actor.find_children("*","AnimationPlayer",true,false)
	if aps.is_empty(): return false
	var ap: AnimationPlayer = aps[0]
	if not ap.has_animation("bot_external/BotJump"): return false
	animate("Jumping")
	return true

func _notification(what: int):
	# Libera o cursor apenas ao sair da janela; ao voltar, o jogador decide
	# travar/destravar novamente pelo botão direito do mouse.
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		camera_mouse_pending = false
		camera_mouse_dragging = false
		end_touch_attack()
		mouse_attack_active = false

func rotate_camera_drag(relative: Vector2, sensitivity: float = 1.0) -> void:
	yaw -= relative.x * 0.003 * sensitivity
	pitch = clampf(pitch - relative.y * 0.003 * sensitivity,-AIM_PITCH_LIMIT,AIM_PITCH_LIMIT)
	# Apply aim immediately, not one physics frame after a mouse/touch shot.
	pivot.rotation = Vector3(pitch,yaw,0)

func _input(event):
	if not camera_mouse_pending: return
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE or (is_instance_valid(net) and net.cloud_active and net.health <= 0):
		camera_mouse_pending = false
		camera_mouse_dragging = false
		return
	if event is InputEventMouseMotion:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			camera_mouse_pending = false
			camera_mouse_dragging = false
			return
		if not camera_mouse_dragging and event.position.distance_to(camera_mouse_origin) >= CAMERA_DRAG_THRESHOLD:
			camera_mouse_dragging = true
			rotate_camera_drag(event.position-camera_mouse_origin)
		elif camera_mouse_dragging:
			rotate_camera_drag(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var is_click: bool = not camera_mouse_dragging and event.position.distance_to(camera_mouse_origin)<CAMERA_DRAG_THRESHOLD
		camera_mouse_pending = false
		camera_mouse_dragging = false
		if is_click and not try_guard_click(event.position): click_world(event.position)
		get_viewport().set_input_as_handled()

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		var focused := get_viewport().gui_get_focus_owner()
		if not focused is LineEdit and not focused is TextEdit and rifle_mode.is_equipped(models.get("Avatar")):
			reload_rifle()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_C:
		if not get_viewport().gui_get_focus_owner() is LineEdit:
			toggle_crouch()
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if select_remote_at(event.position):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if not OS.has_feature("mobile") and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if not try_guard_click(event.position) and not get_viewport().gui_get_focus_owner() is LineEdit:
				mouse_attack_active = true
				if not sword_equipped(models.get("Avatar")): player.rotation.y = yaw+PI
				update_attack_aim(models.get("Avatar"),true,0.0)
				click_moving = false
				auto_attack = false
				attack(true,true)
		elif Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			camera_mouse_origin = event.position
			camera_mouse_pending = true
			camera_mouse_dragging = false
		get_viewport().set_input_as_handled()
	# Free screen touches are handled exclusively by touch.gd, after the HUD.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_camera_drag(event.relative)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: distance = max(2.0,distance-0.5)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: distance = min(12.0,distance+0.5)
func select_remote_at(screen_pos: Vector2, approach: bool = false) -> bool:
	if not is_instance_valid(net) or (net.cloud_active and net.health <= 0):
		return false
	var best_id := ""
	var best_node: Node3D = null
	var best_distance := 76.0
	for id in net.remotes:
		var entry: Dictionary = net.remotes[id]
		var node: Node3D = entry.get("node")
		if not is_instance_valid(node) or bool(node.get_meta("is_dead",false)):
			continue
		var point := node.global_position + Vector3.UP
		if camera.is_position_behind(point):
			continue
		var d := camera.unproject_position(point).distance_to(screen_pos)
		if d < best_distance:
			best_distance = d
			best_id = str(id)
			best_node = node
	if not is_instance_valid(best_node):
		return false
	selected_remote_id = best_id
	combat_target = best_node
	auto_attack = false
	click_destination = best_node.global_position
	click_moving = approach
	target_marker.visible = true
	target_marker.global_position = best_node.global_position + Vector3(0,0.045,0)
	var hud = get_children().filter(func(n): return n is CanvasLayer)[0]
	if hud.has_method("show_target_menu"):
		hud.show_target_menu(str(net.remotes[best_id].get("name","Jogador")))
	return true
func _physics_process(delta):
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if rifle_mode.reloading():
		var armed_bot: Node3D = models.get("Avatar")
		if not rifle_mode.is_equipped(armed_bot) or (is_instance_valid(net) and net.cloud_active and net.health<=0):
			rifle_mode.cancel_reload(armed_bot)
		elif Time.get_ticks_msec() >= rifle_mode.reload_until:
			rifle_mode.finish_reload()
			armed_bot.set_meta("m4_reload_until",0)
	if is_instance_valid(target_marker) and target_marker.visible:
		if is_instance_valid(combat_target) and (not selected_remote_id.is_empty() or combat_target.get_meta("boss_target",false)) and target_is_alive(combat_target):
			target_marker.global_position = combat_target.global_position + Vector3(0,0.045,0)
			target_marker.scale = Vector3(2.5,1,2.5) if combat_target.get_meta("boss_target",false) else Vector3.ONE
			target_marker.rotate_y(float(delta) * 1.8)
		else:
			target_marker.visible = false
			selected_remote_id = ""
			if not target_is_alive(combat_target):
				click_moving = false
				auto_attack = false
				combat_target = null
	if is_instance_valid(net) and net.cloud_active and net.health <= 0:
		player.velocity = Vector3.ZERO
		end_touch_attack()
		mouse_attack_active = false
		update_attack_aim(models.get("Avatar"),false,delta)
		return
	var focused: LineEdit = get_viewport().gui_get_focus_owner() as LineEdit
	var typing: bool = false
	if is_instance_valid(focused):
		typing = focused.is_visible_in_tree() and focused.editable
		if not typing:
			focused.release_focus()
	var direction := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if typing:
		end_touch_attack()
		mouse_attack_active = false
		direction = Vector3.ZERO
		click_moving = false
		auto_attack = false
	else:
		direction += Vector3(touch_dir.x,0,touch_dir.y)
	direction = direction.normalized().rotated(Vector3.UP,yaw)
	if mouse_attack_active and (OS.has_feature("mobile") or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		mouse_attack_active = false
	var manual_aim: bool = touch_attack_active or mouse_attack_active
	if manual_aim:
		click_moving = false
		auto_attack = false
	if direction.length()>0.01:
		click_moving = false
		auto_attack = false
	elif auto_attack and is_instance_valid(combat_target):
		if not target_is_alive(combat_target):
			# Para imediatamente o auto-ataque quando o alvo morre/desaparece.
			auto_attack = false
			combat_target = null
			selected_remote_id = ""
			target_marker.visible = false
			click_moving = false
			if Time.get_ticks_msec() >= attack_anim_until:
				admin_animation_until = 0
				animate("Idle")
		else:
			click_destination = combat_target.global_position
			var attack_offset := click_destination-player.global_position
			attack_offset.y = 0
			if rifle_mode.is_equipped(models.get("Avatar")):
				# Ranged combat never runs up to a selected mob.
				click_moving = false
				if attack_offset.length()<=RIFLE_RANGE:
					player.rotation.y = atan2(attack_offset.x,attack_offset.z)
					if attack_cooldown<=0.0: attack(false)
				else: auto_attack = false
			elif attack_offset.length() > (3.0 if combat_target.get_meta("boss_target",false) else 1.85):
				direction = attack_offset.normalized()
				click_moving = true
			else:
				click_moving = false
				player.rotation.y = atan2(attack_offset.x,attack_offset.z)
				if attack_cooldown <= 0.0:
					attack(false)
	elif click_moving:
		if not selected_remote_id.is_empty() and is_instance_valid(combat_target):
			click_destination = combat_target.global_position
		var offset := click_destination-player.global_position
		offset.y = 0
		var stop_distance: float = 1.6 if not selected_remote_id.is_empty() else 0.3
		if offset.length() <= stop_distance:
			click_moving = false
		else:
			direction = offset.normalized()
	var running: bool = not touch_run and not crouching # Corrida padrão; botão redondo alterna para caminhada.
	var bot: Node3D = models.get("Avatar")
	var armed: bool = rifle_mode.is_equipped(bot)
	var sprinting: bool = armed and running and not typing and Input.is_physical_key_pressed(KEY_SHIFT)
	var run_speed: float = (20.0 / 3.6) * admin_run_percent / 100.0
	var speed: float = 2.24 if crouching else (maxf(7.2, run_speed) if sprinting else (run_speed if running else 2.8))
	if crouching and sword_equipped(bot): speed = SWORD_CROUCH_MOVE_SPEED
	player.velocity.x = move_toward(player.velocity.x,direction.x*speed,delta*30.0)
	player.velocity.z = move_toward(player.velocity.z,direction.z*speed,delta*28.0)
	var jump_now: bool = not typing and (Input.is_physical_key_pressed(KEY_SPACE) or touch_jump)
	if not player.is_on_floor():
		player.velocity.y -= JUMP_GRAVITY * delta
	elif jump_now and not jump_held:
		player.velocity.y = JUMP_SPEED
		jumping = true
	jump_held = jump_now
	player.move_and_slide()
	if player.is_on_floor():
		jumping = false
	if current_map == "bosses":
		player.position.x = clampf(player.position.x, BOSS_CENTER.x - BOSS_HALF + 1.0, BOSS_CENTER.x + BOSS_HALF - 1.0)
		player.position.z = clampf(player.position.z, BOSS_CENTER.z - BOSS_HALF + 1.0, BOSS_CENTER.z + BOSS_HALF - 1.0)
	else:
		player.position.x = clampf(player.position.x, -99.0, 99.0)
		player.position.z = clampf(player.position.z, -99.0, 99.0)
	if player.position.y < -10:
		player.position = (BOSS_CENTER if current_map == "bosses" else Vector3.ZERO) + Vector3(0,0.65,0)
		player.velocity = Vector3.ZERO
	update_attack_aim(bot,manual_aim,delta)
	# Only deliberate attack or movement owns facing, not weapon equip.
	if sword_equipped(bot):
		# A moving swordsman can steer freely, even during an already playing slash.
		# A stationary swordsman keeps his facing instead of snapping to the camera.
		if direction.length() > 0.01:
			player.rotation.y = lerp_angle(player.rotation.y,atan2(direction.x,direction.z),1.0-exp(-12.0*delta))
		last_attack_direction = player.global_basis.z.normalized()
		if manual_aim: attack(true,true)
	elif manual_aim:
		player.rotation.y = yaw+PI
		attack(true,true)
	elif direction.length() > 0.01:
		player.rotation.y = lerp_angle(player.rotation.y,atan2(direction.x,direction.z),1.0-exp(-12.0*delta))
	# Always advance the legs, even while a combo owns the upper body.
	var real_velocity := player.get_real_velocity()
	var planar_speed := Vector2(real_velocity.x,real_velocity.z).length()
	var moving_now := planar_speed > 0.18
	var locomotion_state := "Idle"
	var animation_rate := 1.0
	if jumping:
		locomotion_state = "Jumping"
	elif crouching:
		locomotion_state = "CrouchIdle" if not moving_now else "CrouchWalk"
	elif moving_now:
		locomotion_state = "Running" if running else "Walking"
		animation_rate = clampf(planar_speed / maxf(speed,0.01),0.55,1.10)
	if sword_equipped(bot) and locomotion_state in ["Walking","Running","CrouchWalk"]:
		animation_rate = sword_locomotion_rate(locomotion_state,planar_speed)
	if armed:
		rifle_mode.set_motion(bot,player,real_velocity,sprinting,jumping,player.velocity.y)
	if models.has("Avatar"):
		update_bot_gait(models["Avatar"],locomotion_state,animation_rate,delta)
	if Time.get_ticks_msec() >= attack_anim_until and Time.get_ticks_msec() >= damage_anim_until:
		animate(locomotion_state,animation_rate)
	pivot.position = pivot.position.lerp(player.position + Vector3(0,1.5,0),1.0-exp(-12.0*delta))
	pivot.rotation = Vector3(pitch,yaw,0)
	# Looking upward puts the orbit camera lower. Shorten the orbit before it passes under the player.
	var orbit_distance := distance
	if pitch > 0.0:
		orbit_distance = minf(distance,maxf(0.35,(pivot.position.y-player.position.y-0.25)/maxf(sin(pitch),0.001)))
	camera.position.z = minf(orbit_distance,lerpf(camera.position.z,orbit_distance,1.0-exp(-12.0*delta)))
	# Shoulder offset keeps the player model clear of the tiny centered reticle.
	camera.position.x = lerpf(camera.position.x,0.72 if armed else 0.0,1.0-exp(-12.0*delta))
	# The reticle and manual shots use the very same center-screen ray.
	rifle_crosshair_on_target = false
	if armed:
		var aim_result := rifle_aim_hit()
		rifle_crosshair_on_target = is_instance_valid(aim_result.get("target"))


# Physics owns jump height; remove animated vertical root motion during jumps.
func remove_horizontal_motion(ap: AnimationPlayer, clip: String, lock_vertical: bool):
	if not ap.has_animation(clip): return
	var anim := ap.get_animation(clip)
	for track in range(anim.get_track_count()):
		if anim.track_get_type(track) != Animation.TYPE_POSITION_3D:
			continue
		var path: NodePath = anim.track_get_path(track)
		var bone := ""
		if path.get_subname_count() > 0:
			bone = normalize_bone_label(String(path.get_subname(path.get_subname_count() - 1)))
		if not (bone in ["hips", "root", "pelvis"] or bone.is_empty()):
			continue
		if anim.track_get_key_count(track) == 0:
			continue
		var initial: Vector3 = anim.track_get_key_value(track, 0)
		for key in range(anim.track_get_key_count(track)):
			var value: Vector3 = anim.track_get_key_value(track, key)
			value.x = initial.x
			value.z = initial.z
			if lock_vertical:
				value.y = initial.y
			anim.track_set_key_value(track, key, value)

func ap_speed_scale(ap: AnimationPlayer, rate: float) -> void:
	if is_instance_valid(ap):
		ap.speed_scale = clampf(rate, 0.55, 1.10)

func acquire_nearby_target(max_distance: float = 7.0, forward_only: bool = false, aim_direction: Vector3 = Vector3.ZERO) -> Node3D:
	var candidates: Array = get_tree().get_nodes_in_group("attackable")
	if free_combat and is_instance_valid(net):
		for entry in net.remotes.values():
			if entry is Dictionary and is_instance_valid(entry.get("node")):
				candidates.append(entry.node)
	var best: Node3D = null
	var best_distance := max_distance
	for candidate in candidates:
		if not candidate is Node3D or candidate == player or not is_instance_valid(candidate):
			continue
		var offset: Vector3 = candidate.global_position - player.global_position
		offset.y = 0.0
		var distance_to_target := offset.length()
		if forward_only:
			if not target_is_alive(candidate): continue
			if aim_direction.length_squared()>0.01:
				var aim_origin := player.global_position+Vector3.UP*(0.65 if crouching else 1.0)
				var aim_offset: Vector3 = candidate.global_position+Vector3.UP*0.65-aim_origin
				if aim_offset.length_squared()>0.01 and aim_direction.dot(aim_offset.normalized())<0.5: continue
			elif distance_to_target > 0.01 and player.global_basis.z.normalized().dot(offset.normalized()) < 0.5: continue
		if distance_to_target < best_distance:
			best_distance = distance_to_target
			best = candidate
	return best

func target_is_alive(target: Node3D) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return false
	# A criatura de teste sai do grupo "attackable" ao morrer, mas o Node
	# continua vivo durante a animação/temporizador de renascimento. Ainda
	# assim, HP zero deve ser tratado como alvo derrotado.
	var hp = target.get("health")
	if hp != null:
		return int(hp) > 0 and target.is_in_group("attackable")
	if is_instance_valid(net):
		for entry in net.remotes.values():
			if entry.get("node") == target:
				return int(entry.get("hp",100)) > 0
	return target.is_in_group("attackable")

# One sword impact damages each living monster once in a frontal 120-degree arc.
# Zombies are handled by a single authoritative server event, not per-target requests.
func sword_area_contains(target: Node3D) -> bool:
	var offset := target.global_position-player.global_position
	offset.y = 0.0
	if offset.length_squared()>SWORD_AREA_RANGE*SWORD_AREA_RANGE: return false
	return offset.length_squared()<0.000001 or player.global_basis.z.normalized().dot(offset.normalized())>=SWORD_AREA_DOT

func apply_sword_monster_area() -> void:
	if current_map=="bosses" and is_instance_valid(zombie_arena):
		zombie_arena.request_sword_area()
	for candidate in get_tree().get_nodes_in_group("attackable"):
		if not candidate is Node3D or candidate==player or not is_instance_valid(candidate): continue
		if candidate.has_meta("zombie_mob") or not candidate.has_method("take_damage"): continue
		if not target_is_alive(candidate) or not sword_area_contains(candidate): continue
		candidate.take_damage(SWORD_MONSTER_DAMAGE)

func attack(manual: bool = true, directional: bool = false):
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	if attack_cooldown > 0.0 or get_viewport().gui_get_focus_owner() is LineEdit: return
	if rifle_mode.is_equipped(models.get("Avatar")):
		fire_rifle(manual,directional)
		return
	var target: Node3D = combat_target if not manual else acquire_nearby_target(2.15,directional)
	# Prefer the selected living zombie if it is already within punch range.
	if manual and not directional and is_instance_valid(combat_target) and combat_target.has_meta("zombie_mob") and target_is_alive(combat_target):
		var flat_offset := combat_target.global_position-player.global_position
		flat_offset.y=0.0
		if flat_offset.length()<=2.4: target=combat_target
	if not target_is_alive(target):
		target = null
	if not manual and target == null:
		auto_attack = false
		return
	if manual:
		auto_attack = false
	if not models.has("Avatar"): return
	var actor: Node3D = models["Avatar"]
	var players := actor.find_children("*","AnimationPlayer",true,false)
	if players.is_empty(): return
	var ap: AnimationPlayer = players[0]
	var using_sword := sword_equipped(actor)
	if current_map == "bosses" and not manual and not (is_instance_valid(target) and target.get_meta("boss_target",false)):
		auto_attack = false
		click_moving = false
		return
	var strike_index := 0
	var strike_number := 1
	if using_sword:
		var since_last_strike := Time.get_ticks_msec()-sword_last_strike_ms
		# No buffered/automatic next slash on release. A fresh press or a still-held
		# attack is required after the previous strike and its recovery window.
		if since_last_strike < ceili(SWORD_STRIKE_GAP*1000.0): return
		if since_last_strike > SWORD_CHAIN_RESET_MS: sword_next_strike=0
		strike_index=sword_next_strike % SWORD_ACTIVE_STRIKES.size()
		strike_number = int(SWORD_ACTIVE_STRIKES[strike_index])
	var attack_clip := "BotSwordStrike"+str(strike_number) if using_sword else "BotJabCross"
	if not ap.has_animation("bot_external/"+attack_clip): return
	var attack_rate: float = SWORD_ATTACK_SPEED if using_sword else PUNCH_SPEED
	var duration: float = ap.get_animation("bot_external/"+attack_clip).length/attack_rate
	if not play_bot_punch(attack_clip): return
	if using_sword:
		sword_next_strike=(strike_index+1)%SWORD_ACTIVE_STRIKES.size()
		sword_last_strike_ms=Time.get_ticks_msec()+ceili(duration*1000.0)
		# Selecting a target approaches and performs ONE slash; only held attack repeats.
		if not (not manual and is_instance_valid(target) and target.get_meta("boss_target",false)):
			auto_attack=false
		click_moving=false
	bot_combo_serial += 1
	var serial := bot_combo_serial
	current = "Sword"+str(strike_number) if using_sword else ("Attack1" if serial % 2 == 1 else "Attack2")
	attack_cooldown = duration + (SWORD_STRIKE_GAP if using_sword else 0.04)
	attack_anim_until = Time.get_ticks_msec() + ceili(duration * 1000.0)
	var hit_map := current_map
	var hit_generation: int = net.generation if is_instance_valid(net) and net.cloud_active else -1
	# Mixamo FBX: left elbow extension at 0.40s, right at 0.67s.
	for hit_time in ([duration*attack_rate*0.45] if using_sword else [0.40,0.67]):
		get_tree().create_timer(float(hit_time)/attack_rate, false).timeout.connect(func():
			if serial != bot_combo_serial or current_map != hit_map or not is_instance_valid(player): return
			if is_instance_valid(net) and net.cloud_active and (net.health <= 0 or net.generation != hit_generation): return
			if using_sword:
				if not manual and is_instance_valid(target) and target.get_meta("boss_target",false):
					if target_is_alive(target) and is_instance_valid(zombie_arena): zombie_arena.request_sword_area()
				elif manual or current_map != "bosses": apply_sword_monster_area()
			var impact_direction: Vector3 = player.global_basis.z.normalized() if using_sword else last_attack_direction
			var impact_target: Node3D = acquire_nearby_target(2.4 if using_sword else 2.15,true,impact_direction) if directional else target
			if not is_instance_valid(impact_target) or not target_is_alive(impact_target): return
			var impact_offset: Vector3 = impact_target.global_position-player.global_position
			if impact_target.has_meta("zombie_mob"): impact_offset.y=0.0
			if impact_offset.length() > (2.4 if impact_target.has_meta("zombie_mob") else 2.15): return
			if impact_target.has_method("take_damage"):
				if not using_sword: impact_target.take_damage(30)
			elif free_combat and is_instance_valid(net) and net.cloud_active:
				for id in net.remotes:
					if net.remotes[id].get("node") == impact_target:
						net.request_attack(str(id))
						break
		)

func reload_rifle() -> bool:
	var bot: Node3D = models.get("Avatar")
	if not rifle_mode.is_equipped(bot): return false
	if is_instance_valid(net) and net.cloud_active and net.health<=0: return false
	if not rifle_mode.start_reload(): return false
	bot.set_meta("m4_reload_until",rifle_mode.reload_until)
	rifle_mode.play_prop_animation(bot,"Reload_Empty" if rifle_mode.ammo==0 else "Reload",float(rifle_mode.RELOAD_MS)/1000.0)
	return true

# Distance along a normalized ray to the near surface of a sphere.
# Returns -1 for a miss; overlapping spheres approximate the humanoid torso.
func rifle_ray_sphere(origin: Vector3, direction: Vector3, center: Vector3, radius: float) -> float:
	var offset := center-origin
	var forward := offset.dot(direction)
	var perpendicular_sq := offset.length_squared()-forward*forward
	var radius_sq := radius*radius
	if perpendicular_sq>radius_sq: return -1.0
	var half_chord := sqrt(maxf(0.0,radius_sq-perpendicular_sq))
	if forward+half_chord<0.0: return -1.0
	return maxf(0.0,forward-half_chord)

func rifle_target_distance(candidate: Node3D) -> float:
	var difference := candidate.global_position-player.global_position
	return Vector2(difference.x,difference.z).length()

func rifle_aim_hit(selected: Node3D = null) -> Dictionary:
	var gun_origin := player.global_position+Vector3.UP*(0.65 if crouching else 1.0)
	var center := get_viewport().get_visible_rect().size*0.5
	var ray_origin := camera.project_ray_origin(center)
	var direction := camera.project_ray_normal(center).normalized()
	if is_instance_valid(selected):
		# Preserve click-to-target auto attack; manual shooting never snaps to a selection.
		ray_origin = gun_origin
		direction = (selected.global_position+Vector3.UP*1.05-ray_origin).normalized()
	var ray_range := RIFLE_RANGE+ray_origin.distance_to(gun_origin)+2.0
	var end_point := ray_origin+direction*ray_range
	var wall_query := PhysicsRayQueryParameters3D.create(ray_origin,end_point)
	wall_query.exclude = [player.get_rid()]
	var wall_hit := get_world_3d().direct_space_state.intersect_ray(wall_query)
	if not wall_hit.is_empty(): end_point = wall_hit.position
	var best_distance := ray_origin.distance_to(end_point)
	var best: Node3D = null
	var best_point := end_point
	for node in get_tree().get_nodes_in_group("attackable"):
		var candidate := node as Node3D
		if not target_is_alive(candidate) or not candidate.has_method("take_damage"): continue
		if is_instance_valid(selected) and candidate!=selected: continue
		if rifle_target_distance(candidate)>RIFLE_RANGE: continue
		# Ignore creatures behind the shooter, even if the orbit camera sees them.
		if (candidate.global_position+Vector3.UP-gun_origin).dot(direction)<-0.45: continue
		var hit_distance := -1.0
		for height in [0.40,0.91,1.42,1.78]:
			var hit_t := rifle_ray_sphere(ray_origin,direction,candidate.global_position+Vector3.UP*float(height),0.36 if float(height)>1.5 else 0.43)
			if hit_t>=0.0 and (hit_distance<0.0 or hit_t<hit_distance): hit_distance=hit_t
		if hit_distance<0.0 or hit_distance>=best_distance: continue
		var impact := ray_origin+direction*hit_distance
		# A camera looking around a wall cannot shoot through that wall.
		var muzzle_query := PhysicsRayQueryParameters3D.create(gun_origin,impact)
		muzzle_query.exclude = [player.get_rid()]
		var blocked := get_world_3d().direct_space_state.intersect_ray(muzzle_query)
		if not blocked.is_empty() and blocked.get("collider")!=candidate: continue
		best=candidate
		best_distance=hit_distance
		best_point=impact
	# If the thin center ray narrowly misses an animated limb or torso, allow
	# a small, visible aim assist. A direct hit always wins. No selected mob
	# is required, and a shot cannot pass through a wall or target behind us.
	if not is_instance_valid(best) and not is_instance_valid(selected):
		var best_alignment := RIFLE_AIM_ASSIST_DOT
		for node in get_tree().get_nodes_in_group("attackable"):
			var candidate := node as Node3D
			if not target_is_alive(candidate) or not candidate.has_method("take_damage"): continue
			if rifle_target_distance(candidate)>RIFLE_RANGE: continue
			var body_point := candidate.global_position+Vector3.UP*1.05
			var to_body := body_point-ray_origin
			if camera.is_position_behind(body_point) or to_body.length_squared()<0.01: continue
			if (body_point-gun_origin).dot(direction)<0.0: continue
			var alignment := direction.dot(to_body.normalized())
			if alignment<=best_alignment: continue
			# Limit aim assistance in world space as well, so it does not grow at 60m.
			if to_body.cross(direction).length()>1.1: continue
			var sight := PhysicsRayQueryParameters3D.create(ray_origin,body_point)
			sight.exclude = [player.get_rid()]
			var sight_hit := get_world_3d().direct_space_state.intersect_ray(sight)
			if not sight_hit.is_empty() and sight_hit.get("collider")!=candidate: continue
			var muzzle := PhysicsRayQueryParameters3D.create(gun_origin,body_point)
			muzzle.exclude = [player.get_rid()]
			var obstruction := get_world_3d().direct_space_state.intersect_ray(muzzle)
			if not obstruction.is_empty() and obstruction.get("collider")!=candidate: continue
			best=candidate
			best_alignment=alignment
			best_point=body_point
	if not is_instance_valid(best):
		var offset := best_point-gun_origin
		if offset.length()>RIFLE_RANGE: best_point=gun_origin+offset.normalized()*RIFLE_RANGE
		var muzzle_query := PhysicsRayQueryParameters3D.create(gun_origin,best_point)
		muzzle_query.exclude = [player.get_rid()]
		var blocked := get_world_3d().direct_space_state.intersect_ray(muzzle_query)
		if not blocked.is_empty(): best_point=blocked.position
	return {"target":best,"point":best_point}

func fire_rifle(manual: bool, _directional: bool) -> void:
	var bot: Node3D = models.get("Avatar")
	if not rifle_mode.is_equipped(bot) or rifle_mode.reloading(): return
	rifle_mode.request_aim(bot)
	if not rifle_mode.consume_round(): return
	attack_cooldown = 0.24
	bot.set_meta("m4_shot_until",Time.get_ticks_msec()+120)
	rifle_mode.play_prop_animation(bot,"Fire",0.15)
	var selected: Node3D = combat_target if not manual and target_is_alive(combat_target) else null
	var result := rifle_aim_hit(selected)
	var best: Node3D = result.get("target")
	if is_instance_valid(best):
		best.take_damage(5 if best.has_meta("zombie_mob") else 15)
	show_m4_effect(bot,result["point"])

func show_m4_effect(bot: Node3D, end_point: Vector3) -> void:
	var model := bot.get_node_or_null("RiflePreview/M4Model")
	if model == null: return
	var marker := model.find_child("M4Effect",true,false) as Node3D
	if marker == null: return
	var origin := marker.global_position
	var flash := MeshInstance3D.new()
	var glow := SphereMesh.new()
	glow.radius = 0.09
	glow.height = 0.18
	flash.mesh = glow
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("fff2a4")
	flash.material_override = mat
	add_child(flash)
	flash.global_position = origin
	var light := OmniLight3D.new()
	light.light_color = Color("ff9a38")
	light.light_energy = 2.0
	light.omni_range = 3.0
	flash.add_child(light)
	var fade := flash.create_tween()
	fade.tween_property(flash,"scale",Vector3.ONE*0.03,0.08)
	fade.tween_callback(flash.queue_free)
	var length := origin.distance_to(end_point)
	if length<0.05: return
	var streak := MeshInstance3D.new()
	var streak_mesh := BoxMesh.new()
	streak_mesh.size = Vector3(0.017,0.017,minf(length,1.5))
	streak.mesh = streak_mesh
	streak.material_override = mat
	add_child(streak)
	streak.global_position = origin
	streak.look_at(end_point,Vector3.UP if absf((end_point-origin).normalized().dot(Vector3.UP))<0.99 else Vector3.RIGHT)
	var travel := streak.create_tween()
	travel.tween_property(streak,"global_position",end_point,0.12)
	travel.tween_callback(streak.queue_free)

func attack_effect(actor: Node3D):
	# Não sobrepor os clipes FBX de espada com a pose procedural de soco:
	# isso deformava os braços e deixava o golpe visualmente ruim.
	var effect := MeshInstance3D.new()
	var slash := BoxMesh.new()
	slash.size = Vector3(1.6,0.07,0.15)
	effect.mesh = slash
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0,0.8,0.25)
	effect.material_override = material
	actor.add_child(effect)
	effect.position = Vector3(0,1.1,1.0)
	var tween := create_tween()
	tween.tween_property(effect,"rotation:y",1.8,0.18).from(-1.8)
	tween.tween_callback(effect.queue_free)

# Procedural punch in skeleton space, shared by local and remote actors.
func punch_pose(actor: Node3D):
	# Movimento bilateral: os dois braços participam do golpe.
	for candidate in actor.find_children("*", "Skeleton3D", true, false):
		var sk: Skeleton3D = candidate
		var right_upper := -1
		var right_fore := -1
		var left_upper := -1
		var left_fore := -1
		for i in range(sk.get_bone_count()):
			var n := String(sk.get_bone_name(i)).to_lower().replace("_", "").replace(".", "")
			if n.ends_with("rightarm") or n.ends_with("upperarmr"): right_upper = i
			if n.ends_with("rightforearm") or n.ends_with("lowerarmr"): right_fore = i
			if n.ends_with("leftarm") or n.ends_with("upperarml"): left_upper = i
			if n.ends_with("leftforearm") or n.ends_with("lowerarml"): left_fore = i
		for pair in [[right_upper, right_fore], [left_upper, left_fore]]:
			var upper: int = pair[0]
			var fore: int = pair[1]
			if upper < 0 or fore < 0: continue
			var tw := create_tween()
			tw.tween_method(apply_punch.bind(sk, upper, fore), 0.0, 1.0, 0.12)
			tw.tween_method(apply_punch.bind(sk, upper, fore), 1.0, 0.0, 0.20)
			tw.tween_callback(clear_punch.bind(sk, upper, fore))

func apply_punch(amount: float, sk: Skeleton3D, upper: int, fore: int):
	if not is_instance_valid(sk): return
	var shoulder := sk.get_bone_global_pose(upper)
	var elbow := sk.get_bone_global_pose(fore)
	var forward := Vector3.FORWARD
	# The actor faces its local positive Z; use its world direction.
	var actor_node: Node3D = sk
	while actor_node.get_parent() is Node3D and actor_node.get_parent() != self:
		actor_node = actor_node.get_parent()
	forward = (sk.global_transform.basis.inverse() * actor_node.global_transform.basis.z).normalized()
	var arm_dir := (elbow.origin-shoulder.origin).normalized()
	if arm_dir.length_squared() < 0.001: return
	var goal := (forward+Vector3.UP*0.08).normalized()
	var rot := Quaternion(arm_dir,goal)
	var posed := shoulder
	posed.basis = Basis(Quaternion.IDENTITY.slerp(rot,amount))*shoulder.basis
	sk.set_bone_global_pose_override(upper,posed,amount,true)
	var lower := sk.get_bone_global_pose(fore)
	var rest := sk.get_bone_rest(fore)
	lower.origin = posed * rest.origin
	lower.basis = posed.basis * rest.basis
	sk.set_bone_global_pose_override(fore,lower,amount,true)

func clear_punch(sk: Skeleton3D, upper: int, fore: int):
	if not is_instance_valid(sk): return
	sk.set_bone_global_pose_override(upper,Transform3D.IDENTITY,0.0,false)
	sk.set_bone_global_pose_override(fore,Transform3D.IDENTITY,0.0,false)

func signature_reset_gear(actor: Node3D) -> void:
	actor.remove_meta("gear_signature")

func sword_equipped(actor: Node3D) -> bool:
	return is_instance_valid(actor) and bool(actor.get_meta("sword_equipped",false))

# Right-hand carry stance, independent of the imported blade's original axes.
# Do not overwrite the sword combo: the grip follows the animated wrist.
# Rotate only the local quaternion. Changing global bone transforms can
# introduce shear/scale when the imported FBX has scaled parent bones.
func rotate_sword_joint(sk: Skeleton3D, bone: int, from: Vector3, toward: Vector3, weight: float) -> void:
	if bone<0 or from.length_squared()<0.000001 or toward.length_squared()<0.000001: return
	var parent := sk.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent>=0: parent_rotation = sk.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var correction := Quaternion(from.normalized(),toward.normalized())
	var local_correction := parent_rotation.inverse()*correction*parent_rotation
	var pose_rotation := sk.get_bone_pose_rotation(bone)
	sk.set_bone_pose_rotation(bone,(Quaternion.IDENTITY.slerp(local_correction,weight)*pose_rotation).normalized())
	sk.force_update_all_bone_transforms()

# Two-bone leg solve in skeleton space: plant each foot, flex the knee
# toward the anatomical front and keep native thigh/shin lengths.
func sword_plant_leg(sk: Skeleton3D, thigh: int, shin: int, foot: int, target: Vector3, forward: Vector3, foot_rotation: Quaternion) -> void:
	var hip := sk.get_bone_global_pose(thigh).origin
	var knee := sk.get_bone_global_pose(shin).origin
	var ankle := sk.get_bone_global_pose(foot).origin
	var upper_len := hip.distance_to(knee)
	var lower_len := knee.distance_to(ankle)
	var offset := target-hip
	if upper_len<0.0001 or lower_len<0.0001 or offset.length_squared()<0.000001: return
	var axis := offset.normalized()
	var reach := clampf(offset.length(),absf(upper_len-lower_len)+0.00001,(upper_len+lower_len)*0.998)
	var along := (upper_len*upper_len-lower_len*lower_len+reach*reach)/(2.0*reach)
	var bend := sqrt(maxf(0.0,upper_len*upper_len-along*along))
	var bend_dir := (forward-axis*forward.dot(axis)).normalized()
	if bend_dir.length_squared()<0.01: return
	var new_knee := hip+axis*along+bend_dir*bend
	rotate_sword_joint(sk,thigh,knee-hip,new_knee-hip,1.0)
	knee = sk.get_bone_global_pose(shin).origin
	ankle = sk.get_bone_global_pose(foot).origin
	rotate_sword_joint(sk,shin,ankle-knee,hip+axis*reach-knee,1.0)
	var foot_parent := sk.get_bone_parent(foot)
	if foot_parent>=0:
		var parent_rotation := sk.get_bone_global_pose(foot_parent).basis.orthonormalized().get_rotation_quaternion()
		sk.set_bone_pose_rotation(foot,(parent_rotation.inverse()*foot_rotation).normalized())
		sk.force_update_all_bone_transforms()

# Sword-only grounded ready stance. Never modify unarmed or moving poses.
func apply_sword_ready_stance(bot: Node3D, ap: AnimationPlayer, sk: Skeleton3D, forward: Vector3, up: Vector3) -> void:
	var idle := ap.get_animation("bot_external/BotIdle")
	if idle==null: return
	# Start with the native idle lower-body sample on every mixer application,
	# so applying the stance repeatedly cannot accumulate hip displacement.
	var sample := ap.current_animation_position if ap.current_animation=="bot_external/BotIdle" else float(bot.get_meta("bot_gait_phase",0.0))*idle.length
	var entry: Dictionary = bot.get_meta("bot_gait_clips",{}).get("BotIdle",{})
	for item in entry.get("tracks",[]):
		var track: int = item[0]
		var bone: int = item[1]
		match int(item[2]):
			Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(bone,idle.rotation_track_interpolate(track,sample))
			Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(bone,idle.position_track_interpolate(track,sample))
			Animation.TYPE_SCALE_3D: sk.set_bone_pose_scale(bone,idle.scale_track_interpolate(track,sample))
	sk.force_update_all_bone_transforms()
	var hips := find_compatible_bone(sk,"hips")
	var lt := find_compatible_bone(sk,"leftupleg")
	var ls := find_compatible_bone(sk,"leftleg")
	var lf := find_compatible_bone(sk,"leftfoot")
	var rt := find_compatible_bone(sk,"rightupleg")
	var rs := find_compatible_bone(sk,"rightleg")
	var rf := find_compatible_bone(sk,"rightfoot")
	if mini(hips,mini(lt,mini(ls,mini(lf,mini(rt,mini(rs,rf))))))<0: return
	var left_ankle := sk.get_bone_global_pose(lf)
	var right_ankle := sk.get_bone_global_pose(rf)
	var side := bot_attack_flat(sk.get_bone_global_pose(rt).origin-sk.get_bone_global_pose(lt).origin,up).normalized()
	if side.length_squared()<0.01: return
	var leg_len := sk.get_bone_global_pose(lt).origin.distance_to(sk.get_bone_global_pose(ls).origin)+sk.get_bone_global_pose(ls).origin.distance_to(left_ankle.origin)
	if leg_len<0.0001: return
	# Wider staggered stance, left foot forward, right back. Both stay at
	# their original ground height while the pelvis drops a small amount.
	var left_target := left_ankle.origin-side*leg_len*0.085+forward*leg_len*0.13
	var right_target := right_ankle.origin+side*leg_len*0.085-forward*leg_len*0.13
	var hip_parent := sk.get_bone_parent(hips)
	var local_drop := -up*leg_len*0.075
	if hip_parent>=0: local_drop = sk.get_bone_global_pose(hip_parent).basis.inverse()*local_drop
	sk.set_bone_pose_position(hips,sk.get_bone_pose_position(hips)+local_drop)
	sk.force_update_all_bone_transforms()
	sword_plant_leg(sk,lt,ls,lf,left_target,forward,left_ankle.basis.orthonormalized().get_rotation_quaternion())
	sword_plant_leg(sk,rt,rs,rf,right_target,forward,right_ankle.basis.orthonormalized().get_rotation_quaternion())
	if ap.current_animation=="bot_external/BotIdle":
		var spine := find_compatible_bone(sk,"spine")
		if spine>=0: rotate_sword_joint(sk,spine,up,(up+forward*0.14).normalized(),0.8)

func adjust_sword_locomotion_pose(bot: Node3D, ap: AnimationPlayer, sk: Skeleton3D) -> void:
	var clip := String(ap.current_animation).get_file()
	var gait := str(bot.get_meta("bot_gait_clip",""))
	var striking := clip.begins_with("BotSwordStrike")
	var crouched := clip in ["BotSwordCrouchIdle","BotSwordCrouchWalk"] or (striking and gait in ["BotSwordCrouchIdle","BotSwordCrouchWalk"])
	if not crouched and clip!="BotSwordRun": return
	var spine := find_compatible_bone(sk,"spine")
	var neck := find_compatible_bone(sk,"neck")
	if spine<0 or neck<0: return
	var up := (sk.global_basis.inverse()*Vector3.UP).normalized()
	var torso := sk.get_bone_global_pose(neck).origin-sk.get_bone_global_pose(spine).origin
	if torso.length_squared()<0.000001: return
	# Keep the run unchanged; increase only the crouched torso correction.
	bot_rotate_pose_toward(sk,spine,torso,up,0.90 if crouched else 0.80,deg_to_rad(30.0 if crouched else 16.0))
	if not crouched: return
	# A continuous raised guard, not a knee-triggered correction. The target
	# directions are identical throughout the crouch cycle, so the free arm
	# does not alternate between lowered and raised poses on successive frames.
	var left := find_compatible_bone(sk,"leftarm")
	var right := find_compatible_bone(sk,"rightarm")
	var elbow := find_compatible_bone(sk,"leftforearm")
	var hand := find_compatible_bone(sk,"lefthand")
	if left<0 or right<0 or elbow<0 or hand<0: return
	sk.force_update_all_bone_transforms()
	var shoulder := sk.get_bone_global_pose(left).origin
	var outward := bot_attack_flat(shoulder-sk.get_bone_global_pose(right).origin,up).normalized()
	var forward := bot_attack_flat(bot_attack_forward(bot,sk),up).normalized()
	if outward.length_squared()<0.001 or forward.length_squared()<0.001: return
	var upper_goal := (-up*0.28+outward*0.45+forward*0.72).normalized()
	var upper := sk.get_bone_global_pose(elbow).origin-shoulder
	bot_rotate_pose_toward(sk,left,upper,upper_goal,1.0,PI)
	sk.force_update_all_bone_transforms()
	var fore := sk.get_bone_global_pose(hand).origin-sk.get_bone_global_pose(elbow).origin
	var fore_goal := (up*0.48+forward*0.80+outward*0.12).normalized()
	bot_rotate_pose_toward(sk,elbow,fore,fore_goal,1.0,PI)
	sk.force_update_all_bone_transforms()

func apply_sword_carry_pose(bot: Node3D, ap: AnimationPlayer, sk: Skeleton3D) -> void:
	if not sword_equipped(bot) or rifle_mode.is_equipped(bot): return
	# Keep the imported sword grip. Adjust only the requested locomotion postures.
	if String(ap.current_animation).begins_with("bot_external/BotSword"):
		adjust_sword_locomotion_pose(bot,ap,sk)
		return
	var striking := String(ap.current_animation).begins_with("bot_external/BotSwordStrike")
	if not striking and not ap.current_animation in ["bot_external/BotIdle","bot_external/BotWalk","bot_external/BotRun","bot_external/BotJump","bot_external/BotCrouchIdle","bot_external/BotCrouchWalk"]: return
	var attachment := sk.get_node_or_null("OneHandSword") as BoneAttachment3D
	if not is_instance_valid(attachment): return
	var grip := attachment.get_node_or_null("SwordGrip") as Node3D
	if not is_instance_valid(grip): return
	var upper := find_compatible_bone(sk,"rightarm")
	var fore := find_compatible_bone(sk,"rightforearm")
	var hand := find_compatible_bone(sk,"righthand")
	var left := find_compatible_bone(sk,"leftarm")
	if upper<0 or fore<0 or hand<0 or left<0: return
	var forward := bot_attack_forward(bot,sk)
	var up := (sk.global_basis.inverse()*Vector3.UP).normalized()
	if ap.current_animation=="bot_external/BotIdle" or (striking and str(bot.get_meta("bot_gait_clip",""))=="BotIdle"):
		apply_sword_ready_stance(bot,ap,sk,forward,up)
	var side := bot_attack_flat(sk.get_bone_global_pose(upper).origin-sk.get_bone_global_pose(left).origin,up).normalized()
	if side.length_squared()<0.01: side = up.cross(forward).normalized()
	var upper_vector := sk.get_bone_global_pose(fore).origin-sk.get_bone_global_pose(upper).origin
	var upper_goal := (-up*0.94+forward*0.25+side*0.18).normalized()
	if not striking: rotate_sword_joint(sk,upper,upper_vector,upper_goal,0.95)
	var lower_vector := sk.get_bone_global_pose(hand).origin-sk.get_bone_global_pose(fore).origin
	var lower_goal := (forward*0.91-up*0.30+side*0.12).normalized()
	if not striking:
		rotate_sword_joint(sk,fore,lower_vector,lower_goal,0.97)
	else:
		# Keep the imported swing, but never force a wrist below the feet.
		var foot := find_compatible_bone(sk,"rightfoot")
		if foot>=0:
			var palm_world := sk.to_global(sk.get_bone_global_pose(hand).origin)
			var floor_y := sk.to_global(sk.get_bone_global_pose(foot).origin).y
			if palm_world.y<floor_y+0.25:
				rotate_sword_joint(sk,fore,lower_vector,(forward+up*0.45).normalized(),0.9)
		lower_goal = (sk.get_bone_global_pose(hand).origin-sk.get_bone_global_pose(fore).origin).normalized()
	# The hand stays naturally aligned with the forearm, with the palm at the handle.
	var middle := find_compatible_bone(sk,"rightHandMiddle1")
	if middle>=0:
		var hand_vector := sk.get_bone_global_pose(middle).origin-sk.get_bone_global_pose(hand).origin
		rotate_sword_joint(sk,hand,hand_vector,lower_goal,0.85)
	if striking: return
	var hand_world := sk.global_transform*sk.get_bone_global_pose(hand)
	var palm := hand_world.origin
	if middle>=0: palm = palm.lerp(sk.to_global(sk.get_bone_global_pose(middle).origin),0.72)
	# In the reference stance the blade faces forward and up, away from the leg.
	var blade_axis := (sk.global_basis*(forward*0.78+up*0.62+side*0.15)).normalized()
	var world_side := (sk.global_basis*side).normalized()
	var blade_right := (world_side-blade_axis*world_side.dot(blade_axis)).normalized()
	if blade_right.length_squared()<0.01: blade_right = Vector3.UP.cross(blade_axis).normalized()
	var blade_up := blade_axis.cross(blade_right).normalized()
	# Rotate 90 degrees about the blade length, not end-for-end: edge upright.
	var desired := Transform3D((Basis(blade_axis,PI*0.5)*Basis(blade_right,blade_up,blade_axis)).scaled(Vector3.ONE*0.62),palm)
	# Local grip is preserved during the combo, so the sword rotates with the hand.
	grip.transform = hand_world.affine_inverse()*desired

func equip_sword(bot: Node3D, enabled: bool) -> void:
	if not is_instance_valid(bot): return
	var skeletons := bot.find_children("*","Skeleton3D",true,false)
	if skeletons.is_empty(): return
	var sk: Skeleton3D = skeletons[0]
	var old := sk.get_node_or_null("OneHandSword")
	if is_instance_valid(old):
		sk.remove_child(old)
		old.queue_free()
	bot.set_meta("sword_equipped",false)
	if bot==models.get("Avatar"):
		sword_next_strike=0
		sword_last_strike_ms=-10000
	if not enabled: return
	var hand := find_compatible_bone(sk,"mixamorig_RightHand")
	if hand<0: return
	var scene := load("res://assets/metin2atlas-3230-gloom-dragon-blade.glb") as PackedScene
	if scene==null: return
	var attachment := BoneAttachment3D.new()
	attachment.name = "OneHandSword"
	sk.add_child(attachment)
	attachment.bone_name = sk.get_bone_name(hand)
	var grip := Node3D.new()
	grip.name = "SwordGrip"
	attachment.add_child(grip)
	var blade := scene.instantiate() as Node3D
	if blade==null:
		attachment.queue_free()
		return
	blade.name = "SwordModel"
	grip.add_child(blade)
	# GLB mesh points along its native +Z, with a -90 degree X node rotation.
	# Normalize the mesh axes and center the narrow handle (z=-0.16) at the grip.
	var mesh_node := blade as MeshInstance3D
	if mesh_node==null:
		var meshes := blade.find_children("*","MeshInstance3D",true,false)
		if not meshes.is_empty(): mesh_node = meshes[0] as MeshInstance3D
	if is_instance_valid(mesh_node):
		var mesh_relative := grip.global_transform.affine_inverse()*mesh_node.global_transform
		blade.transform = Transform3D(Basis.IDENTITY,Vector3(0,0,0.16))*mesh_relative.affine_inverse()*blade.transform
	var hand_world := sk.global_transform*sk.get_bone_global_pose(hand)
	var unit_scale := hand_world.basis.get_scale()
	grip.scale = Vector3(0.62/maxf(absf(unit_scale.x),0.0001),0.62/maxf(absf(unit_scale.y),0.0001),0.62/maxf(absf(unit_scale.z),0.0001))
	bot.set_meta("sword_equipped",true)
	var aps := bot.find_children("*","AnimationPlayer",true,false)
	if not aps.is_empty(): apply_sword_carry_pose(bot,aps[0] as AnimationPlayer,sk)

func show_gear(actor: Node3D, data: Dictionary):
	var flags: Dictionary = data.get("gear",{}).duplicate()
	flags["weapon"] = int(data.get("weapon",0))
	flags["armor"] = int(data.get("armor",0))
	var bot: Node3D = rifle_mode.find_bot(actor)
	if is_instance_valid(bot):
		var sword_on: bool = bool(flags.get("sword",0)) and not bool(flags["weapon"])
		if sword_equipped(bot)!=sword_on:
			if actor==player:
				bot_combo_serial += 1
				attack_anim_until = 0
				attack_cooldown = 0.0
			equip_sword(bot,sword_on)
		var equipped: bool = bool(flags["weapon"])
		if rifle_mode.is_equipped(bot) != equipped:
			if actor == player:
				bot_combo_serial += 1
				attack_anim_until = 0
				attack_cooldown = 0.0
				if not equipped: rifle_mode.cancel_reload(bot)
			rifle_mode.equip(self,bot,equipped)
			signature_reset_gear(actor)
	var ranks: Dictionary = data.get("ranks",{})
	var signature := JSON.stringify([flags,ranks])
	if actor.get_meta("gear_signature","") == signature: return
	actor.set_meta("gear_signature",signature)
	var old := actor.get_node_or_null("VisibleGear")
	if old: actor.remove_child(old); old.queue_free()
	var holder := Node3D.new()
	holder.name = "VisibleGear"
	actor.add_child(holder)
	var parts := {
		"weapon":[Vector3(0.43,0.85,0.12),Vector3(0.07,0.85,0.10)],
		"armor":[Vector3(0,1.22,0),Vector3(0.52,0.42,0.28)],
		"helmet":[Vector3(0,1.72,0),Vector3(0.34,0.22,0.34)],
		"boots":[Vector3(0.17,0.13,0),Vector3(0.18,0.24,0.28)],
		"gloves":[Vector3(0.43,0.85,0),Vector3(0.14,0.18,0.14)],
		"necklace":[Vector3(0,1.43,0.17),Vector3(0.16,0.05,0.05)],
		"ring":[Vector3(0.43,0.77,0.07),Vector3(0.06,0.04,0.06)],
		"bracelet":[Vector3(-0.43,0.94,0),Vector3(0.15,0.06,0.15)],
		"shield":[Vector3(-0.48,1.0,0.12),Vector3(0.35,0.55,0.09)]}
	for key in parts:
		if not int(flags.get(key,0)): continue
		if key == "weapon" and is_instance_valid(bot): continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = equipment_mesh(key,parts[key][1])
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("c9a45a") if key in ["ring","necklace","bracelet"] else Color("8b9ba9")
		mat.metallic = 0.65
		mesh.material_override = mat
		holder.add_child(mesh)
		mesh.position = parts[key][0]
		var rank := int(ranks.get(key,1))
		if rank >= 7: refinement_glow(mesh,mat,rank)
		if key == "weapon":
			add_gear_detail(mesh,Vector3(0,-0.39,0),Vector3(0.25,0.045,0.09),Color("c5a052"))
			add_gear_detail(mesh,Vector3(0,-0.49,0),Vector3(0.055,0.18,0.06),Color("493323"))
		if key == "shield":
			add_gear_detail(mesh,Vector3(0,0,0.065),Vector3(0.09,0.09,0.06),Color("c5a052"))
		if key in ["boots","gloves"]:
			var other := mesh.duplicate() as MeshInstance3D
			holder.add_child(other)
			other.position.x *= -1

func equipment_mesh(kind: String, dimensions: Vector3) -> Mesh:
	if kind in ["ring","bracelet","necklace"]:
		var torus := TorusMesh.new()
		torus.inner_radius = dimensions.x*0.30
		torus.outer_radius = dimensions.x*0.50
		return torus
	if kind in ["helmet","armor","gloves","boots","shield"]:
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		var arrays := sphere.get_mesh_arrays()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in range(vertices.size()): vertices[i] *= dimensions
		arrays[Mesh.ARRAY_VERTEX] = vertices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return result
	var blade := PrismMesh.new()
	blade.size = dimensions
	return blade
func add_gear_detail(parent: Node3D, offset: Vector3, dimensions: Vector3, color: Color):
	var detail := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	detail.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.5
	detail.material_override = mat
	parent.add_child(detail)
	detail.position = offset

func refinement_glow(mesh: MeshInstance3D, mat: StandardMaterial3D, rank: int):
	mat.emission_enabled = true
	mat.emission = Color("ffd36a")
	mat.emission_energy_multiplier = 0.22 if rank == 7 else (0.55 if rank == 8 else 1.15)
	var sparks := GPUParticles3D.new()
	sparks.amount = 6 if rank == 7 else (14 if rank == 8 else 32)
	sparks.lifetime = 0.65
	sparks.local_coords = true
	sparks.visibility_aabb = AABB(Vector3(-2,-2,-2),Vector3(4,4,4))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = mesh.mesh.get_aabb().size * 0.5
	motion.direction = Vector3.UP
	motion.spread = 85.0
	motion.initial_velocity_min = 0.12
	motion.initial_velocity_max = 0.45 if rank < 9 else 0.85
	motion.gravity = Vector3(0,-0.35,0)
	motion.scale_min = 0.45
	motion.scale_max = 1.0
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1,0.95,0.55,1),Color(1,0.55,0.08,0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	motion.color_ramp = ramp
	sparks.process_material = motion
	var dot := QuadMesh.new()
	dot.size = Vector2(0.025,0.025) if rank < 9 else Vector2(0.045,0.045)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gold.vertex_color_use_as_albedo = true
	gold.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gold.emission_enabled = true
	gold.emission = Color("ffce55")
	dot.material = gold
	sparks.draw_pass_1 = dot
	mesh.add_child(sparks)
	sparks.emitting = true


# Valoria: procedural oriental-fantasy starter town.
func create_river_landscape() -> void:
	# Área natural construída na faixa marrom ao fundo de Valoria,
	# mantendo livre o gramado de circulação e as construções da cidade.
	var water_shader := Shader.new()
	water_shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 water_color : source_color = vec4(0.035,0.30,0.43,1.0);
uniform float flow_speed = 1.0;
void fragment() {
	vec2 p = UV * vec2(30.0, 18.0);
	float wave_a = sin(p.x * 1.4 + TIME * flow_speed * 1.8 + sin(p.y * 0.5));
	float wave_b = sin(p.y * 2.2 - TIME * flow_speed * 2.4 + wave_a);
	float foam = smoothstep(0.72, 0.98, wave_a * wave_b);
	ALBEDO = mix(water_color.rgb, vec3(0.72,0.91,0.96), foam * 0.48);
	NORMAL_MAP = vec3(0.5 + wave_a*0.12, 0.5 + wave_b*0.12, 1.0);
	ROUGHNESS = 0.2;
	SPECULAR = 0.65;
}
"""
	var lake_material := ShaderMaterial.new()
	lake_material.shader = water_shader
	lake_material.set_shader_parameter("water_color",Color(0.035,0.30,0.43,1.0))
	lake_material.set_shader_parameter("flow_speed",0.75)
	var lake := map_box("ValoriaLake",Vector3(0,0.035,-79),Vector3(118,0.07,34),Color("17647b"),false)
	lake.material_override = lake_material
	# Canal estreito liga a lagoa à queda d'água, sem avançar sobre a praça.
	var channel := map_box("ValoriaRiverChannel",Vector3(0,0.04,-48),Vector3(13,0.08,30),Color("17647b"),false)
	channel.material_override = lake_material
	# Queda vertical visível na borda norte da lagoa.
	var fall_material := lake_material.duplicate() as ShaderMaterial
	fall_material.set_shader_parameter("water_color",Color(0.42,0.76,0.86,1.0))
	fall_material.set_shader_parameter("flow_speed",3.2)
	var waterfall := map_box("ValoriaWaterfall",Vector3(0,7.0,-98),Vector3(34,14,0.28),Color("72b9ce"),false)
	waterfall.material_override = fall_material
	var splash_material := StandardMaterial3D.new()
	splash_material.albedo_color = Color(0.72,0.9,0.96,0.78)
	splash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	splash_material.emission_enabled = true
	splash_material.emission = Color(0.18,0.42,0.52)
	var splash := map_box("WaterfallFoam",Vector3(0,0.16,-96.8),Vector3(38,0.12,2.8),Color.WHITE,false)
	splash.material_override = splash_material
	# Lagoa e canal livres de pedras soltas no piso.
	# Paredões laterais atrás da queda, como moldura natural da cachoeira.
	for side in [-1.0,1.0]:
		var cliff := MeshInstance3D.new()
		var cliff_mesh := SphereMesh.new()
		cliff_mesh.radial_segments = 12
		cliff_mesh.rings = 8
		cliff.mesh = cliff_mesh
		cliff.material_override = valoria_visual.material("rock_wall_10",Color(0.72,0.75,0.71),0.25)
		add_child(cliff)
		cliff.position = Vector3(side*23.0,6.0,-101.0)
		cliff.scale = Vector3(13.0,13.0,9.0)
	# Mantém o rio e a queda d'água livres, sem a ponte/estrutura marrom e sem letreiro.

func create_valoria():
	create_river_landscape()
	var stone := Color("343b43")
	var dark_stone := Color("202832")
	var roof := Color("171f2b")
	var gold := Color("a77b3e")
	var wood := Color("493329")
	var red := Color("6e2028")
	# Main raised courtyard and the road leading to the temple.
	map_box("Courtyard", Vector3(0,-0.195,0), Vector3(34,0.45,34), stone)
	map_box("TempleRoad", Vector3(0,-0.09,-18), Vector3(12,0.3,24), dark_stone)
	## Continuous paving avoids overlapping decorative road surfaces.
	# Entrance stairs.
	# Decorative steps sit over a continuous walkable ramp; they do not block the player.
	for i in range(5):
		map_box("TempleStep", Vector3(0,0.99-float(i)*0.22,-26.0+float(i)*1.0), Vector3(12.0,0.22,1.0), dark_stone, false)
	var ramp_body := StaticBody3D.new()
	ramp_body.name = "TempleAccessRamp"
	ramp_body.position = Vector3(0,0.43,-23.5)
	ramp_body.rotation.x = atan(1.1/6.0)
	var ramp_collision := CollisionShape3D.new()
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = Vector3(12.0,0.22,6.2)
	ramp_collision.shape = ramp_shape
	ramp_body.add_child(ramp_collision)
	add_child(ramp_body)
	# Main temple platform, columns and walls.
	var imported_shrine: bool = valoria_visual.install_shrine(self)
	map_box("TempleFoundation", Vector3(0,0.55,-34), Vector3(22,1.1,15), dark_stone)
	map_box("TempleBackWall", Vector3(0,5.1,-40.5), Vector3(19,7.0,1.0), wood).visible = not imported_shrine
	map_box("TempleLeftWall", Vector3(-9.5,4.0,-34), Vector3(1.0,5.5,13), wood).visible = not imported_shrine
	map_box("TempleRightWall", Vector3(9.5,4.0,-34), Vector3(1.0,5.5,13), wood).visible = not imported_shrine
	for x in [-8.0,-4.0,4.0,8.0]:
		map_box("TempleColumn", Vector3(x,4.0,-28.2), Vector3(0.9,6.2,0.9), red).visible = not imported_shrine
		map_box("ColumnBase", Vector3(x,1.1,-28.2), Vector3(1.5,0.8,1.5), gold).visible = not imported_shrine
	# Portão japonês decorativo; acesso controlado pelo NPC guardião.
	if not imported_shrine:
		castle_portal(Vector3(0,3.6,-30.5),Vector3(0,0.2,70))
	create_portal_guard()
	create_test_monster()
	create_ammo_shop()
	for x in [-8.0,-4.0,4.0,8.0]:
		temple_lantern(Vector3(x,3.1,-27.5))
	for x in [-5.0,5.0]:
		temple_lantern(Vector3(x,1.8,-26.5))
	temple_light(Vector3(0,5,-34),Color("ffd08a"),2.0,15.0)
	temple_light(Vector3(0,4,-37),Color("e6a45c"),0.85,9.0)
	# Three-tier oriental roof with raised eaves and gold ridge.
	for tier in range(0 if imported_shrine else 3):
		var y := 8.0+float(tier)*2.0
		var width := 23.0-float(tier)*3.3
		var depth := 16.0-float(tier)*2.4
		map_box("PagodaRoof", Vector3(0,y,-34), Vector3(width,0.55,depth), roof, false)
		valoria_visual.roof_details(self,y,width,depth)
		map_box("RoofGoldRidge", Vector3(0,y+0.35,-34), Vector3(width*0.52,0.12,0.22), gold, false)
		for side in [-1.0,1.0]:
			var eave := map_box("RaisedEave", Vector3(side*(width*0.5-0.4),y+0.45,-34), Vector3(0.65,0.7,depth), roof, false)
			eave.rotation.z = -side*0.10
	# Separate interior on the same map, preserving network coordinates.
	map_box("HallFloor",Vector3(0,0.1,70),Vector3(24,0.2,24),stone)
	for x in [-12.0,12.0]:
		map_box("HallWall",Vector3(x,4,70),Vector3(1,8,24),dark_stone)
	for z in [58.0,82.0]:
		map_box("HallWall",Vector3(0,4,z),Vector3(24,8,1),dark_stone)
	for x in [-8.0,8.0]:
		for z in [62.0,70.0,78.0]:
			map_box("HallColumn",Vector3(x,4,z),Vector3(1.2,8,1.2),stone)
	map_box("HallCeiling",Vector3(0,8,70),Vector3(24,0.5,24),dark_stone)
	castle_portal(Vector3(0,2.6,80),Vector3(0,1.2,-35))
	# Entrance gate in front of the courtyard.
	for x in [-7.0,7.0]:
		map_box("GatePost", Vector3(x,3.3,12.0), Vector3(1.25,6.5,1.25), red)
		map_box("GateFoot", Vector3(x,0.55,12.0), Vector3(2.0,1.0,2.0), gold)
	map_box("GateBeam", Vector3(0,6.5,12.0), Vector3(17,1.0,1.8), wood)
	map_box("GateRoof", Vector3(0,7.25,12.0), Vector3(20,0.45,3.2), roof, false)
	# Side buildings: market stalls and small houses.
	for side in [-1.0,1.0]:
		for i in range(3):
			var z := 5.0-float(i)*10.0
			var x: float = float(side) * 19.0
			var house: Node3D = valoria_visual.place_model(self,"japanese_house.glb","ValoriaHouse"+str(int(side))+"_"+str(i),Vector3(x,0,z),Vector3(7.2,5.8,7.2),-float(side)*PI/2.0)
			map_box("TownHouse", Vector3(x,2.0,z), Vector3(7,4,7), wood).visible = house == null
			if house == null:
				map_box("HouseRoof", Vector3(x,4.5,z), Vector3(8.5,0.55,8.5), roof, false)
				map_box("HouseDoor", Vector3(x,1.1,z+3.56), Vector3(1.6,2.2,0.18), dark_stone, false)
				map_box("HouseTrim", Vector3(x,3.25,z+3.7), Vector3(2.0,0.18,0.25), gold, false)
		valoria_visual.place_model(self,"japanese_market_stall.glb","ValoriaMarket"+str(int(side)),Vector3(float(side)*15.2,0.03,-8.7),Vector3(2.6,3.2,3.4),-float(side)*PI/2.0)
	# Courtyard lanterns and braziers.
	for x in [-12.0,12.0]:
		for z in [-12.0,2.0,15.0]:
			var stone_lamp: Node3D = valoria_visual.place_model(self,"japanese_stone_lantern.glb","ValoriaStoneLantern"+str(x)+"_"+str(z),Vector3(x,0.03,z),Vector3(1.3,2.8,1.3))
			map_box("LanternStand", Vector3(x,1.5,z), Vector3(0.65,3.0,0.65), dark_stone).visible = stone_lamp == null
			map_fire(Vector3(x,2.6,z))
	# Low boundary walls and decorative corner towers.
	for x in [-17.0,17.0]:
		map_box("CourtyardWall", Vector3(x,1.0,0), Vector3(0.8,2.0,33), dark_stone)
	for z in [-16.0,16.0]:
		for side in [-1.0,1.0]:
			map_box("CourtyardWall", Vector3(float(side)*10.5,1.0,z), Vector3(13,2.0,0.8), dark_stone)
	# Real rock textures on continuous irregular mountain meshes.
	valoria_visual.mountains(self)
	valoria_visual.landscape_props(self)
	# Spawn point and a short sign at the town entrance.
	map_box("WelcomeSign", Vector3(0,1.5,17.0), Vector3(4.5,2.8,0.35), wood, false)
	map_box("WelcomePlaque", Vector3(0,2.0,16.78), Vector3(3.6,0.8,0.12), gold, false)

var castle_materials := {}
var portal_lock_until := 0

func castle_stone(color: Color) -> StandardMaterial3D:
	if castle_materials.has(color):
		return castle_materials[color]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(0.25)
	mat.roughness = 0.95
	var img := Image.create(256,256,false,Image.FORMAT_RGB8)
	for y in range(256):
		for x in range(256):
			var row := y / 32
			var bx := (x + (int(row) % 2)*32) % 64
			var by := y % 32
			var grain := float((x*17+y*31+x*y*3)%23)/100.0
			var shade := 0.32 if bx < 2 or by < 2 else 0.64+grain
			img.set_pixel(x,y,Color(shade,shade,shade))
	img.generate_mipmaps()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.65,0.65,0.65)
	castle_materials[color] = mat
	return mat

func temple_light(pos: Vector3, tint: Color, energy: float, reach: float):
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	add_child(light)
	light.position = pos

func temple_lantern(pos: Vector3):
	var paper: Node3D = valoria_visual.place_model(self,"japanese_paper_lantern.glb","ValoriaPaperLantern"+str(pos),pos-Vector3(0,0.32,0),Vector3(0.62,0.78,0.62))
	if paper != null:
		if not OS.has_feature("mobile"):
			temple_light(pos+Vector3(0,0,0.35),Color("ffb965"),2.4,9.0)
		return
	var lamp := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.35,0.55,0.35)
	lamp.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ffd080")
	lamp.material_override = mat
	add_child(lamp)
	lamp.position = pos
	valoria_visual.lantern_housing(self,pos)
	if not OS.has_feature("mobile"):
		temple_light(pos,Color("ffc16b"),1.7,8.0)

func castle_tower(pos: Vector3, h: float, radius: float):
	var shaft := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = h
	cylinder.radial_segments = 20
	shaft.mesh = cylinder
	shaft.material_override = castle_stone(Color("65717e"))
	add_child(shaft)
	shaft.position = pos + Vector3(0,h*0.5,0)
	var roof := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = radius*1.25
	cone.height = radius*3.0
	cone.radial_segments = 20
	roof.mesh = cone
	roof.material_override = castle_stone(Color("273e59"))
	add_child(roof)
	roof.position = pos + Vector3(0,h+radius*1.5,0)
	for i in range(6):
		var angle := TAU*float(i)/6.0
		map_box("TowerTrim",pos+Vector3(cos(angle)*radius,h-0.5,sin(angle)*radius),Vector3(0.6,1.2,0.6),Color("9b9383"),false)

func castle_portal(pos: Vector3, _destination: Vector3):
	# Portão japonês decorativo: não teleporta por proximidade.
	# A viagem só acontece ao clicar no NPC guardião e confirmar.
	var red := Color("8b2635")
	var dark := Color("34242a")
	var gold := Color("c5a15b")
	for side in [-1.0,1.0]:
		map_box("ToriiPillar",pos+Vector3(side*3.0,-1.0,0),Vector3(0.7,5.2,0.8),red,false)
		map_box("ToriiFoot",pos+Vector3(side*3.0,-3.35,0),Vector3(1.25,0.45,1.25),dark,false)
	map_box("ToriiCrossbeam",pos+Vector3(0,1.9,0),Vector3(8.0,0.65,1.05),dark,false)
	map_box("ToriiTopBeam",pos+Vector3(0,2.45,0),Vector3(9.0,0.35,1.25),red,false)
	map_box("ToriiGoldTrim",pos+Vector3(0,2.12,-0.56),Vector3(7.4,0.12,0.08),gold,false)
	var sign := Label3D.new()
	sign.text = "PORTÃO • FALE COM O GUARDIÃO"
	sign.position = pos+Vector3(0,3.25,0)
	sign.font_size = 28
	sign.outline_size = 6
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(sign)
func map_box(label: String, pos: Vector3, size: Vector3, color: Color, solid: bool = true) -> MeshInstance3D:
	var body: Node3D = StaticBody3D.new() if solid else Node3D.new()
	body.name = label
	body.position = pos
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	var visual_mat: StandardMaterial3D = valoria_visual.for_box(label,color)
	mesh.material_override = visual_mat if visual_mat != null else (castle_stone(color) if label.begins_with("Castle") or label.begins_with("Hall") or label == "Battlement" else material)
	body.add_child(mesh)
	if solid:
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		collision.shape = box
		body.add_child(collision)
	add_child(body)
	return mesh

func map_fire(pos: Vector3):
	temple_lantern(pos)

func create_portal_guard():
	var path := "res://assets/portal_guard.fbx"
	if not ResourceLoader.exists(path):
		return
	var scene = load(path)
	if not scene is PackedScene:
		return
	var guard := scene.instantiate() as Node3D
	if guard == null:
		return
	add_child(guard)
	portal_guard = guard
	guard.position = Vector3(0.0,1.1,-28.0)
	guard.rotation.y = 0.0
	# Relax the Mixamo T-pose using local upper-arm bone rotations.
	for node in guard.find_children("*","Skeleton3D",true,false):
		var skeleton := node as Skeleton3D
		for i in range(skeleton.get_bone_count()):
			var bone_name := skeleton.get_bone_name(i).to_lower().replace("_","")
			if not (bone_name.ends_with("leftarm") or bone_name.ends_with("rightarm")):
				continue
			var rest := skeleton.get_bone_global_rest(i)
			var direction := rest.basis.y.normalized()
			for child in skeleton.get_bone_children(i):
				var offset := skeleton.get_bone_global_rest(child).origin - rest.origin
				if offset.length() > 0.001:
					direction = offset.normalized()
					break
			var target := Vector3(direction.x * 0.15,-1.0,0.0).normalized()
			var delta := Quaternion(direction,target)
			var local_delta := rest.basis.orthonormalized().inverse() * Basis(delta) * rest.basis.orthonormalized()
			skeleton.set_bone_pose_rotation(i,skeleton.get_bone_pose_rotation(i) * local_delta.get_rotation_quaternion())
	var tag := Label3D.new()
	tag.text = "Guardião do Portal"
	tag.position.y = 2.2
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	guard.add_child(tag)

func create_ammo_shop() -> void:
	var path := "res://assets/portal_guard.fbx"
	if not ResourceLoader.exists(path): return
	var scene := load(path) as PackedScene
	if scene == null: return
	ammo_shop_guard = scene.instantiate() as Node3D
	if ammo_shop_guard == null: return
	ammo_shop_guard.name = "AmmoShopNPC"
	add_child(ammo_shop_guard)
	ammo_shop_guard.position = Vector3(-14.0,0.03,-5.0)
	ammo_shop_guard.rotation.y = PI/2.0
	ammo_shop_guard.scale = Vector3.ONE*0.9
	for node in ammo_shop_guard.find_children("*","Skeleton3D",true,false):
		var sk := node as Skeleton3D
		for bone in range(sk.get_bone_count()):
			var name_lower := sk.get_bone_name(bone).to_lower().replace("_","")
			if not (name_lower.ends_with("leftarm") or name_lower.ends_with("rightarm")): continue
			var rest := sk.get_bone_global_rest(bone)
			var direction := rest.basis.y.normalized()
			for child in sk.get_bone_children(bone):
				var offset := sk.get_bone_global_rest(child).origin-rest.origin
				if offset.length()>0.001:
					direction = offset.normalized()
					break
			var target := Vector3(direction.x*0.15,-1,0).normalized()
			var local_delta := rest.basis.orthonormalized().inverse()*Basis(Quaternion(direction,target))*rest.basis.orthonormalized()
			sk.set_bone_pose_rotation(bone,sk.get_bone_pose_rotation(bone)*local_delta.get_rotation_quaternion())
	var tag := Label3D.new()
	tag.text = "LOJA\nM4 • Munição"
	tag.position.y = 2.35
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 44
	tag.outline_size = 8
	ammo_shop_guard.add_child(tag)

func near_ammo_shop() -> bool:
	return current_map=="valoria" and is_instance_valid(ammo_shop_guard) and player.global_position.distance_to(ammo_shop_guard.global_position)<=6.0 and not (is_instance_valid(net) and net.cloud_active and net.health<=0)

func create_test_monster() -> void:
	var path := "res://assets/portal_guard.fbx"
	if not ResourceLoader.exists(path):
		push_warning("Modelo do monstro de teste não encontrado.")
		return
	var scene = load(path)
	if not scene is PackedScene:
		push_warning("Não foi possível importar o modelo do monstro de teste.")
		return
	var monster := scene.instantiate() as Node3D
	if monster == null:
		return
	monster.set_script(load("res://test_monster.gd"))
	add_child(monster)
	# Side of the eastern house facing the courtyard; leave room to walk and fight.
	# Courtyard top: -0.195 + 0.45 / 2 = 0.03. House inner face: x=15.5.
	monster.position = Vector3(14.0, 0.03, -5.0)
	monster.rotation.y = -PI / 2.0
	monster.scale = Vector3.ONE * 0.9
	# Baixa levemente os braços do modelo de teste para não deixá-lo em T-pose.
	for node in monster.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		for i in range(skeleton.get_bone_count()):
			var bone_name := skeleton.get_bone_name(i).to_lower().replace("_", "")
			if not (bone_name.ends_with("leftarm") or bone_name.ends_with("rightarm")):
				continue
			var rest := skeleton.get_bone_global_rest(i)
			var direction := rest.basis.y.normalized()
			for child in skeleton.get_bone_children(i):
				var offset := skeleton.get_bone_global_rest(child).origin - rest.origin
				if offset.length() > 0.001:
					direction = offset.normalized()
					break
			var target := Vector3(direction.x * 0.15, -1.0, 0.0).normalized()
			var delta := Quaternion(direction, target)
			var local_delta := rest.basis.orthonormalized().inverse() * Basis(delta) * rest.basis.orthonormalized()
			skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i) * local_delta.get_rotation_quaternion())
	# Correct small differences in the imported FBX mesh origin, not the map height.
	var lowest_y := INF
	for node in monster.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null: continue
		var bounds: AABB = part.global_transform * part.get_aabb()
		if bounds.size.y > 0.001:
			lowest_y = minf(lowest_y,bounds.position.y)
	if is_finite(lowest_y) and absf(lowest_y-0.03) < 0.5:
		monster.position.y += 0.03-lowest_y

func create_boss_map() -> void:
	# Novo mapa aberto, com a mesma área útil (48 x 48), sem construções,
	# paredes ou pilares. Mantém somente o portal e o NPC de retorno.
	map_box("BossMapFloor",BOSS_CENTER + Vector3(0,-0.25,0),Vector3(500,0.5,500),Color("34313d"))
	create_boss_portal()
	create_boss_return_guard()
	zombie_arena = preload("res://zombie_arena.gd").new()
	zombie_arena.name = "ZombieArena"
	zombie_arena.world = self
	add_child(zombie_arena)

func create_boss_portal() -> void:
	# Portal by gneissler (CC BY 4.0). Original asset and animation preserved.
	# The model base reaches y=-1.679 in source coordinates; bring it to the map floor.
	var path := "res://assets/portal_fixed.glb"
	if not ResourceLoader.exists(path):
		push_warning("Portal novo não encontrado.")
		return
	var scene := load(path) as PackedScene
	if scene == null: return
	var portal := scene.instantiate() as Node3D
	if portal == null: return
	var holder := Node3D.new()
	holder.name = "BossAnimatedPortal"
	add_child(holder)
	holder.position = BOSS_CENTER + Vector3(0,0,-12.5)
	portal.name = "PortalModel"
	holder.add_child(portal)
	# Restore the original structure size; prepare_portal.py fixes only oversized green meshes.
	holder.scale = Vector3.ONE * 0.70
	portal.position.y = 1.679
	for node in portal.find_children("*","AnimationPlayer",true,false):
		var ap := node as AnimationPlayer
		for clip in ap.get_animation_list():
			if clip == "RESET": continue
			var anim := ap.get_animation(clip)
			anim.loop_mode = Animation.LOOP_LINEAR
			ap.play(clip)
			break
	# Decorative only: the existing return NPC remains responsible for teleporting.

func create_boss_return_guard() -> void:
	var path := "res://assets/portal_guard.fbx"
	if not ResourceLoader.exists(path):
		push_warning("Modelo do teleportador de retorno não encontrado.")
		return
	var scene = load(path)
	if not scene is PackedScene:
		return
	boss_return_guard = scene.instantiate() as Node3D
	if boss_return_guard == null:
		return
	add_child(boss_return_guard)
	boss_return_guard.position = BOSS_CENTER + Vector3(0,1.0,-9)
	boss_return_guard.rotation.y = PI
	var tag := Label3D.new()
	tag.text = "Teleportador • Voltar para Valoria"
	tag.position.y = 2.2
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	boss_return_guard.add_child(tag)

func try_guard_click(screen_pos: Vector2) -> bool:
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return true
	var chosen: Node3D = null
	var destination := ""
	var best_distance := 30.0 if OS.get_name() == "Android" else 105.0
	for entry in [{"node":portal_guard,"destination":"bosses"},{"node":boss_return_guard,"destination":"valoria"},{"node":ammo_shop_guard,"destination":"shop"}]:
		var guard: Node3D = entry.node
		if not is_instance_valid(guard):
			continue
		if player.global_position.distance_to(guard.global_position) > (3.0 if OS.get_name() == "Android" else 12.0):
			continue
		var target := guard.global_position + Vector3(0,0.9,0)
		if camera.is_position_behind(target):
			continue
		var screen_distance := camera.unproject_position(target).distance_to(screen_pos)
		if screen_distance < best_distance:
			best_distance = screen_distance
			chosen = guard
			destination = str(entry.destination)
	if not is_instance_valid(chosen):
		return false
	if destination=="shop":
		if not near_ammo_shop(): return false
		for child in get_children():
			if child is CanvasLayer and child.has_method("open_ammo_shop"):
				child.open_ammo_shop()
				return true
		return false
	if is_instance_valid(portal_dialog):
		portal_dialog.queue_free()
	portal_dialog = ConfirmationDialog.new()
	portal_dialog.title = "Teleportador"
	portal_dialog.dialog_text = "Viajar para o Mapa dos Bosses?" if destination == "bosses" else "Voltar para Valoria?"
	portal_dialog.ok_button_text = "Viajar" if destination == "bosses" else "Voltar"
	portal_dialog.cancel_button_text = "Cancelar"
	add_child(portal_dialog)
	portal_dialog.confirmed.connect(func(): travel_to_map(destination))
	portal_dialog.popup_centered(Vector2i(340,160))
	return true

func travel_to_map(destination: String) -> void:
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	var next_map := "bosses" if destination == "bosses" else "valoria"
	if next_map == current_map:
		return
	bot_combo_serial += 1
	attack_anim_until = 0
	attack_cooldown = 0.0
	current_map = next_map
	apply_map_atmosphere()
	if is_instance_valid(zombie_arena): zombie_arena.clear()
	end_touch_attack()
	mouse_attack_active = false
	player.velocity = Vector3.ZERO
	click_moving = false
	auto_attack = false
	combat_target = null
	selected_remote_id = ""
	if current_map == "bosses":
		player.global_position = BOSS_CENTER + Vector3(0,0.75,0)
		# Spawn voltado para o portal/NPC de retorno.
		player.rotation.y = PI
	else:
		player.global_position = Vector3(0,0.75,0)
		player.rotation.y = 0.0
	pivot.position = player.position + Vector3(0,1.5,0)
	portal_lock_until = Time.get_ticks_msec()+2500
	if is_instance_valid(target_marker):
		target_marker.visible = false
	if net != null and net.has_method("map_changed"):
		net.map_changed()

func click_world(screen_pos: Vector2, allow_ground: bool = true, mobile_interaction: bool = false):
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	var origin := camera.project_ray_origin(screen_pos)
	var end := origin+camera.project_ray_normal(screen_pos)*300.0
	var query := PhysicsRayQueryParameters3D.create(origin,end)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	combat_target = null
	selected_remote_id = ""
	var candidates := get_tree().get_nodes_in_group("attackable")
	if (free_combat or mobile_interaction) and is_instance_valid(net):
		for entry in net.remotes.values(): candidates.append(entry.node)
	var nearest := 45.0
	for candidate in candidates:
		if not candidate is Node3D or candidate == player or not target_is_alive(candidate): continue
		var point: Vector3 = candidate.global_position+Vector3.UP
		if candidate.get_meta("boss_target",false): point.y += 1.5
		if camera.is_position_behind(point): continue
		var d := camera.unproject_position(point).distance_to(screen_pos)
		if candidate.get_meta("boss_target",false):
			var top := camera.unproject_position(candidate.global_position+Vector3.UP*5.0)
			var bottom := camera.unproject_position(candidate.global_position)
			var center := camera.unproject_position(point)
			if absf(screen_pos.x-center.x)<maxf(45.0,top.distance_to(bottom)*0.35) and screen_pos.y>=minf(top.y,bottom.y) and screen_pos.y<=maxf(top.y,bottom.y): d=0.0
		if d<nearest:
			nearest = d
			combat_target = candidate
	if is_instance_valid(combat_target):
		if mobile_interaction and not combat_target.is_in_group("attackable"):
			if select_remote_at(screen_pos,true): return
		click_destination = combat_target.global_position
		click_moving = not rifle_mode.is_equipped(models.get("Avatar"))
		auto_attack = combat_target.get_meta("boss_target",false) or not (current_map == "bosses" and combat_target.has_meta("zombie_mob") and sword_equipped(models.get("Avatar")))
		if combat_target.get_meta("boss_target",false):
			target_marker.visible=true
			target_marker.global_position=combat_target.global_position+Vector3(0,0.045,0)
	elif allow_ground and not hit.is_empty():
		auto_attack = false
		click_destination = hit.position
		click_moving = true

func cast_spell(index: int, actor: Node3D = null, apply_damage: bool = true) -> void:
	if is_instance_valid(actor) and bool(actor.get_meta("is_dead",false)): return
	if (not is_instance_valid(actor) or actor == player) and is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	if not is_instance_valid(spell_system):
		return
	var caster := actor if is_instance_valid(actor) else player
	var target: Node3D = combat_target if is_instance_valid(combat_target) else null
	if target == null:
		var nearest := 14.0
		for candidate in get_tree().get_nodes_in_group("attackable"):
			if candidate is Node3D and candidate != caster and candidate.is_visible_in_tree():
				var d := caster.global_position.distance_to(candidate.global_position)
				if d < nearest:
					nearest = d
					target = candidate
	spell_system.cast(index,caster,target,apply_damage)

func apply_graphics(quality: int) -> void:
	graphics_quality = clampi(quality,0,3)
	var q := graphics_quality
	graphics_sun.shadow_enabled = q >= 1
	graphics_sun.directional_shadow_max_distance = [25.0,45.0,80.0,120.0][q]
	graphics_sun.light_color = Color(1.0,0.93,0.81)
	graphics_sun.light_energy = 1.15
	graphics_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	graphics_environment.ambient_light_color = Color(0.70,0.80,0.94)
	graphics_environment.ambient_light_energy = 0.65
	graphics_environment.fog_enabled = q >= 1
	graphics_environment.fog_density = 0.002
	graphics_environment.adjustment_enabled = q >= 2
	graphics_environment.adjustment_contrast = 1.08
	graphics_environment.adjustment_saturation = 1.10
	apply_map_atmosphere()
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED,Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][q]
	var cfg := ConfigFile.new()
	cfg.set_value("graphics","quality",q)
	cfg.save("user://graphics.cfg")

func apply_map_atmosphere() -> void:
	if not is_instance_valid(graphics_environment) or not is_instance_valid(graphics_sun): return
	var city := current_map=="valoria"
	graphics_environment.sky.sky_material = city_sky_material if city else default_sky_material
	var sky_mat := default_sky_material
	if sky_mat != null:
		sky_mat.sky_top_color = Color("343b49") if city else Color(0.19,0.43,0.72)
		sky_mat.sky_horizon_color = Color("74777c") if city else Color(0.77,0.85,0.91)
		sky_mat.ground_bottom_color = Color("292d33") if city else Color("4a5362")
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	graphics_sun.light_color = Color("bdccec") if city else Color(1.0,0.93,0.81)
	graphics_sun.light_energy = 0.65 if city else 1.15
	graphics_sun.rotation_degrees = Vector3(-32,-40,0) if city else Vector3(-55,-35,0)
	graphics_environment.ambient_light_color = Color("aab5d0") if city else Color(0.70,0.80,0.94)
	graphics_environment.ambient_light_energy = 0.55 if city else 0.65
	graphics_environment.fog_light_color = Color("353f53") if city else Color(0.72,0.82,0.91)
	graphics_environment.fog_density = 0.003 if city else 0.002
	graphics_environment.adjustment_saturation = 0.90 if city else 1.10
	graphics_environment.adjustment_contrast = 1.08
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		graphics_environment.ssao_enabled = city and graphics_quality>=2
		graphics_environment.ssil_enabled = city and graphics_quality>=3
		graphics_environment.glow_enabled = city and graphics_quality>=2
		graphics_environment.ssr_enabled = city and graphics_quality>=2
	if city and not OS.has_feature("mobile"):
		graphics_sun.directional_shadow_max_distance = [25.0,70.0,110.0,160.0][graphics_quality]

func play_real_crouch(actor: Node3D, state: String) -> bool:
	if state not in ["CrouchIdle","CrouchWalk"]: return false
	var aps := actor.find_children("*","AnimationPlayer",true,false)
	var target_skeletons := actor.find_children("*","Skeleton3D",true,false)
	if aps.is_empty() or target_skeletons.is_empty(): return false
	var ap: AnimationPlayer = aps[0]
	var target: Skeleton3D = target_skeletons[0]
	var root: Node = ap.get_node_or_null(ap.root_node)
	if root == null: root = actor
	var library_name := "crouch"
	if not ap.has_animation_library(library_name):
		var library := AnimationLibrary.new()
		var sources := {
			"CrouchIdle":"res://assets/animations/agent/Crouch Idle.fbx",
			"CrouchWalk":"res://assets/animations/agent/Crouched Walking.fbx"
		}
		for clip_name in sources:
			var packed = load(sources[clip_name])
			if not packed is PackedScene: continue
			var source: Node = packed.instantiate()
			var source_aps := source.find_children("*","AnimationPlayer",true,false)
			var source_skeletons := source.find_children("*","Skeleton3D",true,false)
			if source_aps.is_empty() or source_skeletons.is_empty():
				source.free()
				continue
			var source_ap: AnimationPlayer = source_aps[0]
			var source_skeleton: Skeleton3D = source_skeletons[0]
			var original: Animation = null
			for source_name in source_ap.get_animation_list():
				if source_name != "RESET":
					original = source_ap.get_animation(source_name)
					break
			if original == null:
				source.free()
				continue
			var clip := Animation.new()
			clip.length = original.length
			clip.loop_mode = Animation.LOOP_LINEAR
			for track in range(original.get_track_count()):
				var track_type := original.track_get_type(track)
				if track_type not in [Animation.TYPE_ROTATION_3D,Animation.TYPE_POSITION_3D]:
					continue
				var path: NodePath = original.track_get_path(track)
				if path.get_subname_count() == 0: continue
				var source_bone_name := String(path.get_subname(path.get_subname_count()-1))
				var source_index := source_skeleton.find_bone(source_bone_name)
				var target_index := find_compatible_bone(target,source_bone_name)
				if source_index < 0 or target_index < 0: continue
				var target_bone_name := String(target.get_bone_name(target_index))
				var source_rest: Transform3D = source_skeleton.get_bone_rest(source_index)
				var target_rest: Transform3D = target.get_bone_rest(target_index)
				var correction: Basis = target_rest.basis * source_rest.basis.inverse()
				var new_track := clip.add_track(track_type)
				clip.track_set_path(new_track,NodePath(str(root.get_path_to(target))+":"+target_bone_name))
				for key in range(original.track_get_key_count(track)):
					var key_time := original.track_get_key_time(track,key)
					var value = original.track_get_key_value(track,key)
					if track_type == Animation.TYPE_ROTATION_3D:
						var source_q: Quaternion = value
						var delta_q := source_rest.basis.get_rotation_quaternion().inverse() * source_q
						var target_q := target_rest.basis.get_rotation_quaternion() * delta_q
						clip.track_insert_key(new_track,key_time,target_q.normalized())
					else:
						var delta_p: Vector3 = value - source_rest.origin
						clip.track_insert_key(new_track,key_time,target_rest.origin + correction * delta_p)
			if clip.get_track_count() >= 8:
				library.add_animation(clip_name,clip)
			source.free()
		if library.get_animation_list().is_empty():
			return false
		ap.add_animation_library(library_name,library)
	var desired := library_name + "/" + state
	if not ap.has_animation(desired): return false
	ap.get_animation(desired).loop_mode = Animation.LOOP_LINEAR
	if ap.current_animation != desired or not ap.is_playing():
		ap.play(desired,0.12,1.0)
	ap.speed_scale = 1.0
	return true
