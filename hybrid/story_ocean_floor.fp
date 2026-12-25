#version 140
in highp vec2 var_texcoord0;
out vec4 out_fragColor;
uniform fs_uniforms { highp vec4 floor_parameters; highp vec4 floor_shape; highp vec4 surface_optics; };
float S(float x){return smoothstep(0.,1.,clamp(x,0.,1.));}
float hash(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);vec2 t=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),t.x),mix(hash(i+vec2(0,1)),hash(i+1.),t.x),t.y);}
float bed(float x){
    return floor_shape.x+floor_shape.y*cos(x*6.2831853+floor_shape.z)+
      .018*cos(x*15.707963-1.6*floor_shape.z);
}
float caustics(vec2 q,float t,float k){
    float f=sin(q.x*13.0+sin(q.y*8.6-t*.41+k)*1.6+t*.36);
    float g=sin(q.x*8.5+q.y*16.+sin(q.x*4.+t*.35)*2.+k);
    return pow(1.-min(1.,abs(f*g)),7.)*(.44+.56*n(q*7.+k));
}
void main(){
    vec2 p=var_texcoord0;
    float k=floor_parameters.x, t=floor_parameters.y, aspect=floor_parameters.z;
    float depth=floor_parameters.w;
    float aa=max(.0006,fwidth(p.y)*.95);
    float crest=floor_shape.w+.010*sin(p.x*24.+k+t*.11)+.004*sin(p.x*51.-t*.30);
    float ydist=max(0.,crest-p.y);
    float attenuation=exp(-ydist*(2.15+1.6*depth));
    vec3 shallow=mix(vec3(.156,.503,.495),vec3(.132,.376,.509),depth);
    vec3 deep=mix(vec3(.011,.078,.109),vec3(.009,.051,.098),depth);
    vec3 top=vec3(.078,.203,.205);
    vec3 c=mix(deep,shallow,attenuation);
    float gamma=(p.x-.28)*aspect+ydist*.78;
    float rays=pow(n(vec2(gamma*13.+k,t*.048)),2.)*.55 + pow(n(vec2(gamma*3.4+k*.91,t*.044+4.)),3.)*.45;
    float veil=n(vec2(p.x*1.65*aspect,p.y*2.7)+k);
    c+=vec3(.161,.338,.299)*rays*exp(-ydist*2.35);
    c+=vec3(.025,.079,.084)*(veil-.4);
    vec2 blurpos=vec2(p.x*aspect,p.y)*vec2(16.0,12.);
    float flecks=S((n(blurpos*3.1+vec2(t*.03,t*.10)+k)-.84)*9.);
    c+=vec3(.071,.118,.089)*flecks*attenuation*.68;
    float beyond=bed(p.x)*.51+.067 + .076*n(vec2(p.x*4.9,k*.83));
    c=mix(c,deep*.83+vec3(.022,.075,.078),1.-smoothstep(-.032,aa,p.y-beyond));
    float b=bed(p.x);
    float sloped=(b-p.y);
    vec2 q=vec2((p.x-.5)*aspect*1.48,p.y*1.3);
    float grit=n(vec2(q.x*32.,q.y*40.)+k)*.57+n(vec2(q.x*71.,q.y*91.)+k*1.39)*.15;
    float ribbon=sin(72.*(p.y+.031*n(vec2(p.x*6.3,k*.77))+.018*n(vec2(p.x*15.,p.y*9.))));
    vec3 rock=mix(vec3(.044,.109,.106),vec3(.194,.210,.133),grit*.84+(ribbon*.18+.18));
    if(floor_shape.w>1.){
        float lamina=p.y+.049*n(vec2(p.x*3.4,k*.81))+.011*n(q*12.);
        float ridges=sin(lamina*88.+k);
        float strata=pow(.5+.5*ridges,5.)*(.44+.56*n(vec2(q.x*38.,lamina*11.)+k));
        float shells=S((n(q*vec2(99.,73.)+k*.44)-.64)*5.8);
        rock=mix(rock,rock*vec3(.72,.74,.92),.58);
        rock+=vec3(.123,.078,.049)*strata+vec3(.088,.098,.061)*shells;
    }
    float grade=max(0.,bed(p.x+.019)-bed(p.x-.019))*18.;
    rock+=vec3(.055,.078,.050)*grade+vec3(.128,.155,.095)*caustics(q,t,k)*(.49+.43*attenuation);
    rock=mix(rock,deep*.84,clamp((sloped-.05)*2.65,0.,.70));
    c=mix(c,rock,smoothstep(-aa,aa,sloped));
    if(surface_optics.x>.5){
        // Looking from below: broken reflections over a shallow light
        // band, not an emissive outline tracing the whole water surface.
        float lip=floor_shape.w+.0056*sin(p.x*17.+k+t*.11)+.0023*sin(p.x*39.-t*.27);
        float d=p.y-lip;
        float face=exp(-max(0.,d)*17.);
        float fleck=n(vec2(p.x*aspect*8.6,d*31.+t*.16)+k);
        vec3 reflection=mix(top*.94,shallow*.79,face)+vec3(.045,.065,.060)*fleck*face;
        c=mix(c,reflection,smoothstep(-.037,.044,d));
        // Small, intermittent glints remain distinct from the soft band.
        float broken=smoothstep(.57,.83,n(vec2(p.x*26.+t*.12,k)));
        float glint=(1.-smoothstep(.004+aa,.017+aa,abs(d+.005)))*broken;
        c+=vec3(.104,.178,.134)*glint*(.42+.45*rays);
    }else{
        float above=clamp((p.y-crest)*11.5,0.,1.);
        float shimmer=n(vec2(p.x*aspect*8.6,(p.y-crest)*52.+t*.16)+k);
        vec3 surface_cap=top+vec3(.105,.185,.129)*(.46+.45*shimmer)*(1.-above)+vec3(.009,.051,.056)*veil;
        c=mix(c,surface_cap,smoothstep(-aa,aa,p.y-crest));
        float surface=(1.-smoothstep(.002,.012,abs(p.y-crest)))*(.40+.51*n(vec2(p.x*33.+t*.12,k)));
        c+=vec3(.163,.40,.30)*surface;
    }
    out_fragColor=vec4(clamp(c,0.,1.),1.);
}
