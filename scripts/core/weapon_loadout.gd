extends Node
# Shared two-slot loadout; gameplay controllers retain ownership of shots/reloads.
var gun: Node
var equip_weapon: Callable
var blocked: Callable
var primary := "stg44"
var empty_slot := 1
var secondary := "m1911"
var active := ""
var states := {}
var copies := {}
var unarmed := false
signal equipped

func remember() -> void:
 if active=="" or not "weapon_id" in gun: return
 var model:String = gun.weapon_id
 copies[active] = {"feed":gun.reload_state(),"id":model,"mag":gun.magazine,"condition":gun.condition.get(model,48.0),"known":not gun.unknown.has(model),"jam":gun.jams.get(model,false),"cooldown":gun.cooldown}

func apply_copy(key:String) -> void:
 var model := key.get_slice("#",0)
 if copies.has(key):
  var data:Dictionary = copies[key]
  gun.magazine = int(data.mag)
  gun.restore_reload(data.get("feed",{}))
  gun.condition[model] = data.condition
  gun.jams[model] = data.get("jam",false)
  if data.known: gun.unknown.erase(model)
  else: gun.unknown[model] = true
  gun.cooldown = data.get("cooldown",0.0)

func disarm() -> void:
 remember()
 gun.cancel_reload()
 active = ""
 primary = ""
 secondary = ""
 unarmed = true
 gun.unarmed = true
 gun.magazine = 0
 gun.firing = false
 gun.aiming = false
 equipped.emit()
func configure(controller: Node,equipper: Callable,selected: String,blocker: Callable,secondary_id := "m1911") -> void:
 gun=controller
 equip_weapon=equipper
 blocked=blocker
 empty_slot=1
 secondary=secondary_id
 primary=selected
 active=selected
 states.clear()
 copies.clear()
 unarmed = false
 if "weapon_id" in gun: gun.unarmed = false
func switch_slot(slot: int) -> void:
 if get_tree().paused or (blocked.is_valid() and blocked.call()): return
 if primary==secondary and slot==empty_slot: return
 var wanted := primary if slot==1 else secondary
 _switch_to(wanted)
func debug_equip(wanted: String) -> void:
 if wanted!=secondary: primary = wanted
 _switch_to(wanted)
func _switch_to(wanted: String) -> void:
 if wanted==active or wanted=="": return
 var native := "weapon_id" in gun
 if native:
  remember()
  var model:String = gun.weapon_id
  var next := wanted.get_slice("#",0)
  # A second copy can be selected before the starting sidearm was ever drawn.
  if next!=wanted and not copies.has(next) and next in [primary,secondary]:
   var values = preload("res://scripts/campaign/catalog.gd")
   var mag:int = states.get(next,{}).get("mag",values.WEAPONS[values.index_for(next)].values.magazine_capacity)
   copies[next] = {"id":next,"mag":mag,"condition":gun.condition.get(next,48.0),"known":not gun.unknown.has(next),"jam":gun.jams.get(next,false)}
  gun.cancel_reload()
  var params := {}
  var catalog = preload("res://scripts/campaign/catalog.gd")
  for key in catalog.WEAPONS[catalog.index_for(model)].values: params[key]=gun.tuning.get(key)
  states[model]={"mag":gun.magazine,"reserve":gun.reserve,"cooldown":gun.cooldown,"values":params}
  unarmed = false
  gun.unarmed = false
  equip_weapon.call(next)
  if states.has(next):
   gun.reserve=int(states[next].reserve)
   gun.magazine=int(states[next].mag)
   gun.cooldown=states[next].cooldown
  active=wanted
  apply_copy(wanted)
  equipped.emit()
  return
 var mag_key := "magazine" if native else "magazine_ammo"
 var reserve_key := "reserve" if native else "reserve_ammo"
 gun.cancel_reload()
 var values := {}
 for key in preload("res://scripts/campaign/catalog.gd").WEAPONS[preload("res://scripts/campaign/catalog.gd").index_for(active)].values:
  values[key]=gun.tuning.get(key)
 states[active]={"mag":gun.get(mag_key),"reserve":gun.get(reserve_key),"cooldown":gun.cooldown,"values":values}
 equip_weapon.call(wanted)
 if states.has(wanted):
  gun.tuning.apply_values(states[wanted].values)
  gun.set(mag_key,states[wanted].mag)
  gun.set(reserve_key,states[wanted].reserve)
  gun.cooldown=states[wanted].cooldown
 active=wanted
func _unhandled_input(event: InputEvent) -> void:
 if not event.is_pressed() or event.is_echo(): return
 var focus := get_viewport().gui_get_focus_owner()
 if focus is LineEdit or focus is TextEdit: return
 if event.is_action_pressed("core_slot_primary"): switch_slot(1)
 elif event.is_action_pressed("core_slot_secondary"): switch_slot(2)
