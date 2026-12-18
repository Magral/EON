-- Ordinary biography: a named assignment is not work, a real delivery is
-- not the holder's personal shipment, and contemporary public events alone
-- say nothing about a particular figure. The saved receipts decide.
local Kin=require "scripts.figure_kin_story"
local Context=require "scripts.figure_settlement_context"
local Personal=require "scripts.figure_personal_duties"
local Projects=require "scripts.strategic_projects"
local M={}
local cache=setmetatable({}, {__mode="k"}) -- A closed world's archived view may be collected.
local families={workshop_retool=true,partnership=true}
local stage={"первый","второй"}
local function valid_id(x) return type(x)=="string" and x~="" end
local function adult_at(p,y)
    return type(p.adult_year)=="number" and p.first_seen<=p.adult_year and p.adult_year<=y
        and (not p.death_year or p.death_year>y)
end
local function register(w,line)
    local known,parent_of=Kin.links(line,w.meta.year)
    local by_id={}
    for i=1,#line.people do
        local p=known(i)
        if p and valid_id(p.name) then by_id[p.id]={person=p,index=i} end
    end
    return by_id,parent_of
end
local function descendant(parent_of,old,new)
    local i=parent_of(new)
    while i do
        if i==old then return true end
        i=parent_of(i)
    end
    return false
end

local function same_project(j,entry,line)
    local d,f=j.data,entry.document
    local r=entry.row
    return type(d)=="table" and d.id==r.action_id and d.family==r.action and d.stage==j.kind
        and d.town==line.settlement_id and d.actor==line.society_id and j.civilization_id==d.actor
        and j.region_id==r.region_id and d.other==f.other and d.partner==f.partner and d.destination==f.destination
        and type(j.year)=="number" and j.year%1==0 and j.year>=line.founding.year and j.year<=r.year
        and j.ref==d.id.."/"..j.kind.."/"..j.year
end
local function handoff(entry,line,journal,positions,people,parent_of)
    local at=positions[entry.row.receipt_ref]
    if not at then return end -- No dated order from today's appointment.
    local work=journal[at]
    local proof=work.data and work.data.measure and work.data.measure.house_work
    if not (work.kind=="strategic_work" and same_project(work,entry,line) and work.year==entry.row.year
        and type(proof)=="table" and proof.house==line.id and proof.person==entry.person.id
        and proof.stage==entry.document.stage and work.data.completed==proof.stage) then return end
    for i=at-1,1,-1 do
        local before=journal[i]
        if before.kind=="strategic_duty_handoff" and same_project(before,entry,line)
            and before.data.completed==proof.stage-1 then
            local m=before.data.measure
            if positions[before.ref]~=i or type(m)~="table" or m.house~=line.id
                or m.to~=entry.person.id or not valid_id(m.from) then return end
            local other,person=people[m.from],people[m.to]
            if other and person and adult_at(other.person,before.year) and adult_at(person.person,before.year)
                and descendant(parent_of,other.index,person.index) then return other.person end
            return
        end
    end
end

local function story(e,from,prior)
    local p,write=e.person.name,e.document
    if write.industry then
        local opener=from and ("У мастерской сменился ответственный: "..from.name
            .." передал поручение, а "..p.." принял его.")
            or ("За переоснащение местной мастерской отвечал "..p..".")
        return opener.." На оснащение пошли местные запасы, и производство общества усилилось."
    end

    local opener
    if prior and prior.person.id~=e.person.id and (not from or from.id==prior.person.id) then
        opener="Первый этап вёл "..prior.person.name.."."
        opener=opener..(from and (" После передачи за второй отвечал "..p..".")
            or (" За второй отвечал "..p.."."))
    elseif from then
        opener=from.name.." передал работу по обмену, а "..p.." продолжил её."
    else
        opener=p.." отвечал за поддержку обмена."
    end
    local arriving=write.route_to==e.row.region_id
    local goods=write.route_goods
    local cargo=goods=="food" and "пищу" or goods=="materials" and "материалы" or "груз"
    if not arriving then
        return opener.." Поселение отправило "..cargo.." в другое поселение."
    end
    local delivery=goods=="food" and "пришла пища" or goods=="materials" and "пришли материалы" or "пришёл груз"
    return opener.." Из другого поселения "..delivery.."."
end

local function compile(w,line,snapshot)
    local entries,projects,results={}, {}, {}
    local people,parent_of=register(w,line)
    for _,row in ipairs(snapshot.personal) do
        local actor=people[row.holder_id]
        if actor and families[row.action] and row.status=="completed" and row.scope=="person" then
            local d=Personal.document(w,{line=line,person=actor.person},row)
            if d then
                local e={person=actor.person,row=row,document=d}
                local t=projects[row.action_id] or {};projects[row.action_id]=t
                if t[d.stage]==nil then t[d.stage]=e else t[d.stage]=false end
                entries[#entries+1]=e
            end
        end
    end
    if #entries==0 or not line.founding then return results end
    local journal,positions=Projects.journal(w),{}
    for i,e in ipairs(journal) do
        if valid_id(e.ref) then if positions[e.ref]==nil then positions[e.ref]=i else positions[e.ref]=false end end
    end
    local function remember(p,e,body)
        local old=results[p.id]
        local r=e.row
        if not old or r.year>old.year or r.year==old.year and r.chapter_id>old.id then
            results[p.id]={body=body,region=r.region_id,year=r.year,id=r.chapter_id}
        end
    end
    for _,e in ipairs(entries) do
        local s=projects[e.row.action_id]
        if s[e.document.stage]==e then
            local from=handoff(e,line,journal,positions,people,parent_of)
            local p=e.document.stage==2 and s[1] or nil
            if p and not (p.row.chapter_id<e.row.chapter_id and p.row.year<=e.row.year
                and p.row.action==e.row.action and p.row.region_id==e.row.region_id
                and p.document.other==e.document.other and p.document.destination==e.document.destination
                and p.document.partner==e.document.partner) then p=nil end
            local body=story(e,from,p)
            remember(e.person,e,body)
            if from then remember(from,e,body) end
            if p and (not from or from.id==p.person.id) then remember(p.person,e,body) end
        end
    end
    return results
end

function M.read(self,v)
    local p,line=v.person,v.line
    -- Preserve the already authenticated stories of the isolated reserves.
    if line.reserve and (p.reserve_opened or p.reserve_taken) or require("scripts.figures_reader").keeper_story(v) then return end
    local snap=Context.snapshot(self,line)
    local records=cache[snap]
    if not records then
        records=compile(self.world,line,snap)
        cache[snap]=records
    end
    local r=records[p.id]
    if r then return r.body,r.region end
    if p.status=="untraced" then
        return "Запись об этой жизни обрывается. Что было дальше, Хроника не знает."
    end
    return "О делах этого жителя в Хронике нет подтверждённых записей."
end
return M
