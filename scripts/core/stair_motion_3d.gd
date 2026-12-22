extends RefCounted
var flight=PackedVector3Array()
var progress=0.0
var ignored=[]
var visual_face := 1.0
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
		var solo: bool = geometry.stair_flights.size()==1
		if axis==0 or (vertical==0 and not solo) or not player.is_on_floor() or player.climbing or player.parkour.active or player.crouching or player.dash_left>0 or player.slide_left>0: return false
		for candidate in geometry.stair_flights:
			for index in 2:
				var remaining: float = (candidate[index].x-player.position.x)*signf(axis)
				if solo and remaining>maxf(.015,absf(player.velocity.x)*dt): continue
				if player.position.distance_to(candidate[index])<=player.tuning.stairs_entry_radius/geometry.U and absf(player.position.y-candidate[index].y)<=player.tuning.stairs_entry_height/geometry.U and signf(axis)==signf(candidate[1-index].x-candidate[index].x) and (solo or signf(vertical)==(1.0 if index==0 else -1.0)):
					flight=candidate
					progress=float(index)
					if solo: progress=clampf(inverse_lerp(flight[0].x,flight[1].x,player.position.x),0,1)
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
	var walking := Input.is_action_pressed("core_walk")
	var sprinting: bool = not walking and axis!=0 and player.tuning.sprint_enabled and not player.exhausted and player.reserve>0.0 and Input.is_action_pressed("core_sprint")
	var multiplier: float = 1.0 if walking else player.tuning.stairs_sprint_multiplier if sprinting else player.tuning.stairs_run_multiplier
	var next=clampf(progress+axis*signf(flight[1].x-flight[0].x)*player.tuning.stairs_speed/geometry.U*multiplier*dt/flight[0].distance_to(flight[1]),0,1)
	var target=flight[0].lerp(flight[1],next)+Vector3.UP*.003
	var before=player.position
	player.move_and_collide(target-before)
	if player.position.distance_to(target)<.01: progress=next
	player.velocity=(player.position-before)/maxf(.001,dt)
	var distance: float = player.position.distance_to(before)
	var moving: bool = distance > .01 * dt
	player.update_stamina(sprinting and moving,dt)
	if moving: visual_face = signf(player.velocity.x)
	if player.weapon_busy and is_finite(player.weapon_visual_facing):
		visual_face = player.weapon_visual_facing
	if moving:
		var stride := .82
		if walking: stride = .62
		elif sprinting: stride = 1.02
		var phase_direction := -1.0 if player.velocity.x * visual_face < 0 else 1.0
		player.phase = fposmod(player.phase + phase_direction * distance / (stride * player.model.scale.x), 1.0)
	player.mode="run" if moving else "idle"
	player.visual_mode = "stairs" if moving else "stairs_idle"
	player.visual_phase = player.phase
	player.model.stair_grade = (flight[1].y - flight[0].y) / (flight[1].x - flight[0].x)
	if (progress==0 or progress==1) and axis!=0 and player.ray(player.position+Vector3.UP*.02,player.position-Vector3.UP*.04): clear(player)
	return true
