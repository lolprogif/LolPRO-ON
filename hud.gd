extends CanvasLayer
class MiniMapWidget extends Control:
	func _draw():
		var center := size * 0.5
		var radius := minf(size.x,size.y) * 0.47
		draw_circle(center,radius,Color("101722ee"))
		draw_arc(center,radius,0.0,TAU,64,Color("c4a15d"),2.0,true)

var world: Node3D
var quick_buttons: Array[Button] = []
var drag_panel: Control
var drag_offset := Vector2.ZERO
var root: Control
var target_panel: PanelContainer
var monster_target_panel: PanelContainer
var monster_target_hp: ProgressBar
var monster_target_name: Label
var windows := {}
var coins := 100
var level := 1
var xp := 0
var weapon := 0
var armor := 0
var level_label: Label
var stats_label: Label
var weapon_button: Button
var armor_button: Button
var gear_buttons := {}
var upgrade_buttons := {}
var inventory_items := {}
var gear_names := {"helmet":"Capacete","boots":"Botas","gloves":"Luvas","necklace":"Colar","ring":"Anel","bracelet":"Pulseira","shield":"Escudo"}
var potions := 5
var hp := 80
var hp_bar: ProgressBar
var mana_bar: ProgressBar
var xp_bar: ProgressBar
var wallet_label: Label
var money: Label
var stock: Button
var chat: RichTextLabel
var chat_bubble: Label3D
var chat_bubble_timer: Timer
var coords: Label
var theme_rpg := Theme.new()
var pet_status: Label
var pet_exp: ProgressBar
var pet_toggle: Button
var pet_model: Node3D
var preview_fx: Node3D
var preview_rank := 9
var preview_visible := true
var preview_time := 0.0
var update_req := HTTPRequest.new()
var update_download_req := HTTPRequest.new()
var update_download_path := ""
var update_latest := ""
var update_download_active := false
var update_status: Label
var update_progress: ProgressBar
const UPDATE_MANIFEST := "https://raw.githubusercontent.com/lolprogif/LolPRO-ON/main/latest.json"
func style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_border_width_all(1)
	s.border_color = border
	s.set_corner_radius_all(9)
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s
func _ready():
	add_child(update_req)
	update_req.timeout = 20
	update_req.request_completed.connect(update_manifest_done)
	add_child(update_download_req)
	update_download_req.timeout = 300
	update_download_req.request_completed.connect(update_download_done)
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_rpg = preload("res://classic_rpg_theme.tres").duplicate() as Theme
	for state in ["normal","hover","pressed","disabled","focus"]:
		var sb := theme_rpg.get_stylebox(state,"Button").duplicate() as StyleBox
		for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
			sb.set_content_margin(side,4.0)
		theme_rpg.set_stylebox(state,"Button",sb)
	var panel_style := theme_rpg.get_stylebox("panel","PanelContainer").duplicate() as StyleBox
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		panel_style.set_content_margin(side,4.0)
	theme_rpg.set_stylebox("panel","PanelContainer",panel_style)
	theme_rpg.default_font_size = 13
	Input.set_custom_mouse_cursor(null,Input.CURSOR_ARROW)
	Input.set_custom_mouse_cursor(null,Input.CURSOR_POINTING_HAND)
	# Merlis2 artwork by werednnbs, used with permission reported by project owner.
	root.theme = theme_rpg
	for pair in [["normal","normal"],["hover","hover"],["pressed","press"]]:
		theme_rpg.set_stylebox(pair[0],"Button",merlis_box("res://common/bottons/btn-gen-"+pair[1]+".png"))
	theme_rpg.set_stylebox("panel","PanelContainer",merlis_box("res://board/board_base.png"))
	theme_rpg.set_stylebox("panel","Panel",merlis_box("res://inventory/slot_base.png"))

	# O nome/nível não ocupa mais o canto superior esquerdo; os dados continuam no painel de personagem.

	# Circular minimap with compass/grid and live player coordinates.
	var map_widget := MiniMapWidget.new()
	root.add_child(map_widget)
	map_widget.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_widget.offset_left = -154
	map_widget.offset_right = -12
	map_widget.offset_top = 12
	map_widget.offset_bottom = 154
	var map_button := button(root,"MAPA",func(): toggle("Mapa"))
	map_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	map_button.offset_left = -124
	map_button.offset_right = -42
	map_button.offset_top = 182
	map_button.offset_bottom = 214

	# Full-width bottom strip, with the original 850px controls kept centered.
	var full_width_bar := TextureRect.new()
	root.add_child(full_width_bar)
	full_width_bar.texture = load("res://taskbar/taskbar_base.png") as Texture2D
	full_width_bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	full_width_bar.stretch_mode = TextureRect.STRETCH_SCALE
	full_width_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_width_bar.anchor_left = 0.0
	full_width_bar.anchor_right = 1.0
	full_width_bar.anchor_top = 1.0
	full_width_bar.anchor_bottom = 1.0
	full_width_bar.offset_top = -35.0
	full_width_bar.offset_bottom = 0.0
	full_width_bar.z_index = -1

	# Rebuilt from Merlis2 taskbar.py: left gauges, central quickbar, right menu.
	var bottom := Control.new()
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.size = Vector2(850,84)
	var fit_dock := func():
		var factor := root.size.x/850.0
		var vertical := minf(factor,root.size.y/720.0)
		bottom.scale = Vector2(factor,vertical)
		bottom.position = Vector2(0,root.size.y-84.0*vertical)
	root.resized.connect(fit_dock)
	fit_dock.call()
	merlis_image(bottom,"res://taskbar/taskbar_left.png",Vector2(0,20),Vector2(237,64))
	merlis_image(bottom,"res://taskbar/taskbar_center.png",Vector2(237,25),Vector2(411,59))
	hp_bar = bar(bottom,hp,Color("d04455"))
	hp_bar.position = Vector2(59,45)
	hp_bar.size = Vector2(174,14)
	mana_bar = bar(bottom,100,Color("428bd8"))
	mana_bar.position = Vector2(55,59)
	mana_bar.size = Vector2(170,14)
	xp_bar = bar(bottom,0,Color("d9b45d"))
	xp_bar.position = Vector2(248,75)
	xp_bar.size = Vector2(393,9)
	wallet_label = label(bottom,"100 moedas  •  5 poções")
	wallet_label.position = Vector2(10,0)
	for i in range(8):
		var slot := Button.new()
		slot.text = str(i+1) if i<4 else "F"+str(i-3)
		slot.tooltip_text = "Espaço de habilidade"
		slot.focus_mode = Control.FOCUS_NONE
		slot.flat = true
		bottom.add_child(slot)
		slot.position = Vector2(301+35*i+(8 if i>=4 else 0),40)
		slot.size = Vector2(32,32)
		if i<6: quick_buttons.append(slot)
	var menu := HBoxContainer.new()
	bottom.add_child(menu)
	menu.position = Vector2(660,49)
	menu.add_theme_constant_override("separation",3)
	for item in [["Personagem","character"],["Inventário","inventory"],["Amigos","community"],["Opções","system"]]:
		var n: String = item[0]
		var icon_button := TextureButton.new()
		icon_button.texture_normal = load("res://taskbar/bottons/"+item[1]+"_button_01.png") as Texture2D
		icon_button.texture_hover = load("res://taskbar/bottons/"+item[1]+"_button_02.png") as Texture2D
		icon_button.texture_pressed = load("res://taskbar/bottons/"+item[1]+"_button_03.png") as Texture2D
		icon_button.ignore_texture_size = true
		icon_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		icon_button.custom_minimum_size = Vector2(32,32)
		icon_button.tooltip_text = n
		menu.add_child(icon_button)
		icon_button.pressed.connect(func(): toggle(n))
	var extras := HBoxContainer.new()
	bottom.add_child(extras)
	extras.position = Vector2(245,0)
	for item in [["✦","Especial"],["⚔","Habilidades"],["☺","Emoções"],["⚑","Missões"]]:
		var n: String = item[1]
		var extra := button(extras,item[0],func():
			if n == "Poção": use_potion()
			else: toggle(n))
		extra.tooltip_text = n

	# Skill window: expose the six equipped powers instead of leaving the
	# Habilidades shortcut pointing to a window that does not exist.
	var skills_panel := window("Habilidades",Vector2(310,300),true)
	label(skills_panel,"Poderes do personagem • custo de mana e recarga")
	var skill_catalog: Array = preload("res://class_skills.gd").skills_for("Guerreiro")
	var skill_icons := ["✦","☄","❄","◆","⚡","✧"]
	for i in range(mini(6,skill_catalog.size())):
		var skill_name := str(skill_catalog[i][0])
		var skill_index := i
		var skill_button := button(skills_panel,"%d  %s  •  %s" % [i+1,skill_icons[i],skill_name],func(): activate_hud_skill(skill_index))
		skill_button.custom_minimum_size.y = 34
		skill_button.tooltip_text = "Ativar poder %s" % skill_name
		if i < quick_buttons.size():
			quick_buttons[i].tooltip_text = "%s — %s" % [str(i+1),skill_name]
			quick_buttons[i].text = skill_icons[i]
			quick_buttons[i].add_theme_color_override("font_color",Color(1.0,0.88,0.55))
			quick_buttons[i].add_theme_font_size_override("font_size",20)
			quick_buttons[i].z_index = 10

	var settings_shortcut := button(root,"⚙ Opções",func(): toggle("Opções"))
	settings_shortcut.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	settings_shortcut.offset_left = -124
	settings_shortcut.offset_right = -42
	settings_shortcut.offset_top = 218
	settings_shortcut.offset_bottom = 250

	# Botão de atualização sempre acessível no HUD, logo abaixo de MAPA/OPÇÕES.
	var update_shortcut := button(root,"ATUALIZAR",open_update_panel)
	update_shortcut.tooltip_text = "Verificar e instalar atualização do jogo"
	update_shortcut.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	update_shortcut.offset_left = -124
	update_shortcut.offset_right = -12
	update_shortcut.offset_top = 254
	update_shortcut.offset_bottom = 286
	update_shortcut.add_theme_font_size_override("font_size",11)
	update_shortcut.custom_minimum_size = Vector2(112,34)
	update_shortcut.focus_mode = Control.FOCUS_NONE
	update_shortcut.mouse_filter = Control.MOUSE_FILTER_STOP
	update_shortcut.z_index = 100
	update_shortcut.visible = true

	var attack_button := Button.new()
	attack_button.text = "⚔ ATACAR" if OS.has_feature("mobile") else "⚔ ATACAR"
	attack_button.tooltip_text = "Ataque básico"
	attack_button.focus_mode = Control.FOCUS_NONE
	root.add_child(attack_button)
	attack_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	attack_button.offset_left = -148
	attack_button.offset_right = -12
	attack_button.offset_top = -140
	attack_button.offset_bottom = -92
	attack_button.pressed.connect(func(): world.attack())
	attack_button.visible = false

	var cp := panel_at(Vector2.ZERO,Vector2(340,110))
	cp.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	cp.offset_left = -170
	cp.offset_right = 170
	cp.offset_top = -210
	cp.offset_bottom = -96
	var cv := VBoxContainer.new()
	cp.add_child(cv)
	chat = RichTextLabel.new()
	chat.custom_minimum_size.y = 50
	chat.text = "Sistema: Bem-vindo! (offline)"
	cv.add_child(chat)
	# Balão de fala preso acima da cabeça do personagem local.
	chat_bubble = Label3D.new()
	chat_bubble.name = "ChatBubble"
	chat_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	chat_bubble.position = Vector3(0,2.45,0)
	chat_bubble.font_size = 32
	chat_bubble.outline_size = 8
	chat_bubble.visible = false
	world.player.add_child(chat_bubble)
	chat_bubble_timer = Timer.new()
	chat_bubble_timer.one_shot = true
	chat_bubble_timer.wait_time = 4.0
	add_child(chat_bubble_timer)
	chat_bubble_timer.timeout.connect(func(): if is_instance_valid(chat_bubble): chat_bubble.visible = false)
	var entry := LineEdit.new()
	entry.placeholder_text = "Chat local"
	cv.add_child(entry)
	entry.text_submitted.connect(func(msg):
		var spoken: String = str(msg).strip_edges()
		if spoken.is_empty():
			return
		chat.add_text("\\nVocê: " + spoken)
		chat_bubble.text = spoken.left(80)
		chat_bubble.visible = true
		chat_bubble_timer.start()
		if is_instance_valid(world.net) and world.net.has_method("send_chat"):
			world.net.send_chat(spoken)
		entry.clear()
		entry.release_focus()
		cp.hide())
	cp.hide()
	var chat_button := button(extras,"☰",func():
		cp.visible = not cp.visible
		if cp.visible:
			entry.grab_focus())
	chat_button.tooltip_text = "Chat"
	chat_button.custom_minimum_size = Vector2(32,32)

	var inv := window("Inventário",Vector2(300,440),true)
	label(inv,"Equipamentos iniciais")
	weapon_button = button(inv,"Equipar rifle",func(): item_action("weapon"))
	armor_button = button(inv,"Equipar armadura",func(): item_action("armor"))
	var equipment := GridContainer.new()
	equipment.columns = 2
	inv.add_child(equipment)
	for key in gear_names:
		var kind: String = key
		gear_buttons[kind] = button(equipment,gear_names[kind],func(): item_action(kind))
	money = label(inv,"Moedas: 100")
	stock = button(inv,"Poção x5",use_potion)
	build_item_inventory(inv)
	button(inv,"Trajes / Aura / Pet",func(): toggle("Trajes"))
	build_appearance_preview()
	button(inv,"Dragão inicial • Pet",func(): toggle("Pet"))
	build_pet_panel()
	pages(window("Especial",Vector2(310,410)),8,5,40)
	var c := window("Personagem",Vector2(300,350))
	stats_label = label(c,"Nível 1 • EXP 0 / 100")
	for line in ["VIT 10   INT 10   STR 10   DEX 10","Ataque 10   Defesa 5","Velocidade: caminhada / corrida","Dano mágico • evasão • bônus: pendentes"]:
		label(c,line)
	for n in ["Habilidades","Emoções"]:
		var v := window(n,Vector2(300,300))
		label(v,"Espaços reservados — ainda sem ações")
		grid_slots(v,6,24)
	label(window("Missões",Vector2(300,220)),"Nenhuma missão disponível.")
	label(window("Amigos",Vector2(300,220)),"Amigos / Guilda / Bloqueados\\nServidor online pendente.")
	var g := window("Grupo",Vector2(300,260))
	label(g,"Grupo: 0 / 8 • offline")
	var opt := OptionButton.new()
	opt.add_item("EXP por nível")
	opt.add_item("EXP uniforme")
	g.add_child(opt)
	label(g,"Convites e partilha: requer servidor.")
	label(window("Mapa",Vector2(300,220)),"Mapa de campo • coordenadas em tempo real")
	var shop := window("Loja",Vector2(300,260))
	label(shop,"Vendedora de teste • comércio local")
	button(shop,"Comprar poção (10 moedas)",func():
		if is_instance_valid(world.net) and world.net.cloud_active:
			world.net.request_item("buy_potion")
			return
		if coins >= 10:
			coins -= 10
			potions += 1
			refresh())
	button(shop,"Vender poção (5 moedas)",func():
		if is_instance_valid(world.net) and world.net.cloud_active:
			world.net.request_item("sell_potion")
			return
		if potions > 0:
			potions -= 1
			coins += 5
			refresh())
	label(shop,"Loja premium e NPC físico: pendentes")
	var opt_window := window("Opções",Vector2(300,360))
	label(opt_window,"Qualidade gráfica")
	var graphics := OptionButton.new()
	for preset in ["Baixa","Média","Alta","Ultra"]:
		graphics.add_item(preset)
	opt_window.add_child(graphics)
	graphics.select(world.graphics_quality)
	graphics.item_selected.connect(func(index: int): world.apply_graphics(index))
	update_status = label(opt_window,"Atualização: aguardando verificação.")
	update_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	update_progress = ProgressBar.new()
	update_progress.min_value = 0
	update_progress.max_value = 100
	update_progress.value = 0
	update_progress.show_percentage = true
	update_progress.visible = false
	opt_window.add_child(update_progress)
	var free := CheckButton.new()
	free.text = "Modo de combate livre"
	opt_window.add_child(free)
	free.toggled.connect(func(active): world.free_combat = active)
	label(opt_window,"Sensibilidade da câmera (Android)")
	var sensitivity := HSlider.new()
	sensitivity.min_value = 1
	sensitivity.max_value = 100
	var settings := ConfigFile.new()
	settings.load("user://settings.cfg")
	sensitivity.value = settings.get_value("controls","sensitivity",50.0)
	world.touch_sensitivity = sensitivity.value
	opt_window.add_child(sensitivity)
	sensitivity.value_changed.connect(func(value: float):
		world.touch_sensitivity = value
		settings.set_value("controls","sensitivity",value)
		settings.save("user://settings.cfg"))
	button(opt_window,"Personalizar HUD",func():
		windows["Opções"].hide()
		get_tree().call_group("mobile_hud","edit_layout"))
	button(opt_window,"Ajuda / controles",func(): toggle("Ajuda"))
	button(opt_window,"Tela cheia / janela",func(): DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN))
	button(opt_window,"Teleportador",func(): toggle("Teleportador"))
	button(opt_window,"Alterar personagem",return_to_character_selection)
	label(opt_window,"Canal / conta / personagem: offline")
	button(opt_window,"Desconectar • voltar ao login",disconnect_to_login)
	button(opt_window,"Sair do jogo",func(): get_tree().quit())
	label(window("Ajuda",Vector2(320,180)),"WASD: mover • Shift: correr\\nEspaço: pular • Botão direito: câmera\\nScroll: zoom • I: inventário • Esc: opções")
	var tp := window("Teleportador",Vector2(300,200))
	button(tp,"Retornar ao ponto inicial",func():
		world.player.position = Vector3(0,0.1,0)
		world.player.velocity = Vector3.ZERO)
	label(tp,"Outros mapas e NPC físico: pendentes")
