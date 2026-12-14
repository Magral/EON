-- Projections of bounded EON logs, rebuilt only when opening the book.
local E=require "scripts.eon"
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
    local names={}
    for _,s in ipairs(bio.species) do names[s.id]=s.name:match("^[^·]+"):gsub("%s+$","") end
    local function food(list)
        local labels={}
        for id in list:gmatch("[^,]+") do labels[#labels+1]=names[id] or id end
        return table.concat(labels,", ")
    end
    local diets,sites={},{}
    for i,e in ipairs((bio.interactions or {}).events or {}) do
        if e.kind=="diet" and names[e.species_id] then
            local old=ids(e.before)
            for id in e.after:gmatch("[^,]+") do
                if not old[id] and names[id] then
                    local f={subject=e.species_id,participants={{id=e.species_id},{id=id}},
                        acts={{subject="В рацион вида «"..names[e.species_id].."»",
                            verb="вошёл",object="вид «"..names[id].."»"}}}
                    local c=page("diet",i,e,f,names[e.species_id])
                    c.was,c.now=food(e.before),food(e.after)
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
        sites[#sites+1]=c
    end
    append(lines,"РАЦИОН","diet",diets)
    append(lines,"СРЕДА","biome",sites)
end
return M
