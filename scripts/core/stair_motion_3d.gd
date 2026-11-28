extends RefCounted
var flight=PackedVector3Array()
var progress=0.0
var ignored=[]
func clear(player):
	for body in ignored:
		if is_instance_valid(body): player.remove_collision_exception_with(body)
	ignored.clear()
	flight = PackedVector3Array()
func tick(player,dt,axis,vertical):
	var geometry=player.geometry
	if not "stair_flights" in geometry or geometry.stair_flights.is_empty(): return false
	if player.health<=0 or player.model.death_ragdoll.active or not player.tuning.stairs_enabled:
		clear(player)
		return false
	if flight.is_empty():
		if axis==0 or vertical==0 or not player.is_on_floor() or player.climbing or player.parkour.active or player.crouching or player.dash_left>0 or player.slide_left>0 or player.grenades.busy(): return false
		for candidate in geometry.stair_flights:
			for index in 2:
				if player.position.distance_to(candidate[index])<=player.tuning.stairs_entry_radius/geometry.U and absf(player.position.y-candidate[index].y)<=player.tuning.stairs_entry_height/geometry.U and signf(axis)==signf(candidate[1-index].x-candidate[index].x) and signf(vertical)==(1.0 if index==0 else -1.0):
					flight=candidate
					progress=float(index)
		if flight.is_empty(): return false
		for body in geometry.stair_floors:
			player.add_collision_exception_with(body)
			ignored.append(body)
	if (progress==0 or progress==1) and axis!=0 and vertical!=0:
		for candidate in geometry.stair_flights:
			if candidate==flight: continue
			var index=0 if vertical>0 else 1
			if player.position.distance_to(candidate[index])<.02 and signf(candidate[1-index].x-candidate[index].x)==signf(axis):
				flight=candidate
				progress=float(index)
				break
	var multiplier=player.tuning.stairs_run_multiplier
	if Input.is_action_pressed("core_walk"): multiplier=1.0
	elif Input.is_action_pressed("core_sprint"): multiplier=player.tuning.stairs_sprint_multiplier
	var next=clampf(progress+axis*signf(flight[1].x-flight[0].x)*player.tuning.stairs_speed/geometry.U*multiplier*dt/flight[0].distance_to(flight[1]),0,1)
	var target=flight[0].lerp(flight[1],next)+Vector3.UP*.003
	var before=player.position
	player.move_and_collide(target-before)
	if player.position.distance_to(target)<.01: progress=next
	player.velocity=(player.position-before)/maxf(.001,dt)
	player.mode="run" if absf(player.velocity.x)>.01 else "idle"
	if (progress==0 or progress==1) and axis!=0 and player.ray(player.position+Vector3.UP*.02,player.position-Vector3.UP*.04): clear(player)
	return true
