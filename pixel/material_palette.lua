-- Pigment transfer table: RGB medians of nine authored material swatches
-- Source SHA256 38843d909eb84ba51fe57702ef064bf0a9a3d69b38f06fe9bd03485004dbe113.
-- Not a geographic texture. Indices derive only from climate and height slope.
local Surface=require "pixel.surface_climate"
local M={}
local function clamp(x,a,b)return math.max(a,math.min(b,x))end
local function mix(a,b,t)return a+(b-a)*t end
local function fade(t)return t*t*(3-2*t)end
local pigments={
 {{141,137,5},{96,152,12},{16,83,27}},
 {{187,125,57},{124,152,59},{48,89,52}},
 {{161,129,83},{135,146,100},{82,101,84}}
}
function M.grade(h,l,r,u,d,east,north)
 local valid=h>0 and math.min(l,r,u,d)>0
 if not valid then return 0,0,0,false end
 local gx,gy=(r-l)*east,(d-u)*north
 local slope=math.sqrt(gx*gx+gy*gy)*.21
 local c=1/math.max(1,slope)
 return clamp(slope,0,1),gx*.21*c,gy*.21*c,true
end
function M.gradient(gx,gy)
 return clamp(math.sqrt(gx*gx+gy*gy)*.21,0,1)
end
function M.apply(r,g,b,h,wet,temp,frost,grade,weight,light)
 if h<=.019 or frost>=.08 or not grade or weight==0 then return r,g,b end
 local arid=Surface.aridity(wet,temp)
 local u=clamp((wet-.27)/.49-arid*.20,0,1)*2
 local elevation=clamp((h-.065)/.24,0,1)
 local v=clamp(math.max(arid*.57,elevation*grade*1.8),0,1)*2
 local i,j=math.min(1,math.floor(u)),math.min(1,math.floor(v))
 local a,c=u-i,v-j
 local p,q,s,t=pigments[j+1][i+1],pigments[j+1][i+2],pigments[j+2][i+1],pigments[j+2][i+2]
 local strength=.78*fade(clamp((h-.019)/.06,0,1))*(1-fade(clamp(frost/.08,0,1)))*(weight or 1)
 local factor=(light or 1)/255
 return mix(r,mix(mix(p[1],q[1],a),mix(s[1],t[1],a),c)*factor,strength),
        mix(g,mix(mix(p[2],q[2],a),mix(s[2],t[2],a),c)*factor,strength),
        mix(b,mix(mix(p[3],q[3],a),mix(s[3],t[3],a),c)*factor,strength)
end
return M
