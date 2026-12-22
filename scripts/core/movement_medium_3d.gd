extends RefCounted

# Surface friction, resistance per metre, swimming speed multiplier (0 = solid mud).
const MEDIA := {
	"oil": [0.0,0.0,0.0], "wet": [.32,0.0,0.0], "mud": [.48,.95,0.0],
	"water": [.68,.40,1.0], "marsh": [.56,.83,.62], "silt": [.50,.62,.80]
}
var swimming := false
var grip := 1.0
var drag := 0.0
var kind := ""
var depth := 0.0
var surface_y := 0.0

func clear() -> void:
	swimming = false
	grip = 1.0
	drag = 0.0
	kind = ""
	depth = 0.0

func tick(p,axis: float,dt: float) -> bool:
	var was_swimming := swimming
	clear()
	if not "movement_zones" in p.geometry: return false
	if p.climbing or p.parkour.active or not p.traversal.is_empty() or not p.stairs_3d.flight.is_empty(): return false
	var pos: Vector3 = p.position
	var surface := pos.y
	for zone in p.geometry.movement_zones:
		if pos.x>=zone.left and pos.x<zone.right and pos.y>=zone.bottom-.1 and pos.y<=zone.top+.04:
			kind = zone.kind
			surface = zone.top
			surface_y = surface
			depth = maxf(0,surface-pos.y)
			break
	if kind=="" and p.is_on_floor():
		var at := Vector2(pos.x*p.U,760-pos.y*p.U)
		for pad in p.geometry.foot_pads:
			if pad.rect.has_point(at):
				kind = pad.surface
				depth = .18 if kind=="mud" else 0.0
				break
	if not MEDIA.has(kind): return false
	var profile: Array = MEDIA[kind]
	if p.tuning.slip_enabled: grip = lerpf(p.tuning.slip_grip,1.0,profile[0])
	if p.tuning.wade_enabled: drag = minf(.78,depth*profile[1]*p.tuning.wade_drag)
	if not p.tuning.swim_enabled or profile[2]<=0 or depth<(.85 if was_swimming else 1.10): return false
	# Measure the bed independently of bobbing and use hysteresis at the bank.
	var hit: Dictionary = p.ray(Vector3(pos.x,surface+.02,0),Vector3(pos.x,surface-p.height-.1,0))
	var bed_depth: float = surface-hit.position.y if not hit.is_empty() else INF
	if bed_depth < (1.35 if was_swimming else p.height): return false
	swimming = true
	if not was_swimming:
		if p.dash_left>0: p.contacts.dash_end()
		p.dash_left = 0
		p.slide_left = 0
		p.run_jump_motion = 0
		p.parkour.clear_running_jump()
		p.crouch_requested = false
		p.posture(false)
		p.buffer = 0
		p.coyote = 0
		p.ground_acceleration = 0
		p.velocity.y = clampf(p.velocity.y,-1.2,1.2)
		if p.grenades and p.grenades.busy(): p.grenades.stow_for_ladder()
	p.walking = false
	p.sprinting = false
	if axis!=0: p.facing = signf(axis)
	var speed: float = p.tuning.swim_speed*profile[2]
	p.velocity.x = move_toward(p.velocity.x,axis*speed,p.tuning.swim_response*dt)
	p.phase = fposmod(p.phase+dt*(.52+.45*absf(p.velocity.x)/speed),1.0)
	var level := surface-1.28+.17*smoothstep(0,2,absf(p.velocity.x))+.025*sin(TAU*p.phase)
	p.velocity.y = lerpf(p.velocity.y,clampf((level-pos.y)*6,-2,3),1-exp(-12*dt))
	p.advance_motion()
	p.ground_speed = p.velocity.x
	p.mode = "swim"
	p.visual_mode = p.mode
	p.visual_phase = p.phase
	p.update_stamina(false,dt)
	return true

func stroke(body,phase: float,speed: float) -> void:
	var t := TAU*phase
	var reach := smoothstep(0,2,absf(speed))
	body._aim("hip","spine1",Vector3(0,1,.20+reach*.75))
	body._aim("neck1","head",Vector3(0,1,.1))
	for side in [-1,1]:
		var prefix := "r_" if side<0 else "l_"
		var beat: float = sin(t)*side
		body._aim(prefix+"upperarm",prefix+"forearm",Vector3(side*(.65-.38*cos(t)),-.24+.16*cos(t),.45+.7*cos(t)))
		body._aim(prefix+"forearm",prefix+"hand",Vector3(-side*.28,-.35+.44*cos(t),.72+.35*cos(t)))
		body._aim(prefix+"thigh",prefix+"shin",Vector3(side*.16,-1,.22-.73*reach+.36*beat))
		body._aim(prefix+"shin",prefix+"foot",Vector3(0,-.7,-.85-.72*reach+.44*beat))
