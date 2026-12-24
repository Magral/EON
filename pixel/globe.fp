#version 140
in vec3 v_world;
in vec3 v_normal;
in vec4 v_color;
uniform constants {
 vec4 focus;
 vec4 sector_mode;
 vec4 material_field;
 highp vec4 sector_colors[32];
};
uniform sampler2D geographic_material;
out vec4 fragColor;
vec2 kind(float a){return vec2(step(.1,a),step(.51,a));}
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
 vec3 ink=v_color.rgb;
 if (material_field.x>.5 && sector_mode.x<.5) {
  vec2 uv=vec2(fract(atan(radial.x,radial.z)/6.28318530718+.5),
               asin(clamp(radial.y,-1.,1.))/3.14159265359+.5);
  vec4 raw=texture(geographic_material,uv);
  ivec2 size=textureSize(geographic_material,0);
  vec4 nearest=texelFetch(geographic_material,clamp(ivec2(uv*vec2(size)),ivec2(0),size-ivec2(1)),0);
  // Geographic RGB can replace the existing mesh material only when
  // both sampled masks agree. No shoreline or ice reclassification.
  if(all(equal(kind(raw.a),kind(v_color.a))) &&
     all(equal(kind(nearest.a),kind(v_color.a))) &&
     abs(raw.a-v_color.a)<.048 && abs(raw.a-nearest.a)<.035) ink=raw.rgb;
 }
 vec3 col=ink*(.62+.72*diffuse)+ink*vec3(.075,.12,.17)*(1.0-diffuse);
 float gleam=pow(max(0.0,dot(reflect(-sun,n),eye)),24.0)*water;
 col+=gleam*vec3(.10,.19,.175);
 col=mix(col,vec3(.28,.50,.61),haze*(.475-water*.115-ice*.09));
 if (sector_mode.x>0.5) {
  // Exactly one modeled 16x8 sector. Use the same longitude/latitude
  // convention as the GUI region picker; never interpolate values.
  const float pi=3.141592653589793;
  float longitude=atan(radial.x,radial.z);
  float latitude=asin(clamp(radial.y,-1.0,1.0));
  int x=int(floor(fract(longitude/(2.0*pi)+0.5)*16.0));
  int y=clamp(int(floor((0.5-latitude/pi)*8.0)),0,7);
  int key=y*16+x;
  highp uint packed_color=uint(sector_colors[key/4][key%4]);
  vec3 ink=vec3((packed_color>>16u)&255u,(packed_color>>8u)&255u,packed_color&255u)/255.0;
  // Modulate only brightness with the real cell relief/material so hue
  // remains the selected measurement, not vegetation or a disaster tint.
  float relief=dot(v_color.rgb,vec3(0.25,0.65,0.10));
  float light=0.63+0.20*diffuse+0.30*relief;
  col=ink*light;
 }
 fragColor=vec4(col,1.0);
}
