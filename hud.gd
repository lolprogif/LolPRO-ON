extends CanvasLayer
class MiniMapWidget extends Control:
	func _draw():
		var center := size * 0.5
		var radius := minf(size.x,size.y) * 0.47
		draw_circle(center,radius,Color("101722ee"))
		draw_arc(center,radius,0.0,TAU,64,Color("c4a15d"),2.0,true)

# A tiny 14-pixel crosshair, always centered and transparent to input.
class RifleCrosshair extends Control:
	var on_target := false
	func _draw():
		var c := size*0.5
		var tint := Color("ff4c4c") if on_target else Color("ffffff")
		for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var d: Vector2 = axis
			draw_line(c+d*3.0,c+d*7.0,Color("171717cc"),3.0,true)
			draw_line(c+d*3.0,c+d*7.0,tint,1.25,true)
		draw_circle(c,1.6,Color("171717cc"))
		draw_circle(c,0.9,tint)

var world: Node3D
var rifle_crosshair: RifleCrosshair
var quick_buttons: Array[Button] = []
const SLOT_KEYS := [KEY_1,KEY_2,KEY_3,KEY_4,KEY_F1,KEY_F2,KEY_F3,KEY_F4]
const SLOT_LABELS := ["1","2","3","4","F1","F2","F3","F4"]
const SKILL_ICONS := ["✦","☄","❄","◆","⚡","✧"]
const SHORTCUT_FILE := "user://quickbar.cfg"
const M4_ICON_PATH := "res://assets/weapons/M4Icon.png"
var m4_icon: Texture2D
var m4_ammo_label: Label
var shortcut_ids: Array[String] = ["","","","","","","",""]
var shortcut_profile := "offline"
var shortcut_settings := ConfigFile.new()
var shortcut_sources: Dictionary = {}
var skill_sources: Array[Button] = []
var shortcut_catalog: Array = []
var shortcut_class := ""
var shortcut_pointer := -2
var shortcut_origin := Vector2.ZERO
var shortcut_payload := ""
var shortcut_from := -1
var shortcut_dragging := false
var shortcut_ghost: Label
var shortcut_equip_target: Button
var shortcut_remove_target: Button
var shortcut_last_touch_ms := -1000

