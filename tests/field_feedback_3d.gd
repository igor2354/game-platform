extends SceneTree

var failures := 0

func _initialize():
 run.call_deferred()

func check(ok,label):
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures += 1

func run():
 var stage = load("res://scenes/campaign/village_3d.tscn").instantiate()
 stage.load_user_settings = false
 stage.checkpoint_path = "user://field_test_%s.json"%OS.get_process_id()
 root.add_child(stage)
 stage.start_campaign("m1911")
 var s = stage.story
 for i in 12: await physics_frame
 for id in s.holders:
  if s.holders[id].get_child_count()==0: continue
  var bounds := AABB()
  for mesh in s.holders[id].find_children("*","MeshInstance3D",true,false):
   var box: AABB = mesh.global_transform*mesh.get_aabb()
   bounds = bounds.merge(box) if bounds.has_volume() else box
  var at = bounds.get_center()
  at.y = bounds.position.y
  var hit = stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.1,at+Vector3.DOWN*.1,1))
  check(not hit.is_empty() and absf(hit.position.y-at.y)<.02,[id,at])
 var p = stage.player
 var rect = s.status.get_global_rect()
 check(rect.position.x>root.get_visible_rect().size.x*.5 and rect.end.x<root.get_visible_rect().end.x,["task",rect])
 var audio = stage.get_node("SofiaAudio")
 var gun = stage.combat.gun
 gun.aiming = true
 stage.combat.aim_direction = Vector3.UP
 stage.update_camera(1)
 check(stage.vertical_bias>.9,"look up")
 stage.combat.aim_direction = Vector3.DOWN
 for i in 60: stage.update_camera(.016)
 check(stage.vertical_bias<-.9,"look down")
 p.relocate(s.holders.Q01.position+Vector3(-.6,-.105,-.23),false)
 stage.update_camera(1)
 for i in 36: await physics_frame
 check(p.is_on_floor(),"feet on road")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  var path = preload("res://tools/media_paths.gd").path("docs/field_20261217/convoy.png")
  print(path)
  var image = root.get_texture().get_image()
  image.resize(1280,720)
  image.save_png(path)
 check(stage.game_hud.extra.use.visible and "E" in stage.game_hud.extra.use.text,stage.game_hud.extra.use.text)
 check(s._nearest()=="O02","radio interaction")
 s._activate("O02")
 check(s.defense_active and s.collected.has("Q01") and s.signal_voice.playing,"alarm and defense")
 var face = stage.game_hud.extra.face
 face.say("Этот гудок собрал всю округу!",1)
 for i in 4: await process_frame
 check(face.marker.visible and face.timer>0,"speech cue")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  var line_image = root.get_texture().get_image()
  line_image.resize(1280,720)
  line_image.save_png(preload("res://tools/media_paths.gd").path("docs/field_20261217/line.png"))
 var enemy = s.threats.values()[0]
 enemy.take_projectile_hit(500,enemy.position+Vector3.UP*1.6,Vector3.LEFT)
 check(enemy.death_impulse.x< -5,"directional impulse")
 check(audio.textures.size()==6 and audio.textures.wood[0].data!=audio.textures.metal[0].data,"surface contacts")
 stage.ragdoll_settings.hit_push_enabled = false
 check(enemy.projectile_push(40,Vector3.RIGHT)==Vector3.ZERO,"impulse switch")
 audio.exertion = 0
 p.visual_mode = "run"
 for i in 600:
  audio.previous_position = p.global_position-Vector3.RIGHT*.04
  audio._physics_process(1.0/60)
  if i==59: check(audio.exertion<.15 and audio.exertion>.05,["first second",audio.exertion])
 check(audio.exertion>.48 and audio.exertion<.6,["ten seconds",audio.exertion])
 check(not audio.breath.playing,"ordinary run stays silent")
 p.slide_left = .6
 for i in 14: audio._physics_process(.016)
 var count = audio.breath_count
 check(audio.last_action=="slide" and audio.breath.stream==audio.BREATH[1],"slide accent")
 p.slide_left = 0
 p.visual_mode = "idle"
 for i in 12: audio._physics_process(.016)
 check(audio.breath_count==count and not audio.breath.playing,"no trailing slide accent")
 for i in 300: audio._physics_process(1.0/60)
 check(audio.exertion>.1 and audio.exertion<.25,["recovery",audio.exertion])
 audio.set_physics_process(false)
 var space = Node3D.new()
 stage.add_child(space)
 space.position = Vector3(0,40,0)
 audio.probe_left = 0
 audio.update_space(space,.25)
 check(audio.wet_target<.05,"open air")
 var ceiling := StaticBody3D.new()
 var shape := CollisionShape3D.new()
 shape.shape = BoxShape3D.new()
 shape.shape.size = Vector3(30,.2,3)
 ceiling.add_child(shape)
 ceiling.position.y = 3
 space.add_child(ceiling)
 await physics_frame
 audio.update_space(space,.26)
 check(audio.wet_target==0 and gun.audio.inspect_audio.bus=="Effects","open canopy and inspection stay dry")
 for side in [-1,1]:
  var wall = ceiling.duplicate()
  wall.position = Vector3(side*3,1,0)
  wall.rotation.z = PI/2
  space.add_child(wall)
 await physics_frame
 audio.update_space(space,.26)
 check(audio.wet_target>0 and audio.wet_target<.1,"small room")
 var body = s.threats.values()[1]
 body.set_current_health(0)
 for i in 145: await physics_frame
 var hip = body.get_node("ZombieVisual").ragdoll.bodies[0]
 p.relocate(hip.global_position,false)
 var key = s.loot.nearby(p)
 check(key.begins_with("body:"),["physical search",key])
 if key!="":
  var body_key:String = key.trim_prefix("body:")
  s.loot.pockets[body_key] = {"0":{"id":"watch"}}
  stage.pack.opened[key] = true
  stage.pack.open()
  stage.pack.transfer("pocket:"+body_key+":0")
  stage.pack.transfer("pocket:"+body_key+":0")
  stage.pack.close()
  check(s.snapshot().inventory.values()==[1] and s.loot.nearby(p)!=key,"one search")
 stage.update_camera(1)
 var bag = stage.pack
 stage.combat.loadout.debug_equip("stg44")
 gun.magazine = 9
 check(bag.store_primary() and gun.weapon_id=="m1911","store weapon")
 check(bag.store_item("kit") and bag.equip("kit") and bag.capacity()==16,"gear")
 var save = bag.snapshot()
 for i in 16: bag.store_item("watch")
 s.loot.pockets["full"]="scrap"
 s.loot.search("full")
 check(bag.used()==16 and not s.loot.searched.has("full"),"capacity")
 bag.restore(save)
 var event := InputEventKey.new()
 event.physical_keycode = KEY_I
 event.pressed = true
 p.relocate(s.holders.Q01.position+Vector3(-.6,-.105,-.23),false)
 for i in 38: await physics_frame
 root.push_input(event,true)
 for i in 78: await process_frame
 check(bag.visible and paused,"inventory key")
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  var shot = root.get_texture().get_image()
  shot.resize(1280,720)
  shot.save_png(preload("res://tools/media_paths.gd").path("docs/field_20261217/pack.png"))
 check(bag.equip("stg44") and gun.magazine==9,"equip ammo")
 bag.close()
 check(not paused and not stage.paused,"inventory close")
 s.progress = 8
 check(stage.save_checkpoint("Test"),"pack checkpoint")
 var hub = load("res://scenes/campaign/hub_3d.tscn").instantiate()
 hub.load_user_settings = false
 hub.checkpoint_path = stage.checkpoint_path
 root.add_child(hub)
 hub.start_campaign("mp40")
 check(hub.pack.gear=="kit" and hub.pack.items==bag.items and hub.combat.gun.magazine==9,"hub transfer")
 hub.queue_free()
 var mix = preload("res://scripts/ui/sound_mix.gd")
 for bus in mix.CHANNELS:
  mix.set_gain(bus,0)
  check(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)),bus)
  mix.set_gain(bus,1)
 check(audio.textures.wood[0].format==AudioStreamWAV.FORMAT_16_BITS,"PCM16")
 stage.queue_free()
 for i in 3: await process_frame
 print("FIELD failures=",failures)
 quit(1 if failures else 0)
