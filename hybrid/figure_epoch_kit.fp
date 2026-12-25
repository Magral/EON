#version 140
in highp vec2 var_texcoord0;
out lowp vec4 fragColor;
uniform fs_uniforms { highp vec4 epoch_kit; };

// Painted cutouts in body-local coordinates. Gear never reaches the head
// or changes the original figure's pigment, limbs, optics or silhouette data.
float cord(vec2 p, vec2 a, vec2 b, float r) {
    vec2 d=b-a;
    return length(p-a-d*clamp(dot(p-a,d)/dot(d,d),0.0,1.0))-r;
}
float oval(vec2 p, vec2 at, vec2 radii) {
    return (length((p-at)/radii)-1.0)*min(radii.x,radii.y);
}
float edge(float d) { return 1.0-smoothstep(-0.005,0.008,d); }
vec4 pigment(float d, vec3 c, float grain) {
    float a=edge(d);
    vec3 fill=c*(0.78+0.28*smoothstep(-0.018,0.035,-d)+grain);
    return vec4(fill*a,a);
}
vec4 top(vec4 a, vec4 b) { return a+b*(1.0-a.a); }
float halfplane(vec2 p, vec2 a, vec2 b) {
    vec2 d=b-a;
    vec2 t=p-a;
    return (t.x*d.y-t.y*d.x)/length(d);
}
float panel(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
    return max(max(halfplane(p,a,b),halfplane(p,b,c)),max(halfplane(p,c,d),halfplane(p,d,a)));
}
float casing(vec2 p, vec2 at, vec2 side, float corner) {
    vec2 d=abs(p-at)-side+corner;
    return length(max(d,0.0))+min(max(d.x,d.y),0.0)-corner;
}
// A small shared light study for the mounted gear. Frequencies are low
// enough to survive a readable mobile portrait; the original body is untouched.
float dapple(vec2 p) {
    vec2 i=floor(p);
    vec2 f=fract(p);
    f=f*f*(3.0-2.0*f);
    vec4 keys=vec4(0.0,13.16,71.72,84.88)+dot(i,vec2(13.16,71.72));
    vec4 ink=fract(sin(keys)*437.23);
    return mix(mix(ink.x,ink.y,f.x),mix(ink.z,ink.w,f.x),f.y);
}
struct Brush {
    float fibre;
    float wash;
    float topLight;
    float bright;
};
Brush study(vec2 p,float phase,float g) {
    float folds=dapple(vec2(p.x*24.0+p.y*8.0,p.y*11.0)+vec2(phase*7.0,1.3));
    float speck=dapple(p*vec2(119.0,77.0)+vec2(phase*17.0,phase*9.0))-0.5;
    float topLight=smoothstep(-0.31,0.28,p.y-0.18*p.x);
    return Brush(g*0.50+speck*0.12,folds-0.5,topLight,exp(-abs(p.y-p.x*0.16-0.043)*12.0));
}
vec4 surface(float d,vec3 base,vec3 light,float reflectance,Brush paint) {
    float a=edge(d);
    float diffuse=clamp(0.10+reflectance*0.70+0.20*paint.topLight+0.22*paint.wash,0.0,1.0);
    float roll=0.78+0.22*smoothstep(-0.006,0.040,-d);
    vec3 fill=mix(base,light,diffuse)*roll*(1.0+paint.fibre);
    return vec4(fill*a,a);
}
vec4 hard_surface(float d,vec3 base,vec3 light,float reflectance,Brush paint) {
    float a=edge(d);
    float bevel=smoothstep(0.002,0.013,-d)*(1.0-smoothstep(0.018,0.045,-d));
    float spec=bevel*(0.14+0.36*paint.topLight)+paint.bright*0.15;
    vec3 fill=mix(base,light,clamp(0.80*reflectance+0.18*paint.topLight+0.13*paint.wash+spec,0.0,1.0));
    return vec4(fill*a*(1.0+paint.fibre*0.50),a);
}
vec4 contact_shadow(float edgeDistance,float receiver,vec3 ink) {
    // Limit a soft, narrow cast edge to the known inner torso/carcase;
    // it must not appear on the backdrop or on the face even at the seam.
    float falloff=1.0-smoothstep(0.005,0.055,edgeDistance);
    float a=clamp((1.0-smoothstep(-0.046,-0.009,receiver))*falloff*0.37,0.0,0.37);
    return vec4(ink*a,a);
}

