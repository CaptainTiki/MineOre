shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
void fragment(){
 vec3 ink=pow(max(COLOR.rgb,vec3(0.001)),vec3(2.2));
 ALBEDO=ink;
 ROUGHNESS=0.63;
 float edge=pow(1.0-max(dot(NORMAL,VIEW),0.0),3.5);
 EMISSION=ink*(UV.x+0.045)+edge*vec3(0.06,0.116,0.15);
}
