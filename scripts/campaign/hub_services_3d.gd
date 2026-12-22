extends Node3D

const DATA := preload("res://scripts/campaign/hub_data.gd")
const GEOMETRY := preload("res://scripts/campaign/hub_geometry.gd")
const PROP := preload("res://scripts/core/world_prop_3d.gd")
const GATE := Vector2(44,0)

var stage
var menu: PanelContainer
var options: VBoxContainer
var report: Label
var buttons: Array[Button] = []
var unlocked := {"U1":false,"U2":false,"U3":false}
var job := 0
var upgraded_weapons: Array[String] = []
var prepared := false
var siege := 0
var wave_delay := 0.0
var enemies: Array[Node3D] = []
var barricades: Array[RigidBody3D] = []

func _ready() -> void:
	stage = get_parent()
	for room in stage.geometry.hub_rooms:
		var room_id: String = room.id
		stage.doors_3d.add_door(room.entry,room.label,stage.doors_3d._place_player.bind(stage.geometry.point(room.exit)+Vector3.UP*.015),_locked.bind(room_id,room.locked))
		stage.doors_3d.add_door(room.exit,"В коридор",stage.doors_3d._place_player.bind(stage.geometry.point(room.entry)+Vector3.UP*.015))
	for service in DATA.PLAN.services:
		var where := GEOMETRY.point(service[2],0)
		_npc(where,service[1],service[0])
	_npc(GEOMETRY.point(59,0),"Дежурный Хаба","jobs")
	_npc(GEOMETRY.point(54,4.4),"Лечащий врач","heal")
	_add_menu()

func _locked(id: String,authored_locked: bool) -> String:
	if id in unlocked and not unlocked[id]: return "Открывается по заданиям Хаба"
	if id not in unlocked and authored_locked and job<3: return "Доступ после обороны"
	return ""

func _npc(where: Vector2,title: String,service: String) -> void:
	var location: Vector3 = stage.geometry.point(where)
	var figure := MeshInstance3D.new()
	var outline := CapsuleMesh.new()
	outline.height = 1.68
	outline.radius = .26
	figure.mesh = outline
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("928a6c")
	figure.material_override = material
	figure.position = location+Vector3(0,.84,-.58)
	add_child(figure)
	var nameplate := Label3D.new()
	nameplate.text = title
	nameplate.position = location+Vector3(0,1.97,-.58)
	nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nameplate.pixel_size = .007
	add_child(nameplate)
	stage.doors_3d.add_door(where,title,_open.bind(service,title),func(): return "Идёт оборона Хаба" if siege>0 else "")

func _add_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 64
	add_child(layer)
	menu = PanelContainer.new()
	menu.position = Vector2(24,300)
	menu.custom_minimum_size.x = 350
	menu.hide()
	layer.add_child(menu)
	options = VBoxContainer.new()
	menu.add_child(options)
	report = Label.new()
	stage.game_hud.attach("objective","Хаб",report)
	report.position = Vector2(24,277)
	layer.add_child(report)

func _open(service: String,title: String) -> void:
	for child in options.get_children():
		options.remove_child(child)
		child.queue_free()
	buttons.clear()
	var header := Label.new()
	header.text = title
	options.add_child(header)
	match service:
		"P01","heal":
			_option("Лечение · 10 патронов",_heal)
		"P02":
			_option("Обменять гранату на два магазина",_barter_ammo)
			_option("Обменять 40 патронов на гранату",_barter_grenade)
		"P03":
			for id in ["stg44","mp40","svt"]: _option("Получить %s · 35 патронов" % id.to_upper(),_barter_weapon.bind(id))
		"P04": _option("Пристрелять оружие · 30 патронов",_upgrade)
		"jobs":
			match job:
				0: _option("Принять задание по подготовке Хаба",_accept)
				1: _option("Поставить заграждения и начать оборону",_prepare)
				2: _option("Начать оборону",_start_siege)
				_: _option("Получить припасы за оборону",_reward)
	_option("Выйти",_close)
	menu.show()
	buttons[0].grab_focus()

