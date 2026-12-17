#version 140
// Atmospheric depth and scree behind true transparent painted rock cutouts.
// No hydrology is rendered by this material.
in highp vec2 var_texcoord0;
out vec4 out_fragColor;
uniform fs_uniforms {
    highp vec4 alpine_view; // phase, sunlight x, aspect, talus mask pass
    highp vec4 alpine_land; // height, frost, wet ground, relief
    highp vec4 alpine_impact; // recorded drought band / 8, ground pass only
};
float h(float p){ p=fract(p*.1031); p*=p+33.33; return fract(p*(p+p)); }
float n(float p){ float t=fract(p),i=floor(p); return mix(h(i),h(i+1.),t*t*(3.-2.*t)); }
float b(vec2 p){
    vec2 i=floor(p),t=fract(p); float j=i.x+i.y*97.;
    t=t*t*(3.-2.*t);
    return mix(mix(h(j),h(j+1.),t.x),mix(h(j+97.),h(j+98.),t.x),t.y);
}
float contour(float p){
    return pow(1.-abs(n(p)*2.-1.),1.8)*.62 + n(p*3.1+4.)*.25+n(p*8.6+7.)*.13;
}
// Small ledges and directional faces of the same analytic rock profile.
// This adds rock geometry and lighting rather than filtering a raster.
float exposed(float u,float y,float tilt){
    float grain=b(vec2(u*19.+y*14.,y*27.));
    float ledge=b(vec2(u*6.+y*8.,y*41.+tilt*u*2.7));
    return smoothstep(.34,.72,grain*.47+ledge*.53);
}
void main(){
    vec2 p=var_texcoord0;
    float y=p.y, x=p.x, k=alpine_view.x, a=alpine_view.z;
    float stepAA=max(.0004,fwidth(y)*.80);
    float frost=alpine_land.y, wet=alpine_land.z, elevation=alpine_land.x, rugged=alpine_land.w;
    float s=(x-alpine_view.y)*a;
    float light=exp(-abs(s)*1.44);
    vec3 pearl=vec3(.95,.90,.78), air=vec3(.33,.56,.67);
    if(alpine_view.w>1.5){
        vec2 q=(p-.5)*2.;
        float shade=pow(max(0.,1.-dot(q,q)),2.0)*.62;
        out_fragColor=vec4(vec3(.042,.063,.071)*shade,shade);
        return;
    }
    if(alpine_view.w>.5){
        // Ground slants across the composition, then breaks into broader
        // shelves and fine grit. No horizontal line or reflective material.
        float incline=alpine_view.y>.5 ? .143 : -.164;
        float lip=.22+incline*(x-.5)+contour(x*5.5+k+55.)*.081+.071*abs(x-.52);
        float strata=b(vec2(x*19.+k+y*13.,y*18.));
        float planes=b(vec2(x*a*6.+k+y*5.,y*10.));
        float grain=b(vec2(x*a*67.+k+y*23.,y*152.));
        float facets=smoothstep(.35,.64,planes+.18*strata);
        float dry=1.-wet;
        vec3 base=mix(vec3(.17,.24,.26),vec3(.39,.354,.294),dry*.62);
        vec3 crest=mix(vec3(.315,.387,.389),vec3(.56,.51,.405),dry*.67);
        vec3 scree=mix(base,crest,.35+.27*facets+.12*light+.10*grain);
        float drift=b(vec2(x*a*9.+k+y*13.,y*18.));
        float patch=smoothstep(.61,.79,drift+.09*frost-.13*strata)
            *smoothstep(.0,.115,lip-y)*frost;
        if(alpine_impact.x>0.){
            // Disturb only exposed fines between the rocks. The frozen
            // patches, cutout faces, sky and ridge stay in the same view.
            float near=smoothstep(.011,.115,lip-y);
            vec2 ground=vec2(x*a*11.+k+y*15.,y*27.);
            float warp=b(ground*.63+vec2(8.7,23.));
            float soil=b(ground+vec2(1.7,-.9)*warp);
            float pockets=smoothstep(.40,.64,soil+.17*planes-.12*facets);
            float bedding=b(vec2(ground.x*2.3+1.6*strata,ground.y*2.9));
            float edge=1.-smoothstep(.020,.068,abs(bedding+.17*soil-.55));
            float grit=smoothstep(.35,.75,b(ground*vec2(5.,4.)+k));
            vec3 sifted=mix(vec3(.33,.25,.185),vec3(.53,.43,.305),
                .21+.27*light+.20*soil+.14*grit);
            sifted=mix(sifted,vec3(.233,.197,.159),edge*.30);
            float cover=alpine_impact.x*(.10+.76*pockets)*(.55+.45*near)*(1.-patch);
            scree=mix(scree,sifted,cover);
        }
        vec3 snow=mix(vec3(.60,.66,.68),vec3(.88,.85,.75),facets*light);
        scree=mix(scree,snow,patch*.56);
        float alpha=smoothstep(-stepAA*2.,stepAA*2.,lip-y);
        out_fragColor=vec4(scree*alpha,alpha);
        return;
    }
    vec3 west=mix(vec3(.215,.47,.66),vec3(.18,.37,.53),wet*.83);
    vec3 c=mix(mix(air,pearl,.47+.26*light),west,smoothstep(.40,1.04,y));
    float broad=b(vec2(x*a*3.2+k,y*17.+.53*b(vec2(x*19.+k,y*21.))));
    float streak=b(vec2(x*a*5.2+k+3.,y*47.));
    float cloud=smoothstep(.49,.74,.72*broad+.28*streak);
    c=mix(c,pearl,cloud*.34*smoothstep(.53,1.07,y));
    c+=pearl*light*.09*exp(-abs(y-.69)*2.8);
    float amount=.12+.11*elevation+.05*rugged;
    float crest=.42+amount*contour(x*a*1.6+k)+.048*abs(x-.4);
    float second=.34+(.11+.07*rugged)*contour(x*a*1.73+k+15.)+.04*abs(x-.52);
    float third=.27+.084*contour(x*a*2.7+k+41.)+.03*abs(x-.52);
    float u=x*a+k;
    float tilt=alpine_view.y>.5 ? 1. : -1.;
    float stone=b(vec2(u*25.+y*9.,y*39.));
    float joint=smoothstep(.35,.68,b(vec2(x*35.+y*26.+k,y*14.)));
    float facets=exposed(u,y,tilt);
    float ridge_u=x*a*1.6+k;
    float face=smoothstep(-.075,.075,tilt*(contour(ridge_u-.018)-contour(ridge_u+.018)));
    float escarp=clamp(.24+(crest-y)*1.13,0.,1.);
    float frost_line=y+(joint-.5)*.177+(stone-.5)*.036+(facets-.5)*.093;
    float rim=smoothstep(.445,.569,frost_line) * smoothstep(.12,.67,frost);
    rim*=.60+.40*facets;
    vec3 snow=mix(vec3(.60,.71,.75),pearl,.17+.39*face+.22*light);
    vec3 peak=mix(vec3(.32,.45,.53),vec3(.62,.67,.65),
        .10+.22*stone+.21*face+.20*facets+.11*light);
    peak=mix(peak,snow,rim*.79);
    peak=mix(peak,air,escarp*.28);
    c=mix(c,peak,smoothstep(-stepAA,stepAA,crest-y));
    vec3 shoulder=mix(vec3(.226,.353,.408),vec3(.53,.57,.53),
        .24*joint+.26*light+.20*stone+.26*facets);
    c=mix(c,shoulder,smoothstep(-stepAA,stepAA,second-y));
    vec3 lower=mix(vec3(.17,.255,.30),vec3(.48,.49,.42),stone*.30+.25*light+.19*facets);
    c=mix(c,lower,smoothstep(-stepAA,stepAA,third-y));
    c=mix(c,air,.13*wet*exp(-abs(y-.43)*9.));
    out_fragColor=vec4(clamp(c,0.,1.),1.);
}
