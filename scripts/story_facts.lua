-- Read-only adapter. A predicate is a relation between participants, not a sentence.
-- External observations may provide the same structure with inflected lexical forms.
local Routes=require "scripts.story_route_evidence"
local Daily=require "scripts.story_daily_life"
local Refuge=require "scripts.story_refuge_evidence"
local M={}
local function atom(subject,verb,object,weight,place)
    return {subject=subject,verb=verb,object=object,weight=weight,place=place}
end
local changes={
    growth={"@community","@expand"},decline={"@community","@shrink"},
    abandoned={"@community","@empty"},collapse={"@society","@vanish"},
    fragmentation={"@society","@split"},settlement={"@species","@found","@home"},
    open_passage={"@way","@open"},close_passage={"@way","@close"},
    negotiate={"@locals","@agree","@passage"},isolation={"@locals","@lack","@support"},
    recovery={"@locals","@have","@enough"},shortfall={"@locals","@lack","@meal"}
}
local diplomacy={war="@fight",peace="@peace",trade="@trade",alliance="@unite"}

function M.from_chapter(c)
    if c.observation then return c.observation end
    local a,b,z=c.action,c.before,c.after
    local f={id=c.id,year=c.year,where=c.region,biome=c.land.biome,
        subject=c.actor,participants={{id=c.actor,role="local",species=c.species}},
        links={previous=c.previous or c.prior,origin=c.enabled_by,via=c.transit},
        decision=c.decision,reason=c.reason,result=c.result,conditions={},acts={},effects={},before=b,after=z}
    f.continuity=c.continuity
    f.daily=Daily.from_chapter(c)
    f.route=Routes.from_chapter(c)
    f.refuge_alternative=Refuge.from_chapter(c)
    -- A road is the same only with the same pair of settlements at this site.
    if (a=="open_passage" or a=="close_passage") and c.other then
        f.motif={id="passage/"..c.actor.."/"..c.other,site=c.region,state=a,label="Дорога к соседям"}
    elseif (a=="shortfall" or a=="recovery") and b.hunger~=z.hunger then
        f.motif={id="food/"..c.actor,site=c.region,state=a,label="Что осталось в запасе"}
    end
    if c.other_region then f.participants[2]={id=c.other,role="partner",region=c.other_region} end
    if c.decision and c.decision~="observe" then
        f.participants[#f.participants+1]={id="creator",role="chooser"}
    end
    local function condition(...) table.insert(f.conditions,atom(...)) end
    local function act(...) table.insert(f.acts,atom(...)) end
    local function effect(...) table.insert(f.effects,atom(...)) end
    if b.hunger and z.hunger then condition("@locals","@lack","@meal",6,"in") end
    if b.food==0 then condition("@stores","@exhaust",nil,4) end
    if z.low and not z.hunger then effect("@stock","@small",nil,4) end
    if z.hunger and z.food==0 and b.food~=0 then effect("@stores","@exhaust",nil,3) end

    if c.delivered then
        f.path={from=c.other,to=c.actor,via=c.transit,goods="@food"}
        f.transfer={metric="food",sent=c.cost,received=c.delivered}
        act("@neighbors","@send","@food",8,"to")
        if c.cost>c.delivered then effect("@part","@spent","@journey",5) end
        if a=="exchange" then act("@locals","@give","@materials",6) end
        f.scales={{key="food",subject="@stock",up="@increase",weight=3}}
    elseif c.moved then
        f.path={from=c.actor,to=c.other,goods="@people",count=c.moved}
        act("@some","@leave","@home",6)
        if a=="resettle" then
            local arrival=c.arrival
            if arrival and arrival.id==c.other and arrival.region==c.other_region
                and arrival.region~=c.region then f.arrival=arrival end
            f.created=c.other
            act("@some","@establish","@secondHome",8,"near")
        else act("@neighbors","@welcome","@migrants",8) end
        if z.population>c.moved then effect("@majority","@stay",nil,7,"in") end
    elseif a=="migration" then
        act("@group","@move","@nearby",7)
        f.path={from=c.region,to=c.other,goods="@group",scope=c.actor}
        f.scales={{key="source",subject="@group",down="@decrease",weight=5},
            {key="target",subject="на новом месте их",up="стало больше",weight=4}}
    elseif b.biome and z.biome and b.biome~=z.biome then
        f.transition={from=b.biome,to=z.biome}
        act("@terrain","@change",nil,7)
    elseif b.producers and z.producers~=b.producers then
        act("@producers",z.producers>b.producers and "@increase" or "@decrease",nil,6,"in")
    elseif a=="treaty_change" then
        act("@neighbors",diplomacy[c.result] or "@renegotiate",nil,5)
    elseif changes[a] then
        local v=changes[a]
        act(v[1],v[2],v[3],7,(not b.present and b.population==nil and z.population or z.hunger) and "in" or nil)
        if b.present==false then f.created=c.actor end
    end
    if a=="growth" and not z.hunger then effect("@locals","@have","@enough",2) end
    if b.population and z.population and not c.moved and not f.scales then
        f.scales={{key="population",subject="@community",down="@shrink",weight=2}}
    end
    if not f.acts[1] then return nil end
    return f
end
return M
