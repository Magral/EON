#version 140
// Editorial field plates: foreground marks carry the particular weather,
// background silhouettes supply scale. No inferred biome, people or property.
in highp vec2 var_texcoord0;
out vec4 out_fragColor;
uniform fs_uniforms { highp vec4 hazard_view; };

float ink(vec2 p){
    vec3 n=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
    n+=dot(n,n.yzx+33.33);
    return fract((n.x+n.y)*n.z);
}
float grain(vec2 p){
    vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);
    return mix(mix(ink(i),ink(i+vec2(1.,0.)),u.x),
               mix(ink(i+vec2(0.,1.)),ink(i+vec2(1.)),u.x),u.y);
}
float wash(vec2 p){
    return grain(p)*.54+grain(p*2.08+4.3)*.28+grain(p*4.29+12.)*.13+grain(p*9.1)*.05;
}
float line(float d,float w,float aa){return 1.-smoothstep(w,w+aa,abs(d));}
float below(float y,float z,float aa){return smoothstep(-aa,aa,z-y);}
float fissures(vec2 p){
    vec2 base=floor(p),f=fract(p);float a=9.,b=9.;
    for(int i=-1;i<=1;i++) for(int j=-1;j<=1;j++){
        vec2 q=vec2(float(i),float(j));
        vec2 v=q+.14+.72*vec2(ink(base+q),ink(base+q+11.))-f;
        float d=dot(v,v);b=min(b,max(a,d));a=min(a,d);
    }
    return b-a;
}
void main(){
    vec2 p=var_texcoord0;float y=p.y,a=hazard_view.z,k=hazard_view.x*37.;
    float mode=hazard_view.y,force=hazard_view.w;
    float aa=max(.0006,fwidth(y)),x=(p.x-.5)*a;
    float sunX=(.23+.46*fract(k+.27)-.5)*a;
    vec2 sky=vec2(x+k,y);
    float daub=wash(sky*vec2(3.2,5.));
    float tooth=grain(sky*vec2(123.,119.));
    vec3 zen,glow,far,middle,fore,mark;
    if(mode<2.5){ // heat (suspended bands of air), drought (inked earth)
        zen=mode<1.5?vec3(.52,.19,.31):vec3(.43,.39,.39);
        glow=mode<1.5?vec3(1.,.75,.39):vec3(1.,.78,.50);
        far=vec3(.77,.42,.33);middle=vec3(.59,.27,.25);
        fore=vec3(.25,.14,.21);mark=vec3(.98,.61,.29);
    }else if(mode<3.5){ // ice fronts
        zen=vec3(.12,.25,.49);glow=vec3(.78,.93,.95);
        far=vec3(.48,.65,.79);middle=vec3(.27,.44,.61);
        fore=vec3(.10,.23,.37);mark=vec3(.83,.97,.99);
    }else if(mode<4.5){ // high, broken water
        zen=vec3(.17,.30,.39);glow=vec3(.75,.84,.73);
        far=vec3(.36,.57,.60);middle=vec3(.17,.43,.47);
        fore=vec3(.065,.23,.28);mark=vec3(.79,.94,.83);
    }else if(mode<5.5){ // fire and ember
        zen=vec3(.19,.12,.24);glow=vec3(.99,.52,.21);
        far=vec3(.59,.28,.25);middle=vec3(.35,.15,.21);
        fore=vec3(.13,.085,.15);mark=vec3(1.,.82,.38);
    }else if(mode<6.5){ // rain veils
        zen=vec3(.11,.14,.29);glow=vec3(.75,.76,.76);
        far=vec3(.36,.43,.57);middle=vec3(.22,.31,.44);
        fore=vec3(.10,.17,.28);mark=vec3(.73,.83,.88);
    }else{ // pale daylight through airborne debris, not a local eruption
        zen=vec3(.18,.17,.28);glow=vec3(.78,.68,.59);
        far=vec3(.48,.43,.48);middle=vec3(.32,.33,.41);
        fore=vec3(.15,.16,.22);mark=vec3(.76,.70,.65);
    }
    float light=exp(-abs(x-sunX)*1.7);
    vec3 col=mix(glow,zen,smoothstep(.35,1.05,y+daub*.07));
    float gy=.65+.11*fract(k*.34);
    vec2 disk=vec2(x-sunX,y-gy);
    float radius=.10+.025*fract(k);
    if(mode<3.5 || mode>6.5){
        col=mix(col,glow+.12,.40*exp(-dot(disk,disk)*13.));
        col=mix(col,min(vec3(1.),glow+vec3(.22,.23,.18)),
            (1.-smoothstep(radius-aa,radius+aa,length(disk)))*(mode>6.5?.52:.94));
    }
    float cloud=wash(vec2(x*2.7+k,y*11.+daub*.85));
    if(mode<2.5){
        float gauze=smoothstep(.44,.67,cloud)*smoothstep(.40,.55,y);
        col=mix(col,mix(far,glow,.54),gauze*.62);
    }else if(mode>4.5){
        float ceiling=.60+.18*wash(vec2(x*3.+k,y*2.))+x*.12;
        float under=smoothstep(ceiling-.12,ceiling+.12,y+(cloud-.5)*.24);
        col=mix(col,mix(zen,middle,.4*cloud),(.38+.55*cloud)*under);
    }
    float air=mode<1.5?.026*(grain(vec2(x*4.+k,y*49.))-.5):0.;
    float u=x+air;
    float r1=.47+.12*wash(vec2(u*3.1+k*.8,4.2))+.033*sin(u*8.+k);
    float r2=.35+.13*wash(vec2(u*7.9+k,1.))-.053*sin(u*4.1+k);
    float r3=.23+.089*wash(vec2(u*13.+k,7.))+.047*sin(u*4.6+k*.8);
    float cuts=wash(vec2(x*10.+(y-r1)*8.+k,y*13.));
    col=mix(col,mix(far,glow,.13+.27*light+.21*cuts),below(y,r1,aa));
    col=mix(col,mix(middle,far,.18+.34*cuts+.12*light),below(y,r2,aa));
    col=mix(col,mix(fore,middle,.22+.38*daub),below(y,r3,aa));
    if(mode<1.5){ // narrow shelves of mirage cut across ridge silhouettes
        float bed=r2+.016*sin(x*18.+k);
        float lace=grain(vec2(x*6.+k,y*144.));
        float shimmer=smoothstep(.50,.85,lace)*exp(-abs(y-bed)*17.);
        col=mix(col,glow,shimmer*(.38+.28*light));
        float ledge=line(y-r3-.005*sin(x*45.),0.,aa)*smoothstep(.27,.66,cuts);
        col=mix(col,mark,ledge*.58);
        if(y<r3){float strata=wash(vec2(x*7.+k,(y-r3)*65.));
            col=mix(col,middle,smoothstep(.55,.74,strata)*.43);}

        // The near scree breaks the postcard-like stack of parallel ridges;
        // angular planes lead the eye back toward the trembling bright shelf.
        float side=sunX>0.?-1.:1.;
        float t=clamp(.5+side*x/a,0.,1.);
        float lip=.022+.30*t*t*t+.050*grain(vec2(x*9.+k,1.))+
            .015*grain(vec2(x*34.+k,1.));
        if(y<lip+aa){
            float fracture=wash(vec2(x*20.+y*28.+k,y*31.));
            float plane=smoothstep(.35,.68,fracture-.55*(lip-y));
            vec3 shale=mix(vec3(.16,.105,.18),vec3(.43,.23,.24),.22+.61*plane);
            float seam=line(y-lip+.012+.018*fracture,.003,aa);
            shale=mix(shale,vec3(.86,.43,.28),seam*(.12+.55*plane));
            col=mix(col,shale,below(y,lip,aa));
        }
    }else if(mode<2.5 && y<r3){
        float depth=.27+max(0.,r3-y)*2.8;
        vec2 earth=vec2((x+k*.03)*8./depth,1.7/depth);
        float v=fissures(earth+daub*.15);
        col=mix(middle*.85,mark,.27+.38*cuts);
        col=mix(col,glow,.73*(1.-smoothstep(.028,.075,abs(v-.094))));
        col=mix(col,fore*.70,1.-smoothstep(.025,.081,v));
    }else if(mode>2.5 && mode<3.5){
        float shelf=mix(r1,r2,smoothstep(-aa,aa,r2-y));
        float ice=below(y,shelf,aa)*smoothstep(.38,.77,cuts+(y-shelf)*4.);
        col=mix(col,mark,.86*ice);
        if(y<r3){
            float shard=wash(vec2((x+.86*y)*27.+k,y*4.1));
            float facet=smoothstep(.51,.58,shard+(y-r3)*.76);
            col=mix(col,mix(far,mark,daub),facet*.81);
        }
    }else if(mode>3.5 && mode<4.5){
        float tip=.38+.07*sin(x*5.7+k)+.062*wash(vec2(x*11.+k,7.));
        float wx=x+k*.10;
        float cut=wash(vec2(wx*5.+y*4.,y*19.));
        float ribbon=sin(72.*y+5.4*cut+wx*3.);
        vec3 water=mix(fore,middle,.24+.61*cut);
        water=mix(water,mark,.77*smoothstep(.77,1.,ribbon)*smoothstep(.38,.63,cut));
        water=mix(water,glow,.83*(1.-smoothstep(.002,.021,abs(y-tip))));
        col=mix(col,water,below(y,tip,aa));
    }else if(mode>4.5 && mode<5.5){
        float lick=wash(vec2(x*18.+daub*1.1+k,y*5.3));
        float band=r2+.018+.13*smoothstep(.47,.77,lick);
        float fire=below(y,band,aa)*smoothstep(r2-.035,r2+.009,y);
        vec3 flame=mix(vec3(.99,.29,.08),mark,1.-smoothstep(r2,band+.01,y));
        col=mix(col,flame,fire*(.58+.42*lick));
        vec2 emb=vec2((x-.3*y)*47.+k,y*47.);
        float mote=1.-smoothstep(.025,.115,length(fract(emb)-.5));
        col+=mark*mote*smoothstep(.76,.95,ink(floor(emb)))*smoothstep(.30,.46,y);
    }else if(mode>5.5 && mode<6.5){
        float shaft=wash(vec2((x-.51*y)*7.+k,y*1.3));
        float strokes=grain(vec2((x-.51*y)*112.+k,y*6.));
        col=mix(col,mark,smoothstep(.38,.70,shaft)*(.19+.28*smoothstep(.63,.91,strokes))
            *smoothstep(.15,.39,y)*(1.-smoothstep(.76,.94,y)));
    }else if(mode>6.5){
        float ash=wash(vec2(x*3.9+k,y*31.+daub));
        col=mix(col,middle,smoothstep(.51,.76,ash)*.45*smoothstep(.31,.67,y));
        vec2 speck=vec2(x*58.+k,y*42.);float g=ink(floor(speck));
        col=mix(col,mark,.52*smoothstep(.70,.95,g)*(1.-smoothstep(.07,.20,length(fract(speck)-.5))));
    }
    // Archival severity nudges contrast, never converts it to a count or loss.
    col=(col-.45)*(.98+.075*force)+.45;
    col+=(tooth-.5)*.027;
    col*=1.-.086*dot((p-.5)*1.35,(p-.5)*1.35);
    out_fragColor=vec4(clamp(col,0.,1.),1.);
}
