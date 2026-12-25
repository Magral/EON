-- Ordinary biography: a named assignment is not work, a real delivery is
-- not the holder's personal shipment, and contemporary public events alone
-- say nothing about a particular figure. The saved receipts decide.
local Handoff=require "scripts.figure_handoff_evidence"
local Archive=require "scripts.figure_evidence_archive"
local Context=require "scripts.figure_settlement_context"
local Personal=require "scripts.figure_personal_duties"
local Projects=require "scripts.strategic_projects"
local Continuity=require "scripts.figure_work_continuity"
local M={}
local cache=setmetatable({}, {__mode="k"}) -- A closed world's archived view may be collected.
local families={workshop_retool=true,partnership=true}
local function story(e,from,prior,chain,course,exchange)
    local p,write=e.person.name,e.document
    if write.industry then
        local opener=from and ("У мастерской сменился ответственный: "..from.name
            .." передал поручение, а "..p.." принял его.")
            or ("За переоснащение местной мастерской отвечал "..p..".")
        if course then
            return "В "..course.."-м община закончила курс. "..opener
                .." На оснащение пошли местные запасы, и производство общества усилилось."
        end
        return opener.." На оснащение пошли местные запасы, и производство общества усилилось."
    end

    local opener
    if chain then
        opener="Первый этап вёл "..prior.person.name..". "..from.name
            .." затем передал поручение, и за второй этап отвечал "..p.."."
    elseif prior and prior.person.id~=e.person.id and (not from or from.id==prior.person.id) then
        opener="Первый этап вёл "..prior.person.name.."."
        opener=opener..(from and (" После передачи за второй отвечал "..p..".")
            or (" За второй отвечал "..p.."."))
    elseif from then
        opener=from.name.." передал работу по обмену, а "..p.." продолжил её."
    else
        opener=p.." отвечал за поддержку обмена."
    end
    if exchange then
        local cargo=exchange.goods=="food" and "пищи" or "материалов"
        local first="В "..exchange.start.."-м "..(exchange.from_home and ("отправили первый груз "..cargo)
            or ("прибыл первый груз "..cargo))
        local again=exchange.finish==exchange.start+1 and "Год спустя" or ("В "..exchange.finish.."-м")
        local second=exchange.from_home and " отправили второй" or " пришёл второй"
        local effect=exchange.tension=="again" and ", и напряжение между обществами снова спало."
            or exchange.tension=="down" and ", и напряжение между обществами спало." or "."
        -- Do not compress a proven two-owner chain into a single name, or
        -- invent a transfer to join two separately recorded payments.
        return first..". "..again..second..effect.." В оба года за поддержку обмена отвечал "..p.."."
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

-- A compact archive note, not a second version of the paid receipt.
-- Its space is shared with the portrait, dates and family navigation.
local function later_note(e,from,prior)
    local p,work=e.person.name,e.document
    if work.industry then
        local open=from and (from.name.." передал дело, "..p.." продолжил переоснащение мастерской.")
            or ("За переоснащение мастерской отвечал "..p..".")
        return open.." После работ производство выросло."
    end
    local open
    if from and prior and from.id==prior.person.id then
        open=from.name.." передал дело. За второй этап отвечал "..p.."."
    elseif from then open=from.name.." передал дело. За продолжение отвечал "..p.."."
    else open="За обмен отвечал "..p.."." end
    local incoming=work.route_to==e.row.region_id
    local movement
    if work.route_goods=="food" then movement=incoming and "Поселение получило пищу." or "Поселение отправило пищу."
    elseif work.route_goods=="materials" then
        movement=incoming and "Поселение получило материалы." or "Поселение отправило материалы."
    else movement=incoming and "Поселение получило груз." or "Поселение отправило груз." end
    return open.." "..movement
end

