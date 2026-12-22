extends Node3D

const PROP := preload("res://scripts/core/world_prop_3d.gd")
const THREATS := {"E01":[0],"E02":[0,2.5],"E03":[0,2.8],"E04":[0],"E05":[0,5.0],"E06":[0,1.8],"E07":[0,2.5],"E08":[0],"E09":[0],"E10":[0,2.75],"E11":[0,2.3]}
const DEFENSE_RANGE := 35.0
const WAVE_SIDES := [[-1,-1,-1],[1,1,1,1],[-1,1,-1,1]]
const TASKS := ["Найдите конвой · наблюдение с башни по желанию","Найдите STG-44 или идите к конвою","Найдите рацию у заднего борта машины связи","Удерживайте позицию у конвоя","Заберите исправную деталь из машины конвоя","Почините двигатель","Положите рацию в грузовик","Садитесь в грузовик","Эвакуация завершена"]
const Loot = preload("res://scripts/campaign/field_loot_3d.gd")
var loot: Loot
var signal_voice := AudioStreamPlayer3D.new()

var stage
var progress := 0
var observed_at := 0.0
var interaction_left := 0.0
var active_id := ""
var wave := 0
var defense_active := false
var outside_defense := false
var wave_delay := 0.0
var wave_queue: Array = []
var wave_enemies: Array[Node3D] = []
var holders := {}
var threats := {}
var collected := {}
var medkits: int:
	get: return stage.pack.medicine.size()
	set(value):
		stage.pack.medicine.resize(maxi(0,value))
		for i in value:
			if stage.pack.medicine[i]==null: stage.pack.medicine[i] = 1
var heal_shortcut := ""
var binocular := ColorRect.new()
var status: Label
var hint: Label
var district: Label
var section := -1
var barrier: Node3D
var evacuation: PanelContainer
var departing := false
var radio: MeshInstance3D

