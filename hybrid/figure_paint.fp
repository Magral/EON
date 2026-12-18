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
    // A slight, bounded silhouette deformation for single painted cutouts.
    // Always retain a margin inside the original atlas quad, even when rotated.
    vec2 delta=vec2(0.0);
    if(abs(figure_mark.z)>.5){
        delta.y=figure_ink.w*.074*spot(p,vec2(.24,.02),vec2(.30,.46));
        delta.x=(family_ink.w-.5)*.11*spot(p,vec2(-.18,.0),vec2(.30,.45));
        delta*=max(vec2(0.),min(vec2(1.),(.5-abs(p))*18.0));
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
    color_out=vec4(clamp(ink,0.,1.)*paint_color.rgb*c.a,c.a)*paint_color.a;
}
