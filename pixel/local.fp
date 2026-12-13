#version 140
in vec4 v_color;
in vec3 v_world;
uniform constants { vec4 flow_time; };
out vec4 fragColor;
float grain(vec2 p){return fract(sin(dot(p,vec2(23.17,71.94)))*43758.54);}
void main(){
 float water=1.0-smoothstep(.08,.99,v_color.a);
 vec2 p=v_world.xz;
 vec2 pix=vec2(p.x+v_world.y*.48,p.y-v_world.y*.35);
 float fend=1.0-smoothstep(.062,.127,max(fwidth(pix.x),fwidth(pix.y)));
 float g=(grain(floor(pix*12.7))-.5)*fend;
 float rough=grain(floor(pix*4.65))-.5;
 float bank=smoothstep(.29,.57,v_color.g)*(1.0-smoothstep(.19,.41,v_color.r));
 float time=flow_time.x;
 float bend=sin(p.x*.28+p.y*.17)*1.3+sin(p.x*.83-p.y*.428)*.62;
 float wave=sin(p.y*3.4+p.x*.73-time*1.47+bend);
 float second=sin(p.y*1.77-p.x*.47-time*.91+sin(p.x*.307));
 float spread=smoothstep(.24,.91,.53+.26*sin(p.x*.49+p.y*.72-time*.30)+.11*second);
 float crest=smoothstep(.77,1.0,wave)*spread*(.43+.50*grain(floor(p*1.85)));
 vec3 col=v_color.rgb*(1.025+.17*g+.10*rough);
 col+=water*(crest*.158+wave*.010)*vec3(.62,1.0,1.09);
 col+=bank*(1.0-water)*vec3(.005,.023,-.006);
 float light=sin(p.x*.025+p.y*.018)*.035+1.01;
 col*=light;
 float depth=max(0.0,flow_time.y-p.y-24.0);
 float haze=smoothstep(0.0,99.0,depth)*(.18+.05*sin(p.x*.035+p.y*.038+time*.10));
 fragColor=vec4(clamp(mix(col,vec3(.47,.68,.74),haze*flow_time.z),0.0,1.0),flow_time.w);
}
