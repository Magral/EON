#version 140
in mediump vec2 uv;
in lowp vec4 paint_color;
out lowp vec4 color_out;
uniform lowp sampler2D texture_sampler;
uniform fs_uniforms { highp vec4 figure_frame; mediump vec4 figure_ink; mediump vec4 family_ink; mediump vec4 figure_mark; };
float spot(vec2 p,vec2 c,vec2 radius){vec2 d=(p-c)/radius;return 1.0-smoothstep(.56,1.0,dot(d,d));}
void main(){
    vec2 p=(gl_FragCoord.xy-figure_frame.xy)/max(vec2(1.0),figure_frame.zw);
    p.x*=figure_mark.w;
    if(figure_mark.z<-2.5){
        // Pixel bounds measured on the registered 720x760 plant plate.
        // Early shaft tucks under the near lower frond; a raised frond
        // folds over the left side of the cultivation basket handle.
        vec2 q=vec2(.5+p.x,.5-p.y)*vec2(720.,760.);
        bool stone=figure_mark.z>-3.5;
        bool behind=stone ? q.x>=57. && q.x<=90. && q.y>=510. && q.y<=558.
                          : q.x>=604. && q.x<=646. && q.y>=301. && q.y<=347.;
        if(behind!=(figure_mark.x>.5)) discard;
        vec2 shift=vec2(0.);
        // Only the two isolated props, never the mantle or face. At the
        // small gallery size, preserve the fixed grip while giving the
        // stone silhouette and the basket weave room to read.
        if(stone && q.x<156. && q.y>422.){
            vec2 grip=vec2(69.,532.);
            shift=(grip-q)*.189;
        }else if(!stone && q.x>536. && q.y>285.){
            vec2 grip=vec2(633.,321.);
            shift=(grip-q)*.074;
        }
        vec2 sample_uv=uv+dFdx(uv)*shift.x*figure_mark.w*figure_frame.z/720.
                           -dFdy(uv)*shift.y*figure_frame.w/760.;
        color_out=texture(texture_sampler,sample_uv)*paint_color;
        return;
    }
    // A slight, bounded silhouette deformation for single painted cutouts.
    // Always retain a margin inside the original atlas quad, even when rotated.
    vec2 delta=vec2(0.0);
    if(abs(figure_mark.z)>.5){
        delta.y=figure_ink.w*.074*spot(p,vec2(.24,.02),vec2(.30,.46));
        delta.x=(family_ink.w-.5)*.11*spot(p,vec2(-.18,.0),vec2(.30,.45));
        delta*=max(vec2(0.),min(vec2(1.),(.5-abs(p))*18.0));
    }
    bool broad_grazer=abs(figure_mark.z-.25)<.08;
    vec2 shade_point=p;
    if(broad_grazer){
        // A slight, bounded turn at the surviving plate-and-neck joint:
        // raise the existing nose instead of turning this grazer into a
        // human face. Its eyes, throat, shield and working limbs stay attached.
        vec2 hinge=vec2(.153,.282);
        vec2 head=p-hinge;
        vec2 q=head*vec2(.800,1.);
        vec2 leaned=vec2(.978*q.x+.208*q.y,-.208*q.x+.978*q.y)/vec2(.800,1.);
        float weight=spot(p,vec2(.278,.314),vec2(.163,.123));
        delta+=(leaned-head)*weight;
        shade_point=p+delta;
        // Widen the existing eye's visible lid opening, once, in the
        // opaque face only. The muzzle, brow crest and body outline never
        // move, and normal-sized atlas silhouettes are untouched.
        vec2 face=shade_point-vec2(.255,.329);
        delta+=face*vec2(-.33,-.43)*spot(face,vec2(0.),vec2(.052,.026));
    }
    if(abs(figure_mark.z-.42)<.06){
        // Pivot the grip about the original elbow, using one rigid turn
        // through the exposed fingers and wrist. Feather the upper arm
        // into the position-locked body, outside the face and other claw.
        vec2 elbow=vec2(-.292,.078);
        vec2 q=(p-elbow)*vec2(.888889,1.);
        vec2 flex=vec2(.971*q.x-.238*q.y,.238*q.x+.971*q.y)/vec2(.888889,1.)-(p-elbow);
        float arm=(1.-smoothstep(-.347,-.263,p.x))*smoothstep(-.017,.084,p.y);
        arm*=1.-smoothstep(.294,.322,p.y);
        delta+=arm*flex;
        vec2 room=max(vec2(0.),vec2(.497)-abs(p));
        delta=clamp(delta,-room,room);
    }
    vec2 sample_uv=uv+dFdx(uv)*delta.x*figure_mark.w*figure_frame.z+dFdy(uv)*delta.y*figure_frame.w;
    vec4 c=texture(texture_sampler,sample_uv);
    vec3 base=c.rgb/max(c.a,.001);
    float lum=dot(base,vec3(.30,.58,.12));
    // Variations grow out of the body's painted values. Use a gradually
    // changing mantle and a softer ventral coat, rather than a coloured
    // oval laid over the flank. Keep the texture's shadows and fine ink.
    vec2 a=vec2(-.26+.41*figure_mark.x,-.075+.16*figure_mark.y);
    float arch=p.y+.058*sin((p.x+.35)*7.+figure_mark.y*2.);
    vec2 d=(vec2(p.x,arch)-a)/vec2(.26+.13*family_ink.w,.21+.06*figure_mark.x);
    float coat=exp(-.90*dot(d,d));
    float mantle=smoothstep(-.29,.17,arch)*(.67+.33*smoothstep(-.47,.15,p.x));
    float light=smoothstep(.03,.24,lum);
    vec3 weight=vec3(.30,.58,.12);
    vec3 fam_ratio=clamp((family_ink.rgb+.1)/(dot(family_ink.rgb,weight)+.1),vec3(.60),vec3(1.50));
    vec3 fig_ratio=clamp((figure_ink.rgb+.1)/(dot(figure_ink.rgb,weight)+.1),vec3(.57),vec3(1.55));
    vec3 mantle_color=mix(base,vec3(lum),.23)*fam_ratio;
    vec3 coat_color=mix(base,vec3(lum),.38)*fig_ratio*mix(.81,1.22,figure_mark.y);
    vec3 ink=mix(base,mantle_color,mantle*.70*light);
    ink=mix(ink,coat_color,coat*.91*light);
    // Risen swimmers have the same head plate, but the coat field is
    // centred on the torso. At a face stamp almost none of that personal
    // pattern is visible. Reuse its saved mark parameters on this particular
    // painted shield; no change to anatomy, eyes, gills, alpha or grip.
    // Coordinate path follows the arc behind the eye on the 896x540 plate.
    if(abs(figure_mark.z-.12)<.025){
        vec2 head=p-vec2(.130,.282);
        float arc=head.y-.31*head.x-.006*sin(head.x*38.);
        float offset=(figure_mark.y-.5)*.021;
        float half_width=.019+.009*family_ink.w;
        float split=smoothstep(.22,.62,figure_mark.x);
        float field=spot(p,vec2(.130,.282),vec2(.083,.080));
        float first=1.-smoothstep(half_width*.40,half_width,abs(arc-offset+.006*split));
        float second=1.-smoothstep(half_width*.28,half_width*.80,abs(arc-offset-.040));
        float pattern=field*max(first*(1.-.24*split),second*split);
        // Shade the existing material instead of painting a flat insignia.
        // Fine original pigment and facial features are preserved.
        float eye_guard=1.-spot(p,vec2(.192,.296),vec2(.047,.056));
        float signal=pattern*smoothstep(.07,.25,lum)*eye_guard*smoothstep(.239,.257,p.y);
        ink=mix(ink,ink*.62,signal*(1.-split));
        ink=mix(ink,ink*1.65,signal*split);
    }
    // On the broad grazer, the heavy brow and rounded grasping pads
    // fall into the same midtone at portrait size. Keep the painted
    // glints, eyes and digits: grade only these fixed regions, never alpha,
    // pose, local pigment key, or the overlays that contact the hands.
    if(broad_grazer){
        float eye=spot(shade_point,vec2(.258,.329),vec2(.032,.016));
        float amber=smoothstep(.15,.43,lum)*(1.-smoothstep(.72,.93,lum));
        float bright=smoothstep(.47,.85,lum);
        ink*=1.+eye*(.26*amber+.27*bright-.20*(1.-smoothstep(.08,.25,lum)));
        ink=mix(ink,ink*vec3(1.13,1.05,.82),eye*amber*.48);
        float nearpads=spot(p,vec2(.045,-.038),vec2(.086,.068));
        float farpads=spot(p,vec2(.262,-.060),vec2(.082,.068));
        float palms=max(nearpads,farpads);
        // Dark pad join and brighter pad rim, not an added finger line.
        float relief=smoothstep(.23,.48,lum)-.65*(1.-smoothstep(.11,.29,lum));
        ink*=1.+palms*.29*relief;
    }
    color_out=vec4(clamp(ink,0.,1.)*paint_color.rgb*c.a,c.a)*paint_color.a;
}
