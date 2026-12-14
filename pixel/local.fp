#version 140
in vec4 v_color;
in vec3 v_world;
uniform constants { vec4 flow_time; vec4 surface_air; };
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
 // Two wave directions break the crests into short glints rather than lines
 // spanning the bay. World coordinates keep the pattern continuous at seams.
 float bend=sin(p.x*.41+p.y*.19)*1.15+sin(p.x*.83-p.y*.428)*.58;
 float wave=sin(p.y*2.85+p.x*.78-time*1.24+bend);
 float second=sin(p.y*1.77-p.x*.47-time*.81+sin(p.x*.307));
 float cross_wave=sin(p.x*1.07+p.y*.57+second*.94+time*.23);
 float envelope=smoothstep(.19,.89,cross_wave)*smoothstep(-.30,.71,second);
 float aaw=1.0-smoothstep(.12,.31,max(fwidth(p.x),fwidth(p.y)));
 float crest=smoothstep(.78,.97,wave)*envelope*aaw;
 vec3 col=v_color.rgb*(1.025+.17*g+.10*rough);
 col+=water*(crest*.117+(wave*.006+second*.005)*aaw)*vec3(.66,1.0,1.10);
 col+=bank*(1.0-water)*vec3(.005,.023,-.006);
 float light=sin(p.x*.025+p.y*.018)*.035+1.01;
 col*=light;
 float humid=smoothstep(.35,.76,surface_air.x);
 float warmth=smoothstep(.47,.80,surface_air.y);
 float depth=max(0.0,flow_time.y-p.y);
 float distant=smoothstep(17.0,63.0,depth);
 float ribbons=.5+.5*sin(p.x*.095+p.y*.074-time*.27+sin(p.y*.056)*1.3);
 float low=1.0-smoothstep(0.3,9.0,v_world.y-surface_air.z);
 float haze=distant*mix(.10,.24,humid)
     +smoothstep(27.0,54.0,depth)*low*humid*(.018+ribbons*.095);
 vec3 dust=mix(vec3(.58,.65,.71),vec3(.76,.67,.53),warmth);
 vec3 mist=mix(dust,vec3(.48,.69,.74),humid);
 fragColor=vec4(clamp(mix(col,mist,haze*flow_time.z),0.0,1.0),flow_time.w);
}
