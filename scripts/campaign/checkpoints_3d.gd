extends RefCounted

const SAVE_PATH := "user://ubershrike_campaign_3d.json"
const VERSION := 1
const MAPS := ["village","prologue","prologue_v2","hub","terra"]

static func read(path: String) -> Dictionary:
	for candidate in [path,path+".bak"]:
		var file := FileAccess.open(candidate,FileAccess.READ)
		if file == null or file.get_length()>262144: continue
		var data: Variant = JSON.parse_string(file.get_as_text())
		if data is Dictionary and data.get("version")==VERSION and data.get("map") in MAPS and data.get("state") is Dictionary:
			var feet: Variant = data.state.get("feet")
			if feet is Array and feet.size()==3 and feet.all(func(value): return (value is float or value is int) and is_finite(value)):
				return data
	return {}

static func write(path: String,map: String,state: Dictionary) -> Error:
	var temporary := path+".new"
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version":VERSION,"map":map,"state":state},"",true,true))
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK: return result
	var target := ProjectSettings.globalize_path(path)
	var previous := target+".bak"
	if FileAccess.file_exists(path):
		result = DirAccess.rename_absolute(target,previous)
		if result != OK: return result
	result = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),target)
	if result != OK and FileAccess.file_exists(previous): DirAccess.rename_absolute(previous,target)
	return result
