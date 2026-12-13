extends SceneTree
# Idle breathing capture in the native Polygon 3D (player_3d_model.gd -> breathing()).
# The real game loop runs: hero physics, combat and the model. Input is injected
# inside the engine (Input.action_press / Input.parse_input_event); no OS keys.
# Movement profile: built-in defaults (load_user_settings = false), nothing is saved.
# Frames go to the external library through tools/media_paths.gd, never into res://.
# Needs a window (not --headless):
#   UBERSHRIKE_MEDIA_ROOT=/Users/igor/my-projects/UBERSHRAIK /Applications/Godot.app/Contents/MacOS/Godot --path . --windowed --script res://tools/capture_idle_breathing_3d.gd
# (without UBERSHRIKE_MEDIA_ROOT media_paths.gd resolves "three levels up" = /Users here).
# Pixel figures in the report are base-viewport pixels (1600x900); the PNGs are window pixels.
const MEDIA := preload("res://tools/media_paths.gd")
const FOLDER := "docs/core/idle_breathing_3d_2026-11-25/"
const VIEW_HEIGHT := 2.2 # metres visible vertically (orthographic size)
const VIEW_CENTER := 1.05 # metres above the soles
const OLD := [1.5,4.0] # previous defaults: chest degrees, shoulder millimetres
const CROP := Vector2i(440,380)
var stage
var player
var combat
var hero
var tuning: CoreMovementSettings
var failures := 0
var lines: Array[String] = []
var travel: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func note(text: String) -> void:
	print(text)
	lines.append(text)

func fail(text: String) -> void:
	failures += 1
	push_error("FAIL "+text)
	lines.append("FAIL "+text)

# Resumes before the nodes' _process of the coming frame: the close-up camera
# and the virtual cursor are placed before combat and the model read them.
func step() -> void:
	await process_frame
	player.update_render_offset()
	var body: Vector3 = player.position+player.render_offset
	var center := body+Vector3(0,VIEW_CENTER,0)
	stage.camera.position = center+Vector3(0,0,24)
	stage.camera.look_at(center)
	stage.camera.size = VIEW_HEIGHT
	combat.cursor_screen = stage.camera.unproject_position(body+Vector3(float(player.facing)*3.0,1.4,0))

func wait(count: int) -> void:
	for i in count: await step()

func grab() -> Image:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image

func save(image: Image,name: String) -> String:
	var path: String = MEDIA.path(FOLDER+name)
	if path.is_empty() or image.save_png(path) != OK:
		fail("cannot save "+name)
		return ""
	return path

func screen(joint: String) -> Vector2:
	return stage.camera.unproject_position(hero.rig.to_global(hero._joint(joint)))

func shoulders() -> Vector2:
	return (screen("r_upperarm")+screen("l_upperarm"))*.5

func mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = pressed
	event.position = root.get_visible_rect().size*.5
	event.global_position = event.position
	Input.parse_input_event(event)

# Waits for the exhale bottom (phase wrap), shoots it, follows one full cycle,
# shoots the inhale peak and measures the on-screen travel of the upper body.
func capture_cycle(label: String) -> void:
	var last: float = hero.breath_phase
	for i in 600:
		await step()
		var now: float = hero.breath_phase
		if now < last: break
		last = now
	var exertion: float = hero.breath_exertion
	var weight: float = hero.breath_weight
	if weight < .9: fail("%s: breathing layer is not at full weight (%.2f, mode %s)" % [label,weight,player.mode])
	var exhale := await grab()
	var inhale_mark: float = hero.BREATH_INHALE
	var top := INF
	var bottom := -INF
	var back_min := INF
	var back_max := -INF
	var inhale: Image
	var started := Time.get_ticks_msec()
	last = hero.breath_phase
	for i in 900:
		await step()
		var now: float = hero.breath_phase
		var shoulder := shoulders()
		top = minf(top,shoulder.y)
		bottom = maxf(bottom,shoulder.y)
		var neck := screen("neck1").x
		back_min = minf(back_min,neck)
		back_max = maxf(back_max,neck)
		if inhale == null and last < inhale_mark and now >= inhale_mark:
			inhale = await grab()
		if now < last: break
		last = now
	var seconds := (Time.get_ticks_msec()-started)/1000.0
	if inhale == null:
		fail(label+": no inhale peak within one cycle")
		return
	save(exhale,label+"_exhale.png")
	save(inhale,label+"_inhale.png")
	var changed := compare(label,exhale,inhale)
	var per_metre: float = root.get_visible_rect().size.y/VIEW_HEIGHT
	var rise := bottom-top
	travel[label] = rise
	note("%s: shoulders %.2f px (%.1f mm) · neck sideways %.2f px · changed pixels %d · cycle %.2f s · exertion %.2f · weight %.2f · profile %.1f° %.1f mm · %.0f px/m" % [label,rise,rise/per_metre*1000.0,back_max-back_min,changed,seconds,exertion,weight,tuning.breathing_chest_angle,tuning.breathing_shoulder_lift,per_metre])

