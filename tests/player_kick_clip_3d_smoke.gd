extends SceneTree

const KICK := preload("res://scripts/core/player_kick_clip_3d.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	print(("PASS " if ok else "FAIL ")+detail)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func leg_lengths_match(model: Node3D) -> bool:
	for side in ["r_","l_"]:
		for pair in [["thigh","shin"],["shin","foot"]]:
			var a: String = side+pair[0]
			var b: String = side+pair[1]
			var rest: float = model.rig.get_bone_global_rest(model.indices[a]).origin.distance_to(model.rig.get_bone_global_rest(model.indices[b]).origin)
			var actual: float = model._joint(a).distance_to(model._joint(b))
			if absf(actual-rest)>.015: return false
	return true

func run() -> void:
	check(KICK.CLIP.get_meta("first_frame")==KICK.FIRST_FRAME and KICK.CLIP.get_meta("last_frame")==KICK.LAST_FRAME and KICK.CLIP.get_meta("fps")==KICK.FPS and KICK.CLIP.get_meta("contact_frame")==KICK.CONTACT_FRAME,"authored timing matches the exported clip")
	for path in ["res://scenes/core/polygon_3d.tscn","res://scenes/campaign/hub_3d.tscn","res://scenes/campaign/village_3d.tscn"]:
		var stage = load(path).instantiate()
		stage.load_user_settings = false
		stage.set_meta("ubertest_virtual_input",true)
		root.add_child(stage)
		await frames(24)
		var player = stage.player
		var props = stage.props_3d
		stage.combat.holstered = true
		await frames(25)
		var label: String = path.get_file()
		for direction in [1.0,-1.0]:
			player.shown_face = direction
			player.facing = direction
			var start_x: float = player.position.x
			props.queue_kick()
			await frames(6)
			check(leg_lengths_match(player.model),label+" entry maintains leg lengths")
			await frames(ceili(KICK.CONTACT_TIME*60.0)+3-6)
			check(player.visual_mode=="kick" and props.kick_facing==direction,label+" kick starts "+str(direction))
			var near: Vector3 = player.model.rig.to_global(player.model._joint("r_toes"))
			var far: Vector3 = player.model.rig.to_global(player.model._joint("l_toes"))
			check((near.x-far.x)*direction>.35 and near.y>far.y+.30,label+" authored boot motion "+str(direction))
			check(leg_lengths_match(player.model),label+" impact maintains leg lengths")
			check(player.model.kick_clip.slots.size()==61,label+" entire authored skeleton is bound")
			await frames(ceili((KICK.DURATION-KICK.CONTACT_TIME)*60.0)+8)
			check(props.kick_left<=0.0 and player.visual_mode!="kick",label+" recovery restores ordinary movement")
			if path=="res://scenes/core/polygon_3d.tscn":
				check((player.position.x-start_x)*direction>.40 and (player.position.x-start_x)*direction<.75,label+" recovery step moves body with the authored pose "+str(direction)+" (%.3f m)" % ((player.position.x-start_x)*direction))
		if path=="res://scenes/core/polygon_3d.tscn":
			var wall := StaticBody3D.new()
			var collider := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(.2,2.0,1.5)
			collider.shape = box
			wall.add_child(collider)
			stage.add_child(wall)
			var start_x: float = player.position.x
			wall.global_position = player.global_position+Vector3(.70,1.0,0.0)
			await frames(4)
			player.shown_face = 1.0
			player.facing = 1.0
			props.queue_kick()
			await frames(ceili(KICK.DURATION*60.0)+8)
			check(player.position.x-start_x>=0.0 and player.position.x-start_x<.30 and props.kick_left<=0.0,"recovery step stops at a wall without crossing (%.3f m)" % (player.position.x-start_x))
			wall.queue_free()
			await frames(4)
			stage.combat.holstered = false
			for weapon in ["stg44","mp40","m1911","svt"]:
				stage.combat.configure_loadout(weapon)
				await frames(24)
				player.shown_face = 1.0
				props.queue_kick()
				var impact_frames := ceili(KICK.CONTACT_TIME*60.0)+3
				await frames(impact_frames)
				check(player.visual_mode=="kick" and leg_lengths_match(player.model),weapon+" keeps the authored kick")
				var grip_error := 0.0
				for side in ["r_","l_"]:
					var index := 0 if side=="r_" else 1
					var anchor: Vector3 = player.model.rig.to_global(player.model._joint(side+"hand_anchor"))
					grip_error = maxf(grip_error,anchor.distance_to(player.model.grasp_points[index]))
				check(grip_error<.04,weapon+" retains both weapon grips (%.3f m)" % grip_error)
				await frames(ceili(KICK.DURATION*60.0)-impact_frames+8)
		stage.queue_free()
		await process_frame
	quit(int(failures>0))
