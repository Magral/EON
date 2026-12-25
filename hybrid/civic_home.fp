#version 140
// One illustrated dwelling; independent of the screen resolution. A terraced
// rock footing on land and a shallow, ribbed hull in the water.
in highp vec2 var_texcoord0;
out vec4 out_fragColor;
uniform fs_uniforms {
    highp vec4 building; // variation, height of eaves, wet, depth
    highp vec4 pigment;  // baked roof pigment, wear/haze
    highp vec4 site_light; // x: painted land sun; yzw: established roof recipe and parameters
};
float fleck(vec2 p) {
    vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float wash(vec2 p) {
    vec2 i=floor(p),t=fract(p);
    t=t*t*(3.-2.*t);
    return mix(mix(fleck(i),fleck(i+vec2(1.,0.)),t.x),
        mix(fleck(i+vec2(0.,1.)),fleck(i+vec2(1.,1.)),t.x),t.y);
}
void main() {
    float x=var_texcoord0.x*2.-1.,y=var_texcoord0.y;
    float aa=max(.002,fwidth(y)*.80), ax=max(.002,fwidth(x)*.75);
    float k=building.x, water=building.z;
    float waterline=water>.5 ? y*1.40-.40 : y;
    float depth=max(.0,.06-waterline);
    float wave=water>.5 ? wash(vec2(2.4*x+11.*k,depth*73.)) : .0;
    if(water>.5) {
        y=waterline+depth*(2.95+.75*(wave-.5));
        x+=depth*(wave-.5)*.81;
    }
    float a=abs(x);
    float grain=wash(vec2(x*12.+k*10.,y*16.));
    float tooth=wash(vec2(x*34.+y*4.,y*63.+k*77.));
    float ink=.010*(grain-.5)+.004*(tooth-.5);
    if(water< -3.5) {
        // Contact of one measured occupied lot. Coordinates in house
        // width/height, relative to its actual ground anchor. The soft
        // shadow falls towards the viewer and away from the meadow sun.
        float xx=x*.825, yy=(y-.5)*.33-.038;
        float fall=clamp(-yy/.15,0.,1.);
        float castX=xx+site_light.x*(.030+.19*fall);
        float bevel=.017*(grain-.5)+.011*(tooth-.5);
        float side=1.-smoothstep(.40,.56+bevel,abs(castX));
        float nearFoot=1.-smoothstep(.055,.218,min(abs(xx-site_light.y),abs(xx-site_light.z)));
        float penumbra=side*(1.-smoothstep(-.018,.068,yy))*
            smoothstep(-.166+bevel,-.091+bevel,yy)*(.48+.25*grain);
        float base=nearFoot*(1.-smoothstep(.008,.047,abs(yy)))*.44;
        float wear=(1.-smoothstep(.48,.66,abs(xx)))*
            (1.-smoothstep(.040,.116+bevel,abs(yy)))*(.14+.19*grain);
        vec3 clay=pigment.rgb+vec3(.11,.085,.057)*(tooth-.35);
        float shadow=clamp(penumbra+base,0.,.86)*(1.-building.w*.19);
        vec3 dirt=mix(clay,vec3(.093,.093,.083),shadow*.90);
        float opacity=clamp(wear+shadow*.67,0.,.82);
        out_fragColor=vec4(dirt*opacity,opacity);
        return;
    }
    if(water< -2.5) {
        // Broad planted-to-bare soil transition in the same projected space.
        // Left/right front/rear bounds come from the already drawn lot plan.
        float recession=smoothstep(.15,.83,y);
        float left=mix(site_light.z,building.w,recession);
        float right=mix(site_light.w,site_light.y,recession);
        float ridge=wash(vec2(x*7.+k,y*4.+k*8.));
        float ragged=.05*(grain-.5)+.07*(ridge-.5);
        float front=.09+.10*(sin(4.5*x+k*6.)*.5+.5)+.05*grain;
        float back=.90+.055*cos(7.*x+k*10.)+.05*(grain-.5);
        float edge=min(min(x-left,right-x)*.72,min(y-front,back-y))+ragged;
        float cover=smoothstep(.0,.13,edge);
        float wear=smoothstep(.25,.68,.44+.29*ridge+.15*grain+.14*tooth);
        vec3 sod=pigment.rgb;
        vec3 loam=mix(sod,vec3(.33,.257,.153),.49+.17*wear);
        // The gentle warm exposed earth is broken up by retained vegetation;
        // no smooth artificial plinth, outline or traced paths.
        vec3 earth=mix(loam,sod*.96,smoothstep(.55,.79,ridge)*.62);
        earth*=.88+.20*grain+.10*tooth+.08*site_light.x*x+.06*(1.-y);
        float opacity=cover*(.45+.32*wear);
        out_fragColor=vec4(clamp(earth,0.,1.)*opacity,opacity);
        return;
    }
    if(water< -1.5) {
        // A low irregular footprint on the actual painted valley. Coordinates
        // correspond to the same house quad (width*1.72, height*.36, centre
        // foot+.05*height). The cut/rim follows the projected foundation:
        // house y=.018+.070*x*x at its lower edge, no detached platform.
        float vx=x*1.72;
        float foot=.411+.194*vx*vx;
        float middle=foot-.037;
        float sideWidth=.87+.11*(1.-y)+.08*(grain-.5);
        float lip=.12+.08*x*x+.063*(grain-.5)+.03*(tooth-.5);
        float ramp=min((sideWidth-abs(x))*.90,min(y-lip,.85-y-.08*x*x));
        float cover=smoothstep(.0,.15,ramp);
        float contact=(1.-smoothstep(.028,.128,abs(y-foot+.025)))
            *(1.-smoothstep(.84,1.10,abs(vx)));
        float away=x*site_light.x;
        float penumbra=(1.-smoothstep(.12,.42,abs(y-middle-.012)))
            *(1.-smoothstep(.26,.94,abs(x+site_light.x*.15)));
        vec3 sod=pigment.rgb;
        vec3 loam=mix(sod,vec3(.34,.253,.14),.42+.20*grain);
        // Broad, matte soil colour; edge grain is inherited from the sample.
        vec3 earth=loam*(.87+.22*grain+.10*tooth+.08*away);
        earth=mix(earth,sod*.49,max(.66*contact,.47*penumbra));
        float opacity=cover*(.48+.30*contact+.09*penumbra);
        out_fragColor=vec4(clamp(earth,0.,1.)*opacity,opacity);
        return;
    }
    if(water<0.) {
        // Atmospheric landing shadow and the wedge of light where the
        // houses meet the ground; not a new road or a simulation record.
        float d=length(vec2(x,2.*y-1.))+.18*(grain-.5)+.058*(tooth-.5);
        float mask=1.-smoothstep(.42,.93,d);
        vec3 earth=mix(vec3(.134,.107,.079),pigment.rgb,.22+.38*grain+.23*tooth);
        earth=mix(earth,vec3(.039,.145,.158),building.w);
        float opacity=mask*mix(.80,.42,building.w);
        out_fragColor=vec4(earth*opacity,opacity);
        return;
    }
    if(water>.5) {
        // Open ring, ridged outer lip, asymmetric partial canopy and pylons.
        // Echo the established pixel reef-platform art without claiming reefs.
        bool shell_group=site_light.y>2.9 && site_light.y<3.1;
        float angle=k<.5 ? -1. : 1.;
        float gx=x*angle;
        vec3 deep=vec3(.039,.114,.145), sun=vec3(1.,.817,.535);
        float yy=(y-.281)*4.98;
        float hull=length(vec2(x,yy+.31));
        float rim=length(vec2(x*1.02,yy));
        float pool=length(vec2(x*1.47+.018,(yy-.06)*1.63));
        float ring=1.-smoothstep(.961,.961+aa*3.1,rim);
        float hole=1.-smoothstep(.909,.953+aa*3.1,pool);
        float bulwark=(1.-smoothstep(.953,.991+aa*3.,hull))*smoothstep(.075,.171,y);
        float t=clamp((gx+.62)/1.56,0.,1.);
        float curve=sin(t*3.141593);
        float lean=.053*(.60-k);
        float eave=.409+.12*curve+lean*gx;
        float span=.44+.21*k;
        float rx=abs(gx-(.14+.26*k));
        rx+=.099*(y-.42)*(gx+.22);
        float ridge=eave+.022+(.159+.157*k)*pow(max(0.,curve),.79);
        float cap=min(span+.14-rx,min(ridge-y,y-eave+.008));
        float roof=smoothstep(-aa,aa,cap);
        float rib=fract((gx+.11*k)*9.+(y-eave)*1.56);
        float braze=smoothstep(.72,.93,rib);
        float limber=mix(.76,1.14,grain)+.12*tooth;
        vec3 patina=mix(pigment.rgb,deep,.27+.21*smoothstep(.26,.65,gx));
        vec3 glaze=patina*limber+sun*(shell_group?.11:.15)*braze+sun*(shell_group?.15:.22)*(1.-smoothstep(.008,.025,ridge-y));
        float rail=abs(y-eave-.012);
        glaze=mix(glaze,deep,.65*(1.-smoothstep(.022,.035,rail)));
        float inner=min(span-rx,min(eave-y,y-(.254+.064*curve)));
        float housing=smoothstep(-aa,aa,inner);
        float reeding=fract((gx-.05)*7.3);
        vec3 back=mix(deep,vec3(.42,.49,.42),.34+.42*smoothstep(.12,.26,reeding));
        float bay=(1.-smoothstep(.017,.041+aa,abs(y-.359)))*smoothstep(.24,.69,reeding);
        back+=sun*.18*bay;
        float post=abs(a-.66)+.022*ink;
        float supports=(1.-smoothstep(.038,.054+ax,post))*smoothstep(.051,.077,y)*(1.-smoothstep(.158,.219,y));
        vec3 footing=mix(deep,vec3(.306,.323,.264),.42+.38*grain);
        vec3 apron=mix(vec3(.22,.279,.263),vec3(.56,.47,.29),.34+.42*grain+.18*tooth);
        if(shell_group) apron=mix(apron,vec3(.31,.43,.41),.45);
        apron+=sun*(shell_group?.07+.12*braze:.14+.24*braze)*(1.-smoothstep(.03,.24,abs(yy)));
        vec3 basin=mix(vec3(.06,.262,.312),vec3(.21,.49,.476),grain*.82+.10*tooth);
        vec3 plate=mix(apron,basin,hole);
        float centerline=abs(rim-.95);
        plate+=sun*(shell_group?.11:.21)*(1.-smoothstep(.04,.087+aa,centerline))*smoothstep(-.4,.15,yy);
        if(site_light.y>4.9 && site_light.y<6.1) {
            // The three cross sections and central lot already exist in
            // settlement_close_art.shell_profile/shell_turn. Derive their
            // rise from this lot's h:roof, not a new random architectural plan.
            // The old ring, supports, waterline and reflection math remain.
            float era=site_light.y-4.;
            float kind=site_light.z;
            bool hub=site_light.w>.5;
            float v=gx/(hub?.82:kind<.5?.80:kind<1.5?.75:.78);
            float arc=max(0.,1.-v*v);
            float shape,carve;
            if(hub){shape=pow(arc,1.55);carve=0.;}
            else if(kind<.5){shape=pow(arc,.59)*(1.-.46*v);carve=pow(clamp(abs(v)*1.18,0.,1.),1.57)*.61;}
            else if(kind<1.5){shape=pow(arc,.83)*pow(max(0.,1.-v*.45),1.75);carve=pow(clamp(.43+v*.81,0.,1.),2.)*.83;}
            else {shape=pow(arc,.61)*(.62+.38*clamp(1.-abs(v-.38)*2.65,0.,1.));carve=pow(clamp(.37-v*.81,0.,1.),1.8)*.63;}
            float sill=.273+.025*v*v;
            float height=.15+.32*building.y;
            float capheight=.18+.20*(1.-building.y);
            if(hub) height+=.045;
            float e=sill+height*(1.-carve*.47);
            float brim=e-.045-.012*v*v;
            float top=e+capheight*shape;
            float wallWidth=.95-.07*smoothstep(sill,e,y);
            float wall=min((wallWidth-abs(v))*.60,min(brim-y,y-sill));
            float roofMask=min((1.-abs(v))*.60,min(top-y,y-brim+.009));
            housing=smoothstep(-aa,aa,wall);
            roof=smoothstep(-aa,aa,roofMask);
            float rear=clamp(building.w,0.,1.);
            float sunlight=clamp(.53+.38*site_light.x*x+.12*(y-sill),0.,1.);
            float roofT=clamp((y-brim)/max(.04,top-brim),0.,1.);
            float peak=hub?0.:kind>0.5&&kind<1.5?.27:-.34;
            float grooves=(v-peak)*(2.1+.36*kind)/(1.33-.58*roofT)+k*.38;
            float rib=sin(grooves*6.28318+roofT*1.6);
            float fold=smoothstep(-.86,.80,rib);
            float stratum=sin((roofT*(2.5+kind)+v*v*.87+v*.21+k*.23)*6.28318);
            vec3 clay = kind<.5 ? vec3(.43,.58,.54) : kind<1.5 ? vec3(.48,.58,.49):vec3(.62,.44,.28);
            vec3 pale = kind<.5 ? vec3(.72,.79,.69):kind<1.5 ? vec3(.78,.76,.60):vec3(.84,.71,.47);
            float l=clamp(.18+.34*sunlight+.28*fold+.16*roofT+.09*grain,0.,1.);
            glaze=mix(clay*.53,pale,l)*(.88+.12*grain+.08*tooth);
            glaze*=.92+.08*smoothstep(-.3,.5,stratum);
            glaze=mix(glaze,clay*.37,.74*(1.-smoothstep(.0,.075,y-brim)));
            glaze=mix(glaze,pale,.20*(1.-smoothstep(.012,.065,top-y))*sunlight);
            // Recesses follow the existing three shell_opening families:
            // broad, narrow or paired oval. No artificial luminous windows.
            float wallT=clamp((y-sill)/max(.05,brim-sill),0.,1.);
            float center=kind<.5?-.10:kind<1.5?.06:-.30;
            float wide=kind<.5?.57:kind<1.5?.25:.29;
            if(kind<.5 && v>.14){center=.37;wide=.20;}
            if(kind>.5 && kind<1.5 && v<-.19){center=-.46;wide=.11;}
            if(kind>.5 && kind<1.5 && v>.31){center=.48;wide=.13;}
            if(kind>1.5 && v>.05){center=.34;wide=.26;}
            if(hub){center=-.10;wide=.69;}
            float u=(v-center)/wide;
            float apertureY=.43+.055*v*v;
            float apertureH=.23;
            if(!hub && kind>1.5 && v>.05){apertureY+=.045;apertureH=.19;}
            if(hub){apertureY=.44+.034*v*v;apertureH=.20;}
            float dy=(wallT-apertureY)/apertureH;
            float opening=!hub && kind>1.5 ? u*u*.86+dy*dy:max(abs(u),abs(dy))+abs(u*dy)*.17;
            float recess=1.-smoothstep(.76,1.08+ax,opening);
            float trim=1.-smoothstep(.05,.20+ax,abs(opening-1.10));
            float course=fract((wallT*3.1+.31*v*v+k*.20));
            vec3 stone=mix(clay*.57,pale*.73,.20+.48*sunlight+.10*grain);
            stone*=.86+.14*smoothstep(.04,.21,course)+.06*tooth;
            // The upper belt follows the actual formerly tall wall/crown;
            // the older stage has one and the second era a finer double seam.
            float belt=1.-smoothstep(.016,.052+aa,abs(wallT-.79));
            if(era>1.5)belt=max(belt,.68*(1.-smoothstep(.015,.048+aa,abs(wallT-.68))));
            back=mix(stone,clay*.69,belt*.73);
            back=mix(back,pale*.77,trim*.31);
            vec3 inner=mix(vec3(.073,.148,.176),clay*.49,clamp(.22+.28*u*angle*site_light.x-.19*dy,0.,1.));
            // Reuse a broad opening with a single offset support on the
            // high lot rather than a pair of identical circular apertures.
            if(hub)inner=mix(inner,stone*.72,(1.-smoothstep(.030,.082+ax,abs(v-.19)))*.88);
            back=mix(back,inner,recess);
            back=mix(back,clay*.38,.62*(1.-smoothstep(.018,.083,brim-y)));
            vec3 air=vec3(.34,.46,.47);
            glaze=mix(glaze,air,.20*rear);
            back=mix(back,air,.15*rear);
            // Same platform mask and open central pool: only its facing
            // pigment follows the hull instead of an unrelated gold trim.
            vec3 stoneRim=mix(clay*.60,pale*.76,.21+.38*grain+.18*sunlight);
            stoneRim*=.89+.10*tooth;
            apron=mix(stoneRim,stoneRim*.57,.56*(1.-smoothstep(-.16,.22,yy)));
            apron=mix(apron,pale*.83,.22*(1.-smoothstep(.028,.090,centerline))*sunlight);
            plate=mix(apron,basin,hole);
        }
        if(shell_group) {
            // Same shell-platform and same entry masks. Paint broad, worn
            // shell/vault pigments instead of bright metallic strips. This
            // shares the actual ocean plate light with the foreground canopy.
            float rear=clamp(building.w,0.,1.);
            float lit=clamp(.53+.33*site_light.x*x+.15*(y-.42),.0,1.);
            float phase=(gx+.065*grain+.05*curve)*15.+9.*(y-eave)+k*3.;
            float fold=smoothstep(-.88,.75,sin(phase));
            float crest=smoothstep(.15,.83,sin(phase+.95));
            float chalk=wash(vec2(gx*9.-y*6.+k*8.,y*22.));
            vec3 umber=mix(vec3(.25,.22,.17),pigment.rgb,.32);
            vec3 limestone=mix(vec3(.86,.76,.58),pigment.rgb,.39);
            float volume=clamp(.25+.37*fold+.20*lit+.16*crest+.12*grain,.0,1.);
            glaze=mix(umber,limestone,volume)*(.91+.14*chalk+.09*tooth);
            // Broad shade at the eave with a soft, directional crest.
            glaze=mix(glaze,umber*.67,.56*(1.-smoothstep(.0,.072,y-eave)));
            glaze=mix(glaze,limestone, .19*(1.-smoothstep(.014,.064,ridge-y))*lit);
            float worn=smoothstep(.22,.80,wash(vec2(gx*11.+y*4.,y*18.+k*5.)));
            // Retreat the thin rail/palisade visually into the recess. The
            // original coverage and actual water opening stay unchanged.
            vec3 innerShade=vec3(.105,.191,.209);
            vec3 innerRib=mix(vec3(.43,.35,.25),pigment.rgb,.24);
            float support=fract((gx+.055*curve)*3.9+.38*k);
            float ribLight=smoothstep(.24,.42,support)*(1.-smoothstep(.60,.82,support));
            back=mix(innerShade,innerRib,.11+.66*ribLight*(.72+.28*worn));
            back=mix(back,innerShade,.62*(1.-smoothstep(.0,.08,eave-y)));
            vec3 weathered=mix(vec3(.28,.28,.22),vec3(.67,.58,.40),.28+.44*grain+.16*tooth+.12*lit);
            footing=mix(weathered,deep,.34);
            apron=weathered;
            apron=mix(apron,weathered*.68, .47*(1.-smoothstep(-.06,.22,yy)));
            apron=mix(apron,limestone,.27*(1.-smoothstep(.018,.11,centerline))*lit);
            apron*=.86+.15*worn+.14*grain;
            basin=mix(vec3(.075,.279,.321),vec3(.16,.42,.421),grain*.70+.12*tooth);
            plate=mix(apron,basin,hole);
            vec3 air=vec3(.35,.47,.47);
            glaze=mix(glaze,air,.23*rear);
            back=mix(back,air,.14*rear);
            footing=mix(footing,air,.12*rear);
            plate=mix(plate,air,.16*rear);
        }
        vec4 paint=vec4(0.);
        paint=mix(paint,vec4(footing,1.),supports);
        paint=mix(paint,vec4(footing*(.96+.12*tooth),1.),bulwark);
        paint=mix(paint,vec4(back,1.),housing);
        // Keep the near half of the rim in front of the ribs and recesses.
        paint=mix(paint,vec4(plate,1.),ring*(1.-smoothstep(.10,.19,yy)));
        paint=mix(paint,vec4(glaze,1.),roof);
        float horizon=1.-smoothstep(.0,.30,depth);
        float ripple=smoothstep(.39,.75,wave);
        float mirror=smoothstep(.0,.020+aa,depth);
        vec3 reflection=mix(paint.rgb,vec3(.035,.22,.28),.53)+ripple*vec3(.05,.13,.16);
        vec3 c=mix(paint.rgb,reflection,mirror);
        float alpha=paint.a*mix(1.,(.29+.40*ripple)*horizon,mirror);
        out_fragColor=vec4(clamp(c,0.,1.)*alpha,alpha);
        return;
    }
    if(building.w>=4. && building.w<6.) {
        // A matte bark front and a curved, vegetated barrel, as on Pixel.
        // The side and front are projected together into the same lot.
        float rear=building.w-4.;
        float gx=x*(k<.50 ? -1. : 1.);
        float variation=fract(5.67*k);
        float frontCenter=-.225+.13*variation;
        float capShift=.27+.17*k;
        vec2 transom=vec2(gx-frontCenter,y-.068);
        float footing=.037+.043*gx*gx;
        float across=transom.x/.665;
        float arch=sqrt(max(0.,1.-across*across));
        float crown=.50+.135*variation;
        float cut=.190+.027*k;
        float frontal=min(.665-abs(transom.x),min(cut+crown*arch-y,y-footing));
        float u=clamp((gx-frontCenter)*.70+(y-.34)*.53,.0,capShift);
        float cross=(gx-frontCenter-u)/.665;
        float arc=sqrt(max(0.,1.-cross*cross));
        float rise=.22*u+.017*grain;
        float roofTop=cut+crown*arc+rise;
        float lip=max(footing+.045,cut+.127*arc+.11*u);
        float cap=min(.665-abs(gx-frontCenter-u),min(roofTop-y,y-lip));
        float sidemin=frontCenter-.66+.48*u;
        float sidemax=frontCenter+.649+u;
        float wall=min(min(gx-sidemin,sidemax-gx),min(lip+.022-y,y-footing-.10*u));
        float shell=max(max(wall,cap),frontal);
        float alpha=smoothstep(-aa,aa,shell);
        float brush=.78+.27*grain+.11*tooth;
        vec3 bark=mix(vec3(.275,.194,.113),vec3(.50,.37,.229),grain*.69+.18);
        vec3 bottom=mix(bark*.68,bark,smoothstep(.103,.222,y));
        vec3 leaf=mix(vec3(.294,.359,.127),vec3(.473,.502,.221),variation);
        float slope=clamp((roofTop-y)*1.12-.12*cross,.0,1.);
        vec3 canopy=leaf*(.94+.28*(1.-slope)+.10*grain);
        canopy=mix(canopy,vec3(.186,.235,.102),.57*(1.-smoothstep(.0,.13,y-lip)));
        float growth=wash(vec2(cross*5.+y*4.,y*16.+k*7.));
        canopy=mix(canopy,canopy*vec3(1.17,1.10,.85),smoothstep(.46,.79,growth)*.65);
        vec3 c=mix(bottom*.70,canopy,smoothstep(-aa,aa,cap));
        float eave=cut+.145*arch;
        vec3 face=mix(bottom,canopy,smoothstep(eave-aa,eave+aa,y));
        float doorway=abs(transom.x+.035-.094*variation);
        float gateWidth=.173+.024*k;
        float lintel=.167+.115*sqrt(max(0.,1.-pow(doorway/gateWidth,2.)));
        float gate=min(gateWidth-doorway,lintel-y);
        float portalLight=smoothstep(-.032-aa,-.032+aa,gate);
        face=mix(face,vec3(.57,.388,.197),portalLight*.76);
        face=mix(face,vec3(.073,.073,.038),smoothstep(-aa,aa,gate));
        float join=smoothstep(-aa,aa,frontal);
        c=mix(c,face,join)*brush;
        // A rooted vault has no rectangular facade. Keep its silhouette
        // and grain, adding only a soft directional wash when supported.
        c*=1.+.12*site_light.x*x;
        c=mix(c,vec3(.19,.272,.204),.26*rear+.14*pigment.a);
        out_fragColor=vec4(clamp(c,0.,1.)*alpha,alpha);
        return;
    }
    // Corner and common eave describe a solid turned volume: not every
    // building presents the same facade to the observer.
    float turn=k<.50 ? -1. : 1.;
    float gx=x*turn;
    float structure=fract(k*7.83);
    float corner=.12+.48*structure;
    float face=1.-smoothstep(corner-ax,corner+ax,gx);
    float skewY=.083*(abs(gx-corner)-.34);
    float edge=(.48+(building.y-.50)*.69)+skewY+ink;
    float height=(y-edge)/(1.-edge);
    float peak=(.05-.33*structure)*turn;
    float v=(x-peak)/(1.-sign(x-peak)*peak);
    float bell=1.-abs(v);
    float shape=max(0.,bell*(.70+.30*bell));
    if(k<.29) shape=sqrt(max(0.,bell))*.82;
    if(k>.60 && k<.79) shape=min(1.,shape*1.45)*.86;
    shape=mix(shape,.38*bell+.62*smoothstep(-.05,.82,bell),step(.74,k)*(1.-water));
    bool valleyGround=building.w>=6.;
    bool gable=!valleyGround && site_light.y>.5 && site_light.y<1.5;
    bool terrace=!valleyGround && site_light.y>1.5;
    if(gable || terrace){
        // Reuse the established CloseArt.mount profiles inside the same
        // lot quad. The art retains its footprint, eave, door and era height.
        peak=0.;
        v=x;
        shape=gable ? max(0.,1.-a*site_light.z)
            : mix(1.,site_light.w,smoothstep(site_light.z-ax,site_light.z+ax,a));
    }
    // Dry terraces use the same two-level profile but a low roof ribbon,
    // not the full-height stepped block of the rejected source experiment.
    float roof_rise=terrace ? .035+.40*shape : .025+.925*shape;
    float roof=edge+(1.-edge)*roof_rise+ink;
    bool grounded=building.w>=2.;
    float depthGrade=valleyGround ? building.w-6. : grounded ? building.w-2. : building.w;
    float foundation=.035+.071*x*x+ink*.92;
    float seam=.123+.080*x*x+skewY;
    if(grounded){
        // Keep the architecture and eaves; just embed the irregular base
        // against the same ground used by the scene's contact shadow.
        foundation=.018+.070*x*x+ink*2.7;
        seam=.086+.063*x*x+skewY+ink;
    }
    float plaster=.805+.035*sin(clamp(y,0.,.61)*5.)+ink;
    float coat=min(plaster-a,min(edge-y,y-foundation));
    // Retain the original wall and footing. The thin dry roof lip remains
    // inside the existing house quad, projecting over the same wall.
    float cape=min((terrace ? .98 : .962)-a,min(roof-y,y-edge+(terrace ? .023 : .013)));
    float base=min(.976-a,min(seam-y,y-foundation));
    float d=max(max(base,coat),cape);
    float alpha=smoothstep(-aa,aa,d);
    vec3 deep=vec3(.043,.106,.133),sun=vec3(1.,.809,.481);
    float brush=.76+.23*grain+.13*tooth;
    float side=1.-face;
    // Geometry and orientation stay intact. The exposed face, however,
    // faces a single light source shared with the painted landscape.
    float shade_side=site_light.x*turn>0. ? face : side;
    float sun_side=site_light.x==0. ? -1. : site_light.x;
    vec3 rock=vec3(.32,.23,.17);
    vec3 c=vec3(.77,.54,.32);
    float facade=mix((gx-corner)/(.91-corner)-.37,(gx+.63)/(.69+corner)*1.17-.59,face);
    float panel=fract(facade*3.5+y*.08);
    c=mix(c,deep,.19+.48*shade_side+.18*smoothstep(-.11,-.04,y-edge));
    c*=.93+.09*panel+.04*grain;
    if(gable){
        // The stepped plaster courses and lower plinth of the old
        // grassland recipe, not an additional building or floor.
        float course=fract(y*15.+.44*facade+k);
        c*=.92+.10*smoothstep(.15,.43,course)*(1.-shade_side*.43);
    }
    c+=sun*.17*(1.-smoothstep(.01,.035,panel))*(1.-shade_side);
    float portal=abs(facade+.18-.28*structure);
    float gate=max(portal-.152,y-(edge*.61+.03-.13*(portal*portal*30.)));
    gate=max(gate,gx-corner+.061);
    c=mix(c,sun*.66,1.-smoothstep(.018,.018+aa,gate));
    c=mix(c,deep*.67,1.-smoothstep(0.,aa,gate));
    float band=(y-.147)/max(.18,edge-.16);
    float fen=abs(facade-.38);
    if(face<.5) fen=abs(facade-.04);
    float win=max(fen-.103,abs(band-.52)-.163);
    if(k<.34) win=length(vec2(fen,(band-.52)*.58))-.105;
    if(k>.64) win=fen+abs(band-.52)*.43-.123;
    c=mix(c,deep,1.-smoothstep(.045,.045+aa,win));
    vec3 pane=mix(vec3(1.,.65,.21),vec3(1.,.91,.54),grain);
    if(valleyGround) pane=mix(pane,c*.87+site_light.yzw*.15,.68+.13*depthGrade);
    c=mix(c,pane,(1.-smoothstep(-aa,aa,win))*smoothstep(.012,.014+ax,fen));
    vec3 ledge=mix(rock,deep,.30+.32*shade_side+.12*grain);
    ledge+=sun*(.23+.07*grain)*smoothstep(seam-.018,seam-.010,y);
    ledge*=.74+.28*fract((x+y*.3)*4.+k);
    if(grounded){
        float damp=smoothstep(.32,.68,grain+.25*tooth)*(1.-smoothstep(.029,.17,y));
        ledge=mix(ledge,vec3(.24,.24,.14)*(.64+.36*tooth),.22+.35*damp);
        alpha*=smoothstep(foundation-aa,foundation+.013+aa,y);
        if(valleyGround){
            // Embed the lowest stones in neighbouring sod rather than a black
            // border. The same sampled colour paints the support below them.
            float embedded=1.-smoothstep(foundation+.005,foundation+.071,y);
            vec3 soil=site_light.yzw*(.71+.28*grain+.10*tooth);
            ledge=mix(ledge,soil,.42+.45*embedded);
            // Grass/soil already exists behind the quad. Reveal it at
            // irregular places along the lower edge instead of painting a
            // rectangular outline or adding plants detached from the scene.
            float erosion=foundation+.020+.026*wash(vec2(x*18.+k*39.,k*2.7))
                +.013*tooth+.017*smoothstep(.70,.96,a);
            alpha*=smoothstep(erosion-aa,erosion+.014+aa,y);
        }
    }
    c=mix(c,ledge,1.-smoothstep(seam-aa,seam+aa,y));
    // Irregular ribs converge on the ridge, rather than a repeating tile.
    float rib=fract((x-peak)*3.1/max(.29,1.33-.96*height)+k*.53);
    vec3 glaze=pigment.rgb*(.82+.37*height+.27*sun_side*x+.13*grain+.07*rib);
    glaze*=.85+.17*smoothstep(.15,.80,fract((y+.065*x)*9.));
    glaze=mix(glaze,deep,.40*smoothstep(.10,.15,v+.06*grain));
    glaze*=.80+.20*smoothstep(.018,.10,rib);
    glaze+=sun*.23*smoothstep(.90,.98,rib);
    glaze+=sun*.39*(1.-smoothstep(.009,.030,roof-y))*(1.-.7*shade_side);
    glaze=mix(deep,glaze,smoothstep(.0,.044,y-edge));
    glaze+=sun*.51*(1.-smoothstep(.003,.019,abs(y-edge-.038)));
    if(valleyGround){
        // Matte pigments and broad directional light like the Valley canopy.
        // The geometric roofs and their colour families are unchanged; remove
        // enamel glare on the foreground and gold reflections in the distance.
        vec3 matte=pigment.rgb*(.83+.24*height+.14*sun_side*x+.17*grain+.045*rib);
        matte=mix(matte,deep,.24*smoothstep(.04,.18,v+.06*grain));
        matte*=.95+.10*tooth;
        matte=mix(deep,matte,smoothstep(.0,.026,y-edge));
        matte+=sun*.072*(1.-smoothstep(.01,.04,roof-y))*(1.-.6*shade_side);
        glaze=mix(glaze,matte,.76);
    }
    if(terrace){
        // The established dry palette describes a shallow earthen roof.
        // The edge is an upper lit plane and a narrow shaded underside.
        float shoulder=smoothstep(site_light.z-ax,site_light.z+ax,a);
        float rel=y-edge;
        float cap_depth=clamp(rel/max(.045,roof-edge),0.,1.);
        vec3 clay=mix(vec3(.35,.20,.14),vec3(.89,.66,.42),
            clamp(.44+.21*cap_depth+.09*grain+.12*sun_side*x-.14*shoulder,0.,1.));
        clay*=.93+.09*tooth;
        clay=mix(clay,deep,.21*shade_side);
        float top=1.-smoothstep(.006,.023+aa,roof-y);
        glaze=clay+sun*.16*top*(1.-.56*shade_side);
        float lip_top=smoothstep(.015-aa,.028+aa,rel)*(1.-smoothstep(.045,.065+aa,rel));
        glaze=mix(glaze,clay+sun*.29*(1.-.55*shade_side),lip_top);
        float under=1.-smoothstep(.002,.021+aa,rel);
        glaze=mix(glaze,deep*.73,under*.88);
    }
    c=mix(c,glaze,smoothstep(-aa,aa,cape));
    c=mix(c*brush,vec3(.17,.28,.30),depthGrade*.33+pigment.a*.20);
    if(valleyGround){
        // The distant roofs belong to the same soft lit scene; retain their
        // original hue and architecture but avoid enamel-like ridge glare.
        vec3 air=mix(site_light.yzw,vec3(.29,.40,.34),.48);
        c=mix(c,air,.13+.14*depthGrade);
    }
    out_fragColor=vec4(clamp(c,0.,1.)*alpha,alpha);
}
