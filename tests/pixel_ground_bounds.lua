-- Headless contracts: set destination metadata after a real Stream.step install,
-- then test the exact outgoing Scene request and subsequent ground render options.
local slots, last, requested, calls={},{},nil,{}
local on=true
sys={get_config_int=function(k,d)
    return k=="eon.test_stock_cull" and (on and 1 or 0) or d
end}
hash=function(x)return x end
local function noop()end
local marker={__mul=function()return "viewproj" end,__add=function()return false end}
vmath=setmetatable({},{__index=function()
    return function()return setmetatable({},marker)end
end})
local fail
local height={-4,-.50,-4,4,20,4}
package.loaded["pixel.patch"]={
    SIZE=10, STEP=1, chunk=function(ctx)
        return {geometry=true},{bounds=ctx.want_bounds and not ctx.missing and height or nil}
    end
}
package.loaded.socket={gettime=function()return 0 end}
resource={
    set_buffer=function(path,src)
        last.path=path
        slots[path]=slots[path] or {}
        slots[path].geometry=src.geometry
    end,
    get_buffer=function(path)return slots[path]end
}
local function write(buf,tag,bounds,tp)
    assert(tag=="AABB" and tp=="float32")
    assert(buf==slots[last.path] and buf.geometry)
    if fail=="throw" then error("injected stale bounds write failure") end
    if fail=="false" then return false end
    buf.AABB=bounds
end
buffer={VALUE_TYPE_FLOAT32="float32",set_metadata=write}
graphics=setmetatable({},{__index=function(_,k)return k end})
render=setmetatable({draw=function(pred,opts)
    if pred=="ground" then calls[#calls+1]={has_frustum=opts.frustum=="viewproj"} end
end},{__index=function()return noop end})
msg={post=function(_,what,q)
    assert(what=="eon_pixel_map_bake")
    requested=q
end}
package.loaded["pixel.tiles"]={}
package.loaded["pixel.observations"]={}
package.loaded["pixel.migration"]={}
package.loaded["pixel.species_range"]={}
package.loaded["pixel.theme"]={}
package.loaded["pixel.approach"]={}
package.loaded["pixel.towns"]={}
package.loaded["pixel.flight"]={}
package.loaded["pixel.surface_climate"]={}
local Stream=require "pixel.stream"
local Scene=require "pixel.scene"
local function up(f,name)
    for i=1,100 do
        local n,v=debug.getupvalue(f,i)
        if not n then break end
        if n==name then return v end
    end
    error("missing upvalue "..name)
end
local request=up(Scene.draw,"request")
assert(loadfile("pixel/eon_map.render_script"))()
local bake=up(update,"bake_pixel")
local function run(missing)
    local s=Stream.new({missing=missing})
    Stream.step(s)
    assert(s.grid["0:0"], "render metadata must not change chunk readiness")
    return s
end
local function check(s,want)
    requested,calls=nil,{}
    request({world={meta={seed=12,year=0}}},
        {stream=s,yaw=0,pitch=0,zoom=8,x=0,z=0,aspect=1,lzoom=1,clock=0,tilt=1,blend=.62},true)
    assert(requested.safe_ground_bounds==want, "the current stream must gate the same bake message")
    bake({pixel_request=requested,pixel_target="test",pixel_ground_pred="ground",pixel_water={},pixel_pred="orbit",
        pixel_constants={}})
    assert(#calls==2 and calls[1].has_frustum==want and calls[2].has_frustum==want,
        "depth and color must take the same conservative guard")
end
local s=run()
local first=last.path
assert(s.bounds_ok and slots[first].AABB==height)
check(s,true)

-- Reuse the same destination and simulate a metadata write failure. Old
-- metadata stays there, but the next bake must always draw without a frustum.
slots[first].AABB={100,100,100,101,101,101}
local stale=slots[first].AABB
fail="throw"
s=run()
assert(last.path==first and slots[first].AABB==stale and not s.bounds_ok and not s.ctx.want_bounds)
check(s,false)

fail="false"
s=run()
assert(slots[first].AABB==stale and not s.bounds_ok)
check(s,false)
fail=nil
s=run(true)
assert(slots[first].AABB==stale and not s.bounds_ok)
check(s,false)

buffer.set_metadata=nil
s=run()
assert(not s.bounds_ok and not s.ctx.want_bounds)
check(s,false)
buffer.set_metadata=write
local get=resource.get_buffer
resource.get_buffer=nil
s=run()
assert(not s.bounds_ok)
check(s,false)
resource.get_buffer=get

on=false
s=run()
assert(not s.bounds_ok and not s.ctx.want_bounds)
check(s,false)
print("pixel_ground_bounds: normal destination AABB and both frustum passes; missing APIs, missing bounds, reused stale bounds (throw/false), default off all fail open visually")