const FloatingPanel = preload("res://floating_panel.gd")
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
var potions := 0
var hp := 80
var hp_bar: ProgressBar
var mana_bar: ProgressBar
var xp_bar: ProgressBar
var wallet_label: Label
var money: Label
var stock: Button
var owned_items: Dictionary = {}
var equipped_items: Dictionary = {}
var inventory_ready := false
var bag_buttons: Array[Button] = []
var bag_page := 0
var bag_count: Label
var page_label: Label
var inventory_notice: Label
var preview_view: SubViewport
var preview_stage: Node3D
var preview_copy: Node3D
var preview_source: Node3D
var preview_signature := ""
var preview_gear: Node3D
var preview_drag := false
var pet_icon_view: SubViewport
var pet_token: Button
var pet_active := false
var ammo_granted := 0
var ammo_settings := ConfigFile.new()
var ammo_save_signature := ""
const INVENTORY_STATE := "user://inventory_v2.cfg"
const EQUIP_TYPES := ["helmet","armor","gloves","boots","weapon","sword","shield","necklace","ring","bracelet"]
const SLOT_NAMES := {"helmet":"Capacete","armor":"Armadura","gloves":"Luvas","boots":"Botas","weapon":"Arma","sword":"Espada","shield":"Escudo","necklace":"Colar","ring":"Anel","bracelet":"Pulseira"}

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
const WindowsDownload = preload("res://windows_download.gd")
var windows_download = WindowsDownload.new()
var window_root: Control
var windows_choice: Dictionary = {}
var windows_using_curl := false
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
	if ResourceLoader.exists(M4_ICON_PATH): m4_icon = load(M4_ICON_PATH) as Texture2D
	add_child(update_req)
	update_req.timeout = 20
	update_req.request_completed.connect(update_manifest_done)
	add_child(update_download_req)
	update_download_req.timeout = 0
	update_download_req.use_threads = true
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
	# Floating windows must render and receive input above network, voice and touch HUDs.
	var windows_layer := CanvasLayer.new()
	windows_layer.layer = 20
	add_child(windows_layer)
	window_root = Control.new()
	windows_layer.add_child(window_root)
	window_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	window_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window_root.theme = theme_rpg
	m4_ammo_label = Label.new()
	m4_ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(m4_ammo_label)
	m4_ammo_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	m4_ammo_label.offset_left = -110
	m4_ammo_label.offset_right = 110
	m4_ammo_label.offset_top = 12
	m4_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m4_ammo_label.add_theme_font_size_override("font_size",20)
	m4_ammo_label.hide()
	rifle_crosshair = RifleCrosshair.new()
	rifle_crosshair.name = "RifleCrosshair"
	rifle_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rifle_crosshair)
	rifle_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	rifle_crosshair.offset_left = -9
	rifle_crosshair.offset_right = 9
	rifle_crosshair.offset_top = -9
	rifle_crosshair.offset_bottom = 9
	rifle_crosshair.z_index = 20
	rifle_crosshair.hide()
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
	shortcut_profile = str(get_tree().get_meta("hud_profile","offline"))+"#"+str(get_tree().get_meta("hud_character_slot",0))
	load_shortcuts()
	for i in range(8):
		var slot := Button.new()
		slot.text = str(i+1) if i<4 else "F"+str(i-3)
		slot.tooltip_text = "Espaço de habilidade"
		slot.focus_mode = Control.FOCUS_NONE
		slot.flat = true
		bottom.add_child(slot)
		slot.position = Vector2(301+35*i+(8 if i>=4 else 0),40)
		slot.size = Vector2(32,32)
		quick_buttons.append(slot)
		slot.add_theme_font_size_override("font_size",12)
	var menu := HBoxContainer.new()
	bottom.add_child(menu)
	menu.position = Vector2(660,49)
	menu.add_theme_constant_override("separation",3)
	for item in [["Personagem","character"],["Inventário","inventory"],["Amigos","community"],["Opções","system"]]:
		var n: String = item[0]
		var icon_button := TextureButton.new()
		icon_button.focus_mode = Control.FOCUS_NONE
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

	var skills_panel := window("Habilidades",Vector2(270,300))
	label(skills_panel,"Arraste os poderes para a barra inferior.")
	for i in range(6):
		var source := Button.new()
		source.focus_mode = Control.FOCUS_NONE
		source.custom_minimum_size.y = 32
		skills_panel.add_child(source)
		skill_sources.append(source)
		shortcut_sources[source] = "skill:"+str(i)
	shortcut_remove_target = button(skills_panel,"Remover atalho • solte aqui",func(): pass)
	update_shortcut_catalog("Guerreiro")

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

	build_new_inventory()
	build_pet_panel()
	load_inventory_local()
	pages(window("Especial",Vector2(310,410)),8,5,40)
	var c := window("Personagem",Vector2(300,350))
	stats_label = label(c,"Nível 1 • EXP 0 / 100")
	for line in ["VIT 10   INT 10   STR 10   DEX 10","Ataque 10   Defesa 5","Velocidade: caminhada / corrida","Dano mágico • evasão • bônus: pendentes"]:
		label(c,line)
	for n in ["Emoções"]:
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
	label(shop,"M4 e munição de teste • fale com o NPC Loja")
	var rifle_shop_button := button(shop,"M4 • Grátis (0 moedas)",func(): buy_inventory_item("weapon"))
	button(shop,"Espada Gloom Dragon • Grátis (0 moedas)",func(): buy_inventory_item("sword"))
	rifle_shop_button.icon = m4_icon
	rifle_shop_button.add_theme_constant_override("icon_max_width",44)
	button(shop,"Pegar 30 munições • Grátis (0 moedas)",func(): buy_inventory_item("ammo"))
	label(shop,"Itens comprados vão para a mochila.")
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
	button(opt_window,"Créditos do modelo M4",func(): OS.shell_open("https://sketchfab.com/3d-models/m4-fps-weapon-animations-pack-v1-662fc74dda2646cfb48fc610705768ef"))
	label(opt_window,"M4: BarcodeGames • CC BY 4.0")
	button(opt_window,"Desconectar • voltar ao login",disconnect_to_login)
	button(opt_window,"Sair do jogo",func(): get_tree().quit())
	label(window("Ajuda",Vector2(320,180)),"WASD: mover • Shift: correr\\nEspaço: pular • Botão direito: câmera\\nScroll: zoom • I: inventário • Esc: opções")
	var tp := window("Teleportador",Vector2(300,200))
	button(tp,"Retornar ao ponto inicial",func():
		world.player.position = Vector3(0,0.1,0)
		world.player.velocity = Vector3.ZERO)
	label(tp,"Outros mapas e NPC físico: pendentes")
	refresh_shortcuts()
func open_update_panel() -> void:
	if windows.has("Opções"):
		windows["Opções"].show()
		windows["Opções"].move_to_front()
	check_for_updates()

func check_for_updates() -> void:
	if OS.has_feature("android"):
		get_node("/root/AndroidUpdater").check(true)
		return
	if update_req.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED or update_download_active:
		return
	if is_instance_valid(update_status):
		update_status.text = "Verificando atualizações..."
	var err := update_req.request(UPDATE_MANIFEST + "?t=" + str(Time.get_unix_time_from_system()), ["Cache-Control: no-cache"])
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
		windows_choice = WindowsDownload.choose(manifest, current_version, latest)
		if windows_choice.is_empty():
			update_status.text = "Endereço de atualização inválido."
			return
		start_windows_update(str(windows_choice.url), latest)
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
	update_download_path = str(windows_choice.path)
	if is_instance_valid(update_progress):
		update_progress.visible = true
		update_progress.value = 0
	if is_instance_valid(update_status):
		update_status.text = "Baixando a versão %s... 0%%" % latest
	update_download_active = true
	windows_using_curl = windows_download.start(download_url, update_download_path, int(windows_choice.size))
	if windows_using_curl:
		return
	# Fallback for Windows versions without curl: download the selected ZIP normally.
	update_download_req.download_file = update_download_path
	var err := update_download_req.request(download_url)
	if err != OK:
		update_download_active = false
		update_download_req.download_file = ""
		if is_instance_valid(update_status):
			update_status.text = "Não foi possível iniciar o download."

