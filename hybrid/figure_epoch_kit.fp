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
void main() {
    vec2 p=var_texcoord0-vec2(0.5);
    float style=epoch_kit.y;
    float phase=epoch_kit.z;
    float grain=(sin(p.x*373.0+sin(p.y*123.0))*sin(p.y*228.0+phase*6.28))*0.028;
    vec3 matte=epoch_kit.x<1.5 ? vec3(0.72,0.60,0.36) : vec3(0.32,0.43,0.39);
    matte=mix(matte,matte*vec3(0.88,1.1,1.15),phase*0.36);
    vec3 fitted=mix(matte,vec3(0.27,0.39,0.33),0.45);
    vec3 sheen=style>2.5 ? vec3(0.58,0.67,0.65) : vec3(0.79,0.65,0.41);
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
        if(style>1.5) {
            float floatpod=oval(p,vec2(-0.108,-0.11),vec2(0.116,0.086));
            float hitch=cord(p,vec2(-0.202,0.12),vec2(-0.16,-0.123),0.025);
            ink=top(pigment(min(floatpod,hitch),fitted,grain),ink);
            ink=top(pigment(cord(p,vec2(-0.164,-0.087),vec2(-0.036,-0.117),0.013),sheen,grain),ink);
        }
        if(style>2.5) {
            float shell=oval(p,vec2(-0.162,0.082),vec2(0.15,0.17));
            float slit=oval(p,vec2(-0.134,0.090),vec2(0.091,0.073));
            ink=top(pigment(max(shell,-slit),sheen,grain),ink);
        }
        if(style>3.5) ink=top(pigment(cord(p,vec2(-0.214,0.145),vec2(-0.265,-0.15),0.033),matte,grain),ink);
    } else {
        // Ground body: make a tool sling around the shoulders, not a human coat.
        float strap=min(cord(p,vec2(-0.071,0.254),vec2(0.077,-0.074),0.020),
                        cord(p,vec2(0.077,-0.074),vec2(0.145,-0.135),0.018));
        ink=pigment(strap,matte,grain);
        float scoop=oval(p,vec2(-0.092,-0.088),vec2(0.046,0.084));
        float bar=cord(p,vec2(-0.090,-0.106),vec2(0.190,0.034),0.028);
        ink=top(pigment(min(scoop,bar),sheen,grain),ink);
        ink=top(pigment(oval(p,vec2(0.081,-0.028),vec2(0.034,0.049)),matte,grain),ink);
        if(style>1.5) {
            float drape=max(oval(p,vec2(-0.06,0.047),vec2(0.221,0.186)),p.y-0.155);
            ink=top(pigment(drape,fitted,grain),ink);
            ink=top(pigment(cord(p,vec2(-0.215,0.028),vec2(0.104,-0.069),0.016),sheen,grain),ink);
        }
        if(style>2.5) {
            vec2 q=vec2(p.x+sin(p.y*9.0)*0.024,p.y);
            float plates=max(oval(q,vec2(-0.053,0.06),vec2(0.205,0.134)),
                             0.010-abs(mod(q.x+0.5,0.082)-0.041));
            ink=top(pigment(plates,sheen,grain),ink);
        }
        if(style>3.5) ink=top(pigment(cord(p,vec2(-0.209,0.22),vec2(0.139,0.17),0.022),sheen,grain),ink);
    }
    fragColor=ink;
}
