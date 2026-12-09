extends RefCounted

# Duration, torso-relative presentation, pitch, roll, and the displayed
# magazine displacement. The existing weapon mounts/rigs own all grips.
const PROFILES := {
	"stg44": [1.32, Vector3(-.045,-.20,.145), 19.0, 27.0, Vector3(-.029,-.088,-.018)],
	"mp40": [1.20, Vector3(-.022,-.23,.167), 11.0, 32.0, Vector3(-.022,-.092,-.020)],
	"m1911": [1.04, Vector3(-.024,-.18,.285), 24.0, -17.0, Vector3(-.027,-.094,-.024)],
	"svt": [1.42, Vector3(-.061,-.19,.133), 15.0, -26.0, Vector3(.014,-.082,-.035)],
}
const CONTACT := .24
const GLANCE := .49
const SEATED := .79
const CUES := ["grip","lift","seat"]
const CUE_PHASES := [CONTACT,.42,SEATED]

var weapon_id := ""
var elapsed := 0.0
var duration := 1.0
var cue := 0
var revealed := false

func active() -> bool:
	return not weapon_id.is_empty()

func start(id: String) -> bool:
	if active() or not PROFILES.has(id): return false
	weapon_id = id
	duration = PROFILES[id][0]
	elapsed = 0.0
	cue = 0
	revealed = false
	return true

func clear() -> void:
	weapon_id = ""

func advance(dt: float, combat: Node3D) -> void:
	elapsed = minf(duration,elapsed+dt)
	var phase := elapsed/duration
	while cue<CUES.size() and phase>=CUE_PHASES[cue]:
		combat.gun.audio.play_inspection(CUES[cue])
		cue += 1
	if not revealed and phase>=GLANCE:
		revealed = true
		combat.magazine_checked.emit(weapon_id,combat.gun.magazine)
	if elapsed>=duration: clear()

func pose_weight() -> float:
	var phase := elapsed/duration
	return smoothstep(0.0,.22,phase)*(1.0-smoothstep(.82,1.0,phase))

func visual_offset() -> Vector3:
	var phase := elapsed/duration
	return PROFILES[weapon_id][4]*(smoothstep(.27,.46,phase)*(1.0-smoothstep(.60,SEATED,phase)))

func hand_weight() -> float:
	var phase := elapsed/duration
	return smoothstep(.08,CONTACT,phase)*(1.0-smoothstep(.81,.98,phase))

func hold_pose(frame: Basis, shoulder: Vector3, grip: Vector3) -> Transform3D:
	var settings: Array = PROFILES[weapon_id]
	var pitch := deg_to_rad(settings[2])
	var axis := (frame*Vector3(0,sin(pitch),cos(pitch))).normalized()
	var normal := Vector3.UP.slide(axis).normalized().rotated(axis,deg_to_rad(settings[3]))
	var basis := Basis(axis,normal,axis.cross(normal)).orthonormalized()
	return Transform3D(basis,shoulder+frame*settings[1]-basis*grip)
