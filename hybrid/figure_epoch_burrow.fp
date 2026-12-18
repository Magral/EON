#version 140
in highp vec2 var_texcoord0;
out lowp vec4 fragColor;
uniform fs_uniforms { highp vec4 epoch_kit; };

// Only the documented flat burrower. A low case clips to the middle flank
// of the carapace. Eyes, front paws, rear pads, crest profile and tail stay open.
float strap(vec2 p,vec2 a,vec2 b,float r) {
    vec2 d=b-a;
    return length(p-a-d*clamp(dot(p-a,d)/dot(d,d),0.0,1.0))-r;
}
float scale_shape(vec2 p,vec2 at,vec2 span) {
    return (length((p-at)/span)-1.0)*min(span.x,span.y);
}
vec4 pigment(float d,vec3 tone,float grain) {
    float a=1.0-smoothstep(-0.005,0.008,d);
    vec3 fill=tone*(0.78+0.21*smoothstep(-0.045,-0.002,d)+grain);
    return vec4(fill*a,a);
}
vec4 top(vec4 a,vec4 b) { return a+b*(1.0-a.a); }
// A short split working wrap follows the low carapace. The outer plates
// remain visible against the light, and the feet and digging claws stay free.
// Simulated technologies date this reconstruction, not material ownership.
float ink_noise(vec2 p) {
    vec2 i=floor(p),f=fract(p);
    f=f*f*(3.0-2.0*f);
    vec4 n=fract(sin(dot(i,vec2(19.09,71.19))+vec4(0.,19.09,71.19,90.28))*437.27);
    return mix(mix(n.x,n.y,f.x),mix(n.z,n.w,f.x),f.y);
}
vec4 dyed(float d,vec3 shadow,vec3 light,float shade,float grain) {
    float a=1.0-smoothstep(-.004,.008,d);
    vec3 fill=mix(shadow,light,clamp(shade,0.,1.))*(.91+.09*smoothstep(-.04,-.003,d)+grain);
    return vec4(fill*a,a);
}
vec4 work_wrap(vec2 p,float variation,float grain) {
    if(p.x<-.333 || p.x>.198 || p.y<-.179 || p.y>.353) return vec4(0.);
    vec3 ink=vec3(.081,.144,.146);
    vec3 blue=mix(vec3(.246,.459,.450),vec3(.314,.477,.420),variation*.52);
    vec3 yarn=vec3(.738,.668,.427);
    float neck=.149-.30*(p.y+.012)*(p.y+.012)-.10*(p.y+.133);
    float rear=-.267+.60*(p.y-.138)*(p.y-.138)-.12*(p.y-.13);
    float collar=.291-.87*(p.x+.072)*(p.x+.072)+.018*sin(p.x*13.+1.9);
    float lower=-.064+.452*(p.x+.092)-.024*sin(p.x*15.3+.38)
        -.027*exp(-116.*(p.x+.172)*(p.x+.172));
    float cloth=max(max(p.y-collar,lower-p.y),max(rear-p.x,p.x-neck));
    float flank=scale_shape(p,vec2(-.063,.078),vec2(.284,.243));
    float drop=(1.-smoothstep(.006,.048,cloth-.008))*(1.-smoothstep(-.045,-.012,flank))*.38;
    vec4 coat=vec4(ink*.28*drop,drop);
    float bias=p.x-.19*p.y+sin(p.y*11.2+p.x*5.7+variation)*.021;
    float fold=.19*sin(bias*56.)+.12*sin(bias*29.+.87)+.06*sin(bias*99.+.41);
    float fall=.36*smoothstep(lower-.03,collar+.09,p.y+.037*sin(p.x*22.));
    float nap=(ink_noise(p*vec2(123.,89.)+vec2(variation*13.,variation*17.))-.5)*.11+grain;
    coat=top(dyed(cloth,ink,blue,.36+fold+fall,nap),coat);
    // Folded front closes under the contour behind the shoulder, not on
    // top of the eye. A double hem is legible even in the card view.
    float split=p.x-.025+.31*p.y+.024*sin(p.y*13.);
    float flap=max(cloth+.007,abs(split)-.025);
    coat=top(dyed(flap,ink,blue,.28+fold+fall,nap),coat);
    float welt=max(cloth+.007,abs(split+.023)-.005);
    float hem=max(cloth+.006,abs(p.y-lower-.019)-.007);
    coat=top(dyed(min(welt,hem),ink,yarn,.53+fold,nap),coat);
    float band=max(cloth+.008,abs(p.y-lower-.038)-.012);
    coat=top(dyed(band,ink,blue,.62+.24*sin(p.x*111.),nap),coat);
    float neckseam=max(cloth+.007,abs(p.x-neck+.014)-.007);
    coat=top(dyed(neckseam,ink,yarn,.42+fold,nap),coat);
    return coat;
}
void main() {
    float age=epoch_kit.y;
    if(abs(epoch_kit.x-3.0)>.1 || age<.5 || age>4.5) {
        fragColor=vec4(0.0);
        return;
    }
    vec2 p=var_texcoord0-vec2(.5);
    float grain=sin(p.x*307.0+sin(p.y*109.0))*sin(p.y*212.0+epoch_kit.z*6.28)*.031;
    vec3 case_color=mix(vec3(.34,.26,.23),vec3(.29,.38,.35),epoch_kit.z*.34);
    vec3 binding=vec3(.60,.54,.39), tool=age>2.5?vec3(.58,.68,.67):vec3(.75,.69,.52);
    float clip1=strap(p,vec2(-.171,.243),vec2(-.185,.069),.014);
    float clip2=strap(p,vec2(-.021,.249),vec2(-.041,.071),.016);
    vec4 ink=work_wrap(p,epoch_kit.z,grain);
    ink=top(pigment(min(clip1,clip2),binding*.84,grain),ink);
    float sheath=strap(p,vec2(-.225,.101),vec2(.085,.135),.038);
    ink=top(pigment(sheath,case_color,grain),ink);
    float seam=strap(p,vec2(-.202,.077),vec2(.068,.106),.007);
    ink=top(pigment(seam,binding*.84,grain),ink);
    float tool_head=max(scale_shape(p,vec2(.056,.128),vec2(.047,.054)),.012-abs(p.y-.127));
    float handle=strap(p,vec2(-.122,.132),vec2(.054,.144),.013);
    ink=top(pigment(min(tool_head,handle),tool,grain),ink);
    if(age>1.5) {
        float package=strap(p,vec2(-.181,.184),vec2(-.041,.194),.044);
        ink=top(pigment(package,case_color*1.36,grain),ink);
        ink=top(pigment(strap(p,vec2(-.112,.15),vec2(-.112,.218),.009),binding,grain),ink);
    }
    if(age>2.5) {
        float case_frame=max(scale_shape(p,vec2(-.09,.171),vec2(.126,.090)),
                             -scale_shape(p,vec2(-.09,.171),vec2(.108,.070)));
        ink=top(pigment(case_frame,tool,grain),ink);
    }
    if(age>3.5) {
        float slide=strap(p,vec2(-.22,.060),vec2(.074,.095),.011);
        ink=top(pigment(slide,tool,grain),ink);
    }
    fragColor=ink;
}