// Working loads follow the lower attachment points of a swimmer; there is no
// human sleeve or helmet. Flexible pack -> carried case on a rigid skid.
vec4 marine_gear(vec2 p,float style,float phase,float g) {
    vec2 s=p-vec2(epoch_kit.w>0.5 ? 0.025 : 0.0);
    Brush paint=study(s,phase,g);
    vec3 dark=vec3(0.092,0.188,0.194);
    vec3 fibre=mix(vec3(0.23,0.35,0.31),vec3(0.37,0.39,0.26),phase*0.65);
    vec3 rock=vec3(0.74,0.59,0.33);
    vec3 rim=vec3(0.82,0.84,0.72);
    vec3 metal=vec3(0.27,0.43,0.45);
    float aft=cord(s,vec2(-0.233,0.211),vec2(-0.174,-0.226),0.027);
    float fore=cord(s,vec2(0.029,0.291),vec2(0.075,-0.184),0.025);
    float belly=oval(s,vec2(-0.055,0.035),vec2(0.221,0.193));
    float strapMask=min(aft,fore);
    vec4 ink=contact_shadow(strapMask-0.014,belly,dark*0.52);
    ink=top(surface(strapMask,dark,rock,0.38+0.69*s.y,paint),ink);
    if(style<2.5) {
        float pack=panel(s,vec2(-0.245,-0.092),vec2(-0.223,-0.337),vec2(0.058,-0.388),vec2(0.103,-0.140));
        float flap=panel(s,vec2(-0.250,-0.087),vec2(-0.233,-0.185),vec2(0.069,-0.241),vec2(0.112,-0.125));
        ink=top(surface(pack,dark,fibre,0.76+1.18*(s.y+0.28),paint),ink);
        ink=top(surface(flap,fibre,rock,0.25+0.84*(s.y+0.22),paint),ink);
        float hem=cord(s,vec2(-0.215,-0.287),vec2(0.051,-0.340),0.009);
        return top(surface(hem,dark,rock,0.5,paint),ink);
    }
    // A lower U-skid keeps the container off the ground. The two upright
    // stays, separate lid and forward D-clamp break the earlier silhouette.
    float keel=min(cord(s,vec2(-0.288,-0.285),vec2(-0.225,-0.443),0.023),
                   cord(s,vec2(-0.225,-0.443),vec2(0.142,-0.420),0.026));
    keel=min(keel,cord(s,vec2(0.142,-0.420),vec2(0.198,-0.190),0.025));
    float stays=min(cord(s,vec2(-0.258,0.156),vec2(-0.237,-0.377),0.031),
                    cord(s,vec2(0.011,0.150),vec2(0.151,-0.356),0.029));
    ink=top(contact_shadow(stays-0.015,belly,dark*0.52),ink);
    ink=top(hard_surface(min(keel,stays),dark,rim,0.29+0.25*sin(s.y*12.0+1.2),paint),ink);
    vec2 q=vec2(s.x+0.116*s.y,s.y-0.18*s.x);
    float load=casing(q,vec2(-0.091,-0.260),vec2(0.134,0.141),0.040);
    float lid=casing(q,vec2(-0.091,-0.158),vec2(0.140,0.051),0.027);
    ink=top(hard_surface(load,dark,metal,0.71+0.91*(q.y+0.25),paint),ink);
    ink=top(hard_surface(lid,metal,rim,0.46+0.40*sin(q.y*32.0+4.0),paint),ink);
    float seam=cord(q,vec2(-0.205,-0.288),vec2(0.020,-0.288),0.010);
    ink=top(hard_surface(seam,dark,rim,0.42,paint),ink);
    float clamp0=oval(s,vec2(0.112,-0.160),vec2(0.106,0.145));
    float clamp1=oval(s,vec2(0.126,-0.160),vec2(0.069,0.093));
    ink=top(hard_surface(max(clamp0,-clamp1),metal,rim,0.44+0.30*sin(s.y*25.0),paint),ink);
    float locks=min(oval(q,vec2(-0.167,-0.186),vec2(0.018,0.023)),
                    oval(q,vec2(-0.016,-0.186),vec2(0.018,0.023)));
    ink=top(surface(locks,dark,rock,0.68,paint),ink);
    if(style>3.5) {
        float bar=min(cord(s,vec2(-0.247,0.132),vec2(-0.198,0.354),0.025),
                      cord(s,vec2(-0.198,0.354),vec2(0.077,0.306),0.025));
        ink=top(hard_surface(bar,metal,rim,0.45+0.25*sin(s.y*20.0),paint),ink);
        ink=top(hard_surface(casing(s,vec2(-0.064,0.304),vec2(0.066,0.067),0.020),dark,rim,0.5,paint),ink);
    }
    return ink;
}

