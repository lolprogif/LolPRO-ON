extends Control
var world: Node3D
var fingers := {}
var attack_finger := -2
var attack_last_position := Vector2.ZERO

func start_attack_control(index: int) -> void:
	if attack_finger != -2: return
	attack_finger = index
	attack_last_position = fingers[index][1]
	world.begin_touch_attack()

func drag_attack_control(index: int, position_on_screen: Vector2) -> void:
	if attack_finger != index or not fingers.has(index): return
	# Swipe from the last event, not the center of the button. This matches camera drag.
	var relative := position_on_screen-attack_last_position
	attack_last_position = position_on_screen
	world.aim_touch_attack(relative)

func stop_attack_control(index: int = -2) -> void:
	if index != -2 and attack_finger != index: return
	attack_finger = -2
	attack_last_position = Vector2.ZERO
	if is_instance_valid(world): world.end_touch_attack()
var zoom_touches := {}
var pinch_span := 0.0
var pinch_locked := false
var tap_origins := {}
var tap_started_ms := {}
var gesture_left := {}
const TOUCH_DRAG_THRESHOLD := 18.0
var defaults := {"move":Vector2(0.15,0.78),"jump":Vector2(0.92,0.78),"attack":Vector2(0.78,0.78),"run":Vector2(0.78,0.56),"mic":Vector2(0.08,0.43),"crouch":Vector2(0.92,0.56),"reload":Vector2(0.66,0.78)}
var positions := {}
var radii := {}
var editing := false
var selected := "attack"
var settings := ConfigFile.new()
var toolbar: VBoxContainer
var size_slider: HSlider
var profile := "offline"
var toolbar_drag := false
var toolbar_offset := Vector2.ZERO
func is_mobile_platform() -> bool:
	return OS.get_name() in ["Android","iOS"] or OS.has_feature("mobile")
