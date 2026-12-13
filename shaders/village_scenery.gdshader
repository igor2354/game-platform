shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 color;
varying vec3 normal_world;
varying vec3 pos;
varying vec3 local;
varying float kind;
void vertex(){
	color=INSTANCE_CUSTOM.rgb;
	kind=INSTANCE_CUSTOM.a;
	local=VERTEX;
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	normal_world=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	if(kind>1.5 && kind<2.5){
		VERTEX.x+=.12*max(0.,VERTEX.y+.42)*sin(TIME*1.65+pos.x*1.9);
	}
}
float grain(vec2 p){
	vec3 a=fract(vec3(floor(p).xyx)*vec3(.1031,.103,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
void fragment(){
	vec3 n=normalize(normal_world);
	float light=.69+.35*max(0.,dot(n,normalize(vec3(.64,.74,.28))))+.12*n.y;
	vec2 q=pos.xy+pos.z*.031;
	float g=grain(q*68.);
	float patina=grain(q*vec2(4.,32.))*.53+grain(q*vec2(11.,5.))*.47;
	float ao=1.-.24*smoothstep(.35,.50,max(abs(local.x),abs(local.y)));
	vec3 c=color*light*(.69+.20*g+.36*patina)*ao;
	if(kind>.5 && kind<1.5) c=color*(1.+.06*sin(TIME*4.+pos.x));
	float mist=smoothstep(1.,35.,-pos.z);
	c=mix(c,vec3(.47,.52,.57),mist*.88);
	ALBEDO=OUTPUT_IS_SRGB?c:pow(c,vec3(2.2));
}
