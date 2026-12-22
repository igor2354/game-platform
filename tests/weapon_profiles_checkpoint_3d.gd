extends SceneTree
var failures := 0
var folder := ProjectSettings.globalize_path("res://.godot/weapon_check_%d"%OS.get_process_id())

func _initialize():
 run.call_deferred()

func check(ok:bool,label:String):
 if not ok:
  failures+=1
  push_error("FAIL "+label)
 else: print("PASS ",label)

func make_stage(path:String,reading:bool):
 var stage=load(path).instantiate()
 stage.load_user_settings=reading
 for key in ["settings_path","shooting_settings_path","camera_settings_path","zombie_settings_path","ragdoll_settings_path","anatomical_settings_path","bullet_time_settings_path"]:
  stage.set(key,folder.path_join(key+".cfg"))
 if "checkpoint_path" in stage: stage.checkpoint_path=folder.path_join("save.json")
 root.add_child(stage)
 return stage

func run():
 DirAccess.make_dir_recursive_absolute(folder)
 var stage=make_stage("res://scenes/core/polygon_3d.tscn",false)
 var ui=stage.developer.developer_mode
 var editor=stage.combat.overlay
 var names=[]
 var flag=not stage.anatomical_settings.dismemberment_enabled
 stage.anatomical_settings.dismemberment_enabled=flag
 stage.anatomical_settings.arm_detach_damage=840
 stage.bullet_time.resource_max=6
 ui.debug_toggle.button_pressed=true
 check(ui.weapon_tabs.has_node("Повреждения 3D/Импакт") and not editor.tabs.has_node("Импакт"),"impact moved")
 for i in editor.weapon_tabs.tab_count:
  editor.weapon_tabs.current_tab=i
  names.append(editor.selected_model())
  editor._change_value(1200+i*100,"bullet_speed")
  editor._change_value(30+i*5,"damage")
  editor._change_value(1.0+i*.25,"jam_multiplier")
  check(stage.combat.gun.weapon_id=="stg44","edit without equip")
 editor._change_value(15,"flesh_count")
 ui.save_all()
 var profiles=stage.developer._resources()
 var expected={}
 for id in profiles: expected[id]=profiles[id].as_dictionary()
 stage.queue_free()
 await process_frame
 stage=make_stage("res://scenes/campaign/village_3d.tscn",true)
 stage.start_campaign("stg44")
 stage.combat.loadout.debug_equip("stg44")
 check(stage.anatomical_settings.dismemberment_enabled==flag and stage.anatomical_settings.arm_detach_damage==840,"anatomy saved")
 check(stage.bullet_time.resource_max==6,"time saved")
 check(stage.developer.developer_mode.debug_toggle.button_pressed,"debug zones saved")
 var actual=stage.developer._resources()
 for key in actual:
  var values=actual[key].as_dictionary()
  var diff=[]
  for field in expected[key]:
   if values.get(field)!=expected[key][field]: diff.append(field)
  check(diff.is_empty(),key+" "+str(diff))
 var gun=stage.combat.gun
 for i in names.size():
  var id=names[i]
  stage.combat.loadout.debug_equip(id)
  check(gun.tuning.bullet_speed==1200+i*100 and gun.tuning.damage==30+i*5 and gun.tuning.jam_multiplier==1.0+i*.25 and gun.tuning.flesh_count==15,id+" profile")
  for mode in [0,1]:
   gun.tuning.fire_mode=mode
   stage.game_hud._process(.01)
   check(stage.game_hud.texts.weapon.text.contains("АВТ" if mode==0 else "ОДН"),id+" HUD "+str(mode))
  gun.magazine=0
  gun.reserve=6
  gun.jams.clear()
  check(gun.begin_reload(),id+" begin")
  gun._physics_process(gun.reload_duration_active*.75)
  gun.cancel_reload()
  check(gun.needs_action and gun.reserve==0 and gun.magazine==6 and not gun.fire(Vector3.ZERO,Vector3.RIGHT),id+" bolt pending")
  stage.combat.loadout.debug_equip("mp40" if id!="mp40" else "svt")
  stage.combat.loadout.debug_equip(id)
  check(gun.needs_action and gun.begin_reload() and gun.reload_left<gun.reload_duration_active*.31,id+" resume bolt")
  gun._physics_process(5)
  check(not gun.needs_action and gun.magazine==6 and gun.reserve==0,id+" ready")
 gun.magazine=4
 gun.reserve=12
 check(gun.begin_reload(),"partial reload")
 gun._physics_process(gun.reload_duration_active*.50)
 gun.cancel_reload()
 stage.save_checkpoint("reload")
 var saved=stage.CHECKPOINTS.read(stage.checkpoint_path)
 stage._restore_equipment(saved.state)
 check(gun.magazine_detached and gun.retained==3 and gun.magazine==1,"restore retained magazine")
 check(gun.begin_reload(),"resume ordinary")
 gun._physics_process(5)
 check(gun.magazine+gun.reserve==16 and gun.retained==0,"ordinary conservation")
 stage.queue_free()
 await process_frame
 print("PROFILES failures=",failures)
 quit(int(failures>0))