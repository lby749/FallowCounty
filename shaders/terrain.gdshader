shader_type spatial;
render_mode specular_disabled;
#include "common.gdshaderinc"
global uniform sampler2D g_terrain : filter_nearest, repeat_disable;
varying vec3 v_w;
varying float incline;
void vertex(){ incline=1.-NORMAL.y; v_w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
const vec3 TC[10]=vec3[](vec3(.37,.39,.23),vec3(.46,.43,.28),vec3(.45,.38,.28),vec3(.33,.28,.19),vec3(.37,.37,.37),vec3(.30,.30,.30),vec3(.5,.49,.46),vec3(.52,.5,.46),vec3(.56,.55,.51),vec3(.5));
int cell(ivec2 c){ return int(texelFetch(g_terrain,clamp(c,ivec2(0),ivec2(int(g_size)-1)),0).r*255.+.5); }
void fragment(){
	vec2 p=floor(v_w.xz*PX)/PX; // everything on the ground snaps to the shared pixel grid
	vec4 n=texture(g_noise,p*.11); vec4 n2=texture(g_noise,p*.47);
	int here=cell(ivec2(floor(p)));
	vec2 wob=(vec2(n2.r,n2.g)-.5)*(here==4||here==5||here==8?.42:1.5);
	int t=cell(ivec2(floor(p+wob)));
	if((here==4||here==5||here==8)&&!(t==4||t==5||t==8)&&n2.a>.62) t=here;
	bool hard=t==4||t==5||t==8;
	vec3 c;
	if(t==30){
		float w1=texture(g_noise,p*.16+vec2(g_env.w*.012,g_env.w*.008)).g; float w2=texture(g_noise,p*.43-vec2(g_env.w*.02,0.)).b; float r=w1*.6+w2*.5;
		c=mix(vec3(.018,.055,.062),vec3(.05,.12,.125),smoothstep(.35,.75,r))+vec3(.05,.08,.08)*step(.74,r+n2.a*.08);
		c=mix(c,vec3(.45,.5,.55),smoothstep(.55,.95,g_env.x)*.85); EMISSION=c*.04;
	} else {
		int l=t; vec3 tc=lin(TC[min(l,9)]); c=tc*mix(vec3(1.),grain(p,l),t==0?.62:.85);
		if(t<=3){ // turf: patchy, drying out or greening with the season
			c=mix(c,c*lin(g_season.rgb*1.6),t==0?.75:.35); c*=.74+.5*n.r; c=mix(c,lin(vec3(.40,.33,.22))*grain(p,2),smoothstep(.6,.68,n.g)*.6*(1.-g_env.z*.7));
		} else if(hard){
			c*=.8+.35*n.r; float crack=smoothstep(.018,.0,abs(n2.r-.5))*step(.5,n.g); c*=1.-.55*crack;
			// Pavement ages through cracks and wetness, never turf.
			if(t==8){ vec2 j=abs(fract(p/1.5)-.5); c*=1.-.32*step(.485,max(j.x,j.y)); }
			if(t!=8) c=mix(c,c*.55,smoothstep(.62,.7,texture(g_noise,p*.06).g)*.5);
		}
		if(v_w.y>2.0 && t<=3){
			float ridge=texture(g_noise,p*.031).g;
			float scree=smoothstep(3.,9.,v_w.y+ridge*3.-1.5);
			vec3 rock=mix(vec3(.065,.063,.062),vec3(.26,.25,.24),n.r*.6+ridge*.4)*(.72+.55*n2.g);
			c=mix(c,rock,scree);
			float exposed=smoothstep(.09,.22,incline+.08*(ridge-.5)+.05*(n2.g-.5));
			float cap=smoothstep(8.,13.,v_w.y+ridge*4.-2.+n2.a*.6)*(1.-exposed*.91);
			c=mix(c,vec3(.57,.66,.76)*(.78+.29*n2.a+.12*n.r),cap);
		}
		float puddle=smoothstep(.56,.6,texture(g_noise,p*.075).r+g_env.y*.12-.06)*smoothstep(.35,.9,g_env.y);
		c*=mix(1.,.6,g_env.y); c=mix(c,vec3(.16,.17,.17)+.05*step(.93,texture(g_noise,p*1.3+vec2(g_env.w*.9)).a),puddle*.55);
		float sn=smoothstep(0.,.22,g_env.x-(1.-n.r*.7-n2.r*.4)*.8); c=mix(c,vec3(.50,.55,.62)*(.72+.46*n2.a)*(.86+.28*n.r),sn);
	}
	ALBEDO=c; ROUGHNESS=1.; AO=mix(1.,.42,indoor(v_w)); AO_LIGHT_AFFECT=0.;
	ALBEDO=enc(ALBEDO); EMISSION=enc(EMISSION);
}
