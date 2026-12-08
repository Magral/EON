-- Local-only comparison of a front hemisphere with the production all-world map.
local M={}
local sqrt,asin,sin,cos,floor=math.sqrt,math.asin,math.sin,math.cos,math.floor
local atan2,pi=math.atan2,math.pi
local clear=string.char(0,0,0,0)
local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
function M.camera(lon,lat)
    return {key=lon..":"..lat,lon=lon*pi/180,sin=sin(lat*pi/180),cos=cos(lat*pi/180)}
end
function M.unproject(x,y,c)
    local zz=1-x*x-y*y
    if zz<0 then return end
    local z=sqrt(zz)
    local latitude=asin(clamp(y*c.cos+z*c.sin,-1,1))
    local longitude=atan2(x,z*c.cos-y*c.sin)+c.lon
    return ((longitude+pi)%(2*pi))/(2*pi), (latitude/pi+.5), z
end
function M.project(u,v,c)
    local l=2*pi*(u-.5)-c.lon
    local a=pi*(v-.5)
    local x=cos(a)*sin(l)
    local z=cos(a)*cos(l)
    local u2=sin(a)*c.cos-z*c.sin
    if sin(a)*c.sin+z*c.cos<0 then return end
    return x,u2
end
function M.focus(column,row,columns,rows)
    local lon=((column-.5)/columns-.5)*360-12
    local lat=(.5-(row-.5)/rows)*180+8
    return M.camera(lon,clamp(lat,-56,56))
end
return M