func open_update_panel() -> void:
	if windows.has("Opções"):
		windows["Opções"].show()
		windows["Opções"].move_to_front()
	check_for_updates()

func check_for_updates() -> void:
	if update_req.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED or update_download_active:
		return
	if is_instance_valid(update_status):
		update_status.text = "Verificando atualizações..."
	var err := update_req.request(UPDATE_MANIFEST, ["Cache-Control: no-cache"])
	if err != OK and is_instance_valid(update_status):
		update_status.text = "Não foi possível consultar as atualizações."

func update_manifest_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not is_instance_valid(update_status):
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		update_status.text = "Falha ao consultar a versão. Tente novamente."
		return
	var manifest = JSON.parse_string(body.get_string_from_utf8())
	if not manifest is Dictionary:
		update_status.text = "Manifesto de atualização inválido."
		return
	var latest := str(manifest.get("version", ""))
	if latest.is_empty() or str(manifest.get("status", "")) != "published":
		update_status.text = "Nenhuma atualização publicada no momento."
		return
	var current_version := str(ProjectSettings.get_setting("application/config/version", "0.9.0"))
	if latest == current_version:
		update_status.text = "Seu jogo já está atualizado (v%s)." % current_version
		return
	var download_url := str(manifest.get("windows_url" if OS.get_name() == "Windows" else "android_url", ""))
	if download_url.is_empty():
		update_status.text = "A versão %s foi encontrada, mas o pacote ainda não foi publicado." % latest
		return
	if OS.get_name() == "Windows":
		start_windows_update(download_url, latest)
	elif OS.has_feature("android"):
		update_status.text = "Versão %s encontrada. Abrindo o APK; confirme a instalação." % latest
		OS.shell_open(download_url)
	else:
		update_status.text = "Versão %s encontrada. Abrindo a página de download." % latest
		OS.shell_open("https://lolprogif.github.io/LolPRO-ON/")

