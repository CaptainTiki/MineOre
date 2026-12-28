shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
void fragment(){
 ALBEDO=pow(max(COLOR.rgb, vec3(.001)),vec3(2.2))*(COLOR.a*5.0);
}
