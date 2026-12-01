extends Node
var net
var request := HTTPRequest.new()
var panel: VBoxContainer
var entry: LineEdit
var status: Label
var opener: Button
var checked := false
var permissions: Array = []
var animation_button: Button
var animation_panel: VBoxContainer
var speed_button: Button
var speed_panel: VBoxContainer
var speed_slider: HSlider
var speed_input: LineEdit
var speed_label: Label
var nc_button: Button
var console_button: Button
var console_panel: PanelContainer
var console_input: LineEdit
var console_log: Label
var console_suggestions: ItemList
var console_rows: Array[String] = []
var command_buttons: Array[Button] = []
var pending_command := ""
var saved_mouse_mode: int = Input.MOUSE_MODE_VISIBLE
const COMMAND_HELP := {
	"nc":"[on/off] — voo livre (WASD/setas, Espaço/E, Ctrl/Q, Shift)",
	"velocidade":"<percentual> — alterar velocidade ADM",
	"ajuda":"— listar comandos disponíveis",
	"curar":"— restaurar vida e mana",
	"nivel":"<1-99> — alterar nível",
	"dinheiro":"<valor> — adicionar moedas",
	"adm":"<usuário> <permissões> — conceder acesso",
	"removeradm":"<usuário> — remover acesso",
	"ban":"<usuário> — banir",
	"desban":"<usuário> — desbanir"
}
func _ready():
	add_child(request)
	request.request_completed.connect(done)
	opener = Button.new()
	opener.text = "ADM"
	opener.position = Vector2(12,265)
	opener.hide()
	add_child(opener)
	var hud = net.world.get_children().filter(func(n): return n is CanvasLayer)[0]
	panel = hud.window("Administração",Vector2(380,340))
	opener.pressed.connect(func(): hud.toggle("Administração"))
	entry = LineEdit.new()
	entry.placeholder_text = "/comando"
	panel.add_child(entry)
	entry.text_submitted.connect(execute_command)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(status)
	animation_button = Button.new()
	animation_button.text = "Animações"
	animation_button.hide()
	panel.add_child(animation_button)
	animation_panel = hud.window("Animações",Vector2(320,280))
	animation_button.pressed.connect(func(): hud.toggle("Animações"))
	for state in ["Idle","Walking","Running","Jumping"]:
		var test_button := Button.new()
		test_button.text = {"Idle":"Repouso","Walking":"Caminhar","Running":"Correr","Jumping":"Pular"}[state]
		animation_panel.add_child(test_button)
		test_button.pressed.connect(test_animation.bind(state))
	speed_button = Button.new()
	speed_button.text = "Velocidade"
	speed_button.hide()
	panel.add_child(speed_button)
	speed_panel = hud.window("Velocidade",Vector2(320,240))
	speed_button.pressed.connect(func():
		if "owner" in permissions: hud.toggle("Velocidade")
	)
	speed_label = Label.new()
	speed_panel.add_child(speed_label)
	speed_slider = HSlider.new()
	speed_slider.min_value = 0.0
	speed_slider.max_value = 100.0
	speed_slider.step = 1.0
	speed_slider.value = 100.0
	speed_panel.add_child(speed_slider)
	speed_input = LineEdit.new()
	speed_input.text = "100"
	speed_input.placeholder_text = "Percentual (acima de 100 permitido)"
	speed_panel.add_child(speed_input)
	var apply := Button.new()
	apply.text = "Aplicar percentual"
	speed_panel.add_child(apply)
	apply.pressed.connect(func(): apply_speed_text(speed_input.text))
	speed_input.text_submitted.connect(apply_speed_text)
	speed_slider.value_changed.connect(set_speed)
	var reset := Button.new()
	reset.text = "Restaurar padrão"
	speed_panel.add_child(reset)
	reset.pressed.connect(func(): set_speed(100.0))
	speed_label.text = "100% — 20,00 km/h"
	if not OS.has_feature("mobile"):
		nc_button = Button.new()
		nc_button.text = "NC: OFF"
		nc_button.hide()
		panel.add_child(nc_button)
		nc_button.pressed.connect(func():
			execute_command("/nc")
			nc_button.release_focus())
		console_button = Button.new()
		console_button.text = "Console (F8)"
		console_button.hide()
		panel.add_child(console_button)
		console_button.pressed.connect(toggle_console)
		build_console()

func apply_speed_text(value: String):
	if value.is_valid_float(): set_speed(value.to_float())

func set_speed(value: float):
	if not "owner" in permissions or not is_finite(value) or value < 0.0: return
	net.world.call("set_admin_run_percent",value)
	speed_slider.set_value_no_signal(minf(value,100.0))
	speed_input.text = str(value)
	speed_label.text = "%.2f%% — %.2f km/h" % [value, value * 0.2]

