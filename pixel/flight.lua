local M={ORBIT_MATCH=26.4,SCALE=.12}
function M.clamp(t)return math.max(0,math.min(1,t))end
function M.ease(t)t=M.clamp(t);return t*t*(3-2*t)end
function M.mix(a,b,t)return a+(b-a)*t end
function M.optical(a,b,t)return a*(b/a)^M.ease(t) end
function M.local_zoom(z)return 38*z*M.SCALE/112 end
function M.look(a,p)return vmath.vector3(math.sin(a)*math.cos(p),math.sin(p),math.cos(a)*math.cos(p))end
-- Outline the geographic sector containing the actual aim. On return this
-- is the panned location, not the original selected marker. Longitude
-- wraps naturally through sin/cos; no strip is drawn behind the horizon.
M.OUTLINE_STEPS=4
function M.sector_outline(dir,map,yaw,pitch,zoom)
 local eye=M.look(yaw,pitch)
 if vmath.dot(dir,eye)<.08 then return end
 local right=vmath.normalize(vmath.cross(vmath.vector3(0,1,0),eye))
 local up=vmath.cross(eye,right)
 local w,h=map.width,map.height
 local lon=math.atan2(dir.x,dir.z)
 local lat=math.asin(math.max(-1,math.min(1,dir.y)))
 local col=math.floor((lon/(2*math.pi)+.5)*w)%w
 local row=math.min(h-1,math.max(0,math.floor((.5-lat/math.pi)*h)))
 local left,right_lon=(col/w-.5)*2*math.pi,((col+1)/w-.5)*2*math.pi
 local top,bottom=(.5-row/h)*math.pi,(.5-(row+1)/h)*math.pi
 local scale=50*zoom/112
 local function point(lng,ltt)
  local v=M.look(lng,ltt)
  return {x=scale*vmath.dot(v,right),y=scale*vmath.dot(v,up),depth=vmath.dot(v,eye)}
 end
 local points={}
 for side=0,3 do
  for i=0,M.OUTLINE_STEPS-1 do
   local f=i/M.OUTLINE_STEPS
   if side==0 then points[#points+1]=point(M.mix(left,right_lon,f),top)
   elseif side==1 then points[#points+1]=point(right_lon,M.mix(top,bottom,f))
   elseif side==2 then points[#points+1]=point(M.mix(right_lon,left,f),bottom)
   else points[#points+1]=point(left,M.mix(bottom,top,f)) end
  end
 end
 return points
end
return M
