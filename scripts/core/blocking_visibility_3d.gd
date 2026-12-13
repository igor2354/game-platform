extends Node3D
var stage
var materials=[]
var obstructed={}
var private_materials={}
var shadow: MeshInstance3D
func _ready():
 stage=get_parent()
 for mesh in stage.geometry.find_children("*","MeshInstance3D",true,false):
  if mesh.material_override is ShaderMaterial and not materials.has(mesh.material_override): materials.append(mesh.material_override)
 shadow=MeshInstance3D.new()
 var plane=PlaneMesh.new();plane.size=Vector2(1.1,.65);shadow.mesh=plane
 var mat=ShaderMaterial.new();mat.shader=load("res://shaders/player_ground_shadow.gdshader");shadow.material_override=mat
 shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(shadow)
func _process(_dt):
 var p=stage.player.global_position+stage.player.render_offset
 var rag=stage.player.model.death_ragdoll
 if rag.active and not rag.bodies.is_empty(): p=rag.bodies[0].global_position-Vector3.UP*.8
 var settings=stage.camera_settings
 var center=p+Vector3.UP*.85
 var next={}
 if settings.camera_cutaway_3d:
  var direction=stage.camera.global_basis.z
  var space=get_world_3d().direct_space_state
  for height in [.25,.85,1.5]:
   for side in [-.22,0,.22]:
    var target=p+Vector3(side,height,0)
    var excluded=[]
    for layer in 8:
     var ray=PhysicsRayQueryParameters3D.create(target+direction*50,target+direction*.05,1,excluded)
     var hit=space.intersect_ray(ray)
     if hit.is_empty(): break
     excluded.append(hit.rid)
     if not hit.collider.has_meta("blocking_visual"): continue
     var mesh=hit.collider.get_meta("blocking_visual")
     if is_instance_valid(mesh): next[mesh]=true
 for mesh in obstructed:
  if is_instance_valid(mesh) and not next.has(mesh): mesh.material_override.set_shader_parameter("cutaway",false)
 for mesh in next:
  if not private_materials.has(mesh):
   mesh.material_override=mesh.material_override.duplicate()
   private_materials[mesh]=mesh.material_override
  var mat=private_materials[mesh]
  mat.set_shader_parameter("actor_center",center)
  mat.set_shader_parameter("camera_direction",stage.camera.global_basis.z)
  mat.set_shader_parameter("cutaway",true)
  mat.set_shader_parameter("cutaway_radius",settings.camera_cutaway_radius_3d)
 obstructed=next
 shadow.visible=settings.player_shadow_3d
 if not shadow.visible: return
 var query=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.4,p+Vector3.DOWN*12,1|8)
 var hit: Dictionary
 for attempt in 6:
  hit=get_world_3d().direct_space_state.intersect_ray(query)
  if hit.is_empty() or hit.normal.y>.25: break
  var excluded=query.exclude
  excluded.append(hit.rid)
  query.exclude=excluded
 shadow.visible=not hit.is_empty() and hit.normal.y>.25
 if not shadow.visible: return
 shadow.global_position=hit.position+hit.normal*.012
 var normal: Vector3=hit.normal
 var right=Vector3.RIGHT.slide(normal).normalized()
 shadow.global_basis=Basis(right,normal,right.cross(normal)).orthonormalized()
 var height=maxf(0,p.y-hit.position.y)
 shadow.scale=Vector3.ONE*(1+minf(height,4)*.15)
 shadow.material_override.set_shader_parameter("opacity",settings.player_shadow_opacity_3d/(1+height*.5))
