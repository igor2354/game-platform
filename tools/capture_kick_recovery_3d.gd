extends SceneTree
const MEDIA = preload("res://tools/media_paths.gd")
var stage
var p
var z
func _initialize() -> void: run.call_deferred()
func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame
func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := MEDIA.path("docs/core/kick_defence_2026-12-12/"+label+".png")
	print("CAPTURE ",label," ",root.get_texture().get_image().save_png(path))
func run() -> void:
	stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings=false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	await frames(20)
	p=stage.player
	z=stage.combat.enemies[0]
	p.relocate(Vector3(-3,.015,0),false)
	p.invulnerable=true
	for enemy in stage.combat.enemies:
		if enemy!=z:
			enemy.hide()
			enemy.test_frozen=true
			enemy.position.x=300.0
	stage.combat.holstered=true
	z.reset()
	z.position=p.position+Vector3(1.45,0,0)
	z.target=p
	z.facing=-1.0
	z.contact_left=10
	z.seen_left=10
	z.last_known=p.position
	stage.set_process(false)
	for layer in stage.find_children("*","CanvasLayer",true,false): layer.hide()
	stage.camera.position=Vector3(-1.5,1.05,6)
	stage.camera.look_at(Vector3(-1.5,1.05,0))
	stage.camera.size=3.0
	stage.combat.cursor_screen=stage.camera.unproject_position(p.position+Vector3(4,1.3,0))
	p.shown_face=1.0
	p.facing=1.0
	p.tuning.kick_3d_knockdown_chance=1.0
	await frames(3)
	p.shown_face=1.0
	stage.props_3d.queue_kick()
	await frames(24)
	await shot("kick_contact")
	for i in 120:
		if z.get_up_left>0: break
		await frames(1)
	stage.camera.position.x=z.position.x
	await shot("getup_00")
	await frames(20)
	await shot("getup_20")
	await frames(20)
	await shot("getup_40")
	await frames(25)
	await shot("getup_65")
	await frames(12)
	await shot("getup_complete")
	stage.queue_free()
	await process_frame
	quit()
