#version 140
in mediump vec2 uv;
in lowp vec4 paint_color;
out lowp vec4 color_out;
uniform lowp sampler2D texture_sampler;
uniform fs_uniforms { highp vec4 home_frame; highp vec4 home_grade; };
void main(){
    vec2 p=(gl_FragCoord.xy-home_frame.xy)/max(vec2(1.),home_frame.zw)+.5;
    vec4 c=texture(texture_sampler,uv);
    float rear=home_grade.y;
    vec3 base=c.rgb/max(.001,c.a);
    // Air perspective affects the image, never the number or projected
    // order of lots. Keep the original painted details and incident light.
    float lum=dot(base,vec3(.2126,.7152,.0722));
    float warm=smoothstep(.048,.36,base.r-base.b);
    base=mix(base,vec3(lum)*vec3(1.05,1.,.94),.15+.17*rear);
    base*=vec3(1.015,.989,.949);
    base+=warm*(home_grade.x-.5)*vec3(.066,.031,-.018);
    base=mix(base,vec3(.58,.53,.409),rear*(.15+.12*home_grade.x));
    // Irregular, shallow umber at the foundation, no drawn street, built-in
    // cast shadow, plants or invented material in the isolated source art.
    float lip=.011+.007*sin(32.*p.x+home_grade.x*12.)+.004*sin(91.*p.x);
    float contact=1.-smoothstep(lip,lip+.094,p.y);
    base=mix(base,base*.61+vec3(.072,.056,.034),contact*(.76-.12*rear));
    float alpha=c.a*paint_color.a;
    color_out=vec4(clamp(base*paint_color.rgb,0.,1.)*alpha,alpha);
}
