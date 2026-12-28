shader_type canvas_item;
// Upscale with hard, evenly sized pixels at any zoom, then limit the palette with an ordered dither.
uniform float levels=38.; uniform float sat=.96; uniform vec3 grade=vec3(1.); uniform float hurt=0.; uniform float grain=.009; uniform float vig=0.; uniform float desat=0.;
uniform vec2 shift=vec2(0.); // slides the picture by a fraction of a pixel
uniform vec2 org=vec2(0.);   // world anchor of the pixel grid: grain and dither stick to the ground
uniform vec4 hero=vec4(-999.,0.,1.,1.); // centre and half size of the followed character, which must not slide
vec3 retro(vec3 c,vec2 cell){
	 float l=dot(c,vec3(.3,.59,.11)); c=mix(vec3(l),c,sat*(1.-desat))*grade;
	c=(c-.5)*1.025+.516; float n=fract(sin(dot(mod(cell+org,1024.),vec2(12.9898,78.233)))*43758.5453); c+=(n-.5)*grain;
	int m[16]=int[](0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5); ivec2 i=ivec2(mod(cell+org,4.)); float b=(float(m[i.y*4+i.x])+.5)/16.-.5;
	return floor(max(c,0.)*levels+b*.55+.5)/levels;
}
void fragment(){
	vec2 sz=1./TEXTURE_PIXEL_SIZE; vec2 p=UV*sz-.5; p+=shift*smoothstep(1.,2.2,length((p-hero.xy)/hero.zw)); vec2 a=floor(p); vec2 f=clamp((p-a-.5)/max(fwidth(p),vec2(.0001))+.5,0.,1.);
	vec3 p00=retro(texture(TEXTURE,(a+.5)/sz).rgb,a);
	vec3 p10=retro(texture(TEXTURE,(a+vec2(1.5,.5))/sz).rgb,a+vec2(1.,0.));
	vec3 p01=retro(texture(TEXTURE,(a+vec2(.5,1.5))/sz).rgb,a+vec2(0.,1.));
	vec3 p11=retro(texture(TEXTURE,(a+1.5)/sz).rgb,a+vec2(1.));
	vec3 c=mix(mix(p00,p10,f.x),mix(p01,p11,f.x),f.y);
	vec2 q=UV-.5; float v=dot(q,q); c*=1.-vig*smoothstep(.12,.62,v); c=mix(c,vec3(.22,.01,.01),hurt*smoothstep(.06,.5,v));
	COLOR=vec4(c,1.);
}
