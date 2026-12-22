shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
uniform vec3 water_color : source_color;
varying vec3 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	float x=p.x;
	float t=TIME;
	float y=p.y+.012*sin(6.*x+t*2.)+.006*sin(19.*x-t);
	float phase=sin(4.*x+t+sin(7.*x-1.6*t))+sin(15.*x+98.*y-t)+sin(184.*y+3.*x+t);
	float sky=smoothstep(-.17,.0,y);
	float ripple=smoothstep(1.0,2.7,phase);
	vec3 c=water_color*(.53+.47*exp(min(0.,y)*1.5));
	c+=vec3(.39,.45,.48)*sky*(.25+ripple*.83);
	c+=vec3(.22,.19,.15)*smoothstep(-.022,.0,y);
	ALBEDO=c;
	ALPHA=.53+.32*sky;
}
