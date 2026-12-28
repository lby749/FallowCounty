shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "common.gdshaderinc"
uniform sampler2D atlas : filter_nearest; // 8 cells of 64 px
global uniform sampler2D g_terrain : filter_nearest, repeat_disable;
uniform float ground=0.;
varying vec3 v_w; varying vec3 v_t; varying flat float v_h;
void vertex(){
	vec3 o=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz; v_h=h21(o.xz); v_t=COLOR.rgb; vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; float k=ground>.5?VERTEX.y*1.6:max(0.,VERTEX.y-1.)*.05;
	float s=sin(g_env.w*1.7+o.x*.7+o.z*.5)*.5+sin(g_env.w*3.1+w.x)*.2; VERTEX.x+=s*k*.07*(1.+g_env.y); 
	if(ground>.5){ float keep=INSTANCE_CUSTOM.x<g_env.z*1.1+.42?1.:0.; VERTEX*=keep*(.75+g_env.z*.8)*(1.-.55*g_env.x); }
	NORMAL=normalize(mix(NORMAL,vec3(0.,1.,0.),.65)); v_w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec4 t=texture(atlas,UV); bool ever=COLOR.a<.5;
	if(t.a<.5) discard;
	if(ground>.5 && textureLod(g_terrain,v_w.xz/g_size,0.).r*255.>3.5) discard;
	if(!IN_SHADOW_PASS && ground<.5 && (over_interior(v_w)||hides_survivor(v_w,FRAGCOORD.xy))) discard;
	if(!ever&&ground<.5&&h21(floor(UV*vec2(512.,64.)/9.)+floor(v_h*97.))>g_season.w) discard;
	vec3 c=lin(t.rgb)*lin(v_t)*.83; if(!ever){ c*=lin(g_season.rgb*1.62); float l=dot(c,vec3(.33)); c=mix(vec3(l)*vec3(1.02,1.,.86),c,.62); } c*=.84+.34*v_h;
	c=mix(c,vec3(.09,.108,.042)+c*.6,.34);
	float sn=smoothstep(.1,.7,g_env.x)*step(.55,t.g*1.5+.25*v_h); c=mix(c,vec3(.48,.53,.6),sn*(ground>.5?.55:.8));
	ALBEDO=c*mix(1.,.7,g_env.y); ROUGHNESS=1.; BACKLIGHT=vec3(.08); AO=1.;
	ALBEDO=enc(ALBEDO);
}
