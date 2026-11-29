extends RefCounted
## X/Y is the gameplay plane; Z is scene depth. Angles use the firing
## direction's local tangent basis, including when aiming up or down.
static func sample_direction(forward: Vector3, vertical_degrees: float, settings: CoreShootingSettings, rng: RandomNumberGenerator, depth_multiplier := 1.0) -> Vector3:
	var axis := forward.normalized()
	if axis.length_squared() < .000001: return forward
	var vertical := Vector3.BACK.cross(axis).normalized()
	if vertical.length_squared() < .000001: vertical = Vector3.UP
	var depth := axis.cross(vertical).normalized()
	var theta := rng.randf_range(0.0,TAU)
	var radius := sqrt(rng.randf())
	if settings.spread_distribution_mode >= .5:
		radius = lerpf(radius,pow(radius,3.0),clampf(settings.spread_center_bias,0.0,1.0))
	var v := tan(deg_to_rad(maxf(0.0,vertical_degrees))) * radius * cos(theta)
	var depth_angle := minf(maxf(0.0,settings.spread_depth_max),maxf(0.0,vertical_degrees)*maxf(0.0,settings.spread_depth_ratio)*depth_multiplier) if settings.spread_depth_enabled else 0.0
	var z := tan(deg_to_rad(depth_angle)) * radius * sin(theta)
	return (axis + vertical*v + depth*z).normalized()
