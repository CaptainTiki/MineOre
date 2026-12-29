shader_type spatial;
render_mode cull_disabled;
uniform vec3 rock : source_color;
uniform vec3 grit : source_color;
uniform vec3 vein : source_color;
uniform int biome=0;
varying vec3 pos;
float hash(vec2 p){
 vec3 t=fract(p.xyx*vec3(.1031,.103,.0973));
 t+=dot(t,t.yzx+33.33);
 return fract((t.x+t.y)*t.z);
}
void vertex(){pos=VERTEX;}
void fragment(){
 vec3 n=normalize(cross(dFdy(VERTEX),dFdx(VERTEX)));
 if(dot(n,VIEW)<0.)n=-n;
 NORMAL=n;
 vec3 w=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
 // Project grit onto the dominant face to avoid stretching it up a wall.
 vec2 wall_uv=abs(w.x)>abs(w.z)?pos.zy:pos.xy;
 vec2 q=floor((w.y>.74?pos.xz:wall_uv)*6.);
 float grain=hash(q);
 float patch=hash(floor(q/3.));
 float wall=1.-smoothstep(.70,.78,w.y);
 float trail=(1.-wall)*(1.-smoothstep(.93,.988,w.y));
 float shade=clamp(COLOR.r*.94+grain*.092+patch*.108-.038,0.,1.);
 vec3 ground=mix(rock,grit,shade*shade);
 // Pale scree on inclines contrasts with the dark, cross-bedded basalt.
 ground=mix(ground,grit*vec3(1.16,1.05,.94),trail*.65);
 float bed=pos.y*.64+dot(pos.xz,vec2(.047,.032))+COLOR.r*2.+COLOR.g*.5;
 bed+=.075*(patch-.5)+.035*(grain-.5);
 float band=hash(vec2(floor(bed),29.));
 float seam=smoothstep(.84,.97,fract(bed))*step(.58,band);
 vec3 basalt=mix(rock,grit,.025+.31*band*band+.21*seam);
 basalt*=.72+.40*smoothstep(.08,.53,fract(bed));
 ground=mix(ground,basalt,wall);
 ground*=.77+.17*grain+.18*step(.9,patch)+.19*step(.981,grain);
 float f=abs(COLOR.g-.52+(patch-.5)*.019);
 float fleck=(.11+.51*step(.8,grain))*smoothstep(.022,.008,f);
 if(biome==1 || biome==3)fleck+=.71*smoothstep(.009,.003,f);
 ALBEDO=ground;
 ROUGHNESS=biome==2?.44:.89;
 EMISSION=ground*.078+vein*fleck*smoothstep(.994,1.,w.y);
}
