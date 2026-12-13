shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec2 world;
float h(vec2 p){
	vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p){
	vec2 a=floor(p),b=fract(p);
	b=b*b*(3.-2.*b);
	return mix(mix(h(a),h(a+vec2(1,0)),b.x),mix(h(a+vec2(0,1)),h(a+1.),b.x),b.y);
}
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xy;
}
void fragment(){
	vec2 p=world;
	float sunset=smoothstep(435.,578.,p.x);
	float horizon=exp(-abs(p.y-1.6)*.18);
	vec2 uv=(p-vec2(TIME*.21,0.))*vec2(.115,.33);
	float clouds=.5*noise2(uv)+.28*noise2(uv*2.35)+.14*noise2(uv*5.)+.08*noise2(uv*13.)+.055*noise2(uv*31.)+.032*noise2(uv*58.);
	float gap=smoothstep(.22,.74,clouds+.11*horizon);
	vec3 sky=mix(vec3(.19,.235,.30),vec3(.58,.615,.69),horizon);
	vec3 glow=mix(vec3(.76,.68,.57),vec3(1.,.54,.22),sunset);
	sky=mix(sky,glow,pow(horizon,2.4)*gap);
	vec3 cloud=mix(vec3(.118,.15,.195),vec3(.39,.415,.46),gap*horizon);
	ALBEDO=mix(cloud,sky,gap*gap)+vec3(.1,.085,.067)*horizon*gap;
}
