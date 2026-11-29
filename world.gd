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
var using_agent := false
var brute_attack_index := 0
var current := ""
var admin_animation_until: int = 0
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
var touch_run := false
var crouching := false

func toggle_crouch():
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	crouching = not crouching

var touch_jump := false
var attack_anim_until: int = 0
var damage_anim_until: int = 0
var attack_cooldown := 0.0
var portal_guard: Node3D
var boss_return_guard: Node3D
var portal_dialog: ConfirmationDialog
var current_map: String = "valoria"
const BOSS_CENTER := Vector3(1000,0,1000)
const BOSS_HALF := 250.0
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
	apply_graphics(int(graphics_config.get_value("graphics","quality",1)))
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
	mesh.material_override = mat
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
	var avatar_id := str(get_tree().get_meta("selected_avatar","whiteclown"))
	if avatar_id == "warrior_m": avatar_id = "sura"
	if avatar_id == "secret_agent" and ResourceLoader.exists("res://assets/The_Secret_Agent.glb"):
		var agent_scene = load("res://assets/The_Secret_Agent.glb")
		if agent_scene is PackedScene:
			var agent: Node3D = agent_scene.instantiate() as Node3D
			if agent != null:
				player.add_child(agent)
				models["Avatar"] = agent
				using_agent = true
	if using_agent:
		setup_agent_external_animations()
	elif avatar_id in ["whiteclown","sura"]:
		# Carrega somente o Idle ao entrar. Caminhada, corrida e ataques são
		# carregados sob demanda para reduzir o pico de memória no Windows.
		using_brute = true
		brute_motion_paths = {
			"Idle":"Idle.fbx",
			"Walking":"Walking.fbx",
			"Running":"Running.fbx",
			"Jumping":"Jumping.fbx",
			"Attack1":"Sword And Shield Slash.fbx",
			"Attack2":"Stable Sword Outward Slash.fbx"
		}
		ensure_brute_motion("Idle")
	else:
		var custom_path: String = "res://assets/Character.fbx"
		var avatar_scene = load(custom_path)
		if avatar_scene is PackedScene:
			var avatar_model: Node3D = avatar_scene.instantiate() as Node3D
			player.add_child(avatar_model)
			models["Avatar"] = avatar_model
		else:
			push_error("Modelo não importado: "+custom_path)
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
	marker_material.albedo_color = Color(1.0,0.08,0.08,0.95)
	marker_material.emission_enabled = true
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
	sweep_mat.albedo_color = Color(1.0,0.55,0.35)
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

# Importa caminhada e golpes GLB para o AnimationPlayer do Agente.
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