func update_download_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	update_download_active = false
	windows_using_curl = false
	update_download_req.download_file = ""
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(update_download_path):
		if is_instance_valid(update_status):
			update_status.text = "Falha no download. O jogo continua aberto."
		return
	var file := FileAccess.open(update_download_path, FileAccess.READ)
	if file == null or file.get_length() < 1024 or (int(windows_choice.get("size", 0)) > 0 and file.get_length() != int(windows_choice.size)):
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

func valid_shortcut(id: String) -> bool:
	if id.begins_with("skill:"):
		var number := id.trim_prefix("skill:")
		return number.is_valid_int() and int(number)>=0 and int(number)<6
	return id in ["weapon","sword","armor","potion","helmet","boots","gloves","necklace","ring","bracelet","shield"]

func load_shortcuts() -> void:
	shortcut_settings.load(SHORTCUT_FILE)
	var saved = shortcut_settings.get_value(shortcut_profile,"slots",[])
	shortcut_ids = ["","","","","","","",""]
	if saved is Array:
		for i in range(mini(saved.size(),shortcut_ids.size())):
			if saved[i] is String and valid_shortcut(saved[i]): shortcut_ids[i] = saved[i]

func save_shortcuts() -> void:
	shortcut_settings.set_value(shortcut_profile,"slots",shortcut_ids)
	if shortcut_settings.save(SHORTCUT_FILE) != OK: push_warning("Não foi possível salvar os atalhos.")

func shortcut_name(id: String) -> String:
	if id.begins_with("skill:"):
		var index := int(id.trim_prefix("skill:"))
		if index >= 0 and index < shortcut_catalog.size(): return str(shortcut_catalog[index][0])
	if id == "weapon": return "M4"
	if id == "sword": return "Espada Gloom Dragon"
	if id == "pet": return "Medalha do Dragão"
	if id == "armor": return "Armadura"
	if id == "potion": return "Poção"
	return str(gear_names.get(id,""))

func shortcut_symbol(id: String) -> String:
	if id.begins_with("skill:"): return SKILL_ICONS[int(id.trim_prefix("skill:"))]
	return str({"weapon":"RFL","sword":"ESP","armor":"ARM","potion":"HP","helmet":"CAP","boots":"BOT","gloves":"LUV","necklace":"COL","ring":"ANL","bracelet":"PUL","shield":"ESC"}.get(id,""))

func update_shortcut_catalog(character_class: String) -> void:
	if shortcut_class != character_class:
		shortcut_class = character_class
		shortcut_catalog = preload("res://class_skills.gd").skills_for(character_class)
		for i in range(skill_sources.size()):
			skill_sources[i].text = SKILL_ICONS[i]+"  "+shortcut_name("skill:"+str(i))
			skill_sources[i].tooltip_text = "Clique para usar ou arraste para um atalho."
	refresh_shortcuts()

func refresh_shortcuts() -> void:
	for i in range(quick_buttons.size()):
		var slot := quick_buttons[i]
		var id: String = shortcut_ids[i]
		if not id.is_empty() and not id.begins_with("skill:") and not owns_item(id): id = ""
		var symbol := shortcut_symbol(id)
		if id.begins_with("skill:") and is_instance_valid(world.net) and world.net.cloud_active:
			var index := int(id.trim_prefix("skill:"))
			if float(world.net.skill_cooldowns[index]) > 0:
				symbol = str(ceili(float(world.net.skill_cooldowns[index])))
		slot.icon = m4_icon if id=="weapon" else null
		slot.expand_icon = true
		slot.add_theme_constant_override("icon_max_width",28)
		slot.text = "" if id=="weapon" and m4_icon!=null else (SLOT_LABELS[i] if id.is_empty() else symbol+"\n"+SLOT_LABELS[i])
		slot.self_modulate = Color("a1efb6") if id=="weapon" and weapon!=0 else Color.WHITE
		slot.tooltip_text = SLOT_LABELS[i]+" • "+("Espaço livre" if id.is_empty() else shortcut_name(id)+" • arraste para trocar")
		slot.add_theme_color_override("font_color",Color("8fd5a5") if id=="weapon" and weapon!=0 else Color("efd398"))

func place_shortcut(id: String, source: int, destination: int) -> void:
	if not valid_shortcut(id) or destination<0 or destination>=shortcut_ids.size(): return
	if source>=0 and source<shortcut_ids.size():
		if source==destination: return
		shortcut_ids[source] = shortcut_ids[destination]
	shortcut_ids[destination] = id
	save_shortcuts()
	refresh_shortcuts()

func clear_shortcut(index: int) -> void:
	if index<0 or index>=shortcut_ids.size(): return
	shortcut_ids[index] = ""
	save_shortcuts()
	refresh_shortcuts()

func activate_shortcut(id: String) -> void:
	if not valid_shortcut(id): return
	if id.begins_with("skill:"): activate_hud_skill(int(id.trim_prefix("skill:")))
	elif id=="potion":
		if potions>0: use_potion()
	else: item_action(id)

func shortcut_hit(control: Control, point: Vector2) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree(): return false
	if not Rect2(Vector2.ZERO,control.size).has_point(control.get_global_transform_with_canvas().affine_inverse()*point): return false
	var parent := control.get_parent()
	while parent is Control:
		if parent is ScrollContainer or parent.clip_contents:
			if not Rect2(Vector2.ZERO,parent.size).has_point(parent.get_global_transform_with_canvas().affine_inverse()*point): return false
		parent = parent.get_parent()
	return true

