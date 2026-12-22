extends CanvasLayer

const CATALOG = preload("res://scripts/campaign/catalog.gd")
const GOODS = preload("res://scripts/campaign/field_loot_3d.gd").GOODS
const STACK := 60
const LIMIT := 12
var items := {}
var layout = preload("res://scripts/core/pack_layout_3d.gd").new()
var next_copy := 0
var acquired := ""
var practice := {}
var readings := {}
var opened := {}
var gear := ""
var medicine := []
var med_delay_left := 0.0
var med_cooldown_left := 0.0

func dose(grade:int) -> float:
 return stage.player.tuning.get("med_hp_"+str(grade))

const MED_NAMES := ["Походная","Полевая","Улучшенная","Госпитальная"]

func med_grade(source:String) -> int:
 if ground.has(source): return int(ground[source].grade)
 if source=="": return int(medicine.front()) if not medicine.is_empty() else 1
 return {"M01":1,"M02":0,"M03":2,"M04":3}.get(source,1)

var stage
var message := ""
var ground := {}
var serial := 0
var found := {"id":"stg44","mag":30,"known":false,"condition":30.0,"bonus":60}

func capacity() -> int:
 return LIMIT+(4 if gear=="kit" else 0)

func defaults(id:String) -> Dictionary:
 var base := model(id)
 var gun = stage.combat.gun
 if base==gun.weapon_id: return {"magazine_capacity":gun.tuning.magazine_capacity,"starting_reserve":gun.tuning.starting_reserve}
 return gun.tuning.models.get(base,CATALOG.WEAPONS[CATALOG.index_for(base)].values)

func model(id:String) -> String:
 return id.get_slice("#",0)

func gun_key(id:String) -> bool:
 return CATALOG.FEEDS.has(model(id))

func fresh(id:String) -> String:
 if id not in [slot_id(1),slot_id(2)] and not items.has(id): return id
 next_copy += 1
 return id+"#"+str(next_copy)

func title(id:String) -> String:
 id = model(id)
 if GOODS.has(id): return GOODS[id][0]
 return CATALOG.WEAPONS[CATALOG.index_for(id)].name

func rounds(id:String,field:String) -> int:
 var gun = stage.combat.gun
 if field=="reserve": id = model(id)
 elif id==stage.combat.loadout.active: return gun.magazine
 elif stage.combat.loadout.copies.has(id): return int(stage.combat.loadout.copies[id].mag)
 if gun.weapon_id==id: return gun.magazine if field=="mag" else gun.reserve
 var slots = stage.combat.loadout
 if slots.states.has(id): return int(slots.states[id][field])
 if field=="reserve" and id not in [slots.primary,slots.secondary]: return 0
 return defaults(id).magazine_capacity if field=="mag" else defaults(id).starting_reserve

func change(id:String,field:String,value:int) -> void:
 var gun = stage.combat.gun
 if field=="mag":
  if id==stage.combat.loadout.active:
   gun.restore_reload({})
   gun.magazine = value
  else:
   var data := weapon_data(id,"")
   data.erase("feed")
   data.mag = value
   stage.combat.loadout.copies[id] = data
  return
 id = model(id)
 if gun.weapon_id==id:
  gun.reserve = value
  return
 var slots = stage.combat.loadout
 if not slots.states.has(id):
  slots.states[id] = {"mag":rounds(id,"mag"),"reserve":rounds(id,"reserve"),"cooldown":0.0,"values":{}}
 slots.states[id][field] = value

# Only opened ammunition is projected into the shooting controller.
var sealed := {}
var box_serial := 0
var finds := {}
const AMMO_FORMS := {"A01":"clip","A02":"single","A03":"box","A04":"box","A05":"clip","A06":"single","A07":"box","A08":"clip"}
const BOX_SIZE := {"m1911":20,"mp40":32,"stg44":30,"svt":20}

