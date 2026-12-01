extends Node
# Android-only updater. The OS download service survives scene changes and process restarts.
const MANIFEST := "https://raw.githubusercontent.com/lolprogif/LolPRO-ON/main/latest.json"
const PREFIX := "https://github.com/lolprogif/LolPRO-ON/releases/download/v"
const FloatingPanel = preload("res://floating_panel.gd")
const STATE := "user://android_update.cfg"
const MIME := "application/vnd.android.package-archive"
var bridge
var activity
var manager
var request: HTTPRequest
var panel: PanelContainer
var status: Label
var bar: ProgressBar
var action: Button
var fallback: Button
var download_id: int = -1
var target := ""
var url := ""
var elapsed := 0.0
var installer_opened := false
var permission_opened := false
var current := ""

func _ready() -> void:
	if not OS.has_feature("android"):
		set_process(false)
		return
	current = str(ProjectSettings.get_setting("application/config/version", "0.9"))
	_make_ui()
	request = HTTPRequest.new()
	add_child(request)
	request.timeout = 20
	request.use_threads = true
	request.request_completed.connect(_manifest_done)
	if Engine.has_singleton("AndroidRuntime"):
		var runtime = Engine.get_singleton("AndroidRuntime")
		activity = runtime.getActivity()
		bridge = JavaClassWrapper
		if activity != null:
			manager = activity.getSystemService("download")
	if manager != null:
		var cfg := ConfigFile.new()
		if cfg.load(STATE) == OK:
			download_id = int(cfg.get_value("update", "id", -1))
			target = str(cfg.get_value("update", "version", ""))
			url = str(cfg.get_value("update", "url", ""))
			if download_id >= 0 and not _newer(target, current):
				_clear_download()
	await get_tree().create_timer(2.0).timeout
	if download_id >= 0:
		_show("Retomando atualização do Android...")
	else:
		check(false)

func _make_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	panel = PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -280
	panel.offset_right = 280
	panel.offset_top = -150
	panel.offset_bottom = -10
	var box := VBoxContainer.new()
	panel.add_child(box)
	var heading := Label.new()
	heading.text = "ATUALIZAÇÃO  •  Arraste para mover"
	box.add_child(heading)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	bar = ProgressBar.new()
	bar.max_value = 100.0
	bar.custom_minimum_size.y = 22
	box.add_child(bar)
	action = Button.new()
	action.text = "Tentar novamente"
	action.pressed.connect(_retry)
	box.add_child(action)
	fallback = Button.new()
	fallback.text = "Baixar pelo navegador (alternativa)"
	fallback.pressed.connect(func():
		if _valid_url(url):
			OS.shell_open(url)
		else:
			OS.shell_open("https://lolprogif.github.io/LolPRO-ON/"))
	box.add_child(fallback)
	var grip := Label.new()
	grip.text = "Redimensionar  ◢"
	grip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grip.custom_minimum_size.y = 28
	box.add_child(grip)
	var adjust := FloatingPanel.new()
	panel.add_child(adjust)
	adjust.configure(panel,heading,grip,"atualizacao",Vector2(260,100))
	panel.hide()

func _show(message: String, can_retry: bool = false) -> void:
	panel.show()
	status.text = message
	action.visible = can_retry
	fallback.visible = can_retry

func _valid_url(value: String) -> bool:
	return value.begins_with(PREFIX) and value.ends_with("/LolPRO-ON.apk")

func _newer(a: String, b: String) -> bool:
	var aa := a.split(".")
	var bb := b.split(".")
	for i in range(maxi(aa.size(), bb.size())):
		var x := int(aa[i]) if i < aa.size() else 0
		var y := int(bb[i]) if i < bb.size() else 0
		if x != y:
			return x > y
	return false

func check(manual: bool = true) -> void:
	if not OS.has_feature("android") or request == null:
		return
	if download_id < 0:
		action.text = "Tentar novamente"
		bar.value = 0
	if download_id >= 0:
		_show("Verificando download existente...")
		installer_opened = false
		permission_opened = false
		_poll()
		return
	if request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	if manual:
		_show("Verificando atualização...")
	if request.request(MANIFEST+"?t="+str(Time.get_unix_time_from_system()), ["Cache-Control: no-cache"]) != OK and manual:
		_show("Não foi possível verificar a atualização.", true)

func _manifest_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if panel.visible:
			_show("Falha ao consultar a versão.", true)
		return
	var manifest = JSON.parse_string(body.get_string_from_utf8())
	if not manifest is Dictionary or str(manifest.get("status", "")) != "published":
		if panel.visible:
			_show("Nenhuma atualização publicada.", true)
		return
	var candidate := str(manifest.get("android_url", ""))
	if not _valid_url(candidate):
		if panel.visible:
			_show("APK ainda não publicado.", true)
		return
	# Android and Windows may publish at different times. Use the actual APK tag.
	var version := candidate.trim_prefix(PREFIX).trim_suffix("/LolPRO-ON.apk")
	if not _newer(version, current):
		if panel.visible:
			_show("Seu jogo já está atualizado.")
			await get_tree().create_timer(3.0).timeout
			if download_id < 0:
				panel.hide()
		return
	url = candidate
	target = version
	if manager == null:
		_show("Instalador interno indisponível neste aparelho.", true)
		return
	_start_download()