func setup_agent_external_animations(actor_override: Node3D = null):
	var actor: Node3D = actor_override if is_instance_valid(actor_override) else (models.get("Avatar") as Node3D)
	if not is_instance_valid(actor): return
	var target_players := actor.find_children("*", "AnimationPlayer", true, false)
	var target_skeletons := actor.find_children("*", "Skeleton3D", true, false)
	if target_players.is_empty() or target_skeletons.is_empty():
		push_warning("Agente sem AnimationPlayer/Skeleton3D")
		return
	var target_ap: AnimationPlayer = target_players[0]
	var target_skeleton: Skeleton3D = target_skeletons[0]
	var target_root: Node = target_ap.get_node_or_null(target_ap.root_node)
	if target_root == null: target_root = actor
	var library := AnimationLibrary.new()
	var imported := 0
	var sources := {"AgentWalk":"res://assets/animations/agent/walk.glb", "AgentJab":"res://assets/animations/agent/jab.glb", "AgentCross":"res://assets/animations/agent/cross.glb", "AgentHit":"res://assets/animations/agent/hit-chest.glb", "AgentDeath":"res://assets/animations/agent/death.glb"}
	for clip_name in sources:
		var source_scene = load(sources[clip_name])
		if not source_scene is PackedScene: continue
		var source_root: Node = source_scene.instantiate()
		var source_players := source_root.find_children("*", "AnimationPlayer", true, false)
		var source_skeletons := source_root.find_children("*", "Skeleton3D", true, false)
		if source_players.is_empty() or source_skeletons.is_empty():
			push_warning("Clip GLB sem AnimationPlayer/Skeleton3D: " + str(sources[clip_name]))
			source_root.free()
			continue
		var source_ap: AnimationPlayer = source_players[0]
		var source_skeleton: Skeleton3D = source_skeletons[0]
		var source_clip: Animation = null
		for source_name in source_ap.get_animation_list():
			if source_name != "RESET":
				source_clip = source_ap.get_animation(source_name)
				break
		if source_clip == null:
			source_root.free()
			continue
		var transferred := Animation.new()
		transferred.length = source_clip.length
		transferred.loop_mode = Animation.LOOP_LINEAR if clip_name == "AgentWalk" else Animation.LOOP_NONE
		for track in range(source_clip.get_track_count()):
			var track_type := source_clip.track_get_type(track)
			if track_type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D]: continue
			var path: NodePath = source_clip.track_get_path(track)
			if path.get_subname_count() < 1: continue
			var source_bone_name := String(path.get_subname(path.get_subname_count()-1))
			var source_bone_index := source_skeleton.find_bone(source_bone_name)
			var target_bone_index := find_compatible_bone(target_skeleton, source_bone_name)
			if source_bone_index < 0 or target_bone_index < 0: continue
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
					var target_rotation := target_rest.basis.get_rotation_quaternion() * delta_rotation
					transferred.track_insert_key(new_track,key_time,target_rotation.normalized())
				elif track_type == Animation.TYPE_POSITION_3D:
					var source_position: Vector3 = key_value
					var delta_position := source_position - source_rest.origin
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
					transferred.track_insert_key(new_track,key_time,target_rest_scale * ratio)
		if transferred.get_track_count() > 0:
			library.add_animation(clip_name, transferred)
			imported += 1
		source_root.free()
	if imported > 0:
		if target_ap.has_animation_library("agent_external"): target_ap.remove_animation_library("agent_external")
		target_ap.add_animation_library("agent_external", library)
		print("Animações externas do Agente retargetizadas pela pose-base: ", imported, "/5")
	else:
		push_warning("Nenhuma trilha compatível nas animações GLB do Agente")


# Safe one-arm fallback while an external GLB clip is unavailable.
func play_agent_procedural_punch(actor: Node3D, use_right_arm: bool) -> void:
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
func play_agent_punch(clip_short_name: String) -> bool:
	if not models.has("Avatar"): return false
	return play_agent_punch_on_actor(models["Avatar"],clip_short_name)

func play_agent_punch_on_actor(actor: Node3D, clip_short_name: String) -> bool:
	if not is_instance_valid(actor): return false
	var players := actor.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty(): return false
	var ap: AnimationPlayer = players[0]
	var clip_path := "agent_external/" + clip_short_name
	if not ap.has_animation(clip_path):
		for candidate in ap.get_animation_list():
			if String(candidate).get_file().to_lower() == clip_short_name.to_lower():
				clip_path = String(candidate)
				break
	if not ap.has_animation(clip_path):
		push_warning("Golpe do Agente não foi importado: " + clip_short_name)
		return false
	var clip: Animation = ap.get_animation(clip_path)
	clip.loop_mode = Animation.LOOP_NONE
	remove_horizontal_motion(ap, clip_path, false)
	ap.stop()
	ap.play(clip_path, 0.06)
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
	if not is_instance_valid(actor): return
	var ap := ensure_damage_animations(actor)
	if ap == null: return
	if ap.has_animation("damage/Death"):
		ap.stop()
		ap.play("damage/Death",0.08)
		var clip: Animation = ap.get_animation("damage/Death")
		clip.loop_mode = Animation.LOOP_NONE
		ap.animation_finished.connect(func(_name):
			if is_instance_valid(actor) and actor.has_meta("is_dead") and actor.get_meta("is_dead"):
				ap.pause()
		, CONNECT_ONE_SHOT)
	else:
		push_warning("Animação Death não encontrada no esqueleto do personagem")

