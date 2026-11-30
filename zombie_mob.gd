extends Node3D
var health: int = 100
var max_health: int = 100
var hp_label: Label3D
var damage_ring: MeshInstance3D
var damage_display_until := 0
var mob_id: int = -1
var life: int = -1
var arena: Node3D
var model: Node3D
var ap: AnimationPlayer
var target_position := Vector3.ZERO
var target_angle := 0.0
var state := ""
var last_clip := ""
var state_deadline := 0
var animation_accum := 0.0
var initialized := false

func _ready() -> void:
	hp_label = Label3D.new()
	hp_label.position = Vector3(0,2.15,0)
	hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hp_label.font_size = 40
	hp_label.outline_size = 8
	hp_label.modulate = Color("f5e2ae")
	hp_label.hide()
	add_child(hp_label)
	damage_ring = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.85
	ring.outer_radius = 1.0
	damage_ring.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0,0.05,0.05,0.5)
	damage_ring.material_override = mat
	damage_ring.position.y = 0.06
	damage_ring.hide()
	add_child(damage_ring)

func take_damage(_amount: int) -> void:
	if health<=0 or state=="rise" or not is_instance_valid(arena): return
	arena.request_hit(mob_id,life)

func update_snapshot(row: Array) -> void:
	var next_life := int(row[6])
	var next_state := str(row[5])
	var next_pos := Vector3(float(row[1]),0,float(row[2]))
	if not initialized or next_life!=life:
		position = next_pos
		rotation.y = float(row[3])
		initialized = true
	life = next_life
	target_position = next_pos
	target_angle = float(row[3])
	max_health = 10000 if mob_id in [100,103] else (500 if mob_id>=101 else 100)
	if mob_id in [100,103]: hp_label.position.y=5.5
	elif mob_id>=101: hp_label.position.y=3.5
	var next_hp := clampi(int(row[4]),0,max_health)
	if life == next_life and next_hp<health: damage_display_until=Time.get_ticks_msec()+3500
	health = next_hp
	if is_instance_valid(hp_label): hp_label.text = "%s • %d/%d HP" % ["Blind Stalker" if mob_id==100 else ("X-Bot" if mob_id==103 else ("Mini-Boss" if mob_id>=101 else "Zumbi")),health,max_health]
	state_deadline = Time.get_ticks_msec()+roundi(float(row[7])*1000.0)
	if next_state!=state:
		state = next_state
		last_clip = ""
	if health>0 and state!="rise":
		if not is_in_group("attackable"): add_to_group("attackable")
	elif is_in_group("attackable"): remove_from_group("attackable")

func animate_step(delta: float, player_pos: Vector3) -> void:
	if not initialized or not is_instance_valid(model): return
	position = position.lerp(target_position,1.0-exp(-10.0*delta))
	rotation.y = lerp_angle(rotation.y,target_angle,1.0-exp(-12.0*delta))
	if is_instance_valid(damage_ring):
		damage_ring.visible = health>0 and Time.get_ticks_msec()<damage_display_until
		damage_ring.scale = Vector3(2.5,0.15,2.5) if mob_id in [100,103] else Vector3(1,0.15,1)
	var remaining := maxf(0.0,float(state_deadline-Time.get_ticks_msec())/1000.0)
	model.position.y = -1.65*clampf(remaining/1.4,0.0,1.0) if state=="rise" else 0.0
	# Keep the corpse visible until the server respawns it.
	visible = true
	if not visible: return
	# Emergency fallback only if the dedicated death animation fails to import.
	if mob_id==100:
		if is_instance_valid(hp_label): hp_label.visible=health>0
		if is_instance_valid(ap):
			var desired: String = str({"run":"run","walk":"walk","cast":"attack","attack":"attack","dead":"death","hit":"hit"}.get(state,"idle"))
			var chosen := ""
			for name in ap.get_animation_list():
				if str(name).to_lower().contains(desired):
					chosen=str(name)
					break
			if chosen.is_empty() and state in ["run","walk"]:
				for name in ap.get_animation_list():
					var lower := str(name).to_lower()
					if "walk" in lower or "run" in lower or "move" in lower or "locomotion" in lower:
						chosen=str(name)
						break
			if not chosen.is_empty() and chosen!=last_clip:
				if state in ["run","walk","idle"]:
					ap.get_animation(chosen).loop_mode=Animation.LOOP_LINEAR
				ap.play(chosen,0.1)
				last_clip=chosen
			ap.advance(delta)
		if state=="dead": model.rotation.x=lerpf(model.rotation.x,PI/2.0,delta*2.0)
		return
	var fallen := state=="dead" and not ap.has_animation("zombie/Death")
	model.rotation.x = lerpf(model.rotation.x,PI/2.0 if fallen else 0.0,1.0-exp(-8.0*delta))
	if fallen:
		ap.pause()
		return
	var distance := position.distance_to(player_pos)
	if is_instance_valid(hp_label): hp_label.visible = health>0 and distance<22.0 and (Time.get_ticks_msec()<damage_display_until or (is_instance_valid(arena) and arena.world.combat_target==self))
	animation_accum += delta
	var interval := 0.0 if distance<10.0 else (0.075 if distance<28.0 else 0.2)
	if animation_accum<interval: return
	var step_time := minf(animation_accum,0.25)
	animation_accum = 0.0
	if not is_instance_valid(ap): return
	var clip := "zombie/"+str({"idle":"Idle","walk":"Walk","run":"Run","attack":"Attack","cast":"Attack","dead":"Death","rise":"Rise","hit":"Hit"}.get(state,"Idle"))
	if not ap.has_animation(clip): clip = "zombie/Idle"
	if ap.has_animation(clip) and clip!=last_clip:
		ap.play(clip,0.08)
		last_clip = clip
	ap.advance(step_time)