func ammo_find(source:String) -> Dictionary:
 if ground.has(source): return ground[source]
 if source.begins_with("body:"): return {"id":stage.body_loot.contents(source.trim_prefix("body:")).get_slice(":",1),"rounds":6}
 if not finds.has(source):
  var id:String = stage.combat.gun.weapon_id
  var equipped := []
  for slot in [slot_id(1),slot_id(2)]:
   if gun_key(slot) and model(slot) not in equipped: equipped.append(model(slot))
  var other := CATALOG.FEEDS.keys().filter(func(k): return k not in equipped)
  if equipped.is_empty() or randf()*100>=stage.combat.zombie_settings.equipped_ammo: id = other.pick_random()
  else: id = equipped.pick_random()
  var form:String = AMMO_FORMS.get(source,"clip")
  var n:int = 1 if form=="single" else BOX_SIZE[id] if form=="box" else defaults(id).magazine_capacity
  finds[source] = {"id":id,"rounds":n,"sealed":form=="box","magazine":form=="clip"}
 return finds[source]

func ammo_symbol(data:Dictionary) -> String:
 var form := "box" if data.get("sealed",false) else "clip" if data.get("magazine",false) else "loose"
 return "ammo:"+str(data.id)+":"+form

func keep_box(id:String,n:int) -> bool:
 if used()>=capacity() or n<1 or n>STACK: return false
 box_serial += 1
 sealed["ammo:"+id+":box:"+str(box_serial)] = n
 return true

func open_box(key:String) -> bool:
 if not sealed.has(key): return false
 var id := key.get_slice(":",1)
 var n := int(sealed[key])
 if used()>capacity() and room(id)<n: return false
 sealed.erase(key)
 change(id,"reserve",rounds(id,"reserve")+n)
 return true

func used() -> int:
 var total := sealed.size()
 for key in items: total += layout.span(key)*int(items[key])
 for id in CATALOG.FEEDS: total += ceili(rounds(id,"reserve")/float(STACK))
 return total

func entries() -> Array:
 var result := sealed.keys()
 for id in items:
  for i in int(items[id]): result.append(id if gun_key(id) else id+":"+str(i))
 for id in CATALOG.FEEDS:
  for i in ceili(rounds(id,"reserve")/float(STACK)): result.append("ammo:"+id+":"+str(i))
 return result

func stack_size(key:String) -> int:
 if sealed.has(key): return int(sealed[key])
 return mini(STACK,rounds(key.get_slice(":",1),"reserve")-int(key.get_slice(":",2))*STACK)

func room(id:String) -> int:
 return maxi(0,capacity()-used())*STACK+posmod(-rounds(id,"reserve"),STACK)

func add_rounds(id:String,n:int) -> int:
 var amount := mini(room(id),n)
 if amount>0: change(id,"reserve",rounds(id,"reserve")+amount)
 return amount

func store_item(id:String) -> bool:
 if used()+layout.span(id)>capacity() or (not GOODS.has(id) and not gun_key(id)): return false
 if gun_key(id) and items.has(id): id = fresh(model(id))
 items[id] = int(items.get(id,0))+1
 return true

func remove_one(id:String) -> void:
 items[id] -= 1
 if items[id]<=0: items.erase(id)

func store_primary() -> bool:
 return unequip(1,false)

func unequip(index:int,to_ground:bool) -> bool:
 var id := slot_id(index)
 if id=="": return false
 var slots = stage.combat.loadout
 var other := slot_id(3-index)
 if to_ground: place_drop(weapon_data(id,"").duplicate(),stage.player.global_position+Vector3.UP*.15)
 elif not store_item(id): return false
 if other=="": slots.disarm()
 else:
  slots._switch_to(other)
  slots.primary = other
  slots.secondary = other
  slots.empty_slot = index
 if to_ground: slots.copies.erase(id)
 return true

func equip(id:String) -> bool:
 if not items.has(id): return false
 if id=="kit" and gear=="":
  remove_one(id)
  gear = id
  return true
 if GOODS.has(id): return false
 return assign_weapon(id,"",1,false)

func weapon_data(id:String,source:String) -> Dictionary:
 if source=="W01": return found
 if source!="": return ground[source]
 var gun = stage.combat.gun
 var slots = stage.combat.loadout
 if id!=slots.active and slots.copies.has(id): return slots.copies[id]
 var base := model(id)
 return {"feed":gun.reload_state() if id==slots.active else {},"id":base,"mag":rounds(id,"mag"),"known":not gun.unknown.has(base),"condition":gun.condition.get(base,48.0),"jam":gun.jams.get(base,false)}