func play_actor_base_animation(actor: Node3D, state: String):
	if not is_instance_valid(actor) or bool(actor.get_meta("is_dead",false)): return
	var aps := actor.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty(): return
	var ap: AnimationPlayer = aps[0]
	var wanted: Array = {"Idle":["idle loop","idle","standing","stand","wait"],"Walking":["walk loop","walking","walk"],"Running":["agentwalk","walk loop","walking","walk"],"Jumping":["jump","jumping"]}.get(state,["idle loop","idle"])
	for candidate in wanted:
		for clip in ap.get_animation_list():
			var normalized := String(clip).to_lower().replace("_"," ").replace("-"," ").strip_edges()
			if clip != "RESET" and (normalized == candidate or normalized.ends_with("/"+candidate)): ap.play(clip,0.10); return

func play_damage_reaction(actor: Node3D, clip_name: String = "Hit_Chest", restore_state: String = "Idle"):
	if not is_instance_valid(actor) or bool(actor.get_meta("is_dead",false)): return
	var ap := ensure_damage_animations(actor)
	if ap == null or not ap.has_animation("damage/"+clip_name): return
	var local_actor: bool = (actor == player) or (actor == models.get("Avatar"))
	if local_actor: damage_anim_until = Time.get_ticks_msec()+900
	ap.stop()
	ap.play("damage/"+clip_name,0.08)
	var duration := ap.get_animation("damage/"+clip_name).length
	get_tree().create_timer(maxf(0.35,duration)).timeout.connect(func():
		if not is_instance_valid(actor) or not is_instance_valid(ap) or bool(actor.get_meta("is_dead",false)): return
		if local_actor:
			damage_anim_until = 0
			current = ""
			animate(restore_state)
		else: play_actor_base_animation(actor,restore_state)
	)
func preview_admin_animation(state: String):
	admin_animation_until = 0
	current = ""
	animate(state)
	admin_animation_until = Time.get_ticks_msec() + 2500

