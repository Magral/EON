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
    local actual_checksum=saved.meta.integrity_checksum
    local figures=assert(w.civilization.figures,"fixture should contain named figures")
    assert(saved.civilization.figures and saved.civilization.figures.sequence==figures.sequence,
        "save lost the figures registry")

    -- The #263 checksum predates named figures. Compare the same projection
    -- without mutating the world or dropping any old simulation/save fields.
    local legacy_world={}
    for k,v in pairs(w) do legacy_world[k]=v end
    legacy_world.civilization={}
    for k,v in pairs(w.civilization) do
        if k~="figures" then legacy_world.civilization[k]=v end
    end
    assert(E.Save.save(legacy_world))
    sys=nil
    print(mode,actual_checksum,saved.meta.integrity_checksum,rng:get_state())
    assert(rng:get_state()==384296546)
    if jit and jit.arch=="x64" then assert(saved.meta.integrity_checksum=="584f6108") end
    return {world=w,rng=rng,checksum=actual_checksum}
end

local function equal(a,b,path)
    if a==b then return end
    assert(type(a)=="table" and type(b)=="table",path)
    for k,v in pairs(a) do equal(v,b[k],path.."."..k) end
    for k in pairs(b) do assert(a[k]~=nil,path.."."..k) end
end
equal(simulate("off"),simulate("shadow"),"run")
