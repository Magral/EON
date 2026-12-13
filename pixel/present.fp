#version 140
in highp vec2 var_texcoord0;
out vec4 out_fragColor;
uniform highp sampler2D baked_pixel;
void main() { out_fragColor = texture(baked_pixel, var_texcoord0); }