func animate(state):
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	if Time.get_ticks_msec() < admin_animation_until: return
	if state == current: return
	current = state
	var low: bool = state in ["CrouchIdle","CrouchWalk"]
	if low and models.has("Avatar"):
		var actor: Node3D = models["Avatar"]
		# Use the supplied crouch animation; never shrink the model as a substitute.
		if play_real_crouch(actor,state):
			return
		push_warning("Animação real de agachar não pôde ser aplicada: "+state)
		current = ""
		animate("Walking" if state == "CrouchWalk" else "Idle")
		return
	if models.has("Avatar"):
		var actor: Node3D = models["Avatar"]
		actor.show()
		if actor.has_method("set_motion"):
			actor.call("set_motion", state)
			return
		var anim = actor.find_children("*","AnimationPlayer",true,false)
		if not anim.is_empty():
			var ap: AnimationPlayer = anim[0]
			var desired := ""
			if using_agent:
				var wanted: Array = {
					"Idle":["idle loop","idle","standing","stand","wait"],
					"Walking":["agentwalk","walk loop","walking","walk"],
					# Use the uploaded AgentWalk clip for running too, with a faster playback rate.
					"Running":["agentwalk","walk loop","walking","walk","run loop","running","run"],
					"Jumping":["jump"],
					"Attack1":["agentjab","jab","sword slash","slash"],
					"Attack2":["agentcross","cross","sword thrust","thrust"]
				}.get(state,["idle loop","idle"])
				for candidate in wanted:
					for clip in ap.get_animation_list():
						var normalized := String(clip).to_lower().replace("_"," ").replace("-"," ").strip_edges()
						if clip != "RESET" and (normalized == candidate or normalized.ends_with("/"+candidate)):
							desired = String(clip)
							break
					if not desired.is_empty():
						break
				if desired.is_empty() and state == "Idle":
					for clip in ap.get_animation_list():
						var normalized := String(clip).to_lower().replace("_"," ").replace("-"," ").strip_edges()
						if clip == "RESET" or "parachute" in normalized or "fall" in normalized or "jump" in normalized or "death" in normalized or "walk" in normalized or "run" in normalized:
							continue
						desired = String(clip)
						break
				if not desired.is_empty():
					var one_shot: bool = state in ["Jumping","Attack1","Attack2"]
					ap.get_animation(desired).loop_mode = Animation.LOOP_NONE if one_shot else Animation.LOOP_LINEAR
					remove_horizontal_motion(ap, desired, state == "Jumping")
					ap.stop()
					var playback_rate := 1.32 if state == "Running" else (0.92 if state == "Walking" else 1.0)
					ap.play(desired,0.12,playback_rate)
				return
			var candidates := {"Idle":["Intro_wait","onehand_idle","Idle","idle","Standing","FreeRunning"],"Walking":["Walking","Walk","walking","Run","FreeRunning"],"Running":["Running","Run","FreeRunning"],"Jumping":["Jumping","Jump","jump","Idle","idle","Intro_wait"]}
			for candidate in candidates.get(state,["FreeRunning"]):
				if ap.has_animation(candidate):
					desired = candidate
					break
			if desired.is_empty():
				for clip in ap.get_animation_list():
					if clip != "RESET":
						desired = clip
						break
			if not desired.is_empty():
				remove_horizontal_motion(ap, desired, state == "Jumping")
				ap.stop()
				ap.get_animation(desired).loop_mode = Animation.LOOP_NONE if state == "Jumping" else Animation.LOOP_LINEAR
				ap.play(desired)
		return
	if state == "Jumping" and models.has("Idle"):
		if play_jump_on_selected_model():
			return
		state = "Idle"
	if using_brute and not models.has(state):
		if not ensure_brute_motion(state):
			state = "Idle"
	if not models.has(state):
		if state == "Jumping" and models.has("Idle"):
			state = "Idle"
		else:
			return
	for key in models:
		if models[key] is Node3D:
			models[key].visible = key == state
	var model: Node3D = models[state]
	var anim = model.find_children("*","AnimationPlayer",true,false)
	if not anim.is_empty():
		var ap: AnimationPlayer = anim[0]
		for clip in ap.get_animation_list():
			if clip != "RESET" and clip != "jump_transfer/Jump":
				var one_shot: bool = state == "Jumping" or state == "Attack1" or state == "Attack2"
				ap.get_animation(clip).loop_mode = Animation.LOOP_NONE if one_shot else Animation.LOOP_LINEAR
				remove_horizontal_motion(ap, clip, state == "Jumping")
				ap.stop()
				ap.play(clip)
				break
# Copy only compatible skeletal rotation tracks; never display the source mesh.
func play_jump_on_selected_model() -> bool:
	var actor: Node3D = models["Idle"]
	var players := actor.find_children("*", "AnimationPlayer", true, false)
	var skeletons := actor.find_children("*", "Skeleton3D", true, false)
	if players.is_empty() or skeletons.is_empty():
		return false
	var ap: AnimationPlayer = players[0]
	var target: Skeleton3D = skeletons[0]
	var clip_name := "jump_transfer/Jump"
	if not ap.has_animation(clip_name):
		var scene = load("res://assets/Jumping.fbx")
		if not scene is PackedScene:
			return false
		var source: Node = scene.instantiate()
		var source_players := source.find_children("*", "AnimationPlayer", true, false)
		if source_players.is_empty():
			source.free()
			return false
		var source_ap: AnimationPlayer = source_players[0]
		var source_clip: Animation = null
		for name in source_ap.get_animation_list():
			if name != "RESET":
				source_clip = source_ap.get_animation(name)
				break
		if source_clip == null:
			source.free()
			return false
		var root: Node = ap.get_node_or_null(ap.root_node)
		if root == null:
			source.free()
			return false
		var transferred := Animation.new()
		transferred.length = source_clip.length
		transferred.loop_mode = Animation.LOOP_NONE
		for track in range(source_clip.get_track_count()):
			if source_clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var path := source_clip.track_get_path(track)
			if path.get_subname_count() != 1:
				continue
			var bone := String(path.get_subname(0))
			if target.find_bone(bone) == -1:
				continue
			var index := transferred.add_track(Animation.TYPE_ROTATION_3D)
			transferred.track_set_path(index, NodePath(str(root.get_path_to(target)) + ":" + bone))
			for key in range(source_clip.track_get_key_count(track)):
				transferred.track_insert_key(index, source_clip.track_get_key_time(track, key), source_clip.track_get_key_value(track, key))
		source.free()
		if transferred.get_track_count() == 0:
			push_warning("Jump animation has no compatible bones")
			return false
		var library := AnimationLibrary.new()
		library.add_animation("Jump", transferred)
		ap.add_animation_library("jump_transfer", library)
	for key in models:
		if models[key] is Node3D:
			models[key].visible = key == "Idle"
	ap.stop()
	ap.play(clip_name, -1.0, ap.get_animation(clip_name).length / JUMP_DURATION)
	return true

