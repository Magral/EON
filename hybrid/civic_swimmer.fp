#version 140
// Water tint is on the portrait itself, so no sticker-like rectangular well
// or shoreline inferred below it. A shallow foreplane fades the lower fins;
// preserve the recognition of its original eyes, palps and feeding fans.
in mediump vec2 uv;
in lowp vec4 paint_color;
out lowp vec4 color_out;
uniform lowp sampler2D texture_sampler;
uniform fs_uniforms { highp vec4 swimmer_frame; };
void main() {
    vec2 p=(gl_FragCoord.xy-swimmer_frame.xy)/max(vec2(1.0),swimmer_frame.zw)+.5;
    float contour=.72+.056*sin(p.x*11.+p.y*2.)+.027*sin(p.x*23.-1.21);
    float depth=smoothstep(.03,.72,contour-p.y);
    vec4 c=texture(texture_sampler,uv);
    vec3 base=c.rgb/max(c.a,.001);
    float ray=sin(p.x*10.0+p.y*23.0+.45*sin(p.x*13.0));
    vec3 sea=mix(base*vec3(.82,.95,1.02),vec3(.115,.34,.45),.12+.31*depth);
    sea+=vec3(.19,.35,.37)*smoothstep(.76,.96,ray)*(.13+.14*depth);
    float alpha=c.a*paint_color.a*(.98-.26*depth);
    color_out=vec4(clamp(sea*paint_color.rgb,0.,1.)*alpha,alpha);
}
