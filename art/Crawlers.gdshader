shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
varying float hit;
varying float elite;
void vertex(){
 float f=TIME*15.0+INSTANCE_CUSTOM.r*6.28;
 float m=UV.y;
 hit=INSTANCE_CUSTOM.g;
 elite=INSTANCE_CUSTOM.b;
 if(abs(m)>1.5){
   VERTEX.y+=sin(f*1.6)*abs(VERTEX.x)*0.34;
 }else if(abs(m)>0.5){
   float toe=max(0.0,1.0-VERTEX.y*1.58);
   VERTEX.z+=sin(f)*m*0.22*toe;
   VERTEX.y+=max(0.,cos(f)*m)*0.2*toe;
 }else{
   VERTEX.y+=0.019*sin(f*2.0);
 }
}
void fragment(){
 vec3 ink=pow(max(COLOR.rgb,vec3(0.001)),vec3(2.2));
 ALBEDO=ink;
 ROUGHNESS=0.42;
 float edge=pow(1.0-max(dot(NORMAL,VIEW),0.0),3.5);
 EMISSION=ink*(UV.x+0.09)+vec3(0.22,0.11,0.32)*edge+vec3(.97,.48,.22)*hit;
 EMISSION+=elite*vec3(1.0,.58,.08)*(edge*2.2+.16+.06*sin(TIME*6.0));
}