func _notification(what: int):
	# Libera o cursor apenas ao sair da janela; ao voltar, o jogador decide
	# travar/destravar novamente pelo botão direito do mouse.
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event):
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
		if not try_guard_click(event.position):
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				attack()
			else:
				click_world(event.position)
	if event is InputEventScreenTouch and event.pressed:
		if OS.get_name() != "Android":
			if not try_guard_click(event.position): click_world(event.position)
		elif event.position.x < get_viewport().get_visible_rect().size.x * 0.5:
			if not try_guard_click(event.position): click_world(event.position)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.003
		pitch = clamp(pitch-event.relative.y*0.003,-1.2,0.15)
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
	if is_instance_valid(target_marker) and target_marker.visible:
		if is_instance_valid(combat_target) and not selected_remote_id.is_empty() and target_is_alive(combat_target):
			target_marker.global_position = combat_target.global_position + Vector3(0,0.045,0)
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
		return
	var focused: LineEdit = get_viewport().gui_get_focus_owner() as LineEdit
	var typing: bool = false
	if is_instance_valid(focused):
		typing = focused.is_visible_in_tree() and focused.editable
		if not typing:
			focused.release_focus()
	var direction := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if typing:
		direction = Vector3.ZERO
		click_moving = false
		auto_attack = false
	else:
		direction += Vector3(touch_dir.x,0,touch_dir.y)
	direction = direction.normalized().rotated(Vector3.UP,yaw)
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
			attack_anim_until = 0
			admin_animation_until = 0
			animate("Idle")
		else:
			click_destination = combat_target.global_position
			var attack_offset := click_destination-player.global_position
			attack_offset.y = 0
			if attack_offset.length() > 1.85:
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
	if not typing and not OS.has_feature("mobile") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		attack()
	var running: bool = not touch_run and not crouching # Corrida padrão; botão redondo alterna para caminhada.
	var speed: float = 2.24 if crouching else (5.2 if running else 2.8)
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
	if direction.length() > 0.01: player.rotation.y = lerp_angle(player.rotation.y,atan2(direction.x,direction.z),1.0-exp(-12.0*delta))
	if Time.get_ticks_msec() >= attack_anim_until and Time.get_ticks_msec() >= damage_anim_until:
		animate("Jumping" if jumping else (("CrouchIdle" if direction.length()<0.01 else "CrouchWalk") if crouching else ("Idle" if direction.length()<0.01 else ("Running" if running else "Walking"))))
	pivot.position = pivot.position.lerp(player.position + Vector3(0,1.5,0),1.0-exp(-12.0*delta))
	pivot.rotation = Vector3(pitch,yaw,0)
	camera.position.z = lerpf(camera.position.z,distance,1.0-exp(-12.0*delta))


# Physics owns jump height; remove animated vertical root motion during jumps.
func remove_horizontal_motion(ap: AnimationPlayer, clip: String, lock_vertical: bool):
	var anim := ap.get_animation(clip)
	for track in range(anim.get_track_count()):
		if anim.track_get_type(track) != Animation.TYPE_POSITION_3D:
			continue
		var path := String(anim.track_get_path(track)).to_lower()
		var bone := path.get_slice(":", 1)
		if not (bone.ends_with("hips") or bone.ends_with("root") or bone.ends_with("pelvis") or bone.is_empty()):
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