func _process(_delta):
	if not net.cloud_active:
		if checked:
			checked = false
			request.cancel_request()
			clear_permissions()
		return
	if not checked:
		checked = true
		send("")
	if is_instance_valid(nc_button):
		nc_button.text = "NC: ON" if net.world.admin_noclip else "NC: OFF"

func send(command: String):
	if not net.cloud_active: return
	if request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		if not command.is_empty(): report("Aguarde o comando anterior.")
		return
	pending_command = command
	var err := request.request(net.cloud_url+"/admin",["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify({"token":net.cloud_token,"command":command}))
	if err != OK:
		if command.is_empty(): checked = false
		report("Falha ao enviar comando.")

func done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
	var command := pending_command
	pending_command = ""
	if not net.cloud_active: return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not data is Dictionary:
		if code in [401,403]: clear_permissions()
		var message: String = str(data.get("error",data.get("message","Falha de conexão administrativa"))) if data is Dictionary else "Falha de conexão administrativa"
		report(message)
		return
	if data.has("permissions"):
		permissions = data.permissions
		opener.visible = not permissions.is_empty()
		var owner := "owner" in permissions
		animation_button.visible = owner
		speed_button.visible = owner
		net.world.admin_owner_authorized = owner and not OS.has_feature("mobile")
		if not owner:
			net.world.call("set_admin_run_percent",100.0)
			net.world.call("set_admin_noclip",false)
		if is_instance_valid(nc_button):
			nc_button.visible = owner
			console_button.visible = not permissions.is_empty()
		for button in command_buttons:
			button.queue_free()
		command_buttons.clear()
		for cmd in permissions:
			if cmd == "owner": continue
			var b := Button.new()
			b.text = "/"+str(cmd)
			panel.add_child(b)
			command_buttons.append(b)
			b.pressed.connect(select_command.bind(str(cmd)))
		if is_instance_valid(console_panel): refresh_suggestions(console_input.text)
	if not command.is_empty():
		report(str(data.get("message",data.get("error","Comando executado"))))

func select_command(cmd: String):
	entry.text = "/"+cmd+" "
	if cmd == "curar": send(entry.text)
	else: entry.grab_focus()

func test_animation(state: String):
	if not "owner" in permissions: return
	net.world.call("preview_admin_animation",state)

func clear_permissions() -> void:
	permissions.clear()
	opener.hide()
	animation_button.hide()
	speed_button.hide()
	net.world.admin_owner_authorized = false
	net.world.call("set_admin_noclip",false)
	if is_instance_valid(console_panel):
		close_console()
		nc_button.hide()
		console_button.hide()
	for button in command_buttons:
		button.queue_free()
	command_buttons.clear()

func build_console() -> void:
	console_panel = PanelContainer.new()
	add_child(console_panel)
	console_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	console_panel.offset_left = 14.0
	console_panel.offset_right = -14.0
	console_panel.offset_top = 14.0
	console_panel.offset_bottom = 332.0
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.025,0.035,0.055,0.97)
	frame.border_color = Color(0.62,0.48,0.24)
	frame.set_border_width_all(1)
	frame.content_margin_left = 12
	frame.content_margin_right = 12
	frame.content_margin_top = 8
	frame.content_margin_bottom = 8
	console_panel.add_theme_stylebox_override("panel",frame)
	var box := VBoxContainer.new()
	console_panel.add_child(box)
	var heading := HBoxContainer.new()
	box.add_child(heading)
	var title := Label.new()
	title.text = "CONSOLE ADM  •  F8 / ESC para fechar"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var close := Button.new()
	close.text = "Fechar"
	heading.add_child(close)
	close.pressed.connect(close_console)
	console_log = Label.new()
	console_log.custom_minimum_size.y = 54
	console_log.text = "Digite / para ver os comandos."
	console_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(console_log)
	console_input = LineEdit.new()
	console_input.placeholder_text = "/  •  Tab completa  •  Enter executa"
	box.add_child(console_input)
	console_input.text_changed.connect(refresh_suggestions)
	console_input.text_submitted.connect(submit_console)
	console_suggestions = ItemList.new()
	console_suggestions.custom_minimum_size.y = 138
	console_suggestions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(console_suggestions)
	console_suggestions.item_clicked.connect(func(index: int,_pos: Vector2,_button: int): choose_suggestion(index))
	console_panel.hide()

func available_commands() -> Array[String]:
	var commands: Array[String] = []
	if permissions.is_empty(): return commands
	commands.append("ajuda")
	if "owner" in permissions:
		commands.append("nc")
		commands.append("velocidade")
	for cmd in permissions:
		if str(cmd) != "owner": commands.append(str(cmd))
	return commands

func refresh_suggestions(value: String) -> void:
	if not is_instance_valid(console_suggestions): return
	console_suggestions.clear()
	console_rows.clear()
	if not value.begins_with("/"): return
	var prefix := value.substr(1).split(" ",false,1)
	var first := str(prefix[0]).to_lower() if not prefix.is_empty() else ""
	for cmd in available_commands():
		if not cmd.begins_with(first): continue
		console_rows.append(cmd)
		console_suggestions.add_item("/"+cmd+" "+str(COMMAND_HELP.get(cmd,"")))
	if not console_rows.is_empty(): console_suggestions.select(0)

func choose_suggestion(index: int) -> void:
	if index < 0 or index >= console_rows.size(): return
	console_input.text = "/"+console_rows[index]+" "
	console_input.caret_column = console_input.text.length()
	console_input.grab_focus()
	refresh_suggestions(console_input.text)

func toggle_console() -> void:
	if OS.has_feature("mobile") or not is_instance_valid(console_panel): return
	if console_panel.visible:
		close_console()
		return
	if permissions.is_empty() or not net.cloud_active: return
	saved_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	net.world.admin_console_open = true
	net.world.camera_mouse_pending = false
	net.world.camera_mouse_dragging = false
	net.world.end_touch_attack()
	net.world.mouse_attack_active = false
	console_panel.show()
	console_panel.move_to_front()
	console_input.text = "/"
	console_input.grab_focus()
	console_input.caret_column = 1
	refresh_suggestions("/")

func close_console() -> void:
	if not is_instance_valid(console_panel) or not console_panel.visible: return
	console_input.release_focus()
	console_panel.hide()
	net.world.admin_console_open = false
	Input.mouse_mode = saved_mouse_mode

func _input(event):
	if OS.has_feature("mobile") or not is_instance_valid(console_panel): return
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode == KEY_F8 or event.physical_keycode == KEY_F8:
		if not permissions.is_empty() or console_panel.visible:
			toggle_console()
			get_viewport().set_input_as_handled()
		return
	if not console_panel.visible: return
	if event.keycode == KEY_ESCAPE:
		close_console()
		get_viewport().set_input_as_handled()
	elif event.keycode in [KEY_UP,KEY_DOWN,KEY_TAB] and not console_rows.is_empty():
		var selected := console_suggestions.get_selected_items()
		var index: int = selected[0] if not selected.is_empty() else 0
		if event.keycode == KEY_TAB:
			choose_suggestion(index)
		else:
			index = posmod(index+(1 if event.keycode == KEY_DOWN else -1),console_rows.size())
			console_suggestions.select(index)
			console_suggestions.ensure_current_is_visible()
		get_viewport().set_input_as_handled()

func report(message: String) -> void:
	status.text = message
	if is_instance_valid(console_log): console_log.text = message

func submit_console(value: String) -> void:
	execute_command(value)
	console_input.text = "/"
	console_input.grab_focus()
	console_input.caret_column = 1
	refresh_suggestions("/")

func execute_command(value: String) -> void:
	var command := value.strip_edges()
	if command.is_empty(): return
	if OS.has_feature("mobile"):
		send(command)
		return
	var args := command.trim_prefix("/").split(" ",false)
	if args.is_empty():
		return
	var op := args[0].to_lower()
	if not op in available_commands():
		report("Comando inexistente ou sem permissão. Digite /ajuda.")
		return
	if op == "ajuda":
		report("Disponíveis: /"+"  /".join(available_commands()))
	elif op == "nc":
		var action := args[1].to_lower() if args.size() > 1 else ""
		if not action in ["","on","off","1","0"]:
			report("Use /nc, /nc on ou /nc off.")
			return
		var enabled: bool = not net.world.admin_noclip if action.is_empty() else action in ["on","1"]
		if net.world.set_admin_noclip(enabled):
			report("NC ON — WASD/setas: voar | Espaço/E: subir | Ctrl/Q: descer | Shift: acelerar | Mouse: direção" if enabled else "NC OFF — colisão normal restaurada")
		else:
			report("NC indisponível: requer conta ADM principal online e personagem vivo.")
	elif op == "velocidade":
		if args.size() != 2 or not args[1].is_valid_float() or not is_finite(args[1].to_float()) or args[1].to_float() < 0.0:
			report("Use /velocidade 100 (ou outro percentual válido).")
			return
		set_speed(args[1].to_float())
		report("Velocidade ADM: "+args[1]+"%")
	else:
		send(command)
