shader_type spatial;
render_mode cull_disabled, unshaded;

// 0 soil, 1 timber, 2 iron, 3 crate. Same cutaway contract as blocking_3d.
uniform int surface;
uniform bool camp_bank = false;
uniform vec4 camp_tint : source_color = vec4(0.0);
uniform vec3 actor_center;
uniform vec3 camera_direction;
uniform bool cutaway = false;
uniform float cutaway_radius;
varying vec3 p;
varying vec3 n;

float hash(vec2 q){
	vec3 a=fract(vec3(q.xyx)*vec3(.1031,.1030,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise2(vec2 q){
	vec2 i=floor(q), f=fract(q);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
void vertex(){
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec3 delta=p-actor_center;
	float d=dot(delta,camera_direction);
	if(cutaway && d>.05 && length(delta-d*camera_direction)<cutaway_radius && delta.y>-.72) discard;
	bool top=n.y>.55;
	vec2 q=vec2(abs(n.x)>.8?p.z:p.x,top?p.z:p.y);
	float grain=hash(floor(q*92.));
	float rock=noise2(q*vec2(3.,6.))*.60+noise2(q*21.)*.27+grain*.13;
	vec3 c;
	if(surface==0){
		float band=noise2(q*vec2(.65,2.4)+rock*.8);
		c=mix(vec3(.012,.009,.009),vec3(.095,.064,.043),smoothstep(.15,.85,band)*rock);
		if(top){
			float wet=smoothstep(.64,.74,band+.14*rock);
			c=mix(vec3(.082,.055,.036),vec3(.34,.236,.145),rock);
			c=mix(c,vec3(.21,.215,.22),wet*.76);
			c*=1.0-.45*smoothstep(.42,1.4,abs(q.y));
		}
	}else{
		vec2 board=q;
		if(surface==3) board=board.yx;
		float line=fract(board.y*5.0+.018*grain);
		float fibers=noise2(board*vec2(2.,86.));
		c=mix(vec3(.049,.031,.023),vec3(.21,.132,.071),fibers*.6+rock*.4);
		c*=.52+.48*smoothstep(.02,.08,line)+.22*hash(vec2(floor(board.y*5.),2.));
		if(surface==2) c=mix(vec3(.20,.126,.069),vec3(.52,.38,.20),rock);
		if(top) c*=1.55;
		else if(n.y<-.6) c*=.24;
	}
	c=mix(c,camp_tint.rgb*(.28+rock*.73)*(top?1.35:.8),camp_tint.a);
	if(camp_bank && !top){
		vec2 layer=vec2(q.x,q.y+noise2(q*.83)*.22+rock*.12);
		float strata=noise2(layer*vec2(1.7,18.));
		float stones=smoothstep(.57,.74,noise2(layer*vec2(6.,10.))+.09*grain);
		c*=.47+.61*strata+.28*rock;
		c=mix(c,vec3(.135,.119,.099)*(.25+.96*rock),stones*.82);
	}
	ALBEDO=OUTPUT_IS_SRGB?sqrt(c*(.79+.27*grain)):c*(.79+.27*grain);
}
