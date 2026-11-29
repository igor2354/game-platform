extends Node3D

const PROP := preload("res://scripts/core/world_prop_3d.gd")
const THREATS := {"E01":[0],"E02":[0,2.5],"E03":[0,2.8],"E04":[0],"E05":[0,5.0],"E06":[0,1.8],"E07":[0,2.5]}
const WAVE_SIDES := [[-1,-1,-1],[1,1,1,1],[-1,1,-1,1]]
const TASKS := ["Поднимитесь на башню и опознайте конвой","Найдите STG-44 в деревне","Подготовьтесь к обороне и запустите её у конвоя","Удерживайте позицию у конвоя","Заберите рацию и деталь для грузовика","Почините грузовик","Передайте сигнал по рации","Садитесь в грузовик","Эвакуация завершена"]

var stage
var progress := 0
var observed_at := 0.0
var interaction_left := 0.0
var active_id := ""
var wave := 0
var wave_delay := 0.0
var wave_queue: Array = []
var wave_enemies: Array[Node3D] = []
var holders := {}
var threats := {}
var collected := {}
var medkits := 0
var binocular := ColorRect.new()
var status: Label
var hint: Label
var barrier: Node3D
var evacuation: PanelContainer

func _ready() -> void:
	stage = get_parent()
	stage.combat.configure_loadout("m1911")
	stage.combat.gun.reserve = 21
	stage.player.grenades.count = 0
	for mark in stage.geometry.markers.values():
		match mark.kind:
			"barrier":
				var rect: Rect2 = mark.rect
				barrier = stage.props_3d.spawn_prop(PROP.Kind.CRATE,stage.geometry.point(rect.get_center()),Vector3(rect.size.x,rect.size.y,2.0)/Vector3(stage.geometry.U,stage.geometry.U,1.0))
				barrier.freeze = true
				barrier.durability = 28.0
			"barrel":
				var barrel: RigidBody3D = stage.props_3d.spawn_prop(PROP.Kind.EXPLOSIVE,stage.geometry.point(mark.position)+Vector3.UP*.25,Vector3(.54,.54,.54))
				if mark.panel=="02": barrel.blast_radius_multiplier = 2.4
			"threat":
				if THREATS.has(mark.id):
					for i in THREATS[mark.id].size():
						var id: String = "%s_%d" % [mark.id,i]
						threats[id] = _spawn(mark,THREATS[mark.id][i])
			_: _marker(mark)
	_add_interface()
	_refresh()

func _add_interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	binocular.color = Color(.07,.12,.15,.36)
	binocular.mouse_filter = Control.MOUSE_FILTER_IGNORE
	binocular.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	binocular.hide()
	layer.add_child(binocular)
	status = Label.new()
	status.position = Vector2(24,309)
	layer.add_child(status)
	hint = Label.new()
	hint.position = Vector2(24,276)
	layer.add_child(hint)
	var ending_layer := CanvasLayer.new()
	ending_layer.layer = 75
	add_child(ending_layer)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ending_layer.add_child(center)
	evacuation = PanelContainer.new()
	evacuation.custom_minimum_size.x = 360
	center.add_child(evacuation)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",12)
	evacuation.add_child(content)
	var title := Label.new()
	title.text = "Эвакуация завершена"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",26)
	content.add_child(title)
	var close := Button.new()
	close.text = "В главное меню"
	close.custom_minimum_size.y = 40
	close.pressed.connect(stage._return_to_menu)
	content.add_child(close)
	evacuation.hide()

func _marker(mark: Dictionary) -> void:
	var visual := Label3D.new()
	visual.text = mark.label if mark.kind in ["story","interact"] else ("+" if mark.kind=="med" else "▪")
	visual.font_size = 32
	visual.pixel_size = .008
	visual.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	visual.modulate = Color("f0cd90") if mark.kind in ["story","interact"] else Color("aad5a1")
	visual.position = stage.geometry.point(mark.position)+Vector3.UP*.18
	add_child(visual)
	holders[mark.id] = visual
	if mark.kind in ["interact","story"]:
		stage.geometry.map_landmarks.append({"id":mark.id,"position":mark.position,"label":mark.label})