func acquire_nearby_target(max_distance: float = 7.0) -> Node3D:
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

func attack(manual: bool = true):
	if is_instance_valid(net) and net.cloud_active and net.health <= 0: return
	if attack_cooldown > 0.0 or get_viewport().gui_get_focus_owner() is LineEdit: return
	var target: Node3D = combat_target if not manual else acquire_nearby_target(2.15)
	if not target_is_alive(target):
		target = null
	if not manual and target == null:
		auto_attack = false
		return
	if manual:
		auto_attack = false
	attack_cooldown = 0.60
	if using_agent:
		brute_attack_index += 1
		var punch_clip := "AgentJab" if brute_attack_index % 2 == 1 else "AgentCross"
		admin_animation_until = 0
		current = ""
		if not play_agent_punch(punch_clip):
			# Do not replace a missing uploaded punch with a generated or generic attack.
			push_warning("Animação Jab/Cross não disponível: "+punch_clip)
		current = "Attack1" if brute_attack_index % 2 == 1 else "Attack2"
		admin_animation_until = Time.get_ticks_msec() + 580
		attack_anim_until = admin_animation_until
	elif using_brute:
		brute_attack_index += 1
		admin_animation_until = 0
		current = ""
		animate("Attack1" if brute_attack_index % 2 == 1 else "Attack2")
		admin_animation_until = Time.get_ticks_msec() + 580
		attack_anim_until = admin_animation_until
	var hit_map := current_map
	var hit_generation: int = net.generation if is_instance_valid(net) and net.cloud_active else -1
	get_tree().create_timer(0.18).timeout.connect(func():
		if current_map != hit_map or not is_instance_valid(player): return
		if is_instance_valid(net) and net.cloud_active and (net.health <= 0 or net.generation != hit_generation): return
		attack_effect(player)
		if not is_instance_valid(target) or not target_is_alive(target): return
		if target.global_position.distance_to(player.global_position) > 2.15: return
		if target.has_method("take_damage"):
			target.take_damage(30)
		elif free_combat and is_instance_valid(net) and net.cloud_active:
			for id in net.remotes:
				if net.remotes[id].get("node") == target:
					net.request_attack(str(id))
					break
	)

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

