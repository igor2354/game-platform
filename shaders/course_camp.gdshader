shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 tint;
varying vec3 p;
varying vec3 normal_world;
varying vec3 v;
varying float fx;
void vertex(){
	tint=INSTANCE_CUSTOM.rgb;
	fx=INSTANCE_CUSTOM.a;
	v=VERTEX;
	p=(MODEL_MATRIX*vec4(v,1.)).xyz;
	normal_world=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	if(fx==2.) VERTEX.x+=.10*(v.y+.5)*sin(TIME*1.6+p.x*2.);
}
float hash(vec2 q){
	vec3 a=fract(q.xyx*vec3(.1031,.103,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise2(vec2 q){
	vec2 i=floor(q), f=fract(q);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
void fragment(){
	vec3 n=normalize(normal_world);
	vec2 q=p.xy+p.z*vec2(.34,.11);
	float grit=hash(floor(q*121.));
	float stains=noise2(q*3.1)+.4*noise2(q*17.);
	vec2 wood=length(MODEL_MATRIX[0].xyz)>length(MODEL_MATRIX[1].xyz)?q.yx:q;
	float grain=noise2(wood*vec2(60.,3.)+stains*.9);
	float light=.64+.43*max(0.,dot(n,normalize(vec3(-.6,.74,.36))))+.17*n.y;
	vec3 c=tint*light*(.48+.28*grit+.29*stains+.34*grain);
	c*=.68+.32*smoothstep(-.1,.64,p.y);
	if(fx==3.){
		vec2 twig=v.xy;
		float needles=noise2(vec2(twig.y-abs(twig.x)*.32,twig.x)*vec2(42.,6.)+p.z);
		float edge=abs(v.x)/max(.01,.5-v.y);
		if(edge>.114+needles*.46+.10*grit) discard;
		c=tint*(.74+.28*needles+.18*stains);
	}
	if(fx==4.){
		float fold=sin(q.x*13.+stains+q.y*2.);
		c=tint*light*(.74+.14*fold+.08*sin(q.x*54.)+.12*grit+.18*stains);
	}
	if(p.z < -4.8 && p.z > -10.){
		vec3 rel=vec3(mod(p.x+4.,16.)-8.,p.y-2.06,p.z+5.9);
		c+=vec3(1.,.51,.135)*exp(-length(rel*vec3(.82,1.,.33))*1.15)*(.52+grain*.64);
	}
	if(fx==1.) c=vec3(1.,.81,.47)*(.98+.02*sin(TIME*4.+p.x));
	ALBEDO=OUTPUT_IS_SRGB?c:pow(c,vec3(2.2));
}
