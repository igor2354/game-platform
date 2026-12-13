extends Node3D

const PROP := preload("res://scripts/core/world_prop_3d.gd")
const THREATS := {"E01":[0],"E02":[0,2.5],"E03":[0,2.8],"E04":[0],"E05":[0,5.0],"E06":[0,1.8],"E07":[0,2.5],"E08":[0],"E09":[0],"E10":[0,2.75],"E11":[0,2.3]}
const DEFENSE_RANGE := 35.0
const WAVE_SIDES := [[-1,-1,-1],[1,1,1,1],[-1,1,-1,1]]
const TASKS := ["Найдите конвой · наблюдение с башни по желанию","Найдите STG-44 или идите к конвою","Подготовьтесь к обороне и запустите её у конвоя","Удерживайте позицию у конвоя","Заберите рацию и исправную деталь из машины конвоя","Почините двигатель","Положите рацию в грузовик","Садитесь в грузовик","Эвакуация завершена"]
const PICKUP_COLORS := {"med":Color("82f8ae"),"loot":Color("84d7ff"),"weapon":Color("ffd47c"),"story":Color("ffacff")}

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
var medkits := 0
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
	_add_interface()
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
	panel.position = Vector2(24,132)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("101619d9")
	style.border_color = Color("cda35d")
	style.border_width_left = 3
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel",style)
	layer.add_child(panel)
	var lines := VBoxContainer.new()
	panel.add_child(lines)
	district = Label.new()
	district.add_theme_color_override("font_color",Color("edc688"))
	status = Label.new()
	hint = Label.new()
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
	var label: String = "Деталь двигателя" if mark.id=="Q02" else {"loot":"Патроны","med":"Аптечка","weapon":"STG-44"}.get(kind,mark.label)
	var holder := Node3D.new()
	holder.position = stage.geometry.point(mark.position)
	add_child(holder)
	var visual := Label3D.new()
	visual.text = label
	visual.font_size = 32
	visual.outline_size = 10
	visual.pixel_size = .009
	visual.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	visual.modulate = PICKUP_COLORS.get(kind,Color("f0cd90"))
	visual.position = Vector3(0,.36,.45)
	holder.add_child(visual)
	holders[mark.id] = holder
	if PICKUP_COLORS.has(kind):
		var origin := Vector3(0,.04,.45)
		var dimensions := {"med":Vector3(.30,.18,.19),"loot":Vector3(.25,.13,.16),"weapon":Vector3(.44,.085,.09),"story":Vector3(.23,.16,.15)}
		_pickup_part(holder,origin,dimensions[kind],visual.modulate.darkened(.35))
		match kind:
			"med":
				_pickup_part(holder,origin+Vector3(0,0,.10),Vector3(.12,.032,.02),Color.WHITE)
				_pickup_part(holder,origin+Vector3(0,0,.10),Vector3(.032,.12,.02),Color.WHITE)
			"loot":
				for x in [-.07,0.0,.07]:
					_pickup_part(holder,origin+Vector3(x,.065,0),Vector3(.036,.09,.05),visual.modulate)
			"weapon":
				_pickup_part(holder,origin+Vector3(.29,.015,0),Vector3(.25,.032,.05),visual.modulate)
				_pickup_part(holder,origin+Vector3(.03,-.071,0),Vector3(.055,.105,.05),visual.modulate)
			"story":
				var part := Vector3(-.08,.13,0) if mark.id=="Q01" else Vector3(.09,.045,.04)
				var size := Vector3(.025,.18,.027) if mark.id=="Q01" else Vector3(.12,.12,.145)
				_pickup_part(holder,origin+part,size,visual.modulate)
	stage.geometry.map_landmarks.append({"id":mark.id,"position":mark.position,"label":mark.label,"category":kind})

func _pickup_part(holder: Node3D,at: Vector3,size: Vector3,color: Color) -> void:
	var body := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	body.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	body.material_override = material
	body.position = at
	holder.add_child(body)