func write_mag(id:String,source:String,n:int) -> void:
 if source!="":
  var data := weapon_data(id,source)
  data.erase("feed")
  data.mag = n
  data.known = true
 else:
  change(id,"mag",n)
  reveal(id,"")

func reveal(id:String,source:String) -> void:
 if source!="": weapon_data(id,source).known = true
 elif id==stage.combat.loadout.active: stage.combat.gun.unknown.erase(model(id))
 else:
  var data := weapon_data(id,"")
  data.known = true
  stage.combat.loadout.copies[id] = data

func add_ground(body:Node3D,data:Dictionary) -> void:
 serial += 1
 var key := "drop:"+str(serial)
 data.node = body
 ground[key] = data
 body.tree_exiting.connect(retire.bind(key,body),CONNECT_ONE_SHOT)

# Nearby nodes only. Distant items are records indexed by the horizontal map cell.
const CELL := 16.0
const OBJECTS := ["knife","tools","kit","watch","scrap","med","grenade","radio","part"]
var sleeping := {}
var other_maps := {}
var stream_left := 0.0
var previous_cell := -999999
var absent := {}

func record(data:Dictionary) -> Dictionary:
 var copy := data.duplicate()
 var p:Vector3 = copy.node.global_position
 if not copy.node is RigidBody3D: copy.tilt = copy.node.rotation.z
 copy.erase("node")
 copy.at = [p.x,p.y,p.z]
 return copy

func archive(drop:Dictionary) -> void:
 var cell := floori(drop.at[0]/CELL)
 if not sleeping.has(cell): sleeping[cell] = []
 sleeping[cell].append(drop)

func retire(key:String,body:Node3D) -> void:
 if not ground.has(key) or not stage.is_inside_tree() or not body.is_inside_tree(): return
 archive(record(ground[key]))
 ground.erase(key)
 previous_cell = -999999

func spawn_record(drop:Dictionary) -> void:
 var at: Array = drop.at
 var data := drop.duplicate()
 data.erase("at")
 if data.has("rounds"): data.rounds = int(data.rounds)
 var saved := Vector3(at[0],at[1],at[2])
 if data.has("tilt"):
  place_drop(data,saved)
 else: place_drop(data,Vector3(at[0],at[1]+.1,0))

func update_drops(dt:float) -> void:
 stream_left -= dt
 if stream_left>0: return
 stream_left = .25
 var pos:Vector3 = stage.player.global_position
 var cell := floori(pos.x/CELL)
 for key in ground.keys():
  if pocket_views.has(key): continue
  var data:Dictionary = ground[key]
  if absf(data.node.global_position.x-pos.x)>CELL*2:
   archive(record(data))
   consume_ground(key)
 if cell==previous_cell: return
 previous_cell = cell
 for i in range(cell-1,cell+2):
  if not sleeping.has(i): continue
  for drop in sleeping[i]: spawn_record(drop)
  sleeping.erase(i)

func object_name(id:String) -> String:
 if GOODS.has(id): return title(id)
 return {"med":"Аптечка","grenade":"Граната","radio":"Рация","part":"Деталь двигателя"}.get(id,id)

func put_down(key:String) -> void:
 var data := {}
 var id := key.get_slice(":",0)
 if sealed.has(key):
  data = {"id":key.get_slice(":",1),"rounds":int(sealed[key]),"sealed":true}
  sealed.erase(key)
 elif id=="ammo" and key in entries():
  var base := key.get_slice(":",1)
  var n := stack_size(key)
  change(base,"reserve",rounds(base,"reserve")-n)
  data = {"id":base,"rounds":n}
 elif items.has(id) and key in entries():
  data = weapon_data(id,"").duplicate() if gun_key(id) else {"id":id}
  remove_one(id)
  if gun_key(id): stage.combat.loadout.copies.erase(id)
 elif key=="med" and not medicine.is_empty():
  data = {"id":key,"grade":medicine.pop_front()}
 elif key=="grenade" and stage.player.grenades.count>0:
  stage.player.grenades.count -= 1
  data = {"id":key}
 elif key=="kit" and gear=="kit" and used()<=LIMIT:
  gear = ""
  data = {"id":"kit"}
 elif key in ["radio","part"] and not absent.has(key):
  var mission = stage.get("story")
  if not is_instance_valid(mission) or not mission.has_method("carries") or not mission.carries(key): return
  absent[key] = true
  data = {"id":key}
 if data.is_empty(): return
 place_drop(data,stage.player.global_position+Vector3.UP*.15)

