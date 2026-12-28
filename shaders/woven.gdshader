shader_type spatial;
render_mode cull_disabled,specular_disabled;
#include "common.gdshaderinc"
uniform vec3 base=vec3(.21,.055,.037);
void fragment(){
	vec2 uv=floor(UV*vec2(106.,76.))/vec2(106.,76.);
	vec2 q=abs(uv-.5);
	float edge=min((.5-q.x)*1.4,.5-q.y);
	float thread=mod(uv.x*106.+uv.y*76.,2.);
	vec3 wool=base*(.8+.16*thread);
	vec3 ivory=vec3(.47,.35,.21);
	float border=(1.-step(.115,edge))*step(.032,edge);
	vec2 motif=abs(fract(uv*vec2(9.,7.))-.5);
	float flower=1.-step(.31,motif.x+motif.y);
	wool=mix(wool,ivory,.33*flower+.2*border);
	float diamonds=abs(q.x+q.y-.245);
	wool=mix(wool,ivory,.66*(1.-step(.018,diamonds)));
	if(edge<.023||abs(edge-.125)<.013||abs(edge-.047)<.009) wool=ivory*.67;
	ALBEDO=enc(wool*(.84+.25*h21(uv))); ROUGHNESS=1.;
}
