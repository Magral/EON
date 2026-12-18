-- Ordinary biography: a named assignment is not work, a real delivery is
-- not the holder's personal shipment, and contemporary public events alone
-- say nothing about a particular figure. The saved receipts decide.
local Handoff=require "scripts.figure_handoff_evidence"
local Archive=require "scripts.figure_evidence_archive"
local Context=require "scripts.figure_settlement_context"
local Personal=require "scripts.figure_personal_duties"
local Projects=require "scripts.strategic_projects"
local M={}
local cache=setmetatable({}, {__mode="k"}) -- A closed world's archived view may be collected.
local families={workshop_retool=true,partnership=true}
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
    local people,parent_of=Handoff.people(w,line)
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
    local journal=Projects.journal(w)
    local positions=Handoff.positions(journal)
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
            local from=Archive.handoff(w,line,e.document.paid_fact,journal,positions,people,parent_of)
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