func recover_object(key:String) -> bool:
 var data:Dictionary = ground[key]
 match data.id:
  "med": medicine.append(int(data.grade))
  "grenade": stage.player.grenades.count += 1
  "radio","part": absent.erase(data.id)
  _:
   if not store_item(data.id): return false
 consume_ground(key)
 return true

func track_drop(body:Node3D,id:String,n:int) -> void:
 add_ground(body,{"id":id,"rounds":n,"magazine":true})

func place_drop(data:Dictionary,at:Vector3) -> void:
 var holder := Node3D.new()
 stage.add_child(holder)
 holder.global_position = at
 if data.id in OBJECTS:
  var builder = preload("res://scripts/campaign/field_loot_3d.gd").new()
  var kind := "story" if data.id in ["radio","part"] else "med" if data.id=="med" else "goods"
  builder.build(null,{"id":"Q01" if data.id=="radio" else data.id},kind,holder)
 elif data.has("rounds"):
  var block := MeshInstance3D.new()
  var box := BoxMesh.new()
  box.size = Vector3(.17,.09,.115) if data.get("sealed",false) else Vector3(.16,.045,.08)
  block.mesh = box
  var mat := StandardMaterial3D.new()
  mat.albedo_color = Color("434449") if data.get("magazine",false) else Color("af8747")
  block.material_override = mat
  holder.add_child(block)
 else:
  var model:Node3D = stage.combat.get({"stg44":"stg_model","m1911":"pistol_model","mp40":"mp40_model","svt":"svt_model"}[data.id])
  var asset:Node3D = load(model.scene_file_path).instantiate()
  holder.add_child(asset)
  asset.basis = Basis(Vector3.RIGHT,PI*.48)*model.basis
 if data.has("tilt"):
  holder.rotation.z = data.tilt
  data.erase("tilt")
 else: preload("res://scripts/campaign/field_loot_3d.gd").new().ground(holder)
 if not holder.visible:
  holder.show()
  holder.global_position = stage.player.global_position+Vector3.UP*.06
 add_ground(holder,data)

func near_drops() -> Array:
 var result := []
 for key in ground:
  if pocket_views.has(key): continue
  var body:Node3D = ground[key].node
  if body.global_position.distance_squared_to(stage.player.global_position)<1.12: result.append(key)
 return result

func closest_ammo() -> String:
 var best := ""
 var score := INF
 for key in near_drops():
  if not ground[key].has("rounds") or ground[key].get("sealed",false): continue
  var dist:float = ground[key].node.global_position.distance_squared_to(stage.player.global_position)
  if dist<score:
   best = key
   score = dist
 return best

func drop_name(data:Dictionary) -> String:
 var form := "Пачка" if data.get("sealed",false) else "Магазин" if data.get("magazine",false) else "Патроны"
 return "%s %s × %d"%[form,CATALOG.FEEDS[data.id].ammo,data.rounds]

func other_body() -> String:
 # Mission interactions arbitrate doors, plot objects and bodies in Village.
 var story = stage.get("story")
 if is_instance_valid(story) and story.get("loot")==stage.body_loot: return ""
 if not stage.doors_3d.nearest().is_empty(): return ""
 return stage.body_loot.nearby(stage.player)

func pickup_hint() -> String:
 var key := closest_ammo()
 if key=="":
  for drop in near_drops():
   var id:String = ground[drop].id
   if ground[drop].get("sealed",false): return "Осмотреть · "+drop_name(ground[drop])
   return "Осмотреть · "+(object_name(id) if id in OBJECTS else title(id))
  return "Обыскать тело" if other_body()!="" else ""
 return ("Рюкзак полон · " if room(ground[key].id)==0 else "Взять · ")+drop_name(ground[key])

# Pocket entries share the item commands, but never own the corpse physics node.
var pocket_views := {}
func release_pockets() -> void:
 for key in pocket_views:
  var entry:Dictionary = ground[key]
  entry.erase("node")
  stage.body_loot.pockets[pocket_views[key]][key.get_slice(":",2)] = entry
  ground.erase(key)
 pocket_views.clear()

