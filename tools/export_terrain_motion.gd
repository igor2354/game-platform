extends "res://tools/export_sofia_animation_samples.gd"

func frame():
	await physics_frame
	await create_timer(0.0).timeout

func block(center:Vector3,size:Vector3,angle:float):
	var body:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	body.add_child(shape)
	body.position=center
	body.rotation.z=angle
	stage.add_child(body)

func record(origin:Vector3):
	var row=sample()
	var offset:Vector3=(p.model.global_position-origin)/p.model.scale.x
	row.travel=offset.x
	for key in row.bones: row.bones[key][3][1]+=offset.y
	row.pivot[3][1]+=offset.y
	return row

func run():
	stage=load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings=false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	c=stage.combat
	p=stage.player
	for enemy in c.enemies: enemy.set_test_frozen(true)
	c.configure_loadout("stg44")
	for i in 12: await frame()
	var rest:={}
	for i in p.model.rig.get_bone_count():
		rest[p.model.rig.get_bone_name(i)]=tf(p.model.rig.get_bone_global_rest(i))
	for slope in [1,-1,0]:
		var origin:=Vector3(0,15+10*slope,0)
		var angle:float=slope*deg_to_rad(20)
		block(origin+Vector3.DOWN.rotated(Vector3.BACK,angle)*.1,Vector3(25,.2,3),angle)
		if slope==0: block(origin+Vector3(.8,.42,0),Vector3(.58,.84,1.3),0)
		for mode in (["walk","run","sprint"] if slope!=0 else ["vault"]):
			p.reset()
			p.relocate(origin+Vector3.UP*.025,false)
			for i in 24:
				c.cursor_screen=stage.camera.unproject_position(p.position+Vector3(4,1.4,0))
				await frame()
			var action="core_jump" if slope==0 else "core_walk" if mode=="walk" else "core_sprint" if mode=="sprint" else "core_right"
			Input.action_press(action)
			Input.action_press("core_right")
			var rows:=[]
			var start:Vector3=p.model.global_position
			var phase:=0.0
			for i in 200:
				c.cursor_screen=stage.camera.unproject_position(p.position+Vector3(4,1.4,0))
				await frame()
				if p.visual_mode!=mode:
					if rows.size()>0: break
					continue
				if slope!=0 and i<25: continue
				if rows.is_empty() and slope!=0: start=p.model.global_position
				rows.append(record(start))
				var next:float=p.model.slope_step_phase
				if rows.size()>1: phase+=fposmod(next-float(rows[-2].phase),1)
				rows[-1].phase=next
				if phase>=1: break
			Input.action_release(action)
			Input.action_release("core_right")
			print(mode," ",slope," frames ",rows.size()," phase ",phase)
			assert(rows.size()>5)
			clips.append({"kind":"move","id":"none" if slope==0 else "stg44","mode":mode,"slope":slope,"frames":rows,"scale":p.model.scale.x})
			for i in 40: await frame()
	write_export(rest)
