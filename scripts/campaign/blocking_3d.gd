extends "res://scripts/core/polygon_3d.gd"
const CHECKPOINTS := preload("res://scripts/campaign/checkpoints_3d.gd")
const CATALOG := preload("res://scripts/campaign/catalog.gd")
var checkpoint_path := CHECKPOINTS.SAVE_PATH
var request_checkpoint := false
var story: Node
var encounters := {}

func get_hud_gadgets() -> Variant:
 return story.inventory_hud() if is_instance_valid(story) and story.has_method("inventory_hud") else null

func campaign_controls_locked() -> bool:
 return is_instance_valid(story) and story.has_method("blocks_controls") and story.blocks_controls()

func update_camera(dt: float) -> void:
 if is_instance_valid(story) and story.get("departing")==true: return
 super.update_camera(dt)

func _input(event: InputEvent) -> void:
 if is_instance_valid(story) and story.get("departing")==true:
  get_viewport().set_input_as_handled()
  return
 super._input(event)

func _physics_process(_dt):
 if paused or player.health<=0: return
 var p=Vector2(player.position.x*geometry.U,760-player.position.y*geometry.U)
 if geometry.lethal_rect.has_point(p) or player.position.y<(760-geometry.bounds.end.y)/geometry.U-3:
  player.set_current_health(0)
func _ready():
 super._ready()
 for actor in combat.targets+combat.enemies: actor.queue_free()
 combat.targets.clear()
 combat.enemies.clear()
 if "encounters" in geometry:
  for encounter in geometry.encounters:
   var enemy := preload("res://scripts/core/zombie_3d.gd").new()
   enemy.tuning = combat.zombie_settings
   enemy.target = player
   enemy.position = geometry.point(encounter.position)+Vector3.UP*.02
   combat.add_child(enemy)
   combat.enemies.append(enemy)
   encounters[encounter.id] = enemy

func start_campaign(weapon: String) -> void:
 combat.configure_loadout(weapon)
 if geometry.map_id=="village":
  story = preload("res://scripts/campaign/village_story_3d.gd").new()
  add_child(story)
 elif geometry.map_id=="hub":
  story = preload("res://scripts/campaign/hub_services_3d.gd").new()
  add_child(story)
 death_menu.add_save_action(func(): save_checkpoint("Контрольная точка"),_can_save_checkpoint)
 if request_checkpoint:
  var save := CHECKPOINTS.read(checkpoint_path)
  if save.get("map")==geometry.map_id: restore_checkpoint(save.state)
 elif geometry.map_id in ["village","hub"]:
  if geometry.map_id=="hub":
   var previous := CHECKPOINTS.read(checkpoint_path)
   if previous.get("map")=="village" and previous.state.get("story") is Dictionary and previous.state.story.get("progress")==8:
    _restore_equipment(previous.state)
  save_checkpoint("Башня лесника" if geometry.map_id=="village" else "Вход в Хаб")

func _can_save_checkpoint() -> bool:
 if not player.is_on_floor() or player.get_up_left>0 or player.climbing or player.parkour.active or player.model.death_ragdoll.active: return false
 return not is_instance_valid(story) or not story.has_method("can_save") or story.can_save()

func save_checkpoint(title: String) -> bool:
 var feet: Vector3 = player.global_position
 var gun = combat.gun
 var state := {"title":title,"feet":[feet.x,feet.y,feet.z],"health":player.health,"med_delay":pack.med_delay_left,"med_cooldown":pack.med_cooldown_left,"healing":0.0 if player.field_action=="heal" else player.heal_preview,"grenades":player.grenades.count,
  "secondary":combat.loadout.secondary,"empty_slot":combat.loadout.empty_slot,"primary":combat.loadout.primary,"weapon":gun.weapon_id,"reserve":gun.reserve,"magazine":gun.magazine,"slots":combat.loadout.states,"crouched":player.crouching}
 var weapon_values := {}
 for key in CATALOG.WEAPONS[CATALOG.index_for(gun.weapon_id)].values:
  weapon_values[key] = gun.tuning.get(key)
 state["pack"] = pack.snapshot()
 state["weapon_values"] = weapon_values
 var defeated := []
 for id in encounters:
  if not is_instance_valid(encounters[id]) or encounters[id].health<=0: defeated.append(id)
 state["defeated"] = defeated
 state["discovered"] = map_panel.visited.keys()
 state["fog_cell_size"] = fog_of_war.cell_size
 var surveyed := []
 for tile: Vector2i in fog_of_war.explored:
  if surveyed.size()>=4096: break
  surveyed.append([tile.x,tile.y])
 state["fog_known"] = surveyed
 if is_instance_valid(story): state["story"] = story.snapshot()
 return CHECKPOINTS.write(checkpoint_path,geometry.map_id,state)==OK

