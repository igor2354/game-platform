extends CanvasLayer

var stage
var timer: Timer
var hint: Label
var attacker: Node3D
var incoming_damage := 0.0
var last_dash := -100.0
var finisher_target: Node3D
var finisher_timer: Timer
const FINISHER_SECONDS := .34

func _ready() -> void:
	stage = get_parent()
	layer = 32
	hint = Label.new()
	hint.text = "[ Q ] Последний шанс · уклониться"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint.position.y = 125
	hint.hide()
	add_child(hint)
	timer = Timer.new()
	timer.one_shot = true
	timer.ignore_time_scale = true
	timer.timeout.connect(_resolve.bind(false))
	add_child(timer)
	finisher_timer = Timer.new()
	finisher_timer.one_shot = true
	finisher_timer.ignore_time_scale = true
	finisher_timer.timeout.connect(_finish_strike)
	add_child(finisher_timer)

func dash_started() -> void:
	last_dash = Time.get_ticks_msec()/1000.0

func resolve_strike(enemy: Node3D,damage: float) -> void:
	if Time.get_ticks_msec()/1000.0-last_dash<=.22:
		last_dash = -100
		stage.bullet_time.request("last_dodge","Рывок в момент удара")
		return
	if damage>=stage.player.health and not is_instance_valid(attacker) and stage.bullet_time.request("qte","Последний шанс"):
		attacker = enemy
		incoming_damage = damage
		timer.start(stage.bullet_time.active_left)
		hint.show()
	else: stage.player.take_damage(damage)

var grabbing := false

func grab(enemy) -> bool:
	if is_instance_valid(attacker) or not enemy.has_node("BlastRecovery"): return false
	if not stage.bullet_time.request("qte","Захват при обыске",true): return false
	attacker = enemy
	grabbing = true
	enemy.get_node("BlastRecovery").left = 0
	enemy.knockdown_left = 0
	enemy.facing = 1 if stage.player.position.x>=enemy.position.x else -1
	incoming_damage = enemy.tuning.attack_damage
	hint.text = "[ %s ] Вырваться из захвата"%preload("res://scripts/ui/control_bindings.gd").caption("core_evade")
	hint.show()
	timer.start(stage.bullet_time.active_left)
	return true

func _input(event:InputEvent) -> void:
	if not grabbing or stage.paused or not event.is_pressed() or event.is_echo(): return
	if not (event is InputEventKey or event is InputEventMouseButton): return
	get_viewport().set_input_as_handled()
	_resolve(event.is_action_pressed("core_evade"))

func _process(_dt:float) -> void:
	if not grabbing: return
	timer.paused = stage.paused
	if not is_instance_valid(attacker) or attacker.health<=0 or stage.player.health<=0: clear()

func _resolve(evaded: bool) -> void:
	var enemy := attacker
	clear()
	if not is_instance_valid(enemy) or enemy.health<=0 or stage.player.health<=0: return
	if evaded:
		enemy.apply_dash_stun()
		stage.weapon_camera_impulse(Vector3.RIGHT*stage.player.facing,3,1.2)
	else: stage.player.take_damage(incoming_damage)

func clear() -> void:
	if grabbing:
		grabbing = false
		timer.paused = false
		stage.pack.finish_action()
		hint.text = "[ Q ] Последний шанс · уклониться"
		if stage.bullet_time.active_kind=="qte": stage.bullet_time.cancel()
	attacker = null
	timer.stop()
	hint.hide()

func reset() -> void:
	clear()
	finisher_target = null
	finisher_timer.stop()

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or stage.paused or stage.campaign_controls_locked() or stage.developer.developer_mode.enabled or stage.game_hud.editing: return
	if event.is_action_pressed("core_evade") and is_instance_valid(attacker):
		get_viewport().set_input_as_handled()
		_resolve(true)
	elif event.is_action_pressed("core_finisher") and _finisher():
		get_viewport().set_input_as_handled()

func _finisher() -> bool:
	var player = stage.player
	if finishing() or player.health<=0 or player.get_up_left>0 or player.model.death_ragdoll.active or player.parkour.active or player.climbing or not player.is_on_floor() or player.grenades.busy() or is_instance_valid(stage.props_3d.grabbed): return false
	var nearest: Node3D
	var reach := 1.05
	for enemy in stage.combat.enemies:
		if enemy.health<=0 or enemy.invulnerable or (enemy.stun_left<=0 and enemy.knockdown_left<=0): continue
		var distance: float = enemy.global_position.distance_to(player.global_position)
		if distance<reach and enemy.within_melee(signf(player.position.x-enemy.position.x)):
			nearest = enemy
			reach = distance
	if not is_instance_valid(nearest): return false
	finisher_target = nearest
	finisher_timer.start(FINISHER_SECONDS)
	nearest.stun_left = maxf(nearest.stun_left,FINISHER_SECONDS+.07)
	player.facing = 1.0 if nearest.position.x>=player.position.x else -1.0
	stage.combat.gun.cancel_reload()
	stage.bullet_time.request("finisher","Добивание оглушённого противника")
	return true

func finishing() -> bool:
	return is_instance_valid(finisher_target) and not finisher_timer.is_stopped()

func finisher_phase() -> float:
	return clampf(1.0-finisher_timer.time_left/FINISHER_SECONDS,0,1)

func _finish_strike() -> void:
	var enemy := finisher_target
	finisher_target = null
	var player = stage.player
	if not is_instance_valid(enemy) or enemy.health<=0 or player.health<=0 or player.model.death_ragdoll.active or not player.is_on_floor(): return
	var direction: Vector3 = (enemy.global_position-player.global_position).normalized()
	if enemy.global_position.distance_to(player.global_position)>1.15 or not enemy.within_melee(-direction.x): return
	enemy.take_projectile_hit(enemy.health*3,enemy.global_position+Vector3.UP*.6,direction)
	stage.bullet_time.trigger_local_hitstop()
