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
const RATE := 16000
# PCM16 mono at 16 kHz. Keep wire protocol compatible with current server.
const PREBUFFER := 2400
const MOBILE_PREBUFFER := 3200
const MAX_PENDING := 11200
const SEND_INTERVAL := 0.05
const MAX_SEND_BYTES := 12000
const MAX_OUTGOING_BYTES := 32000
const PLAY_AHEAD := 4800
const MOBILE_PLAY_AHEAD := 6400
const FADE_FRAMES := 160
var last_samples := {}
var last_packet_ms := {}
var rebuffer_count := {}
var stable_packets := {}
var fade_remaining := {}
var mic_dc := 0.0
var output_bus := -1
var outgoing_pcm := PackedByteArray()
var playback_capacity := {}
var permission_deadline := 0
var last_toggle_ms := -1000
func _ready():
	add_to_group("voice_controls")
	add_child(req)
	req.timeout = 3
	req.use_threads = true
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
			primed.clear()
			playback_capacity.clear()
			last_samples.clear()
			last_packet_ms.clear()
			rebuffer_count.clear()
			stable_packets.clear()
			fade_remaining.clear())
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
	# A dedicated output bus prevents combined voices from clipping Master.
	AudioServer.add_bus()
	output_bus = AudioServer.bus_count-1
	AudioServer.set_bus_name(output_bus,"VoicePlayback")
	AudioServer.set_bus_send(output_bus,"Master")
	var compressor := AudioEffectCompressor.new()
	compressor.threshold = -12.0
	compressor.ratio = 4.0
	compressor.attack_us = 1000.0
	compressor.release_ms = 120.0
	AudioServer.add_bus_effect(output_bus,compressor)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -2.0
	AudioServer.add_bus_effect(output_bus,limiter)
func refresh_mic_icon():
	if not is_instance_valid(quick_mic): return
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32"><g fill="none" stroke="%s" stroke-width="2.5" stroke-linecap="round"><rect x="12" y="3" width="8" height="17" rx="4"/><path d="M8 15v2a8 8 0 0 0 16 0v-2M16 25v4M11 29h10"/>%s</g></svg>' % ["#55dd88" if enabled else "#ff6666", "" if enabled else '<path d="M4 4l24 24"/>']
	var img := Image.new()
	if img.load_svg_from_string(svg) == OK: quick_mic.icon = ImageTexture.create_from_image(img)
	quick_mic.tooltip_text = "Desligar microfone" if enabled else "Ligar microfone"
func toggle_mic():
	var now := Time.get_ticks_msec()
	if now-last_toggle_ms < 220: return
	last_toggle_ms = now
	if awaiting_permission:
		stop_mic()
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
			permission_deadline = Time.get_ticks_msec()+45000
			OS.request_permission(permission)
			label_status.text = "Aguardando autorização do microfone..."
			return
	start_mic()

func start_mic():
	if not net.cloud_active:
		stop_mic()
		return
	awaiting_permission = false
	outgoing_pcm.clear()
	capture.clear_buffer()
	phase = 0.0
	mic_dc = 0.0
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
	outgoing_pcm.clear()
	phase = 0.0
	capture.clear_buffer()
	# Let the active request finish; cancelling it also discards incoming speech.
	# No new microphone samples are sent after this point.
	if is_instance_valid(mic_button): mic_button.text = "Ligar microfone"
	label_status.text = "Microfone desligado"