func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process_input(true)
	set_process_unhandled_input(true)
	z_index = 100
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("mobile_hud")
	profile = str(get_tree().get_meta("hud_profile","offline"))
	settings.load("user://mobile_hud.cfg")
	reset_layout()
	for key in defaults:
		var p = settings.get_value(profile,key,defaults[key])
		if p is Vector2: positions[key] = p.clamp(Vector2.ZERO,Vector2.ONE)
		radii[key] = clampf(float(settings.get_value(profile,key+"_radius",radii[key])),24,85)
	toolbar = VBoxContainer.new()
	add_child(toolbar)
	toolbar.position = settings.get_value(profile,"toolbar_position",Vector2(8,8))
	var panel_theme := Theme.new()
	panel_theme.default_font_size = 14
	for state in ["normal","hover","pressed","focus"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color("17151eee")
		skin.border_color = Color("c4a15d")
		skin.set_border_width_all(1)
		skin.set_corner_radius_all(7)
		skin.content_margin_left = 10
		skin.content_margin_right = 10
		skin.content_margin_top = 6
		skin.content_margin_bottom = 6
		panel_theme.set_stylebox(state,"Button",skin)
	toolbar.theme = panel_theme
	var grip := Button.new()
	grip.text = "↔ Editor de HUD"
	toolbar.add_child(grip)
	grip.gui_input.connect(drag_toolbar)
	var actions := HBoxContainer.new()
	toolbar.add_child(actions)
	var save := Button.new()
	save.text = "Salvar"
	actions.add_child(save)
	save.pressed.connect(save_layout)
	var reset := Button.new()
	reset.text = "Padrão"
	actions.add_child(reset)
	reset.pressed.connect(func(): reset_layout(); size_slider.set_value_no_signal(radii[selected]))
	var cancel := Button.new()
	cancel.text = "Cancelar"
	actions.add_child(cancel)
	cancel.pressed.connect(cancel_layout)
	var size_label := Label.new()
	size_label.text = "Tamanho do botão selecionado"
	toolbar.add_child(size_label)
	size_slider = HSlider.new()
	size_slider.min_value = 24
	size_slider.max_value = 85
	size_slider.custom_minimum_size.x = 110
	toolbar.add_child(size_slider)
	size_slider.value_changed.connect(func(value: float): radii[selected] = value)
	toolbar.hide()
func drag_toolbar(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		toolbar_drag = event.pressed
		toolbar_offset = get_global_mouse_position()-toolbar.position
	elif event is InputEventMouseMotion and toolbar_drag:
		toolbar.position = (get_global_mouse_position()-toolbar_offset).clamp(Vector2.ZERO,(get_viewport_rect().size-toolbar.size).max(Vector2.ZERO))
	elif event is InputEventScreenTouch:
		toolbar_drag = event.pressed
		toolbar_offset = event.position
	elif event is InputEventScreenDrag and toolbar_drag:
		toolbar.position = (toolbar.position+event.relative).clamp(Vector2.ZERO,(get_viewport_rect().size-toolbar.size).max(Vector2.ZERO))

func reset_layout():
	if is_instance_valid(toolbar): toolbar.position = Vector2(8,8)
	positions = defaults.duplicate()
	radii = {"move":45.0,"jump":36.0,"attack":36.0,"run":36.0,"mic":28.0,"crouch":36.0,"reload":30.0}
func center(key: String) -> Vector2:
	var v := get_viewport_rect().size
	var r := float(radii[key])
	return (positions[key]*v).clamp(Vector2(r,r),Vector2(maxf(r,v.x-r),maxf(r,v.y-r)))
func edit_layout():
	stop_attack_control()
	zoom_touches.clear()
	tap_origins.clear()
	tap_started_ms.clear()
	pinch_locked = false
	pinch_span = 0.0
	fingers.clear()
	world.touch_dir = Vector2.ZERO
	world.touch_jump = false
	editing = true
	size_slider.set_value_no_signal(radii[selected])
	toolbar.show()
	toolbar.position = toolbar.position.clamp(Vector2.ZERO,(get_viewport_rect().size-toolbar.size).max(Vector2.ZERO))
func save_layout():
	settings.set_value(profile,"toolbar_position",toolbar.position)
	for key in defaults:
		settings.set_value(profile,key,positions[key])
		settings.set_value(profile,key+"_radius",radii[key])
	if settings.save("user://mobile_hud.cfg") != OK: return
	finish_edit()
func cancel_layout():
	reset_layout()
	toolbar.position = settings.get_value(profile,"toolbar_position",Vector2(8,8))
	for key in defaults:
		positions[key] = settings.get_value(profile,key,defaults[key])
		radii[key] = clampf(float(settings.get_value(profile,key+"_radius",radii[key])),24,85)
	finish_edit()
func finish_edit():
	stop_attack_control()
	editing = false
	fingers.clear()
	toolbar.hide()
func gui_owns_point(point: Vector2) -> bool:
	for child in world.get_children():
		if child is CanvasLayer and child.has_method("blocks_world_pointer"):
			return child.blocks_world_pointer(point)
	return false

func _input(event):
	if is_instance_valid(world.net) and world.net.cloud_active and world.net.health <= 0:
		stop_attack_control()
		fingers.clear()
		zoom_touches.clear()
		tap_origins.clear()
		tap_started_ms.clear()
		pinch_span = 0.0
		pinch_locked = false
		world.touch_dir = Vector2.ZERO
		world.touch_jump = false
		return
	# Android emits synthetic mouse events for touches; process each physical touch once.
	if is_mobile_platform() and (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	# Only continue gestures already owned by the world; new touches go through GUI first.
	if is_mobile_platform() and not editing and (event is InputEventScreenTouch or event is InputEventScreenDrag) and zoom_touches.has(event.index):
		if handle_pinch(event):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if editing and toolbar.get_global_rect().has_point(event.position):
				return
			if not editing and gui_owns_point(event.position): return
			var hit := ""
			var nearest := INF
			for key in defaults:
				if key=="reload" and not editing and not world.rifle_mode.is_equipped(world.models.get("Avatar")): continue
				var d: float = event.position.distance_to(center(key))
				if d <= float(radii[key]) and d < nearest:
					hit = key
					nearest = d
			if hit.is_empty(): return
			fingers[-1] = [hit,event.position]
			if editing:
				selected = hit
				size_slider.set_value_no_signal(radii[hit])
			elif hit == "move":
				tap_origins.clear()
			elif hit == "jump": world.touch_jump = true
			elif hit == "attack": start_attack_control(-1)
			elif hit == "run": world.touch_run = not world.touch_run
			elif hit == "crouch": world.toggle_crouch()
			elif hit == "mic": toggle_mobile_mic()
			elif hit == "reload": world.reload_rifle()
			get_viewport().set_input_as_handled()
		elif fingers.has(-1):
			var released_key: String = fingers[-1][0]
			if released_key == "move": world.touch_dir = Vector2.ZERO
			if released_key == "jump": world.touch_jump = false
			if released_key == "attack": stop_attack_control(-1)
			fingers.erase(-1)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and fingers.has(-1):
		var mouse_key: String = fingers[-1][0]
		if editing:
			var viewport_size := get_viewport_rect().size
			var radius := float(radii[mouse_key])
			positions[mouse_key] = event.position.clamp(Vector2(radius,radius),Vector2(maxf(radius,viewport_size.x-radius),maxf(radius,viewport_size.y-radius)))/viewport_size
		elif mouse_key == "move":
			world.touch_dir = ((event.position-fingers[-1][1])/float(radii[mouse_key])).limit_length()
		elif mouse_key == "attack": drag_attack_control(-1,event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed:
			if editing and toolbar.get_global_rect().has_point(event.position):
				return
			if not editing and gui_owns_point(event.position): return
			var hit := ""
			var nearest := INF
			for key in defaults:
				if key=="reload" and not editing and not world.rifle_mode.is_equipped(world.models.get("Avatar")): continue
				var d: float = event.position.distance_to(center(key))
				if d <= float(radii[key]) and d < nearest:
					hit = key
					nearest = d
			if hit.is_empty():
				if editing: get_viewport().set_input_as_handled()
				return
			fingers[event.index] = [hit,event.position]
			if editing:
				selected = hit
				size_slider.set_value_no_signal(radii[hit])
			elif hit == "jump": world.touch_jump = true
			elif hit == "attack": start_attack_control(event.index)
			elif hit == "run": world.touch_run = not world.touch_run
			elif hit == "crouch": world.toggle_crouch()
			elif hit == "mic": toggle_mobile_mic()
			elif hit == "reload": world.reload_rifle()
			get_viewport().set_input_as_handled()
		elif fingers.has(event.index):
			var key: String = fingers[event.index][0]
			if key == "move": world.touch_dir = Vector2.ZERO
			if key == "jump": world.touch_jump = false
			if key == "attack": stop_attack_control(event.index)
			fingers.erase(event.index)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if fingers.has(event.index):
			var key: String = fingers[event.index][0]
			if editing:
				var v := get_viewport_rect().size
				var r := float(radii[key])
				positions[key] = event.position.clamp(Vector2(r,r),Vector2(maxf(r,v.x-r),maxf(r,v.y-r)))/v
			elif key == "move": world.touch_dir = ((event.position-fingers[event.index][1])/float(radii[key])).limit_length()
			elif key == "attack": drag_attack_control(event.index,event.position)
			get_viewport().set_input_as_handled()
func _unhandled_input(event: InputEvent):
	# The joystick, action buttons and GUI keep their own touches.
	if not is_mobile_platform() or editing: return
	if is_instance_valid(world.net) and world.net.cloud_active and world.net.health <= 0: return
	if event is InputEventScreenTouch and event.pressed and not fingers.has(event.index):
		if gui_owns_point(event.position): return
		if handle_pinch(event):
			get_viewport().set_input_as_handled()

func handle_pinch(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if not event.pressed:
			var tracked := zoom_touches.has(event.index)
			var was_locked := pinch_locked
			if tracked and not was_locked and tap_origins.has(event.index):
				var start: Vector2 = tap_origins[event.index]
				if start.distance_to(event.position) < TOUCH_DRAG_THRESHOLD and not fingers.values().any(func(v): return v[0] == "move"):
					if not world.try_guard_click(event.position):
						world.click_world(event.position, bool(gesture_left.get(event.index,false)),true)
			gesture_left.erase(event.index)
			zoom_touches.erase(event.index)
			tap_origins.erase(event.index)
			tap_started_ms.erase(event.index)
			pinch_span = 0.0
			if zoom_touches.is_empty():
				pinch_locked = false
			return tracked or was_locked
		if not pinch_locked:
			for key in defaults:
				if event.position.distance_to(center(key)) <= float(radii[key]):
					return false
		zoom_touches[event.index] = event.position
		gesture_left[event.index] = event.position.x < get_viewport_rect().size.x * 0.5
		tap_origins[event.index] = event.position
		tap_started_ms[event.index] = Time.get_ticks_msec()
		if zoom_touches.size() >= 2:
			pinch_locked = true
			stop_attack_control()
			fingers.clear()
			world.touch_dir = Vector2.ZERO
			world.touch_jump = false
			world.click_moving = false
			world.auto_attack = false
			var points := zoom_touches.values()
			pinch_span = points[0].distance_to(points[1])
		return true
	elif event is InputEventScreenDrag and zoom_touches.has(event.index):
		zoom_touches[event.index] = event.position
		var drag_delta: Vector2 = event.relative
		if tap_origins.has(event.index):
			var initial: Vector2 = tap_origins[event.index]
			if initial.distance_to(event.position) >= TOUCH_DRAG_THRESHOLD:
				tap_origins.erase(event.index)
				tap_started_ms.erase(event.index)
				drag_delta = event.position-initial
			else:
				drag_delta = Vector2.ZERO
		if pinch_locked:
			world.touch_dir = Vector2.ZERO
			world.touch_jump = false
			world.click_moving = false
			world.auto_attack = false
			if zoom_touches.size() >= 2:
				var points := zoom_touches.values()
				var span: float = points[0].distance_to(points[1])
				if pinch_span > 8.0 and span > 8.0:
					world.distance = clampf(world.distance * pinch_span / span,0.35,36.0)
				pinch_span = span
			world.rotate_camera_drag(event.relative,0.5*world.touch_sensitivity/50.0)
		elif not tap_origins.has(event.index) and not bool(gesture_left.get(event.index,false)):
			world.rotate_camera_drag(drag_delta,world.touch_sensitivity/50.0)
		return true
	return pinch_locked

func toggle_mobile_mic():
	var voice := get_tree().get_first_node_in_group("voice_controls")
	if is_instance_valid(voice):
		voice.toggle_mic()
	else:
		push_warning("Controle de voz ainda não foi inicializado")

func _process(_delta):
	if attack_finger != -2 and not world.touch_attack_active:
		fingers.erase(attack_finger)
		stop_attack_control()
	queue_redraw()
func _draw():
	for key in defaults:
		if key=="reload" and not editing and not world.rifle_mode.is_equipped(world.models.get("Avatar")): continue
		var p := center(key)
		var r := float(radii[key])
		draw_circle(p,r,Color("10141cbb"))
		var rim := Color("f7d88a") if editing and selected==key else Color("b69a59")
		draw_arc(p,r-1.5,0,TAU,64,rim,2.0,true)
		draw_arc(p,r*0.84,0,TAU,48,Color("b69a5944"),1.0,true)
		if key == "move":
			draw_circle(p+world.touch_dir*r*0.45,r*0.27,Color("b69a5977"))
		if key == "attack" and world.touch_attack_active:
			draw_arc(p,r-2.0,0,TAU,64,Color("f7d88a"),3.0,true)
		if key == "mic":
			var voice = get_tree().get_first_node_in_group("voice_controls")
			var active: bool = is_instance_valid(voice) and voice.enabled
			var c := Color("#55dd88") if active else Color("#ff6666")
			var w := maxf(2.0,r*0.08)
			draw_rect(Rect2(p+Vector2(-r*0.16,-r*0.55),Vector2(r*0.32,r*0.65)),c,true)
			draw_arc(p+Vector2(0,-r*0.08),r*0.34,0,PI,24,c,w,true)
			draw_line(p+Vector2(0,r*0.26),p+Vector2(0,r*0.55),c,w,true)
			draw_line(p+Vector2(-r*0.23,r*0.55),p+Vector2(r*0.23,r*0.55),c,w,true)
			if not active: draw_line(p+Vector2(-r*0.6,-r*0.6),p+Vector2(r*0.6,r*0.6),c,w,true)
			if active:
				var peak: float = float(voice.input_peak)
				var connected: bool = voice.last_voice_ok > 0 and Time.get_ticks_msec()-int(voice.last_voice_ok) < 2500
				for bar in range(4):
					var h: float = 4.0 + float(bar)*4.0
					var lit: bool = peak > 0.008 * pow(2.0,float(bar))
					var tint: Color = Color("55dd88") if lit else Color("555555")
					draw_rect(Rect2(p+Vector2(r+3.0+float(bar)*5.0,8.0-h),Vector2(3.0,h)),tint)
				draw_circle(p+Vector2(r+12.0,14.0),3.0,Color("55dd88") if connected else Color("ffb347"))
			continue
		var caption := str({"crouch":"Levantar" if world.crouching else "Agachar","move":"Mover","jump":"Pular","attack":"Atirar" if world.rifle_mode.is_equipped(world.models.get("Avatar")) else "Atacar","reload":"Recarregar","run":"Andar" if world.touch_run else "Correr"}[key])
		var font := ThemeDB.fallback_font
		var fs := int(clampf(r*0.4,12,24))
		draw_string(font,p+Vector2(-font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x/2,fs/3.0),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,fs)
