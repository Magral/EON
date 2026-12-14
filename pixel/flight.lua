local M={ORBIT_MATCH=26.4,SCALE=.12}
function M.clamp(t)return math.max(0,math.min(1,t))end
function M.ease(t)t=M.clamp(t);return t*t*(3-2*t)end
function M.mix(a,b,t)return a+(b-a)*t end
function M.optical(a,b,t)return a*(b/a)^M.ease(t) end
function M.local_zoom(z)return 38*z*M.SCALE/112 end
function M.look(a,p)return vmath.vector3(math.sin(a)*math.cos(p),math.sin(p),math.cos(a)*math.cos(p))end
function M.outline(dir,yaw,pitch,zoom,ratio)
 local eye=M.look(yaw,pitch)
 if vmath.dot(dir,eye)<.08 then return end
 local right=vmath.normalize(vmath.cross(vmath.vector3(0,1,0),eye))
 local up=vmath.normalize(vmath.cross(eye,right))
 local hh=112/zoom
 return .5+50*vmath.dot(dir,right)/(hh*ratio),.5+50*vmath.dot(dir,up)/hh,math.min(.129,3.8/hh)
end
return M
