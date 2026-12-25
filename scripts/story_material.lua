-- Read-only observations. Identity, season and distribution come from the same
-- snapshot. Never consult today's populations to fill an old Chronicle entry.
local M={}
function M.identity(s)
    if not s then return end
    return {id=s.id,name=s.name,lineage_id=s.lineage_id,role=s.role,
        habitats={ocean=(s.habitats or {}).ocean},traits={senses=(s.traits or {}).senses}}
end

-- Same distinctions as species_portrait.morphology. These describe silhouettes,
-- not imagined uses of appendages or individual behaviour.
function M.outline(s)
    if not s or not s.role or not s.habitats or s.id=="kalduzh_precursor" or
       s.lineage_id=="kalduzh_precursor" then return end
    local water=(s.habitats.ocean or 0)>=.8
    if s.role=="producer" then
        if water then return {subject="округлые подушечки",verb="сходятся",object="в плоскую колонию",source="colony"} end
        return {subject="от тонкого стебля",verb="попарно отходят",object="широкие лопасти",source="stem"}
    end
    if water then return {subject="над спиной",verb="выступает",object="узкий косой плавник",source="fin"} end
    if s.role=="predator" then return {subject="вдоль спины",verb="тянется",object="ряд острых выступов",source="crest"} end
    if s.role=="omnivore" then return {subject="над головой",verb="торчат",object="тонкие отростки",source="antennae"} end
    return {subject="округлое тело",verb="опирается",object="на широко расставленные ноги",source="limbs"}
end

function M.field(world,s)
    local bio=world.planet.biosphere
    local regions=world.planet.map.regions
    local home,peak=nil,0
    for i,n in ipairs(s.populations or {}) do
        if n>peak and regions[i] then home,peak=i,n end
    end
    if not home or s.extinct then return end
    local moves=bio.last_migration_events or {}
    local move
    for _,e in ipairs(moves) do
        if e.species_id==s.id and e.amount>0 and regions[e.from_region] and regions[e.to_region]
           and (not move or e.amount>move.amount) then move=e end
    end
    local year=world.meta.year
    if world.planet.climate.season_index~=1 then year=year+1 end
    local source=move and move.from_region or home
    local f={id="field/"..s.id,subject=s.id,year=year,where=source,biome=regions[source].biome,
        participants={{id=s.id,species=M.identity(s)}},lens="field",acts={},effects={},
        snapshot={home=home,peak=peak,habitat=regions[home].biome,year=year}}
    local old=s.founder_traits and s.founder_traits.senses
    local now=s.traits and s.traits.senses
    if old and now and old~=now and s.role~="producer" then
        f.before,f.after={senses=old},{senses=now}
        f.scales={{key="senses",subject="по сравнению с предками чувствительность",
            up="возросла",down="снизилась",weight=2}}
    end
    local state={subject="@centre",verb="@here",site=regions[home].biome,source="populations",weight=4}
    if move then
        local dest=move.to_region
        f.path={from=source,to=dest,scope=s.id,goods="@group"}
        f.snapshot.to=dest
        f.snapshot.season=move.season_index
        f.snapshot.amount=move.amount
        f.snapshot.event=move.id
        f.acts[1]={subject="@group",verb="@move",site=regions[dest].biome,season=move.season_index,
            origin=f.biome,source="last_migration_events"}
        -- One earlier/later observation can distinguish a corridor from a fork,
        -- an arrival from two places or a reversal. Never identify individuals.
        f.nearby={}
        for _,e in ipairs(moves) do
            if e~=move and e.species_id==s.id and e.amount>0 and regions[e.from_region] and regions[e.to_region]
                and (e.from_region==source or e.to_region==dest or e.from_region==dest and e.to_region==source) then
                f.nearby[#f.nearby+1]={id=e.id,from=e.from_region,to=e.to_region,season=e.season_index,
                    origin=regions[e.from_region].biome,site=regions[e.to_region].biome}
            end
        end
        if home==source or home==dest then
            state.position=home==source and "source" or "destination"
            f.effects[1]=state
        end
    else f.acts[1]=state end
    return f
end

-- Enrich an atomic observation using only the profile supplied with it.
function M.enrich(f)
    local actor=f.participants and f.participants[1]
    local out={}
    for k,v in pairs(f) do out[k]=v end
    out.outline=actor and M.outline(actor.species)
    -- Only explicit qualitative scales may turn a measurement into language.
    -- The source owns units, direction, threshold and grammatical agreement.
    if f.scales then
        out.effects={}
        for _,atom in ipairs(f.effects or {}) do out.effects[#out.effects+1]=atom end
        for _,scale in ipairs(f.scales) do
            local a,b=(f.before or {})[scale.key],(f.after or {})[scale.key]
            if type(a)=="number" and type(b)=="number" and math.abs(b-a)>(scale.epsilon or 0) then
                local verb=b>a and scale.up or b<a and scale.down
                if verb then
                    out.effects[#out.effects+1]={subject=scale.subject,verb=verb,
                        weight=scale.weight,source=scale.key,from=a,to=b}
                end
            end
        end
    end
    return out
end
return M
