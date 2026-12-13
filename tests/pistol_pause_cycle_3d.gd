extends SceneTree
var failures:=0
func check(ok: bool,label: String):
 if not ok:
  failures+=1
  print("FAIL ",label)
func _initialize(): run.call_deferred()
func run():
 var menu=load("res://scenes/frontend.tscn").instantiate()
 menu.load_user_settings=false
 root.add_child(menu)
 await process_frame
 menu.selected_weapon="m1911"
 menu.launch(false)
 for i in 8: await process_frame
 var s=menu.game
 var c=s.combat
 c.gun.tuning.sound_enabled=false
 c.cursor_active=true
 Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
 s.paused=true
 c._process(.016)
 check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"pause releases cursor")
 s.paused=false
 c.overlay.hide()
 c.zombie_overlay.hide()
 s.movement_overlay.hide()
 s.camera_overlay.hide()
 s.ragdoll_overlay.hide()
 c._process(.016)
 if DisplayServer.get_name()!="headless":
  check(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"resume captures cursor")
 c.show_shot(Vector3.ZERO,Vector3.RIGHT)
 var a: AnimationPlayer=c.pistol_animator
 check(a.get_animation("Fire").length/a.speed_scale<=.121,"short fire cycle")
 a.advance(.02)
 c.show_shot(Vector3.ZERO,Vector3.RIGHT)
 check(a.current_animation_position<.001,"each shot restarts animation")
 check(absf(c.pistol_model.scale.x*23.95461-.218)<.0001,"posed size 218 mm")
 s.player.relocate(Vector3(-3,.012,0),false)
 var model = s.player.model
 for face in [-1.0,1.0]:
  for i in 45:
   c.cursor_screen = s.camera.unproject_position(s.player.global_position+Vector3(face*4,1.45,0))
   await process_frame
  var starting_rounds := 0 if face<0 else 3
  c.gun.magazine = starting_rounds
  var reserve_before: int = c.gun.reserve
  check(c.gun.begin_reload(),"pistol starts reloading")
  c.reload_start = c.aim_direction
  var nearest := INF
  var farthest := 0.0
  var right_gap := 0.0
  if face<0:
   s.pause_game()
   var frozen: float = c.gun.reload_left
   for i in 6: await physics_frame
   check(is_equal_approx(c.gun.reload_left,frozen),"pause freezes an empty pistol reload")
   await process_frame
   s.resume_game()
  for i in 120:
   c.cursor_screen = s.camera.unproject_position(s.player.global_position+Vector3(face*4,1.45,0))
   await physics_frame
   await process_frame
   if c.gun.reload_left<=0.0 or model.grasp_points.size()<2: continue
   var shoulder: Vector3 = model.rig.to_global(model._joint("r_upperarm"))
   var position: Vector3 = c.pivot.to_global(c.rear_grip)
   var forward: float = (position-shoulder).dot(model.global_basis.orthonormalized().z)
   nearest = minf(nearest,forward)
   farthest = maxf(farthest,forward)
   right_gap = maxf(right_gap,position.distance_to(model.rig.to_global(model._joint("r_hand_anchor"))))
  check(nearest>.19 and farthest<.40,"reload grip stays naturally forward on side %s, range %.3f…%.3f" % [face,nearest,farthest])
  check(right_gap<.022,"reload keeps right palm on pistol on side %s, gap %.3f" % [face,right_gap])
  check(c.gun.reload_left<=0.0 and c.gun.magazine==c.gun.tuning.magazine_capacity and reserve_before-c.gun.reserve==c.gun.magazine-starting_rounds,"pistol reload completes and consumes the correct reserve on side %s" % face)
 s.paused=true
 c._process(.016)
 check(not a.active,"animation paused")
 menu.return_to_menu()
 await process_frame
 check(not is_instance_valid(menu.game),"return from paused game")
 print("PISTOL_PAUSE_CYCLE failures=",failures)
 menu.queue_free()
 await process_frame
 quit(int(failures>0))
