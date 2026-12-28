shader_type sky;
uniform vec3 zenith : source_color;
uniform vec3 dusk : source_color;
uniform vec3 mist : source_color;
uniform vec3 globe : source_color;
uniform float orbit=0.0;
float hash(vec2 p){
 vec3 p3=fract(p.xyx*vec3(0.1031,0.1030,0.0973));
 p3+=dot(p3,p3.yzx+33.33);
 return fract((p3.x+p3.y)*p3.z);
}
float cloud(vec2 v){
 vec2 p=floor(v), f=fract(v);
 f=f*f*(3.0-2.0*f);
 return mix(mix(hash(p),hash(p+vec2(1.,0.)),f.x),mix(hash(p+vec2(0.,1.)),hash(p+1.),f.x),f.y);
}
void sky(){
 vec3 d=EYEDIR;
 float y=max(0.,d.y);
 vec3 shade=mix(zenith,dusk,exp(-y*3.85));
 shade=mix(shade,mist,exp(-y*11.0)*0.83);
 vec2 coord=vec2(atan(d.x,-d.z),asin(clamp(d.y,-1.,1.)));
 vec2 a=coord*vec2(2.,5.1)+vec2(4.,0.6);
 float dust=cloud(a)+cloud(a*3.)*.48+cloud(a*8.)*.22;
 shade+=mix(dusk,globe,0.66)*max(0.,dust-.76)*.31*smoothstep(0.,.19,y);
 vec2 star=coord*132.;
 float lum=hash(floor(star));
 shade+=vec3(0.7,0.94,1.)*(1.-smoothstep(0.,.24,length(fract(star)-.5)))*step(.961,lum)*(.65+2.3*step(.996,lum))*smoothstep(.065,.42,y);
 vec3 center=normalize(vec3(-.36+orbit,.324,-1.));
 vec3 right=normalize(cross(center,vec3(0,1,0)));
 vec3 up=cross(right,center);
 vec2 xy=vec2(dot(d,right),dot(d,up))/.207;
 float r=length(xy);
 if(dot(d,center)>0.){
  float flare=exp(-abs(r-1.)*9.3);
  shade+=globe*(flare*.32+.1*exp(-r));
  float z=sqrt(max(0.,1.-r*r));
  float band=xy.y*.93-xy.x*.368;
  float x=xy.x*.93+xy.y*.368;
  float rr=length(vec2(x,band*6.3));
  if(r<1.){
   vec3 n=vec3(xy,z);
   float h=band*10.+cloud(xy*5.)*.29+cloud(xy*17.)*.071;
   float b=.54+cloud(vec2(h*.48,5.))*.43+sin(h*20.)*.04+sin(h*6.3)*.07;
   float light=pow(max(0.,dot(n,normalize(vec3(.87,.52,-.18)))),.62);
   float shadow=1.-.44*smoothstep(-.18,-.15,band)*smoothstep(.06,.01,band);
   vec3 surface=mix(zenith*2.4+globe*.107,globe*b*1.48,light*shadow);
   shade=mix(shade,surface+vec3(.85,.81,1.)*pow(1.-z,3.)*(.27+light),smoothstep(0.,.20,y));
  }
  if(rr>1.22&&rr<2.24&&(r>=1.||band<0.)){
   float grain=cloud(vec2(rr*36.,0.));
   float rings=.33+.24*grain+.19*sin(rr*77.)+.12*sin(rr*27.);
   rings*=1.-.86*smoothstep(1.82,1.85,rr)*smoothstep(1.92,1.88,rr);
   shade=mix(shade,mix(globe,vec3(1.),.38),rings*smoothstep(2.24,2.05,rr)*smoothstep(.01,.19,y));
  }
 }
 float sun=distance(d,normalize(vec3(.813,.185,-.72)));
 shade+=vec3(1.,.48,.16)*(.211*exp(-sun*6.)+.92*exp(-sun*22.)+3.2*(1.-smoothstep(.034,.037,sun)));
 float moon=distance(d,normalize(vec3(.28,.205,-1.)));
 shade+=globe*(.13*exp(-moon*19.)+.67*(1.-smoothstep(.032,.034,moon)));
 COLOR=shade;
}