func _start_download() -> void:
	var Uri = bridge.wrap("android.net.Uri")
	var Request = bridge.wrap("android.app.DownloadManager$Request")
	# Nested Java classes use their binary class name as constructor.
	var apk_uri = Uri.parse(url)
	if apk_uri == null or bridge.get_exception() != null:
		_show("Endereço do APK inválido.", true)
		return
	var job = Request.call("DownloadManager$Request", apk_uri)
	if job == null or bridge.get_exception() != null:
		_show_java_error("Não foi possível preparar o APK")
		return
	job.setTitle("LolPRO-ON " + target)
	job.setDescription("Atualização do jogo")
	job.setMimeType(MIME)
	job.setNotificationVisibility(0)
	job.setDestinationInExternalFilesDir(activity, "Download", "LolPRO-ON-" + target + ".apk")
	if bridge.get_exception() != null:
		_show_java_error("Falha ao preparar a pasta do APK")
		return
	var queued = manager.enqueue(job)
	if queued == null or bridge.get_exception() != null:
		_show_java_error("Falha ao iniciar download interno")
		return
	download_id = int(queued)
	if bridge.get_exception() != null or download_id <= 0:
		download_id = -1
		_show("Falha ao iniciar download interno.", true)
		return
	var cfg := ConfigFile.new()
	cfg.set_value("update", "id", download_id)
	cfg.set_value("update", "version", target)
	cfg.set_value("update", "url", url)
	cfg.save(STATE)
	bar.value = 0
	installer_opened = false
	permission_opened = false
	_show("Baixando atualização... 0%")

func _process(delta: float) -> void:
	if download_id < 0 or manager == null or not is_instance_valid(panel):
		return
	elapsed += delta
	if elapsed >= 1.0:
		elapsed = 0.0
		_poll()

func _poll() -> void:
	if download_id < 0 or manager == null:
		return
	var Query = bridge.wrap("android.app.DownloadManager$Query")
	var query = Query.call("DownloadManager$Query")
	if query == null or bridge.get_exception() != null:
		_show_java_error("Não foi possível preparar a consulta do download")
		return
	query.setFilterById(PackedInt64Array([download_id]))
	if bridge.get_exception() != null:
		_show_java_error("Não foi possível filtrar o download")
		return
	var cursor = manager.query(query)
	if cursor == null or bridge.get_exception() != null:
		_show_java_error("Não foi possível consultar o download")
		return
	if not cursor.moveToFirst():
		cursor.close()
		_clear_download()
		_show("Download não encontrado. Tente novamente.", true)
		return
	var state := int(cursor.getInt(cursor.getColumnIndexOrThrow("status")))
	var received := int(cursor.getLong(cursor.getColumnIndexOrThrow("bytes_so_far")))
	var total := int(cursor.getLong(cursor.getColumnIndexOrThrow("total_size")))
	var reason := int(cursor.getInt(cursor.getColumnIndexOrThrow("reason")))
	cursor.close()
	if state == 16:
		_clear_download()
		_show("Falha no download (Android: %d). Tente novamente." % reason, true)
	elif state == 8:
		bar.value = 100
		if not installer_opened and not permission_opened and get_window().has_focus():
			_open_installer()
	else:
		bar.value = clampf(float(received) * 100.0 / float(total), 0.0, 99.0) if total > 0 else 0.0
		var size_text := "%.1f MB" % (float(received) / 1048576.0)
		if total > 0:
			size_text += " de %.1f MB" % (float(total) / 1048576.0)
		_show("Baixando v%s: %d%% (%s)" % [target, int(bar.value), size_text])

func _open_installer() -> void:
	var Intent = bridge.wrap("android.content.Intent")
	var Uri = bridge.wrap("android.net.Uri")
	var Version = bridge.wrap("android.os.Build$VERSION")
	var pm = activity.getPackageManager()
	if int(Version.SDK_INT) >= 26 and not pm.canRequestPackageInstalls():
		permission_opened = true
		_show("Autorize o LolPRO-ON a instalar apps e volte ao jogo. Depois toque em Instalar.", true)
		action.text = "Instalar"
		var settings = Intent.Intent()
		if settings == null or bridge.get_exception() != null:
			permission_opened = false
			_show_java_error("Não foi possível abrir a autorização")
			return
		settings.setAction("android.settings.MANAGE_UNKNOWN_APP_SOURCES")
		settings.setData(Uri.parse("package:" + str(activity.getPackageName())))
		activity.startActivity(settings)
		if bridge.get_exception() != null:
			permission_opened = false
			_show_java_error("Não foi possível abrir a autorização")
		return
	var apk_uri = manager.getUriForDownloadedFile(download_id)
	if apk_uri == null:
		_show("APK não disponível para instalação.", true)
		installer_opened = true
		return
	var intent = Intent.Intent()
	if intent == null or bridge.get_exception() != null:
		_show_java_error("Não foi possível preparar o instalador")
		return
	intent.setAction("android.intent.action.VIEW")
	intent.setDataAndType(apk_uri, MIME)
	intent.addFlags(1)
	installer_opened = true
	_show("APK baixado. Confirme a instalação no Android.", true)
	action.text = "Instalar novamente"
	activity.startActivity(intent)
	if bridge.get_exception() != null:
		_show_java_error("Não foi possível abrir o instalador")

func _show_java_error(message: String) -> void:
	var error = bridge.get_exception()
	if error != null:
		var detail := str(error.toString())
		push_warning("AndroidUpdater: "+message+" | "+detail)
		_show(message+". "+detail.left(180), true)
	else:
		push_warning("AndroidUpdater: "+message)
		_show(message+". Tente novamente.", true)

func _retry() -> void:
	if download_id >= 0:
		installer_opened = false
		permission_opened = false
		_poll()
	else:
		check(true)

func _clear_download() -> void:
	if manager != null and download_id >= 0:
		manager.remove(PackedInt64Array([download_id]))
	download_id = -1
	installer_opened = false
	permission_opened = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STATE))
