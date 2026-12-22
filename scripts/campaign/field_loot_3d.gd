extends RefCounted

const GOODS := {
 "knife":["Полевой нож","холодное оружие",12],
 "tools":["Набор инструментов","для лагеря",22],
 "scrap":["Погнутый жетон","хлам",0],
 "watch":["Карманные часы","ценность",18],
 "kit":["Полевая сумка","снаряжение",32]
}
var pack: Node
var inventory := {}
var searched := {}
var bodies := {}
var notice := ""
var left := 0.0

func grant(id: String) -> bool:
 if not pack.store_item(id):
  notice = "Рюкзак полон"
  left = 3
  return false
 notice = "%s · %s × %d"%[GOODS[id][0],GOODS[id][1],inventory[id]]
 left = 3
 return true

var pockets := {}
# One roll per category. Only occupied slots are saved.
func forget_body(key:String) -> void:
 bodies.erase(key)
 pockets.erase(key)
 searched.erase(key)
 if is_instance_valid(pack): pack.opened.erase("body:"+key)

func roll_slots(actor) -> Dictionary:
 var look:String = actor.get_meta("look","army0" if actor.military else "rural0")
 var army := look.begins_with("army")
 var carrier := look=="rural3"
 var medic := look=="army1"
 var settings = actor.tuning
 var limit := 4 if carrier else 3 if army else 1
 var results := {}
 var candidates := []
 var gun_chance:float = settings.soldier_gun if army else settings.carrier_gun if carrier else 0
 var ammo_chance:float = settings.soldier_rounds if army else settings.carrier_rounds if carrier else settings.farmer_rounds
 var gun:String = (["m1911","mp40"] if medic else ["m1911","svt"] if not army else ["mp40","stg44","svt","m1911"]).pick_random()
 if randf()*100<gun_chance:
  candidates.append({"id":gun,"mag":randi_range(0,int(pack.defaults(gun).magazine_capacity*.45)),"condition":randf_range(14,62),"known":false})
 if randf()*100<ammo_chance:
  candidates.append({"id":gun,"rounds":randi_range(3,12) if army else randi_range(1,5)})
 if randf()*100<(65 if medic else 28 if carrier else 14 if army else 9):
  candidates.append({"id":"med","grade":randi_range(1,2) if medic else 0})
 if randf()*100<minf(100,settings.valuable_drop*(1.8 if carrier else 1.0)):
  candidates.append({"id":"tools" if carrier or look in ["army2","army3"] else "kit" if army else "watch"})
 if randf()*100<(18 if not army else 8): candidates.append({"id":"knife"})
 if army and not medic and randf()<.06: candidates.append({"id":"grenade"})
 if randf()<.42: candidates.append({"id":"scrap"})
 for i in mini(limit,candidates.size()): results[str(i)] = candidates[i]
 return results

func contents(key:String) -> Variant:
 if not pockets.has(key):
  if not bodies.has(key): return ""
  pockets[key] = roll_slots(bodies[key])
 return pockets[key]

func search(key: String) -> void:
 if searched.has(key): return
 var item = contents(key)
 if item is Dictionary or item=="": return
 if item.begins_with("ammo:"):
  var id:String = item.get_slice(":",1)
  if pack.room(id)>=6 and pack.add_rounds(id,6)==6: searched[key] = true
  return
 if item=="" or grant(item): searched[key] = true

func nearby(player: Node3D) -> String:
 for key in bodies:
  var actor = bodies[key]
  if not is_instance_valid(actor) or (actor.health>0 and not actor.revival_pending) or searched.has(key): continue
  var rag = actor.get_node("ZombieVisual").ragdoll
  if not rag.active or rag.bodies.is_empty(): continue
  var hip = rag.bodies[0]
  if hip.linear_velocity.length()<.65 and hip.global_position.distance_to(player.global_position)<1.12: return "body:"+key
 return ""

func _pickup_part(holder: Node3D,at: Vector3,size: Vector3,color: Color) -> void:
 var body := MeshInstance3D.new()
 var mesh := BoxMesh.new()
 mesh.size = size
 body.mesh = mesh
 var material := StandardMaterial3D.new()
 material.roughness = .68
 material.rim_enabled = true
 material.rim = .35
 material.albedo_color = color
 body.material_override = material
 body.position = at
 holder.add_child(body)

