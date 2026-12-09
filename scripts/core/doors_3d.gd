extends CanvasLayer

const FADE_SECONDS := .18

var stage
var entries: Array[Dictionary] = []
var hint: Label
var shade: ColorRect
var active := false

func _ready() -> void:
	stage = get_parent()
	layer = 72
	process_mode = Node.PROCESS_MODE_ALWAYS
	shade = ColorRect.new()
	shade.color = Color(0,0,0,0)
	shade.hide()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	hint = Label.new()
	hint.position = Vector2(24,258)
	hint.hide()
	add_child(hint)
	if not "map_id" in stage.geometry:
		add_pair(Vector2(-80,760),Vector2(-6320,760),"Возврат к центру","Левый сектор")
		add_pair(Vector2(400,760),Vector2(5720,760),"Возврат к центру","Правый сектор")

func add_pair(a: Vector2,b: Vector2,back_label: String,out_label: String) -> void:
	for endpoint in [[a,b,out_label],[b,a,back_label]]:
		var destination: Vector3 = stage.geometry.point(endpoint[1])+Vector3.UP*.015
		add_door(endpoint[0],endpoint[2],_place_player.bind(destination))

func add_door(at: Vector2,title: String,cross: Callable,locked_reason := Callable()) -> void:
	entries.append({"position":stage.geometry.point(at),"label":title,"cross":cross,"locked_reason":locked_reason})
	stage.geometry.map_landmarks.append({"id":"door_%d" % entries.size(),"label":title,"position":at,"category":"interact"})

func nearest() -> Dictionary:
	var player = stage.player
	if active or stage.paused or stage.campaign_controls_locked() or player.health<=0 or not player.is_on_floor() or player.climbing or player.parkour.active or player.dash_left>0 or player.slide_left>0 or player.grenades.busy(): return {}
	if player.get_up_left>0 or player.model.death_ragdoll.active or stage.bullet_time_actions.finishing() or is_instance_valid(stage.props_3d.grabbed) or stage.developer.developer_mode.enabled or stage.game_hud.editing: return {}
	var best: Dictionary = {}
	var distance := .95*.95
	for door in entries:
		var delta: Vector3 = player.global_position-door.position
		if absf(delta.y)>.38 or delta.length_squared()>=distance: continue
		distance = delta.length_squared()
		best = door
	return best

func _process(_delta: float) -> void:
	var door := nearest()
	hint.visible = not door.is_empty()
	if hint.visible:
		var reason := _reason(door)
		hint.text = "[ E ]  %s" % door.label if reason.is_empty() else "%s · %s" % [door.label,reason]

func _reason(door: Dictionary) -> String:
	return str(door.locked_reason.call()) if door.locked_reason.is_valid() else ""

func interact() -> bool:
	var door := nearest()
	if door.is_empty(): return false
	if not _reason(door).is_empty(): return true
	active = true
	hint.hide()
	shade.show()
	stage.paused = true
	stage.bullet_time.cancel()
	stage.developer.developer_prepare()
	get_tree().paused = true
	await _fade(1.0)
	door.cross.call()
	await _fade(0.0)
	shade.hide()
	stage.paused = false
	get_tree().paused = false
	active = false
	return true

func _fade(alpha: float) -> void:
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tween.tween_property(shade,"color:a",alpha,FADE_SECONDS).set_trans(Tween.TRANS_SINE)
	await tween.finished

func _place_player(destination: Vector3) -> void:
	stage.player.global_position = destination
	stage.player.velocity = Vector3.ZERO
	stage.camera_kick = Vector2.ZERO
	stage.camera_shake = 0.0
	stage.update_camera(1.0)
