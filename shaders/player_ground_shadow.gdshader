shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,depth_test_disabled,cull_disabled;
uniform float opacity=0.45;
void fragment(){float d=length((UV-vec2(0.5))*2.0);ALBEDO=vec3(0.02,0.025,0.03);ALPHA=(1.0-smoothstep(0.15,1.0,d))*opacity;}