func start_windows_update(download_url: String, latest: String) -> void:
	if update_download_active:
		return
	update_latest = latest
	update_download_path = OS.get_user_data_dir().path_join("LolPRO-ON-update.zip")
	if FileAccess.file_exists(update_download_path):
		DirAccess.remove_absolute(update_download_path)
	if is_instance_valid(update_progress):
		update_progress.visible = true
		update_progress.value = 0
	if is_instance_valid(update_status):
		update_status.text = "Baixando a versão %s... 0%%" % latest
	update_download_active = true
	update_download_req.download_file = update_download_path
	var err := update_download_req.request(download_url, ["Cache-Control: no-cache"])
	if err != OK:
		update_download_active = false
		update_download_req.download_file = ""
		if is_instance_valid(update_status):
			update_status.text = "Não foi possível iniciar o download."

func update_download_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	update_download_active = false
	update_download_req.download_file = ""
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(update_download_path):
		if is_instance_valid(update_status):
			update_status.text = "Falha no download. O jogo continua aberto."
		return
	var file := FileAccess.open(update_download_path, FileAccess.READ)
	if file == null or file.get_length() < 1024:
		if is_instance_valid(update_status):
			update_status.text = "Pacote incompleto ou inválido. O jogo continua aberto."
		return
	file.close()
	if is_instance_valid(update_progress):
		update_progress.value = 100
	if is_instance_valid(update_status):
		update_status.text = "Download concluído. Aplicando atualização e reiniciando..."
	var exe_path := OS.get_executable_path()
	var install_dir := exe_path.get_base_dir()
	var exe_name := exe_path.get_file()
	var updater := install_dir.path_join("update_windows.ps1")
	if not FileAccess.file_exists(updater):
		if is_instance_valid(update_status):
			update_status.text = "Atualizador não encontrado. Baixe o pacote completo."
		return
	var args := ["-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", updater, "-ZipPath", update_download_path, "-InstallDir", install_dir, "-ExeName", exe_name]
	var pid := OS.create_process("powershell.exe", args)
	if pid <= 0:
		if is_instance_valid(update_status):
			update_status.text = "Não foi possível iniciar o atualizador."
		return
	get_tree().quit()