func top_window_at(point: Vector2) -> Control:
	if is_instance_valid(window_root):
		var panels := window_root.get_children()
		for i in range(panels.size()-1,-1,-1):
			var panel := panels[i]
			if panel is PanelContainer and shortcut_hit(panel,point): return panel
	var children := root.get_children()
	for i in range(children.size()-1,-1,-1):
		var child := children[i]
		if child is PanelContainer and shortcut_hit(child,point): return child
	return null

func shortcut_source_at(point: Vector2) -> Button:
	var top := top_window_at(point)
	for source in shortcut_sources:
		if is_instance_valid(source) and shortcut_hit(source,point) and (top==null or top.is_ancestor_of(source)):
			return source
	return null

func shortcut_slot_at(point: Vector2) -> int:
	if top_window_at(point)!=null: return -1
	for i in range(quick_buttons.size()):
		if shortcut_hit(quick_buttons[i],point): return i
	return -1

func blocks_world_pointer(point: Vector2) -> bool:
	return top_window_at(point)!=null or shortcut_slot_at(point)>=0 or shortcut_source_at(point)!=null

func reset_shortcut_pointer() -> void:
	shortcut_pointer = -2
	shortcut_payload = ""
	shortcut_from = -1
	shortcut_dragging = false
	if is_instance_valid(shortcut_ghost):
		shortcut_ghost.queue_free()
		shortcut_ghost = null

func handle_shortcut_pointer(event: InputEvent) -> bool:
	var pointer := -2
	var point := Vector2.ZERO
	var pressed := false
	var released := false
	var moved := false
	if event is InputEventScreenTouch:
		pointer = event.index
		point = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventScreenDrag:
		pointer = event.index
		point = event.position
		moved = true
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		point = event.position
		if event.device == InputEvent.DEVICE_ID_EMULATION and (shortcut_pointer>=0 or Time.get_ticks_msec()-shortcut_last_touch_ms<250):
			return true
		pointer = -1
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				var remove := shortcut_slot_at(point)
				if remove>=0:
					clear_shortcut(remove)
					return true
			if event.button_index != MOUSE_BUTTON_LEFT: return false
			pressed = event.pressed
			released = not event.pressed
		else: moved = true
	else: return false
	if shortcut_pointer == -2:
		if not pressed: return false
		var slot := shortcut_slot_at(point)
		var source := shortcut_source_at(point)
		if slot<0 and source==null: return false
		shortcut_pointer = pointer
		shortcut_origin = point
		shortcut_from = slot
		shortcut_payload = shortcut_ids[slot] if slot>=0 else str(shortcut_sources[source])
		shortcut_dragging = false
		if pointer>=0: shortcut_last_touch_ms = Time.get_ticks_msec()
		return true
	if pointer!=shortcut_pointer: return false
	if pointer>=0: shortcut_last_touch_ms = Time.get_ticks_msec()
	if moved and not shortcut_payload.is_empty():
		if not shortcut_dragging and point.distance_to(shortcut_origin)>8.0:
			shortcut_dragging = true
			shortcut_ghost = Label.new()
			shortcut_ghost.text = shortcut_name(shortcut_payload)
			shortcut_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shortcut_ghost.z_index = 120
			root.add_child(shortcut_ghost)
		if shortcut_dragging: shortcut_ghost.position = root.get_global_transform_with_canvas().affine_inverse()*point+Vector2(10,-24)
	if released:
		if event is InputEventScreenTouch and event.canceled:
			reset_shortcut_pointer()
			return true
		if shortcut_dragging:
			var destination := shortcut_slot_at(point)
			if destination>=0: place_shortcut(shortcut_payload,shortcut_from,destination)
			elif shortcut_hit(shortcut_equip_target,point) and not shortcut_payload.begins_with("skill:") and shortcut_payload!="potion":
				item_action(shortcut_payload)
			elif shortcut_from>=0 and (shortcut_hit(shortcut_remove_target,point) or top_window_at(point)==null):
				clear_shortcut(shortcut_from)
		elif point.distance_to(shortcut_origin)<=8.0:
			activate_shortcut(shortcut_payload)
		reset_shortcut_pointer()
	return true

func activate_hud_skill(index: int) -> void:
	if is_instance_valid(world.net) and world.net.has_method("request_skill"):
		world.net.request_skill(index)
	else:
		world.cast_spell(index,world.player,true)

