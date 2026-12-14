local Lineages=require "scripts.story_lineages"
-- Projections of bounded EON logs, rebuilt only when opening the book.
local E=require "scripts.eon"

local Material=require "scripts.story_material"
local M={}
local function append(lines,label,source,pages)
    if #pages==0 then return end
    lines[#lines+1]={label=label,source=source,pages=pages,region=pages[1].region}
end
local function page(source,index,row,f,measurements)
    f.year,f.where,f.id=row.year,row.region_id,source..index
    return {year=row.year,id=f.id,region=row.region_id,observation=f,measurements=measurements,
        raw=row,before={},after={}}
end
local function ids(s)
    local result={}
    for id in s:gmatch("[^,]+") do result[id]=true end
    return result
end
function M.append(world,lines)
    local planet=world.planet
    local bio=planet.biosphere
    local names,profiles={},{}
    for _,s in ipairs(bio.species) do profiles[s.id]=Material.identity(s) names[s.id]=s.name:match("^[^·]+"):gsub("%s+$","") end
    local function food(list)
        local labels={}
        for id in list:gmatch("[^,]+") do labels[#labels+1]=names[id] or id end
        return table.concat(labels,", ")
    end
    local diets,sites={},{}
    local prior={}
    local function remember(c,key)
        local p=prior[key]
        c.observation.axis=key
        if p then c.known={p.observation} end
        prior[key]=c
    end
    for i,e in ipairs((bio.interactions or {}).events or {}) do
        if e.kind=="diet" and names[e.species_id] then
            local old=ids(e.before)
            for id in e.after:gmatch("[^,]+") do
                if not old[id] and names[id] then
                    local prey={id=id,species=profiles[id]}
                    local f={subject=e.species_id,participants={{id=e.species_id,species=profiles[e.species_id]},prey},
                        acts={{subject="@diet",verb="вошли",object=prey}}}
                    local c=page("diet",i,e,f,names[e.species_id])
                    c.was,c.now=food(e.before),food(e.after)
                    remember(c,"food/"..e.species_id)
                    diets[#diets+1]=c
                    break
                end
            end
        end
    end
    for i,e in ipairs((planet.climate or {}).biome_change_log or {}) do
        local f={subject=e.region_id,transition={from=e.from,to=e.to},
            acts={{subject="ландшафт",verb="изменился"}}}
        local c=page("biome",i,e,f,string.format("Температура %.2f   ·   Влажность %.2f",e.temperature,e.moisture))
        c.was,c.now=E.Biomes[e.from].name,E.Biomes[e.to].name
        remember(c,"land/"..e.region_id)
        sites[#sites+1]=c
    end
    append(lines,"РАЦИОН","diet",diets)
    append(lines,"СРЕДА","biome",sites)

    -- One largest recorded change in a single trait. No inference about its cause.
    local peak,amount
    local traits={immunity="иммунитет",attack="сила атаки",defense="защита"}
    local events=(bio.interactions or {}).events or {}
    for i,e in ipairs(events) do
        if e.kind=="coevolution" and names[e.species_id] and traits[e.trait] then
            local delta=math.abs(e.to-e.from)
            if delta>(amount or 0) then peak,amount=i,delta end
        end
    end
    if peak then
        local e=events[peak]
        local male=e.trait=="immunity"
        local verb=e.to>e.from and (male and "усилился" or "возросла") or (male and "ослаб" or "снизилась")
        local f={subject=e.species_id,participants={{id=e.species_id}},
            acts={{subject="у вида «"..names[e.species_id].."»",verb=verb,object=traits[e.trait]}}}
        local c=page("trait",peak,e,f,names[e.species_id])
        c.was,c.now=string.format("%.4f",e.from),string.format("%.4f",e.to)
        append(lines,"ПРИЗНАК","trait",{c})
    end
    local notes={}
    for _,s in ipairs(bio.species) do
        local f=Material.field(world,s)
        if f then
            local raw=f.snapshot
            -- This field note is about current observations, not the
            -- reconstructed state of an old migration or origin record.
            local r=planet.map.regions[raw.home]
            local scene
            if r and raw.peak>0 and raw.habitat==r.biome then
                scene={id=r.id,biome=r.biome,elevation=r.elevation,pollution=r.pollution,
                    biomass=r.biomass,moisture=r.moisture,climate_mean_moisture=r.climate_mean_moisture,
                    ocean_threshold=r.ocean_threshold,light=math.floor((planet.climate.insolation or .8)*12+.5)}
            end
            local c={year=f.year,id=f.id,region=f.where,observation=f,measurements=s.name,
                raw=raw,before={},after={},portrait=s,land=scene}
            if raw.to then c.measurements=c.measurements.."   ·   "..f.where.." → "..raw.to end
            notes[#notes+1]=c
        end
    end
    append(lines,"В ПОЛЕ","field",notes)
    append(lines,"ВЕТВЛЕНИЕ","origin",Lineages.pages(bio,profiles))
end
return M
