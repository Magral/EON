#version 140
// Chronicle-only illustration. The two leaves of a plate use exactly the same
// horizon and sun. Biome changes the air, surface and vegetation, not the lens.
in highp vec2 var_texcoord0;
out vec4 out_fragColor;
uniform fs_uniforms {
    highp vec4 plate_view; // site phase, centre of light, aspect, study/water mode
    highp vec4 plate_land; // ground tone, canopy density
};
float hash(float n){
    n=fract(n*.1031); n*=n+33.33; return fract(n*(n+n));
}
float noise(float x){
    float i=floor(x);
    return mix(hash(i),hash(i+1.),smoothstep(0.,1.,fract(x)));
}
float brush(vec2 p){
    vec2 i=floor(p),t=fract(p);
    float a=i.x+i.y*97.;
    t=t*t*(3.-2.*t);
    return mix(mix(hash(a),hash(a+1.),t.x),mix(hash(a+97.),hash(a+98.),t.x),t.y);
}
float ridge(float x){
    return .60*noise(x)+.24*noise(x*3.2)+.11*noise(x*9.)+.05*noise(x*31.);
}
float stroke(float value,float target,float width,float aa){
    return 1.-smoothstep(width,width+aa,abs(value-target));
}
float signal(vec2 p,float mark,float aa){
    vec2 ab=abs(p);
    float edges=ab.x+ab.y;
    if(mark<1.5){
        float shape=stroke(length(vec2(p.x*1.6,p.y)),.17,.008,aa);
        return max(shape,stroke(p.x+.42*p.y,0.,.005,aa)*(1.-smoothstep(.15,.16,abs(p.y))));
    }
    if(mark<2.5){
        float bells=stroke(length(vec2(p.x,p.y*.86)),.12,.009,aa)+stroke(length(p),.205,.008,aa);
        return bells*smoothstep(-.10,-.08,p.y) + (1.-smoothstep(.024,.033,length(p+vec2(0.,.13))));
    }
    if(mark<3.5){
        float pair=stroke(length(vec2(ab.x-.103,p.y)),.118,.009,aa);
        return max(pair,stroke(length(p),.046,.009,aa));
    }
    if(mark<4.5){
        float fan=stroke(fract((atan(p.y,p.x)+3.142)*1.273),.50,.075,aa*3.);
        return fan*smoothstep(.094,.112,length(p))*(1.-smoothstep(.236,.252,length(p)));
    }
    if(mark<5.5){
        float terrace=stroke(abs(p.x)*.58+abs(p.y),.16,.009,aa);
        return max(terrace,stroke(abs(p.x)*.58+abs(p.y),.092,.007,aa));
    }
    if(mark<6.5){
        vec2 mesh=vec2(ab.x*.84+ab.y*.25,ab.y*.85+ab.x*.28);
        return max(stroke(max(mesh.x,mesh.y),.132,.010,aa),stroke(length(p),.055,.009,aa));
    }
    if(mark<7.5){
        float cut=stroke(p.x-.60*p.y,.0,.011,aa)*(1.-smoothstep(.20,.218,ab.y));
        float keys=stroke(ab.x+.22*ab.y,.136,.008,aa)*(1.-smoothstep(.117,.14,ab.y));
        return max(cut,keys);
    }
    if(mark<8.5){
        float joint=stroke(length(ab-vec2(.124,.115)),.031,.008,aa);
        float path=max(stroke(ab.x,.124,.006,aa)*(1.-smoothstep(.077,.090,ab.y)),
                       stroke(ab.y,.115,.006,aa)*(1.-smoothstep(.082,.092,ab.x)));
        return max(path,joint);
    }
    if(mark<9.5){
        float folded=max(stroke(p.y+.87*ab.x,.12,.011,aa),stroke(p.y+.87*ab.x,.035,.008,aa));
        return folded*(1.-smoothstep(.14,.156,ab.x))*smoothstep(-.094,-.078,p.y);
    }
    float brackets=stroke(max(ab.x,ab.y),.153,.009,aa)*smoothstep(.074,.10,min(ab.x,ab.y));
    return max(brackets,stroke(edges,.051,.007,aa));
}
void main(){
    vec2 p=var_texcoord0;
    float y=p.y, a=plate_view.z, k=plate_view.x, sun=plate_view.y;
    float aa=max(.0005,fwidth(y)*.80);
    vec3 land=plate_land.rgb;
    float trees=plate_land.a;
    if(plate_view.w==-4.){
        // Current rainforest only. Site relief modulates ridge profiles;
        // moisture and biomass control pigment and canopy, not a new biome.
        float wet=land.r, growth=land.g, relief=land.b, altitude=trees;
        float z=(p.x-.5)*a, u=z+k;
        float sunX=(sun-.5)*2.;
        float beam=exp(-pow((z-sunX)*1.12,2.));
        vec3 haz=vec3(.69,.78,.62);
        vec3 sky=mix(vec3(.85,.89,.68),vec3(.16,.47,.59),smoothstep(.48,1.,y));
        float veil=brush(vec2(u*2.9,y*15.1));
        sky=mix(sky,haz,.29*smoothstep(.35,.68,veil));
        float cloud=brush(vec2(u*3.7,y*27.+veil*.48))*.65+brush(vec2(u*8.6,y*59.))*.35;
        sky=mix(sky,vec3(.94,.91,.75),.39*smoothstep(.61,.74,cloud)*smoothstep(.57,.72,y));
        float brightness=exp(-length(vec2(z-sunX,y-.81))*3.9);
        sky+=vec3(.42,.30,.10)*brightness;
        float disk=length(vec2(z-sunX,y-.81));
        sky=mix(sky,vec3(1.,.97,.79),1.-smoothstep(.045-aa,.045+aa,disk));
        vec3 c=sky;
        float amp=.075+relief*.68+max(0.,altitude-.62)*.40;
        float h1=.56+amp*(ridge(u*1.35+.65)-.15);
        float h2=.49+amp*.73*(ridge(u*2.7+5.)-.15);
        for(int i=0;i<2;i++){
            float f=float(i);float top=i==0?h1:h2;
            float rock=smoothstep(.36,.64,brush(vec2(u*7.8+y*7.1+f*7.,y*16.)));
            float scree=smoothstep(.45,.54,brush(vec2(u*16.+y*19.+f*17.,y*12.)));
            vec3 tone=mix(vec3(.26,.46,.43),vec3(.61,.70,.53),.25+.28*rock+.30*beam);
            tone=mix(tone,tone*.81,relief*scree*.67);
            if(i==1) tone=mix(tone,vec3(.15,.38,.34),.47);
            c=mix(c,tone,smoothstep(-aa,aa,top-y));
        }
        // Several broad, rounded canopy belts. The crowns share the same
        // height-relative camera rather than scaling with panel width.
        for(int i=0;i<3;i++){
            float f=float(i), field=u*(10.+f*4.)+f*23.;
            float crown=pow(max(0.,1.-pow(fract(field+.60*noise(field*.51))-.5,2.)*4.),.48);
            float cap=crown*(.018+.010*f)*(.46+growth)+noise(field*.78)*.024;
            float hill=.50-f*.056+amp*(.34+f*.08)*(ridge(u*(2.5+f*.6)+f*14.)-.38);
            float crest=hill+cap;
            float pigment=brush(vec2(u*23.+f*17.,y*(49.+f*18.)));
            vec3 color=mix(vec3(.065,.30,.24),vec3(.28,.50,.30),.22+.35*pigment+.23*beam);
            color=mix(color,haz,.38-.13*f);
            c=mix(c,color,smoothstep(-aa,aa,crest-y));
        }
        // The entire lower frame is a dark, continuous forest floor. No
        // river or cliff is synthesized just because a place is moist.
        float bank=.348+amp*.18*(ridge(u*2.8+9.)-.25);
        float dep=clamp((bank-y)/max(.10,bank),0.,1.);
        float floorgrain=brush(vec2(u*(8.+dep*7.)+y*6.,dep*19.));
        float litter=brush(vec2(u*80.+dep*14.,dep*95.));
        float flecks=smoothstep(.55,.74,floorgrain)*smoothstep(.52,.77,litter);
        vec3 soil=mix(vec3(.055,.15,.09),vec3(.30,.28,.13),.14+.42*floorgrain);
        soil+=vec3(.09,.10,.045)*flecks;
        float groundLight=smoothstep(.45,.72,brush(vec2(u*3.4+dep*.9,dep*4.5)));
        soil*=.75+.43*groundLight;
        soil=mix(soil,vec3(.08,.27,.15),wet*.36*growth);
        soil=mix(soil,haz,(1.-dep)*.27);
        soil+=vec3(.10,.09,.04)*beam*(.17+.27*floorgrain);
        c=mix(c,soil*(1.-dep*.20),smoothstep(-aa,aa,bank-y));
        out_fragColor=vec4(clamp(c,0.,1.),1.);return;
    }
    if(plate_view.w>7.5){
        // Enlarged editorial plates. Each uses the existing symbolic mark,
        // not an illustration of a future machine or a claimed discovery.
        vec2 q=(p-vec2(.5,sun))*vec2(a,1.);
        vec2 z=q*(sun<.46 ? .65 : .51);
        float r=length(q);
        float paper=brush(q*vec2(21.,35.));
        float halo=exp(-dot(q,q)*4.5);
        float edge=min(min(p.x,1.-p.x)*a,min(y,1.-y));
        float frame=stroke(edge,.023,.004,aa);
        float sig=signal(z,k,aa*.8);
        float ring=stroke(r,.365,.006,aa);
        float ornament=0.;
        if(k<5.5){
            ornament=stroke(abs(q.y)+.24*abs(q.x),.38,.006,aa);
        }else if(k<6.5){
            float rays=abs(sin(atan(q.y,q.x)*8.));
            ornament=stroke(r,.41,.010,aa)*smoothstep(.70,.94,rays);
        }else if(k<7.5){
            ornament=stroke(abs(q.x-.58*q.y),.46,.008,aa)*(1.-smoothstep(.37,.45,abs(q.y)));
        }else if(k<8.5){
            ornament=stroke(max(abs(q.x)*.78,abs(q.y)),.40,.007,aa);
        }else{
            ornament=stroke(length(vec2(q.x*.74,q.y+.075)),.42,.007,aa);
        }
        float strength=trees;
        vec3 base=vec3(.039,.075,.101)+land*(.046+.19*halo*strength+.06*paper);
        vec3 ink=land*(.52+.45*strength);
        vec3 c=base+ink*(.18*frame+.25*ring+.19*ornament);
        c+=ink*sig*.86+vec3(.13,.16,.17)*sig*strength;
        out_fragColor=vec4(clamp(c,0.,1.),1.);
        return;
    }
    if(plate_view.w>6.5){
        // Civic archive emblems. These are editorial signs for verified
        // political forms, not invented artefacts or architectural evidence.
        vec2 q=(p-.5)*vec2(a,1.);
        float paper=brush(q*vec2(23.,31.));
        float r=length(q);
        vec3 base=vec3(.034,.064,.082)+land*(.046+.05*paper);
        float edge=min(min(p.x,1.-p.x)*a,min(y,1.-y));
        float frame=stroke(edge,.025,.004,aa);
        float ring=stroke(r,.346,.016,aa)+stroke(r,.302,.008,aa);
        float inner=1.-smoothstep(.338,.349,r);
        float groove=stroke(abs(q.y),.24,.006,aa)*(1.-smoothstep(.31,.36,abs(q.x)));
        float sig=0.;
        if(k<1.5){
            sig=stroke(r,.158,.008,aa);
            for(int i=0;i<6;i++){
                float angle=float(i)*1.0472;
                vec2 d=q-vec2(cos(angle),sin(angle))*.195;
                sig=max(sig,1.-smoothstep(.034,.047,length(d)));
            }
        }else if(k<2.5){
            vec2 b=abs(q);
            sig=stroke(max(b.x,b.y),.165,.014,aa);
            sig=max(sig,stroke(b.x+.6*b.y,.135,.009,aa)*(1.-smoothstep(.11,.14,b.y)));
            sig=max(sig,stroke(max(b.x,b.y),.054,.013,aa));
        }else if(k<3.5){
            for(int i=0;i<3;i++){
                float angle=1.5708+float(i)*2.0944;
                vec2 d=q-vec2(cos(angle),sin(angle))*.126;
                sig=max(sig,stroke(length(d),.086,.015,aa));
            }
        }else{
            float stem=stroke(q.x,0.,.012,aa)*smoothstep(-.17,-.09,q.y)*(1.-smoothstep(.10,.18,q.y));
            float bars=stroke(q.y,-.067,.01,aa)*(1.-smoothstep(.14,.155,abs(q.x)));
            float linked=stroke(abs(q.x),.135,.011,aa)*smoothstep(-.165,-.126,q.y)*(1.-smoothstep(-.066,-.05,q.y));
            float crown=stroke(abs(q.x)+abs(q.y-.13),.082,.013,aa);
            float points=stroke(length(vec2(abs(q.x)-.135,q.y+.16)),.039,.012,aa);
            sig=max(max(stem,bars),max(max(linked,crown),points));
        }
        float flourish=stroke(abs(q.y)+.22*abs(q.x),.24,.008,aa)*smoothstep(.37,.45,abs(q.x))*(1.-smoothstep(.77,1.05,abs(q.x)));
        float tooth=brush(q*vec2(98.,51.));
        vec3 patina=mix(land*.36,land*(.72+.24*tooth),smoothstep(.26,.65,paper));
        vec3 ink=clamp(base+land*(.25*frame+.14*groove+.17*flourish),0.,1.);
        ink=mix(ink,base+patina*.27,inner*.78);
        ink+=patina*(.51*ring+.91*sig);
        ink+=vec3(.12,.14,.12)*sig;
        out_fragColor=vec4(clamp(ink,0.,1.),1.);
        return;
    }
    if(plate_view.w>5.5){
        // Editorial ink: crisp ornament and a symbolic mark, no depiction.
        vec2 q=(p-vec2(.5,.5))*vec2(a,1.);
        float paper=brush(p*vec2(23.*a,21.));
        float mask=exp(-dot(q,q)*4.4);
        float contrast=trees;
        vec3 base=vec3(.039,.081,.116)+land*(.046+.12*contrast*mask+.021*paper);
        float edge=min(min(p.x,1.-p.x)*a,min(y,1.-y));
        float frame=stroke(edge,.032,.002,aa);
        // Faint ink bands behind the mark, clean at card size.
        float lines=stroke(abs(q.y)+.16*abs(q.x),.34,.0035,aa)*exp(-abs(q.x)*.78);
        lines+=stroke(abs(q.y)+.16*abs(q.x),.259,.003,aa)*exp(-abs(q.x)*.92);
        float circle=stroke(length(q),.280,.004,aa);
        float ink=signal(q,k,aa*1.3);
        out_fragColor=vec4(clamp(base+land*(frame*.14+lines*.12+circle*.25+ink*(.19+.55*contrast)),0.,1.),1.);
        return;
    }
    if(plate_view.w>4.5){
        // Current ocean card. Coast is absent for deep open water; any
        // land silhouette grows on the side of a recorded land neighbour.
        float coast=land.r, ice=land.g, warmth=land.b;
        float px=(p.x-sun)*a;
        float horizon=.47+.045*noise(k);
        float sky=clamp((y-horizon)*1.8,0.,1.);
        float cloud=brush(vec2(p.x*7.+k,y*28.))*.65+brush(vec2(p.x*12.+k,y*61.))*.35;
        vec3 gulf=vec3(.11,.47,.59), sunlit=vec3(.98,.79,.53);
        vec3 c=mix(mix(vec3(.58,.82,.83),sunlit,.48),vec3(.12,.43,.63),sky);
        c=mix(c,vec3(.95,.94,.86),smoothstep(.48,.74,cloud)*.53*sky);
        float disk=length(vec2(px,y-.74));
        c+=sunlit*exp(-disk*7.1)*.52;
        c=mix(c,vec3(1.,.98,.85),1.-smoothstep(.062-aa,.062+aa,disk));
        bool civic=plate_view.w>5.1;
        float mist=civic ? .050+.019*brush(vec2(7.*p.x+k,8.*y)) : aa;
        vec3 haze=mix(vec3(.40,.64,.69),sunlit,.22+.18*exp(-px*px/.013));
        if(civic) c=mix(c,haze,.69*(1.-smoothstep(.012,.14,abs(y-horizon))));
        if(y<horizon+mist){
            float d=clamp((horizon-y)/horizon,0.,1.);
            float u=p.x*a+k;
            // Wavelength widens in the foreground. Suppress small ripples
            // against the distant horizon; they would alias at card scale.
            float near=smoothstep(.03,.58,d);
            float swell=brush(vec2(u*5.6/(.81+.4*d),9.*sqrt(.029+d)));
            float grain=brush(vec2(u*22.,31.*d));
            float longline=.5+.5*sin(65.*d+2.7*brush(vec2(u*2.9,d*10.)));
            float sunlane=exp(-px*px/(.013+.31*d*d));
            vec3 water=mix(vec3(.060,.226,.389),gulf,.29+.40*swell+.18*warmth);
            water=mix(water,vec3(.26,.55,.63),.44*(1.-near));
            water+=sunlit*sunlane*(.16+.42*smoothstep(.42,.82,swell))*(.56+.44*near);
            water+=vec3(.15,.43,.48)*(.10*longline+.13*smoothstep(.46,.79,grain))*near;
            if(ice>.16){
                // Render packets of loose floes as broad, well-spaced forms,
                // using a smooth coverage fade rather than white screen noise.
                vec2 flow=vec2(u*4.2/(.24+.85*d),5.2*sqrt(.04+d));
                float raft=.70*brush(flow)+.30*brush(flow*2.8+vec2(11.,5.));
                float cut=.94-.57*ice;
                float bevel=smoothstep(cut+.020,cut+.084,raft);
                float soft=max(.020,1.3*fwidth(raft));
                float cover=smoothstep(cut-soft,cut+soft,raft)
                    *smoothstep(.15,.41,d)*smoothstep(.16,.62,ice);
                vec3 floe=mix(vec3(.38,.60,.67),vec3(.79,.90,.92),
                    .26+.32*grain+.40*bevel);
                water=mix(water,floe,cover);
            }
            if(civic){
                water=mix(water,haze,.65*(1.-smoothstep(.0,.24,d)));
            }
            c=mix(c,water,smoothstep(-mist,mist,horizon-y));
        }
        if(coast>0.){
            float side=plate_land.a>.5?1.-p.x:p.x;
            float bluff=(1.-smoothstep(0.,.48,side));
            float peak=horizon+coast*.28*bluff+ridge(k+side*22.)*.06*bluff;
            float base=horizon-.073*bluff;
            float rock=brush(vec2(k+side*34.+y*4.,y*20.));
            float strata=smoothstep(.38,.54,brush(vec2(k+side*13.+y*5.,y*31.)));
            float lit=smoothstep(.014,.092,peak-y);
            vec3 cliff=mix(vec3(.045,.174,.222),vec3(.54,.65,.59),.28+.23*rock+.14*strata+.17*lit);
            cliff+=vec3(.068,.117,.13)*exp(-9.*abs(y-base))*(1.-bluff);
            c=mix(c,cliff,smoothstep(-aa,aa,peak-y)*smoothstep(-aa,aa,y-base)*smoothstep(.0,.13,bluff));
        }
        out_fragColor=vec4(clamp(c,0.,1.),1.);
        return;
    }
    if(plate_view.w>3.5){
        // Ink plate for archive cards, not a depicted event. Draw the
        // same record mark at full resolution wherever it is mounted.
        vec2 p0=(p-vec2(.5,.637))*vec2(a,1.);
        float r=length(p0);
        float paper=brush(p*vec2(17.*a,17.));
        float vignette=exp(-dot(p0,p0)*4.);
        vec3 base=vec3(.029,.090,.123)+land*(.082+.13*vignette+.051*paper);
        float ring=1.-smoothstep(.004,.006+aa,abs(r-.150));
        float cross=abs(p0.x)+abs(p0.y);
        float shape;
        if(k<1.5){
            float fern=abs(p0.x)+abs(p0.y)*.65;
            shape=(1.-smoothstep(.003,.007+aa,abs(fern-.062)))*(1.-smoothstep(.04,.10,abs(p0.y)));
            shape=max(shape,(1.-smoothstep(.002,.008+aa,abs(p0.x)))*(1.-smoothstep(.056,.076,abs(p0.y))));
        }else if(k<2.5){
            shape=(1.-smoothstep(.004,.009+aa,abs(abs(p0.x)*1.5+p0.y*.86-.043)))*smoothstep(-.068,-.054,p0.y);
            shape=max(shape,(1.-smoothstep(.003,.008+aa,abs(p0.y+.06)))*(1.-smoothstep(.072,.083,abs(p0.x))));
        }else if(k<3.5){
            float twin=abs(length(vec2(abs(p0.x)-.048,p0.y*.95))-.047);
            shape=1.-smoothstep(.003,.009+aa,twin);
        }else{
            shape=1.-smoothstep(.003,.011+aa,abs(cross-.079));
            shape=max(shape,(1.-smoothstep(.004,.009+aa,abs(p0.x)))*(1.-smoothstep(.031,.040,abs(p0.y))));
        }
        float frame=(1.-smoothstep(.002,.003+aa,abs(y-.915)))*smoothstep(.27,.40,abs(p.x-.5)*a)*.35;
        frame+=(1.-smoothstep(.002,.003+aa,abs(y-.102)))*smoothstep(.27,.40,abs(p.x-.5)*a)*.35;
        out_fragColor=vec4(base+land*(ring*.24+shape*.78+frame),1.);
        return;
    }
    bool meadowVista=plate_view.w<=-2.;
    // Same focal length per panel height. Expanding a live panorama exposes
    // both sides; it must not slide the sun/pass sideways in front of hills.
    float siteX=(p.x-.5)*a;
    vec2 delta=vec2(siteX-(sun-.5)*(meadowVista?1.90:a),p.y-.756);
    float d=length(delta);
    float x=(p.x-.5)*a;
    float u=x+k, edge=abs(p.x-.5)*2.;
    if(meadowVista) edge=min(1.,abs(siteX)*1.05);
    float haze=exp(-abs(delta.x)*3.2);
    vec3 air=mix(vec3(.20,.70,.78),land,.34);
    vec3 warm=vec3(1.,.79,.48);
    vec3 high=air*vec3(.39,.75,.93);
    vec3 low=mix(air,warm,.53+.38*haze);
    vec3 c=mix(low,high,smoothstep(.56,1.08,y));
    if(y>.52){
        float curl=brush(vec2(u*12.,y*28.));
        float wisp=brush(vec2(u*3.4,y*25.+curl*.66))*.61+brush(vec2(u*8.,y*58.))*.29+.10*curl;
        c=mix(c,vec3(1.,.92,.76),.45*smoothstep(.56,.69,wisp));
        c+=vec3(.52,.28,.13)*exp(-d*5.);
        c=mix(c,vec3(1.,.985,.80),1.-smoothstep(.050-aa,.050+aa,d));
    }
    // A long diagonal from a lit pass to a near shadowed shoulder.
    float fold=abs(delta.x);
    float flank=min(.84,fold);
    float h=.389+.308*ridge(u*2.7)+.23*flank+.055*abs(noise(u*12.)-.36);
    float b=.344+.151*ridge(u*4.5+9.)+.188*flank;
    float distant=.279+.101*ridge(u*3.8+3.)+.179*flank;
    if(meadowVista || (plate_view.w>0. && plate_view.w<1.)){
        // Local meadow: neighbouring elevations control the relief of
        // the drawn ridges, not the precise outline of the real skyline.
        float relief=meadowVista ? -2.-plate_view.w : plate_view.w;
        h=.375+(h-.375)*relief;
        b=.306+(b-.306)*relief;
        distant=.245+(distant-.245)*relief;
    }
    bool livedMeadow=plate_view.w< -1.30 && plate_view.w> -1.45;
    float siteRelief=clamp((-1.32-plate_view.w)*10.,0.,1.);
    if(livedMeadow){
        // The neighbourhood range drives the open valley beyond the site;
        // it does not identify a mountain or a particular compass heading.
        float scale=.43+.97*siteRelief;
        h=.44+(h-.44)*scale;
        b=.38+(b-.38)*scale;
        distant=.33+(distant-.33)*scale;
    }
    float cover=trees*(.65+.35*edge);
    float tuft=noise(u*145.)*.58+noise(u*58.)*.42;
    float grass=noise(u*193.)*noise(u*76.);
    float canopy=cover*(tuft*.083+grass*.026);
    float hill=.222+.071*ridge(u*4.1+8.)+.084*edge;
    bool grounds=plate_view.w<0. && !meadowVista;
    float nearSite=0.;
    if(grounds){
        // Connect just the cluster of lots to the foreground (same
        // height-relative width as their layout). Leave the outer valleys
        // on the previous ridge curve instead of drawing a broad shelf.
        nearSite=1.-smoothstep(.56,.89,abs(x));
        float crest=.443+.041*ridge(u*6.4+3.)+.014*noise(u*11.);
        if(livedMeadow){
            // A broad descending shoulder replaces an isolated tabletop.
            // Far above the occupied footings, the sky line runs out into
            // the rest of the same slope instead of dropping on both sides.
            float dir=sun<.5?-1.:1.;
            float shoulder=smoothstep(-1.32,.56,x*dir);
            float roll=ridge(u*3.1+4.)-.47;
            hill=.362+.097*shoulder+(.05+.064*siteRelief)*roll;
            hill+=.022*ridge(u*7.1+1.6)+.026*nearSite;
        }else hill=mix(hill,max(hill,crest),nearSite);
    }
    float nearbank=.10+.115*edge*edge+.055*ridge(u*5.7);
    vec3 slate=vec3(.065,.19,.25);
    vec3 lit=mix(air,warm,.30+.4*haze);
    float paint=brush(vec2(u*12.+y*4.,y*17.));
    float tooth=brush(vec2(u*88.,y*97.));
    float cloud=paint*.74+tooth*.26;
    float loose=brush(vec2(u*30.+cloud,y*43.));
    if(y<h+aa){
        float cuts=brush(vec2(u*16.+y*15.+cloud*.7,y*10.));
        float facet=smoothstep(.41,.47,cuts+(.51-y)*1.1-.20*cloud);
        float frost=smoothstep(.74,.82,land.b);
        float cap=smoothstep(.588,.598,y+.058*loose-.083*facet+.066*paint)*frost;
        vec3 cliff=mix(air*.58,lit,.20+facet*.27+.30*haze+.27*cloud);
        if(livedMeadow){
            // Break the far range into broad lit spurs and receding gullies.
            // Their tongues follow the visible fall of the ridge. No forests,
            // snow, quarries or mapped units are asserted here.
            float below=max(0.,h-y);
            float run=u*7.8+below*(sun<.5?7.2:-7.2)+1.4*ridge(u*5.2);
            float face=brush(vec2(run,y*4.8+1.1*ridge(u*2.7)));
            float cleft=smoothstep(.35,.68,face+.21*(loose-.5));
            vec3 cool=mix(vec3(.24,.337,.346),air,.34+.21*haze);
            vec3 sunny=mix(vec3(.55,.465,.33),lit,.34+.25*haze);
            vec3 outcrop=mix(cool,sunny,cleft*(.44+.56*facet));
            cliff=mix(cliff,outcrop,.74);
        }
        cliff=mix(cliff,vec3(.86,.95,.98),.88*cap);
        c=mix(c,cliff,smoothstep(-aa,aa,h-y));
    }
    float back=b+canopy*.56;
    vec3 range=mix(slate,air,.38+.32*smoothstep(.0,.11,.47-y)+.24*cloud);
    range+=vec3(.31,.23,.12)*haze;
    if(livedMeadow) range=mix(range,mix(vec3(.195,.299,.299),vec3(.443,.437,.322),
        smoothstep(.3,.72,brush(vec2(u*5.3+y*3.1,y*13.))))+.08*haze,.48);
    c=mix(c,range,smoothstep(-aa,aa,back-y));
    float woods=distant+canopy;
    vec3 bank=mix(slate,land,.29+.30*smoothstep(.0,.11,.41-y)+.24*loose);
    bank+=vec3(.20,.17,.10)*haze;
    c=mix(c,bank,smoothstep(-aa,aa,woods-y));
    if(y<hill+.04){
        float field=hill+.017*grass;
        float strokes=brush(vec2(u*41.+tooth*1.2,y*176.+cloud*4.));
        vec3 meadow=land*(.46+.33*strokes+.45*loose)+warm*haze*.13;
        meadow=mix(meadow,slate,.51*smoothstep(.008,.113,hill-y));
        float soften=aa;
        if(nearSite>0.){
            // Carry disturbance across the same grass/soil pigment. The
            // irregular light contours are relief, not roads or new features.
            float folds=brush(vec2(u*6.4+y*4.4,y*13.));
            float tint=.21+.18*paint+.24*folds;
            vec3 soil=mix(land*.56,vec3(.39,.30,.15),.62);
            meadow=mix(meadow,soil,nearSite*tint*(.6+.4*smoothstep(.16,.42,y)));
            float grade=brush(vec2(u*14.+cloud*1.4,y*48.+folds*3.));
            meadow+=nearSite*land*(.15*(grade-.48)+.09*(folds-.42));
            soften=mix(aa,.011+.009*folds,nearSite);
        }

        if(livedMeadow){
            // Open stepped ground, not buildings, fields or roads. Draw mineral
            // flecks and wind-worn shallow facets only on the present slope.
            // Moisture changes the earth colour. Actual sparse biomass here
            // must not turn a damp place into a dense lawn.
            float wet=clamp((.96-land.r)/.47,0.,1.);
            float living=clamp(trees/.19,0.,1.);
            float dep=clamp((hill-y)*2.8,0.,1.);
            vec2 along=vec2(u*7.4+y*4.9,y*21.-u*1.9);
            float stratum=brush(along);
            float fracture=brush(along*3.1+vec2(stratum*.55,cloud*.65));
            float plane=smoothstep(.375,.51,stratum+.25*(fracture-.5));
            float crust=smoothstep(.55,.75,brush(vec2(u*112.-y*22.,y*176.)));
            float shaft=smoothstep(.48,.78,brush(vec2(u*3.1+y*1.5,y*6.6+k)));
            vec3 dry=mix(vec3(.58,.443,.277),vec3(.454,.405,.306),wet);
            vec3 grassTint=mix(vec3(.452,.418,.235),vec3(.314,.423,.244),wet);
            vec3 earth=mix(dry,grassTint,living*(.35+.55*shaft));
            // Group pigment into broad diagonal forms, not uniform salt-and-pepper noise.
            float slab=brush(vec2(u*2.7+y*5.1,y*8.5-u*1.6));
            float nose=smoothstep(.35,.68,slab+.19*(stratum-.5));
            vec3 coolEarth=earth*vec3(.74,.84,.83), sunEarth=earth*vec3(1.14,1.055,.94);
            vec3 stone=mix(coolEarth,sunEarth,nose)*(.93+.085*plane+.10*shaft+.055*fracture);
            stone+=vec3(.050,.038,.023)*crust*(.32+.68*dep);
            stone+=vec3(.025,.018,.009)*smoothstep(.48,.51,stratum)*(1.-smoothstep(.51,.56,stratum));
            stone=mix(stone,vec3(.61,.55,.42),.20*(1.-dep));
            meadow=mix(meadow,stone,.68+.23*nearSite);
            soften=aa; // keep the actual skyline, not an airbrushed ochre shelf
        }
        c=mix(c,meadow,smoothstep(-soften,soften,field-y));
        vec3 nearshade=mix(vec3(.018,.056,.095),land,.14*strokes+.09*tooth+y);
        if(livedMeadow) nearshade=mix(meadow*.68,vec3(.20,.24,.18),.22+.16*tooth);
        c=mix(c,nearshade,smoothstep(-aa,aa,nearbank+mix(.044,.014,livedMeadow?1.:0.)*grass-y));
    }
    if(plate_view.w>1.5){
        float waterline=plate_view.w<2.5?.437:.299+.029*ridge(u*5.2);
        float wave=brush(vec2(u*17.+tooth,y*179.));
        vec3 water=mix(slate,vec3(.18,.75,.73),y*(1.60+.60*wave));
        water+=vec3(.90,.72,.44)*smoothstep(.72,.80,wave)*haze;
        c=mix(c,water,smoothstep(-aa,aa,waterline-y));
    }
    if(plate_view.w==1.){
        // For a lineage there is no archived vista: use a quiet study ground.
        vec2 q=vec2(x,y-.60);
        float beam=brush(vec2(9.*u-3.*y,y*1.6));
        vec3 studio=mix(slate,air,exp(-dot(q,q)*3.2)*.92);
        vec2 grains=vec2(u,y)*29.;
        float cell=dot(floor(grains),vec2(1.,41.));
        vec2 offset=vec2(hash(cell),hash(cell+21.))*.66+.17;
        float flecks=(1.-smoothstep(.02,.13,length(fract(grains)-offset)))*smoothstep(.78,.97,hash(cell+43.));
        studio+=vec3(.90,.77,.33)*flecks*paint;
        studio+=vec3(.23,.18,.085)*beam*y*paint;
        c=mix(c,studio,smoothstep(.12,.88,y)*.96);
    }
    c*=1.-edge*edge*.10;
    c+=(tooth-.5)*.021;
    out_fragColor=vec4(c,1.);
}