func update_monster_target() -> void:
	var target: Node3D = world.combat_target
	if is_instance_valid(world.zombie_arena) and Time.get_ticks_msec()-world.zombie_arena.last_damage_ms < 3500 and is_instance_valid(world.zombie_arena.last_damaged):
		target = world.zombie_arena.last_damaged
	var alive: bool = is_instance_valid(target) and (target.is_in_group("attackable") and world.target_is_alive(target) or (is_instance_valid(world.zombie_arena) and target == world.zombie_arena.last_damaged and Time.get_ticks_msec()-world.zombie_arena.last_damage_ms < 3500))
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
	monster_target_name.text = "%s • %d / %d HP" % [str(target.get_meta("boss_name","Blind Stalker")) if target.get_meta("boss_target",false) else "Monstro",hp,maximum]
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
	var p := PanelContainer.new()
	window_root.add_child(p)
	p.position = Vector2(12,80)
	p.size = sz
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
	var adjustable := n in ["Inventário","Opções"]
	if not adjustable:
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
					drag_offset = root.get_global_transform_with_canvas().affine_inverse() * l.get_global_transform_with_canvas() * event.position-p.position
					p.move_to_front()
				else:
					drag_panel = null
				l.accept_event())
	button(h,"×",func(): p.hide())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer.add_child(scroll)
	scroll.scroll_deadzone = 8
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 20.0
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	if adjustable:
		scroll.custom_minimum_size = Vector2(0,40)
		var grip := Label.new()
		grip.text = "Redimensionar  ◢"
		grip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grip.custom_minimum_size.y = 26
		outer.add_child(grip)
		var adjust := FloatingPanel.new()
		p.add_child(adjust)
		adjust.configure(p,l,grip,n,Vector2(240,160))
	else:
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
func open_ammo_shop() -> void:
	if not world.near_ammo_shop(): return
	if windows.has("Loja"):
		windows["Loja"].show()
		windows["Loja"].move_to_front()

func toggle(n: String):
	if windows.has(n):
		var focused := get_viewport().gui_get_focus_owner()
		if focused is BaseButton: focused.release_focus()
		windows[n].visible = not windows[n].visible
		if windows[n].visible: windows[n].move_to_front()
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
	inventory_ready = int(data.get("inventory_version",0))==2
	owned_items = data.get("owned",{}).duplicate() if inventory_ready else {}
	weapon = int(data.get("weapon",0)) if inventory_ready else 0
	armor = int(data.get("armor",0)) if inventory_ready else 0
	equipped_items = data.get("gear",{}).duplicate() if inventory_ready else {}
	equipped_items["weapon"] = weapon
	equipped_items["armor"] = armor
	if inventory_ready:
		var total := int(data.get("ammo_total",0))
		if total>ammo_granted:
			world.rifle_mode.reserve += total-ammo_granted
			ammo_granted = total
			save_inventory_local()
	else:
		world.rifle_mode.ammo = 0
		world.rifle_mode.reserve = 0
	refresh_inventory_grid()
func owns_item(kind: String) -> bool:
	if kind=="potion": return potions>0
	return int(owned_items.get(kind,0))>0

func item_action(cmd: String):
	if not cmd in EQUIP_TYPES or not owns_item(cmd): return
	if is_instance_valid(world.net) and world.net.cloud_active:
		if inventory_ready: world.net.request_item(cmd)
		return
	equipped_items[cmd] = 1-int(equipped_items.get(cmd,0))
	if cmd=="weapon" and equipped_items[cmd]: equipped_items["sword"]=0
	if cmd=="sword" and equipped_items[cmd]: equipped_items["weapon"]=0
	weapon = int(equipped_items.get("weapon",0))
	armor = int(equipped_items.get("armor",0))
	world.show_gear(world.player,{"weapon":weapon,"armor":armor,"gear":equipped_items})
	save_inventory_local()
	refresh()

func buy_inventory_item(kind: String) -> void:
	if not world.near_ammo_shop(): return
	if kind not in ["weapon","sword","ammo"]: return
	if kind in ["weapon","sword"] and owns_item(kind): return
	if is_instance_valid(world.net) and world.net.cloud_active:
		if inventory_ready: world.net.request_item("buy_m4" if kind=="weapon" else ("buy_sword" if kind=="sword" else "buy_ammo"))
		return
	if kind in ["weapon","sword"]: owned_items[kind]=1
	else: world.rifle_mode.reserve += 30
	save_inventory_local()
	refresh()

func load_inventory_local() -> void:
	ammo_settings.load(INVENTORY_STATE)
	ammo_granted = int(ammo_settings.get_value(shortcut_profile,"granted",0))
	world.rifle_mode.ammo = clampi(int(ammo_settings.get_value(shortcut_profile,"ammo",0)),0,30)
	world.rifle_mode.reserve = maxi(0,int(ammo_settings.get_value(shortcut_profile,"reserve",0)))
	if str(get_tree().get_meta("hud_profile","offline"))=="offline":
		owned_items = ammo_settings.get_value(shortcut_profile,"owned",{})
		equipped_items = ammo_settings.get_value(shortcut_profile,"equipped",{})
		coins = int(ammo_settings.get_value(shortcut_profile,"coins",100))
		potions = int(ammo_settings.get_value(shortcut_profile,"potions",0))
		weapon = int(equipped_items.get("weapon",0))
		armor = int(equipped_items.get("armor",0))
		world.show_gear(world.player,{"weapon":weapon,"armor":armor,"gear":equipped_items})
		if bool(ammo_settings.get_value(shortcut_profile,"pet_active",false)):
			update_pet({"summoned":true})
	refresh_inventory_grid()

