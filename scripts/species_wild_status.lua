-- Wild populations use the biosphere's modeled units. Civilizations have
-- separate resident headcounts; never sum them or infer survival from sapience.
local M={}
local function positive(n) return type(n)=="number" and n>0 and n<math.huge end
local function valid_id(s) return type(s)=="string" and s~="" end
function M.civil_survival(world,id)
    if not valid_id(id) or type(world)~="table" then return false end
    local p=world.planet
    local b=p and p.biosphere
    local regions=p and p.map and p.map.regions
    local c=world.civilization
    if not (b and b.species and regions and #regions>0 and c) then return false end
    local subject
    for _,species in ipairs(b.species)do
        if species.id==id then if subject then return false end;subject=species end
    end
    if not (subject and subject.extinct==true and subject.total_population==0
        and type(subject.populations)=="table" and #subject.populations==#regions) then return false end
    local count=0
    for k,n in pairs(subject.populations)do
        if type(k)~="number" or k%1~=0 or k<1 or k>#regions or n~=0 then return false end
        count=count+1
    end
    if count~=#regions then return false end
    local society_counts,settlement_counts={},{}
    for _,s in ipairs(c.societies or {})do
        if valid_id(s.id) then society_counts[s.id]=(society_counts[s.id] or 0)+1 end
    end
    for _,t in ipairs(c.settlements or {})do
        if valid_id(t.id) then settlement_counts[t.id]=(settlement_counts[t.id] or 0)+1 end
    end
    for _,s in ipairs(c.societies or {})do
        if s.species_id==id and valid_id(s.id) and society_counts[s.id]==1
            and s.extinct==false and positive(s.population) then
            for _,t in ipairs(c.settlements or {})do
                local r=regions[t.region_id]
                if t.civilization_id==s.id and valid_id(t.id) and settlement_counts[t.id]==1
                    and positive(t.population) and r and r.id==t.region_id then return true end
            end
        end
    end
    return false
end
-- Only a retained exact wild extinction event gets the narrower archive
-- wording. This is not a claim about a society's condition in that year.
function M.extinction_record(world,event)
    if not (event and event.source=="extinction" and event.kind=="extinction"
        and type(event.id)=="number" and type(event.year)=="number"
        and M.civil_survival(world,event.species_id)) then return false end
    local known=false
    for _,row in ipairs(world.chronicle and world.chronicle.entries or {})do
        if row.id==event.id then
            if known or row.source~=event.source or row.kind~=event.kind
                or row.year~=event.year or row.species_id~=event.species_id then return false end
            known=true
        end
    end
    if not known then return false end
    for _,raw in ipairs(world.planet.biosphere.extinction_log or {})do
        if raw.species_id==event.species_id and raw.year==event.year then return true end
    end
    return false
end
return M