func activate_hud_skill(index: int) -> void:
	if is_instance_valid(world.net) and world.net.has_method("request_skill"):
		world.net.request_skill(index)
	else:
		world.cast_spell(index,world.player,true)

func update_monster_target() -> void:
	var target: Node3D = world.combat_target
	var alive: bool = is_instance_valid(target) and target.is_in_group("attackable") and world.target_is_alive(target)
	if is_instance_valid(target_panel) and world.selected_remote_id.is_empty():
		target_panel.hide()
	if not alive:
		if is_instance_valid(monster_target_panel): monster_target_panel.hide()
		return
	if not is_instance_valid(monster_target_panel):
		monster_target_panel = panel_at(Vector2.ZERO,Vector2(280,64))
		monster_target_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		monster_target_panel.offset_left = -140
		monster_target_panel.offset_right = 140
		monster_target_panel.offset_top = 38
		monster_target_panel.offset_bottom = 102
		monster_target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stack := VBoxContainer.new()
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		monster_target_panel.add_child(stack)
		monster_target_name = Label.new()
		monster_target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		monster_target_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(monster_target_name)
		monster_target_hp = ProgressBar.new()
		monster_target_hp.custom_minimum_size.y = 18
		monster_target_hp.show_percentage = false
		monster_target_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.72,0.05,0.06)
		monster_target_hp.add_theme_stylebox_override("fill",fill)
		stack.add_child(monster_target_hp)
	var hp: int = int(target.get("health"))
	var maximum: int = maxi(1,int(target.get("max_health")))
	monster_target_name.text = "Monstro • %d / %d HP" % [hp,maximum]
	monster_target_hp.max_value = maximum
	monster_target_hp.value = hp
	monster_target_panel.show()

