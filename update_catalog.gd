extends RefCounted
# The GitHub Release endpoint is a secondary source if raw manifest is stale.
const RELEASE_API := "https://api.github.com/repos/lolprogif/LolPRO-ON/releases/latest"

static func uncached(url: String) -> String:
	return url + ("&" if "?" in url else "?") + "t=" + str(int(Time.get_unix_time_from_system()*1000.0))

static func compare_versions(a: String, b: String) -> int:
	var aa := a.trim_prefix("v").split(".")
	var bb := b.trim_prefix("v").split(".")
	for i in range(maxi(aa.size(),bb.size())):
		var x := int(aa[i]) if i<aa.size() else 0
		var z := int(bb[i]) if i<bb.size() else 0
		if x!=z: return 1 if x>z else -1
	return 0

static func release_manifest(data: Dictionary) -> Dictionary:
	if bool(data.get("draft",false)) or bool(data.get("prerelease",false)): return {}
	var version := str(data.get("tag_name","")).trim_prefix("v")
	if version.is_empty(): return {}
	var manifest := {"version":version,"status":"published"}
	for asset in data.get("assets",[]):
		if not asset is Dictionary: continue
		var name := str(asset.get("name",""))
		var url := str(asset.get("browser_download_url",""))
		if not url.begins_with("https://github.com/lolprogif/LolPRO-ON/releases/download/"): continue
		if name=="LolPRO-ON-Windows.zip": manifest["windows_url"]=url
		elif name=="LolPRO-ON.apk": manifest["android_url"]=url
	return manifest

static func valid_manifest(data: Variant) -> bool:
	return data is Dictionary and str(data.get("status",""))=="published" and not str(data.get("version","")).is_empty()
