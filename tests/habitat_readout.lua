local E=require "scripts.eon"
local O=require "scripts.observatory"
local R=require "scripts.habitat_readout"
assert(R.level("heat",0)=="прохладно")
assert(R.level("heat",1/3)=="умеренно")
assert(R.level("heat",2/3)=="жарко")
assert(R.level("moisture",.12)=="сухо" and R.level("moisture",.84)=="влажно")
assert(R.level("fertility",.52)=="среднее")
assert(R.level("biomass",.95)=="много")
assert(R.level("disturbance",.11)=="слабое")
assert(R.level("light",.65)=="слабый" and R.level("light",.72)=="средний" and R.level("light",.84)=="сильный")
assert(R.level("heat",nil)=="—" and R.level("heat","0.4")=="—" and R.level("heat",0/0)=="—")
assert(R.level("heat",math.huge)=="—" and R.level("other",.3)=="—")
for _,seed in ipairs({1331161550,87867631,1047290,16619}) do
    local w=E.WorldGen.generate(seed)
    local climate=w.planet.climate
    local light=climate.insolation
    assert(R.level("light",light)~="—" and climate.insolation==light)
    for i,region in ipairs(w.planet.map.regions) do
        local s=assert(O.region_summary(w,i))
        for _,fields in ipairs({{"temperature","heat"},{"moisture","moisture"},{"fertility","fertility"},{"biomass","biomass"}}) do
            local field,label=fields[1],fields[2]
            local old=region[field]
            local value=R.level(label,s[field])
            assert(value~="—" and not value:find("%%") and not value:find("°",1,true) and not value:find("%d"))
            assert(region[field]==old and s[field]==old)
        end
    end
end
print("PASS: honest habitat bands on 512 generated regions; no physical units inferred")