func expose_pockets(ids:Array) -> Array:
 if not visible: return ids
 var expanded := []
 for id in ids:
  if not id.begins_with("body:") or not opened.has(id):
   expanded.append(id)
   continue
  var owner_key:String = id.trim_prefix("body:")
  var loot = stage.body_loot
  var slots = loot.contents(owner_key)
  if not slots is Dictionary:
   expanded.append(id)
   continue
  for index in slots:
   var key := "pocket:"+owner_key+":"+str(index)
   if not ground.has(key):
    var data:Dictionary = slots[index].duplicate()
    data.node = loot.bodies[owner_key].get_node("ZombieVisual").ragdoll.bodies[0]
    ground[key] = data
    pocket_views[key] = owner_key
   expanded.append(key)
 return expanded

func consume_ground(key:String) -> void:
 if pocket_views.has(key):
  var loot = stage.body_loot
  var body:String = pocket_views[key]
  loot.pockets[body].erase(key.get_slice(":",2))
  if loot.pockets[body].is_empty(): loot.searched[body] = true
  pocket_views.erase(key)
  ground.erase(key)
  return
 var node:Node3D = ground[key].node
 ground.erase(key)
 node.queue_free()

func take_rounds(key:String) -> void:
 var data:Dictionary = ground[key]
 if data.get("sealed",false):
  if keep_box(data.id,int(data.rounds)): consume_ground(key)
  else: message = "Освободите ячейку под пачку"
  return
 data.rounds -= add_rounds(data.id,data.rounds)
 if data.rounds==0: consume_ground(key)
 else: message = "Рюкзак полон · остаток на земле"

func unload(id:String,source:String) -> void:
 var data := weapon_data(id,source)
 var n := int(data.mag)+int(data.get("feed",{}).get("held",0))
 if n==0:
  message = "Оружие пусто"
 elif source!="":
  var body:Node3D = stage.story.holders.W01 if source=="W01" else data.node
  place_drop({"id":id,"rounds":n,"unloaded":true},Vector3(body.global_position.x,body.global_position.y+.16,0))
 elif room(id)<n:
  message = "Для разрядки освободите ячейку"
  return
 else: add_rounds(id,n)
 write_mag(id,source,0)

func fill(id:String,source:String) -> void:
 var item := weapon_data(id,source)
 if int(item.mag)>0 or item.get("feed",{}).get("held",0)>0: return
 var cap:int = defaults(id).magazine_capacity
 var n := mini(cap,rounds(id,"reserve"))
 if n==0: return
 change(id,"reserve",rounds(id,"reserve")-n)
 write_mag(id,source,n)

func slot_id(index:int) -> String:
 var slots = stage.combat.loadout
 if slots.primary==slots.secondary and index==slots.empty_slot: return ""
 return slots.primary if index==1 else slots.secondary

func loose_for(id:String) -> Array:
 var keys := []
 for key in near_drops():
  if ground[key].id==id and ground[key].get("unloaded",false): keys.append(key)
 return keys

func take_weapon(source:String,to_bag:bool,reserved:=0) -> bool:
 var data := weapon_data("",source)
 var id:String = data.id
 acquired = fresh(id)
 if to_bag and not store_item(acquired): return false
 var record := data.duplicate()
 record.erase("node")
 record.erase("at")
 stage.combat.loadout.copies[acquired] = record
 if not stage.combat.loadout.states.has(id) and stage.combat.gun.weapon_id!=id:
  change(id,"reserve",rounds(id,"reserve"))
 if source=="W01":
  var story = stage.story
  var extra := int(data.bonus)
  extra -= add_rounds(id,mini(extra,maxi(0,room(id)-reserved*STACK)))
  if extra>0: place_drop({"id":id,"rounds":extra},story.holders.W01.global_position)
  story.collected.W01 = true
  story.progress = maxi(story.progress,2)
  story._refresh()
  if not story.defense_active: stage.save_checkpoint.call_deferred(story.TASKS[story.progress])
 else: consume_ground(source)
 return true

