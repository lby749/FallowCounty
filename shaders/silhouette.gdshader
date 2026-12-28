shader_type spatial;
render_mode unshaded, cull_back, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "human.gdshaderinc"
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 pose;
uniform float upper_weight;
void vertex(){
	mat4 a=mat4(0.);
	for(int i=0;i<4;i++){
		float w=CUSTOM1[i]; if(w<.01) continue;
		int b=int(CUSTOM0[i]+.5);
		mat4 m=bone(b,int(pose.x));
		if(pose.z>0.) m=m*(1.-pose.z)+bone(b,int(pose.y))*pose.z;
		if(upper_weight>0. && upper(b)) m=m*(1.-upper_weight)+bone(b,int(pose.w))*upper_weight;
		a+=m*w;
	}
	VERTEX=(a*vec4(VERTEX,1.)).xyz;
	NORMAL=normalize((a*vec4(NORMAL,0.)).xyz);
}
void fragment(){
	float z=texture(scene_depth,SCREEN_UV).r;
	float gap=(z-FRAGCOORD.z)/abs(PROJECTION_MATRIX[2][2]);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	gap*=2.;
#endif
	if(gap<.82) discard;
	float rim=1.-abs(dot(NORMAL,VIEW));
	ALBEDO=enc(mix(vec3(.56,.40,.19),vec3(1.,.91,.63),smoothstep(.15,.88,rim)));
	ALPHA=.78;
}