// Flat filter_b only: a body-shaped work mantle keeps the delicate head,
// filtering fringe, foil fins and tail clear. The case hangs independently
// at the soft edge, clear of the fins; it is not the costume by itself.
vec4 swimmer_work_mantle(vec2 p,float style,float phase,float g) {
    if(p.x<-.33 || p.x>.263 || p.y<-.46 || p.y>.43) return vec4(0.0);
    Brush brush=study(p,phase,g);
    vec3 shadow=vec3(.085,.107,.116);
    vec3 indigo=vec3(.103,.201,.254);
    vec3 flax=mix(vec3(.64,.379,.205),vec3(.72,.445,.255),phase*.58);
    vec3 linen=vec3(.96,.729,.473);
    vec3 steel=vec3(.274,.384,.393);
    // The top follows the shoulder's rise. The flank falls in an asymmetric
    // scallop so its soft silhouette is distinct from the machined case.
    float hi=.369-2.55*(p.x-.066)*(p.x-.066)+.018*sin(p.x*11.+1.2);
    float lo=-.089+.44*(p.x+.043)+.026*sin(p.x*15.+.53)
        -.034*exp(-93.*(p.x+.111)*(p.x+.111));
    float rear=-.206+.34*(p.y-.086)*(p.y-.086)+.08*(p.y-.20);
    float front=.215-.79*(p.y-.181)*(p.y-.181)-.005*sin(p.y*18.);
    float cloth=max(max(p.y-hi,lo-p.y),max(rear-p.x,p.x-front));
    float domain=oval(p,vec2(.01,.163),vec2(.270,.258));
    vec4 ink=contact_shadow(cloth-.009,domain,shadow*.55);
    // Directional large folds with irregular frequency, lit along the
    // shoulder rather than the rectangular UV box. Painted nap remains low.
    float fold=p.x+(.337+.089*sin(p.x*8.46))*p.y+sin(p.y*8.4+p.x*9.1)*.018;
    float fan=.13*sin(fold*57.)+.11*sin(fold*31.+.9)+.07*sin(fold*93.+.78);
    float shoulder=smoothstep(lo-.013,hi+.09,p.y+.061*sin(p.x*11.));
    float paint=.29+fan+.31*shoulder+.22*brush.topLight;
    ink=top(surface(cloth,indigo,flax,paint,brush),ink);
    float vent=p.x+.09-.145*p.y+.024*sin(p.y*17.);
    float underFlap=max(cloth+.008,abs(vent)-.022);
    ink=top(surface(underFlap,indigo,flax,.58+fan,brush),ink);
    float lapel=max(cloth+.010,abs(vent+.024)-.006);
    ink=top(surface(lapel,indigo,linen,.57,brush),ink);
    float throatEdge=max(cloth+.005,abs(p.x-front+.022)-.005);
    float braid=max(max(abs(p.y-lo-.014)-.006,rear+.012-p.x), p.x-front+.010);
    ink=top(surface(min(throatEdge,braid),indigo,linen,.45+.25*sin(p.x*162.)+.12*fan,brush),ink);
    float band=max(max(abs(p.y-lo-.032)-.011,rear+.019-p.x),p.x-front+.013);
    ink=top(surface(band,indigo,steel,.35+.24*sin(p.x*84.)+.18*paint,brush),ink);
    // A compact, restrained belly clasp and stock-shaped case leave nearly
    // the whole mantle readable as clothing, not armor or an external mount.
    float belt=cord(p,vec2(-.165,-.095),vec2(.131,-.057),.021);
    float hitch=cord(p,vec2(.047,-.058),vec2(.023,-.224),.020);
    ink=top(surface(min(belt,hitch),shadow,flax,.66+fan,brush),ink);
    vec2 q=vec2(p.x+.14*p.y,p.y-.16*p.x);
    float clasp=max(oval(q,vec2(.045,-.104),vec2(.047,.054)),
                    -oval(q,vec2(.045,-.103),vec2(.026,.030)));
    ink=top(hard_surface(clasp,shadow,linen,.48,brush),ink);
    float load=casing(q,vec2(-.068,-.275),vec2(.108,.105),.047);
    float lid=casing(q,vec2(-.061,-.205),vec2(.108,.035),.025);
    ink=top(hard_surface(load,shadow,steel,.50+.49*(q.y+.22),brush),ink);
    ink=top(hard_surface(lid,steel,linen,.39,brush),ink);
    float streak=cord(q,vec2(-.149,-.300),vec2(.011,-.300),.006);
    ink=top(surface(streak,steel,linen,.46+fan,brush),ink);
    if(style>3.5) {
        float brace=max(casing(q,vec2(-.068,-.266),vec2(.13,.129),.058),-load+.016);
        ink=top(hard_surface(brace,shadow,steel,.49,brush),ink);
    }
    return ink;
}

