shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "human.gdshaderinc"
instance uniform vec4 rows=vec4(0.);      // row A, row B, A->B blend, overlay row
instance uniform vec4 app=vec4(0.);       // overlay weight, blood, zombie, seed
instance uniform vec3 c_top:source_color=vec3(.4); instance uniform vec3 c_leg:source_color=vec3(.3); instance uniform vec3 c_shoe:source_color=vec3(.2);
instance uniform vec3 c_skin:source_color=vec3(.7,.5,.4); instance uniform vec3 c_hair:source_color=vec3(.2);
instance uniform vec2 fade=vec2(0.);      // dissolve, highlight
void vertex(){
	float k=floor(COLOR.a*40.+.5); v_slot=vec2(mod(k,8.),floor(k/8.));
	mat4 A=mat4(0.),B=mat4(0.),O=mat4(0.);
	for(int i=0;i<4;i++){ float w=CUSTOM1[i]; if(w<.01) continue; int b=int(CUSTOM0[i]+.5); mat4 m=bone(b,int(rows.x)); if(rows.z>0.) m=m*(1.-rows.z)+bone(b,int(rows.y))*rows.z; if(app.x>0.&&upper(b)) m=m*(1.-app.x)+bone(b,int(rows.w))*app.x; A+=m*w; }
	v_o=VERTEX; VERTEX=(A*vec4(VERTEX,1.)).xyz; NORMAL=normalize((A*vec4(NORMAL,0.)).xyz); v_app=vec4(app.w,app.y,app.z,0.);
	v_top=c_top; v_leg=c_leg; v_shoe=c_shoe; v_skin=c_skin; v_hair=c_hair; v_w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	if(!IN_SHADOW_PASS&&fade.x>0.&&bayer(FRAGCOORD.xy)<fade.x) discard;
	ALBEDO=shade(COLOR,FRAGCOORD.xy,app.z,app.y)*1.12; ROUGHNESS=1.; AO=mix(1.,.6,indoor(v_w)); AO_LIGHT_AFFECT=0.; EMISSION=vec3(.6,.45,.2)*fade.y*.25;
	ALBEDO=enc(ALBEDO); EMISSION=enc(EMISSION);
}
