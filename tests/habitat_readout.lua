local E=require "scripts.eon"
local O=require "scripts.observatory"
local R=require "scripts.habitat_readout"
local trace,present=R.species_population(.15)
assert(trace=="В регионе: <1 усл. ед." and present)
local absent,found=R.species_population(0)
assert(absent=="В регионе не отмечен" and not found)
assert(R.species_population(53.38)=="В регионе: 53 усл. ед.")
assert(R.species_population(nil)=="Нет данных о численности")
assert(R.model_population(0)=="0 усл. ед." and R.model_population(.7)=="<1 усл. ед.")
assert(R.model_population(5321.2)=="5321 усл. ед.")
assert(R.model_population(nil)=="нет данных" and R.model_population(0/0)=="нет данных")
assert(R.species_migration(0,0)==nil and R.species_migration(-1,1)==nil)
assert(R.species_migration(.01,0)=="Прибыло: <0,1")
assert(R.species_migration(0,.27)=="Ушло: 0,3")
assert(R.species_migration(1,.27)=="Прибыло 1 · ушло 0,3")
assert(R.heat_vs_year(.81265,.84261)=="ниже среднего за год")
assert(R.heat_vs_year(.81265,.84261,true)=="ниже годового")
assert(R.heat_vs_year(.23,.18)=="выше среднего за год")
assert(R.heat_vs_year(.49,.493,true)=="около годового")
assert(R.heat_vs_year(.9,.9)=="около среднего за год")
assert(R.heat_vs_year(nil,.4)=="нет данных" and R.heat_vs_year(.4,nil,true)=="нет данных")
assert(R.heat_vs_year("0.4",.5)=="нет данных" and R.heat_vs_year(math.huge,.5)=="нет данных")
assert(R.heat_vs_year(.4,0/0)=="нет данных" and R.heat_vs_year(0,0)~="нет данных")
assert(R.level("moisture",.12)=="сухо" and R.level("moisture",.84)=="влажно")
assert(R.level("fertility",.52)=="среднее")
assert(R.level("biomass",.95)=="много")
assert(R.level("disturbance",.11)=="слабое")
assert(R.level("light",.65)=="слабый" and R.level("light",.72)=="средний" and R.level("light",.84)=="сильный")
assert(R.level("moisture",math.huge)=="—" and R.level("other",.3)=="—")
local function grid(ocean_row)
    local map={width=1,height=4,regions={}}
    for y=1,4 do map.regions[y]={x=1,y=y,biome=y==ocean_row and "ocean" or "grassland"} end
    return map
end
local equator,polar=R.ocean_area_share(grid(2)),R.ocean_area_share(grid(1))
assert(math.abs(equator-math.sqrt(.5)/2)<1e-10 and math.abs(polar-(1-math.sqrt(.5))/2)<1e-10)
assert(equator>1/4 and polar<1/4 and R.ocean_area_share(grid(0))==0)
local broken=grid(1);broken.regions[4]=nil
assert(R.ocean_area_share(nil)==nil and R.ocean_area_share(broken)==nil)
assert(R.heat_vs_year(1.2,.3)=="нет данных")
for _,seed in ipairs({1331161550,87867631,1047290,16619}) do
    local w=E.WorldGen.generate(seed)
    local area=R.ocean_area_share(w.planet.map)
    assert(area and area>=0 and area<=1)
    local climate=w.planet.climate
    local light=climate.insolation
    assert(R.level("light",light)~="—" and climate.insolation==light)
    for i,region in ipairs(w.planet.map.regions) do
        local s=assert(O.region_summary(w,i))
        local old,year=region.temperature,region.climate_mean_temperature
        local phrase=R.heat_vs_year(old,year)
        assert(phrase~="нет данных" and not phrase:find("%%") and not phrase:find("°",1,true))
        assert(region.temperature==old and region.climate_mean_temperature==year)
        for _,fields in ipairs({{"moisture","moisture"},{"fertility","fertility"},{"biomass","biomass"}}) do
            local field,label=fields[1],fields[2]
            local old=region[field]
            local value=R.level(label,s[field])
            assert(value~="—" and not value:find("%%") and not value:find("°",1,true) and not value:find("%d"))
            assert(region[field]==old and s[field]==old)
        end
    end
end
print("PASS: seasonal heat versus this region’s model baseline on 512 regions; missing data and no physical units inferred; latitude-weighted ocean area")
