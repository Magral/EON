#version 140
in vec3 v_world;
in vec3 v_normal;
in vec4 v_color;
uniform constants {
 vec4 focus;
};
out vec4 fragColor;
void main(){
 vec3 n=normalize(v_normal);
 vec3 radial=normalize(v_world);
 vec3 eye=normalize(focus.xyz);
 vec3 up=vec3(0,1,0);
 vec3 sun=normalize(eye*.68+normalize(cross(up,eye))*(-.84)+up*.97);
 float diffuse=max(0.0,dot(n,sun));
 float haze=pow(1.0-max(0.0,dot(radial,eye)),4.2);
 float ice=step(.51,v_color.a);
 float water=1.0-step(.1,v_color.a);
 vec3 col=v_color.rgb*(.62+.72*diffuse)+v_color.rgb*vec3(.075,.12,.17)*(1.0-diffuse);
 float gleam=pow(max(0.0,dot(reflect(-sun,n),eye)),24.0)*water;
 col+=gleam*vec3(.10,.19,.175);
 col=mix(col,vec3(.28,.50,.61),haze*(.475-water*.115-ice*.09));
 fragColor=vec4(col,1.0);
}
