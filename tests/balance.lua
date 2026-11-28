-- Deterministic, unassisted worlds. Each worker emits one row per seed.
package.path="./?.lua;"..package.path
local EON=require "scripts.eon"
local start=assert(tonumber(arg[1] or "1"))
local count=assert(tonumber(arg[2] or "1"))
local years=assert(tonumber(arg[3] or "1000"))
local label=arg[4] or "candidate"
local function finite(x) return type(x)=="number" and x==x and x>=0 and x<math.huge end
print("variant,seed,years,first_sapience,last_alive_year,final_societies,peak_societies,peak_population,final_population,max_era,industrial_year,scientific_year,information_year,prespace_year,outcome,outcome_year,living_species,peak_species,biomass,extinctions,disasters,history_count")
for index=start,start+count-1 do
    local seed=index*7919+20261128
    local w=EON.WorldGen.generate(seed)
    local rng=EON.RNG.from_state and EON.RNG.from_state(w.rng_states.biosphere) or EON.RNG.new(w.rng_states.biosphere)
    local first,last,peak,era,era_years=0,0,0,0,{}
    local population_peak=0
    for y=1,years do
        EON.Biosphere.step(w,rng)
        local c,b=w.civilization,w.planet.biosphere
        assert(w.meta.year==y and w.meta.schema_version==2,"timeline or schema drift")
        assert(finite(c.population) and finite(b.total_population),"nonfinite population")
        assert(#c.societies<=32 and #c.settlements<=64 and #b.species<=32,"capacity exceeded")
        local live=0
        for _,v in ipairs(c.societies) do
            if not v.extinct and v.population>0 then
                live=live+1
                local t=v.technology and v.technology.era or 0
                era=math.max(era,t)
                for k=1,t do if not era_years[k] then era_years[k]=y end end
            end
        end
        if live>0 then if first==0 then first=y end; last=y end
        peak=math.max(peak,live)
        population_peak=math.max(population_peak,c.population)
        if y%25==0 then
            for _,s in ipairs(b.species) do
                for _,p in ipairs(s.populations) do assert(finite(p),"invalid regional population") end
            end
            for _,r in ipairs(w.planet.map.regions) do
                assert(finite(r.minerals) and finite(r.fuel_reserve),"invalid finite resource")
            end
        end
    end
    local b,c,p=w.planet.biosphere,w.civilization,w.planetary
    local values={label,seed,years,first,last,c.living_societies,peak,math.floor(population_peak),
        math.floor(c.population),era,era_years[1] or 0,era_years[2] or 0,era_years[3] or 0,era_years[4] or 0,
        p.outcome and p.outcome.kind or "none",p.outcome and p.outcome.year or 0,
        b.living_species,b.peak_living_species,string.format("%.6f",b.biomass_index),
        #b.extinction_log,#w.planet.climate.disaster_log,w.chronicle.sequence}
    for i,v in ipairs(values) do values[i]=tostring(v) end
    print(table.concat(values,","))
    io.stdout:flush()
end
