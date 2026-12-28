shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "common.gdshaderinc"
instance uniform vec4 tint : source_color = vec4(1.,1.,1.,0.); // a = how strongly the tint replaces the base colour
instance uniform vec4 fx = vec4(0.);                             // emission, rust/dirt, highlight, fade
uniform float linework=0.;
uniform bool bark=false;
varying vec3 v_w; varying vec3 v_n; varying vec3 v_o;
void vertex(){ v_w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; v_n=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz); v_o=VERTEX; }
void fragment(){
	if(bark && !IN_SHADOW_PASS && hides_survivor(v_w,FRAGCOORD.xy)) discard;
	if(linework>.5){
		vec3 relative=v_w-g_player.xyz-vec3(0.,.9,0.);
		vec3 projected=relative-g_cam*dot(relative,g_cam);
		if(g_cut.x>0. || (abs(projected.y)<1.5 && length(projected.xz)<1.7)) discard;
	}
	if(!IN_SHADOW_PASS && v_w.y>g_cut.y*3.+1.5 && indoor(v_w)<.5 && over_interior(v_w)) discard;
	if(!IN_SHADOW_PASS && fx.w>0. && bayer(FRAGCOORD.xy)<fx.w) discard;
	vec3 c=lin(COLOR.rgb); float a=COLOR.a; float inn=indoor(v_w);
	if(a>.9){ float l=dot(c,vec3(.3,.59,.11)); c=mix(c,tint.rgb*clamp(l*1.2+.3,.3,.95),tint.a); }
	vec3 q=floor(v_w*PX)/PX; vec2 uv=abs(v_n.y)>.6?q.xz:vec2(q.x+q.z,q.y);
	float g=texture(g_noise,uv*2.6).a; float g2=texture(g_noise,uv*.8).g; c*=.78+.44*mix(g,g2,.5);
	c=mix(c,lin(vec3(.35,.22,.13))*(.6+.8*g),smoothstep(1.-fx.y*.62,1.05-fx.y*.45,g2+.18*g)*step(.6,a));
	if(a>.4&&a<.6) c=vec3(.03,.045,.05)+.07*step(.6,fract((v_w.x+v_w.y-v_w.z)*.9));
	float sn=smoothstep(.0,.25,g_env.x-(1.-g2)*.6)*step(.45,v_n.y)*(1.-inn); c=mix(c,vec3(.50,.55,.62),sn);
	c*=mix(1.,.72,g_env.y*(1.-inn));
	ALBEDO=min(c,vec3(.62)); ROUGHNESS=1.; AO=mix(1.,.5,inn); AO_LIGHT_AFFECT=0.;
	if(a<.05) EMISSION=c*fx.x*3.; else if(a<.3) EMISSION=c*fx.x*1.2; 
	if(a>.4&&a<.6) EMISSION=vec3(.9,.8,.55)*max(0.,fx.x-1.);
	EMISSION+=vec3(.9,.75,.4)*fx.z*(.12+.12*step(.5,fract((FRAGCOORD.x+FRAGCOORD.y)*.25)));
	ALBEDO=enc(ALBEDO); EMISSION=enc(EMISSION);
}