func _spawn(mark: Dictionary,offset: float) -> Node3D:
	var enemy := preload("res://scripts/core/zombie_3d.gd").new()
	enemy.tuning = stage.combat.zombie_settings
	enemy.target = stage.player
	enemy.position = stage.geometry.point(mark.position)+Vector3(offset,0,0)
	enemy.facing = mark.facing
	stage.combat.add_child(enemy)
	stage.combat.enemies.append(enemy)
	return enemy

func _eligible(mark: Dictionary) -> bool:
	if collected.has(mark.id): return false
	match mark.id:
		"O01": return progress==0
		"W01": return progress==1
		"O02": return progress==2
		"Q01","Q02": return progress==4
		"O03": return progress>=5 and progress<8
	return mark.kind in ["loot","med"]

func _nearest() -> String:
	var best := ""
	var distance := 2.15
	var player: CharacterBody3D = stage.player
	for id in holders:
		var mark: Dictionary = stage.geometry.markers[id]
		if not _eligible(mark): continue
		var offset: Vector3 = stage.geometry.point(mark.position)-player.global_position
		var score := absf(offset.x)+absf(offset.y-.65)*.6
		if absf(offset.x)>1.5 or absf(offset.y-.65)>2.0 or score>=distance: continue
		best = id
		distance = score
	return best

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not event is InputEventKey or not _can_act(): return
	if event.physical_keycode==KEY_E:
		var id := _nearest()
		if id=="": return
		get_viewport().set_input_as_handled()
		_activate(id)
	elif event.physical_keycode==KEY_K and medkits>0 and stage.player.health<stage.player.maximum_health():
		medkits -= 1
		stage.player.set_current_health(stage.player.health+35)
		_refresh()
		get_viewport().set_input_as_handled()

func _can_act() -> bool:
	return not stage.paused and not stage.developer.developer_mode.enabled and not stage.game_hud.editing and stage.player.health>0 and not stage.player.model.death_ragdoll.active and interaction_left<=0 and observed_at<=0

func _activate(id: String) -> void:
	var gun = stage.combat.gun
	match id:
		"O01":
			observed_at = 2.6
			binocular.show()
			stage.bullet_time.request("cinematic","Наблюдение с башни")
			return
		"W01":
			var pistol_state := {"mag":gun.magazine,"reserve":gun.reserve,"cooldown":gun.cooldown,"values":{}}
			stage.combat.configure_loadout("stg44")
			stage.combat.loadout.states["m1911"] = pistol_state
			gun.reserve = 60
			progress = 2
		"O02":
			progress = 3
			wave_delay = 5.0
		"Q01","Q02":
			collected[id] = true
			if collected.has("Q01") and collected.has("Q02"): progress = 5
		"O03":
			active_id = id
			interaction_left = 2.5 if progress==5 else 1.5
		_:
			if stage.geometry.markers[id].kind=="med": medkits += 1
			else: gun.reserve = mini(gun.reserve+gun.tuning.magazine_capacity*2,600)
			collected[id] = true
	_refresh()
	if id in ["W01","O02","Q01","Q02"]: stage.save_checkpoint(TASKS[progress])

func _process(dt: float) -> void:
	if stage.paused or stage.player.health<=0: return
	if observed_at>0:
		observed_at -= dt/maxf(.02,Engine.time_scale)
		var convoy: Vector3 = stage.geometry.point(stage.geometry.world_point("05A",Vector2(18,-1.5)))
		stage.camera.global_position = convoy+Vector3(0,4.0,12.0)
		stage.camera.look_at(convoy)
		stage.camera.size = 20.0
		if observed_at<=0:
			binocular.hide()
			stage.bullet_time.cancel()
			progress = 1
			_refresh()
			stage.save_checkpoint("Конвой опознан")
	if active_id!="":
		if _nearest()!=active_id:
			active_id = ""
			interaction_left = 0
		else:
			interaction_left -= dt
			if interaction_left<=0:
				active_id = ""
				progress += 1
				_refresh()
				stage.save_checkpoint(TASKS[progress])
				if progress==8: _show_evacuation()
	if progress==3: _update_waves(dt)
	var id := _nearest() if _can_act() else ""
	hint.text = "[ E ]  "+_action_label(id) if id!="" else ""
	if active_id!="": hint.text = "%s · %.1f с" % [_action_label(active_id),interaction_left]