func assign_weapon(id:String,source:String,index:int,confirmed:bool) -> bool:
 var slots = stage.combat.loadout
 var old := slot_id(index)
 var other := slot_id(3-index)
 if source=="" and id==old:
  slots._switch_to(id)
  return true
 if source=="" and id==other: other = old
 else:
  var drop:bool = source!="" and old!="" and used()+layout.span(old)>capacity()
  if drop and not confirmed: return false
  if source!="":
   if not take_weapon(source,false,layout.span(old) if old!="" and not drop else 0): return false
   id = acquired
  elif items.has(id):
   if old!="" and used()-layout.span(id)+layout.span(old)>capacity():
    message = "Освободите место для "+title(old)
    return false
   remove_one(id)
  else: return false
  if old!="":
   if drop:
    place_drop(weapon_data(old,"").duplicate(),stage.player.global_position+Vector3.UP*.2)

   else: items[old] = 1
 slots.primary = id if index==1 or other=="" else other
 slots.secondary = id if index==2 or other=="" else other
 slots.empty_slot = 3-index if other=="" else 1
 slots._switch_to(id)
 return true

func save_layout() -> Dictionary:
 var slots = stage.combat.loadout
 slots.remember()
 return {"sealed":sealed.duplicate(),"box_serial":box_serial,"finds":finds.duplicate(true),"meds":medicine.duplicate(),"experience":stage.player.medic_experience,"cells":layout.cells.duplicate(),"vertical":layout.vertical.duplicate(),"copies":slots.copies.duplicate(true),"next":next_copy,"one":slot_id(1),"two":slot_id(2),"active":slots.active,"practice":practice.duplicate(),"readings":readings.duplicate(),"opened":opened.keys(),"map":stage.geometry.get("map_id")}

func load_layout(data:Dictionary) -> void:
 var slots = stage.combat.loadout
 sealed = data.get("sealed",{}).duplicate()
 box_serial = int(data.get("box_serial",0))
 finds = data.get("finds",{}).duplicate(true) if data.get("map")==stage.geometry.get("map_id") else {}
 medicine = data.get("meds",[]).duplicate()
 stage.player.medic_experience = int(data.get("experience",0))
 next_copy = int(data.next)
 layout.cells = data.cells.duplicate()
 layout.vertical = data.vertical.duplicate()
 practice = data.practice.duplicate()
 readings = data.readings.duplicate()
 opened.clear()
 if data.get("map")==stage.geometry.get("map_id"):
  for key in data.get("opened",[]): opened[key] = true
 slots.copies = data.copies.duplicate(true)
 var one:String = data.one
 var two:String = data.two
 if one=="" and two=="":
  slots.active = ""
  slots.disarm()
  return
 slots.primary = one if one!="" else two
 slots.secondary = two if two!="" else one
 slots.empty_slot = 2 if two=="" else 1
 slots.active = data.active
 slots.unarmed = false
 stage.combat.gun.unarmed = false
 slots.apply_copy(slots.active)

func world_state() -> Dictionary:
 var drops := []
 for key in ground:
  if not pocket_views.has(key): drops.append(record(ground[key]))
 for bucket in sleeping.values(): drops.append_array(bucket)
 return {"drops":drops,"found":found.duplicate(),"map":stage.geometry.get("map_id"),"absent":absent.duplicate(),"maps":other_maps.duplicate(true)}

func restore_world(data:Dictionary) -> void:
 release_pockets()
 other_maps = data.get("maps",{}).duplicate(true)
 var here = stage.geometry.get("map_id")
 if data.get("map")!=here:
  var saved := data.duplicate()
  saved.erase("maps")
  other_maps[str(data.get("map"))] = saved
  if not other_maps.has(str(here)): return
  data = other_maps[str(here)]
  other_maps.erase(str(here))
 for key in ground.keys(): consume_ground(key)
 sleeping.clear()
 absent = data.get("absent",{}).duplicate()
 if data.get("found") is Dictionary: found = data.found.duplicate()
 for drop in data.get("drops",[]):
  if not drop is Dictionary or not drop.get("at") is Array or drop.at.size()!=3: continue
  if CATALOG.FEEDS.has(drop.get("id")) or drop.get("id") in OBJECTS: archive(drop)
 previous_cell = -999999
 update_drops(1.0)
