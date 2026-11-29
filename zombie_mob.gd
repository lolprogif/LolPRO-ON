extends Node3D
var health: int = 120
var max_health: int = 120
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
	health = int(row[4])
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
	var remaining := maxf(0.0,float(state_deadline-Time.get_ticks_msec())/1000.0)
	model.position.y = -1.65*clampf(remaining/1.4,0.0,1.0) if state=="rise" else 0.0
	# Keep the corpse visible until the server respawns it.
	visible = true
	if not visible: return
	# Emergency fallback only if the dedicated death animation fails to import.
	var fallen := state=="dead" and not ap.has_animation("zombie/Death")
	model.rotation.x = lerpf(model.rotation.x,PI/2.0 if fallen else 0.0,1.0-exp(-8.0*delta))
	if fallen:
		ap.pause()
		return
	var distance := position.distance_to(player_pos)
	animation_accum += delta
	var interval := 0.0 if distance<10.0 else (0.075 if distance<28.0 else 0.2)
	if animation_accum<interval: return
	var step_time := minf(animation_accum,0.25)
	animation_accum = 0.0
	if not is_instance_valid(ap): return
	var clip := "zombie/"+str({"idle":"Idle","walk":"Walk","run":"Run","attack":"Attack","dead":"Death","rise":"Rise","hit":"Hit"}.get(state,"Idle"))
	if not ap.has_animation(clip): clip = "zombie/Idle"
	if ap.has_animation(clip) and clip!=last_clip:
		ap.play(clip,0.08)
		last_clip = clip
	ap.advance(step_time)
