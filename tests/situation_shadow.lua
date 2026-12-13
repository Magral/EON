local E=require "scripts.eon"
local function simulate(mode)
    local w=E.WorldGen.generate(87867631)
    local run=E.Situations.configure(w,mode)
    local rng=E.RNG.for_biosphere(w)
    for year=1,223 do
        E.Biosphere.step(w,rng)
        if run and year>=222 then
            local match
            for _,r in ipairs(run.predictions) do
                if r.from.region==60 and r.to.region==59 then match=r end
            end
            assert(match and match.expected==match.actual and not match.to.hunger)
            assert(match.to.low==(year==222))
            assert(math.abs(match.actual-(year==222 and .25633825406815 or 0))<1e-8)
            print(year,match.from.food,match.to.food,match.expected,match.actual,match.reason)
        end
    end
    local saved
    sys={save=function(_,s) saved=s return true end,load=function() return {} end}
    assert(E.Save.save(w))
    sys=nil
    print(mode,saved.meta.integrity_checksum,rng:get_state())
    -- Reference from #263 (e7ca2eb), LuaJIT x86_64.
    assert(rng:get_state()==384296546)
    if jit and jit.arch=="x64" then assert(saved.meta.integrity_checksum=="584f6108") end
    return {world=w,rng=rng}
end

local function equal(a,b,path)
    if a==b then return end
    assert(type(a)=="table" and type(b)=="table",path)
    for k,v in pairs(a) do equal(v,b[k],path.."."..k) end
    for k in pairs(b) do assert(a[k]~=nil,path.."."..k) end
end
equal(simulate("off"),simulate("shadow"),"run")
