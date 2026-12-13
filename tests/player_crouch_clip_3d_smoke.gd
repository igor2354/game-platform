extends SceneTree

const CROUCH = preload("res://scripts/core/player_crouch_clip_3d.gd")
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

func tap() -> void:
	Input.action_press("core_crouch")
	await frames(2)
	Input.action_release("core_crouch")
	await frames(2)

func hip_height(p) -> float:
	return (p.model.rig.to_global(p.model._joint("hip"))-p.global_position).y

func lengths(p) -> bool:
	for side in ["r_","l_"]:
		for pair in [["thigh","shin"],["shin","foot"],["upperarm","forearm"],["forearm","hand"]]:
			var a: String = side+pair[0]
			var b: String = side+pair[1]
			var rest: float = p.model.rig.get_bone_global_rest(p.model.indices[a]).origin.distance_to(p.model.rig.get_bone_global_rest(p.model.indices[b]).origin)
			if absf(p.model._joint(a).distance_to(p.model._joint(b))-rest)>.015: return false
	return true

func run() -> void:
	check(CROUCH.CLIP.get_meta("entry_end")==36 and CROUCH.CLIP.get_meta("hold_end")==67 and CROUCH.CLIP.get_meta("last_frame")==102,"author's complete clip and phase boundaries")
	for path in ["res://scenes/core/polygon_3d.tscn","res://scenes/campaign/hub_3d.tscn","res://scenes/campaign/village_3d.tscn"]:
		var stage = load(path).instantiate()
		stage.load_user_settings = false
		stage.set_meta("ubertest_virtual_input",true)
		root.add_child(stage)
		await frames(24)
		var p = stage.player
		var c = stage.combat
		p.invulnerable = true
		for enemy in c.enemies: enemy.set_physics_process(false)
		c.holstered = true
		await frames(30)
		var label: String = path.get_file()
		var initial := hip_height(p)
		var initial_holster: float = c.pivot.global_position.y-p.global_position.y
		await tap()
		await frames(12)
		check(p.crouch_requested and p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.ENTER,label+" tap starts authored entry")
		await frames(35)
		check(p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.HOLD and hip_height(p)<initial-.3,label+" released key holds deep authored squat (%.3f m)" % hip_height(p))
		check(c.pivot.global_position.y-p.global_position.y<initial_holster-.3,label+" holstered weapon follows the lowered torso")
		var angles: Array[Quaternion] = []
		var valid := true
		for i in 70:
			await frames(1)
			valid = valid and lengths(p) and p.model.crouch_clip.frame>=CROUCH.ENTRY_END and p.model.crouch_clip.frame<=CROUCH.HOLD_END
			angles.append(p.model.rig.get_bone_pose_rotation(p.model.indices.spine1))
		var sway := 0.0
		for q in angles: sway = maxf(sway,q.angle_to(angles[0]))
		check(valid and sway>.005,label+" loops authored sway without standing or stretching")
		Input.action_press("core_right")
		await frames(15)
		check(p.crouching and p.crouch_requested and p.visual_mode=="crouch_walk" and p.model.crouch_clip.weight<.2,label+" moving crouch uses the existing gait")
		Input.action_release("core_right")
		await frames(25)
		check(p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.HOLD and p.model.crouch_clip.weight>.95,label+" stopping restores the authored hold")
		await tap()
		check(not p.crouch_requested and not p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.EXIT,label+" second tap initiates authored exit")
		await frames(45)
		check(p.model.crouch_clip.stage==CROUCH.Stage.OFF and hip_height(p)>initial-.12,label+" exit returns to ordinary standing")
		await tap()
		await frames(41)
		Input.action_press("core_right")
		Input.action_press("core_sprint")
		await frames(4)
		check(p.sprinting and not p.crouching and not p.crouch_requested,label+" sprint cancels the latched crouch")
		Input.action_release("core_sprint")
		Input.action_release("core_right")
		await frames(36)
		check(not p.crouch_requested and not p.crouching,label+" releasing sprint does not re-enter crouch")
		if path.contains("polygon"):
			# A closed ceiling must not allow a toggle or sprint to expand
			# the physical capsule inside the roof.
			await tap()
			await frames(41)
			var roof := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(4.0,.22,2.0)
			cs.shape = box
			roof.add_child(cs)
			stage.add_child(roof)
			roof.global_position = p.global_position+Vector3(0,p.capsule.height+.21,0)
			await frames(3)
			await tap()
			await frames(10)
			check(not p.crouch_requested and p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.HOLD,"ceiling prevents standing after toggle")
			roof.queue_free()
			await frames(48)
			check(not p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.OFF,"standing resumes when ceiling is removed")
			p.restore_crouch(true)
			await frames(35)
			check(p.crouch_requested and p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.HOLD,"loaded crouch remains latched")
			p.restore_crouch(false)
			await frames(24)
			Input.action_press("core_crouch")
			await frames(48)
			check(p.crouch_requested and p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.HOLD,"holding one key press does not toggle repeatedly")
			Input.action_release("core_crouch")
			await frames(2)
			await tap()
			await frames(12)
			await tap()
			check(p.crouch_requested and p.crouching and p.model.crouch_clip.stage==CROUCH.Stage.REVERSE_EXIT,"re-entering during exit reverses that segment")
			await frames(38)
			check(p.model.crouch_clip.stage==CROUCH.Stage.HOLD,"reverse exit returns to hold")
			await tap()
			await frames(45)
			# Rapid taps reverse the same clip without restarting the full
			# sequence or destroying its bone lengths.
			await tap()
			await frames(8)
			await tap()
			await frames(6)
			check(p.model.crouch_clip.stage==CROUCH.Stage.REVERSE_ENTER and lengths(p),"early release reverses entry")
			await frames(32)
			check(p.model.crouch_clip.stage==CROUCH.Stage.OFF,"early reversal finishes in stand")
			# Default shared crouch/slide binding still starts a slide when
			# the hero is already sprinting at sufficient speed.
			if not preload("res://scripts/ui/control_bindings.gd").has_binding("core_slide"):
				p.relocate(Vector3(-3,.015,0),false)
				p.reserve = 1.0
				p.exhausted = false
				await frames(8)
				Input.action_press("core_right")
				Input.action_press("core_sprint")
				await frames(12)
				p.ground_speed = p.value("sprint_speed")
				await frames(2)
				Input.action_press("core_crouch")
				await frames(2)
				check(p.slide_left>0 and not p.crouch_requested,"crouch key in sprint still starts slide without latching crouch")
				Input.action_release("core_crouch")
				Input.action_release("core_sprint")
				Input.action_release("core_right")
				await frames(65)
				p.relocate(Vector3(-3,.015,0),false)
				await frames(10)
			c.holstered = false
			stage.game_hud.toolbar.position = Vector2(-10000,-10000)
			stage.developer.suppress_mouse_until_release = false
			for weapon in ["stg44","mp40","m1911","svt"]:
				c.configure_loadout(weapon)
				await frames(30)
				await tap()
				await frames(45)
				var err := 0.0
				for side in ["r_","l_"]:
					var slot := 0 if side=="r_" else 1
					err = maxf(err,p.model.rig.to_global(p.model._joint(side+"hand_anchor")).distance_to(p.model.grasp_points[slot]))
				check(p.crouching and lengths(p) and err<.06,weapon+" crouch maintains hand grip and bone lengths (%.3f m)" % err)
				Input.action_press("core_aim")
				await frames(25)
				err = 0.0
				for side in ["r_","l_"]:
					var slot := 0 if side=="r_" else 1
					err = maxf(err,p.model.rig.to_global(p.model._joint(side+"hand_anchor")).distance_to(p.model.grasp_points[slot]))
				check(c.gun.aiming and p.crouching and lengths(p) and err<.06,weapon+" aimed crouch retains grip (%.3f m)" % err)
				Input.action_release("core_aim")
				await frames(2)
				await tap()
				await frames(45)
		stage.queue_free()
		await process_frame
	quit(int(failures>0))
