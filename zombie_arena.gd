extends Node3D
# Only materialize models while inside the boss map. The server owns all HP/AI.
var world: Node3D
var mobs: Dictionary = {}
var pending: Dictionary = {}
var library: AnimationLibrary
var model_scene: PackedScene
var materials: Dictionary = {}
var hits: Array[Dictionary] = []
var batch: Array[Dictionary] = []
var next_hit_send_ms: int = 0
var last_damaged: Node3D
var last_damage_ms: int = 0
var round_id: int = -1
var victory_shown_round: int = -1
var victory_ready_at: int = 0
var victory_dialog: AcceptDialog
var victory_previous_mouse_mode := Input.MOUSE_MODE_VISIBLE
var victory_mouse_released := false
const MOB = preload("res://zombie_mob.gd")
const PACK := "res://assets/animations/zombies/"
const COLORS := [Color("728b62"),Color("8e9380"),Color("687d78"),Color("997d62"),Color("697b59")]

func sync(rows: Array) -> void:
	if world.current_map!="bosses": return
	if not rows.is_empty() and rows[0] is Array and rows[0].size()>10:
		var incoming_round := int(rows[0][10])
		if incoming_round != round_id:
			clear()
			round_id = incoming_round
	for row in rows:
		if not row is Array or row.size()<8: continue
		var id := int(row[0])
		if id<0 or id>=104: continue
		if mobs.has(id):
			var mob: Node3D = mobs[id]
			if int(row[4]) < int(mob.health):
				last_damaged = mob
				last_damage_ms = Time.get_ticks_msec()
			mob.update_snapshot(row)
		else: pending[id]=row
	# Only the authoritative completed round, with the final X-Bot dead,
	# can open the victory screen. Never infer victory from local corpses.
	var completed := false
	if round_id >= 0:
		for row in rows:
			if row is Array and row.size()>10 and int(row[0])==103 and int(row[4])<=0 and str(row[9])=="complete" and int(row[10])==round_id:
				completed = true
				break
	if not completed:
		victory_ready_at = 0
	elif victory_shown_round != round_id:
		if victory_ready_at == 0: victory_ready_at = Time.get_ticks_msec()+1500
		if Time.get_ticks_msec()>=victory_ready_at and (not is_instance_valid(world.net) or world.net.health>0):
			show_victory()

func show_victory() -> void:
	if world.current_map!="bosses" or victory_shown_round==round_id: return
	victory_shown_round = round_id
	world.end_touch_attack()
	world.mouse_attack_active = false
	world.auto_attack = false
	world.click_moving = false
	world.combat_target = null
	world.player.velocity = Vector3.ZERO
	if not is_instance_valid(victory_dialog):
		victory_dialog = AcceptDialog.new()
		victory_dialog.title = "Vitória!"
		victory_dialog.dialog_text = "Parabéns, você chegou ao fim!"
		victory_dialog.ok_button_text = "Voltar para a cidade"
		victory_dialog.unresizable = true
		victory_dialog.transient = true
		victory_dialog.exclusive = true
		world.add_child(victory_dialog)
		victory_dialog.get_label().horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		victory_dialog.confirmed.connect(func():
			restore_victory_mouse()
			if world.current_map=="bosses": world.travel_to_map("valoria")
		)
		victory_dialog.canceled.connect(restore_victory_mouse)
	victory_previous_mouse_mode = Input.mouse_mode
	victory_mouse_released = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	victory_dialog.popup_centered(Vector2i(360,160))

func restore_victory_mouse() -> void:
	if victory_mouse_released:
		victory_mouse_released = false
		Input.mouse_mode = victory_previous_mouse_mode

func clear() -> void:
	victory_ready_at = 0
	if is_instance_valid(victory_dialog): victory_dialog.hide()
	restore_victory_mouse()
	pending.clear()
	last_damaged = null
	last_damage_ms = 0
	hits.clear()
	batch.clear()
	for mob in mobs.values():
		if is_instance_valid(mob):
			mob.remove_from_group("attackable")
			mob.queue_free()
	mobs.clear()

func request_hit(id: int, life: int) -> void:
	if world.current_map!="bosses" or not is_instance_valid(world.net) or not world.net.cloud_active or world.net.health<=0: return
	if hits.size()>=24: return
	hits.append({"seq":str(Time.get_ticks_usec())+"-"+str(randi()),"id":id,"life":life})

func request_sword_area() -> void:
	if world.current_map!="bosses" or not is_instance_valid(world.net) or not world.net.cloud_active or world.net.health<=0: return
	if hits.size()>=24: return
	hits.append({"seq":str(Time.get_ticks_usec())+"-"+str(randi()),"mode":"sword_area"})

func outgoing_hits() -> Array:
	# Send one queued impact per request. A multi-hit batch previously discarded
	# all but the first hit when the server applied its cooldown.
	if batch.is_empty() and not hits.is_empty() and Time.get_ticks_msec()>=next_hit_send_ms:
		batch.append(hits.pop_front())
	return batch

func acknowledge() -> void:
	if not batch.is_empty():
		next_hit_send_ms = Time.get_ticks_msec()+180
		batch.clear()

