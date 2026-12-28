shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "common.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D ray_tex : filter_linear, repeat_enable; // distance to the first wall for every bearing
uniform vec2 facing=vec2(0.,1.); uniform float cone=1.; uniform float fogd=0.; uniform vec3 fogc=vec3(.5); uniform float edge=.40; uniform float reveal=0.; uniform float dark=.66;
void vertex(){ POSITION=vec4(VERTEX.xy*2.,1.,1.); }
float dep(vec2 uv){ return texture(depth_tex,uv).r; }
void fragment(){
	vec2 px=1./VIEWPORT_SIZE; float d=dep(SCREEN_UV);
	
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float zn=d*2.-1.,zk=2.; // OpenGL clip space runs from -1 to 1
#else
	float zn=d,zk=1.;
#endif
	vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,zn,1.); v/=v.w; vec3 w=(INV_VIEW_MATRIX*vec4(v.xyz,1.)).xyz;
	// one-pixel ink line where depth jumps toward the viewer
	float k=zk/abs(PROJECTION_MATRIX[2][2]); float e=0.; 
	float a=(d-dep(SCREEN_UV+vec2(px.x,0.)))*k,b=(d-dep(SCREEN_UV-vec2(px.x,0.)))*k,c=(d-dep(SCREEN_UV+vec2(0.,px.y)))*k,f=(d-dep(SCREEN_UV-vec2(0.,px.y)))*k;
	e=step(.42,max(max(a,b),max(c,f)));
	vec2 q=w.xz-g_player.xz; float r=length(q); float dirx=atan(q.y,q.x)/6.2831853; float lim=texture(ray_tex,vec2(dirx,.5)).r;
	// Occlusion affects indoor surfaces, never the sky or the whole scene behind the player.
	float vis=1.;
	if(g_cut.x>0. && w.y>g_cut.y*3.-.1 && w.y<g_cut.y*3.+2.72){
		vec4 cell=texture(g_section,w.xz/g_size);
		float cover=cell.a*(1.-cell.r);
		vis-=cover*smoothstep(lim+.04,lim+.55,r)*.86;
	}
	if(d<=0.) vis=1.;
	vis=max(vis,reveal);
	float shade=(1.-vis)*dark; float fg=clamp(1.-exp(-r*fogd),0.,.92)*mix(.55,1.,texture(g_noise,w.xz*.012+g_env.w*.002).r)*vis;
	vec3 col=mix(vec3(.004,.004,.008),fogc,fg*(1.-shade)); float al=1.-(1.-shade)*(1.-fg); float ink=e*edge*(1.-fg);
	ALBEDO=mix(col,vec3(.008),ink*(1.-al)); ALPHA=1.-(1.-al)*(1.-ink);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO=enc(ALBEDO); ALPHA=1.-pow(1.-ALPHA,1./2.2); // blending happens after encoding there
#endif
}
