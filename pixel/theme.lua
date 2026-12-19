-- Common native projection for sector readings. This transports colors only:
-- the simulation and human-readable readouts keep their original precision.
local M={WIDTH=16,HEIGHT=8}
local layers={temperature=true,moisture=true,biomass=true,competition=true,disease=true,disaster=true}
function M.supported(layer,map)
 return layers[layer]==true and map and map.width==M.WIDTH and map.height==M.HEIGHT
     and #map.regions==M.WIDTH*M.HEIGHT
end
local function byte(x)
 return math.floor(math.max(0,math.min(1,x))*255+.5)
end
-- Invert the same orthographic projection and sector bins as globe.fp.
-- A nearest projected centre can cross the rendered boundary at high latitudes.
function M.pick(px,py,yaw,pitch)
 local zz=1-px*px-py*py
 if zz<0 then return end
 local z=math.sqrt(zz)
 local sy,cy,sp,cp=math.sin(yaw),math.cos(yaw),math.sin(pitch),math.cos(pitch)
 local dx=px*cy-py*sy*sp+z*sy*cp
 local dy=py*cp+z*sp
 local dz=-px*sy-py*cy*sp+z*cy*cp
 local lon=math.atan2(dx,dz)
 local lat=math.asin(math.max(-1,math.min(1,dy)))
 local cx=math.floor((lon/(2*math.pi)+.5)%1*M.WIDTH)
 local cy_=math.max(0,math.min(M.HEIGHT-1,math.floor((.5-lat/math.pi)*M.HEIGHT)))
 return cy_*M.WIDTH+cx+1
end
function M.pack(values,color)
 local out={}
 for i=1,M.WIDTH*M.HEIGHT do
  local c=color(values[i])
  out[i]=string.char(byte(c.x),byte(c.y),byte(c.z))
 end
 return table.concat(out)
end
function M.decode(bytes,vector4)
 local out={}
 for i=1,#bytes,12 do
  local a,b,c,d,e,f,g,h,j,k,l,m=bytes:byte(i,i+11)
  out[#out+1]=vector4(a*65536+b*256+c,d*65536+e*256+f,g*65536+h*256+j,k*65536+l*256+m)
 end
 return out
end
return M