func save_inventory_local() -> void:
	var signature := JSON.stringify([ammo_granted,world.rifle_mode.ammo,world.rifle_mode.reserve,owned_items,equipped_items,coins,potions,pet_active])
	if signature==ammo_save_signature: return
	ammo_save_signature = signature
	ammo_settings.set_value(shortcut_profile,"granted",ammo_granted)
	ammo_settings.set_value(shortcut_profile,"ammo",world.rifle_mode.ammo)
	ammo_settings.set_value(shortcut_profile,"reserve",world.rifle_mode.reserve)
	ammo_settings.set_value(shortcut_profile,"owned",owned_items)
	ammo_settings.set_value(shortcut_profile,"equipped",equipped_items)
	ammo_settings.set_value(shortcut_profile,"coins",coins)
	ammo_settings.set_value(shortcut_profile,"potions",potions)
	ammo_settings.set_value(shortcut_profile,"pet_active",pet_active)
	ammo_settings.save(INVENTORY_STATE)

func refresh():
	if is_instance_valid(level_label):
		level_label.text = "◆ AVENTUREIRO | Nv. %d" % level
	var target_xp := 100 + (level-1)*50
	stats_label.text = "Nível %d • EXP %d / %d" % [level,xp,target_xp]
	xp_bar.max_value = target_xp
	xp_bar.value = target_xp if level >= 99 else xp
	wallet_label.text = "%d moedas • %d poções" % [coins,potions]
	refresh_inventory_grid()
	hp_bar.value = hp
	refresh_shortcuts()
func use_potion():
	if is_instance_valid(world.net) and world.net.cloud_active:
		world.net.request_potion()
		return
	if potions > 0 and hp < 100:
		potions -= 1
		hp = mini(100,hp+20)
		refresh()
func _process(_delta):
	if is_instance_valid(preview_view) and windows["Inventário"].visible:
		update_inventory_preview()
		refresh_inventory_grid()
	if is_instance_valid(world.net): save_inventory_local()
	if is_instance_valid(m4_ammo_label):
		m4_ammo_label.visible = world.rifle_mode.is_equipped(world.models.get("Avatar"))
		if m4_ammo_label.visible:
			var status := " • Recarregando..." if world.rifle_mode.reloading() else (" • Sem munição: NPC Loja" if world.rifle_mode.ammo==0 and world.rifle_mode.reserve==0 else (" • R: recarregar" if not OS.has_feature("mobile") else ""))
			m4_ammo_label.text = "M4  %d / %d%s" % [world.rifle_mode.ammo,world.rifle_mode.reserve,status]
	if is_instance_valid(rifle_crosshair):
		var menus_open := false
		for panel in windows.values():
			if is_instance_valid(panel) and panel.visible: menus_open = true; break
		rifle_crosshair.visible = world.rifle_mode.is_equipped(world.models.get("Avatar")) and not menus_open and not (is_instance_valid(world.net) and world.net.cloud_active and world.net.health<=0)
		rifle_crosshair.on_target = world.rifle_crosshair_on_target
		rifle_crosshair.queue_redraw()
	update_monster_target()
	if update_download_active:
		var total: int = int(windows_choice.get("size", 0)) if windows_using_curl else update_download_req.get_body_size()
		var received: int = windows_download.size_on_disk() if windows_using_curl else update_download_req.get_downloaded_bytes()
		if total > 0 and is_instance_valid(update_progress):
			update_progress.value = clampf(float(received) / float(total) * 100.0, 0.0, 99.0)
		if is_instance_valid(update_status):
			var kind := "Incremental" if bool(windows_choice.get("patch", false)) else "Completa"
			update_status.text = "%s v%s • %s" % [kind, update_latest, windows_download.describe(received, total)]
		if windows_using_curl:
			var download_result: int = windows_download.poll()
			if download_result == 0:
				update_download_done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
			elif download_result > 0:
				update_download_done(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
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
		if get_viewport().gui_get_focus_owner() is LineEdit: return
		var slot_index: int = SLOT_KEYS.find(event.keycode)
		if slot_index >= 0:
			activate_shortcut(shortcut_ids[slot_index])
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_I: toggle("Inventário")
		if event.keycode == KEY_K: toggle("Habilidades")
		if event.keycode == KEY_ESCAPE:
			var closed := false
			for panel in windows.values():
				if panel.visible:
					panel.hide()
					closed = true
			if not closed:
				toggle("Opções")
			get_viewport().set_input_as_handled()

func make_inventory_slot(parent: Node, dims: Vector2) -> Button:
	var slot := button(parent,"",func(): pass)
	slot.custom_minimum_size = dims
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.expand_icon = true
	slot.add_theme_constant_override("icon_max_width",32)
	for mode in ["normal","hover","pressed","disabled","focus"]:
		var frame := style(Color("100d0a"),Color("bd9251") if mode=="hover" else Color("75572e"))
		slot.add_theme_stylebox_override(mode,frame)
	return slot

func build_new_inventory() -> void:
	var inv := window("Inventário",Vector2(480,560),true)
	var panel: PanelContainer = windows["Inventário"]
	panel.add_theme_stylebox_override("panel",style(Color("120e0a"),Color("c9a461")))
	var heading := label(inv,"◆  INVENTÁRIO  ◆")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color",Color("e6c486"))
	heading.add_theme_font_size_override("font_size",20)
	var equipment := HBoxContainer.new()
	inv.add_child(equipment)
	var left := VBoxContainer.new()
	equipment.add_child(left)
	for kind in ["helmet","armor","gloves","boots"]:
		add_equipment_slot(left,kind)
	var preview_box := SubViewportContainer.new()
	preview_box.custom_minimum_size = Vector2(140,212)
	preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_box.stretch = true
	equipment.add_child(preview_box)
	preview_view = SubViewport.new()
	preview_view.size = Vector2i(140,212)
	preview_view.own_world_3d = true
	preview_view.transparent_bg = true
	preview_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	preview_box.add_child(preview_view)
	preview_stage = Node3D.new()
	preview_view.add_child(preview_stage)
	var camera := Camera3D.new()
	preview_view.add_child(camera)
	camera.position = Vector3(0,0.96,4.0)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.25
	camera.current = true
	var light := DirectionalLight3D.new()
	preview_view.add_child(light)
	light.rotation_degrees = Vector3(-25,25,0)
	light.light_energy = 1.4
	var fill := OmniLight3D.new()
	preview_view.add_child(fill)
	fill.position = Vector3(-1,1.5,2)
	fill.omni_range = 6
	fill.light_energy = 1.2
	preview_box.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT: preview_drag = event.pressed
		elif event is InputEventMouseMotion and preview_drag: preview_stage.rotate_y(event.relative.x*0.015)
		elif event is InputEventScreenDrag: preview_stage.rotate_y(event.relative.x*0.015))
	var right := VBoxContainer.new()
	equipment.add_child(right)
	for kind in ["weapon","sword","shield","necklace","ring"]:
		add_equipment_slot(right,kind)
	var belt := HBoxContainer.new()
	inv.add_child(belt)
	add_equipment_slot(belt,"bracelet")
	var bag_header := HBoxContainer.new()
	inv.add_child(bag_header)
	var bag_title := label(bag_header,"MOCHILA")
	bag_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_title.add_theme_color_override("font_color",Color("e6c486"))
	bag_count = label(bag_header,"1 / 128")
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation",3)
	grid.add_theme_constant_override("v_separation",3)
	inv.add_child(grid)
	for i in range(32):
		var cell := make_inventory_slot(grid,Vector2(38,34))
		bag_buttons.append(cell)
		cell.pressed.connect(func(): click_bag_slot(cell))
	pet_token = bag_buttons[0]
	build_pet_coin_icon()
	var foot := HBoxContainer.new()
	inv.add_child(foot)
	money = label(foot,"55 moedas")
	money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button(foot,"‹",func(): bag_page=posmod(bag_page-1,4); refresh_inventory_grid())
	page_label = label(foot,"1 / 4")
	button(foot,"›",func(): bag_page=posmod(bag_page+1,4); refresh_inventory_grid())
	inventory_notice = label(inv,"Itens comprados na loja ficam aqui.")
	inventory_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func add_equipment_slot(parent: Node, kind: String) -> void:
	var cell := make_inventory_slot(parent,Vector2(82,42))
	gear_buttons[kind] = cell
	cell.pressed.connect(func():
		if int(equipped_items.get(kind,0))>0: item_action(kind))
	cell.tooltip_text = str(SLOT_NAMES.get(kind,kind))

