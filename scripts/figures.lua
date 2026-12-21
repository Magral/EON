-- Optional save data for named members of newly settled societies. This samples
-- births and deaths already counted by settlements; it does not add population.
local M={}
local Archive=require "scripts.figure_archive"
local MAX_LINES,MAX_EVENTS=6,144
local starts={"Саи","Тар","Ори","Ил","Вей","Ка","Нар","Сев","Таи","Шел","Уль","Реи"}
local ends={"ан","ет","ис","ор","ай","ен","ир","ам","ель","ош","ун","э"}
local clans={"Тал","Ор","Вейр","Сар","Нел","Рун","Айр","Коль","Мей","Лаир","Ном","Кер"}

local function key(seed,token)
    local n=(tonumber(seed) or 1)%2147483647
    for i=1,#token do n=(n*131+token:byte(i))%2147483647 end
    return (n*48271)%2147483647
end

local function record(registry,person,town,year,kind)
    registry.sequence=registry.sequence+1
    registry.events[#registry.events+1]={
        id=registry.sequence,kind=kind,year=year,figure_id=person.id,lineage_id=person.lineage_id,
        parent_id=person.parent_id,society_id=town.civilization_id,settlement_id=town.id,region_id=town.region_id,
    }
    if #registry.events>MAX_EVENTS then table.remove(registry.events,1) end
end

local function add_person(world,registry,line,town,year,parent,archive)
    local ordinal=archive and archive.next_ordinal or #line.people+1
    local id=line.id.."."..ordinal
    local n=key(world.meta.seed,id)
    local adult_age=line.adult_age
    local p={
        id=id,lineage_id=line.id,species_id=line.species_id,
        name=starts[n%#starts+1]..ends[math.floor(n/#starts)%#ends+1],
        first_seen=year,adult_year=parent and year+adult_age or year,
        aging_year=year+(parent and adult_age or 0)+18+n%17,
        children=0,status="resident",
    }
    if parent then
        p.birth_year,p.parent_id=year,parent.id
        p.relation="biological"
        parent.children=parent.children+1
        parent.last_birth=year
    end
    require("hybrid.figure_portrait").record(world,line,p)
    line.people[ordinal]=p
    if archive then
        archive.next_ordinal=ordinal+1
        archive.active[#archive.active+1]=ordinal
    end
    record(registry,p,town,year,parent and "birth" or "observed")
    return p
end

local function start(world,registry,society,town,year)
    local id="lineage."..society.id
    local n=key(world.meta.seed,society.species_id..":"..society.id)
    local line={id=id,name=clans[n%#clans+1]..ends[math.floor(n/#clans)%#ends+1],
        species_id=society.species_id,society_id=society.id,
        settlement_id=town.id,adult_age=6+n%7,origin_year=year,people={}}
    registry.lines[#registry.lines+1]=line
    registry.started[society.id]=true
    local first=add_person(world,registry,line,town,year,nil)
    return line,first
end

-- Called while the real cohort is settled, not inferred later from an archive
-- date. The named member samples that existing population: no new inhabitant.
function M.at_founding(world,society,town,e)
    local c=world.civilization
    if c.founding_families_version~=1 or society.predecessor_id or e.kind~="founding"
        or e.civilization_id~=society.id or town.civilization_id~=society.id
        or town.region_id~=e.region_id or society.origin_year~=e.year or town.population<1 then return end
    local h=c.figures or {last_year=e.year-1,lines={},events={},started={},sequence=0}
    if #h.lines>=MAX_LINES or h.started[society.id] then return end
    c.figures=h
    local line,p=start(world,h,society,town,e.year)
    -- Bounded demographic event ring may later evict this row; retain only
    -- this attested origin, not a second event stream or a second figure.
    line.founding={version=1,event_id=h.sequence,person_id=p.id,region_id=town.region_id,
        settlement_id=town.id,society_id=society.id,year=e.year,cohort=town.population}
    require("hybrid.figure_portrait").record_founding_body(line,world)
    if not c.figures_work_enabled then Archive.enable(line) end
end

function M.step(world,year)
    local c=world.civilization
    if not c or not c.societies or #c.societies==0 or world.meta.year~=year then return end
    local registry=c.figures
    if registry and registry.last_year>=year then return end
    local settlements,origin={},{}
    for _,town in ipairs(c.settlements or {}) do
        settlements[town.id]=town
        if town.population>0 and not origin[town.civilization_id] then
            origin[town.civilization_id]=town
        end
    end

    for _,society in ipairs(c.societies) do
        local town=origin[society.id]
        if town and not society.extinct and society.origin_year==year and not society.predecessor_id and
            (not registry or (#registry.lines<MAX_LINES and not registry.started[society.id])) then
            registry=registry or {last_year=year-1,lines={},events={},started={},sequence=0}
            c.figures=registry
            start(world,registry,society,town,year)
        end
    end
    if not registry then return end
    registry.last_year=year
    for _,line in ipairs(registry.lines) do
        local town=settlements[line.settlement_id]
        local archive=c.founding_families_version==1 and not c.figures_work_enabled and Archive.enable(line)
        local active=archive and archive.active
        local count=active and #active or #line.people
        if town and town.civilization_id==line.society_id and town.population>0 and not line.untraced then
            local parent,kept
            local deaths=math.floor(town.deaths or 0)
            for i=1,count do
                local ordinal=active and active[i] or i
                local p=line.people[ordinal]
                if p and p.status=="resident" and year>p.first_seen then
                    if deaths>0 and year>=p.aging_year then
                        deaths=deaths-1
                        p.status,p.death_year="dead",year
                        if archive then Archive.finalize(p,"death") end
                        record(registry,p,town,year,"death")
                    elseif not parent and year>=p.adult_year+2 and p.children<2 and
                        year-(p.last_birth or p.adult_year)>=4 and
                        key(world.meta.seed,p.id..":"..year)%100<46 then
                        parent=p
                    end
                end
                if active and p and p.status=="resident" then
                    kept=(kept or 0)+1;active[kept]=ordinal
                end
            end
            if active then for i=count,(kept or 0)+1,-1 do active[i]=nil end end
            local tracked=active and #active or #line.people
            if parent and (town.births or 0)>=1 and tracked<Archive.MAX_ACTIVE then
                add_person(world,registry,line,town,year,parent,archive)
            end
        elseif not line.untraced then
            -- Loss of the settlement (or a change of political affiliation) is
            -- not proof of death or migration by any particular member.
            line.untraced=year
            local why=archive and Archive.loss_reason(town,line)
            for i=1,count do
                local p=line.people[active and active[i] or i]
                if p and p.status=="resident" then
                    p.status="untraced"
                    if archive then Archive.finalize(p,why) end
                    record(registry,p,{id=line.settlement_id,civilization_id=line.society_id,
                        region_id=town and town.region_id or nil},year,"untraced")
                end
            end
            if archive then archive.active={} end
        end
    end
end

return M
