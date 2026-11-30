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
	entry.text_submitted.connect(send)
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

func apply_speed_text(value: String):
	if value.is_valid_float(): set_speed(value.to_float())

func set_speed(value: float):
	if not "owner" in permissions or not is_finite(value) or value < 0.0: return
	net.world.call("set_admin_run_percent",value)
	speed_slider.set_value_no_signal(minf(value,100.0))
	speed_input.text = str(value)
	speed_label.text = "%.2f%% — %.2f km/h" % [value, value * 0.2]

func _process(_delta):
	if not checked and net.cloud_active:
		checked = true
		send("")
func send(command: String):
	if not net.cloud_active or request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED: return
	request.request(net.cloud_url+"/admin",["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify({"token":net.cloud_token,"command":command}))
func done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		status.text = "Falha de conexão administrativa"
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary: return
	if data.has("permissions"):
		permissions = data.permissions
		opener.visible = not permissions.is_empty()
		animation_button.visible = "owner" in permissions
		speed_button.visible = "owner" in permissions
		if not "owner" in permissions: net.world.call("set_admin_run_percent",100.0)
		for cmd in permissions:
			if cmd == "owner": continue
			var b := Button.new()
			b.text = "/"+str(cmd)
			panel.add_child(b)
			b.pressed.connect(select_command.bind(str(cmd)))
	status.text = str(data.get("message",data.get("error","")))
func select_command(cmd: String):
	entry.text = "/"+cmd+" "
	if cmd == "curar": send(entry.text)
	else: entry.grab_focus()

func test_animation(state: String):
	if not "owner" in permissions: return
	net.world.call("preview_admin_animation",state)
