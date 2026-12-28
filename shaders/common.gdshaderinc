global uniform float g_size;
global uniform vec4 g_player; // feet position, w = vehicle flag
global uniform vec3 g_cam;    // unit vector toward the camera
global uniform vec4 g_cut;    // active building (-1 outdoors), floor, room, -
global uniform sampler2D g_section : filter_nearest, repeat_disable;
global uniform vec4 g_env;    // snow, wetness, overgrowth, time
global uniform vec4 g_season; // foliage tint rgb, leaf amount
global uniform sampler2D g_indoor : filter_nearest, repeat_disable;
global uniform sampler2D g_noise : filter_linear_mipmap, repeat_enable;
global uniform sampler2DArray g_surf_a : filter_nearest_mipmap, repeat_enable;
global uniform sampler2DArray g_surf_n : filter_nearest_mipmap, repeat_enable;
const float PX=52.; // surface texels per metre, shared by every material
const vec3 AVG[26] = vec3[](vec3(96,109,48),vec3(152,147,88),vec3(156,139,110),vec3(84,62,51),vec3(69,68,67),vec3(43,43,40),vec3(140,138,130),vec3(218,214,206),vec3(184,184,184),vec3(155,123,93),vec3(182,135,85),vec3(85,75,67),vec3(134,132,129),vec3(191,175,141),vec3(215,211,208),vec3(190,191,187),vec3(224,225,220),vec3(77,62,51),vec3(159,115,91),vec3(86,69,53),vec3(118,69,46),vec3(153,155,158),vec3(125,137,147),vec3(71,34,15),vec3(237,243,249),vec3(91,91,91));
// metres covered by one repeat of each layer
const float SCALE[26] = float[](3.,3.,3.,3.,4.,4.,3.,3.,4.,2.6,2.6,2.,2.4,2.,3.,3.,1.6,2.4,2.2,2.4,2.4,2.,2.,2.,3.,1.);
vec3 lin(vec3 c){ return pow(max(c,vec3(0.)),vec3(2.2)); }
// The OpenGL fallback expects display-encoded ALBEDO and EMISSION and leaves source_color values unconverted; everything here is linear.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 enc(vec3 c){ c=max(c,vec3(0.)); return mix(c*12.92,1.055*pow(c,vec3(1./2.4))-.055,step(vec3(.0031308),c)); }
vec3 src(vec3 c){ return lin(c); }
#else
vec3 enc(vec3 c){ return c; }
vec3 src(vec3 c){ return c; }
#endif
float h21(vec2 p){ p=fract(p*vec2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y); }
// Texture contrast of a layer re-centred on 1, read at a constant texel density so every surface shares one pixel grid.
vec3 grain(vec2 uv,int layer){
	float lod=log2(512./(SCALE[layer]*PX*(g_cut.w>1.5?4.:1.)));
	vec3 t=lin(textureLod(g_surf_a,vec3(uv/SCALE[layer],float(layer)),floor(lod+.5)).rgb)/lin(AVG[layer]/255.);
	return clamp(t,vec3(.18),vec3(2.4));
}
float indoor(vec3 w){ vec3 m=texture(g_indoor,w.xz/g_size).rgb; float l=floor((w.y+.6)/3.); return l<.5?m.r:(l<1.5?m.g:m.b); }
float bayer(vec2 p){ ivec2 i=ivec2(mod(p,4.)); int m[16]=int[](0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5); return (float(m[i.y*4+i.x])+.5)/16.; }
// Cut away only vegetation between the isometric camera and the player.
bool hides_survivor(vec3 w,vec2 pixel){
	if(g_cut.w>1.5 || g_player.w>.5) return false;
	vec3 d=w-g_player.xyz-vec3(0.,.89,0.);
	float front=dot(d,g_cam);
	if(front<.24) return false;
	vec3 planar=d-g_cam*front;
	vec3 right=normalize(cross(vec3(0.,1.,0.),g_cam));
	float side=dot(planar,right);
	float height=dot(planar,cross(g_cam,right));
	float radius=length(vec2(side/.81,height/1.36));
	return radius<1. && bayer(pixel)>=smoothstep(.56,1.,radius);
}
// Project the occluder down its camera ray. The footprint is fixed to open floor tiles.
bool over_interior(vec3 w){
	if(g_cut.x<0. || w.y<=g_cut.y*3.+1.5) return false;
	vec2 delta=g_cam.xz/max(g_cam.y,.2);
	vec2 hit=w.xz-delta*(w.y-g_cut.y*3.);
	return textureLod(g_section,hit/g_size,0.).r>.5 || textureLod(g_section,(hit+delta*1.55)/g_size,0.).r>.5;
}
