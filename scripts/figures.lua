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
local function observe_founding(world,society,town,e,revival)
    local c=world.civilization
    if c.founding_families_version~=1 or e.kind~="founding"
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
    -- Civic succession is evidence about the site, never a parent ID or a personal deed.
    if revival then line.founding.revival=true end
    require("hybrid.figure_portrait").record_founding_body(line,world)
    if not c.figures_work_enabled then Archive.enable(line) end
end

function M.at_founding(w,s,t,e)
    if not s.predecessor_id then observe_founding(w,s,t,e) end
end

-- Colony lines use their own event ordinal space and do not enter the
-- origin-family/profession lookups. A town can belong to at most one sampler.
local function unique(rows,id)
    local found
    for _,v in ipairs(rows or {}) do if v.id==id then
        if found then return end
        found=v
    end end
    return found
end
-- Only from a just-committed successor founding. Do not recover named relatives
-- from the old settlement or backfill a house by scanning a historical event.
function M.at_revival(w,s,t,origin,ev,prior)
    local c=w.civilization;local log=c.events
    if not (c.founding_families_version==1 and not c.figures_work_enabled and c.colony_houses_version==1
        and ev and origin and prior and s~=prior and ev==log[#log] and origin==log[#log-1]
        and ev.domain=="civilization" and ev.kind=="revival" and ev.detail==prior.id and ev.predecessor_id==prior.id
        and ev.year==w.meta.year and ev.year==s.origin_year and ev.region_id==t.region_id and ev.civilization_id==s.id
        and origin.domain=="civilization" and origin.kind=="founding" and origin.detail==s.species_id and origin.year==ev.year
        and unique(c.societies,s.id)==s and unique(c.societies,prior.id)==prior and unique(c.settlements,t.id)==t
        and not s.extinct and prior.extinct and s.predecessor_id==prior.id and prior.successor_id==s.id
        and prior.species_id==s.species_id and t.civilization_id==s.id) then return end
    local site=require("scripts.society_origin").read(origin)
    if not (site and site.species_id==s.species_id and site.headcount==t.population) then return end
    observe_founding(w,s,t,origin,true)
end
local function tagged(line,s,t)
    return line and line.society_id==s.id and line.species_id==s.species_id and line.settlement_id==t.id
end
-- Private insertion only after one of the two authoritative founding paths.
local function local_line(world,s,src,dst,year,cohort,src_after,civic_entry)
    local h=world.civilization.figures
    local q=h.colonies
    if q and (q.version~=1 or #q.lines>=12) then return end
    local source,source_count=nil,0
    local function inspect(lines)
        for _,line in ipairs(lines or {}) do
            if line.settlement_id==dst.id then return false end
            if tagged(line,s,src) then
                if source or line.untraced or not (line.founding or line.colony) then return false end
                source=line
                for _,p in ipairs(line.people) do if p.status=="resident" then source_count=source_count+1 end end
            end
        end
        return true
    end
    if not inspect(h.lines) or not inspect(q and q.lines) or not source or math.min(src_after,src.population)<source_count then return end
    q=q or {version=1,lines={},events={},sequence=0}
    local id="colony."..s.id.."."..dst.id
    -- In different choice branches a new town can receive the same ordinal.
    -- Do not use the same local person/palette for distinct destination sites.
    if civic_entry then id=id..".r"..dst.region_id end
    local n=key(world.meta.seed,id)
    local infix={"ар","эл","ов","ис","ум","ев","ал","ор","ав","еш","ир","ас"}
    local names={}
    for _,r in ipairs(h.lines) do names[r.name]=true end
    for _,r in ipairs(q.lines) do names[r.name]=true end
    local name
    for i=0,#clans*#ends-1 do
        local k=n+i
        name=clans[k%#clans+1]..infix[math.floor(n/144)%#infix+1]..ends[math.floor(k/#clans)%#ends+1]
        if not names[name] then break end
    end
    local line={id=id,name=name,
        species_id=s.species_id,society_id=s.id,settlement_id=dst.id,adult_age=6+n%7,origin_year=year,people={},
        colony={year=year,region_id=dst.region_id,source_settlement=src.id,source_region_id=src.region_id,cohort=cohort,civic_entry=civic_entry}}
    if unique(q.lines,id) then return end
    -- First resident is sampled locally: not a named member of the travelling
    -- group and not a descendant of the parent town's house.
    h.colonies=q
    q.lines[#q.lines+1]=line
    local first=add_person(world,q,line,dst,year,nil)
    -- Store the observation while it is actually posted. Older saves never
    -- acquire remembered parents or have an old house retrospectively enlarged.
    Archive.open_colony(line,q,first)
    return line
end

function M.at_colony(world,s,src,dst,e)
    local c=world.civilization
    local h=c.figures
    local x=e and e.expansion
    if not (c.colony_houses_version==1 and h and not c.figures_work_enabled and x and e.domain=="civilization"
        and e.kind=="settlement" and e.detail=="expansion" and e.year==world.meta.year and e.region_id==dst.region_id
        and e.civilization_id==s.id and c.events[#c.events]==e and src.id~=dst.id and src.region_id~=dst.region_id
        and x.parent_id==src.id and x.founded_id==dst.id and x.parent_region_id==src.region_id
        and unique(c.societies,s.id)==s and not s.extinct and type(s.species_id)=="string"
        and unique(c.settlements,src.id)==src and unique(c.settlements,dst.id)==dst
        and src.civilization_id==s.id and dst.civilization_id==s.id and dst.population>=1
        and dst.population==math.floor(dst.population) and type(x.founded)=="table" and type(x.source_before)=="table" and type(x.source_after)=="table"
        and type(x.source_before.population)=="number" and x.founded.population==dst.population
        and x.source_after.population==src.population and math.abs(x.source_before.population-src.population-dst.population)<1e-8)
        then return end
    return local_line(world,s,src,dst,e.year,dst.population,src.population)
end

-- Accepted turn's read-back of a NEW deficit-driven settlement, not an offer,
-- an incoming party to an existing host, or a retrospective archive scan.
function M.at_civic_colony(w,receipt)
    local c=w.civilization
    local h=c.figures
    local e=receipt and receipt.event
    if not(c.colony_houses_version==1 and h and not c.figures_work_enabled and e and e.action=="resettle"
        and e.result=="moved" and e.year==w.meta.year and receipt.year==e.year and e.actor~=e.other
        and e.region~=e.other_region and (receipt.authorization=="selected" or receipt.authorization=="delegated")) then return end
    local entry=unique(w.chronicle.entries,e.id)
    if not (entry and entry.detail=="resettlement") then return end
    local p=require("scripts.civic_founding").read(entry)
    if not (p and p.event.action=="resettle" and p.id==receipt.id and p.actor==e.actor and p.action_key==receipt.action_key
        and p.command==receipt.command and p.authorization==receipt.authorization and p.event.other==e.other
        and p.year==w.meta.year and p.region==e.region and p.event.other_region==e.other_region
        and p.event.moved==e.moved and p.society_id==receipt.society_id) then return end
    local s,src,dst=unique(c.societies,p.society_id),unique(c.settlements,p.actor),unique(c.settlements,p.event.other)
    if not (s and not s.extinct and type(s.species_id)=="string" and src and dst and src.civilization_id==s.id
        and dst.civilization_id==s.id and dst.region_id==p.event.other_region and src.region_id==p.region
        and dst.population>=1 and type(p.event.after.population)=="number") then return end
    return local_line(w,s,src,dst,p.year,p.event.moved,p.event.after.population,p.event.id)
end

-- Opt-in sampler for unique, continuously observed local family only.
-- The carrying field is figure data: never write population, town.deaths or RNG.
local function loss_budget(w,c,l,t,y,active,n)
 local d=t.deaths or 0
 if c.figure_mortality_carry_version~=1 then return math.floor(d) end
 local source=l.founding or l.colony
 local certainty=source and source.region_id==t.region_id and t.civilization_id==l.society_id and l.settlement_id==t.id
 local count=0;for _,r in ipairs{c.figures,c.figures.colonies or {}}do
  for _,other in ipairs(r.lines or {})do if not other.untraced and other.settlement_id==t.id then count=count+1 end end
 end
 local old=l.mortality_carry;l.mortality_carry=nil
 if not certainty or count~=1 or type(d)~="number" or d<0 or d~=d or d==math.huge then return 0 end
 local eligible=false
 for i=1,n do local p=l.people[active and active[i] or i]
  if p and p.status=="resident" and not p.death_year and p.first_seen<y and p.adult_year<=y and p.aging_year<=y then eligible=true;break end
 end
 if not eligible then return 0 end
 local carry=0
 if old and old.y==y-1 and old.seed==w.meta.seed and old.site==t.id and old.region==t.region_id
  and old.civ==l.society_id and old.line==l.id and old.species==l.species_id
  and type(old.f)=="number" and old.f>=0 and old.f<1 then carry=old.f end
 local mass=carry+d;local units=math.floor(mass)
 l.mortality_carry={y=y,seed=w.meta.seed,site=t.id,region=t.region_id,civ=l.society_id,line=l.id,species=l.species_id,f=mass-units}
 return units
end
local function annual(world,year,c,registry,settlements)
    for _,line in ipairs(registry.lines) do
        local town=settlements[line.settlement_id]
        local archive=c.founding_families_version==1 and not c.figures_work_enabled and Archive.enable(line)
        local active=archive and archive.active
        local count=active and #active or #line.people
        if town and town.civilization_id==line.society_id and town.population>0 and not line.untraced then
            local parent,kept,eligible
            local deaths=loss_budget(world,c,line,town,year,active,count)
            for i=1,count do
                local ordinal=active and active[i] or i
                local p=line.people[ordinal]
                if p and p.status=="resident" and year>p.first_seen then
                    if deaths>0 and year>=p.aging_year then
                        deaths=deaths-1
                        p.status,p.death_year="dead",year
                        if archive then Archive.finalize(p,"death") end
                        record(registry,p,town,year,"death")
                    elseif year>=p.adult_year+2 and p.children<2 and year-(p.last_birth or p.adult_year)>=4 then
                        eligible=true
                        if not parent and key(world.meta.seed,p.id..":"..year)%100<46 then parent=p end
                    end
                end
                if active and p and p.status=="resident" then
                    kept=(kept or 0)+1;active[kept]=ordinal
                end
            end
            if active then for i=count,(kept or 0)+1,-1 do active[i]=nil end end
            if c.figure_capacity_sampling_version==1 then
                local removed=require("scripts.figure_birth_sample").trim(line,town,year,active,Archive.finalize,function(p)
                    record(registry,p,town,year,"untraced")
                end)
                if removed>0 then
                    parent,eligible=nil,nil
                    for _,ordinal in ipairs(active) do local p=line.people[ordinal]
                        if p.status=="resident" and year>p.first_seen and year>=p.adult_year+2 and p.children<2 and year-(p.last_birth or p.adult_year)>=4 then
                            eligible=true
                            if not parent and key(world.meta.seed,p.id..":"..year)%100<46 then parent=p end
                        end
                    end
                end
            end
            local tracked=active and #active or #line.people
            local permit=(town.births or 0)>=1 and (c.figure_capacity_sampling_version~=1 or tracked<math.floor(town.population))
            if c.figure_birth_sampling_version==1 then
                permit=require("scripts.figure_birth_sample").permit(world,c,line,town,year,active,eligible and tracked<Archive.MAX_ACTIVE)
            end
            if parent and permit and tracked<Archive.MAX_ACTIVE then
                add_person(world,registry,line,town,year,parent,archive)
            end
        elseif not line.untraced then
            -- Loss of the settlement (or a change of political affiliation) is
            -- not proof of death or migration by any particular member.
            line.mortality_carry=nil;line.birth_carry=nil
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
    annual(world,year,c,registry,settlements)
    local colonies=registry.colonies
    if c.colony_houses_version==1 and colonies and colonies.version==1 then
        annual(world,year,c,colonies,settlements)
    end
end

return M
