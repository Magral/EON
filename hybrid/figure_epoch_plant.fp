#version 140
in highp vec2 var_texcoord0;
out lowp vec4 fragColor;
uniform fs_uniforms { highp vec4 epoch_kit; };

// Sole anchor of the flat plant plate: the root crown below the frond joints.
// The transparent overlay never colors the fronds, curled tips or leaf folds.
float strip(vec2 p,vec2 a,vec2 b,float radius) {
    vec2 d=b-a;
    return length(p-a-d*clamp(dot(p-a,d)/dot(d,d),0.0,1.0))-radius;
}
float oval(vec2 p,vec2 at,vec2 span) {
    return (length((p-at)/span)-1.0)*min(span.x,span.y);
}
vec4 paint(float d,vec3 tone,float grain,float y) {
    float a=1.0-smoothstep(-.0038,.0038,d);
    float edge=smoothstep(-.032,-.004,d);
    vec3 fill=tone*(.76+grain+.17*(1.0-edge)+.21*smoothstep(.04,.18,y));
    return vec4(fill*a,a);
}
vec4 over(vec4 pigment,vec4 ground) { return pigment+ground*(1.0-pigment.a); }
// Four clockwise straight edges form one tapered gore; no internal seam.
// Edges are constant per panel, so only four dot products vary by fragment.
float edge(vec2 p,vec2 a,vec2 b) {
    vec2 d=b-a;
    return dot(p-a,vec2(-d.y,d.x)*inversesqrt(dot(d,d)));
}
vec4 panel(vec2 p,vec2 a,vec2 b,vec2 c,vec2 d,vec3 tone,float grain) {
    return paint(max(max(edge(p,a,b),edge(p,b,c)),max(edge(p,c,d),edge(p,d,a))),tone,grain,p.y);
}
void main() {
    float kit=epoch_kit.y;
    if(abs(epoch_kit.x-4.0)>.1 || kit<.5 || kit>4.5) {
        fragColor=vec4(0.0);
        return;
    }
    vec2 p=var_texcoord0;
    float grain=sin(p.x*279.0+sin(p.y*123.0))*sin(p.y*373.0+epoch_kit.z*6.28)*.047;
    vec3 bark=mix(vec3(.39,.21,.128),vec3(.30,.39,.254),epoch_kit.z*.34);
    vec3 fibre=vec3(.74,.57,.31), dry_paste=vec3(.61,.49,.33);
    vec3 fitting=kit>2.5?vec3(.59,.66,.57):dry_paste;
    // A short padded clip, not a garment: only on the outward-facing base.
    vec4 mantle=vec4(0.);
    if(kit>1.5) {
        // Split root mantle: low side gores bear the pouches, with a central
        // opening left free. Stalks, fan leaves and terminal curls stay bare.
        vec3 teal=mix(vec3(.12,.43,.42),vec3(.29,.50,.40),epoch_kit.z);
        vec3 amber=vec3(.92,.62,.27);
        mantle=panel(p,vec2(.304,.164),vec2(.439,.196),vec2(.457,.064),vec2(.247,.036),teal*.80,grain);
        mantle=over(panel(p,vec2(.544,.185),vec2(.665,.164),vec2(.736,.047),vec2(.536,.062),teal*1.12,grain),mantle);
        mantle=over(panel(p,vec2(.388,.192),vec2(.479,.199),vec2(.452,.046),vec2(.322,.029),teal*1.23,grain),mantle);
        mantle=over(panel(p,vec2(.505,.199),vec2(.581,.183),vec2(.654,.035),vec2(.539,.052),teal*.94,grain),mantle);
        float trim=min(strip(p,vec2(.253,.046),vec2(.327,.056),.005),
                       strip(p,vec2(.330,.040),vec2(.447,.056),.006));
        trim=min(trim,strip(p,vec2(.543,.061),vec2(.643,.046),.006));
        trim=min(trim,strip(p,vec2(.646,.071),vec2(.723,.059),.005));
        mantle=over(paint(trim,amber,grain,p.y),mantle);
        float neck=min(strip(p,vec2(.305,.162),vec2(.476,.195),.011),
                       strip(p,vec2(.508,.194),vec2(.665,.162),.011));
        mantle=over(paint(neck,bark,grain,p.y),mantle);
    }
    float brace=min(strip(p,vec2(.397,.103),vec2(.492,.081),.026),
                    strip(p,vec2(.492,.081),vec2(.607,.103),.026));
    vec4 ink=over(paint(brace,bark,grain,p.y),mantle);
    float stitching=min(strip(p,vec2(.409,.094),vec2(.490,.076),.005),
                        strip(p,vec2(.495,.075),vec2(.598,.095),.005));
    ink=over(paint(stitching,fibre,grain,p.y),ink);
    if(kit<1.5) {
        // One rough probing tool, seated in the short base clip.
        float shaft=strip(p,vec2(.474,.096),vec2(.578,.149),.009);
        float head=oval(p,vec2(.574,.147),vec2(.024,.014));
        ink=over(paint(min(shaft,head),vec3(.75,.68,.49),grain,p.y),ink);
        ink=over(paint(strip(p,vec2(.51,.102),vec2(.501,.124),.006),fibre,grain,p.y),ink);
    } else {
        // Worked-stock stage: nested modular holders, still below the stems.
        float nest1=oval(p,vec2(.451,.131),vec2(.045,.037));
        float nest2=oval(p,vec2(.544,.124),vec2(.044,.033));
        ink=over(paint(min(nest1,nest2),fitting,grain,p.y),ink);
        float inlay=min(oval(p,vec2(.451,.143),vec2(.030,.016)),
                        oval(p,vec2(.544,.136),vec2(.030,.015)));
        ink=over(paint(inlay,bark*.78,grain,p.y),ink);
        float pins=min(strip(p,vec2(.432,.111),vec2(.434,.121),.004),
                       strip(p,vec2(.522,.104),vec2(.524,.114),.004));
        ink=over(paint(pins,fibre*1.04,grain,p.y),ink);
        if(kit>2.5) {
            float bridge=strip(p,vec2(.476,.124),vec2(.522,.120),.009);
            ink=over(paint(bridge,fitting,grain,p.y),ink);
        }
        if(kit>3.5) {
            float gate=strip(p,vec2(.432,.149),vec2(.563,.140),.005);
            ink=over(paint(gate,fitting*.75,grain,p.y),ink);
        }
    }
    fragColor=ink;
}
