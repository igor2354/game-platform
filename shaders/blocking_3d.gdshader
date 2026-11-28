shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 base_color : source_color;
uniform bool show_play_plane = false;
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
 vec3 normal=normalize(world_normal);
 float top=max(normal.y,0.0);
 float shade=dot(abs(normal),vec3(0.64,0.52,0.46)) + 0.70*top;
 shade/=max(dot(abs(normal),vec3(1.0)),0.001);
 shade+=0.14*normal.x+0.05*normal.z;
 // A world-fixed strip gives the feet and nearby surfaces a shared depth reference.
 float depth=abs(world_point.z);
 float lane=(1.0-smoothstep(0.65,0.95,depth))*top;
 float edge=(smoothstep(0.62,0.72,depth)-smoothstep(0.81,0.94,depth))*top;
 if(show_play_plane) shade+=lane*0.16+edge*0.12;
 ALBEDO=base_color.rgb*shade;
}
