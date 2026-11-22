extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var profile := CoreShootingSettings.new()
	var random := RandomNumberGenerator.new()
	random.seed = 137
	var math = preload("res://scripts/core/bullet_spread_3d.gd")
	var depth_hits := 0
	var peripheral := 0
	for direction in [Vector3.RIGHT,Vector3(1,1,0).normalized(),Vector3(-1,-1,0).normalized()]:
		var sum := Vector3.ZERO
		for i in 1000:
			var result: Vector3 = math.sample_direction(direction,4.0,profile,random)
			assert(is_equal_approx(result.length(),1.0))
			assert(absf(rad_to_deg(atan2(result.z,result.dot(direction)))) <= 1.41)
			if absf(result.z) > .0001: depth_hits += 1
			if absf(result.z) > .01: peripheral += 1
			sum += result
		assert(sum.normalized().dot(direction) > .995)
	profile.spread_depth_enabled = false
	for i in 1000: assert(absf(math.sample_direction(Vector3.RIGHT,4.0,profile,random).z) < .000001)
	assert(depth_hits > 2500 and peripheral > 100)
	var saved := profile.as_dictionary()
	var restored := CoreShootingSettings.new()
	restored.apply_values(saved)
	assert(restored.spread_depth_ratio == profile.spread_depth_ratio)
	print("BULLET SPREAD 3D PASS ",depth_hits," depth samples, ",peripheral," peripheral")
	quit()
