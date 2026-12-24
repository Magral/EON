#version 140
// The isolated shell plate contains no water. Its transparent aperture
// remains the actual sea behind it, while only opaque lower feet receive
// the shallow water tint and soft immersion edge. Reflection is separate.
in mediump vec2 uv;
in lowp vec4 paint_color;
out lowp vec4 color_out;
uniform lowp sampler2D texture_sampler;
uniform fs_uniforms { highp vec4 shell_frame; highp vec4 shell_mode; };
void main() {
    vec2 p=(gl_FragCoord.xy-shell_frame.xy)/max(vec2(1.0),shell_frame.zw)+.5;
    vec4 c=texture(texture_sampler,uv);
    vec3 base=c.rgb/max(c.a,.001)*paint_color.rgb;
    float alpha=c.a*paint_color.a;
    vec3 sea=vec3(.09,.30,.39);
    if(shell_mode.x>.5){
        float wake=.5+.5*sin(p.y*18.+.8*sin(p.x*17.));
        base=mix(base,sea,.52);
        alpha*=smoothstep(.01,.70,p.y)*(.74+.26*wake);
    } else {
        float line=.041+.009*sin(p.x*22.)+.007*sin(p.x*39.+.6);
        float submerged=1.-smoothstep(line,line+.065,p.y);
        base=mix(base,base*.57+sea*.28,submerged*.85);
        alpha*=smoothstep(line-.029,line-.010,p.y);
        float shallows=1.-smoothstep(.007,.023+fwidth(p.y),abs(p.y-line-.003));
        base+=vec3(.10,.18,.17)*shallows*.38;
    }
    color_out=vec4(clamp(base,0.,1.)*alpha,alpha);
}
