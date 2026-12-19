shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform float time_s;
uniform float offset;
float n(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	vec4 v=fract(sin(dot(i,vec2(13.39,53.23))+vec4(0.,13.39,53.23,66.62))*1371.57);
	return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}
void vertex(){
	vec3 forward=normalize(vec3(INV_VIEW_MATRIX[2].x,0.,INV_VIEW_MATRIX[2].z));
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(cross(vec3(0.,1.,0.),forward),0.),vec4(0.,1.,0.,0.),vec4(forward,0.),MODEL_MATRIX[3]);
}
void fragment() {
	float y=1.-UV.y;
	vec2 p=vec2(UV.x-.5,y);
	float clock_time=offset+time_s;
	vec2 uv=p*vec2(7.5,4.)-vec2(clock_time*.4,clock_time*3.);
	float heat=n(uv)*.58+n(uv*1.9)*.29+n(uv*3.9)*.13;
	float x=abs(p.x+.15*y*sin(y*6.-clock_time*5.)+.12*(heat-.5));
	float flame=.86-y*1.35-x*2.7+(heat-.48)*(.62+1.4*y);
	vec3 tint=mix(vec3(1.32,.13,.016),vec3(2.75,1.63,.44),smoothstep(.12,.79,flame));
	float glow=exp(-dot(p*vec2(4.,3.),p*vec2(4.,3.)));
	ALBEDO=tint;
	ALPHA=(smoothstep(.0,.32,flame)+glow*.40)*smoothstep(0.,.11,y)*(1.-smoothstep(.86,.99,y));
}