func _action_label(id: String) -> String:
	if id=="O03": return ["Починить грузовик","Передать сигнал","Эвакуироваться"][clampi(progress-5,0,2)]
	return stage.geometry.markers[id].label

func _update_waves(dt: float) -> void:
	if stage.player.global_position.distance_to(stage.geometry.point(stage.geometry.markers.O02.position))>35.0: return
	wave_delay -= dt
	if wave_queue.is_empty() and wave_enemies.all(func(enemy): return not is_instance_valid(enemy) or enemy.health<=0):
		if wave_delay>0: return
		if wave>=WAVE_SIDES.size():
			progress = 4
			_refresh()
			stage.save_checkpoint("Конвой защищён")
			return
		wave_queue = WAVE_SIDES[wave].duplicate()
		wave_enemies.clear()
		wave += 1
		_refresh()
	if wave_queue.is_empty() or wave_delay>0: return
	var side: int = wave_queue.pop_front()
	var mark: Dictionary = stage.geometry.markers["A: вход волн" if side<0 else "B: вход волн"]
	var enemy := _spawn(mark,0.0)
	enemy.assigned_goal = stage.geometry.point(stage.geometry.markers.O02.position)
	# The first advance stays active until the zombie can see or hear a player.
	# Covers at both flanks break line of sight even when the wave is on the move.
	wave_enemies.append(enemy)
	wave_delay = 7.0 if wave_queue.is_empty() else 1.1

func _refresh() -> void:
	for id in holders: holders[id].visible = _eligible(stage.geometry.markers[id])
	status.text = TASKS[progress] if progress!=3 else "%s · волна %d из 3" % [TASKS[3],wave]

func _show_evacuation() -> void:
	evacuation.show()
	stage.combat.gun.cancel_reload()
	stage.bullet_time.cancel()
	stage.paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func blocks_controls() -> bool:
	return observed_at>0 or evacuation.visible

func inventory_hud() -> String:
	var goods := PackedStringArray(["Аптечки %d · K" % medkits])
	if collected.has("Q01"): goods.append("рация")
	if collected.has("Q02"): goods.append("деталь")
	return " · ".join(goods)

func snapshot() -> Dictionary:
	var dead := []
	for id in threats:
		if not is_instance_valid(threats[id]) or threats[id].health<=0: dead.append(id)
	return {"progress":progress,"medkits":medkits,"collected":collected.keys(),"dead":dead,"training_barrier":is_instance_valid(barrier) and not barrier.is_queued_for_deletion()}

func can_save() -> bool:
	return progress!=3 and observed_at<=0 and active_id=="" and stage.player.is_on_floor() and not stage.player.model.death_ragdoll.active

func restore(state: Dictionary) -> void:
	progress = clampi(int(state.progress),0,8) if state.get("progress") is float else 0
	medkits = clampi(int(state.medkits),0,4) if state.get("medkits") is float else 0
	for id in state.get("collected",[]) if state.get("collected") is Array else []:
		if holders.has(id): collected[id] = true
	for id in state.get("dead",[]) if state.get("dead") is Array else []:
		if not threats.has(id): continue
		stage.combat.enemies.erase(threats[id])
		threats[id].queue_free()
		threats.erase(id)
	if state.get("training_barrier",true)==false and is_instance_valid(barrier): barrier.queue_free()
	wave_delay = 4.0 if progress==3 else 0.0
	_refresh()
	if progress==8: _show_evacuation()
