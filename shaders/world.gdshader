shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "common.gdshaderinc"
varying flat vec3 v_tag; // kind, storey, building
varying flat int v_layer;
varying vec3 v_w;
varying vec3 v_n;
varying flat float cut_height;
void vertex(){
	v_tag=vec3(floor(UV2.x/10.+.001),mod(UV2.x,10.),UV2.y);
	v_layer=int(COLOR.a*255.+.5); v_w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; v_n=NORMAL;
	bool mine=abs(v_tag.z-g_cut.x)<.5;
	cut_height=0.;
	if(!IN_SHADOW_PASS && mine){
		if(v_tag.x>1.5 || (v_tag.y>g_cut.y+.5 && g_cut.z<.5)) VERTEX=vec3(0.);
		else if(v_tag.x>.5 && abs(v_tag.y-g_cut.y)<.5){
			vec4 section=textureLod(g_section,(floor(UV)+.5)/g_size,0.);
			cut_height=fract(UV.x)<.25?section.b:section.g;
		}
	}
	if(v_layer==29 && (IN_SHADOW_PASS || cut_height<.05)) VERTEX=vec3(0.);
}
void fragment(){
	float base=v_tag.y*3.; bool mine=abs(v_tag.z-g_cut.x)<.5;
	if(!IN_SHADOW_PASS){
		if(mine && g_cut.z>.5 && v_tag.y>g_cut.y+.5 && texture(g_section,v_w.xz/g_size).r>.5) discard;
		if(cut_height>.05 && v_layer!=29 && v_w.y>base+cut_height-.016) discard;
	} else if(v_layer==26 || v_layer==29) discard;
	vec2 uv=UV;
	if(v_tag.x>.5 && v_tag.x<1.5){
		uv=abs(v_n.y)>.5?v_w.xz:(abs(v_n.z)>.5?vec2(v_w.x,-v_w.y):vec2(v_w.z,-v_w.y));
	}
	vec3 tint=lin(COLOR.rgb); float inn=indoor(v_w);
	if(v_layer>=26){
		// 26 glass, 27 lit glass, 28 plain paint
		if(v_layer>=28) ALBEDO=tint*(.86+.28*texture(g_noise,v_w.xz*.9+v_w.y*.7).a);
		else { float s=step(.55,fract((uv.x+uv.y*.7)*1.1+.2))*step(fract((uv.x+uv.y*.7)*1.1+.2),.78); ALBEDO=mix(tint,tint*1.7+.02,s*.6); if(v_layer==27) EMISSION=vec3(1.,.72,.36)*1.1; }
	} else {
		vec3 g=grain(uv,v_layer); ALBEDO=tint*mix(vec3(1.),g,.85);
		if(v_tag.x<.5) ALBEDO*=.9+.2*texture(g_noise,v_w.xz*.13).r;
		else {
			float n=texture(g_noise,vec2(v_w.x+v_w.z,v_w.y)*vec2(.21,.09)).r; float ex=1.-step(.5,inn);
			ALBEDO*=mix(1.,.72+.4*n,.8); ALBEDO*=mix(1.,smoothstep(-.1,.5,v_w.y-base),.35);
			if(v_tag.x<1.5 && abs(v_n.y)<.5){
				float h=v_w.y-base;
				// Skirting board, narrow highlight, age along the plaster.
				float skirt=1.-step(.145,h);
				ALBEDO=mix(ALBEDO,ALBEDO*vec3(.5,.46,.39),skirt*inn);
				if(h>.125 && h<.16) ALBEDO=mix(ALBEDO,vec3(.29,.255,.22),.68*inn);
				float mark=texture(g_noise,uv*vec2(.42,.15)).r;
				ALBEDO*=1.-.19*max(inn,.35)*smoothstep(.55,.78,mark)*(1.-smoothstep(.0,1.34,h));
			}
			// creeping vines and stains as the world ages
			float vine=step(1.-g_env.z*.42,texture(g_noise,vec2(v_w.x+v_w.z,v_w.y*.6)*.31).g+(.25-.12*(v_w.y))*g_env.z);
			ALBEDO=mix(ALBEDO,lin(vec3(.27,.33,.15))*grain(uv*1.7,0),vine*ex*step(.2,g_env.z));
		}
	}
	vec3 nn=normalize(v_n);
	if(!FRONT_FACING&&v_tag.x>.5){ ALBEDO=vec3(.012,.011,.012); EMISSION=vec3(0.); NORMAL=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz); }
	else {
		if(v_tag.x>1.5){ float sn=smoothstep(.0,.25,g_env.x-(.5-.5*texture(g_noise,v_w.xz*.2).g)*.7)*step(.25,nn.y); ALBEDO=mix(ALBEDO,vec3(.50,.55,.62)*(.9+.2*texture(g_noise,v_w.xz*.8).a),sn); }
		ALBEDO*=mix(1.,.62,g_env.y*step(1.5,v_tag.x));
	}
	if(mine && v_tag.x<.5 && v_tag.y>=g_cut.y-.5){
		float here=texture(g_section,v_w.xz/g_size).r;
		if(g_cut.z>.5 && v_tag.y>g_cut.y+.5) here=1.;
		ALBEDO=mix(mix(vec3(.047,.049,.051),ALBEDO,.14),ALBEDO,here);
	}
	ROUGHNESS=1.; AO=v_tag.x>1.5?1.:mix(1.,.61,inn); AO_LIGHT_AFFECT=0.;
	ALBEDO=enc(ALBEDO); EMISSION=enc(EMISSION);
}