func build_pet_coin_icon() -> void:
	if not ResourceLoader.exists("res://bone-dragon.glb"): return
	pet_icon_view = SubViewport.new()
	pet_icon_view.size = Vector2i(96,96)
	pet_icon_view.own_world_3d = true
	pet_icon_view.transparent_bg = true
	pet_icon_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(pet_icon_view)
	var pet_scene := load("res://bone-dragon.glb") as PackedScene
	if pet_scene==null: return
	var dragon := pet_scene.instantiate() as Node3D
	if dragon==null: return
	pet_icon_view.add_child(dragon)
	var bounds := AABB()
	var first := true
	for part in dragon.find_children("*","MeshInstance3D",true,false):
		var mesh := part as MeshInstance3D
		if mesh.mesh==null: continue
		var a: AABB = mesh.global_transform*mesh.get_aabb()
		bounds = a if first else bounds.merge(a)
		first = false
	var center := bounds.get_center()
	var cam := Camera3D.new()
	pet_icon_view.add_child(cam)
	cam.position = center + Vector3(0,0.25,1)*maxf(1.0,bounds.size.length()*1.5)
	cam.look_at(center,Vector3.UP)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(0.2,maxf(bounds.size.x,bounds.size.y)*1.15)
	cam.current = true
	var light := DirectionalLight3D.new()
	pet_icon_view.add_child(light)
	light.rotation_degrees = Vector3(-35,20,0)
	light.light_energy = 1.5

func click_bag_slot(cell: Button) -> void:
	var kind := str(cell.get_meta("item_kind",""))
	if kind=="pet":
		if is_instance_valid(world.net) and world.net.cloud_active: world.net.request_item("pet_toggle")
		else: update_pet({"summoned":not pet_active}); save_inventory_local()
	elif kind=="ammo":
		world.reload_rifle()
	elif kind=="potion":
		use_potion()
	elif kind in EQUIP_TYPES:
		item_action(kind)