func _process(delta):
	input_peak = move_toward(input_peak,0.0,delta*1.5)
	if not net.cloud_active:
		if enabled or awaiting_permission: stop_mic()
		return
	if awaiting_permission and OS.get_name() == "Android":
		if OS.get_granted_permissions().has("android.permission.RECORD_AUDIO"):
			start_mic()
		elif Time.get_ticks_msec() >= permission_deadline:
			awaiting_permission = false
			label_status.text = "Microfone sem autorização"
	if listening: pump_audio()
	if enabled: collect_microphone()
	if not enabled and not listening: return
	elapsed += delta
	if elapsed < SEND_INTERVAL or busy: return
	elapsed = 0.0
	# Keep packets within the existing server limit even after a long request.
	var bytes := outgoing_pcm.slice(0,mini(outgoing_pcm.size(),MAX_SEND_BYTES)) if enabled else PackedByteArray()
	var payload := {"token":net.cloud_token,"audio":Marshalls.raw_to_base64(bytes) if not bytes.is_empty() else ""}
	busy = req.request(net.cloud_url+"/voice",["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify(payload)) == OK
	if busy and not bytes.is_empty():
		outgoing_pcm = outgoing_pcm.slice(bytes.size())

func collect_microphone():
	var available := capture.get_frames_available()
	if available <= 0: return
	var frames := capture.get_buffer(available)
	var ratio := float(AudioServer.get_mix_rate())/RATE
	var i := phase
	while int(i)<frames.size():
		# Average input over each output interval to reduce downsampling aliasing.
		var start := int(i)
		var finish := mini(frames.size(),maxi(start+1,int(i+ratio)))
		var mono := 0.0
		for n in range(start,finish):
			var sample := frames[n]
			mono += (sample.x+sample.y)*0.5
		mono /= float(finish-start)
		# Remove low-frequency/DC impulses and reserve headroom.
		mic_dc += 0.025*(mono-mic_dc)
		mono = clampf((mono-mic_dc)*0.82,-0.85,0.85)
		input_peak = maxf(input_peak,absf(mono))
		var val := int(mono*32767.0)
		outgoing_pcm.append(val & 255)
		outgoing_pcm.append((val >> 8) & 255)
		i += ratio
	phase = maxf(0.0,i-frames.size())
	# Keep more than a single HTTP packet to survive request jitter.
	if outgoing_pcm.size() > MAX_OUTGOING_BYTES:
		outgoing_pcm = outgoing_pcm.slice(outgoing_pcm.size()-MAX_OUTGOING_BYTES)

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
			stream.mix_rate_mode = AudioStreamGenerator.MIX_RATE_CUSTOM
			stream.mix_rate = RATE
			stream.buffer_length = 1.0
			player.stream = stream
			player.bus = "VoicePlayback"
			add_child(player)
			player.play()
			speakers[id] = player
			var playback := player.get_stream_playback() as AudioStreamGeneratorPlayback
			if playback != null: playback_capacity[id] = playback.get_frames_available()
		var speaker: AudioStreamPlayer = speakers[id]
		# Keep speaker output below clipping, especially on phones.
		speaker.volume_db = linear_to_db(maxf(volume*0.72,0.0001))
		var raw := Marshalls.base64_to_raw(str(packet.get("audio","")))
		if raw.is_empty() or raw.size()%2 != 0: continue
		var queue: PackedByteArray = pending.get(id,PackedByteArray())
		queue.append_array(raw)
		if queue.size() > MAX_PENDING*2:
			queue = queue.slice(queue.size()-MAX_PENDING*2)
		pending[id] = queue
		last_packet_ms[id] = Time.get_ticks_msec()
		stable_packets[id] = int(stable_packets.get(id,0))+1
		if int(stable_packets[id]) >= 40:
			rebuffer_count[id] = maxi(0,int(rebuffer_count.get(id,0))-1)
			stable_packets[id] = 0
		label_status.text = "Falando: "+name_text
func pump_audio():
	var mobile := OS.has_feature("mobile")
	var target := MOBILE_PREBUFFER if mobile else PREBUFFER
	var ahead := MOBILE_PLAY_AHEAD if mobile else PLAY_AHEAD
	for id in speakers.keys():
		var speaker: AudioStreamPlayer = speakers[id]
		var playback := speaker.get_stream_playback() as AudioStreamGeneratorPlayback
		if playback == null: continue
		var queue: PackedByteArray = pending.get(id,PackedByteArray())
		var available := playback.get_frames_available()
		var capacity := int(playback_capacity.get(id,available))
		if capacity <= 0:
			capacity = available
			playback_capacity[id] = capacity
		var buffered := maxi(0,capacity-available)
		var silence_ms := Time.get_ticks_msec()-int(last_packet_ms.get(id,0))
		if silence_ms > 15000 and queue.is_empty() and not primed.get(id,false):
			speaker.queue_free()
			speakers.erase(id)
			pending.erase(id)
			primed.erase(id)
			playback_capacity.erase(id)
			last_samples.erase(id)
			last_packet_ms.erase(id)
			rebuffer_count.erase(id)
			stable_packets.erase(id)
			fade_remaining.erase(id)
			continue
		# When a gap is imminent, fade to zero and re-prime rather than
		# replaying isolated tiny bursts (the repeated thump on mobile).
		if primed.get(id,false) and buffered < FADE_FRAMES and queue.is_empty():
			primed[id] = false
			if silence_ms < 250:
				rebuffer_count[id] = mini(4,int(rebuffer_count.get(id,0))+1)
				stable_packets[id] = 0
		if not primed.get(id,false):
			var adaptive_target := target+int(rebuffer_count.get(id,0))*640
			if queue.size() >= adaptive_target*2 or (not queue.is_empty() and silence_ms > 230):
				primed[id] = true
				fade_remaining[id] = FADE_FRAMES
			else:
				# Feed continuous silence so the audio driver never starves.
				var pad := mini(available,maxi(0,640-buffered))
				if pad > 0:
					var quiet := PackedVector2Array()
					quiet.resize(pad)
					var last := float(last_samples.get(id,0.0))
					for i in range(pad):
						var value := last*maxf(0.0,1.0-float(i+1)/FADE_FRAMES)
						quiet[i] = Vector2(value,value)
					if playback.push_buffer(quiet):
						last_samples[id] = quiet[pad-1].x
				continue
		var count := mini(int(queue.size()/2.0),mini(available,maxi(0,ahead+int(rebuffer_count.get(id,0))*640-buffered)))
		if count <= 0: continue
		var frames := PackedVector2Array()
		frames.resize(count)
		var fade := int(fade_remaining.get(id,0))
		var last := float(last_samples.get(id,0.0))
		var tail := queue.size()/2.0 <= count and silence_ms > 250
		for i in range(count):
			var sample := float(queue.decode_s16(i*2))/32768.0
			sample = clampf(sample,-0.9,0.9)
			if fade > 0:
				sample *= 1.0-float(fade)/FADE_FRAMES
				fade -= 1
			if tail:
				sample *= minf(1.0,float(count-i-1)/FADE_FRAMES)
			frames[i] = Vector2(sample,sample)
			last = sample
		if playback.push_buffer(frames):
			pending[id] = queue.slice(count*2)
			fade_remaining[id] = fade
			last_samples[id] = last
func _exit_tree():
	mic.stop()
	if output_bus >= 0 and output_bus < AudioServer.bus_count:
		AudioServer.remove_bus(output_bus)
	if bus_index >= 0 and bus_index < AudioServer.bus_count:
		AudioServer.remove_bus(bus_index)
