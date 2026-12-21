local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local B=require "scripts.figure_biography"
local H=require "scripts.house_duties"
local M={}
local function yes() return true end
local function copy(t)
    if type(t)~="table" then return t end
    local out={} for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local function find(list,k,v)
    for _,q in ipairs(list) do if q[k]==v then return q end end
end
local function step(w)
    local r=assert(T.start(w))
    while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
    if r.choice_kind=="creator" then
        assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
    elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
    return w
end
local function until_year(w,y)
    for _=1,1300 do
        if w.meta.year>=y then return w end
        w=step(w)
    end
    error("ordinary turn did not reach "..y)
end
local function start(w,r,f,p,dst)
    local q
    for _,o in ipairs(T.strategic_offers(w,r)) do
        if o.available and o.family==f and (not dst or o.destination==dst) then q=o;break end
    end
    assert(q,"proposal missing: "..f)
    local intent
    if p then
        local c=assert(find(T.house_duty_candidates(w,q),"id",p))
        intent={house=c.house_id,person=c.id}
    end
    local staged,event=T.support_project(w,q,yes,intent)
    return assert(staged,event),event.data.id
end
local function pass(w,r,project,p)
    local d=assert(find(T.house_duties(w,r),"id",project))
    return assert(T.act_on_house_duty(w,assert(find(d.handoffs,"target",p)),yes))
end
local function where(w,index,member)
    local record
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="founding" then
            local t=F.founding_target(w,e.id)
            if t and t.line_index==index then assert(not record);record=e end
        end
    end
    assert(record)
    local a={world=w,slot=1,id=record.id,line=F.lines(w)[index].id}
    return {world=w,world_index=1,history_event=record.id,figure_origin=a},assert(F.select(w,index,member)),record
end
function M.cases(seed)
    if seed==1466206 then
        local w=until_year(assert(W.new_standard(seed,true,true)),118)
        w=until_year(start(w,75,"workshop_program"),120)
        local _,p=where(w,1,8)
        local pre=w
        local next,job=start(w,75,"workshop_retool","lineage.civilization_1.4")
        local done=until_year(pass(next,75,job,p.person.id),121)
        return done,1,8,job,pre
    elseif seed==15050 then
        local w=until_year(assert(W.new_standard(seed,true,true)),449)
        w=until_year(start(w,11,"partnership",nil,12),451)
        local next,job=start(w,11,"partnership","lineage.civilization_3.3")
        local first=until_year(next,452)
        local done=until_year(pass(first,11,job,"lineage.civilization_3.6"),453)
        return done,3,6,job,first
    end
    error("no ordinary world requested")
end
function M.check(seed)
    local w,line,member,job,pre=M.cases(seed)
    local host,v,found=where(w,line,member)
    local before=assert(E.Save.boundary_stamp(w))
    local prose,site,later=B.from_founding(host,v)
    local proof
    for _,e in ipairs(w.chronicle.entries) do
        local h=H.evidence(e)
        if h and h.project==job and h.person==v.person.id then assert(not proof);proof=e end
    end
    assert(proof and v.person.adult_year<=proof.year and found.year<proof.year)
    assert(type(prose)=="string" and site==found.region_id and later==proof.year)
    assert(B.read(host,v):find(v.person.name,1,true))
    assert(prose:find(seed==1466206 and "переоснащение мастерской" or "получило пищу",1,true))
    assert(prose:find(v.person.name,1,true) and not prose:find("Изобрёл",1,true))
    print("EON FOUNDING LATER",seed,"founding",found.id,found.year,"deed",proof.id,proof.year,v.person.name,prose)
    local older,pre_member=where(pre,line,member)
    assert(not B.from_founding(older,pre_member))
    assert(not B.from_founding(host,assert(F.select(w,line,1))))
    host.figure_origin.slot=2;assert(not B.from_founding(host,v));host.figure_origin.slot=1
    host.figure_origin.id=proof.id;assert(not B.from_founding(host,v));host.figure_origin.id=found.id
    local damaged=copy(w)
    local d=assert(find(damaged.chronicle.entries,"id",proof.id))
    d.data.measure.house_work.person="not_in_this_family"
    local damaged_host,damaged_view=where(damaged,line,member)
    assert(not B.from_founding(damaged_host,damaged_view))
    assert(E.Save.boundary_stamp(w)==before)
    return true
end
if ...~="tests.figure_founding_later" then
    for _,seed in ipairs({1466206,15050}) do assert(M.check(seed)) end
end
return M