func _option(title: String,action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 36
	button.pressed.connect(action)
	options.add_child(button)
	buttons.append(button)

func _close() -> void:
	menu.hide()
	stage.developer.developer_prepare()

func _heal() -> void:
	if stage.player.health>=stage.player.maximum_health():
		report.text = "Здоровье полное"
	elif _spend(10):
		stage.player.set_current_health(stage.player.maximum_health())
		_changed("Лечение завершено")

func _barter_ammo() -> void:
	if stage.player.grenades.count<1:
		report.text = "Нужна граната"
		return
	var gun = stage.combat.gun
	if stage.pack.room(gun.weapon_id)<gun.tuning.magazine_capacity*2:
		report.text = "Освободите место для патронов"
		return
	stage.player.grenades.count-=1
	stage.pack.add_rounds(gun.weapon_id,gun.tuning.magazine_capacity*2)
	_changed("Патроны получены")

func _barter_grenade() -> void:
	if not _spend(40): return
	stage.player.grenades.count+=1
	_changed("Граната получена")

func _barter_weapon(id: String) -> void:
	var bag = stage.pack
	var old:String = bag.slot_id(1)
	if old!="" and bag.used()+bag.layout.span(old)>bag.capacity():
		report.text = "Освободите место для прежнего оружия"
		return
	if not _spend(35): return
	var key:String = bag.fresh(id)
	var roll := randf()
	var quality := 96.0 if roll<.025 else 79.0 if roll<.15 else 62.0
	var slots = stage.combat.loadout
	bag.change(id,"reserve",bag.rounds(id,"reserve"))
	slots.copies[key] = {"id":id,"condition":quality,"known":true,"mag":bag.defaults(id).magazine_capacity}
	bag.items[key] = 1
	bag.assign_weapon(key,"",1,false)
	_changed("Оружие получено")

func _upgrade() -> void:
	var id: String = stage.combat.gun.weapon_id
	if id in upgraded_weapons:
		report.text = "Оружие уже пристреляно"
		return
	if not _spend(30): return
	upgraded_weapons.append(id)
	stage.combat.gun.condition[id] = minf(100,stage.combat.gun.condition.get(id,48.0)+17.0)
	_apply_upgrade()
	_changed("Разброс уменьшен на 15%")

func _apply_upgrade() -> void:
	stage.combat.gun.campaign_accuracy = accuracy_for(stage.combat.gun.weapon_id)

func accuracy_for(id: String) -> float:
	return .85 if id in upgraded_weapons else 1.0

func _spend(amount: int) -> bool:
	if stage.combat.gun.reserve<amount:
		report.text = "Нужно %d патронов в запасе" % amount
		return false
	stage.combat.gun.reserve -= amount
	return true

func _accept() -> void:
	job = 1
	unlocked.U1 = true
	_changed("Задание принято · открыт резервный жилой блок U1")

func _prepare() -> void:
	job = 2
	prepared = true
	unlocked.U3 = true
	_build_barricades()
	_changed("Заграждения установлены · открыта столярная U3")
	_start_siege()

func _build_barricades() -> void:
	if not barricades.is_empty(): return
	for x in [39.5,47.5,50.2]:
		var crate: RigidBody3D = stage.props_3d.spawn_prop(PROP.Kind.CRATE,stage.geometry.point(GEOMETRY.point(x,-.35)),Vector3(.8,.7,1.1))
		barricades.append(crate)

func _start_siege() -> void:
	if siege>0: return
	siege = 1
	wave_delay = 4.0
	_close()
	report.text = "Оборона Хаба · первая группа приближается"

func _process(dt: float) -> void:
	if siege==0 or stage.paused or stage.player.health<=0: return
	wave_delay -= dt
	if wave_delay>0 or not enemies.all(func(e): return not is_instance_valid(e) or e.health<=0): return
	if siege==3:
		job = 3
		siege = 0
		unlocked.U2 = true
		_changed("Хаб защищён · дополнительная палата U2 открыта")
		return
	var side: float = -1 if siege==1 else 1
	var entries: Array[Vector3] = []
	for flank in [side,-side]:
		entries.clear()
		for i in siege+2:
			var origin: Vector3 = stage.geometry.point(GEOMETRY.point(GATE.x+flank*(15+i*2.1),0))
			if i>0: origin.x += flank*maxf(0,(entries.back().x-origin.x)*flank+1.2)
			var entry: Vector3 = stage.combat.wave_entry(origin,flank,18.0)
			if not entry.is_finite(): break
			entries.append(entry)
		if entries.size()==siege+2:
			side = flank
			break
	if entries.size()!=siege+2:
		wave_delay = .25
		return
	for entry in entries:
		var enemy := preload("res://scripts/core/zombie_3d.gd").new()
		enemy.tuning = stage.combat.zombie_settings
		enemy.target = stage.player
		enemy.position = entry
		enemy.facing = -side
		enemy.assigned_goal = stage.geometry.point(GEOMETRY.point(GATE.x,0))
		stage.combat.add_child(enemy)
		stage.combat.enemies.append(enemy)
		enemies.append(enemy)
	report.text = "Оборона Хаба · волна %d из 2" % siege
	siege += 1
	wave_delay = 7.0

func _unhandled_input(event: InputEvent) -> void:
	if menu.visible and event.is_action_pressed("core_pause"):
		get_viewport().set_input_as_handled()
		_close()

func _reward() -> void:
	if job==3:
		job = 4
		var weapon: String = stage.combat.gun.weapon_id
		var left: int = 60-stage.pack.add_rounds(weapon,60)
		if left>0: stage.pack.place_drop({"id":weapon,"rounds":left},stage.player.global_position+Vector3.UP*.15)
		stage.player.grenades.count+=2
		_changed("Награда получена")

func _changed(message: String) -> void:
	_close()
	report.text = message
	stage.save_checkpoint("Хаб")

func can_save() -> bool:
	return siege==0 and stage.player.is_on_floor() and not stage.player.model.death_ragdoll.active

func blocks_controls() -> bool:
	return menu.visible

func snapshot() -> Dictionary:
	return {"job": job,"prepared":prepared,"upgraded_weapons":upgraded_weapons}

func restore(state: Dictionary) -> void:
	job=clampi(int(state.job),0,4) if state.get("job") is float else 0
	prepared=state.get("prepared",false)==true
	upgraded_weapons.clear()
	var upgrades: Variant = state.get("upgraded_weapons",[])
	if upgrades is Array:
		for id in upgrades:
			if id in ["stg44","mp40","m1911","svt"] and id not in upgraded_weapons: upgraded_weapons.append(id)
	if state.get("upgraded",false)==true and upgraded_weapons.is_empty(): upgraded_weapons.append(stage.combat.gun.weapon_id)
	unlocked.U1=job>=1
	unlocked.U3=job>=2
	unlocked.U2=job>=3
	if prepared: _build_barricades()
	_apply_upgrade()
