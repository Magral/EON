-- Read-only Chronicle presentation. Stable lineage/member IDs, not name matching.
local Kin=require "scripts.figure_kin_story"
local M={PAGE_SIZE=5}

function M.lines(world)
    local managed=world.civilization and world.civilization.figures
    return managed and managed.lines or {}
end

function M.select(world,line_index,person_index)
    local lines=M.lines(world)
    if #lines==0 then return end
    line_index=math.max(1,math.min(#lines,line_index or 1))
    local line=lines[line_index]
    if #line.people==0 then return end
    person_index=math.max(1,math.min(#line.people,person_index or 1))
    local p=line.people[person_index]
    local kin=Kin.trace(line,person_index,world.meta.year)
    local h=world.civilization.figures
    local region
    for _,e in ipairs(h.events) do
        if e.lineage_id==line.id and e.figure_id==p.id and (e.kind=="birth" or e.kind=="observed") then
            region=e.region_id
            break
        end
    end
    return {line=line,person=p,person_index=person_index,page_first=person_index-(person_index-1)%M.PAGE_SIZE,
        line_index=line_index,line_count=#lines,kin=kin,parent=kin.parent,child=kin.child,region=region}
end

local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end

local function stamp(year,season)
    if finite(year) and year>=1 and year%1==0 and finite(season)
        and season>=1 and season<=4 and season%1==0 then return (year-1)*4+season end
end

local function season_date(e)
    local season=({"Весной","Летом","Осенью","Зимой"})[e.season]
    return season.." "..e.year.."-го года"
end

local function key(v) return type(v)=="string" and v~="" end
local function positive_id(v) return finite(v) and v%1==0 and v>0 end

-- Link to the lineage observed at the archived founding, not to a person
-- claimed to have founded the town. A present-day town or matching species
-- alone is not evidence; the original first-observation row must survive.
function M.founding_target(world,id)
    local ch=world.chronicle
    local c=world.civilization
    local current=world.meta and world.meta.year
    local registry=type(c)=="table" and c.figures
    if not positive_id(id) or not positive_id(current) or type(registry)~="table"
        or type(registry.lines)~="table" or type(registry.events)~="table"
        or type(ch)~="table" or type(ch.entries)~="table" then return end
    local event
    for _,e in ipairs(ch.entries) do
        if type(e)=="table" and e.id==id then
            if event then return end
            event=e
        end
    end
    if not event or event.source~="civilization" or event.kind~="founding"
        or event.predecessor_id or not positive_id(event.year) or event.year>current
        or not positive_id(event.region_id) or not key(event.society_id)
        or type(c.societies)~="table" then return end
    -- Standard older entries omit species_id. The persistent society row is
    -- authoritative by its exact ID (never by a name or the site's occupant).
    local society
    for _,row in ipairs(c.societies) do
        if type(row)=="table" and row.id==event.society_id then
            if society then return end
            society=row
        end
    end
    if not society or society.origin_year~=event.year or society.predecessor_id or not key(society.species_id)
        or (key(event.species_id) and event.species_id~=society.species_id) then return end

    local match,line_index
    for li,line in ipairs(registry.lines) do
        if type(line)=="table" and line.society_id==event.society_id then
            if match then return end
            match,line_index=line,li
        end
    end
    if not match or match.species_id~=society.species_id or match.origin_year~=event.year
        or not key(match.id) or not key(match.settlement_id) or type(match.people)~="table" then return end
    local first=match.people[1]
    if type(first)~="table" or not key(first.id) or not key(first.name) or first.lineage_id~=match.id
        or first.species_id~=match.species_id or first.first_seen~=event.year
        or first.parent_id~=nil or first.birth_year~=nil then return end
    for i,family in ipairs(registry.lines) do
        if i~=line_index and type(family)=="table" and family.id==match.id then return end
    end
    for i,person in ipairs(match.people) do
        if i~=1 and type(person)=="table" and person.id==first.id then return end
    end
    local record
    for _,e in ipairs(registry.events) do
        if type(e)=="table" and e.kind=="observed" and e.figure_id==first.id then
            if record then return end
            record=e
        end
    end
    local f=match.founding
    local attested=type(f)=="table" and f.version==1 and positive_id(f.event_id)
        and f.year==event.year and f.person_id==first.id and f.society_id==society.id
        and f.region_id==event.region_id and f.settlement_id==match.settlement_id and positive_id(f.cohort)
    if not record and attested then
        local oldest=registry.events[1]
        -- An evicted origin still exists in the family's own record. Missing
        -- or damaged records inside the live ring do NOT acquire that status.
        if #registry.events==144 and positive_id(registry.sequence) and type(oldest)=="table"
            and positive_id(oldest.id) and oldest.id==registry.sequence-143 and oldest.id>f.event_id then
            return {event_id=id,line_index=line_index,line_id=match.id,founder=first.name,family=match.name}
        end
    end
    if not record or not positive_id(record.id) or record.lineage_id~=match.id or record.society_id~=event.society_id
        or record.settlement_id~=match.settlement_id or record.region_id~=event.region_id
        or record.year~=event.year or record.parent_id~=nil then return end
    if attested and f.event_id==record.id then
        return {event_id=id,line_index=line_index,line_id=match.id,founder=first.name,family=match.name}
    end
    return {event_id=id,line_index=line_index,line_id=match.id}
end

-- "Founder" here means the first attested member of this family, never
-- the named builder or sole founder of the settlement.
function M.founding_portrait(world,id)
    local target=M.founding_target(world,id)
    if not (target and target.founder and target.family) then return end
    local line=M.lines(world)[target.line_index]
    local first=line.people[1]
    local body=require("hybrid.figure_portrait").founding_likeness(line,first,line.origin_year)
    if body then return line,first,body end
end

-- Reading focus, not a title or a job. Closest living adult biological
-- descendant by proved parent edges; never substitute an unrelated resident.
function M.follow_generation(line,year)
    if type(line)~="table" or type(line.people)~="table" or type(line.founding)~="table"
        or line.untraced or not positive_id(year) then return end
    local known,parent_of=Kin.links(line,year)
    local first=known(1)
    if not first or line.founding.version~=1 or line.founding.person_id~=first.id or first.status~="dead"
        or line.founding.year~=first.first_seen or line.founding.settlement_id~=line.settlement_id then return end
    local depth,best,min_depth={[1]=0}
    for i=2,#line.people do
        local parent=parent_of(i)
        if parent and depth[parent] then
            local p=known(i)
            depth[i]=depth[parent]+1
            if p.status=="resident" and positive_id(p.adult_year) and p.adult_year<=year
                and (not min_depth or depth[i]<min_depth) then best,min_depth=i,depth[i] end
        end
    end
    return best,min_depth
end

-- Record navigation does not imply ancestry from the first observed member.
-- The other direction uses only proven biological edges from the selected
-- figure. Different branches, apprentices, minors and lost traces never qualify.
function M.navigation(line,focus,year)
    local targets={}
    if type(line)~="table" or type(line.people)~="table" or not positive_id(focus)
        or not line.people[focus] or not positive_id(year) then return targets end
    local first=line.people[1]
    if focus~=1 and type(first)=="table" and key(first.id)
        and first.lineage_id==line.id and first.species_id==line.species_id
        and positive_id(first.first_seen) and first.first_seen<=year then
        targets.first=1
    end
    if line.untraced then return targets end
    local known,parent_of=Kin.links(line,year)
    if not known(focus) then return targets end
    local depth,best={[focus]=0},nil
    -- Archived people retain their original append-only order.
    for i=focus+1,#line.people do
        local parent=parent_of(i)
        if parent and depth[parent] then
            local p=known(i)
            depth[i]=depth[parent]+1
            if p.status=="resident" and positive_id(p.adult_year) and p.adult_year<=year
                and (not best or depth[i]<depth[best]) then best=i end
        end
    end
    targets.live=best
    return targets
end

-- Dates already stored on the figure; aging_year is never a death date.
function M.life_labels(v,year,brief)
    local p,line=v.person,v.line
    local labels={}
    if not positive_id(year) or not positive_id(p.first_seen) or p.first_seen>year then return labels end
    local born=p.birth_year==p.first_seen
    labels[1]=(born and "Рождение: " or "Первая запись: ")..p.first_seen
    local dead=p.status=="dead" and positive_id(p.death_year)
        and p.death_year>p.first_seen and p.death_year<=year
        and (not line.untraced or positive_id(line.untraced) and line.untraced>p.death_year)
    local stop=require("scripts.figure_observation_end").last(line,p)
    local lost=p.status=="untraced" and positive_id(stop) and stop>p.first_seen and stop<=year and not p.death_year
    if not brief and born and positive_id(p.adult_year) and p.adult_year>p.birth_year and p.adult_year<=year
        and (p.status=="resident" or dead and p.death_year>p.adult_year or lost and stop>p.adult_year) then
        labels[#labels+1]="Зрелость: "..p.adult_year
    end
    if dead then labels[#labels+1]="Смерть: "..p.death_year
    elseif lost then
        if p.end_reason=="sample_capacity" and type(p.sample_last_confirmed)=="number" then
            labels[#labels+1]=(brief and "Учёт прерван: " or "Последняя запись: "..p.sample_last_confirmed.." · учёт прерван: ")..stop
        else labels[#labels+1]="След потерян: "..stop end
    end
    return labels
end

-- This is civic, not the generic inherited reserve under line.reserve.
-- Keep earlier paid work even after the lot is gone or its keeper is untraced.
local function keeper_work(line,p)
    local k=p and p.k2_reserve_work
    if type(k)~="table" or k.version~=1 or k.role~="keeper" or type(p.id)~="string"
        or p.lineage_id~=line.id or line.species_id~="kalduzh_deep_precursor"
        or p.species_id~=line.species_id or type(line.settlement_id)~="string"
        or k.settlement_id~=line.settlement_id or k.source_id~="kalduzh_dark_mats"
        or not finite(k.region_id) or k.region_id<1 or k.region_id%1~=0
        or not (finite(k.stored) and k.stored>0 and finite(k.work_food) and k.work_food>0)
        or not finite(p.first_seen) or not finite(p.adult_year) then return end
    local began=stamp(k.since_year,k.since_season)
    if not began or began~=k.lot_tick or k.since_year<p.first_seen or k.since_year<p.adult_year
        or (p.death_year and k.since_year>p.death_year) then return end
    local first={year=k.since_year,season=k.since_season,region_id=k.region_id,
        settlement_id=k.settlement_id,figure_id=p.id,lot_tick=k.lot_tick,stored=k.stored,work_food=k.work_food}
    local r=k.first_release
    if type(r)~="table" then return first end
    local issued=stamp(r.year,r.season)
    if not issued or issued<=began or issued>=began+12 or r.lot_tick~=k.lot_tick or
        r.settlement_id~=k.settlement_id or r.region_id~=k.region_id or
        not(finite(r.amount) and r.amount>0 and r.amount<=k.stored) or
        (p.death_year and r.year>p.death_year) then return first end
    return first,{year=r.year,season=r.season,region_id=r.region_id,settlement_id=r.settlement_id,
        figure_id=p.id,lot_tick=r.lot_tick,amount=r.amount}
end

function M.keeper_target(world,event)
    local scene=require("scripts.chronicle_view").civic_reserve_scene(world,event)
    if not scene then return end
    local d=event.data
    local found_line,found_person
    for i,line in ipairs(M.lines(world)) do
        if line.id==d.lineage_id and line.society_id==event.society_id and line.settlement_id==d.settlement_id then
            for j,p in ipairs(line.people or {}) do
                if p.id==d.actor_id and p.name==d.actor_name then
                    local first,issued=keeper_work(line,p)
                    if first and issued and issued.year==event.year and issued.season==d.season
                        and issued.region_id==event.region_id and issued.lot_tick==d.lot_tick and issued.amount==d.spent then
                        if found_line then return end -- reject an ambiguous registry, even for matching names
                        found_line,found_person=i,j
                    end
                end
            end
        end
    end
    return found_line,found_person
end

local function keeper_pages(line)
    local actor,first,issued
    for _,p in ipairs(line.people or {}) do
        local a,b=keeper_work(line,p)
        if a and (not first or a.lot_tick<first.lot_tick) then
            actor,first,issued=p,a,b
        end
    end
    if not first then return {} end
    local pages={{what="Запас подо льдом",switch="ИЗ МЕСТНЫХ МАТОВ В ЗАПАС ОБЩИНЫ",who=actor.name,event=first,
        prose="Матов пока хватает на паёк, но их запас на дне уже уменьшается. "..season_date(first)..
            " "..actor.name.." откладывает часть корма. Подготовка запаса тоже требует еды."}}
    if issued then
        pages[2]={what="Корм из запаса",switch="ИЗ ЗАПАСА В СЕЗОННЫЙ ПАЁК",who=actor.name,event=issued,
            prose=season_date(issued).." матов уже не хватает на обычный паёк. "..
                actor.name.." выдаёт отложенный корм. Корм из запаса дополняет местную пищу."}
    end
    return pages
end

function M.episodes(line)
    local w=line and line.reserve
    local start=w and w.created
    if not start or start.kind~="opened_reserve" or start.settlement_id~=line.settlement_id then
        return line and keeper_pages(line) or {}
    end
    local author,keeper,release
    for _,p in ipairs(line.people) do
        if p.id==start.person_id then author=p end
        local used,taken=p.reserve_first_used,p.reserve_taken
        if p.id~=start.person_id and used and taken and used.kind=="released_reserve"
            and used.person_id==p.id and used.settlement_id==start.settlement_id and used.region_id==start.region_id
            and taken.settlement_id==start.settlement_id and taken.year<=used.year and used.year>start.year
            and used.food_after>used.food_before and (not release or used.year<release.year) then
            keeper,release=p,used
        end
    end
    if not author then return {} end
    local pages={{what="Из общего запаса",switch="ИЗ ОБЩЕГО ЗАПАСА В РЕЗЕРВ",who=author.name,event=start,
        prose="В посёлке хватает еды с избытком. "..author.name.." откладывает небольшую долю из общего запаса. Так у рода появляется резерв."}}
    if release then
        local remains=release.stock_after>.00001
        local returned=remains and "часть резерва" or "всё, что осталось в резерве"
        local took=keeper.reserve_taken.year
        local when=release.year-took==2 and "Два года спустя" or release.year==took and "В том же году" or "Позже"
        local empty=release.food_before<=.00001 and " Общий запас пуст." or ""
        local prose="С "..took.."-го года за резерв отвечает "..keeper.name..". "..when.." в посёлке не хватает еды."..
            empty.." "..keeper.name.." возвращает в общий запас "..returned.."."
        pages[2]={what="В общий запас",switch="ИЗ РЕЗЕРВА В ОБЩИЙ ЗАПАС",who=keeper.name,event=release,prose=prose}
    end
    return pages
end

function M.keeper_story(v)
    local p=v.person
    local first,issued=keeper_work(v.line,p)
    if first then
        local bio=season_date(first).." "..p.name.." откладывает подлёдные маты в запас общины."
        if issued then bio=bio.." "..season_date(issued).." выдаёт корм из этого запаса." end
        if p.status=="dead" and p.death_year then
            bio=bio.." В "..p.death_year.."-м году жизнь заканчивается."
        elseif p.status=="untraced" then
            bio=bio.." Позже наблюдение за этой жизнью прерывается."
        end
        return bio
    end
end

function M.story(v)
    local p=v.person
    local work=v.line and v.line.reserve
    if work and p.reserve_opened and work.created.person_id==p.id then
        local closing=p.death_year and (" Жизнь заканчивается в "..p.death_year.."-м году.") or ""
        return "В "..p.reserve_opened.."-м году "..p.name.." отделяет часть излишка на случай нехватки еды. Первые припасы берутся из общего запаса."..closing
    elseif work and p.reserve_taken then
        local joined="В "..p.reserve_taken.year.."-м году "..p.name.." берёт на себя запас рода."
        if p.reserve_first_used and p.reserve_first_used.settlement_id==p.reserve_taken.settlement_id then
            local use=p.reserve_first_used
            local elapsed=use.year-p.reserve_taken.year
            local when=elapsed==0 and "В том же году" or elapsed==1 and "Год спустя" or
                elapsed==2 and "Два года спустя" or "В "..use.year.."-м году"
            local returned=use.stock_after>.00001 and "часть отложенных припасов" or "оставшиеся припасы"
            return joined.." "..when.." поселению не хватает еды, и "..p.name..
                " возвращает "..returned.." в общий запас."
        end
        return joined
    end
    local note=M.keeper_story(v)
    if note then return note end
    local family=Kin.story(v)
    if family then return family end
    local open
    if p.birth_year then
        open=p.birth_year.."-й год. В роду «"..v.line.name.."» появляется "..p.name.."."
    else
        open=p.first_seen.."-й год. В летописи впервые появляется имя: "..p.name..". Более ранних записей об этой жизни нет."
    end
    if p.status=="dead" and p.death_year then
        return open.." Жизнь заканчивается в "..p.death_year.."-м году."
    elseif p.status=="untraced" then
        if p.end_reason=="sample_capacity" then return open.." После сокращения посёлка этого жителя больше не удаётся проследить." end
        return open.." Позже связь с поселением потерялась. Что произошло дальше, Хроника не знает."
    end
    return open
end

return M