func _restore_equipment(state: Dictionary) -> void:

 var primary: String = state.get("primary","m1911") if state.get("primary") is String else "m1911"
 if state.get("pack",{}).has("layout"): primary = state.get("weapon","m1911")
 if primary not in ["m1911","stg44","mp40","svt"]: primary = "m1911"
 combat.configure_loadout(primary)
 var secondary = state.get("secondary","m1911")
 if CATALOG.FEEDS.has(secondary): combat.loadout.secondary = secondary
 combat.loadout.empty_slot = 2 if state.get("empty_slot")==2 else 1
 if state.get("weapon")==secondary and primary!=secondary: combat.loadout._switch_to(secondary)
 var gun = combat.gun
 # Checkpoints own ammunition and feed state. Tuning belongs to the developer profile.
 gun.reserve = clampi(_checkpoint_number(state,"reserve",gun.reserve),0,10000)
 gun.magazine = clampi(_checkpoint_number(state,"magazine",gun.magazine),0,gun.tuning.magazine_capacity)
 for id in ["stg44","mp40","svt","m1911"]:
  var slots: Variant = state.get("slots")
  if not slots is Dictionary or not slots.get(id) is Dictionary: continue
  var slot: Dictionary = slots[id]
  var values:Dictionary = gun.tuning.models[id].duplicate()
  var capacity: int = values.get("magazine_capacity",CATALOG.WEAPONS[CATALOG.index_for(id)].values.magazine_capacity)
  combat.loadout.states[id] = {"mag":clampi(_checkpoint_number(slot,"mag",0),0,capacity),"reserve":clampi(_checkpoint_number(slot,"reserve",0),0,10000),"cooldown":0.0,"values":values}
 if state.get("pack") is Dictionary: pack.restore(state.pack)

func restore_checkpoint(state: Dictionary) -> void:
 var feet: Array = state.feet
 var position_3d := Vector3(feet[0],feet[1],0)
 var map_point := Vector2(position_3d.x*geometry.U,760-position_3d.y*geometry.U)
 if not geometry.bounds.grow(5).has_point(map_point): return
 player.global_position = position_3d+Vector3.UP*.015
 _restore_equipment(state)
 player.restore_crouch(state.get("crouched",false)==true)
 player.velocity = Vector3.ZERO
 player.set_current_health(clampf(_checkpoint_number(state,"health",player.maximum_health()),1,player.maximum_health()))
 pack.med_delay_left = clampf(_checkpoint_number(state,"med_delay",0),0,10)
 pack.med_cooldown_left = clampf(_checkpoint_number(state,"med_cooldown",0),0,60)
 player.heal_preview = clampf(_checkpoint_number(state,"healing",0),0,player.maximum_health()-player.health)
 player.grenades.count = clampi(_checkpoint_number(state,"grenades",0),0,100)
 if is_instance_valid(story) and state.get("story") is Dictionary: story.restore(state.story)
 if state.get("defeated") is Array:
  for id in state.defeated:
   if not encounters.has(id): continue
   combat.enemies.erase(encounters[id])
   encounters[id].queue_free()
   encounters.erase(id)
 if state.get("discovered") is Array:
  for chunk in state.discovered:
   if (chunk is float or chunk is int) and is_finite(chunk) and absf(chunk)<5000: map_panel.discover(int(chunk))
 if state.get("fog_known") is Array and is_equal_approx(_checkpoint_number(state,"fog_cell_size",0),fog_of_war.cell_size):
  for tile in state.fog_known:
   if not tile is Array or tile.size()!=2 or not tile.all(func(v): return (v is int or v is float) and is_finite(v) and absf(v)<100000): continue
   var key := Vector2i(tile[0],tile[1])
   if fog_of_war.cells.has(key): fog_of_war.explored[key] = true
 update_camera(1.0)

func _checkpoint_number(state: Dictionary,key: String,fallback: float) -> float:
 var value: Variant = state.get(key)
 return float(value) if (value is float or value is int) and is_finite(value) else fallback

func _weapon_values(id: String,saved: Variant) -> Dictionary:
 if not saved is Dictionary: return {}
 var defaults: Dictionary = CATALOG.WEAPONS[CATALOG.index_for(id)].values
 var values := {}
 for key in defaults:
  values[key] = _checkpoint_number(saved,key,defaults[key])
 var tuning := CoreShootingSettings.new()
 tuning.apply_values(values)
 for key in values: values[key] = tuning.get(key)
 return values
