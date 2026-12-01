extends RefCounted
# Windows-only downloader. curl on Windows 10/11 can resume a partial file.
const PREFIX := "https://github.com/lolprogif/LolPRO-ON/releases/download/v"
var pid := -1
var path := ""
var expected := 0
var last_bytes := 0
var last_ms := 0
var rate := 0.0

static func choose(manifest: Dictionary, current: String, latest: String) -> Dictionary:
	var full := str(manifest.get("windows_url", ""))
	var valid_full := PREFIX + latest + "/LolPRO-ON-Windows.zip"
	if full != valid_full:
		return {}
	var base_path := OS.get_user_data_dir().path_join("LolPRO-ON-update-" + latest)
	var patch = manifest.get("windows_patch", {})
	var patch_path := base_path + "-patch.zip"
	if patch is Dictionary and str(patch.get("base", "")) == current and str(patch.get("url", "")) == PREFIX + latest + "/LolPRO-ON-Windows-patch.zip" and int(patch.get("size", 0)) > 0 and not FileAccess.file_exists(patch_path + ".rejected"):
		return {"url": str(patch.url), "path": patch_path, "size": int(patch.size), "patch": true}
	return {"url": full, "path": base_path + "-full.zip", "size": int(manifest.get("windows_size", 0)), "patch": false}

func size_on_disk() -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var size := f.get_length()
	f.close()
	return size

func start(url: String, target: String, total: int) -> bool:
	path = target
	expected = total
	rate = 0.0
	last_bytes = size_on_disk()
	last_ms = Time.get_ticks_msec()
	if expected > 0 and last_bytes > expected:
		DirAccess.remove_absolute(path)
		last_bytes = 0
	var curl := OS.get_environment("SystemRoot").path_join("System32/curl.exe")
	if not FileAccess.file_exists(curl):
		return false
	# A finished package can be reused; the installer checks the archive.
	if expected > 0 and last_bytes == expected:
		pid = 0
		return true
	pid = OS.create_process(curl, ["--fail", "--location", "--silent", "--show-error", "--connect-timeout", "30", "--speed-limit", "1024", "--speed-time", "90", "--continue-at", "-", "--output", path, url], false)
	return pid > 0

func poll() -> int:
	if pid < 0:
		return -1
	if pid > 0 and OS.is_process_running(pid):
		return -2
	var exit_code := 0 if pid == 0 else OS.get_process_exit_code(pid)
	pid = -1
	if exit_code != 0 or (expected > 0 and size_on_disk() != expected):
		return 1
	return 0

func stop() -> void:
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	pid = -1

func describe(received: int, total: int) -> String:
	var now := Time.get_ticks_msec()
	if now - last_ms >= 1000:
		var instant := maxf(0.0, float(received - last_bytes) * 1000.0 / float(now - last_ms))
		rate = instant if rate <= 0.0 else lerpf(rate, instant, 0.35)
		last_bytes = received
		last_ms = now
	var msg := "%.1f MB" % (float(received) / 1000000.0)
	if total > 0:
		msg += " / %.1f MB" % (float(total) / 1000000.0)
	if rate > 0.0:
		msg += " • %.1f MB/s" % (rate / 1000000.0)
		if total > received:
			var seconds := int(ceil(float(total - received) / rate))
			msg += " • %02d:%02d restantes" % [seconds / 60, seconds % 60]
	return msg