func show_gear(actor: Node3D, data: Dictionary):
	var flags: Dictionary = data.get("gear",{}).duplicate()
	flags["weapon"] = int(data.get("weapon",0))
	flags["armor"] = int(data.get("armor",0))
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
		cliff.material_override = castle_stone(Color("39483f"))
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
	for i in range(6):
		map_box("RoadTile", Vector3(0,0.075,-8.0-float(i)*3.0), Vector3(11,0.02,2.7), stone, false)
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
	map_box("TempleFoundation", Vector3(0,0.55,-34), Vector3(22,1.1,15), dark_stone)
	map_box("TempleBackWall", Vector3(0,5.1,-40.5), Vector3(19,7.0,1.0), wood)
	map_box("TempleLeftWall", Vector3(-9.5,4.0,-34), Vector3(1.0,5.5,13), wood)
	map_box("TempleRightWall", Vector3(9.5,4.0,-34), Vector3(1.0,5.5,13), wood)
	for x in [-8.0,-4.0,4.0,8.0]:
		map_box("TempleColumn", Vector3(x,4.0,-28.2), Vector3(0.9,6.2,0.9), red)
		map_box("ColumnBase", Vector3(x,1.1,-28.2), Vector3(1.5,0.8,1.5), gold)
	# Portão japonês decorativo; acesso controlado pelo NPC guardião.
	castle_portal(Vector3(0,3.6,-30.5),Vector3(0,0.2,70))
	create_portal_guard()
	create_test_monster()
	for x in [-8.0,-4.0,4.0,8.0]:
		temple_lantern(Vector3(x,3.1,-27.5))
	for x in [-5.0,5.0]:
		temple_lantern(Vector3(x,1.8,-26.5))
	temple_light(Vector3(0,5,-34),Color("ffd08a"),2.0,15.0)
	temple_light(Vector3(0,4,-37),Color("399dff"),1.5,9.0)
	# Three-tier oriental roof with raised eaves and gold ridge.
	for tier in range(3):
		var y := 8.0+float(tier)*2.0
		var width := 23.0-float(tier)*3.3
		var depth := 16.0-float(tier)*2.4
		map_box("PagodaRoof", Vector3(0,y,-34), Vector3(width,0.55,depth), roof, false)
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
			map_box("TownHouse", Vector3(x,2.0,z), Vector3(7,4,7), wood)
			map_box("HouseRoof", Vector3(x,4.5,z), Vector3(8.5,0.55,8.5), roof, false)
			map_box("HouseDoor", Vector3(x,1.1,z+3.56), Vector3(1.6,2.2,0.18), dark_stone, false)
			map_box("HouseTrim", Vector3(x,3.25,z+3.7), Vector3(2.0,0.18,0.25), gold, false)
	# Courtyard lanterns and braziers.
	for x in [-12.0,12.0]:
		for z in [-12.0,2.0,15.0]:
			map_box("LanternStand", Vector3(x,1.5,z), Vector3(0.65,3.0,0.65), dark_stone)
			map_box("LanternCap", Vector3(x,3.15,z), Vector3(1.4,0.35,1.4), gold, false)
			map_fire(Vector3(x,3.65,z))
	# Low boundary walls and decorative corner towers.
	for x in [-17.0,17.0]:
		map_box("CourtyardWall", Vector3(x,1.0,0), Vector3(0.8,2.0,33), dark_stone)
	for z in [-16.0,16.0]:
		for side in [-1.0,1.0]:
			map_box("CourtyardWall", Vector3(float(side)*10.5,1.0,z), Vector3(13,2.0,0.8), dark_stone)
	# Distant silhouettes make the playable area feel like a larger region.
	for i in range(9):
		var x := -48.0+float(i)*12.0
		map_box("DistantRock", Vector3(x,3.0,-61.0), Vector3(8,6+float(i%3)*2.0,7), Color("242d37"), false)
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
	if not OS.has_feature("mobile"):
		temple_light(pos,Color("ffc16b"),0.65,5.0)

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
	mesh.material_override = castle_stone(color) if label.begins_with("Castle") or label.begins_with("Hall") or label == "Battlement" else material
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
	var flame := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.75
	flame.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ff7a19")
	material.emission_enabled = true
	material.emission = Color("ff4a08")
	material.emission_energy_multiplier = 2.0
	flame.material_override = material
	flame.position = pos
	add_child(flame)
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color("ff762a")
	light.light_energy = 1.5
	light.omni_range = 8.0
	add_child(light)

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
	monster.position = Vector3(2.5, 1.0, -5.0)
	monster.rotation.y = PI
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

func create_boss_map() -> void:
	# Novo mapa aberto, com a mesma área útil (48 x 48), sem construções,
	# paredes ou pilares. Mantém somente o portal e o NPC de retorno.
	map_box("BossMapFloor",BOSS_CENTER + Vector3(0,-0.25,0),Vector3(500,0.5,500),Color("34313d"))
	castle_portal(BOSS_CENTER + Vector3(0,2.6,-12),Vector3(0,0.2,0))
	create_boss_return_guard()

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
	for entry in [{"node":portal_guard,"destination":"bosses"},{"node":boss_return_guard,"destination":"valoria"}]:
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
	current_map = next_map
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
		if camera.is_position_behind(point): continue
		var d := camera.unproject_position(point).distance_to(screen_pos)
		if d<nearest:
			nearest = d
			combat_target = candidate
	if is_instance_valid(combat_target):
		if mobile_interaction and not combat_target.is_in_group("attackable"):
			if select_remote_at(screen_pos,true): return
		click_destination = combat_target.global_position
		click_moving = true
		auto_attack = true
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
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED,Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][q]
	var cfg := ConfigFile.new()
	cfg.set_value("graphics","quality",q)
	cfg.save("user://graphics.cfg")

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
	ap.stop()
	ap.play(desired,0.12,1.0)
	return true
