extends Node
var net: Node
var mic := AudioStreamPlayer.new()
var capture := AudioEffectCapture.new()
var req := HTTPRequest.new()
var enabled := false
var input_peak: float = 0.0
var last_voice_ok: int = 0
var awaiting_permission := false
var listening := true
var busy := false
var elapsed := 0.0
var label_status: Label
var mic_button: Button
var quick_mic: Button
var muted := {}
var speakers := {}
var volume := 0.7
var bus_index := -1
var phase := 0.0
var pending := {}
var primed := {}
const PREBUFFER := 1600
const MAX_PENDING := 32000
const RATE := 16000
func _ready():
	add_to_group("voice_controls")
	add_child(req)
	req.timeout = 5
	req.request_completed.connect(received)
	var hud = net.world.get_children().filter(func(n): return n is CanvasLayer)[0]
	var panel: VBoxContainer = hud.window("Voz",Vector2(320,310))
	label_status = hud.label(panel,"Voz desligada")
	mic_button = hud.button(panel,"Ligar microfone",toggle_mic)
	var listen := CheckButton.new()
	listen.text = "Ouvir jogadores próximos"
	listen.button_pressed = listening
	panel.add_child(listen)
	listen.toggled.connect(func(on: bool):
		listening = on
		if not on:
			for speaker in speakers.values(): speaker.stop()
			for speaker in speakers.values(): speaker.queue_free()
			speakers.clear()
			pending.clear()
			primed.clear())
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = volume
	panel.add_child(slider)
	slider.value_changed.connect(func(v: float): volume = v)
	var mute_name := LineEdit.new()
	mute_name.placeholder_text = "Nome do personagem"
	panel.add_child(mute_name)
	hud.button(panel,"Alternar silêncio",func():
		var key := mute_name.text.strip_edges().to_lower()
		if not key.is_empty():
			muted[key] = not muted.get(key,false)
			label_status.text = key + (" silenciado" if muted[key] else " liberado"))
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.layer = 4
	var button := Button.new()
	button.text = "Voz"
	button.position = Vector2(12,165)
	layer.add_child(button)
	button.pressed.connect(func(): hud.toggle("Voz"))
	quick_mic = Button.new()
	quick_mic.position = Vector2(12,205)
	quick_mic.custom_minimum_size = Vector2(52,52)
	quick_mic.focus_mode = Control.FOCUS_NONE
	layer.add_child(quick_mic)
	quick_mic.pressed.connect(toggle_mic)
	refresh_mic_icon()
	# The round mic is supplied by touch.gd on both PC and mobile; hide this duplicate shortcut.
	quick_mic.hide()
	AudioServer.add_bus()
	bus_index = AudioServer.bus_count-1
	AudioServer.set_bus_name(bus_index,"VoiceCapture")
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(bus_index,capture)
	AudioServer.set_bus_mute(bus_index,false)
	AudioServer.set_bus_send(bus_index,"Master")
	var silence := AudioEffectAmplify.new()
	silence.volume_db = -80.0
	AudioServer.add_bus_effect(bus_index,silence)
	mic.bus = "VoiceCapture"
	mic.stream = AudioStreamMicrophone.new()
	add_child(mic)
func refresh_mic_icon():
	if not is_instance_valid(quick_mic): return
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32"><g fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round"><rect x="12" y="3" width="8" height="17" rx="4"/><path d="M8 15v2a8 8 0 0 0 16 0v-2M16 25v4M11 29h10"/>%s</g></svg>' % ["#55dd88" if enabled else "#ff6666", "" if enabled else '<path d="M4 4l24 24"/>']
	var img := Image.new()
	if img.load_svg_from_string(svg) == OK: quick_mic.icon = ImageTexture.create_from_image(img)
	quick_mic.tooltip_text = "Desligar microfone" if enabled else "Ligar microfone"
func toggle_mic():
	if awaiting_permission:
		awaiting_permission = false
		label_status.text = "Microfone desligado"
		return
	if enabled:
		stop_mic()
		return
	if not net.cloud_active:
		label_status.text = "Entre no mundo online"
		return
	if OS.get_name() == "Android":
		var permission := "android.permission.RECORD_AUDIO"
		if not OS.get_granted_permissions().has(permission):
			awaiting_permission = true
			OS.request_permission(permission)
			label_status.text = "Aguardando autorização do microfone..."
			return
	start_mic()