func refresh_inventory_grid() -> void:
	if bag_buttons.is_empty(): return
	for key in gear_buttons:
		var cell: Button = gear_buttons[key]
		var equipped := int(equipped_items.get(key,0))>0 and owns_item(key)
		cell.text = str(SLOT_NAMES.get(key,key)) if not equipped else ("M4" if key=="weapon" else str(SLOT_NAMES.get(key,key)))
		cell.icon = m4_icon if key=="weapon" and equipped else null
		cell.disabled = not equipped
		cell.tooltip_text = str(SLOT_NAMES.get(key,key))+(" • clique para desequipar" if equipped else " • vazio")
	var bag: Array[String] = ["pet"]
	for key in EQUIP_TYPES:
		if owns_item(key) and int(equipped_items.get(key,0))==0: bag.append(key)
	if world.rifle_mode.reserve>0: bag.append("ammo")
	if potions>0: bag.append("potion")
	for i in range(bag_buttons.size()):
		var cell := bag_buttons[i]
		var index := bag_page*32+i
		var kind := bag[index] if index<bag.size() else ""
		shortcut_sources.erase(cell)
		cell.set_meta("item_kind",kind)
		cell.icon = null
		cell.text = ""
		cell.disabled = kind.is_empty()
		cell.tooltip_text = ""
		cell.modulate = Color.WHITE
		if kind=="pet":
			cell.icon = pet_icon_view.get_texture() if is_instance_valid(pet_icon_view) else null
			cell.text = "◆" if cell.icon==null else ""
			cell.modulate = Color("e9c57d") if pet_active else Color.WHITE
			cell.tooltip_text = "Medalha do Dragão • permanente • clique para invocar/recolher. Não vende, não negocia, não descarta."
		elif kind=="weapon":
			cell.icon = m4_icon
			cell.tooltip_text = "M4 • clique para equipar ou arraste para um atalho"
			shortcut_sources[cell] = kind
		elif kind=="ammo":
			cell.text = "▥ "+str(world.rifle_mode.reserve)
			cell.tooltip_text = "Munição • clique para recarregar"
		elif kind=="potion":
			cell.text = "HP "+str(potions)
			shortcut_sources[cell] = kind
		elif not kind.is_empty():
			cell.text = str(SLOT_NAMES.get(kind,kind))
			shortcut_sources[cell] = kind
	bag_count.text = "%d / 128" % bag.size()
	page_label.text = "%d / 4" % (bag_page+1)
	money.text = "%d moedas" % coins
	inventory_notice.text = "Aguardando servidor atualizado." if is_instance_valid(world.net) and world.net.cloud_active and not inventory_ready else "◆ Dragão permanente • itens da loja na mochila"

func update_inventory_preview() -> void:
	var actor := world.models.get("Avatar") as Node3D
	if not is_instance_valid(actor): return
	var signature := str(actor.get_instance_id())+str(world.player.get_meta("gear_signature",""))+str(world.rifle_mode.is_equipped(actor))
	if not is_instance_valid(preview_copy) or signature!=preview_signature:
		if is_instance_valid(preview_copy): preview_copy.free()
		if is_instance_valid(preview_gear): preview_gear.free()
		preview_copy = actor.duplicate(0) as Node3D
		preview_source = actor
		preview_stage.add_child(preview_copy)
		preview_copy.transform = actor.transform
		preview_copy.show()
		for node in preview_copy.find_children("*","AnimationPlayer",true,false):
			(node as AnimationPlayer).stop(true)
		var gear := world.player.get_node_or_null("VisibleGear") as Node3D
		if is_instance_valid(gear):
			preview_gear = gear.duplicate(0) as Node3D
			preview_stage.add_child(preview_gear)
		preview_signature = signature
	var source_skeletons := actor.find_children("*","Skeleton3D",true,false)
	for original in source_skeletons:
		var src := original as Skeleton3D
		var dst := preview_copy.get_node_or_null(actor.get_path_to(src)) as Skeleton3D
		if dst==null: continue
		for bone in range(src.get_bone_count()):
			dst.set_bone_pose_position(bone,src.get_bone_pose_position(bone))
			dst.set_bone_pose_rotation(bone,src.get_bone_pose_rotation(bone))
			dst.set_bone_pose_scale(bone,src.get_bone_pose_scale(bone))
		dst.force_update_all_bone_transforms()
	var source_rifle := actor.get_node_or_null("RiflePreview") as Node3D
	var clone_rifle := preview_copy.get_node_or_null("RiflePreview") as Node3D
	if is_instance_valid(source_rifle) and is_instance_valid(clone_rifle):
		clone_rifle.transform = source_rifle.transform
		clone_rifle.visible = source_rifle.visible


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
	pet_active = active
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
	for key in ["online_token","online_endpoint","hud_profile","hud_character_slot"]:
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
	# Space is a world movement key, never the UI's accept button.
	if event is InputEventKey and (event.physical_keycode == KEY_SPACE or event.keycode == KEY_SPACE):
		var focused := get_viewport().gui_get_focus_owner()
		if not focused is LineEdit and not focused is TextEdit:
			if focused is BaseButton: focused.release_focus()
			get_viewport().set_input_as_handled()
			return
	if handle_shortcut_pointer(event):
		get_viewport().set_input_as_handled()
		return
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
		var pointer: Vector2 = root.get_local_mouse_position() if event is InputEventMouseMotion else root.get_global_transform_with_canvas().affine_inverse() * event.position
		p.position = (pointer-drag_offset).clamp(Vector2.ZERO,Vector2(maxf(0,root.size.x-p.size.x),maxf(0,root.size.y-p.size.y)))
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	windows_download.stop()
