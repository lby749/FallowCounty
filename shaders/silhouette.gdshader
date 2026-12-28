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
	// Reconstruct the opaque surface in view space for both camera projections.
	float depth=textureLod(scene_depth,SCREEN_UV,0.).r;
	vec3 ndc=vec3(SCREEN_UV*2.-1.,depth);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z=depth*2.-1.;
#endif
	vec4 surface=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	if(surface.w<=0.) discard;
	vec3 view_hit=surface.xyz/surface.w;
	float gap=view_hit.z-VERTEX.z;
	if(gap<.38) discard;
	// Hair, backpack and crossed arms can overlap the player's own mesh.
	vec3 hit=(INV_VIEW_MATRIX*vec4(view_hit,1.)).xyz-MODEL_MATRIX[3].xyz;
	if(length(hit.xz)<.52 && hit.y<2.04 && hit.y>-.14) discard;
	float rim=smoothstep(.16,.86,1.-abs(dot(NORMAL,VIEW)));
	ALBEDO=enc(mix(vec3(.52,.35,.15),vec3(1.,.87,.53),rim));
	ALPHA=mix(.48,.86,rim)*smoothstep(.38,.64,gap);
}