func _ready() -> void:
	stage = get_parent()
	loot = stage.body_loot
	preload("res://scripts/ui/control_bindings.gd").access(get_tree()).changed.connect(_refresh_heal_shortcut)
	_refresh_heal_shortcut()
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
	for key in threats: loot.bodies[key] = threats[key]
	for entry in [["scrap","M01",1.3],["watch","A03",-.9],["kit","M04",-1.1]]:
		var mark: Dictionary = stage.geometry.markers[entry[1]].duplicate()
		mark.id = entry[0]
		mark.kind = "goods"
		mark.label = loot.GOODS[mark.id][0]
		mark.position.x += entry[2]*stage.geometry.U
		stage.geometry.markers[mark.id] = mark
		_marker(mark)
	for pair in [["A02","m1911"],["A04","mp40"],["A07","svt"]]:
		if not holders.has(pair[0]): continue
		var point:Vector3 = holders[pair[0]].position
		stage.pack.archive({"id":pair[1],"mag":randi_range(0,stage.pack.defaults(pair[1]).magazine_capacity),"known":false,"condition":randf_range(24,78),"at":[point.x+.45,point.y,point.z]})
	stage.pack.previous_cell = -999999
	_add_interface()
	add_child(signal_voice)
	signal_voice.position = holders.O02.position+Vector3(2,.4,-.8)
	signal_voice.stream = loot.alarm()
	signal_voice.unit_size = 24
	signal_voice.max_distance = 85
	signal_voice.bus = stage.get_node("SofiaAudio").bus_name
	radio = MeshInstance3D.new()
	var radio_mesh := BoxMesh.new()
	radio_mesh.size = Vector3(.22,.13,.14)
	radio.mesh = radio_mesh
	var radio_material := StandardMaterial3D.new()
	radio_material.albedo_color = Color("514938")
	radio.material_override = radio_material
	stage.geometry.evacuation_truck.add_child(radio)
	radio.position = Vector3(7.0,1.36,-.17)
	radio.hide()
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
	var panel := PanelContainer.new()
	panel.name = "Objective"
	stage.game_hud.attach("objective","Задача",panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("101619d9")
	style.border_color = Color("cda35d")
	style.border_width_left = 3
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel",style)
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -387
	panel.offset_right = -24
	panel.offset_top = 92
	panel.offset_bottom = 92
	var lines := VBoxContainer.new()
	panel.add_child(lines)
	district = Label.new()
	district.add_theme_color_override("font_color",Color("edc688"))
	status = Label.new()
	status.custom_minimum_size.x = 340
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint = Label.new()
	hint.custom_minimum_size.x = 340
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color",Color("ffdf98"))
	for line in [district,status,hint]: lines.add_child(line)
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
	var kind: String = "weapon" if mark.id=="W01" else mark.kind
	var holder := Node3D.new()
	holder.position = stage.geometry.point(mark.position)
	add_child(holder)
	holders[mark.id] = holder
	loot.build(self,mark,kind,holder)
	if kind=="goods": return
	stage.geometry.map_landmarks.append({"id":mark.id,"position":mark.position,"label":mark.label,"category":kind})

func carries(id:String) -> bool:
	if stage.pack.absent.has(id): return false
	return collected.has("Q01") and progress<7 if id=="radio" else collected.has("Q02") and progress<6

var aid_wait := 1.0
var aid_id := 0
var had_ammo := false

func check_reserve(dt:float) -> void:
	if stage.paused or stage.player.health<=0 or not stage.combat.zombie_settings.ammo_rescue: return
	aid_wait -= dt
	if aid_wait>0: return
	aid_wait = .6
	var bag = stage.pack
	var owned := [bag.slot_id(1),bag.slot_id(2)]
	owned.append_array(bag.items.keys())
	var ids := []
	for key in owned:
		if not bag.gun_key(key): continue
		var id:String = bag.model(key)
		if bag.rounds(key,"mag")>0 or bag.rounds(id,"reserve")>0:
			had_ammo = true
			return
		ids.append(id)
	for box in bag.sealed:
		if box.get_slice(":",1) in ids: return
	if ids.is_empty() or not had_ammo: return
	if aid_id>0 and not loot.searched.has("aid"+str(aid_id)): return
	var side:int = stage.player.facing
	var point:Vector3 = stage.combat.wave_entry(stage.player.position,side,36)
	if not point.is_finite(): return
	var enemy = _spawn({"facing":-side},0,point)
	enemy.health = 0
	enemy.refresh()
	aid_id += 1
	while loot.searched.has("aid"+str(aid_id)): aid_id += 1
	var key := "aid"+str(aid_id)
	loot.bodies[key] = enemy
	for id in ["m1911","mp40","stg44","svt"]:
		if id in ids:
			loot.pockets[key] = "ammo:"+id+":loose"
			break
	had_ammo = false

func _physics_process(_dt: float) -> void:
	check_reserve(_dt)
	if not has_meta("grounded"):
		for holder in holders.values(): loot.ground(holder)
		set_meta("grounded",true)

func _signal() -> void:
	signal_voice.play()
	for enemy in stage.combat.enemies:
		if is_instance_valid(enemy): enemy.hear(signal_voice.global_position,4.0)

func _spawn(mark: Dictionary,offset: float,entry := Vector3.INF) -> Node3D:
	var enemy := preload("res://scripts/core/zombie_3d.gd").new()
	enemy.tuning = stage.combat.zombie_settings
	enemy.target = stage.player
	enemy.position = entry if entry.is_finite() else stage.geometry.point(mark.position)+Vector3(offset,0,0)
	var h:float = (enemy.position.x*stage.geometry.U-stage.geometry.ORIGIN.x)/stage.geometry.H
	if entry.is_finite() or (h>=38 and h<100) or (h>=160 and h<200) or (h>=289 and h<309): enemy.zone = "army"
	elif (h>=132 and h<160) or (h>=200 and h<289): enemy.zone = "rural"
	enemy.facing = mark.facing
	stage.combat.add_child(enemy)
	enemy.label.visible = stage.camera_settings.hud_telemetry_enabled
	stage.combat.enemies.append(enemy)
	return enemy

func _eligible(mark: Dictionary) -> bool:
	if collected.has(mark.id): return false
	match mark.id:
		"O01","W01","Q01","Q02": return progress<8
		"O02": return progress<8
		"O03": return progress<8 and not (progress==7 and (defense_active or not collected.has("O02"))) and (carries("part") if progress<6 else carries("radio") or progress==7)
	return mark.kind in ["loot","med","goods"]

func _nearest() -> String:
	var best := ""
	var distance := 2.15
	var player: CharacterBody3D = stage.player
	for id in holders:
		var mark: Dictionary = stage.geometry.markers[id]
		if not _eligible(mark) or (id=="Q01" and not collected.has("O02")): continue
		var offset: Vector3 = holders[id].global_position-player.global_position
		var score := absf(offset.x)+absf(offset.y-.65)*.6
		if (id=="W01" or mark.kind in ["med","goods","loot"]) and id not in ["Q01","Q02"] and (absf(offset.x)>1.05 or score>=1.6): continue
		if absf(offset.x)>1.5 or absf(offset.y-.65)>2.0 or score>=distance: continue
		best = id
		distance = score
	return best if best!="" else loot.nearby(player)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not _can_act(): return
	if event.is_action_pressed("core_interact"):
		var id := _nearest()
		if id=="": return
		get_viewport().set_input_as_handled()
		if id in surroundings(): stage.pack.search(id)
		else: _activate(id)
	elif event.is_action_pressed("core_heal") and medkits>0 and stage.player.health<stage.player.maximum_health():
		stage.pack.begin_action("heal")
		get_viewport().set_input_as_handled()

func surroundings() -> Array:
	var result := []
	for id in holders:
		var mark: Dictionary = stage.geometry.markers[id]
		if id in ["Q01","Q02"]: continue
		if id!="W01" and mark.kind not in ["loot","med","goods"]: continue
		var offset: Vector3 = holders[id].global_position-stage.player.global_position
		if _eligible(mark) and absf(offset.x)<=1.05 and absf(offset.y-.65)<=2 and absf(offset.x)+absf(offset.y-.65)*.6<1.6:
			result.append(id)
	var body: String = loot.nearby(stage.player)
	if body!="": result.append(body)
	return result

func take_loot(id: String) -> bool:
	if not id in surroundings(): return false
	if id=="W01": return stage.pack.take_weapon(id,true)
	_activate(id)
	return loot.searched.has(id.trim_prefix("body:")) if id.begins_with("body:") else collected.has(id)

func _can_act() -> bool:
	return stage.player.field_action=="" and not stage.paused and not stage.developer.developer_mode.enabled and not stage.game_hud.editing and stage.player.health>0 and not stage.player.model.death_ragdoll.active and interaction_left<=0 and observed_at<=0

func _activate(id: String) -> void:
	if id.begins_with("body:"):
		loot.search(id.trim_prefix("body:"))
		return
	if id=="Q01" and not collected.has("O02"): id = "O02"
	if not _eligible(stage.geometry.markers[id]): return
	var gun = stage.combat.gun
	match id:
		"O01":
			observed_at = 2.6
			binocular.show()
			stage.bullet_time.request("cinematic","Наблюдение с башни")
			return
		"W01":
			take_loot(id)
			return
		"O02":
			collected[id] = true
			collected["Q01"] = true
			_signal()
			defense_active = true
			progress = maxi(progress,3)
			wave_delay = 5.0
		"Q01","Q02":
			collected[id] = true
			if collected.has("Q02"): progress = maxi(progress,5)
		"O03":
			if progress==7:
				_depart()
				return
			active_id = id
			interaction_left = 2.5 if progress==5 else 1.5
		_:
			if loot.GOODS.has(id):
				if not loot.grant(id): return
			elif stage.geometry.markers[id].kind=="med": stage.pack.medicine.append(stage.pack.med_grade(id))
			else:
				var ammo:Dictionary = stage.pack.ammo_find(id)
				if ammo.sealed:
					if not stage.pack.keep_box(ammo.id,int(ammo.rounds)): return
				else:
					if stage.pack.room(ammo.id)<ammo.rounds: return
					stage.pack.add_rounds(ammo.id,int(ammo.rounds))
			collected[id] = true
	_refresh()
	if id=="O02" or (id in ["Q01","Q02"] and not defense_active): stage.save_checkpoint(TASKS[progress])

func _process(dt: float) -> void:
	signal_voice.stream_paused = stage.paused
	if stage.paused or stage.player.health<=0: return
	loot.left -= dt
	var g = stage.geometry
	var h: float = (stage.player.position.x*g.U-g.ORIGIN.x)/g.H
	var index := 0
	while index+1<g.PLAN.SECTIONS.size() and h>=g.PLAN.SECTIONS[index+1][0]:
		index += 1
	if section!=index:
		section = index
		var number := "01.%d"%(section+1) if section<3 else "%02d"%(section-1)
		district.text = "%s   /   %s"%[number,g.PLAN.SECTIONS[section][1].to_upper()]
		_refresh()
	if observed_at>0:
		observed_at -= dt/maxf(.02,Engine.time_scale)
		var convoy: Vector3 = stage.geometry.point(stage.geometry.world_point("05A",Vector2(18,-1.5)))
		stage.camera.global_position = convoy+Vector3(0,4.0,12.0)
		stage.camera.look_at(convoy)
		stage.camera.size = 20.0
		if observed_at<=0:
			binocular.hide()
			stage.bullet_time.cancel()
			collected["O01"] = true
			progress = maxi(progress,1)
			_refresh()
			if not defense_active: stage.save_checkpoint("Конвой опознан")
	if active_id!="":
		if _nearest()!=active_id:
			active_id = ""
			interaction_left = 0
			radio.hide()
		else:
			interaction_left -= dt
			if progress==6:
				radio.show()
				var truck: Node3D = stage.geometry.evacuation_truck
				var hand: Vector3 = stage.player.global_position+Vector3(.26,1.08,.05)
				radio.global_position = hand.lerp(truck.to_global(Vector3(7.0,1.36,-.17)),smoothstep(0,1,1.0-interaction_left/1.5))
			if interaction_left<=0:
				active_id = ""
				progress += 1
				_refresh()
				if not defense_active: stage.save_checkpoint(TASKS[progress])
	if defense_active: _update_waves(dt)
	hint.text = ""
	if active_id!="": hint.text = "%s · %.1f с" % [_action_label(active_id),interaction_left]
	if not stage.pack.absent.is_empty(): status.text = "Заберите оставленное снаряжение · "+("рация" if stage.pack.absent.has("radio") else "деталь")
	if loot.left>0: hint.text = loot.notice+"\n"+hint.text
	hint.visible = not hint.text.is_empty()

func _action_label(id: String) -> String:
	if id.begins_with("body:"): return "Обыскать тело"
	if id=="W01" or (id not in ["Q01","Q02"] and stage.geometry.markers[id].kind in ["loot","med","goods"]): return "Обыскать местность"
	if id=="O02": return "Взять рацию у машины связи"
	if id=="O03": return ["Починить двигатель","Положить рацию в грузовик","Сесть и уехать"][clampi(progress-5,0,2)]
	return stage.geometry.markers[id].label

func _update_waves(dt: float) -> void:
	var outside: bool = stage.player.global_position.distance_to(stage.geometry.point(stage.geometry.markers.O02.position))>DEFENSE_RANGE
	if outside!=outside_defense:
		outside_defense = outside
		_refresh()
	if outside: return
	wave_delay -= dt
	if wave_queue.is_empty() and wave_enemies.all(func(enemy): return not is_instance_valid(enemy) or enemy.health<=0):
		if wave_delay>0: return
		if wave>=WAVE_SIDES.size():
			defense_active = false
			progress = maxi(progress,4)
			_refresh()
			stage.save_checkpoint("Конвой защищён")
			return
		wave_queue = WAVE_SIDES[wave].duplicate()
		wave_enemies.clear()
		wave += 1
		_refresh()
	if wave_queue.is_empty() or wave_delay>0: return
	var side: int = wave_queue.front()
	var entry := Vector3.INF
	var mark: Dictionary
	for flank in [side,-side]:
		mark = stage.geometry.markers["A: вход волн" if flank<0 else "B: вход волн"]
		entry = stage.combat.wave_entry(stage.geometry.point(mark.position),flank,18.0 if flank<0 else 14.0)
		if entry.is_finite(): break
	if not entry.is_finite():
		wave_delay = .25
		return
	wave_queue.pop_front()
	var enemy := _spawn(mark,0.0,entry)
	enemy.assigned_goal = stage.geometry.point(stage.geometry.markers.O02.position)
	# The first advance stays active until the zombie can see or hear a player.
	# Covers at both flanks break line of sight even when the wave is on the move.
	loot.bodies["wave%d_%d"%[wave,wave_enemies.size()]] = enemy
	wave_enemies.append(enemy)
	wave_delay = 7.0 if wave_queue.is_empty() else 1.1

func _refresh() -> void:
	for id in holders: holders[id].visible = _eligible(stage.geometry.markers[id])
	holders["O03"].visible = progress<8
	status.text = TASKS[progress]
	if defense_active:
		status.text = "Сигнал машины привлёк заражённых!" if wave==0 else "%s · волна %d из 3"%[TASKS[3],wave]
		if outside_defense: status.text = "Вернитесь к конвою для продолжения обороны"
	elif section>6 and (not collected.has("Q01") or not collected.has("Q02")) and progress<7:
		status.text = "Вернитесь к конвою за " + ("деталью двигателя" if not collected.has("Q02") else "рацией")
	elif progress<5 and section==6:
		status.text = "Заберите деталь из правого грузовика"
		if not collected.has("Q01"): status.text += " и рацию у заднего борта"
	elif progress==5 and not collected.has("Q01"):
		status.text = "Рация у машины связи · ремонт уже доступен"
	elif progress==6 and not collected.has("Q01"): status.text = "Найдите рацию у машины связи конвоя"
	elif progress==5 and section<12: status.text = "Дойдите до машины за окопами и почините двигатель"
	elif progress<3 and section in [1,2]: status.text = "Пройдите траншеи · разрушьте преграду у бочки"
	elif progress<2 and section in [3,4,5]: status.text = "Найдите конвой за деревней · STG-44 у въезда"

func _show_evacuation() -> void:
	stage.player.hide()
	stage.combat.pivot.hide()
	stage.geometry.evacuation_truck.hide()
	evacuation.show()
	stage.combat.gun.cancel_reload()
	stage.bullet_time.cancel()
	stage.paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _depart() -> void:
	departing = true
	stage.paused = true
	stage.bullet_time.cancel()
	stage.combat.gun.cancel_reload()
	stage.combat.pivot.hide()
	stage.player.model.weapon_grips.clear()
	stage.player.model.weapon_pose.clear()
	stage.player.velocity = Vector3.ZERO
	hint.text = "Эвакуация"
	hint.show()
	var truck: Node3D = stage.geometry.evacuation_truck
	var cab := truck.to_global(Vector3(7.1,1.35,-.20))
	var entry := Vector3(cab.x-.65,truck.global_position.y+.025,0)
	var tween := create_tween()
	var start: Vector3 = stage.player.global_position
	tween.tween_method(_walk_to_cab.bind(start,entry),0.0,1.0,.80).set_trans(Tween.TRANS_SINE)
	tween.tween_method(_board.bind(entry,cab),0.0,1.0,.65).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(stage.player.hide)
	var map_end: float = stage.geometry.bounds.end.x/stage.geometry.U
	var camera_end: float = truck.position.x+stage.camera.size*get_viewport().get_visible_rect().size.aspect()+18.0
	tween.tween_property(truck,"position:x",maxf(map_end,camera_end)+6.0,2.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	departing = false
	defense_active = false
	progress = 8
	_refresh()
	stage.save_checkpoint(TASKS[progress])
	_show_evacuation()

func _board(phase: float, entry: Vector3, cab: Vector3) -> void:
	stage.player.global_position = entry.lerp(cab,phase)
	stage.player.model.animate("crouch",phase,1.0,1.0/60.0)

func _walk_to_cab(phase: float,start: Vector3,entry: Vector3) -> void:
	stage.player.global_position = start.lerp(entry,phase)
	stage.player.model.animate("walk",phase*2.5,signf(entry.x-start.x),1.0/60.0)

func blocks_controls() -> bool:
	return stage.player.field_action!="" or observed_at>0 or departing or evacuation.visible

func inventory_hud() -> String:
	var goods := PackedStringArray(["Аптечки %d · %s" % [medkits,heal_shortcut]])
	if carries("radio") or progress>=7: goods.append("рация в кабине" if progress>=7 else "рация")
	if carries("part"): goods.append("деталь")
	return " · ".join(goods)

func _refresh_heal_shortcut() -> void:
	heal_shortcut = preload("res://scripts/ui/control_bindings.gd").caption("core_heal")

func snapshot() -> Dictionary:
	var dead := []
	for id in threats:
		if not is_instance_valid(threats[id]) or threats[id].health<=0: dead.append(id)
	return {"pockets":loot.pockets.duplicate(),"inventory":loot.inventory.duplicate(),"searched":loot.searched.duplicate(),"progress":progress,"defense_active":defense_active,"medkits":medkits,"collected":collected.keys(),"dead":dead,"training_barrier":is_instance_valid(barrier) and not barrier.is_queued_for_deletion()}

func can_save() -> bool:
	return not defense_active and observed_at<=0 and active_id=="" and stage.player.is_on_floor() and not stage.player.model.death_ragdoll.active

func restore(state: Dictionary) -> void:
	loot.pockets = state.get("pockets",{}).duplicate()
	if state.get("inventory") is Dictionary and loot.inventory.is_empty() and stage.pack.gear=="": stage.pack.restore({"items":state.inventory})
	if state.get("searched") is Dictionary: loot.searched = state.searched.duplicate()
	progress = clampi(int(state.progress),0,8) if state.get("progress") is float else 0
	medkits = clampi(int(state.get("medkits",0)),0,1000)
	for id in state.get("collected",[]) if state.get("collected") is Array else []:
		if holders.has(id): collected[id] = true
	if not state.has("defense_active"):
		if progress>=1: collected["O01"] = true
		if progress>=2: collected["W01"] = true
		if progress>=3: collected["O02"] = true
	defense_active = state.get("defense_active",progress==3)==true
	for id in state.get("dead",[]) if state.get("dead") is Array else []:
		if not threats.has(id): continue
		stage.combat.enemies.erase(threats[id])
		threats[id].queue_free()
		threats.erase(id)
	if state.get("training_barrier",true)==false and is_instance_valid(barrier): barrier.queue_free()
	if defense_active: _signal()
	wave_delay = 4.0 if defense_active else 0.0
	_refresh()
	if progress>=7: radio.show()
	if progress==8: _show_evacuation()
