#include "common.gdshaderinc"
uniform sampler2D anim : filter_nearest, repeat_disable;
varying flat vec4 v_app; varying flat vec3 v_top; varying flat vec3 v_leg; varying flat vec3 v_shoe; varying flat vec3 v_skin; varying flat vec3 v_hair; varying vec3 v_w; varying vec3 v_o; varying flat vec2 v_slot;
mat4 bone(int b,int r){ vec4 x=texelFetch(anim,ivec2(b*3,r),0),y=texelFetch(anim,ivec2(b*3+1,r),0),z=texelFetch(anim,ivec2(b*3+2,r),0); return transpose(mat4(x,y,z,vec4(0.,0.,0.,1.))); }
bool upper(int b){ return b>=2&&b<=13; }
vec3 pal(float h,int k){
	if(k==0){ vec3 p[5]=vec3[](vec3(.80,.62,.49),vec3(.72,.53,.40),vec3(.58,.40,.28),vec3(.42,.28,.19),vec3(.86,.69,.57)); return lin(p[int(h*4.99)]); }
	if(k==1){ vec3 p[6]=vec3[](vec3(.16,.12,.09),vec3(.30,.20,.12),vec3(.10,.09,.09),vec3(.52,.40,.24),vec3(.42,.42,.40),vec3(.38,.19,.10)); return lin(p[int(h*5.99)]); }
	if(k==2){ vec3 p[10]=vec3[](vec3(.42,.20,.18),vec3(.25,.31,.40),vec3(.52,.50,.44),vec3(.28,.34,.24),vec3(.20,.20,.22),vec3(.50,.42,.24),vec3(.36,.26,.36),vec3(.34,.42,.44),vec3(.56,.36,.24),vec3(.60,.58,.55)); return lin(p[int(h*9.99)]); }
	vec3 p[6]=vec3[](vec3(.20,.25,.34),vec3(.18,.18,.19),vec3(.38,.33,.24),vec3(.28,.31,.36),vec3(.33,.27,.21),vec3(.26,.29,.22)); return lin(p[int(h*5.99)]);
}
vec3 shade(vec4 col,vec2 frag,float zombie,float blood){
	vec3 c=lin(col.rgb); float s=v_slot.x; float part=v_slot.y;
	if(s<1.5&&s>.5) c=mix(v_skin,vec3(dot(v_skin,vec3(.33)))*vec3(.82,.92,.70)*.78,zombie*.82);
	else if(s<2.5&&s>1.5) c=v_hair;
	else if(s>2.5&&s<3.5){ c=part<.5?v_top:(part<1.5?v_leg:(part<2.5?v_shoe:v_top*.8)); }
	else if(s>4.5&&zombie>.5) c*=.7;
	vec3 q=g_cut.w>1.5?v_o:floor(v_o*PX)/PX; float n=texture(g_noise,vec2(q.x+q.z*.7,q.y)*1.9).a; float n2=texture(g_noise,vec2(q.x*1.3-q.z,q.y)*.62+v_app.x*3.1).g;
	c*=.72+.5*n; c=mix(c,c*vec3(.55,.48,.40),zombie*smoothstep(.45,.62,n2)*.8);
	float bl=smoothstep(1.02-blood*.6,1.08-blood*.6,n2+.25*n); c=mix(c,vec3(.13,.012,.01),bl*.9*step(.01,blood));
	return c;
}
