extends Node
# User-adjustable in-game panels, persisted independently on desktop and mobile.
const FILE := "user://floating_windows.cfg"
var panel: Control
var key := ""
var minimum := Vector2(220,100)
var mode := 0
var finger := -1
var origin := Vector2.ZERO
var initial_position := Vector2.ZERO
var initial_size := Vector2.ZERO

func configure(target: Control, header: Control, grip: Control, id: String, min_size: Vector2) -> void:
	panel = target
	key = id + ("_mobile" if OS.has_feature("mobile") else "_pc")
	minimum = min_size
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	header.tooltip_text = "Arraste para mover"
	header.gui_input.connect(_begin.bind(1,header))
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	grip.tooltip_text = "Arraste para mudar o tamanho"
	grip.gui_input.connect(_begin.bind(2,grip))
	panel.get_viewport().size_changed.connect(_screen_changed)
	call_deferred("_restore")

func _parent_transform() -> Transform2D:
	var parent := panel.get_parent()
	if parent is Control:
		return (parent as Control).get_global_transform_with_canvas()
	return panel.get_canvas_transform()

func _pointer(screen: Vector2) -> Vector2:
	return _parent_transform().affine_inverse()*screen

func _screen_size() -> Vector2:
	var parent := panel.get_parent()
	if parent is Control: return (parent as Control).size
	return panel.get_viewport_rect().size

func _absolute() -> void:
	var p := panel.position
	var s := panel.size
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.position = p
	panel.size = s

func _fit(p: Vector2, s: Vector2) -> void:
	var available := _screen_size()
	var low := minimum.max(panel.get_combined_minimum_size())
	var high := available.max(low)
	panel.size = s.clamp(low,high)
	panel.position = p.clamp(Vector2.ZERO,(available-panel.size).max(Vector2.ZERO))

func _restore() -> void:
	if not is_instance_valid(panel): return
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK and cfg.has_section(key):
		_absolute()
		_fit(cfg.get_value(key,"position",panel.position),cfg.get_value(key,"size",panel.size))

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	cfg.set_value(key,"position",panel.position)
	cfg.set_value(key,"size",panel.size)
	cfg.save(FILE)

func _screen_changed() -> void:
	if not is_instance_valid(panel): return
	# Keep a customized panel reachable after screen or orientation changes.
	var cfg := ConfigFile.new()
	if mode != 0 or (cfg.load(FILE) == OK and cfg.has_section(key)):
		_absolute()
		_fit(panel.position,panel.size)

func _begin(event: InputEvent, action: int, handle: Control) -> void:
	if mode != 0 or not panel.is_visible_in_tree(): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		finger = -1
	elif event is InputEventScreenTouch and event.pressed:
		finger = event.index
	else:
		return
	_absolute()
	mode = action
	origin = _pointer(handle.get_global_transform_with_canvas()*event.position)
	initial_position = panel.position
	initial_size = panel.size
	panel.move_to_front()
	get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if mode == 0: return
	if not is_instance_valid(panel) or not panel.is_visible_in_tree():
		mode = 0
		return
	var point := Vector2.ZERO
	if event is InputEventMouseButton and finger < 0 and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		mode = 0
		_save()
		get_viewport().set_input_as_handled()
		return
	elif event is InputEventScreenTouch and event.index == finger and not event.pressed:
		mode = 0
		_save()
		get_viewport().set_input_as_handled()
		return
	elif event is InputEventMouseMotion and finger < 0:
		point = _pointer(event.position)
	elif event is InputEventScreenDrag and event.index == finger:
		point = _pointer(event.position)
	else:
		return
	var change := point-origin
	if mode == 1:
		_fit(initial_position+change,initial_size)
	else:
		var limit := (_screen_size()-initial_position).max(minimum)
		_fit(initial_position,(initial_size+change).min(limit))
	get_viewport().set_input_as_handled()