func _spawn(mark: Dictionary,offset: float) -> Node3D:
	var enemy := preload("res://scripts/core/zombie_3d.gd").new()
	enemy.tuning = stage.combat.zombie_settings
	enemy.target = stage.player
	enemy.position = stage.geometry.point(mark.position)+Vector3(offset,0,0)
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
		"O03": return progress<8 and (collected.has("Q02") if progress<6 else collected.has("Q01"))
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

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not _can_act(): return
	if event.is_action_pressed("core_interact"):
		var id := _nearest()
		if id=="": return
		get_viewport().set_input_as_handled()
		_activate(id)
	elif event.is_action_pressed("core_heal") and medkits>0 and stage.player.health<stage.player.maximum_health():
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
			collected[id] = true
			progress = maxi(progress,2)
		"O02":
			collected[id] = true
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
			if stage.geometry.markers[id].kind=="med": medkits += 1
			else: gun.reserve = mini(gun.reserve+gun.tuning.magazine_capacity*2,600)
			collected[id] = true
	_refresh()
	if id=="O02" or (id in ["W01","Q01","Q02"] and not defense_active): stage.save_checkpoint(TASKS[progress])

func _process(dt: float) -> void:
	if stage.paused or stage.player.health<=0: return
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
	var id := _nearest() if _can_act() else ""
	hint.text = "[ %s ]  "%preload("res://scripts/ui/control_bindings.gd").caption("core_interact")+_action_label(id) if id!="" else ""
	if active_id!="": hint.text = "%s · %.1f с" % [_action_label(active_id),interaction_left]
	hint.visible = not hint.text.is_empty()

func _action_label(id: String) -> String:
	if id=="O02": return "Начать оборону конвоя"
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
	holders["O03"].visible = progress<8
	status.text = TASKS[progress]
	if defense_active:
		status.text = "Займите позицию у конвоя" if wave==0 else "%s · волна %d из 3"%[TASKS[3],wave]
		if outside_defense: status.text = "Вернитесь к конвою для продолжения обороны"
	elif section>6 and (not collected.has("Q01") or not collected.has("Q02")) and progress<7:
		status.text = "Вернитесь к конвою за " + ("деталью двигателя" if not collected.has("Q02") else "рацией")
	elif progress<5 and section==6:
		status.text = "Заберите деталь из правого грузовика"
		if not collected.has("Q01"): status.text += " и рацию с левого"
	elif progress==5 and not collected.has("Q01"):
		status.text = "Рация на крыше левого грузовика · ремонт уже доступен"
	elif progress==6 and not collected.has("Q01"): status.text = "Найдите рацию на крыше левого грузовика конвоя"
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
	return observed_at>0 or departing or evacuation.visible

func inventory_hud() -> String:
	var goods := PackedStringArray(["Аптечки %d · %s" % [medkits,heal_shortcut]])
	if collected.has("Q01"): goods.append("рация в кабине" if progress>=7 else "рация")
	if collected.has("Q02") and progress<6: goods.append("деталь")
	return " · ".join(goods)

func _refresh_heal_shortcut() -> void:
	heal_shortcut = preload("res://scripts/ui/control_bindings.gd").caption("core_heal")

func snapshot() -> Dictionary:
	var dead := []
	for id in threats:
		if not is_instance_valid(threats[id]) or threats[id].health<=0: dead.append(id)
	return {"progress":progress,"defense_active":defense_active,"medkits":medkits,"collected":collected.keys(),"dead":dead,"training_barrier":is_instance_valid(barrier) and not barrier.is_queued_for_deletion()}

func can_save() -> bool:
	return not defense_active and observed_at<=0 and active_id=="" and stage.player.is_on_floor() and not stage.player.model.death_ragdoll.active

func restore(state: Dictionary) -> void:
	progress = clampi(int(state.progress),0,8) if state.get("progress") is float else 0
	medkits = clampi(int(state.medkits),0,4) if state.get("medkits") is float else 0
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
	wave_delay = 4.0 if defense_active else 0.0
	_refresh()
	if progress>=7: radio.show()
	if progress==8: _show_evacuation()