func build(_story,mark: Dictionary,kind: String,holder: Node3D) -> void:
 var part := Callable(self,"_pickup_part")
 var iron := Color("555853")
 var brass := Color("b89554")
 match kind:
  "weapon":
   var item: Node3D = preload("res://resources/core/weapons_3d/STG44.glb").instantiate()
   holder.add_child(item)
   item.scale = Vector3.ONE*(.94/1.152458)
   item.rotation.x = PI*.43
  "med","loot","goods":
   if mark.id in ["knife","tools"]:
    part.call(holder,Vector3.ZERO,Vector3(.17,.032,.04) if mark.id=="knife" else Vector3(.23,.095,.13),iron)
    part.call(holder,Vector3(.09,.01,0),Vector3(.09,.04,.05),Color("77492e"))
    return
   if mark.id in ["watch","grenade"]:
    var shape := MeshInstance3D.new()
    var cylinder := CylinderMesh.new()
    cylinder.top_radius = .047
    cylinder.bottom_radius = .047
    cylinder.height = .11 if mark.id=="grenade" else .019
    shape.mesh = cylinder
    var coating := StandardMaterial3D.new()
    coating.albedo_color = brass if mark.id=="watch" else Color("4d5435")
    shape.material_override = coating
    holder.add_child(shape)
    part.call(holder,Vector3(0,cylinder.height*.5,0),Vector3(.022,.02,.036),iron)
    return
   if mark.id=="scrap":
    part.call(holder,Vector3.ZERO,Vector3(.084,.008,.046),iron)
    return
   var size := Vector3(.3,.15,.19) if kind=="med" or mark.id=="kit" else Vector3(.23,.105,.15)
   part.call(holder,Vector3.ZERO,size,Color("725438") if kind!="loot" else Color("4c553b"))
   for x in [-.35,.35]:
    part.call(holder,Vector3(size.x*x,0,0),Vector3(.022,size.y+.008,size.z+.006),iron)
   part.call(holder,Vector3(0,.01,size.z*.5),Vector3(.04,.035,.01),brass)
   if kind=="med":
    part.call(holder,Vector3(0,0,.101),Vector3(.1,.028,.01),Color.ANTIQUE_WHITE)
    part.call(holder,Vector3(0,0,.101),Vector3(.028,.1,.01),Color.ANTIQUE_WHITE)
   if kind=="loot":
    for i in 5: part.call(holder,Vector3(-.06+i*.03,.062,0),Vector3(.016,.016,.093),brass)
  "story":
   if mark.id=="Q01":
    part.call(holder,Vector3.ZERO,Vector3(.18,.24,.1),Color("393f30"))
    part.call(holder,Vector3(-.065,.205,0),Vector3(.012,.19,.012),iron)
    for i in 5: part.call(holder,Vector3(0,.05-i*.02,.052),Vector3(.13,.009,.01),Color("181a16"))
    part.call(holder,Vector3(.05,.13,0),Vector3(.04,.04,.04),iron)
   else:
    part.call(holder,Vector3.ZERO,Vector3(.28,.11,.14),iron)
    for i in 6: part.call(holder,Vector3(-.115+i*.045,.015,0),Vector3(.012,.16,.17),Color("858583"))

func ground(holder: Node3D) -> void:
 var bounds := AABB()
 for mesh in holder.find_children("*","MeshInstance3D",true,false):
  var box: AABB = (holder.global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
  bounds = box if not bounds.has_volume() else bounds.merge(box)
 if not bounds.has_volume(): return
 var at := holder.global_position
 var hit := holder.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.15,at+Vector3.DOWN*20,1))
 if hit.is_empty():
  holder.hide()
  push_warning("Missing loot support "+str(at))
  return
 holder.rotation.z = atan2(-hit.normal.x,hit.normal.y)
 holder.global_position = hit.position+Vector3.BACK*.23-holder.basis*Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)

func alarm() -> AudioStreamWAV:
 var data := PackedByteArray()
 var rng := RandomNumberGenerator.new()
 data.resize(96000)
 for i in 48000:
  var t := i/16000.0
  var pulse := fmod(t,.75)
  var env := smoothstep(0,.035,pulse)*(1-smoothstep(.48,.62,pulse))
  var horn := .42*sin(TAU*362*t)+.32*sin(TAU*441*t)+.1*sin(TAU*724*t)
  data.encode_s16(i*2,roundi(27500*env*(horn+rng.randf_range(-.09,.09))))
 var sound := AudioStreamWAV.new()
 sound.format = AudioStreamWAV.FORMAT_16_BITS
 sound.mix_rate = 16000
 sound.data = data
 return sound
