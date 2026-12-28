shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "human.gdshaderinc"
varying flat float v_fade;
// INSTANCE_CUSTOM = row A, row B, blend, seed;  COLOR (instance) = blood, dissolve, zombie, -
varying vec4 v_c;
void vertex(){
	vec4 base=COLOR; v_app=vec4(INSTANCE_CUSTOM.w,0.,0.,0.);
	float k=floor(COLOR.a*40.+.5); v_slot=vec2(mod(k,8.),floor(k/8.)); v_c=COLOR;
	mat4 A=mat4(0.);
	for(int i=0;i<4;i++){ float w=CUSTOM1[i]; if(w<.01) continue; int b=int(CUSTOM0[i]+.5); mat4 m=bone(b,int(INSTANCE_CUSTOM.x)); if(INSTANCE_CUSTOM.z>0.) m=m*(1.-INSTANCE_CUSTOM.z)+bone(b,int(INSTANCE_CUSTOM.y))*INSTANCE_CUSTOM.z; A+=m*w; }
	v_o=VERTEX; VERTEX=(A*vec4(VERTEX,1.)).xyz; NORMAL=normalize((A*vec4(NORMAL,0.)).xyz);
	float s=floor(INSTANCE_CUSTOM.w); float bl=fract(INSTANCE_CUSTOM.w);
	v_skin=pal(h21(vec2(s,1.3)),0); v_hair=pal(h21(vec2(s,2.7)),1); v_top=pal(h21(vec2(s,3.1)),2); v_leg=pal(h21(vec2(s,4.9)),3); v_shoe=lin(vec3(.2,.17,.15)); v_app=vec4(h21(vec2(s,9.)),bl,1.,0.);
	v_fade=INSTANCE_CUSTOM.z<0.?-INSTANCE_CUSTOM.z:0.; v_w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	if(!IN_SHADOW_PASS&&v_fade>0.&&bayer(FRAGCOORD.xy)<v_fade) discard;
	ALBEDO=shade(v_c,FRAGCOORD.xy,1.,v_app.y)*1.1; ROUGHNESS=1.; AO=mix(1.,.6,indoor(v_w)); AO_LIGHT_AFFECT=0.;
	ALBEDO=enc(ALBEDO);
}
