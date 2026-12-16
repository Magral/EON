local SpeciesNames=require "scripts.species_names"
-- Read-only presentation of the retained causal log, including old saves.
local M={}
local category={
    disaster="Бедствия", extinction="Биосфера", speciation="Биосфера", biome="Биосфера",
    adaptation="Биосфера", recovery="Биосфера", creator="Создатель", politics="Политика", civilization="Общество",
    lifecycle="Эпохи"
}
local artwork={
    disaster="famine", extinction="disease", speciation="evolution", biome="insight",
    recovery="recovery", creator="insight", politics="war", civilization="agriculture",
    lifecycle="space"
}
local creator_scene={
    recovery="Раненая биосфера", disease="Болезнь среди живых видов", famine="Поселение на грани голода",
    war="Общества на грани разрушения", insight="Время открытий", evolution="Выживание эволюционной линии"
}
local creator_choice={
    restore="Восстановление среды", adapt="Поддержка выживших", heal="Ослабление болезни",
    immunity="Усиление иммунитета", relief="Дар пищи", conserve="Охрана природы",
    mediate="Знак мира", shelter="Защита жителей", inspire="Дар вдохновения", diversify="Новая ниша"
}
local creator_art={
    heal="disease", immunity="disease", restore="recovery", adapt="evolution",
    relief="famine", conserve="recovery", mediate="war", shelter="war",
    inspire="insight", diversify="evolution"
}
local biome_by_name={
    ["океан"]="ocean", ["тундра"]="tundra", ["хвойный лес"]="boreal_forest",
    ["умеренный лес"]="temperate_forest", ["влажный лес"]="rainforest", ["луга"]="grassland",
    ["саванна"]="savanna", ["пустыня"]="desert", ["болотистые земли"]="wetland",
    ["горные области"]="alpine"
}
function M.biomes(event)
    if event.source~="biome" or not event.region_id or event.region_id<1 then return end
    local from,to=(event.detail or ""):match("^(.-) → (.-)$")
    return biome_by_name[from],biome_by_name[to]
end
local function creator_effect(event)
    return event.kind=="effect_complete" or event.kind=="effect_lost"
end
function M.art(event)
    if event.source=="creator" then
        local v=event.detail
        if creator_scene[v] then return v end
        if creator_art[v] then return creator_art[v] end
    end
    return artwork[event.source] or "insight"
end
function M.category(event)
    return category[event.source] or "Событие мира"
end
local civilization_detail={
    expansion="Освоена новая территория", resettlement="Переселение", ["population collapse"]="Численность населения резко сократилась"
}
function M.detail(event,world)
    local detail=event.detail or ""
    if event.source=="creator" then
        if creator_effect(event) then return creator_choice[detail] or detail end
        return creator_scene[detail] or detail
    end
    if event.source=="civilization" then detail=civilization_detail[detail] or detail end
    local subject=event.subject_name or ""
    if world then
        local seed=world.meta.seed
        if event.source=="extinction" and event.species_id and event.species_id~="" then
            return SpeciesNames.display(seed,event.species_id)
        elseif event.source=="speciation" and event.species_id and event.species_id~="" then
            local child=SpeciesNames.find(world,event.species_id)
            local parent=child and child.parent_species_id or event.species_id:match("^(.-)_s%d+$")
            if parent then
                local reason=detail:match("^.* · (.*)$")
                return SpeciesNames.display(seed,parent).." → "..SpeciesNames.display(seed,event.species_id)
                    ..(reason and " · "..reason or "")
            end
        elseif event.society_id and event.society_id~="" then
            for _,society in ipairs(world.civilization.societies or {}) do
                if society.id==event.society_id and society.name==subject then
                    local name=SpeciesNames.society(world,society)
                    local taxon=event.kind=="founding" and SpeciesNames.find(world,society.species_id)
                    if taxon and detail==taxon.name then
                        detail=SpeciesNames.role(taxon)
                    else
                        local a,b=detail:find(subject,1,true)
                        if a and name and name~=subject then detail=detail:sub(1,a-1)..name..detail:sub(b+1) end
                    end
                    subject=name or subject
                    break
                end
            end
        end
    end
    if detail=="" then return subject end
    if subject~="" and not detail:find(subject,1,true) then return subject.." · "..detail end
    return detail
end
-- Only a retained observation can open a historical site. Today's biomass
-- may be zero: it is not evidence for or against the earlier inheritance.
function M.microshield_site(world,event)
    if not event or event.source~="adaptation" or event.kind~="microshield_inherited" then return end
    local p=world.planet
    local o=p.kalduzh_origin
    local c=require("scripts.kalduzh_food_view").colony(p)
    local m=c and o.deep_precursor.microshield
    if not c or c.region_id~=event.region_id or type(m)~="table"
        or m.version~=1 or m.id~="kalduzh_microshield" or m.region_id~=c.region_id
        or m.stage~="inherited" or m.first_inherited_year~=event.year
        or type(event.year)~="number" or not (event.year>=1 and event.year<=world.meta.year)
        or type(m.cumulative_birth)~="number" or not (m.cumulative_birth>0 and m.cumulative_birth<math.huge)
        then return end
    return c
end

function M.index(world)
    local by_id,effect_by_cause={},{}
    for _,event in ipairs(world.chronicle.entries) do
        if event.id then by_id[event.id]=event end
        local cause_id=event.related_id
        if cause_id and not effect_by_cause[cause_id] then
            effect_by_cause[cause_id]=event
        end
    end
    return { by_id=by_id,effect_by_cause=effect_by_cause }
end

function M.links(world,id,index)
    index=index or M.index(world)
    local event=index.by_id[id]
    if not event then return end
    -- Only explicit links are shown. The older end may have aged out of the log.
    return event,index.by_id[event.related_id],index.effect_by_cause[id]
end

return M
