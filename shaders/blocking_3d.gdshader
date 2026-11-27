shader_type spatial;
render_mode cull_disabled;
uniform vec4 base_color : source_color;
uniform vec3 actor_center;
uniform vec3 camera_direction=vec3(0,0,1);
uniform bool cutaway=false;
uniform float cutaway_radius=1.6;
varying vec3 world_point;
varying vec3 world_normal;
void vertex(){world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
 vec3 delta=world_point-actor_center;
 float along=dot(delta,camera_direction);
 if(cutaway && along > 0.05 && length(delta-camera_direction*along)<cutaway_radius && world_point.y>actor_center.y-0.72) discard;
 float shade=0.66+0.34*max(world_normal.y,0.0)+0.12*abs(world_normal.x);
 ALBEDO=base_color.rgb*shade;ROUGHNESS=0.95;
}