func start_mic():
	awaiting_permission = false
	capture.clear_buffer()
	phase = 0.0
	if is_instance_valid(mic):
		if mic.playing: mic.stop()
		mic.play()
	enabled = true
	refresh_mic_icon()
	if is_instance_valid(mic_button):
		mic_button.text = "Desligar microfone"
	label_status.text = "Microfone ligado • alcance 20 m"
func stop_mic():
	input_peak = 0.0
	enabled = false
	awaiting_permission = false
	refresh_mic_icon()
	mic.stop()
	capture.clear_buffer()
	if is_instance_valid(mic_button): mic_button.text = "Ligar microfone"
	label_status.text = "Microfone desligado"
func _process(delta):
	input_peak = move_toward(input_peak,0.0,delta*1.5)
	if awaiting_permission and OS.get_name() == "Android":
		if OS.get_granted_permissions().has("android.permission.RECORD_AUDIO"):
			start_mic()
	if not net.cloud_active:
		if enabled: stop_mic()
		return
	if listening: pump_audio()
	if not enabled and not listening: return
	elapsed += delta
	if elapsed < 0.11 or busy: return
	elapsed = 0.0
	var bytes := PackedByteArray()
	if enabled:
		var available := capture.get_frames_available()
		var frames := capture.get_buffer(available) if available > 0 else PackedVector2Array()
		var ratio := float(AudioServer.get_mix_rate())/RATE
		var i := phase
		while int(i)<frames.size():
			var sample := frames[int(i)]
			var mono: float = (sample.x+sample.y)*0.5
			input_peak = maxf(input_peak,absf(mono))
			var val := int(clampf(mono,-1.0,1.0)*32767)
			bytes.append(val & 255)
			bytes.append((val >> 8) & 255)
			i += ratio
		phase = maxf(0.0,i-frames.size())
	var payload := {"token":net.cloud_token,"audio":Marshalls.raw_to_base64(bytes) if not bytes.is_empty() else ""}
	busy = req.request(net.cloud_url+"/voice",["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify(payload)) == OK
func received(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
	busy = false
	if not net.cloud_active: return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		label_status.text = "Falha na conexão de voz ("+str(code)+")"
		return
	last_voice_ok = Time.get_ticks_msec()
	if not listening: return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary or not data.get("ok",false): return
	for packet in data.get("packets",[]):
		var name_text := str(packet.get("name",""))
		if muted.get(name_text.to_lower(),false): continue
		var id := str(packet.get("id",""))
		if not speakers.has(id):
			var player := AudioStreamPlayer.new()
			var stream := AudioStreamGenerator.new()
			stream.mix_rate = RATE
			stream.buffer_length = 1.0
			player.stream = stream
			add_child(player)
			player.play()
			speakers[id] = player
		var speaker: AudioStreamPlayer = speakers[id]
		speaker.volume_db = linear_to_db(maxf(volume,0.0001))
		var raw := Marshalls.base64_to_raw(str(packet.get("audio","")))
		var queue: PackedByteArray = pending.get(id,PackedByteArray())
		queue.append_array(raw)
		if queue.size() > MAX_PENDING*2:
			queue = queue.slice(queue.size()-MAX_PENDING*2)
		pending[id] = queue
		label_status.text = "Falando: "+name_text
func pump_audio():
	for id in speakers:
		var speaker: AudioStreamPlayer = speakers[id]
		var playback := speaker.get_stream_playback() as AudioStreamGeneratorPlayback
		if playback == null: continue
		var queue: PackedByteArray = pending.get(id,PackedByteArray())
		if not primed.get(id,false):
			if queue.size() < PREBUFFER*2: continue
			primed[id] = true
		var count := mini(queue.size()/2,maxi(0,playback.get_frames_available()-int(RATE*0.12)))
		if count <= 0: continue
		var frames := PackedVector2Array()
		frames.resize(count)
		for i in range(count):
			var sample := float(queue.decode_s16(i*2))/32768.0
			frames[i] = Vector2(sample,sample)
		if playback.push_buffer(frames):
			pending[id] = queue.slice(count*2)
func _exit_tree():
	mic.stop()
	if bus_index >= 0 and bus_index < AudioServer.bus_count:
		AudioServer.remove_bus(bus_index)
