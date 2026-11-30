extends Node

const SKILL_ICONS := ["✦","☄","❄","◆","⚡","✧"]
var world: Node3D
var status: Label
var address: LineEdit
var remotes := {}
var elapsed := 0.0
const PORT := 7000
var cloud_url := ""
var cloud_token := ""
var cloud_request := HTTPRequest.new()
var cloud_active := false
var attack_seq := ""
var attack_target_id := ""
var attack_queue: Array[Dictionary] = []
var next_attack_send_ms: int = 0
var potion_seq := ""
var item_seq := ""
var item_action := ""
var generation := 0
var health := 100
var last_local_health := -1
var revive_choice := ""
var death_panel: PanelContainer
var revive_buttons: Array[Button] = []
var remote_attacks := {}
var skill_seq := ""
var skill_index := -1
var skill_events := {}
var mana_label: Label
var outgoing_chat := ""
var outgoing_chat_seq := ""
var skill_level := 1
var skill_class := "Guerreiro"
var skill_mana := 100
var skill_cooldowns := [0,0,0,0,0,0]
func _ready():
	add_child(cloud_request)
	cloud_request.timeout = 15
	cloud_request.use_threads = true
	cloud_request.request_completed.connect(cloud_done)
	multiplayer.peer_disconnected.connect(remove_remote)
	multiplayer.connected_to_server.connect(func(): status.text = "Conectado")
	multiplayer.connection_failed.connect(func(): leave(); status.text = "Falha na conexão")
	multiplayer.server_disconnected.connect(func(): leave(); status.text = "Servidor desconectado")
	var hud = world.get_children().filter(func(n): return n is CanvasLayer)[0]
	var panel: VBoxContainer = hud.window("Rede",Vector2(340,240))
	status = hud.label(panel,"Offline • teste em rede local")
	address = LineEdit.new()
	address.placeholder_text = "IP do computador anfitrião"
	address.text = "127.0.0.1"
	panel.add_child(address)
	if not get_tree().has_meta("online_endpoint"):
		hud.button(panel,"Hospedar (UDP 7000)",host)
	hud.button(panel,"Conectar",join)
	hud.button(panel,"Desconectar",leave)
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	var b := Button.new()
	b.text = "Rede"
	b.position = Vector2(12,125)
	layer.add_child(b)
	b.pressed.connect(func(): hud.toggle("Rede"))
	mana_label = Label.new()
	layer.add_child(mana_label)
	mana_label.hide()
	death_panel = PanelContainer.new()
	layer.add_child(death_panel)
	death_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	death_panel.position = get_viewport().get_visible_rect().size * 0.5 - Vector2(130,70)
	var death_box := VBoxContainer.new()
	death_panel.add_child(death_box)
	var death_title := Label.new()
	death_title.text = "Você morreu!"
	death_box.add_child(death_title)
	for choice in ["local","city"]:
		var revive_button := Button.new()
		revive_button.text = "Reviver no local" if choice == "local" else "Reviver na cidade"
		death_box.add_child(revive_button)
		revive_buttons.append(revive_button)
		revive_button.pressed.connect(request_revive.bind(choice))
	death_panel.hide()
	hud.update_shortcut_catalog(skill_class)
	var admin = preload("res://admin_panel.gd").new()
	admin.net = self
	layer.add_child(admin)
	var voice = preload("res://voice.gd").new()
	voice.net = self
	add_child(voice)
	var controls = preload("res://touch.gd").new()
	controls.world = world
	layer.add_child(controls)
	if get_tree().has_meta("online_endpoint"):
		cloud_url = str(get_tree().get_meta("online_endpoint")).trim_suffix("/")
		cloud_token = str(get_tree().get_meta("online_token",""))
		address.text = cloud_url
		address.editable = false
		if cloud_token.is_empty():
			status.text = "Sessão ausente. Feche o jogo e entre novamente."
			return
		cloud_active = true
		status.text = "Conectando ao mundo online..."

func host():
	if not cloud_url.is_empty():
		status.text = "Use Conectar para o mundo online"
		return
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT,8)
	if err != OK:
		status.text = "Erro ao hospedar: %s" % err
		return
	multiplayer.multiplayer_peer = peer
	status.text = "Hospedando • porta 7000"