func show_target_menu(target_name: String):
	if not is_instance_valid(target_panel):
		target_panel = panel_at(Vector2.ZERO,Vector2(520,92))
		target_panel.name = "PlayerTargetMenu"
		target_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		target_panel.offset_left = -260
		target_panel.offset_right = 260
		target_panel.offset_top = 38
		target_panel.offset_bottom = 130
		var outer := VBoxContainer.new()
		target_panel.add_child(outer)
		var header := HBoxContainer.new()
		outer.add_child(header)
		var name_label := Label.new()
		name_label.name = "TargetName"
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.add_child(name_label)
		button(header,"×",func(): target_panel.hide())
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		actions.add_theme_constant_override("separation",4)
		outer.add_child(actions)
		for action_name in ["Segredo","Negociar","Duelo","Emoções","Amigo","Bloquear","Grupo"]:
			var action := str(action_name)
			button(actions,action,func(): target_action_notice(action))
	var title_label := target_panel.find_child("TargetName",true,false) as Label
	if is_instance_valid(title_label):
		title_label.text = target_name
	target_panel.show()
	target_panel.move_to_front()
func target_action_notice(action_name: String):
	if is_instance_valid(chat):
		chat.add_text("\\nSistema: " + action_name + " — interação social ainda não conectada ao servidor.")