# Exhale | inhale | difference (red) of the upper body, enlarged twice.
func compare(label: String,exhale: Image,inhale: Image) -> int:
	# The grabbed image is in real window pixels (Retina, stretch), the camera
	# projects into the base viewport (1600x900): scale the crop accordingly.
	var scale := Vector2(exhale.get_size())/root.get_visible_rect().size
	var focus := Vector2i(stage.camera.unproject_position(player.position+Vector3(0,1.3,0))*scale)
	var crop := Vector2i(Vector2(CROP)*scale)
	var rect := Rect2i(focus-crop/2,crop).intersection(Rect2i(Vector2i.ZERO,exhale.get_size()))
	var a := exhale.get_region(rect)
	var b := inhale.get_region(rect)
	var diff := Image.create(rect.size.x,rect.size.y,false,Image.FORMAT_RGBA8)
	var changed := 0
	for y in rect.size.y:
		for x in rect.size.x:
			var ca := a.get_pixel(x,y)
			var cb := b.get_pixel(x,y)
			var delta := absf(ca.r-cb.r)+absf(ca.g-cb.g)+absf(ca.b-cb.b)
			if delta > .06: changed += 1
			var gray := ca.get_luminance()*.45
			var mark := clampf(delta*5.0,0.0,1.0)
			diff.set_pixel(x,y,Color(gray+mark*(1.0-gray),gray*(1.0-mark),gray*(1.0-mark)))
	var w := CROP.x*2
	var h := CROP.y*2
	var gap := 12
	var sheet := Image.create(w*3+gap*2,h,false,Image.FORMAT_RGBA8)
	sheet.fill(Color(.08,.08,.08))
	var panels: Array[Image] = [a,b,diff]
	for i in panels.size():
		var panel := panels[i].duplicate() as Image
		panel.resize(w,h,Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(panel,Rect2i(Vector2i.ZERO,panel.get_size()),Vector2i(i*(w+gap),0))
	save(sheet,label+"_compare.png")
	return changed

# Default stamina (3.0 s) equals the time a sprint needs to fill the shortness
# of breath, so the run stops when the hero is exhausted and 0.85 counts as full
# (measured 2026-11-25: exhaustion arrives at 0.88).
func sprint() -> void:
	var direction := "core_right"
	Input.action_press("core_sprint")
	Input.action_press(direction)
	var still := 0
	var sprint_frames := 0
	var flips := 0
	var started := Time.get_ticks_msec()
	while hero.breath_exertion < .99 and not player.exhausted and Time.get_ticks_msec()-started < 12000:
		await step()
		if player.mode == "sprint": sprint_frames += 1
		still = still+1 if absf(player.velocity.x) < .3 else 0
		if still > 30 and flips < 4:
			Input.action_release(direction)
			direction = "core_left" if direction == "core_right" else "core_right"
			Input.action_press(direction)
			flips += 1
			still = 0
	Input.action_release(direction)
	Input.action_release("core_sprint")
	note("sprint: exertion %.2f · sprint frames %d · direction flips %d · stamina %.2f · exhausted %s" % [hero.breath_exertion,sprint_frames,flips,player.reserve,player.exhausted])
	if hero.breath_exertion < .85: fail("sprint did not fill the shortness of breath: %.2f" % hero.breath_exertion)
	var settle := Time.get_ticks_msec()
	while hero.breath_weight < .99 and Time.get_ticks_msec()-settle < 4000: await step()

func calm() -> void:
	var started := Time.get_ticks_msec()
	while hero.breath_exertion > .01 and Time.get_ticks_msec()-started < 15000: await step()

func run() -> void:
	stage = load("res://scenes/core/polygon_3d.tscn").instantiate()
	stage.load_user_settings = false
	stage.set_meta("ubertest_virtual_input",true)
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	player = stage.player
	combat = stage.combat
	hero = player.model
	tuning = player.tuning
	# Breathing only: the living stance layers would add their own travel.
	tuning.idle_weight_shift_enabled = false
	tuning.idle_sway_enabled = false
	tuning.head_look_enabled = false
	combat.gun.tuning.sound_enabled = false
	for enemy in combat.enemies: enemy.set_physics_process(false)
	for layer in stage.find_children("*","CanvasLayer",true,false): layer.hide()
	note("BREATHING_CAPTURE weapon=%s · chest %.1f° · shoulders %.1f mm · %.0f/min · ADS share %.2f" % [combat.gun.weapon_id,tuning.breathing_chest_angle,tuning.breathing_shoulder_lift,tuning.breathing_rate,tuning.breathing_ads_share])
	await wait(120)
	if player.mode != "idle": fail("hero is not standing idle at the start: %s" % player.mode)
	await capture_cycle("1_rest_new")
	var current := [tuning.breathing_chest_angle,tuning.breathing_shoulder_lift]
	tuning.breathing_chest_angle = OLD[0]
	tuning.breathing_shoulder_lift = OLD[1]
	await wait(30)
	await capture_cycle("2_rest_old")
	tuning.breathing_chest_angle = current[0]
	tuning.breathing_shoulder_lift = current[1]
	await sprint()
	await capture_cycle("3_after_sprint")
	await calm()
	mouse(true)
	await wait(60)
	var ads := float(hero.weapon_pose.get("ads",0.0))
	note("ads: gun.aiming=%s · weapon_pose.ads=%.2f" % [combat.gun.aiming,ads])
	if not combat.gun.aiming or ads < .9: fail("ADS did not engage: aiming=%s ads=%.2f" % [combat.gun.aiming,ads])
	await capture_cycle("4_ads")
	mouse(false)
	if travel.has("1_rest_new") and travel.has("4_ads") and travel["1_rest_new"] > 0:
		note("ADS keeps %.0f%% of the rest shoulder travel (setting %.0f%%)" % [travel["4_ads"]/travel["1_rest_new"]*100.0,tuning.breathing_ads_share*100.0])
	if travel.has("1_rest_new") and travel.has("3_after_sprint") and travel["1_rest_new"] > 0:
		note("after sprint the shoulder travel is %.2f× the rest" % (travel["3_after_sprint"]/travel["1_rest_new"]))
	note("BREATHING_CAPTURE failures=%d folder=%s" % [failures,MEDIA.path(FOLDER)])
	var report := FileAccess.open(MEDIA.path(FOLDER+"report.txt"),FileAccess.WRITE)
	if report:
		report.store_string("\n".join(lines)+"\n")
		report.close()
	quit(int(failures>0))