// A work cover lies on the back of a quadruped; the waist pack and the
// long-handled scoop hang from a broad belt. The head, throat and feet remain clear.
vec4 ground_gear(vec2 p,float style,float phase,float g) {
    vec2 s=p-vec2(-0.095,0.107)*epoch_kit.w;
    Brush paint=study(s,phase,g);
    vec3 dark=vec3(0.085,0.151,0.139);
    vec3 fabric=mix(vec3(0.11,0.34,0.31),vec3(0.28,0.34,0.21),phase*0.60);
    vec3 light=fabric*1.65;
    vec3 trim=vec3(0.94,0.70,0.43);
    vec3 bearing=vec3(0.44,0.28,0.17);
    float along=(s.x+0.145)*5.5;
    float fall=0.151+0.085*exp(-along*along);
    float cape=max(panel(s,vec2(-0.303,0.265),vec2(-0.318,-0.102),vec2(0.097,-0.195),vec2(0.153,0.253)),s.y-fall);
    float tension=s.x+0.16*s.y+0.023*sin(s.y*17.0+s.x*10.0+phase*6.28);
    float crease=0.22*sin(tension*47.0)+0.10*sin(tension*27.0+2.6)+0.50+0.63*s.y;
    float flank=oval(s,vec2(-0.079,0.019),vec2(0.252,0.197));
    vec4 ink=contact_shadow(cape-0.018,flank,vec3(0.081,0.057,0.039));
    ink=top(surface(cape,dark,light,crease,paint),ink);
    float back_seam=max(abs(s.y-fall+0.016)-0.011,max(-0.289-s.x,s.x-0.134));
    float welt=min(back_seam,cord(s,vec2(-0.311,-0.092),vec2(0.093,-0.184),0.014));
    ink=top(surface(welt,dark,fabric,0.86,paint),ink);
    float belt=panel(s,vec2(-0.31,0.093),vec2(-0.31,0.004),vec2(0.125,-0.109),vec2(0.134,-0.026));
    ink=top(contact_shadow(belt-0.012,flank,vec3(0.073,0.056,0.040)),ink);
    ink=top(surface(belt,dark,bearing,0.88+paint.fibre,paint),ink);
    float stitches=cord(s,vec2(-0.29,0.065),vec2(0.116,-0.045),0.012);
    ink=top(surface(stitches,bearing,trim,0.64+0.36*sin(s.x*180.0),paint),ink);
    float pannier=casing(s,vec2(-0.197,-0.135),vec2(0.100,0.113),0.038);
    float lid=panel(s,vec2(-0.305,-0.016),vec2(-0.295,-0.106),vec2(-0.094,-0.131),vec2(-0.071,-0.048));
    ink=top(contact_shadow(pannier-0.012,flank,vec3(0.073,0.056,0.040)),ink);
    ink=top(surface(pannier,dark,bearing,0.73+1.42*(s.y+0.11),paint),ink);
    ink=top(surface(lid,bearing,trim,0.41+1.8*(s.y+0.15),paint),ink);
    float shank=cord(s,vec2(-0.144,-0.142),vec2(0.154,0.080),0.023);
    float scoop=panel(s,vec2(-0.271,-0.150),vec2(-0.252,-0.228),vec2(-0.156,-0.267),vec2(-0.113,-0.138));
    float scoopWell=max(scoop+0.012,cord(s,vec2(-0.231,-0.180),vec2(-0.164,-0.179),0.032));
    ink=top(surface(scoop,bearing,trim,0.78+0.18*sin(s.y*9.0),paint),ink);
    ink=top(surface(scoopWell,bearing*0.62,trim*0.80,0.36,paint),ink);
    ink=top(surface(cord(s,vec2(-0.251,-0.226),vec2(-0.156,-0.265),0.009),bearing,trim,0.95,paint),ink);
    ink=top(surface(shank,bearing,trim,0.71+0.22*sin(s.y*6.0),paint),ink);
    float buckle=casing(s,vec2(0.026,-0.041),vec2(0.041,0.047),0.015);
    float pin=cord(s,vec2(0.010,-0.053),vec2(0.042,-0.018),0.007);
    ink=top(surface(max(buckle,-casing(s,vec2(0.026,-0.041),vec2(0.021,0.025),0.010)),bearing,trim,0.81,paint),ink);
    ink=top(surface(pin,bearing,trim,0.77,paint),ink);
    if(style>2.5) {
        vec2 q=vec2(s.x+sin(s.y*9.0)*0.023,s.y);
        float plates=max(casing(q,vec2(-0.059,0.152),vec2(0.218,0.074),0.043),
                         0.008-abs(mod(q.x+0.52,0.102)-0.051));
        ink=top(hard_surface(plates,vec3(0.20,0.28,0.29),vec3(0.79,0.78,0.66),0.44+0.2*sin(q.y*30.0),paint),ink);
    }
    if(style>3.5) {
        float lift=cord(s,vec2(-0.280,0.237),vec2(0.180,0.205),0.030);
        ink=top(surface(lift,dark,trim,0.72,paint),ink);
    }
    return ink;
}
void main() {
    vec2 p=var_texcoord0-vec2(0.5);
    float style=epoch_kit.y;
    float phase=epoch_kit.z;
    float grain=(sin(p.x*373.0+sin(p.y*123.0))*sin(p.y*228.0+phase*6.28))*0.028;
    vec3 matte=epoch_kit.x<1.5 ? vec3(0.72,0.60,0.36) : vec3(0.32,0.43,0.39);
    matte=mix(matte,matte*vec3(0.88,1.1,1.15),phase*0.36);
    if(style>1.5) {
        if(epoch_kit.x<1.5 && epoch_kit.w>1.5 && style>2.5) {
            fragColor=swimmer_work_mantle(p,style,phase,grain);
        } else {
            fragColor=epoch_kit.x<1.5 ? marine_gear(p,style,phase,grain) : ground_gear(p,style,phase,grain);
        }
        return;
    }
    vec3 sheen=vec3(0.79,0.65,0.41);
    vec4 ink=vec4(0.0);
    if(epoch_kit.x<1.5) {
        // A streamlined floating grip and saddle loop below the carapace.
        float loop=min(cord(p,vec2(-0.137,0.24),vec2(-0.085,-0.092),0.019),
                       cord(p,vec2(-0.085,-0.092),vec2(-0.021,-0.15),0.020));
        ink=pigment(loop,matte,grain);
        float fastener=oval(p,vec2(-0.090,-0.108),vec2(0.032,0.040));
        float shaft=cord(p,vec2(-0.078,-0.105),vec2(0.022,-0.284),0.026);
        float bow=oval(p,vec2(0.022,-0.283),vec2(0.118,0.113));
        float recess=oval(p,vec2(0.064,-0.266),vec2(0.080,0.068));
        float grip=max(bow,-recess);
        ink=top(pigment(min(min(fastener,shaft),grip),sheen,grain),ink);
    } else {
        // Ground body: make a tool sling around the shoulders, not a human coat.
        float strap=min(cord(p,vec2(-0.071,0.254),vec2(0.077,-0.074),0.020),
                        cord(p,vec2(0.077,-0.074),vec2(0.145,-0.135),0.018));
        ink=pigment(strap,matte,grain);
        float scoop=oval(p,vec2(-0.092,-0.088),vec2(0.046,0.084));
        float bar=cord(p,vec2(-0.090,-0.106),vec2(0.190,0.034),0.028);
        ink=top(pigment(min(scoop,bar),sheen,grain),ink);
        ink=top(pigment(oval(p,vec2(0.081,-0.028),vec2(0.034,0.049)),matte,grain),ink);
    }
    fragColor=ink;
}