func join():
	leave()
	if not cloud_url.is_empty():
		if cloud_token.is_empty():
			status.text = "Sessão ausente. Entre novamente."
			return
		cloud_active = true
		status.text = "Conectando ao mundo online..."
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.text.strip_edges(),PORT)
	if err != OK:
		status.text = "Erro ao conectar: %s" % err
		return
	multiplayer.multiplayer_peer = peer
	status.text = "Conectando..."
func leave():
	cloud_active = false
	cloud_request.cancel_request()
	skill_events.clear()
	skill_seq = ""
	attack_queue.clear()
	if is_instance_valid(world.zombie_arena): world.zombie_arena.clear()
	attack_seq = ""
	attack_target_id = ""
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	for id in remotes.keys():
		remove_remote(id)
	status.text = "Offline"
func remove_remote(id):
	if remotes.has(id):
		remotes[id].node.hide()
		remotes[id].node.queue_free()
		remotes.erase(id)
func _process(delta):
	for r in remotes.values():
		var predicted: Vector3 = r.target
		var now_ms := Time.get_ticks_msec()
		var age := maxf(0.0,float(now_ms-int(r.get("sample_ms",now_ms)))/1000.0)
		var moving: bool = r.state in ["Walking","Running","Jumping","CrouchWalk","Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"] and not bool(r.node.get_meta("is_dead",false))
		if cloud_active and moving:
			# HTTP snapshots arrive irregularly. Continue a short, bounded velocity
			# prediction instead of pulling the model back toward an old snapshot.
			var interval := clampf(float(r.get("sample_interval",0.10)),0.05,0.25)
			var velocity: Vector3 = r.get("remote_velocity",Vector3.ZERO)
			if r.state != "Jumping": velocity.y = 0.0
			var lead := minf(age + interval * 0.5, 0.24)
			if age > 0.55:
				lead = minf(lead, maxf(0.0, 0.24 - (age - 0.55) * 0.8))
			predicted += (velocity * lead).limit_length(1.25)
		# Softer correction while moving avoids visible micro-teleports between
		# HTTPS samples; stationary and large map changes still settle promptly.
		var smoothing := 11.5 if cloud_active and moving else (17.0 if cloud_active else 13.0)
		if not moving: smoothing = 18.0
		if r.node.position.distance_to(r.target) > 12.0:
			r.node.position = r.target
		else:
			r.node.position = r.node.position.lerp(predicted, 1.0-exp(-smoothing*delta))
		if is_instance_valid(r.get("model")) and not bool(r.node.get_meta("is_dead",false)):
			var gait_state: String = str(r.state)
			var gait_rate := 1.0
			if gait_state in ["Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"]:
				var sample_velocity: Vector3 = r.get("remote_velocity",Vector3.ZERO)
				var planar_speed := Vector2(sample_velocity.x,sample_velocity.z).length() if age < 0.55 else 0.0
				gait_state = "Idle" if planar_speed < 0.18 else ("Running" if planar_speed > 3.4 else "Walking")
				gait_rate = clampf(planar_speed / (5.2 if gait_state == "Running" else 2.8),0.55,1.10)
			if world.sword_equipped(r.model) and gait_state in ["Walking","Running","CrouchWalk"]:
				var sword_velocity: Vector3 = r.get("remote_velocity",Vector3.ZERO)
				var sword_planar := Vector2(sword_velocity.x,sword_velocity.z).length()
				if sword_planar>0.18:
					gait_rate = world.sword_locomotion_rate(gait_state,sword_planar)
				if r.state==gait_state:
					world.play_actor_base_animation(r.model,gait_state,gait_rate)
			world.update_bot_gait(r.model,gait_state,gait_rate,delta)
		if Time.get_ticks_msec() >= int(r.get("chat_until",0)):
			var speech: Label3D = r.get("chat_bubble")
			if is_instance_valid(speech): speech.visible = false
		r.node.rotation.y = lerp_angle(r.node.rotation.y,r.angle,1.0-exp(-20.0*delta))
		if is_instance_valid(r.get("model")) and world.rifle_mode.is_equipped(r.model) and not bool(r.node.get_meta("is_dead",false)):
			var vel: Vector3 = r.get("remote_velocity",Vector3.ZERO)
			var sprint: bool = Vector2(vel.x,vel.z).length() > 6.2
			world.rifle_mode.set_motion(r.model,r.node,vel,sprint,r.state=="Jumping",vel.y)
			world.play_actor_base_animation(r.model,str(r.state))
	elapsed += delta
	if elapsed < (0.07 if cloud_active else 0.05): return
	if cloud_active:
		if cloud_request.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			elapsed = 0.0
			var p: Vector3 = world.player.position
			if attack_seq.is_empty() and not attack_queue.is_empty() and Time.get_ticks_msec() >= next_attack_send_ms:
				var pending: Dictionary = attack_queue.pop_front()
				attack_seq = str(pending["seq"])
				attack_target_id = str(pending["target"])
			var payload := {"token":cloud_token,"revive":revive_choice,"map_id":world.current_map,"pos":[p.x,p.y,p.z],"angle":world.player.rotation.y,"state":world.current,"attack":attack_seq,"target_id":attack_target_id,"free_combat":world.free_combat,"potion":potion_seq,"generation":generation,"item":item_seq,"item_action":item_action,"skill_seq":skill_seq,"skill_index":skill_index,"chat":outgoing_chat,"chat_seq":outgoing_chat_seq}
			if is_instance_valid(world.zombie_arena) and world.current_map=="bosses": payload["zombie_hits"] = world.zombie_arena.outgoing_hits()
			var err := cloud_request.request(cloud_url+"/world",["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify(payload))
			if err != OK: status.text = "Falha na conexão online"
		return
	elapsed = 0.0
	if not multiplayer.has_multiplayer_peer(): return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return
	if multiplayer.is_server():
		broadcast.rpc(1,world.player.position,world.player.rotation.y,world.current)
	else:
		submit.rpc_id(1,world.player.position,world.player.rotation.y,world.current)
@rpc("any_peer","call_remote","unreliable_ordered")
func submit(pos: Vector3, angle: float, state: String):
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	if not pos.is_finite() or not is_finite(angle) or pos.length() > 150.0: return
	update_remote(id,pos,angle,state)
	broadcast.rpc(id,pos,angle,state)
@rpc("authority","call_remote","unreliable_ordered")
func broadcast(id: int,pos: Vector3,angle: float,state: String):
	if id != multiplayer.get_unique_id(): update_remote(id,pos,angle,state)
func update_remote(id,pos: Vector3,angle: float,state: String,display_name: String = "", avatar: String = "whiteclown", chat_text: String = "", chat_seq: String = "", source_time: float = 0.0):
	if not state in ["Idle","Walking","Running","Jumping","CrouchIdle","CrouchWalk","Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"]: return
	if not remotes.has(id):
		var n := Node3D.new()
		world.add_child(n)
		n.position = pos
		var tag := Label3D.new()
		tag.text = display_name if not display_name.is_empty() else "Jogador %s" % str(id)
		tag.position.y = 2.1
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		n.add_child(tag)
		var bubble := Label3D.new()
		bubble.name = "RemoteChatBubble"
		bubble.position = Vector3(0,2.65,0)
		bubble.font_size = 28
		bubble.outline_size = 7
		bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bubble.visible = false
		n.add_child(bubble)
		remotes[id] = {"node":n,"target":pos,"angle":angle,"state":"","model":null,"chat_seq":"","chat_until":0,"chat_bubble":bubble}
	var r: Dictionary = remotes[id]
	var now := Time.get_ticks_msec()
	var last_source := float(r.get("source_time",0.0))
	# Several HTTP polls can contain the very same remote snapshot.
	# Only new source samples may change the measured velocity or reset its age.
	if source_time <= 0.0 or source_time > last_source:
		var sample_dt := float(now-int(r.get("sample_ms",now)))/1000.0
		if source_time > 0.0 and last_source > 0.0: sample_dt = source_time-last_source
		var displacement: Vector3 = pos-r.target
		if sample_dt > 0.02 and sample_dt < 0.8 and displacement.length() < 4.0 and state in ["Walking","Running","Jumping","CrouchWalk","Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"]:
			var measured := displacement/sample_dt
			var planar := Vector3(measured.x,0,measured.z).limit_length(6.5)
			measured = planar + Vector3.UP * clampf(measured.y,-5.0,5.0)
			var previous: Vector3 = r.get("remote_velocity",Vector3.ZERO)
			r.remote_velocity = previous.lerp(measured,0.7) if r.state in ["Walking","Running","Jumping","CrouchWalk","Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"] else measured
			r.sample_interval = lerpf(float(r.get("sample_interval",0.10)),sample_dt,0.3)
		else:
			r.remote_velocity = Vector3.ZERO
		if displacement.length() > 8.0:
			r.node.position = pos
			r.node.rotation.y = angle
		r.sample_ms = now
		r.source_time = source_time
		r.target = pos
		r.angle = angle
	if not state in ["Walking","Running","Jumping","CrouchWalk","Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"]:
		r.remote_velocity = Vector3.ZERO
	if not chat_seq.is_empty() and chat_seq != str(r.get("chat_seq","")) and not chat_text.is_empty():
		var speech: Label3D = r.get("chat_bubble")
		if is_instance_valid(speech):
			speech.text = chat_text.left(80)
			speech.visible = true
			r.chat_until = Time.get_ticks_msec()+4000
		r.chat_seq = chat_seq
	if not display_name.is_empty():
		r.name = display_name.split(" • ")[0]
		var hp_text := display_name.get_slice(" • ",1).replace(" HP","")
		if hp_text.is_valid_int():
			var new_hp := int(hp_text)
			var old_hp := int(r.get("hp",new_hp))
			if old_hp > new_hp and new_hp > 0 and is_instance_valid(r.get("model")):
				world.play_damage_reaction(r.model,"Hit_Chest",state)
			r.hp = new_hp
	if bool(r.node.get_meta("is_dead",false)) and int(r.get("hp",100)) <= 0: return
	if r.state == state and r.get("avatar","") == avatar: return
	var motion: String = "Idle" if state in ["Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"] else state
	# All remote playable avatars use the same X Bot base model.
	var model_path: String = "res://assets/X Bot.fbx"
	if state == "Jumping" and r.get("avatar","") == avatar and is_instance_valid(r.model):
		model_path = str(r.get("model_path",model_path))
	var model: Node3D = r.model
	if not is_instance_valid(model) or r.get("model_path","") != model_path:
		var packed = load(model_path)
		if not packed is PackedScene:
			push_warning("Modelo remoto não importado: "+model_path)
			return
		var replacement := packed.instantiate() as Node3D
		if replacement == null: return
		if is_instance_valid(model):
			model.hide()
			model.queue_free()
		model = replacement
		model.hide()
		r.node.add_child(model)
		r.model = model
		r.model_path = model_path
		world.setup_bot_external_animations(model)
	r.avatar = avatar
	r.state = state
	if state in ["Attack1","Attack2","Sword1","Sword2","Sword3","Sword4"] and not world.rifle_mode.is_equipped(model):
		if state.begins_with("Sword"):
			if state in ["Sword2","Sword4"]:
				world.play_actor_base_animation(model,"Idle") # compatibility with old clients
			else:
				world.play_bot_punch_on_actor(model,"BotSwordStrike"+state.trim_prefix("Sword"))
		else:
			world.play_bot_punch_on_actor(model,"BotJabCross")
	else:
		world.play_actor_base_animation(model,motion)

func cloud_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
	if not cloud_active: return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		var detail := body.get_string_from_utf8().substr(0,180)
		status.text = "Falha no mundo • conexão %d • HTTP %d • %s" % [result,code,detail]
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary or not data.get("ok",false):
		status.text = "Falha no mundo online: " + str(data.get("error","resposta inválida")) if data is Dictionary else "Resposta inválida do servidor"
		return
	if not attack_seq.is_empty():
		# Existing server accepts one hit per 450ms. Pace distinct hits after acknowledgement.
		next_attack_send_ms = Time.get_ticks_msec() + 500
	attack_seq = ""
	attack_target_id = ""
	var own: Dictionary = data.get("self",{})
	if not own.is_empty():
		var was_dead := health <= 0
		var new_health := int(own.get("hp",100))
		if last_local_health >= 0 and new_health < last_local_health and new_health > 0:
			world.play_damage_reaction(world.player,"Hit_Chest",world.current)
		last_local_health = new_health
		health = new_health
		death_panel.visible = health <= 0
		if health <= 0:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		set_death_pose(world.player,health <= 0)
		if health > 0:
			revive_choice = ""
			for button in revive_buttons: button.disabled = false
			if was_dead:
				world.attack_anim_until = 0
				world.damage_anim_until = 0
				world.admin_animation_until = 0
				world.attack_cooldown = 0.0
				world.current = ""
				world.animate("Idle")
		if health <= 0:
			attack_queue.clear()
			attack_seq = ""
			attack_target_id = ""
			skill_seq = ""
			potion_seq = ""
			world.attack_anim_until = 0
			world.damage_anim_until = 0
			world.admin_animation_until = 0
			world.combat_target = null
			world.selected_remote_id = ""
			if is_instance_valid(world.target_marker): world.target_marker.hide()
			if is_instance_valid(world.portal_dialog): world.portal_dialog.hide()
			world.touch_dir = Vector2.ZERO
			world.touch_jump = false
			world.click_moving = false
			world.auto_attack = false
			world.player.velocity = Vector3.ZERO
		skill_level = int(own.get("level",1))
		skill_class = str(own.get("class","Guerreiro"))
		skill_mana = int(own.get("mana",100))
		skill_cooldowns = own.get("cooldowns",[0,0,0,0,0,0])
		mana_label.text = "MP %d/100" % skill_mana
		world.get_children().filter(func(n): return n is CanvasLayer)[0].mana_bar.value = skill_mana
		world.get_children().filter(func(node): return node is CanvasLayer)[0].update_shortcut_catalog(skill_class)
		if own.get("skill_ack","") == skill_seq: skill_seq = ""
		show_skill_event("self",world.player,own,skill_class)
		var hud = world.get_children().filter(func(n): return n is CanvasLayer)[0]
		hud.hp = health
		hud.potions = int(own.get("potions",0)) if int(own.get("inventory_version",0))==2 else 0
		if int(own.get("inventory_version",0))==2:
			world.show_gear(world.player,own)
		else:
			world.show_gear(world.player,{"weapon":0,"armor":0,"gear":{}})
		hud.apply_progress(own)
		if str(own.get("item_seq","")) == item_seq: item_seq = ""; item_action = ""
		hud.refresh()
		var next_generation: int = int(own.get("generation",0))
		if next_generation != generation:
			generation = next_generation
			world.travel_to_map(str(own.get("map_id",world.current_map)))
			var spawn: Array = own.get("pos",[0,0.1,0])
			world.player.position = Vector3(float(spawn[0]),float(spawn[1]),float(spawn[2]))
			world.player.velocity = Vector3.ZERO
			world.player.rotation.y = float(own.get("angle",world.player.rotation.y))
			world.pivot.position = world.player.position + Vector3(0,1.5,0)
	if is_instance_valid(world.zombie_arena):
		world.zombie_arena.acknowledge()
		if world.current_map=="bosses" and str(own.get("map_id",""))=="bosses": world.zombie_arena.sync(data.get("zombies",[]))
	var seen := {}
	for item in data.get("players",[]):
		var id := str(item["id"])
		if id.is_empty() or id == str(own.get("id","")) or seen.has(id): continue
		var p: Array = item["pos"]
		seen[id] = true
		update_remote(id,Vector3(float(p[0]),float(p[1]),float(p[2])),float(item["angle"]),str(item["state"]),str(item["name"])+" • "+str(item.get("hp",100))+" HP",str(item.get("avatar","whiteclown")),str(item.get("chat_text","")),str(item.get("chat_seq","")),float(item.get("sample_time",0.0)))
		if remotes.has(id):
			var node: Node3D = remotes[id].node
			world.show_gear(node,item)
			var remote_dead := int(item.get("hp",100)) <= 0
			var remote_generation := int(item.get("generation",0))
			if remotes[id].has("generation") and int(remotes[id].generation) != remote_generation:
				node.position = Vector3(float(p[0]),float(p[1]),float(p[2]))
				remotes[id].remote_velocity = Vector3.ZERO
			remotes[id].generation = remote_generation
			set_death_pose(node,remote_dead)
			if is_instance_valid(remotes[id].get("model")):
				remotes[id].model.set_meta("is_dead",remote_dead)
			show_remote_pet(node,item.get("pet",{}))
			show_skill_event(id,node,item,str(item.get("class_name","Guerreiro")))
			for child in node.get_children():
				if child is Label3D and child.name != "RemoteChatBubble": child.text = str(item["name"])+" • "+str(item.get("hp",100))+" HP"
			var seq := str(item.get("attack_event",item.get("attack_seq","")))
			if remote_attacks.has(id) and remote_attacks[id] != seq and not seq.is_empty() and int(item.get("hp",100)) > 0:
				# The replicated attack state plays the original FBX; do not overlay procedural punches.
				pass
			remote_attacks[id] = seq
	for id in remotes.keys():
		if not seen.has(id): remove_remote(id)
	status.text = "Online HTTPS • %d jogador(es)" % (seen.size()+1)

func map_changed() -> void:
	elapsed = 1.0
	for id in remotes.keys():
		remove_remote(id)

func send_chat(message: String):
	if cloud_active:
		outgoing_chat = message.strip_edges().left(80)
		outgoing_chat_seq = str(Time.get_ticks_usec())+"-"+str(randi())

func request_attack(target_id: String = ""):
	if cloud_active and health > 0:
		if attack_queue.size() < 4:
			attack_queue.append({"target":target_id,"seq":str(Time.get_ticks_usec())+"-"+str(randi())})
func request_potion():
	if cloud_active and health > 0: potion_seq = str(Time.get_ticks_usec())+"-"+str(randi())

func request_item(cmd: String):
	if cloud_active and health > 0 and item_seq.is_empty():
		item_action = cmd
		item_seq = str(Time.get_ticks_usec())+"-"+str(randi())

func request_skill(index: int):
	if index < 0 or index >= 6:
		return
	if cloud_active and health > 0 and skill_seq.is_empty() and float(skill_cooldowns[index])<=0 and skill_mana>=10+index*3:
		skill_index = index
		skill_seq = str(Time.get_ticks_usec())+"-"+str(randi())
		world.cast_spell(index,world.player,true)
		skill_events["self"] = skill_seq
	elif not cloud_active:
		world.cast_spell(index,world.player,true)

func accept_skill_event(id: String, seq: String, dead: bool) -> bool:
	# The first snapshot contains history, not a new cast. Record it silently.
	var first_snapshot := not skill_events.has(id)
	var previous: String = str(skill_events.get(id,""))
	skill_events[id] = seq
	return not first_snapshot and not dead and not seq.is_empty() and previous != seq

func show_skill_event(id: String, actor: Node3D, data: Dictionary, cl: String):
	var seq := str(data.get("skill_event",""))
	if not accept_skill_event(id,seq,bool(actor.get_meta("is_dead",false))): return
	# Local casts already play on the deliberate input in request_skill().
	if id == "self": return
	world.cast_spell(int(data.get("skill_index",0)),actor,false)

func show_remote_pet(actor: Node3D, data: Dictionary):
	var pet := actor.get_node_or_null("StarterPet") as Node3D
	if not bool(data.get("summoned",false)):
		if is_instance_valid(pet): pet.hide()
		return
	if not is_instance_valid(pet):
		pet = Node3D.new()
		pet.name = "StarterPet"
		actor.add_child(pet)
		pet.position = Vector3(1.2,1.0,1.0)
		preload("res://bone_pet.gd").attach(pet)
	pet.show()
	pet.scale = Vector3.ONE * (1.0+float(int(data.get("level",1))-1)/100.0)

func request_revive(choice: String):
	if cloud_active and health <= 0 and revive_choice.is_empty() and choice in ["local","city"]:
		revive_choice = choice
		for button in revive_buttons: button.disabled = true
		elapsed = 1.0

func set_death_pose(actor: Node3D, dead: bool):
	if not is_instance_valid(actor): return
	if dead:
		if actor.has_meta("is_dead") and actor.get_meta("is_dead"): return
		actor.set_meta("is_dead",true)
		world.play_death_animation(actor)
	else:
		if not bool(actor.get_meta("is_dead",false)): return
		actor.set_meta("is_dead",false)
		var aps := actor.find_children("*","AnimationPlayer",true,false)
		if not aps.is_empty():
			var ap: AnimationPlayer = aps[0]
			ap.stop()
			world.play_actor_base_animation(actor,"Idle")