func build_mob(id: int, row: Array) -> void:
	if id==100:
		build_boss(row)
		return
	if model_scene==null: model_scene = load("res://assets/X Bot.fbx") as PackedScene
	if model_scene==null: return
	var mob := MOB.new()
	mob.name = "Zombie_%03d" % id
	mob.mob_id = id
	mob.set_meta("zombie_mob",true)
	mob.arena = self
	add_child(mob)
	var actor := model_scene.instantiate() as Node3D
	if actor==null: mob.queue_free(); return
	mob.add_child(actor)
	mob.model = actor
	if id==103:
		mob.set_meta("boss_target",true)
		mob.set_meta("boss_name","X-Bot")
		var height := 0.0
		for part in actor.find_children("*","MeshInstance3D",true,false):
			var mesh := part as MeshInstance3D
			height=maxf(height,mesh.get_aabb().size.y*mesh.global_basis.y.length())
		actor.scale *= 5.0/maxf(height,0.1)
		actor.scale *= Vector3(1.4,1.0,1.3)
	elif id>=101: actor.scale *= 1.7
	var players := actor.find_children("*","AnimationPlayer",true,false)
	var sks := actor.find_children("*","Skeleton3D",true,false)
	if players.is_empty() or sks.is_empty(): mob.queue_free(); return
	var ap := players[0] as AnimationPlayer
	var sk := sks[0] as Skeleton3D
	ap.stop()
	for old in ap.get_animation_library_list(): ap.remove_animation_library(old)
	if library==null:
		library = AnimationLibrary.new()
		ap.add_animation_library("zombie",library)
		var target_root := ap.get_node_or_null(ap.root_node)
		if target_root==null: target_root=actor
		var fallback := {"Idle":"Idle","Walk":"Walking","Run":"Running","Attack":"Jab Cross"}
		for clip in ["Idle","Walk","Run","Attack","Death","Rise","Hit"]:
			var path: String = PACK+str(clip)+".fbx"
			if clip=="Death" and ResourceLoader.exists("res://assets/animations/Zombie Death.fbx"): path="res://assets/animations/Zombie Death.fbx"
			if not ResourceLoader.exists(path) and fallback.has(clip): path="res://assets/animations/agent/"+str(fallback[clip])+".fbx"
			if not ResourceLoader.exists(path): continue
			var anim: Animation = world.import_bot_clip(path,"Zombie"+clip,sk,target_root)
			if anim==null: continue
			anim.loop_mode = Animation.LOOP_LINEAR if clip in ["Idle","Walk","Run"] else Animation.LOOP_NONE
			library.add_animation(clip,anim)
			world.remove_horizontal_motion(ap,"zombie/"+clip,false)
	else: ap.add_animation_library("zombie",library)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mob.ap = ap
	# Share recolored materials across mobs instead of creating 100 unique sets.
	for part in actor.find_children("*","MeshInstance3D",true,false):
		var mesh := part as MeshInstance3D
		if mesh.mesh==null: continue
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in range(mesh.mesh.get_surface_count()):
			var original := mesh.get_active_material(surface)
			var key := str(original.get_instance_id() if original!=null else 0)+":"+str(id%COLORS.size())
			if not materials.has(key):
				var mat := original.duplicate() as StandardMaterial3D if original is StandardMaterial3D else StandardMaterial3D.new()
				mat.albedo_color = COLORS[id%COLORS.size()]
				mat.roughness = 0.95
				materials[key]=mat
			mesh.set_surface_override_material(surface,materials[key])
	mobs[id]=mob
	mob.update_snapshot(row)
	mob.animate_step(0.2,world.player.position)

func build_boss(row: Array) -> void:
	var scene := load("res://blind-stalker.glb") as PackedScene
	if scene==null: return
	var mob := MOB.new()
	mob.mob_id=100
	mob.set_meta("boss_target",true)
	mob.set_meta("boss_name","Blind Stalker")
	mob.arena=self
	mob.set_meta("zombie_mob",true)
	add_child(mob)
	var actor := scene.instantiate() as Node3D
	if actor==null:
		mob.queue_free()
		return
	mob.add_child(actor)
	mob.model=actor
	var height := 0.0
	for part in actor.find_children("*","MeshInstance3D",true,false):
		var mesh := part as MeshInstance3D
		height=maxf(height,mesh.get_aabb().size.y*mesh.global_basis.y.length())
	actor.scale *= 5.0/maxf(height,0.1)
	var players := actor.find_children("*","AnimationPlayer",true,false)
	if not players.is_empty():
		mob.ap=players[0] as AnimationPlayer
		mob.ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	mobs[100]=mob
	mob.update_snapshot(row)

func _process(delta: float) -> void:
	if not is_instance_valid(world): return
	if world.current_map!="bosses":
		if not mobs.is_empty() or not pending.is_empty(): clear()
		return
	var count := 3 if OS.has_feature("mobile") else 6
	for i in range(mini(count,pending.size())):
		var id: int = pending.keys()[0]
		var row: Array = pending[id]
		pending.erase(id)
		build_mob(id,row)
	for mob in mobs.values():
		if is_instance_valid(mob): mob.animate_step(delta,world.player.position)
