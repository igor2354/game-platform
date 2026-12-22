extends RefCounted

const FORMAT := "dead-platform-settings"
const VERSION := 1
const MAX_BYTES := 1024*1024
const SECTIONS := ["movement","shooting","camera","zombie","ragdoll"]

static func write_file(path: String,settings: Dictionary) -> Error:
	var data := {"format":FORMAT,"version":VERSION}
	for section in SECTIONS:
		# Older capture tools still provide the original four resources.
		data[section] = CoreRagdollSettings.new().as_dictionary() if section == "ragdoll" and not settings.has(section) else settings[section].as_dictionary()
	for section in settings:
		if section not in SECTIONS: data[section] = settings[section].as_dictionary()
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	# Keep binary-float settings exact across export/import (including scaled profiles).
	file.store_string(JSON.stringify(data,"\t",true,true)+"\n")
	file.flush()
	var result := file.get_error()
	file.close()
	return result

static func read_file(path: String,defaults: Dictionary) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null: return {"error":"Не удалось открыть файл (%d)." % FileAccess.get_open_error()}
	if file.get_length() > MAX_BYTES:
		file.close()
		return {"error":"Файл настроек слишком большой (максимум 1 МБ)."}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"error":"Ошибка JSON в строке %d: %s" % [json.get_error_line(),json.get_error_message()]}
	var data = json.data
	if not data is Dictionary or data.get("format") != FORMAT:
		return {"error":"Это не файл настроек «Мёртвого перрона»."}
	var version = data.get("version")
	if not (version is int or version is float) or version != VERSION:
		return {"error":"Версия файла не поддерживается (нужна версия %d)." % VERSION}
	var values := {}
	var adjusted := false
	# Validate every section before touching any active resource. Missing keys
	# use project defaults so older presets remain independent of current edits.
	for section in SECTIONS:
		# Version 1 files from older builds have no zombie section.
		var source = data.get(section,{}) if section in ["zombie","ragdoll"] else data.get(section)
		if not source is Dictionary:
			return {"error":"В файле отсутствует раздел %s." % section}
		if section in ["movement","camera"]:
			if section == "movement":
				var parkour_basis = source.get("parkour_basis_version",1)
				if parkour_basis != 1 and parkour_basis != 2:
					return {"error":"Неизвестная версия размерной базы паркура"}
			var basis = source.get("scale_basis_version",1)
			if basis != 1 and basis != 2: return {"error":"Неизвестная версия размерной базы: "+section}
			source = CoreMovementSettings.migrate_profile(source) if section=="movement" else CoreCameraSettings.migrate_profile(source)
		var candidate: Resource = defaults[section].duplicate()
		var merged: Dictionary = candidate.as_dictionary()
		for key in merged:
			if not source.has(key): continue
			var value = source[key]
			if key=="models" and section=="shooting":
				var error := _merge_profile(merged[key],value,"shooting.models")
				if not error.is_empty(): return {"error":error}
				continue
			if merged[key] is bool:
				if not value is bool: return {"error":"%s.%s: нужно true или false." % [section,key]}
			elif not (value is int or value is float) or not is_finite(float(value)):
				return {"error":"%s.%s: нужно конечное число." % [section,key]}
			elif key == "fire_mode" and value != 0 and value != 1:
				return {"error":"shooting.fire_mode: 0 — автоматический, 1 — одиночный."}
			merged[key] = value
		if section=="shooting" and not source.has("models"): merged.erase("models")
		if section=="shooting" and not source.has("wear_enabled"): merged.erase("wear_enabled")
		candidate.apply_values(merged)
		values[section] = candidate.as_dictionary()
		adjusted = adjusted or values[section] != merged
	for section in defaults:
		if section in SECTIONS: continue
		var extra := defaults[section].as_dictionary() as Dictionary
		var error := _merge_profile(extra,data.get(section,{}),section)
		if not error.is_empty(): return {"error":error}
		defaults[section].apply_values(extra)
		values[section] = defaults[section].as_dictionary()
		adjusted = adjusted or values[section] != extra
	return {"values":values,"adjusted":adjusted}

static func _merge_profile(defaults: Dictionary,source: Variant,path: String) -> String:
	if not source is Dictionary: return "%s: нужен раздел настроек." % path
	for key in defaults:
		if not source.has(key): continue
		var value: Variant = source[key]
		var fallback: Variant = defaults[key]
		var field := "%s.%s" % [path,key]
		if fallback is Dictionary:
			var error := _merge_profile(fallback,value,field)
			if not error.is_empty(): return error
		elif fallback is bool:
			if not value is bool: return "%s: нужно true или false." % field
			defaults[key] = value
		else:
			if not (value is int or value is float) or not is_finite(float(value)):
				return "%s: нужно конечное число." % field
			if fallback is int and (float(value) != floorf(value) or absf(value) > 2147483647):
				return "%s: нужно целое число." % field
			defaults[key] = int(value) if fallback is int else float(value)
	return ""