local function compile(w,line,snapshot)
    local entries,projects,results,pairs_by_end,transfers={}, {}, {}, {}, {}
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
    if #entries==0 or not line.founding then return {stories=results,pairs=pairs_by_end,transfers=transfers} end
    local journal=Projects.journal(w)
    local positions=Handoff.positions(journal)
    local finished=Continuity.finished(journal)
    local function remember(p,e,body,note)
        local old=results[p.id]
        local r=e.row
        if not old or r.year>old.year or r.year==old.year and r.chapter_id>old.id then
            results[p.id]={body=body,note=note,region=r.region_id,year=r.year,id=r.chapter_id}
        end
    end
    for _,e in ipairs(entries) do
        local s=projects[e.row.action_id]
        if s[e.document.stage]==e then
            local from=Archive.handoff(w,line,e.document.paid_fact,journal,positions,people,parent_of)
            if from then transfers[e.row.chapter_id]={from=from,paid=e} end
            local p=e.document.stage==2 and s[1] or nil
            if p and not (p.row.chapter_id<e.row.chapter_id and p.row.year<=e.row.year
                and p.row.action==e.row.action and p.row.region_id==e.row.region_id
                and p.document.other==e.document.other and p.document.destination==e.document.destination
                and p.document.partner==e.document.partner) then p=nil end
            -- Two receipts alone do not prove a transfer. Both persisted
            -- person IDs and the separately authenticated handoff must agree.
            local chain=p and from and from.id~=p.person.id
                and Handoff.between(line,p.document.paid_fact,e.document.paid_fact,journal,positions,people,parent_of)
            if p and from and (chain or from.id==p.person.id) and p.person.id~=e.person.id then
                pairs_by_end[e.row.chapter_id]={previous=p,successor=e,index=people[p.person.id].index,chain=chain}
            elseif p and p.person==e.person and not from and p.row.year<e.row.year
                and Archive.handoff(w,line,p.document.paid_fact,journal,positions,people,parent_of) then
                -- The handoff can predate both paid stages. The first receipt
                -- proves it; two payments by the same person alone do not.
                local _,conflict=Handoff.confirm(line,e.document.paid_fact,journal,positions,people,parent_of)
                if not conflict then
                    pairs_by_end[e.row.chapter_id]={previous=p,successor=e,index=people[p.person.id].index,
                        handoff_before_first=true}
                end
            end
            local course=Continuity.course(e.document.paid_fact,journal,positions,finished)
            local exchange=p and p.person.id==e.person.id and not from
                and Continuity.two_deliveries(p.document.paid_fact,e.document.paid_fact)
            local body=story(e,from,p,chain,course,exchange)
            local note=later_note(e,from,p)
            remember(e.person,e,body,note)
            if from then remember(from,e,body,note) end
            if p and (chain or not from or from.id==p.person.id) then remember(p.person,e,body,note) end
        end
    end
    return {stories=results,pairs=pairs_by_end,transfers=transfers}
end

local function records(self,line)
    local snap=Context.snapshot(self,line)
    local r=cache[snap]
    if not r then r=compile(self.world,line,snap);cache[snap]=r end
    return r
end
-- Same proof as the biography, but tied to this exact paid receipt.
-- An actor's latest story is not evidence for a different card.
function M.transfer(self,v,row)
    if row.scope~="person" or row.status~="completed" or row.holder_id~=v.person.id then return end
    local entry=records(self,v.line).transfers[row.chapter_id]
    if not entry or entry.paid.person~=v.person then return end
    local paid=entry.paid.row
    if row.receipt_ref==paid.receipt_ref and row.action_id==paid.action_id and row.action==paid.action
        and row.region_id==paid.region_id and row.year==paid.year then return entry.from end
end
function M.prior_stage(self,v,row)
    if row.action~="partnership" or row.holder_id~=v.person.id then return end
    local pair=records(self,v.line).pairs[row.chapter_id]
    if not (pair and pair.successor.row.receipt_ref==row.receipt_ref and pair.successor.person==v.person) then return end
    if pair.handoff_before_first then
        local paid=pair.successor.row
        if row.scope~="person" or row.status~="completed" or row.action_id~=paid.action_id
            or row.region_id~=paid.region_id or row.year~=paid.year then return end
    end
    local old=require("scripts.figures_reader").select(self.world,v.line_index,pair.index)
    if old and old.line==v.line and old.person==pair.previous.person then
        return old,pair.previous.row,pair.chain,pair.handoff_before_first
    end
end
local function own_biography(v)
    local p,line=v.person,v.line
    -- Preserve the already authenticated stories of the isolated reserves.
    return not (line.reserve and (p.reserve_opened or p.reserve_taken)
        or require("scripts.figures_reader").keeper_story(v))
end

-- Here a chapter is only the entry point to the current family archive.
-- Keep its date separate from the date of the later paid receipt.
function M.from_founding(self,v)
    local a=self.figure_origin
    local w=self.world
    if not (a and a.world==w and a.slot==self.world_index and a.line==v.line.id
        and self.history_event==a.id and own_biography(v)) then return end
    local reader=require "scripts.figures_reader"
    local anchor=reader.founding_target(w,a.id)
    if not (anchor and anchor.line_id==v.line.id and anchor.line_index==v.line_index
        and v.line.people[v.person_index]==v.person) then return end
    local record=records(self,v.line).stories[v.person.id]
    local origin=v.line.origin_year
    if record and record.year>origin and record.year<=w.meta.year then
        return record.note,record.region,record.year
    end
end

function M.read(self,v,include_home)
    local p=v.person
    if not own_biography(v) then return end
    local archive=records(self,v.line)
    local r=archive.stories[p.id]
    if r then return r.body,r.region end
    if p.status=="untraced" then
        return "Запись об этой жизни обрывается. Что было дальше, Хроника не знает.",nil,nil,true
    end
    if include_home then
        archive.home=archive.home or {}
        if archive.home[p.id]==nil then
            archive.home[p.id]=require("scripts.figure_home_year").read(self.world,v) or false
        end
        if archive.home[p.id] then return archive.home[p.id],nil,true,true end
    end
    return "О делах этого жителя в Хронике нет подтверждённых записей.",nil,nil,true
end
return M
