extends SceneTree

const MEDIA := preload("res://tools/media_paths.gd")
const OUTPUT := "docs/core/props_completion_2026-11-28/visual_2026-11-29"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1280,720)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var polygon := preload("res://scenes/core/polygon_3d.tscn").instantiate()
	polygon.load_user_settings = false
	view.add_child(polygon)
	polygon.set_process(false)
	polygon.player.set_physics_process(false)
	polygon.combat.set_process(false)
	polygon.combat.set_physics_process(false)
	polygon.combat.gun.set_physics_process(false)
	for item in polygon.find_children("*","CanvasLayer",true,false): item.hide()
	for id in ["m1911","svt"]:
		polygon.combat.equip(id)
		polygon.combat.gun.tuning.sound_enabled = false
		polygon.combat.pivot.position = Vector3(4,1.4,0)
		polygon.combat.pivot.rotation = Vector3.ZERO
		polygon.camera.position = Vector3(4.48,1.7,4)
		polygon.camera.look_at(Vector3(4.25,1.35,0))
		polygon.camera.size = 1.15
		await save_frame(view,id+"_attached")
		polygon.combat.weapon_parts.set_offset(polygon.combat.pivot,Vector3(.02,-.22,0))
		await save_frame(view,id+"_separated")
	polygon.free()
	var village := preload("res://scenes/campaign/village_3d.tscn").instantiate()
	village.load_user_settings = false
	village.checkpoint_path = "user://visual_validation.json"
	village.request_checkpoint = true
	view.add_child(village)
	village.start_campaign("m1911")
	village.set_process(false)
	var tower: Rect2 = village.geometry.ladder_rects[0]
	var top: Vector3 = village.geometry.point(tower.position)
	village.player.position = top+Vector3.RIGHT*2.9+Vector3.UP*.015
	village.camera.position = top+Vector3(0,-5,24)
	village.camera.look_at(top+Vector3.DOWN*5)
	village.camera.size = 20
	await save_frame(view,"village_tower")
	quit()

func save_frame(view: SubViewport,name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path := MEDIA.path(OUTPUT.path_join(name+".png"))
	var result := view.get_texture().get_image().save_png(path)
	print(name," ",result," ",path)
