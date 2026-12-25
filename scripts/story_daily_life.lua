local SpeciesNames=require "scripts.species_names"
-- The book can widen its view to a meal only when the simulation recorded
-- something the residents actually took. A wild species diet is not a town's
-- harvest. "senses" has no sensory modality in the simulation.
local M={}

local function positive(n)
    return type(n)=="number" and n>0 and n<math.huge
end

function M.from_chapter(c)
    local action=c.action
    local snap
    if action=="resettle" and positive(c.moved) then
        snap=c.before
    elseif action=="shortfall" or action=="recovery" or action=="growth" then
        snap=c.after
    end
    local h=snap and snap.harvest_note
    if not (h and c.species and c.land and h.biome==c.land.biome
        and h.year==c.year and h.region==c.region and h.region==snap.region
        and h.settlement==c.actor and snap.id==h.settlement
        and h.society==snap.society and h.species==c.species.id
        and positive(h.total) and positive(h.amount) and h.amount<=h.total
        and positive(h.food) and positive(h.demand)
        and type(h.name)=="string" and h.name~="" and type(h.source)=="string") then return end
    local method=h.method
    if not positive(h.method_gain) then method=nil end
    if not (method=="managed_filtration" and (h.biome=="ocean" or h.biome=="wetland")
        or method=="seasonal_ranges" and (h.biome=="grassland" or h.biome=="savanna")) then method=nil end
    if h.amount<=h.total*.50 and not method then return end
    local problem=snap.hunger==true and h.food<h.demand
    if action=="shortfall" and not problem or action=="recovery" and snap.hunger~=false then return end
    return {action=action,year=h.year,where=h.region,subject=h.settlement,society=h.society,
        species=h.species,source=h.source,name=h.name,biome=h.biome,method=method,
        dominance=h.amount>=h.total*.90 and "almost_all" or h.amount>h.total*.50 and "most" or nil,
        problem=problem,position=action=="resettle" and "before_action" or "context"}
end

-- Don't reuse the same harvest report or turn a stable diet into a refrain.
-- History contains only chapters with eligible episodes, not every ledger row.
function M.select(f,known)
    local e=f.daily
    if not e then return end
    local recent,repeated_problem
    for _,p in ipairs(known or {}) do
        local x=p.daily
        if x and x.year<=e.year and e.where==x.where and e.subject==x.subject and e.society==x.society then
            if x.year==e.year then return end
            if not recent or recent.year<x.year then recent=x end
            if x.problem and x.source==e.source and x.method==e.method then repeated_problem=true end
        end
    end
    if recent and recent.source==e.source and recent.method==e.method
        and (not e.problem or repeated_problem) then return end
    return e
end

-- Inflect the known founder names, preserve all other names literally.
-- This is grammar, not a way of identifying what a town might eat.
local materials={
    cyanobacteria={name="Сине-зелёные маты",accusative="сине-зелёные маты"},
    spore_fern={name="Споровый папоротник",accusative="споровый папоротник"}
}
function M.render(e,seed)
    if not e then return end
    local known=materials[e.source]
    local source=seed~=nil and "«"..SpeciesNames.display(seed,e.source).."»"
        or known and known.name==e.name and known.accusative or "«"..e.name.."»"
    local what
    if e.dominance=="almost_all" then
        what="Почти вся местная добыча пришлась на "..source.."."
    elseif e.dominance=="most" then
        what="Больше половины добычи пришлось на "..source.."."
    end
    if e.method=="managed_filtration" then
        local line=e.problem and "Даже с фильтрационных угодий не смогли собрать достаточно еды."
            or "В тот год фильтрационные угодья помогли собрать больше еды."
        return what and line.." "..what or line
    elseif e.method=="seasonal_ranges" then
        local line=e.problem and "Сезонные маршруты давали больше еды, но в тот год местной добычи всё равно не хватало."
            or "В тот год сезонные маршруты дали прибавку к сбору."
        return what and line.." "..what or line
    elseif what then
        local place=e.action=="resettle" and "В старом посёлке" or e.biome=="ocean" and "В этих водах"
            or e.biome=="temperate_forest" and "В этом лесу" or "Здесь"
        if e.dominance=="almost_all" then return place.." почти весь сбор в том году пришёлся на "..source.."." end
        return place.." больше половины сбора в том году пришлось на "..source.."."
    end
end
return M
