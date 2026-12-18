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
    vec4 ink=pigment(min(clip1,clip2),binding,grain);
    float sheath=strap(p,vec2(-.225,.101),vec2(.085,.135),.038);
    ink=top(pigment(sheath,case_color,grain),ink);
    float seam=strap(p,vec2(-.202,.077),vec2(.068,.106),.007);
    ink=top(pigment(seam,binding,grain),ink);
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