func panel_at(pos: Vector2, sz: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	root.add_child(p)
	p.position = pos
	p.size = sz
	return p
func label(parent: Node, value: String) -> Label:
	var l := Label.new()
	l.text = value
	parent.add_child(l)
	return l
func button(parent: Node, value: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = value
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	b.pressed.connect(action)
	return b
func bar(parent: Node, value: int, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(0,0)
	b.add_theme_stylebox_override("background",StyleBoxEmpty.new())
	b.show_percentage = false
	b.value = value
	var texture_path := "res://taskbar/gauge_hp.png"
	if color == Color("428bd8"):
		texture_path = "res://taskbar/gauge_sp.png"
	elif color == Color("d9b45d"):
		texture_path = "res://taskbar/gauge_exp.png"
	var fill := StyleBoxTexture.new()
	fill.texture = load(texture_path) as Texture2D
	b.add_theme_stylebox_override("fill",fill)
	b.tooltip_text = "Vida" if color == Color("d04455") else ("Mana" if color == Color("428bd8") else "Experiência")
	parent.add_child(b)
	return b
func window(n: String, sz: Vector2, right := false) -> VBoxContainer:
	var p := panel_at(Vector2(12,80),sz)
	if right:
		p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		p.offset_left = -sz.x - 12
		p.offset_right = -12
		p.offset_top = 80
		p.offset_bottom = 80 + minf(sz.y,maxf(100.0,root.size.y-160.0))
	var outer := VBoxContainer.new()
	p.add_child(outer)
	var h := HBoxContainer.new()
	outer.add_child(h)
	var l := label(h,n)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.mouse_default_cursor_shape = Control.CURSOR_MOVE
	l.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				drag_panel = p
				drag_offset = root.get_local_mouse_position()-p.position
				p.move_to_front()
			else: drag_panel = null
			l.accept_event()
		elif event is InputEventScreenTouch:
			if event.pressed:
				drag_panel = p
				drag_offset = event.position-p.position
				p.move_to_front()
			else:
				drag_panel = null
			l.accept_event())
	button(h,"×",func(): p.hide())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	p.resized.connect(func(): scroll.custom_minimum_size.y = maxf(40.0,minf(sz.y-48.0,root.size.y-180.0)))
	scroll.custom_minimum_size.y = maxf(40.0,minf(sz.y-48.0,root.size.y-180.0))
	windows[n] = p
	p.hide()
	return v
func grid_slots(parent: Node, columns: int, count: int):
	var grid := GridContainer.new()
	grid.columns = columns
	parent.add_child(grid)
	for i in range(count):
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(32,25)
		grid.add_child(slot)
func pages(parent: Node, count: int, columns: int, slots: int):
	var tabs := TabContainer.new()
	parent.add_child(tabs)
	for i in range(count):
		var v := VBoxContainer.new()
		v.name = str(i+1)
		tabs.add_child(v)
		grid_slots(v,columns,slots)
func toggle(n: String):
	if windows.has(n):
		windows[n].visible = not windows[n].visible
func apply_progress(data: Dictionary):
	hp_bar.max_value = int(data.get("max_hp",100))
	update_pet(data.get("pet",{}))
	var ranks: Dictionary = data.get("ranks",{})
	for key in upgrade_buttons:
		var rank := maxi(1,int(ranks.get(key,1)))
		var rarity := "Comum" if rank<3 else ("Raro" if rank<6 else ("Épico" if rank<9 else "Lendário"))
		upgrade_buttons[key].text = "%s +%d • %s" % [inventory_items[key],rank,rarity]
		upgrade_buttons[key].tooltip_text = "Melhorar: %d moedas" % (25*(rank+1))
		upgrade_buttons[key].disabled = rank>=9
	level = int(data.get("level",1))
	xp = int(data.get("xp",0))
	coins = int(data.get("coins",100))
	weapon = int(data.get("weapon",0))
	armor = int(data.get("armor",0))
	var gear: Dictionary = data.get("gear",{})
	for key in gear_buttons:
		gear_buttons[key].text = gear_names[key]+(" ✓" if int(gear.get(key,0)) else " +")
func item_action(cmd: String):
	if is_instance_valid(world.net) and world.net.cloud_active: world.net.request_item(cmd)
	else:
		if cmd == "weapon":
			weapon = 1-weapon
			world.show_gear(world.player,{"weapon":weapon,"armor":armor})
		if cmd == "armor": armor = 1-armor
		refresh()
func refresh():
	if is_instance_valid(level_label):
		level_label.text = "◆ AVENTUREIRO | Nv. %d" % level
	var target_xp := 100 + (level-1)*50
	stats_label.text = "Nível %d • EXP %d / %d" % [level,xp,target_xp]
	xp_bar.max_value = target_xp
	xp_bar.value = target_xp if level >= 99 else xp
	wallet_label.text = "%d moedas • %d poções" % [coins,potions]
	weapon_button.text = "Desequipar rifle" if weapon else "Equipar rifle"
	armor_button.text = "Desequipar armadura" if armor else "Equipar armadura"
	money.text = "Moedas: %d" % coins
	stock.text = "Poção x%d" % potions
	hp_bar.value = hp
func use_potion():
	if is_instance_valid(world.net) and world.net.cloud_active:
		world.net.request_potion()
		return
	if potions > 0 and hp < 100:
		potions -= 1
		hp = mini(100,hp+20)
		refresh()
func _process(_delta):
	update_monster_target()
	if update_download_active:
		var total := update_download_req.get_body_size()
		var received := update_download_req.get_downloaded_bytes()
		if total > 0:
			var percent := clampf(float(received) / float(total) * 100.0, 0.0, 99.0)
			if is_instance_valid(update_progress):
				update_progress.value = percent
			if is_instance_valid(update_status):
				update_status.text = "Baixando a versão %s... %d%%" % [update_latest, int(percent)]
	if is_instance_valid(pet_model) and pet_model.visible:
		var target: Vector3 = world.player.global_position + world.player.global_transform.basis * Vector3(1.2,1.0,1.0)
		if pet_model.global_position.distance_to(target) > 12.0:
			pet_model.global_position = target
		else:
			pet_model.global_position = pet_model.global_position.lerp(target,clampf(_delta*5.0,0.0,1.0))
		pet_model.rotation.y = world.player.rotation.y
	if is_instance_valid(preview_fx):
		preview_time += _delta
		preview_fx.rotate_y(_delta * 0.8)
		preview_fx.visible = preview_visible and preview_rank >= 4
		preview_fx.scale = Vector3.ONE * (0.85 + float(preview_rank)*0.035 + sin(preview_time*3.0)*0.04)
func _unhandled_key_input(event):
	if event.pressed and not event.echo:
		if event.keycode == KEY_I: toggle("Inventário")
		if event.keycode == KEY_ESCAPE:
			var closed := false
			for panel in windows.values():
				if panel.visible:
					panel.hide()
					closed = true
			if not closed:
				toggle("Opções")
			get_viewport().set_input_as_handled()

func build_item_inventory(parent: Node):
	inventory_items = gear_names.duplicate()
	inventory_items["weapon"] = "Rifle"
	inventory_items["armor"] = "Armadura"
	var tabs := TabContainer.new()
	tabs.custom_minimum_size.y = 180
	parent.add_child(tabs)
	for category in ["Armas","Proteção","Acessórios"]:
		var scroll := ScrollContainer.new()
		scroll.name = category
		tabs.add_child(scroll)
		var list := VBoxContainer.new()
		scroll.add_child(list)
		for key in inventory_items:
			if category == "Armas" and key != "weapon": continue
			if category == "Proteção" and not key in ["armor","helmet","boots","gloves","shield"]: continue
			if category == "Acessórios" and not key in ["ring","necklace","bracelet"]: continue
			var kind: String = key
			var item = preload("res://inventory_item.gd").new()
			item.kind = kind
			item.text = inventory_items[kind]
			item.pressed.connect(func(): item_action(kind))
			list.add_child(item)
			upgrade_buttons[kind] = button(list,"Melhorar "+inventory_items[kind],func(): item_action("upgrade:"+kind))
	var target = preload("res://inventory_item.gd").new()
	target.text = "Arraste um item aqui para equipar / desequipar"
	target.drop_target = true
	target.equip_requested.connect(item_action)
	parent.add_child(target)

func build_appearance_preview():
	var v := window("Trajes",Vector2(300,330))
	label(v,"Prévia visual • sem bônus reais")
	for item in ["Traje","Cabelo","Asas","Aura","Pet"]:
		var slot := Button.new()
		slot.text = item + " • espaço reservado"
		slot.disabled = true
		v.add_child(slot)
	var toggle_fx := CheckButton.new()
	toggle_fx.text = "Mostrar brilho de teste"
	toggle_fx.button_pressed = true
	v.add_child(toggle_fx)
	toggle_fx.toggled.connect(func(value: bool): preview_visible = value)
	var rank_label := label(v,"Refinamento visual +9")
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 9
	slider.step = 1
	slider.value = 9
	v.add_child(slider)
	slider.value_changed.connect(func(value: float):
		preview_rank = int(value)
		rank_label.text = "Refinamento visual +%d" % preview_rank)
	button(v,"Ativar prévia no personagem",func():
		if not is_instance_valid(preview_fx):
			create_preview_fx()
		windows["Trajes"].hide())
func create_preview_fx():
	preview_fx = Node3D.new()
	world.player.add_child(preview_fx)
	for i in range(18):
		var orb := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.035
		mesh.height = 0.07
		orb.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("ffd477")
		mat.emission_enabled = true
		mat.emission = Color("ffad32")
		mat.emission_energy_multiplier = 2.0
		orb.material_override = mat
		var angle := TAU * float(i)/18.0
		orb.position = Vector3(cos(angle)*0.85,0.25+float(i%3)*0.35,sin(angle)*0.85)
		preview_fx.add_child(orb)

func build_pet_panel():
	var v := window("Pet",Vector2(300,260))
	label(v,"Dragão inicial • evolução 1–99")
	pet_status = label(v,"Conecte ao servidor para carregar o pet.")
	pet_exp = bar(v,0,Color("d9b45d"))
	pet_toggle = button(v,"Invocar",func():
		if is_instance_valid(world.net) and world.net.cloud_active:
			world.net.request_item("pet_toggle"))
	pet_toggle.disabled = true
func update_pet(data: Dictionary):
	if not is_instance_valid(pet_status) or data.is_empty(): return
	var lv := int(data.get("level",1))
	var active := bool(data.get("summoned",false))
	var goal: Array = data.get("goal",[20,20])
	pet_status.text = "Nível %d / 99 • EXP %d\nMissão: explore X %d, Z %d" % [lv,int(data.get("xp",0)),int(goal[0]),int(goal[1])]
	if lv >= 99: pet_status.text = "Nível 99 • evolução máxima"
	pet_status.text += "\nATQ +%d  DEF +%d  VIDA +%d" % [int(data.get("attack",0)),int(data.get("defense",0)),int(data.get("life",0))]
	pet_exp.max_value = 100+(lv-1)*50
	pet_exp.value = pet_exp.max_value if lv>=99 else int(data.get("xp",0))
	pet_toggle.disabled = false
	pet_toggle.text = "Guardar" if active else "Invocar"
	if active and not is_instance_valid(pet_model):
		pet_model = Node3D.new()
		world.add_child(pet_model)
		pet_model.global_position = world.player.global_position
		preload("res://bone_pet.gd").attach(pet_model)
		var aura := MeshInstance3D.new()
		aura.name = "EvolutionAura"
		var ring := TorusMesh.new()
		ring.inner_radius = 0.48
		ring.outer_radius = 0.55
		aura.mesh = ring
		aura.position.y = -0.25
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.emission_enabled = true
		aura.material_override = glow
		pet_model.add_child(aura)
	if is_instance_valid(pet_model):
		pet_model.visible = active
		var stage := mini(5,floori(float(lv)/20.0))
		if lv == 99: stage = 5
		var colors := [Color("d9a344"),Color("65cf82"),Color("55aaff"),Color("b87aff"),Color("ff7044"),Color("fff2a0")]
		var aura := pet_model.get_node("EvolutionAura") as MeshInstance3D
		aura.visible = stage > 0
		var glow := aura.material_override as StandardMaterial3D
		glow.albedo_color = colors[stage]
		glow.emission = colors[stage]
		glow.emission_energy_multiplier = 1.0+stage*0.5
		pet_model.scale = Vector3.ONE * (1.0+float(lv-1)/100.0)

func return_to_character_selection():
	if is_instance_valid(world.net): world.net.leave()
	get_tree().set_meta("return_to_character_selection",true)
	get_tree().change_scene_to_file("res://Login.tscn")

func disconnect_to_login():
	if is_instance_valid(world.net): world.net.leave()
	for key in ["online_token","online_endpoint","hud_profile"]:
		if get_tree().has_meta(key): get_tree().remove_meta(key)
	get_tree().change_scene_to_file("res://Login.tscn")

func medieval_box(path: String, margin: int) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(path) as Texture2D
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		sb.set_texture_margin(side,margin)
		sb.set_content_margin(side,4)
	return sb

func globe_icon(parent: Control, path: String):
	var icon := TextureRect.new()
	icon.texture = load(path) as Texture2D
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(26,26)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)

func merlis_box(path: String) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(path) as Texture2D
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		sb.set_content_margin(side,4.0)
	return sb

func merlis_image(parent: Control, path: String, pos: Vector2, dimensions: Vector2):
	var image := TextureRect.new()
	image.texture = load(path) as Texture2D
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	image.position = pos
	image.size = dimensions

func _input(event):
	if not is_instance_valid(drag_panel): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		drag_panel = null
	elif event is InputEventScreenTouch and not event.pressed:
		drag_panel = null
	elif event is InputEventMouseMotion or event is InputEventScreenDrag:
		var p := drag_panel
		var old_size := p.size
		p.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		p.size = old_size
		var pointer: Vector2 = root.get_local_mouse_position() if event is InputEventMouseMotion else event.position
		p.position = (pointer-drag_offset).clamp(Vector2.ZERO,Vector2(maxf(0,root.size.x-p.size.x),maxf(0,root.size.y-32)))
		get_viewport().set_input_as_handled()
