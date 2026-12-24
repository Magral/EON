-- Planet overlay only. The turn adapter owns every world mutation.
local Turn=require "scripts.civilization_turn"
local EON=require "scripts.eon"
local Passage=require "scripts.passage_project_view"
local School=require "scripts.school_project_view"
local Catalog=require "scripts.situation_rule_catalog"
local ProjectResult=require "scripts.chronicle_project_result"
local DiscoveryLink=require "scripts.project_discovery_link"
local ResearchSource=require "scripts.research_provenance"
local Ready=require "scripts.research_readiness"
local DutyPanel=require "scripts.house_duty_panel"
local FoundingCourse=require "scripts.founding_course_offer"
local House=require "scripts.house_duties"
local TurnUI=require "scripts.civilization_turn_ui"
local Navigation=require "scripts.ui_navigation"
local AllianceProjects=require "scripts.alliance_project_link"
local KnowledgeProjects=require "scripts.knowledge_project_link"
local PairView=require "scripts.house_situation_panel"
local Strategic=require "scripts.strategic_projects"
local ChoiceCard=require "scripts.project_choice_card"
local M={}
local stages={strategic_supported="ПОДДЕРЖАН",strategic_work="РАБОТЫ ИДУТ",
    strategic_finished="ЗАВЕРШЁН",strategic_failed="НЕ ЗАВЕРШЁН",
    strategic_preparation_ended="ПОДГОТОВКА ЗАКРЫТА"}
local failures={
    strategic_unavailable="Не хватает ресурсов или изменились условия.",
    strategic_save_failed="Не удалось сохранить поддержку. Эхо не списано.",
    stale_strategic_quote="Условия изменились. Открой проект заново.",
    stale_passage_quote="Договор или его условия изменились. Открой список заново.",
    passage_save_failed="Не удалось сохранить решение. Договор не изменён.",
    passage_unavailable="Сейчас это действие недоступно.",
}
local function finite(n)
    return type(n)=="number" and n==n and n>=0 and n<math.huge
end
local function number(n)
    return (("%.3f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function available_context(s,from_house,returned_lesson)
    if type(Turn.strategic_offers)~="function" or type(Turn.support_project)~="function"
        or not s.turn_clock or s.story_book
        or s.save_blocked or s.turn_driving or s.turn_unsaved
        or s.creator_modal or s.legacy_modal or s.legacy_saved
        or s.history_visit or (s.history_reading_site and not returned_lesson) or s.story_map or s.story_step
        or s.story_wait or s.founding_read or (s.figure_line and not from_house) then return false end
    local w=s.world
    if not (w and w.creator and not w.creator.pending) then return false end
    if w.planetary and w.planetary.outcome and not w.planetary.observing then return false end
    if w.planet.kalduzh_origin and EON.Civilization.k2_reserve_offer(w) then return false end
    local t=Turn.status(w)
    -- The archived stop is still marked "choice" after a Creator choice
    -- has been explicitly resolved. Only the live pending sign (above)
    -- blocks Projects; don't advance time just to clear the archived stop.
    return not t or t.phase~="seeking" and (t.phase~="choice" or t.choice_kind=="creator")
end
local function eligible(s)
    return s.view=="map" and s.layer=="biome" and available_context(s)
        and s.world.planet.map.regions[s.selected_region]~=nil
end
local function plan_sites(s,clock)
    local view=s.pixel_paint
    if not view or view.cam.mode~="orbit" or type(Turn.available_plan_regions)~="function" then return end
    local w=s.world
    local y,z,e=w.meta.year,w.planet.climate.season_index,w.creator.influence
    local seq=w.chronicle.sequence
    local c=s.project_marks
    if not c or c.world~=w or c.slot~=s.world_index or c.year~=y or c.season~=z or c.echo~=e or c.sequence~=seq then
        local start=s.android_probe and clock and clock()
        local ids={}
        local available=Turn.available_plan_regions(w)
        local running=Turn.running_project_regions(w)
        for id in pairs(available) do ids[#ids+1]=id end
        for id in pairs(running) do if not available[id] then ids[#ids+1]=id end end
        table.sort(ids)
        c={world=w,slot=s.world_index,year=y,season=z,echo=e,sequence=seq,ids=ids,running=running}
        s.project_marks=c
        if start then
            print(("EON PROJECT LOCATOR BUILD seed=%d y%d s%d regions=%d ms=%.3f"):
                format(w.meta.seed,y,z,#ids,(clock()-start)*1000))
        end
    end
    return c
end
local function next_site(s,c)
    if not c then return end
    for _,id in ipairs(c.ids) do if id>s.selected_region then return id end end
    if c.ids[1]~=s.selected_region then return c.ids[1] end
end
local function current(s)
    local p=s.projects_sheet
    return p and eligible(s) and p.world==s.world and p.slot==s.world_index and p.region==s.selected_region and p or nil
end
local function valid(q,region)
    return type(q)=="table" and q.region==region and type(q.key)=="string" and q.stamp~=nil
        and type(q.title)=="string" and q.title~="" and finite(q.cost)
end
local function settlement(w,id,region,actor)
    local r=w.planet.map.regions[region]
    if not (r and r.id==region and type(id)=="string" and type(actor)=="string") then return end
    for _,v in ipairs(w.civilization.settlements) do
        if v.id==id and v.region_id==region and v.civilization_id==actor
            and finite(v.population) and v.population>0 then return v end
    end
end
-- A funded project explains this action only when the current local
-- offer and its two participants are real. Old funded booleans are not proof.
local function funded_transfer(w,q)
    if q.family~="dissemination" or q.available~=true or q.cost>w.creator.influence
        or type(q.field)~="string" or not settlement(w,q.other,q.destination,q.partner) then return end
    return ResearchSource.for_transfer(settlement(w,q.town,q.region,q.actor),q.field,w.meta.year)
end
-- Surface a real post-lesson decision, not a school or an expected discovery.
local function actionable_joint(q)
    return q.family=="joint_research" and q.available==true
        and type(q.mentorship)=="string" and q.mentorship~=""
end
local function quotes(w,region)
    local items=Passage.entries(w,region)
    local local_offers={}
    for _,q in ipairs(Turn.strategic_offers(w,region) or {}) do
        if valid(q,region) then local_offers[#local_offers+1]={flow="project",quote=q,funded=funded_transfer(w,q)} end
    end
    table.sort(local_offers,function(a,b)
        local rank1=actionable_joint(a.quote) and 0 or a.funded and 1.5 or School.order(a.quote.family)
        local rank2=actionable_joint(b.quote) and 0 or b.funded and 1.5 or School.order(b.quote.family)
        if rank1~=rank2 then return rank1<rank2 end
        return a.quote.key<b.quote.key
    end)
    -- Show a funded transfer on the first page without hiding other
    -- projects. If there are no such offers, preserve the old ordering.
    local funded,joint={},false
    for _,row in ipairs(local_offers) do
        if row.funded then funded[#funded+1]=row end
        if actionable_joint(row.quote) then joint=true end
    end
    if #funded>0 and not joint then
        for _,row in ipairs(items) do funded[#funded+1]=row end
        for _,row in ipairs(local_offers) do
            if not row.funded then funded[#funded+1]=row end
        end
        return funded
    end
    for _,row in ipairs(local_offers) do items[#items+1]=row end
    return items
end
-- A signature grants a specific existing right, not an order. Resolve
-- its current work quote by identity. A blocked quote explains the receipt
-- but must not expose the shortcut or become an instruction to schedule.
local function signed_work(p,items)
    local e=p.result
    local d=e and e.data
    if not (e and e.kind=="passage_signed" and e.region_id==p.region and d
        and d.phase==e.kind and type(d.id)=="string" and d.measure
        and finite(d.measure.until_year)) then return end
    for _,row in ipairs(items) do
        local q=row.quote
        if row.flow=="passage_act" and q.command=="use" and not q.plan
            and q.id==d.id and q.project==d.project and q.kind==d.mode and q.field==d.field
            and q.actor==d.actor and q.partner==d.partner and q.town==d.town and q.other==d.other
            and q.region==p.region and q.destination==d.destination and q.expires==d.measure.until_year then
            return q
        end
    end
end
local function state(s)
    local w,r=s.world,s.selected_region
    local cache=s.projects_preview
    local y,z,e=w.meta.year,w.planet.climate.season_index,w.creator.influence
    if cache and cache.world==w and cache.region==r and cache.year==y
        and cache.season==z and cache.echo==e then return cache.items,cache.active,cache.last,cache.right,cache.preparation,cache.school end
    local a=Turn.running_projects(w,r)
    if #a==0 then a=nil end
    local entry
    local rows=Turn.strategic_journal and Turn.strategic_journal(w) or {}
    for i=#rows,1,-1 do
        local e=rows[i]
        if e.region_id==r and stages[e.kind] then entry=e;break end
    end
    local passage_records=Passage.history(w)
    for i=#passage_records,1,-1 do
        local e=passage_records[i]
        if e.region_id==r and Passage.label(e.kind) then
            if not entry or e.year>=entry.year then entry=e end
            break
        end
    end
    local right
    for _,p in ipairs(Turn.passage_rights and Turn.passage_rights(w) or {}) do
        if p.to==r and (p.mode=="schools" or p.mode=="materials") then right=p;break end
    end
    local plan
    for actor,p in pairs(Turn.strategic_technology_preparations and Turn.strategic_technology_preparations(w) or {}) do
        if p.actor==actor and p.region==r and type(p.id)=="string" and type(p.parent)=="string"
            and finite(p.deadline) and p.deadline>=y then
            for _,town in ipairs(w.civilization.settlements) do
                if town.id==p.town and town.region_id==r and town.civilization_id==actor
                    and finite(town.population) and town.population>0 and (not plan or p.id<plan.id) then plan=p;break end
            end
        end
    end
    local preparation=School.preparation(plan)
    local items=quotes(w,r)
    local school
    if #items==0 and not (a or right or preparation) and Turn.school_requirements then
        school=Turn.school_requirements(w,r)
    end
    -- Avoid hashing the whole world on repeated map redraws.
    s.projects_preview={world=w,region=r,year=y,season=z,echo=e,items=items,active=a,last=entry,right=right,preparation=preparation,school=school,
        choice_cards=ChoiceCard.cards(w,r,rows,passage_records,items,a)}
    return items,a,entry,right,preparation,school
end
local function discovery(w,region,last)
    local d=last and last.data
    if not (last and last.kind=="strategic_finished" and type(d)=="table" and d.family=="workshop_practical") then return end
    return DiscoveryLink.read(w,region,last,Turn.strategic_journal(w))
end
local function discovery_snapshot(s,p,last,chapter,opened,page)
    local w=s.world
    return {world=w,slot=s.world_index,region=p.region,page=page,year=w.meta.year,
        season=w.planet.climate.season_index,sequence=w.chronicle.sequence,paused=s.paused,
        raw_ref=last.ref,chapter=chapter,opened=opened}
end
local function discovery_anchor(s,a)
    local w=s.world
    return a and a.world==w and a.slot==s.world_index and a.region==s.selected_region
        and a.year==w.meta.year and a.season==w.planet.climate.season_index
        and a.sequence==w.chronicle.sequence and a.paused==s.paused
end
function M.discovery_back_at(s,event)
    local a=s.project_discovery_return
    return discovery_anchor(s,a) and s.view=="history" and not s.projects_sheet
        and available_context(s,false,true) and event==a.opened
        and s.history_event==event.id and s.history_reading_site==event.id
end
local function matching_contract(origin,q)
    return q.project==origin.project and q.town==origin.town and q.actor==origin.actor
        and q.other==origin.other and q.partner==origin.partner and q.region==origin.region
        and q.destination==origin.destination
end
-- The modal is still the ordinary Projects list and actions, scoped to the
-- exact worked edge. No quote is chosen by opening it.
local function visible_state(s,p)
    local items,active,last,right,prep,school=state(s)
    if p and p.contract_origin then
        local filtered={}
        for _,item in ipairs(items) do
            if (item.flow=="passage_sign" or item.flow=="passage_act")
                and matching_contract(p.contract_origin,item.quote) then filtered[#filtered+1]=item end
        end
        return filtered
    end
    if p and p.knowledge_origin then
        local filtered={}
        for _,item in ipairs(items) do
            if item.flow=="project" and KnowledgeProjects.matches(p.knowledge_origin.target,item.quote) then
                filtered[#filtered+1]=item
            end
        end
        return filtered
    end
    -- House choices are a read-only projection of the normal, stamped list.
    if not (p and p.house_choices) then return items,active,last,right,prep,school end
    local filtered={}
    for _,item in ipairs(items) do
        if item.flow=="project" and item.quote.available and p.house_choices[item.quote.key]==item.quote.stamp then
            -- Put the community route on the first page even when two
            -- named partnerships are simultaneously available.
            if item.quote.key==p.house_course then table.insert(filtered,1,item)
            else filtered[#filtered+1]=item end
        end
    end
    return filtered
end
local function text(s,u,x,y,w,line,scale,ink)
    local n=u.text(s,x,y,line,scale,ink)
    gui.set_size(n,vmath.vector3(w/scale,57,0))
    gui.set_line_break(n,true)
end
-- Resolve readouts from the quoted actors and sites, never the selected
-- species, a global science count, or an adjacent town picked as decoration.
-- Link to an authored partner, not to the nearest visible town.
local function partner_site(s,q)
    local cam=s.pixel_paint and s.pixel_paint.cam
    if not (cam and cam.mode=="orbit" and actionable_joint(q)
        and q.destination~=q.region and q.other~=q.town
        and settlement(s.world,q.town,q.region,q.actor)
        and settlement(s.world,q.other,q.destination,q.partner)) then return end
    return q.destination
end
local paid_school={research=true,workshop_program=true,outreach_program=true}
local school_followup={workshop_program="workshop_retool",outreach_program="outreach_lesson"}
local function completed_course_quote(w,event)
    local d=event.data
    local family=type(d)=="table" and school_followup[d.family]
    if not family or d.completed~=2 or not ProjectResult.read(event) then return end
    local state=w.chronicle.strategic_projects
    local certificates=type(state)=="table" and state.certificates
    local c=type(certificates)=="table" and certificates[d.town]
    -- The right must come from this precise completion, not a later course
    -- for a similar school or a lesson aimed at another settlement.
    if not (type(c)=="table" and c.project==d.id and c.family==family and c.actor==d.actor
        and c.region==event.region_id and c.other==d.other and c.destination==d.destination
        and c.partner==d.partner and not c.used) then return end
    for _,q in ipairs(Turn.strategic_offers(w,event.region_id) or {}) do
        if valid(q,event.region_id) and q.available==true and q.family==family and q.cost==0
            and q.town==d.town and q.actor==d.actor and q.other==d.other
            and q.destination==d.destination and q.partner==d.partner then return q end
    end
end
-- An entry opened from the ordinary turn, not an archived/related page.
-- Cache the availability check, not a way to confirm a stale quote.
function M.chapter_target(s,event,recheck)
    if type(event)~="table" then return end
    local level=event.source=="civilization"
        and (event.kind=="school" and 1 or event.kind=="university" and 2)
    local course=event.kind=="strategic_finished" and event.source=="strategy"
    if not (level or course) or s.view~="history" or s.history_event~=event.id
        or s.school_chapter_origin~=event or s.projects_sheet or s.history_visit_kind
        or s.turn_review or s.story_run or s.story_open or not available_context(s) then return end
    local w=s.world
    local c=Turn.status(w)
    if not (c and c.phase=="chapter" and c.event_id==event.id and w.meta.year==event.year) then return end
    local y,z,e,seq=w.meta.year,w.planet.climate.season_index,w.creator.influence,w.chronicle.sequence
    local cache=s.school_project_link
    if not recheck and cache and cache.world==w and cache.slot==s.world_index and cache.event==event
        and cache.year==y and cache.season==z and cache.echo==e and cache.sequence==seq then
        return cache.region,cache.followup
    end
    local region,followup
    if course then
        followup=completed_course_quote(w,event)
        if followup then region=followup.region end
    else
        local proof=Catalog.observation(event)
        if proof and proof.rule_id=="education_institution" and proof.before.institution_level==level-1
            and proof.after.institution_level==level then
            local actor,town=proof.actors[2].id,proof.actors[1].id
            local local_town=settlement(w,town,event.region_id,actor)
            if local_town and local_town.science and local_town.science.institute==level then
                for _,q in ipairs(Turn.strategic_offers(w,event.region_id) or {}) do
                    if valid(q,event.region_id) and paid_school[q.family] and q.available==true
                        and q.town==town and q.actor==actor and q.cost>0 and q.cost<=e then
                        region=event.region_id
                        break
                    end
                end
            end
        end
    end
    local family=followup and followup.family
    s.school_project_link={world=w,slot=s.world_index,event=event,
        year=y,season=z,echo=e,sequence=seq,region=region,followup=family,key=followup and followup.key}
    return region,family,followup
end
local function contract_chapter(w,id,ref)
    local result
    for _,entry in ipairs(w.chronicle.entries) do
        if entry.id==id or entry.ref==ref then
            if result or entry.id~=id or entry.ref~=ref then return end
            result=entry
        end
    end
    return result
end
function M.contract_target(s,event,refresh)
    local d=type(event)=="table" and event.data
    if not (type(d)=="table" and event.source=="strategy" and event.kind=="strategic_finished"
        and d.family=="partnership" and type(d.id)=="string" and type(event.ref)=="string"
        and s.view=="history" and s.history_event==event.id and not s.projects_sheet
        and not s.turn_review and not s.story_run and not s.story_open
        and available_context(s,false,s.history_reading_site==event.id)
        and TurnUI.can_continue_chapter(s)) then return end
    local w=s.world
    if event.year~=w.meta.year then return end
    local y,z,e,seq=w.meta.year,w.planet.climate.season_index,w.creator.influence,w.chronicle.sequence
    local cache=s.contract_project_link
    if not refresh and cache and cache.world==w and cache.slot==s.world_index and cache.event==event
        and cache.year==y and cache.season==z and cache.echo==e and cache.sequence==seq then return cache.target end
    cache={world=w,slot=s.world_index,event=event,year=y,season=z,echo=e,sequence=seq}
    s.contract_project_link=cache
    local proof=contract_chapter(w,event.id,event.ref)==event and ProjectResult.read(event)
    if not proof or proof.exchange_credential~=true then return end
    local origin={slot=s.world_index,seed=w.meta.seed,year=y,season=z,id=event.id,ref=event.ref,
        project=d.id,town=d.town,actor=d.actor,other=d.other,partner=d.partner,
        region=event.region_id,destination=d.destination,filter=s.history_filter,offset=s.history_offset}
    for _,q in ipairs(Turn.passage_offers(w,origin.region)) do
        if type(q.key)=="string" and type(q.stamp)=="string" and (q.kind=="materials" or q.kind=="schools")
            and matching_contract(origin,q) and not q.consent and q.work_possible==true then
            origin.stamp=q.stamp
            cache.target=origin
            return origin
        end
    end
end
-- Only the immediate, validated chapter may offer today's existing project.
function M.alliance_target(s,event,refresh)
    if not (type(event)=="table" and event.kind=="alliance" and event.source=="politics"
        and event.id==s.history_event and not s.projects_sheet and available_context(s)
        and TurnUI.can_continue_chapter(s)) then return end
    local w=s.world
    local y,z,e,seq=w.meta.year,w.planet.climate.season_index,w.creator.influence,w.chronicle.sequence
    local c=s.alliance_project_link
    if not refresh and c and c.world==w and c.slot==s.world_index and c.event==event
        and c.year==y and c.season==z and c.sequence==seq and c.echo==e and c.paused==s.paused then return c.quote end
    local q=AllianceProjects.resolve(w,event,Turn.strategic_offers)
    s.alliance_project_link={world=w,slot=s.world_index,event=event,year=y,season=z,sequence=seq,
        echo=e,paused=s.paused,quote=q,filter=s.history_filter,offset=s.history_offset}
    return q
end
local function return_alliance(s,origin)
    local w=s.world
    if origin.slot~=s.world_index or origin.world.meta.seed~=w.meta.seed or origin.year~=w.meta.year
        or origin.season~=w.planet.climate.season_index or origin.sequence~=w.chronicle.sequence
        or origin.paused~=s.paused then return end
    local status=Turn.status(w)
    local e=status and status.phase=="chapter" and status.event_id==origin.event.id
        and AllianceProjects.chapter(w,origin.event.id,origin.event.ref)
    if not e then return end
    Navigation.show(s,"history")
    s.history_event,s.history_filter,s.history_offset=e.id,origin.filter,origin.offset
    s.alliance_project_link=nil
end
-- Only the current receipt is an entry to today's selectable recipients.
function M.knowledge_target(s,event,refresh)
    local d=type(event)=="table" and event.data
    if not (type(d)=="table" and d.family=="research" and event.kind=="strategic_finished"
        and event.source=="strategy" and event.id==s.history_event and not s.projects_sheet
        and available_context(s) and TurnUI.can_continue_chapter(s)) then return end
    local w=s.world
    local y,z,e,seq=w.meta.year,w.planet.climate.season_index,w.creator.influence,w.chronicle.sequence
    local c=s.knowledge_project_link
    if not refresh and c and c.world==w and c.slot==s.world_index and c.event==event
        and c.year==y and c.season==z and c.sequence==seq and c.echo==e and c.paused==s.paused then return c.target end
    local target=KnowledgeProjects.resolve(w,event,Turn.strategic_offers)
    s.knowledge_project_link={world=w,slot=s.world_index,event=event,year=y,season=z,sequence=seq,
        echo=e,paused=s.paused,target=target,filter=s.history_filter,offset=s.history_offset}
    return target
end
local function return_knowledge(s,origin)
    local w=s.world
    if origin.slot~=s.world_index or origin.world.meta.seed~=w.meta.seed or origin.year~=w.meta.year
        or origin.season~=w.planet.climate.season_index or origin.sequence~=w.chronicle.sequence
        or origin.paused~=s.paused then return end
    local status=Turn.status(w)
    local a=origin.event
    local e=status and status.phase=="chapter" and status.event_id==a.id
        and KnowledgeProjects.chapter(w,a.id,a.ref,a.data.id)
    if not e then return end
    Navigation.show(s,"history")
    s.history_event,s.history_filter,s.history_offset=e.id,origin.filter,origin.offset
    s.knowledge_project_link=nil
end
local function return_contract(s,origin)
    local w=s.world
    if origin.slot~=s.world_index or origin.seed~=w.meta.seed or origin.year~=w.meta.year
        or origin.season~=w.planet.climate.season_index then return end
    local status=Turn.status(w)
    local event=status and status.phase=="chapter" and status.event_id==origin.id
        and contract_chapter(w,origin.id,origin.ref)
    if not event then return end
    Navigation.show(s,"history")
    s.history_event,s.history_filter,s.history_offset=event.id,origin.filter,origin.offset
    s.contract_project_link=nil
end
-- The earlier lesson can point to work today, not claim that it
-- happened then. Both the exact retained receipt and live quote must agree.
function M.lesson_target(s,event,refresh)
    local d=type(event)=="table" and event.data
    if not (type(d)=="table" and event.kind=="strategic_finished" and d.family=="outreach_lesson"
        and s.view=="history" and s.history_event==event.id and not s.projects_sheet
        and not s.turn_review and not s.story_run and not s.story_open
        and available_context(s,false,s.history_reading_site==event.id)) then return end
    local w=s.world
    local y,z,e,seq=w.meta.year,w.planet.climate.season_index,w.creator.influence,w.chronicle.sequence
    local c=s.lesson_project_link
    if not refresh and c and c.world==w and c.slot==s.world_index and c.event==event
        and c.year==y and c.season==z and c.echo==e and c.sequence==seq then return c.quote end
    s.lesson_project_link={world=w,slot=s.world_index,event=event,year=y,season=z,echo=e,sequence=seq}
    local proof=ProjectResult.read(event)
    if not (proof and proof.recipient==d.destination and event.year<=y and d.partner==d.actor) then return end
    local seen
    for _,row in ipairs(w.chronicle.entries) do
        if row.id==event.id or row.ref==event.ref
            or row.kind==event.kind and type(row.data)=="table" and row.data.id==d.id then
            if row~=event or seen then return end
            seen=true
        end
    end
    if not seen then return end
    local quote
    for _,q in ipairs(Turn.strategic_offers(w,d.destination) or {}) do
        if valid(q,d.destination) and actionable_joint(q) and q.cost==0 and q.mentorship==d.id
            and q.region==d.destination and q.destination==event.region_id and q.actor==d.actor
            and q.partner==d.partner and q.town==d.other and q.other==d.town then
            if quote then return end
            quote=q
        end
    end
    s.lesson_project_link.quote=quote
    return quote
end
local function specialty(w,q)
    if type(q.field)~="string" then return end
    local science=EON.Science.summary(w,q.actor)
    for _,field in ipairs(science and science.fields or {}) do
        if field.id==q.field then return field.name end
    end
end
-- Name the last funded project, not the current offer or a new discovery.
local function research_receipt(w,e,region)
    local d=e and e.data
    if not (type(d)=="table" and d.family=="research" and d.stage==e.kind
        and e.region_id==region and type(d.actor)=="string" and e.civilization_id==d.actor
        and type(d.id)=="string" and d.id~="") then return end
    local m=d.measure
    local complete=e.kind=="strategic_finished"
    if not (type(m)=="table" and (complete and m.reason=="completed" or e.kind=="strategic_failed"
        and (m.reason=="deadline" or m.reason=="lost_target"))) then return end
    local name=specialty(w,d)
    return complete and "ИССЛЕДОВАНИЕ ЗАВЕРШЕНО" or "ИССЛЕДОВАНИЕ НЕ ЗАВЕРШЕНО",
        name and ("Тема: "..name..".")
end
-- Local research can be offered earlier than joint Informatics. Explain
-- only a confirmed learner's live link, not every nearby school.
local function information_hint(w,region,items)
    local learner
    for _,row in ipairs(items) do
        local q=row.quote
        if row.flow=="project" and q.available==true and q.family=="research" and q.field=="information" then
            learner=settlement(w,q.town,region,q.actor)
            if learner then break end
        end
    end
    if not learner or not learner.science or learner.science.institute<1 then return end
    local level=Ready.INFORMATION_RESUME_ERA
    local era=EON.Technology.eras()[level+1]
    if not era then return end
    local v
    for _,society in ipairs(w.civilization.societies) do
        if society.id==learner.civilization_id then v=society;break end
    end
    local tech=v and v.technology and v.technology.era
    if not finite(tech) or tech>=level then return end
    local now,partner=w.meta.year
    for _,link in pairs(Turn.strategic_mentorships(w)) do
        if not link.used and type(link.lesson)=="string" and link.lesson~="" and finite(link.year)
            and finite(link.deadline) and link.year<=now and now<link.deadline
            and link.actor==learner.civilization_id and link.learner==learner.id and link.destination==region
            and link.region~=region then
            local teacher=settlement(w,link.teacher,link.region,link.actor)
            if teacher and teacher.science and teacher.science.institute>=1 and teacher.science.focus=="information"
                and (not partner or link.region<partner) then partner=link.region end
        end
    end
    if partner then return ("С регионом %d: для совместной информатики нужна эпоха «%s»."):format(partner,era.name) end
end
local function presentation(w,q)
    local origin=settlement(w,q.town,q.region,q.actor)
    local target=settlement(w,q.other,q.destination,q.partner)
    local field=origin and specialty(w,q)
    local title,tag,site,aim,evidence,list_title,unavailable=q.title,"ПРОЕКТ",nil,nil,nil,nil,nil
    if origin then site="Поселение региона "..q.region end
    if q.family=="research" then
        tag,title="ИССЛЕДОВАНИЕ",field or "Поддержка исследований"
        local science=origin and origin.science
        local institute=science and science.focus==q.field and
            (science.institute==1 and "Научная школа" or science.institute==2 and "Университет")
        if institute then site=institute.." · регион "..q.region end
        if q.available==false and q.unavailable=="research_knowledge_full" then
            unavailable="В поселении уже достигнут предел знаний. Эта работа их не прибавит."
        elseif q.available==false and q.unavailable=="research_information_paused" then
            local era=EON.Technology.eras()[Ready.INFORMATION_RESUME_ERA+1]
            unavailable="Работа по информатике приостановлена до эпохи «"..era.name.."»."
        else
            aim="Если работы по этой теме продолжатся, поселение получит дополнительные знания."
            if institute and field then
                evidence="Завершённое исследование может открыть передачу знаний по этой теме соседям."
            end
        end
    elseif q.family=="dissemination" then
        tag,title="ПЕРЕДАЧА ЗНАНИЙ",field and ("Передать знания: "..field) or "Передать знания"
        local funded=funded_transfer(w,q)
        local sc=origin and origin.science
        local source=sc and (sc.institute==1 and "Школа" or sc.institute==2 and "Университет")
        if source and target and origin~=target then
            site=("%s региона %d → поселение региона %d"):format(source,q.region,q.destination)
            list_title=funded and title or ("%s → регион %d"):format(title,q.destination)
            aim="Общий запас знаний получателя может вырасти, если есть место для новых знаний."
            evidence=funded and ("Исследование %d-го года открыло передачу знаний по этой теме."):format(funded.year)
                or origin.civilization_id==target.civilization_id
                and "Нужны общая граница, разница знаний и запасы материалов у отправителя. Торговый путь не нужен."
                or "Нужны общая граница, разница знаний и подходящие отношения. Торговый путь не нужен."
        else
            aim="Для передачи знаний нужны два подтверждённых соседних поселения."
        end
    elseif q.family=="partnership" then
        tag,title="ТОРГОВЛЯ","Поддержка обмена"
        if origin and target then site="Поселения регионов "..q.region.." и "..q.destination end
        aim="Если состоятся новые поставки, отношения между обществами могут улучшиться."
        local r=q.route
        if origin and target and type(r)=="table" and finite(r.year) and finite(r.amount) and r.amount>0 then
            local forward=r.from==origin.id and r.to==target.id and r.from_region==q.region and r.to_region==q.destination
            local reverse=r.from==target.id and r.to==origin.id and r.from_region==q.destination and r.to_region==q.region
            local goods=r.goods=="food" and "пища" or r.goods=="materials" and "материалы"
            if (forward or reverse) and goods then
                evidence=("Записанная поставка: %s, из %d в %d · год %d"):format(goods,r.from_region,r.to_region,r.year)
            end
        end
    end
    return {title=title,list_title=list_title,tag=tag,site=site,aim=aim,evidence=evidence,
        unavailable=unavailable,local_cost=not unavailable and origin and finite(q.materials) and q.materials>0}
end
local function quote_view(w,q,flow)
    if flow=="project" then
        if School.order(q.family)<4 then
            local origin=settlement(w,q.town,q.region,q.actor)
            local sc=origin and origin.science
            local institute=sc and (sc.institute==1 and "Научная школа" or sc.institute==2 and "Университет")
            local offer=School.describe(q,origin,institute,settlement(w,q.other,q.destination,q.partner),
                q.family=="joint_research" and origin and specialty(w,q) or nil)
            if offer then return offer end
        end
        return presentation(w,q)
    end
    return Passage.describe(q,flow,settlement(w,q.town,q.region,q.actor),
        settlement(w,q.other,q.destination,q.partner),specialty(w,q))
end
local function scene(s,g,u,height)
    u.box(s,g.width*.5,g.height*.5,g.width,g.height,vmath.vector4(.012,.026,.046,.83))
    local hit=u.box(s,g.width*.5,g.height*.5,g.width,g.height,vmath.vector4(0,0,0,0))
    s.buttons[#s.buttons+1]={node=hit,action="projects_block"}
    local w=math.min(620,g.width-2*g.margin)
    local h=math.min(height,g.height-42)
    local x,y=g.width*.5,g.height*.5
    u.box(s,x,y,w+4,h+4,u.colors.accent_dark)
    u.box(s,x,y,w,h,u.colors.panel)
    u.box(s,x,y+h*.5-2,w-16,2,u.colors.selected)
    return x,y+h*.5,y-h*.5,w
end
-- Keep the footer clear even if all four real knowledge fields can be
-- offered alongside materials. A generated quote is not a fixed two-item list.
local function choice_page(card,requested)
    local height=444-115-#card.rows*50-(card.note and 31 or 0)
    local limit=math.max(1,math.min(3,math.floor(height/52)))
    local pages=math.max(1,math.ceil(#card.nexts/limit))
    local page=math.max(1,math.min(pages,requested or 1))
    return page,pages,(page-1)*limit+1,math.min(page*limit,#card.nexts)
end
local function current_choice_page(s,p,card)
    local year,season=s.world.meta.year,s.world.planet.climate.season_index
    if p.choice_card_year~=year or p.choice_card_season~=season then
        p.choice_card_page,p.choice_card_year,p.choice_card_season=1,year,season
    end
    return choice_page(card,p.choice_card_page)
end
function M.draw(s,g,u)
    s.projects_entry,s.projects_locator,s.founding_course_entry=nil,nil,nil
    if not eligible(s) then
        s.projects_sheet,s.projects_preview=nil,nil
        -- A different page or map layer merely hides the locator. Leaving
        -- an ordinary snapshot guarded (pending or unsaved) invalidates it.
        if s.view=="map" and s.layer=="biome" then s.project_marks,s.founding_course_cache=nil,nil end
        return
    end
    local p=current(s)
    if not p then s.projects_sheet=nil else p.partner_link,p.discovery_link=nil,nil end
    local items,active,last,right,preparation,school=visible_state(s,p)
    if not p then
        local local_entry=#items>0 or active or last or right or preparation or school
        local sites=plan_sites(s,u.clock)
        local target=next_site(s,sites)
        local course=s.pixel_paint and s.pixel_paint.cam.mode=="orbit" and FoundingCourse.at(s)
        -- This can replace a generic jump to the same teacher, never a
        -- locator for another active project. The ordinary list is unchanged.
        if course and target and target~=course.region then course=nil end
        local width=g.side_width-12
        local left=g.side_left+6
        if local_entry then
            local w=(course or target) and math.floor(width*.42) or width
            local joint,transfer=false,false
            for _,item in ipairs(items) do
                if item.flow=="project" and actionable_joint(item.quote) then joint=true end
                if item.funded then transfer=true end
                if joint and transfer then break end
            end
            s.projects_entry={world=s.world,slot=s.world_index,region=s.selected_region}
            local caption=joint and w>=175 and "СОВМЕСТНАЯ РАБОТА" or joint and "ПРОЕКТЫ  •"
                or transfer and w>=145 and "ПЕРЕДАЧА ЗНАНИЙ" or transfer and "ЗНАНИЯ  •" or "ПРОЕКТЫ"
            u.button(s,left+w*.5,36,w,32,caption,"projects_open",joint or transfer)
            left,width=left+w+5,width-w-5
        end
        if course then
            s.founding_course_entry={world=s.world,slot=s.world_index,region=s.selected_region,key=course.key,stamp=course.stamp}
            local label=width>=193 and "КУРС ИЗ РЕГИОНА "..course.region or "КУРС ИЗ "..course.region
            u.button(s,left+width*.5,36,width,32,label,"projects_founding_course",true)
        elseif target then
            s.projects_locator={sites=sites,origin=s.selected_region,target=target}
            local label
            if sites.running[target] then
                label=(not local_entry or width>=127) and "НАЙТИ РАБОТЫ" or "К РАБОТАМ"
            else
                label=(not local_entry or width>=127) and "НАЙТИ ПРОЕКТЫ" or "НАЙТИ"
            end
            u.button(s,left+width*.5,36,width,32,label,"projects_find",false)
        end
        return
    end
    local c=u.colors
    local echo="ЭХО: "..number(s.world.creator.influence).."   ·   ВРЕМЯ СТОИТ"
    local function close(x,y,w)
        u.button(s,x,y,w,34,p.paid_return and "К ЛИЧНОМУ ДЕЛУ" or p.house_return and "К РОДУ"
            or (p.contract_origin or p.alliance_origin or p.knowledge_origin) and "К ЗАПИСИ" or "ЗАКРЫТЬ","projects_close",false)
    end
    if PairView.draw(s,p,g,u,scene,text,number) then return end
    if DutyPanel.draw(s,p,g,u,Turn,scene,text,number,
        p.duty_mode=="appoint" and p.quote and quote_view(s.world,p.quote,p.flow) or nil) then return end
    local cards=not (p.house_choices or p.contract_origin or p.alliance_origin or p.knowledge_origin or p.paid_return or p.house_return)
        and s.projects_preview and s.projects_preview.choice_cards
    local card=cards and cards[p.choice_card_index or 1]
    if p.choice_card_open and card then
        local page,pages,first,last=current_choice_page(s,p,card)
        p.choice_card_page=page
        local x,top,bottom,w=scene(s,g,u,math.min(444,115+#card.rows*50+math.max(0,last-first+1)*52+(card.note and 31 or 0)))
        u.text(s,x,top-23,"ПОСЛЕДСТВИЯ МОЕГО ВЫБОРА   /   РЕГИОН "..p.region,.55,c.selected)
        u.text(s,x,top-45,card.label.." · время стоит",.46,c.muted)
        local y=top-76
        for _,r in ipairs(card.rows) do
            u.text(s,x,y,r.heading,.45,c.accent)
            text(s,u,x,y-19,w-54,r.body,.50,c.text)
            y=y-50
        end
        if card.note then text(s,u,x,y,w-52,card.note,.48,c.muted);y=y-31 end
        for i=first,last do
            local q=card.nexts[i]
            u.button(s,x,y,math.min(w-48,474),29,q.heading,"projects_choice_next_"..i,false)
            text(s,u,x,y-24,w-54,q.body,.43,c.muted)
            y=y-52
        end
        if #cards>1 and pages>1 then
            local wing=math.min(180,(w-54)/3)
            u.button(s,x-wing-6,bottom+23,wing,32,"К СПИСКУ","projects_list",false)
            u.button(s,x,bottom+23,wing,32,"ВАРИАНТЫ · "..page.."/"..pages,"projects_choice_page",false)
            u.button(s,x+wing+6,bottom+23,wing,32,"ЕЩЁ ИТОГ · "..(p.choice_card_index or 1).."/"..#cards,"projects_choice_other",false)
        elseif #cards>1 then
            u.button(s,x-106,bottom+23,194,32,"К СПИСКУ","projects_list",false)
            u.button(s,x+106,bottom+23,194,32,"ЕЩЁ ИТОГ · "..(p.choice_card_index or 1).."/"..#cards,"projects_choice_other",false)
        elseif pages>1 then
            u.button(s,x-108,bottom+23,204,32,"ВАРИАНТЫ · "..page.."/"..pages,"projects_choice_page",false)
            u.button(s,x+108,bottom+23,204,32,"К СПИСКУ","projects_list",false)
        else
            u.button(s,x,bottom+23,204,32,"К СПИСКУ","projects_list",false)
        end
        return
    elseif p.choice_card_open then p.choice_card_open,p.choice_card_page,p.choice_card_index=nil,nil,nil end
    if p.active_page then
        local pages=active and math.ceil(#active/3) or 1
        local page=math.min(p.active_page,pages)
        local first,last_at=(page-1)*3+1,math.min(page*3,active and #active or 0)
        local x,top,bottom,w=scene(s,g,u,126+math.max(1,last_at-first+1)*62)
        u.text(s,x,top-23,"ТЕКУЩИЕ РАБОТЫ   /   РЕГИОН "..p.region,.59,c.selected)
        u.text(s,x,top-49,echo,.44,c.muted)
        if last_at<first then
            u.text(s,x,top-81,"В РЕГИОНЕ БОЛЬШЕ НЕТ ДЕЙСТВУЮЩИХ РАБОТ",.46,c.muted)
        end
        for i=first,last_at do
            local job=active[i]
            local y=top-97-(i-first)*62
            u.box(s,x,y,w-38,53,c.panel_alt)
            u.box(s,x,y+26,w-40,1.4,c.border)
            local title=quote_view(s.world,job,"project").title or "Проект"
            if job.other then title=title.." · регион "..job.destination end
            text(s,u,x,y+9,w-88,title,.58,c.text)
            u.text(s,x,y-13,("ЭТАПЫ %d/%d   ·   СРОК: %d-Й ГОД"):format(job.completed or 0,job.work,job.deadline),.44,c.muted)
        end
        if pages>1 then
            u.button(s,x-176,bottom+26,140,34,"К СПИСКУ","projects_list",false)
            u.button(s,x,bottom+26,176,34,"ЕЩЁ РАБОТЫ  ·  "..page.."/"..pages,"projects_active_next",false)
            close(x+176,bottom+26,140)
        else
            u.button(s,x-91,bottom+26,168,34,"К СПИСКУ","projects_list",false)
            close(x+91,bottom+26,168)
        end
        return
    end
    if p.result then
        local x,top,bottom,w=scene(s,g,u,213)
        local e=p.result
        local work=signed_work(p,items)
        local stage,note=Passage.receipt(e,work)
        local m=e.data and e.data.measure
        local duty=m and m.house_duty
        local named=type(duty)=="table" and type(duty.person)=="string" and type(duty.person_name)=="string"
            and type(duty.house)=="string" and type(duty.house_name)=="string"
        local role=DutyPanel.receipt_target(s,p,Turn)
        p.duty_receipt_drawn=role
        if named then
            stage,note="ПОРУЧЕНИЕ СОХРАНЕНО",duty.person_name.." · род «"..duty.house_name.."». Работы ещё не выполнены."
            if role then note=note.."\nПередача доступна сейчас. Срок работ: до "..role.deadline.." г." end
        end
        u.text(s,x,top-23,(stage or "ПОДДЕРЖКА СОХРАНЕНА").."   /   РЕГИОН "..p.region,.55,c.selected)
        text(s,u,x,top-57,w-48,p.result_title or "ПРОЕКТ",.66,c.text)
        local fee=m and finite(m.echo) and (m.echo>0 and "   ·   СПИСАНО: "..number(m.echo).." ЭХО"
            or "   ·   ЭХО НЕ РАСХОДУЕТСЯ") or ""
        u.text(s,x,top-94,"ГОД "..e.year..fee,.49,c.text)
        text(s,u,x,top-124,w-48,(named and note) or p.result_note or note or (stage and "Решение сохранено. Время не изменилось."
            or "Работы могут начаться в следующих ходах."),.51,c.muted)
        if role or work and work.available==true then
            local wing=math.min(108,(w-54)*.23)
            local body=math.min(250,w-2*wing-58)
            u.button(s,x-w*.5+18+wing*.5,bottom+26,wing,34,"К СПИСКУ","projects_list",false)
            u.button(s,x,bottom+26,body,37,role and "К ПОРУЧЕНИЮ" or "К НАЗНАЧЕНИЮ",
                role and "projects_duty_receipt" or "projects_signed_work",true)
            close(x+w*.5-18-wing*.5,bottom+26,wing)
        else
            u.button(s,x-91,bottom+26,168,34,"К СПИСКУ","projects_list",false)
            close(x+91,bottom+26,168)
        end
        return
    end
    if p.quote then
        local q=p.quote
        local flow=p.flow
        local offer=quote_view(s.world,q,flow)
        local live
        for _,v in ipairs(items) do
            if v.flow==flow and v.quote.key==q.key and v.quote.stamp==q.stamp then live=v.quote;break end
        end
        local can=live and (flow=="project" and live.available==true and s.world.creator.influence>=live.cost
            or flow~="project" and Passage.available(flow,live))
        local named=can and flow=="project" and DutyPanel.choices(s,p,live,Turn)[1]
        local x,top,bottom,w=scene(s,g,u,named and 362 or 316)
        local inner=w-36
        u.text(s,x,top-21,offer.tag.."   /   РЕГИОН "..p.region,.48,c.selected)
        text(s,u,x,top-49,w-48,offer.title,.71,c.text)
        u.text(s,x,top-73,echo,.42,c.muted)
        u.box(s,x,top-161,inner,148,c.panel_alt)
        u.box(s,x,top-87,inner-2,1.3,c.border)
        local y=top-108
        if offer.site then text(s,u,x,y,inner-24,offer.site,.53,c.accent);y=y-28 end
        if offer.aim then text(s,u,x,y,inner-28,offer.aim,.52,c.text);y=y-28 end
        if offer.evidence then text(s,u,x,y,inner-28,offer.evidence,.43,c.muted);y=y-20 end
        if offer.funding or offer.local_cost then
            text(s,u,x,y,inner-26,offer.funding or "Материалы для работ берутся из местного запаса.",.46,c.muted)
        end
        if flow=="project" then
            if finite(q.years) then
                u.text(s,x-inner*.23,top-219,"СРОК   "..number(q.years).." Г.",.46,c.selected)
            end
            if finite(q.work) then
                u.text(s,x+inner*.23,top-219,"РАБОТ   "..number(q.work),.46,c.selected)
            end
        elseif #offer.rows>0 then
            u.text(s,x,top-219,table.concat(offer.rows,"   ·   "),.45,c.selected)
        end
        if can and flow=="project" and w>=490 then
            local dest=partner_site(s,live)
            if dest then
                p.partner_link={key=q.key,stamp=q.stamp,region=dest}
                u.button(s,x+inner*.5-68,top-23,128,26,"К НАСТАВНИКУ","projects_mentor_map",false)
            end
        end
        if named and PairView.allowed(p) then
            u.button(s,x+inner*.5-70,top-22,140,26,"СРАВНИТЬ РОДЫ","projects_pair_open",false)
        end
        if named then
            u.button(s,x,bottom+104,math.min(w-54,258),34,"НАЗНАЧИТЬ ИЗ РОДА","projects_duty_choose",false)
        end
        local note=can and (offer.note or "Расход Эха разовый. Успех не гарантирован.")
            or (q.plan and offer.note or (flow=="passage_act" and (Passage.work_limit(q) or "Пока нет нужных запасов или условий.")
                or offer.unavailable or (flow=="project" and Passage.retool_supply_hint(s.world,live,items))
                or "Сейчас действие недоступно."))
        text(s,u,x,bottom+60,w-48,p.error or note,.49,
            can and not (p.error or offer.warning) and c.muted or c.disaster)
        local back_w,close_w=math.min(112,(w-54)*.23),math.min(110,(w-54)*.23)
        local inner_left,inner_right=x-inner*.5,x+inner*.5
        u.button(s,inner_left+back_w*.5,bottom+27,back_w,34,"К СПИСКУ","projects_list",false)
        close(inner_right-close_w*.5,bottom+27,close_w)
        if can then
            local width=math.min(266,inner-back_w-close_w-20)
            local label=named and ("ОСТАВИТЬ ОБЩИНЕ · "..(live.cost>0 and number(live.cost).." ЭХО" or "БЕЗ ЭХА"))
                or offer.button or "ПОДДЕРЖАТЬ · "..number(live.cost).." ЭХО"
            u.button(s,x+(back_w-close_w)*.5,bottom+27,width,37,label,"projects_confirm",true)
        end
        return
    end
    -- A stable rendered snapshot, never an index into a newly ordered offer list.
    p.visible={}
    local pages=math.max(1,math.ceil(#items/2))
    local page=math.min(p.page,pages)
    local visible=math.max(0,math.min(2,#items-2*(page-1)))
    local research_stage,research_theme=research_receipt(s.world,last,p.region)
    local outcome=research_theme or last and (School.outcome(last,items) or Passage.outcome(last,specialty(s.world,{
        actor=last.civilization_id,field=last.data and last.data.field
    })))
    local hint
    if not (p.house_choices or p.contract_origin or p.knowledge_origin) then
        local cache=s.projects_preview
        if cache.information_hint==nil then cache.information_hint=information_hint(s.world,p.region,items) or false end
        hint=cache.information_hint
    end
    local h=128+math.max(1,visible)*63+(active and (#active>1 and 33 or 27) or 0)+(last and 25 or 0)
        +(right and 27 or 0)+(preparation and 25 or 0)+(outcome and 24 or 0)
    local duties=not (p.house_choices or p.knowledge_origin) and DutyPanel.rows(s,p,Turn) or {}
    local chapter,opened
    if not (school or p.house_choices or p.contract_origin or p.alliance_origin or p.knowledge_origin or p.paid_return or p.house_return)
        and outcome and s.paused and s.pixel_paint and s.pixel_paint.cam.mode=="orbit" then
        chapter,opened=discovery(s.world,p.region,last)
    end
    if chapter and opened and h+32+(hint and 24 or 0)+(duties[1] and 34 or 0)<=g.height-42 then h=h+32
    else chapter,opened=nil,nil end
    if hint then h=h+24 end
    if school then h=h+129 end
    if duties[1] then h=h+34 end
    local x,top,bottom,w=scene(s,g,u,h)
    u.text(s,x,top-23,(p.house_course and "РОД И ПОСЕЛЕНИЕ" or p.house_choices and "ПОРУЧЕНИЯ РОДУ"
        or p.contract_origin and "ДОГОВОРЫ" or p.knowledge_origin and "ПЕРЕДАЧА ЗНАНИЙ" or "ПРОЕКТЫ").."   /   РЕГИОН "..p.region,.62,c.selected)
    u.text(s,x,top-49,echo,.44,c.muted)
    if card and w>=490 then
        u.button(s,x+w*.5-110,top-49,198,26,"МОЙ ВЫБОР • ИТОГ","projects_choice_card",false)
    end
    local y=top-93
    if school then
        u.text(s,x,y,"УСЛОВИЯ ДЛЯ ПЕРВОЙ ШКОЛЫ",.54,c.accent)
        y=y-22
        local function row(label,value,need,format)
            local met=value>=need
            text(s,u,x,y,w-48,label..": "..format(value).." / "..format(need)..
                (met and "  ·  ДОСТАТОЧНО" or "  ·  НЕ ХВАТАЕТ"),.48,met and c.text or c.muted)
            y=y-20
        end
        local function pct(n) return number(n*100).."%" end
        row("Уровень развития",school.tech,school.min_tech,number)
        row("Жители",school.population,school.min_population,number)
        row("Грамотность",school.literacy,school.min_literacy,pct)
        row("Обеспеченность пищей",school.security,school.min_security,pct)
        row("Местные материалы",school.materials,school.min_materials,number)
        text(s,u,x,y-4,w-48,"Школу открывает само поселение, когда выполнит условия.",.48,c.accent)
        y=y-44
    elseif #items==0 then
        u.text(s,x,y,p.house_choices and "УСЛОВИЯ ИЗМЕНИЛИСЬ" or "В ЭТОМ РЕГИОНЕ НЕТ НОВЫХ ПРЕДЛОЖЕНИЙ",.49,c.muted)
        y=y-37
    end
    for i=1,visible do
        local item=items[(page-1)*2+i]
        local q,flow=item.quote,item.flow
        local offer=quote_view(s.world,q,flow)
        local available=flow=="project" and q.available or Passage.available(flow,q)
        local hit=u.box(s,x,y,w-38,53,c.panel_alt)
        s.buttons[#s.buttons+1]={node=hit,action="projects_pick_"..i}
        u.box(s,x,y+26,w-40,1.4,available and c.accent or c.border)
        local title=q.command=="close" and q.title or offer.list_title or offer.title
        if p.contract_origin and flow=="passage_sign" and q.kind=="schools" then
            local field=specialty(s.world,q)
            if field then title="Обучение: "..field end
        end
        if p.house_choices and q.family=="partnership" then title=title.." · регион "..q.destination end
        if p.house_course then
            title=(q.key==p.house_course and "Общинное обучение: " or "Дело рода: ")..title
        end
        text(s,u,x,y+9,w-88,title,.58,c.text)
        local caption=item.funded and ("РЕГИОН "..q.destination.."   ·   "..number(q.cost).." ЭХО")
            or flow=="project" and actionable_joint(q) and ("С НАСТАВНИКОМ ИЗ РЕГИОНА "..q.destination)
            or flow=="project" and (School.is_followup(q.family)
            and "РАБОТЫ ИЗ МЕСТНЫХ ЗАПАСОВ" or number(q.cost).." ЭХО")
            or flow=="passage_sign" and (q.consent and "ЗАПРОС ДОГОВОРА" or "ДОГОВОР БЕЗ ОПЛАТЫ")
            or q.command=="use" and (q.plan and "РАБОТА УЖЕ НАЗНАЧЕНА" or "НАЗНАЧЕНИЕ БЕЗ ОПЛАТЫ")
            or "ДЕЙСТВУЮЩИЙ ДОГОВОР"
        if p.house_choices then
            local limit=q.family=="workshop_retool" and "ДО " or ""
            caption=number(q.cost).." ЭХО · "..limit..number(q.materials).." МАТ. ЗА ЭТАП"
            if p.house_course then
                local echo=q.cost>0 and (number(q.cost).." ЭХО СРАЗУ") or "БЕЗ ЭХА"
                caption=echo.." · "..limit..number(q.materials).." МАТ./ЭТАП"
            end
        end
        if flow=="passage_act" and Passage.blocked_work(flow,q) then
            caption="РАБОТА ПОКА НЕДОСТУПНА · ПРИЧИНА ›"
        else
            caption=caption..(available and "   ·   ПОДРОБНЕЕ ›" or "   ·   НЕДОСТУПНО")
        end
        u.text(s,x,y-13,caption,.44,c.muted)
        p.visible[i]=item
        y=y-63
    end
    if visible>0 then y=y+22 end
    if active and #active>1 then
        u.button(s,x,y,math.min(w-50,292),30,"В РАБОТЕ  ·  "..#active,"projects_active_open",false)
        y=y-33
    elseif active then
        local job=active[1]
        local progress="   ·   РАБОТЫ "..number(job.completed or 0).."/"..number(job.work)
        text(s,u,x,y,w-48,"В РАБОТЕ: "..(quote_view(s.world,job,"project").title or "ПРОЕКТ")..progress,.48,c.accent)
        y=y-27
    end
    if duties[1] then
        u.button(s,x,y,math.min(w-50,292),30,"ПОРУЧЕНИЯ РОДАМ  ·  "..#duties,"projects_duty_open",false)
        y=y-34
    end
    if preparation then
        text(s,u,x,y,w-48,preparation,.48,c.accent)
        y=y-25
    end
    if right then
        local kind=right.mode=="materials" and "ПОСТАВКИ" or "УНИВЕРСИТЕТ"
        local plan=right.planned and ("   ·   РАБОТА НА "..right.planned.." ГОД") or ""
        text(s,u,x,y,w-48,kind.."   ·   ПРАВО ДО "..right.until_year.." ГОДА"..plan,.47,c.accent)
        y=y-27
    end
    if hint then
        text(s,u,x,y,w-48,hint,.49,c.muted)
        y=y-24
    end
    if last then
        local label=research_stage or ("ПОСЛЕДНЯЯ ЗАПИСЬ: "..(stages[last.kind] or Passage.label(last.kind)))
        text(s,u,x,y,w-48,label.."   ·   ГОД "..last.year,.44,c.muted)
        if outcome then text(s,u,x,y-24,w-48,outcome,.49,c.text) end
        if opened and y-71>=bottom+44 then
            u.button(s,x,y-56,186,28,"ОТКРЫТЬ ИТОГ","projects_discovery",false)
            p.discovery_link=discovery_snapshot(s,p,last,chapter,opened,page)
        end
    end
    if pages>1 then
        u.button(s,x-116,bottom+26,206,34,"ЕЩЁ ПРОЕКТЫ  ·  "..page.."/"..pages,"projects_next",false)
        close(x+116,bottom+26,172)
    else
        close(x,bottom+26,196)
    end
end
local function probe(s,what,id)
    if s.android_probe then
        local w=s.world
        print(("EON PROJECT UI %s seed=%s region=%s year=%d season=%d echo=%s id=%s"):format(
            what,w.meta.seed,s.selected_region,w.meta.year,w.planet.climate.season_index,w.creator.influence,tostring(id)))
    end
end
local function open(s)
    s.projects_preview=nil
    s.projects_sheet={world=s.world,slot=s.world_index,region=s.selected_region,page=1}
    if s.pixel_paint then s.pixel_paint.cam.drag=nil end
    probe(s,"OPEN")
end
function M.discovery_return(s)
    local a=s.project_discovery_return
    if not (a and M.discovery_back_at(s,a.opened)) then return end
    s.projects_preview=nil
    local items,_,last=state(s)
    local c,o=discovery(s.world,a.region,last)
    if not (last and last.ref==a.raw_ref and c==a.chapter and o==a.opened
        and a.page>=1 and a.page<=math.max(1,math.ceil(#items/2))) then return end
    Navigation.show(s,"map")
    s.project_discovery_return,s.history_reading_site,s.history_event=nil,nil,nil
    open(s)
    s.projects_sheet.page=a.page
    s.scene_dirty=true
    return o
end
-- Only existing offers for this exact, still inhabited founding settlement.
-- A course enables later municipal work; it is not itself a house duty.
function M.house_target(s,line,refresh)
    local f=line and line.founding
    if not (s.view=="history" and s.figure_line and type(f)=="table" and f.version==1
        and not line.untraced and not s.figure_origin and not s.figure_actor_event and not s.figure_tree
        and not s.figure_episode and not s.figure_context and not s.figure_personal_duties
        and not s.figure_epoch_gallery and available_context(s,true)) then return end
    local w=s.world
    local r,y,z=f.region_id,w.meta.year,w.planet.climate.season_index
    local seq,echo=w.chronicle.sequence,w.creator.influence
    local c=s.house_project_target
    if not refresh and c and c.world==w and c.line==line and c.slot==s.world_index
        and c.year==y and c.season==z and c.sequence==seq and c.echo==echo then return c.target end
    local target
    if r and f.settlement_id==line.settlement_id and f.society_id==line.society_id
        and settlement(w,line.settlement_id,r,line.society_id) then
        for _,d in ipairs(Turn.house_duties(w,r) or {}) do
            if d.house==line.id and d.town==line.settlement_id then
                target={region=r,duty=d.id,label="ДЕЙСТВУЮЩЕЕ ПОРУЧЕНИЕ"}
                break
            end
        end
        if not target then
            local ready,course={},nil
            for _,q in ipairs(Turn.strategic_offers(w,r) or {}) do
                if valid(q,r) and q.available==true and q.town==line.settlement_id and q.actor==line.society_id then
                    if q.family=="workshop_program" then course=q
                    elseif q.family=="workshop_retool" or q.family=="partnership" then
                        for _,person in ipairs(Turn.house_duty_candidates(w,q) or {}) do
                            if person.house_id==line.id then ready[#ready+1]=q;break end
                        end
                    end
                end
            end
            local chosen=ready[1] or course
            if #ready>1 or (#ready>0 and course) then
                local choices={}
                for _,q in ipairs(ready) do choices[q.key]=q.stamp end
                if course then choices[course.key]=course.stamp end
                target={region=r,choices=choices,course=course and course.key,
                    label=course and ("ПРОЕКТЫ · "..(#ready+1)) or ("ВЫБРАТЬ ПОРУЧЕНИЕ · "..#ready)}
            elseif chosen then
                target={region=r,quote=chosen,label=ready[1] and "НАЗНАЧИТЬ ПОРУЧЕНИЕ" or "ПОДГОТОВИТЬ МАСТЕРСКУЮ"}
            end
        end
    end
    s.house_project_target={world=w,line=line,slot=s.world_index,year=y,season=z,
        sequence=seq,echo=echo,target=target}
    return target
end

function M.open_house(s,v,enter)
    local c=s.house_project_target
    if not (c and c.world==s.world and c.slot==s.world_index and c.line==v.line and c.target
        and type(enter)=="function") then return false end
    local drawn=c.target
    local target=M.house_target(s,v.line,true)
    if not target or target.region~=drawn.region or target.duty~=drawn.duty or target.course~=drawn.course
        or (target.quote and target.quote.key)~=(drawn.quote and drawn.quote.key)
        or (target.quote and target.quote.stamp)~=(drawn.quote and drawn.quote.stamp) then return false end
    if drawn.choices or target.choices then
        if not (drawn.choices and target.choices) then return false end
        for k,stamp in pairs(drawn.choices) do if target.choices[k]~=stamp then return false end end
        for k in pairs(target.choices) do if not drawn.choices[k] then return false end end
    end
    local origin={slot=s.world_index,seed=s.world.meta.seed,line=v.line.id,person=v.person.id,
        line_index=v.line_index,person_index=v.person_index}
    enter(s,target.region)
    if not eligible(s) then return false end
    open(s)
    local p=s.projects_sheet
    p.house_return=origin
    if target.duty then p.duty_mode,p.duty_id="detail",target.duty
    elseif target.choices then p.house_choices,p.house_course=target.choices,target.course
    else p.quote,p.flow=target.quote,"project" end
    probe(s,"HOUSE",target.duty or (target.quote and target.quote.key) or "choices")
    s.scene_dirty=true
    return true
end
-- Only the current, already-paid stop can open its still-active mandate.
-- A receipt names the past worker, not necessarily today's responsible person.
function M.paid_target(s,e)
    local w=s.world
    local work=House.evidence(e)
    if not (work and work.remaining>0 and w and e.id==s.history_event and e.year==w.meta.year
        and available_context(s) and TurnUI.can_continue_chapter(s)) then return end
    for _,d in ipairs(Turn.house_duties(w,e.region_id) or {}) do
        if d.id==work.project and d.house==work.house and d.town==work.town
            and d.region==e.region_id and d.family==e.data.family and d.completed==work.stage
            and d.work-d.completed==work.remaining and d.terms and d.terms.destination==e.data.destination then
            return {region=e.region_id,duty=d.id}
        end
    end
end
function M.open_paid(s,e,enter)
    local a=s.history_paid_origin
    local target=a and a.world==s.world and a.slot==s.world_index and e and a.id==e.id
        and M.paid_target(s,e)
    if not target or type(enter)~="function" then return false end
    local origin={slot=a.slot,id=a.id,seed=s.world.meta.seed,year=s.world.meta.year,
        season=s.world.planet.climate.season_index}
    enter(s,target.region)
    if not eligible(s) then return false end
    open(s)
    local p=s.projects_sheet
    p.paid_return=origin
    p.duty_mode,p.duty_id="detail",target.duty
    probe(s,"PAID DUTY",target.duty)
    s.scene_dirty=true
    return true
end
function M.open_contract(s,event,enter)
    local cache=s.contract_project_link
    local drawn=cache and cache.world==s.world and cache.slot==s.world_index and cache.event==event and cache.target
    if not drawn or type(enter)~="function" then return false end
    local target=M.contract_target(s,event,true)
    if not target or target.stamp~=drawn.stamp then return false end
    s.history_reading_site=nil
    enter(s,target.region)
    if not eligible(s) then return false end
    open(s)
    s.projects_sheet.contract_origin=target
    probe(s,"CONTRACT CHOICES",target.project)
    s.scene_dirty=true
    return true
end
function M.open_alliance(s,event,focus)
    local drawn=s.alliance_project_link
    if not (drawn and drawn.quote and drawn.world==s.world and drawn.slot==s.world_index
        and drawn.event==event and type(focus)=="function") then return false end
    local q=M.alliance_target(s,event,true)
    local verified=s.alliance_project_link
    if not (q and q.key==drawn.quote.key and q.stamp==drawn.quote.stamp
        and verified.year==drawn.year and verified.season==drawn.season and verified.sequence==drawn.sequence
        and verified.paused==drawn.paused and verified.echo==drawn.echo) then return false end
    local region=s.world.planet.map.regions[q.region]
    if not (region and region.id==q.region and available_context(s)) then return false end
    -- All rejection paths are above this line. The visual focus callback
    -- runs only after a normal project sheet exists, and cannot veto it.
    Navigation.show(s,"map")
    if s.map_layers then s.map_layers.map="biome" end
    s.layer,s.selected_region,s.region_species_pinned="biome",q.region,false
    s.school_chapter_origin,s.school_project_link=nil,nil
    open(s)
    local p=s.projects_sheet
    p.alliance_origin,p.quote,p.flow=verified,q,"project"
    focus(s,q.region)
    probe(s,"ALLIANCE EXCHANGE",q.key)
    s.scene_dirty=true
    return true
end
function M.open_knowledge(s,event,focus)
    local drawn=s.knowledge_project_link
    if not (drawn and drawn.target and drawn.world==s.world and drawn.slot==s.world_index
        and drawn.event==event and type(focus)=="function") then return false end
    local target=M.knowledge_target(s,event,true)
    local verified=s.knowledge_project_link
    if not (KnowledgeProjects.same(drawn.target,target)
        and verified.year==drawn.year and verified.season==drawn.season and verified.sequence==drawn.sequence
        and verified.paused==drawn.paused and verified.echo==drawn.echo) then return false end
    local region=s.world.planet.map.regions[target.region]
    if not (region and region.id==target.region and available_context(s)) then return false end
    Navigation.show(s,"map")
    if s.map_layers then s.map_layers.map="biome" end
    s.layer,s.selected_region,s.region_species_pinned="biome",target.region,false
    s.school_chapter_origin,s.school_project_link=nil,nil
    open(s)
    s.projects_sheet.knowledge_origin=verified -- no recipient selected
    focus(s,target.region)
    probe(s,"KNOWLEDGE CHOICES",event.id)
    s.scene_dirty=true
    return true
end
function M.open_school(s,event,enter)
    local drawn=s.school_project_link
    if not (drawn and drawn.region and drawn.world==s.world and drawn.slot==s.world_index
        and drawn.event==event and type(enter)=="function") then return false end
    local r,family,quote=M.chapter_target(s,event,true)
    if not r or r~=drawn.region or family~=drawn.followup or (quote and quote.key)~=drawn.key then return false end
    enter(s,r)
    open(s)
    -- Read the now-available work immediately; the usual confirmation
    -- button remains the only way to assign it.
    if quote then s.projects_sheet.quote,s.projects_sheet.flow=quote,"project" end
    if s.android_probe then
        print(("EON SCHOOL PROJECT NAV chapter=%d year=%d region=%d"):format(event.id,event.year,r))
    end
    s.scene_dirty=true
    return true
end
function M.open_lesson(s,event,enter)
    local drawn=s.lesson_project_link
    if not (drawn and drawn.quote and drawn.world==s.world and drawn.slot==s.world_index
        and drawn.event==event and type(enter)=="function") then return false end
    local q=M.lesson_target(s,event,true)
    if not q or q.key~=drawn.quote.key or q.stamp~=drawn.quote.stamp then return false end
    -- A map visit is still an archived read. Leave it only when the
    -- player explicitly opens the newly revalidated live project.
    local reading=s.history_reading_site
    s.history_reading_site=nil
    enter(s,q.region)
    if not eligible(s) then s.history_reading_site=reading;return false end
    open(s)
    s.projects_sheet.quote,s.projects_sheet.flow=q,"project"
    probe(s,"LESSON JOINT",q.key)
    s.scene_dirty=true
    return true
end
local function accepted(s,p,previous,w)
    local job=s.pixel_job
    if job and job.world==previous then job.world=w end
    s.world,p.world=w,w
    s.projects_preview,p.duty_cache,p.house_choices,p.house_course=nil,nil,nil,nil
    s.rng=EON.RNG.for_biosphere(w)
    if s.archive_previews then s.archive_previews[p.slot]=nil end
end
local function guarded_save(s,p,persist)
    return function(w)
        if current(s)~=p or s.save_blocked then return false,"save_blocked" end
        return persist(w,p.slot)
    end
end
function M.action(s,action,persist,focus,return_house,return_paid,open_discovery)
    local p=current(s)
    if not p then s.projects_sheet=nil end
    if not p and not action:match("^projects_") then
        s.projects_preview=nil
        return false
    end
    if action=="projects_find" and not p then
        local a=s.projects_locator
        if a and a.origin==s.selected_region and type(focus)=="function" and eligible(s) then
            local sites=plan_sites(s)
            if sites==a.sites and next_site(s,sites)==a.target then
                s.selected_region,s.region_species_pinned=a.target,false
                focus(s,a.target)
                if s.android_probe then
                    print(("EON PROJECT LOCATOR FOCUS region=%d y%d s%d work=%s"):
                        format(a.target,sites.year,sites.season,tostring(sites.running[a.target]==true)))
                end
            end
        end
    elseif action=="projects_founding_course" and not p then
        local a=s.founding_course_entry
        if a and a.world==s.world and a.slot==s.world_index and a.region==s.selected_region
            and eligible(s) and s.pixel_paint and s.pixel_paint.cam.mode=="orbit" and type(focus)=="function" then
            local q=FoundingCourse.at(s,true)
            if q and q.key==a.key and q.stamp==a.stamp then
                s.selected_region,s.region_species_pinned=q.region,false
                focus(s,q.region)
                open(s)
                s.projects_sheet.quote,s.projects_sheet.flow=q,"project"
                probe(s,"FOUNDING COURSE",q.key)
            end
        end
    elseif action=="projects_open" and not p then
        local a=s.projects_entry
        if a and eligible(s) and a.world==s.world and a.slot==s.world_index and a.region==s.selected_region then
            open(s)
        end
    elseif p then
        if PairView.action(s,p,action,Turn,Strategic,focus) then s.scene_dirty=true;return true end
        if action=="projects_close" then
            probe(s,"CLOSE")
            s.projects_sheet=nil
            if p.paid_return and type(return_paid)=="function" then return_paid(s,p.paid_return)
            elseif p.house_return and type(return_house)=="function" then return_house(s,p.house_return)
            elseif p.contract_origin then
                return_contract(s,p.contract_origin)
                probe(s,"CONTRACT RETURN",p.contract_origin.id)
            elseif p.alliance_origin then
                return_alliance(s,p.alliance_origin)
            elseif p.knowledge_origin then
                return_knowledge(s,p.knowledge_origin)
            end
        elseif action=="projects_discovery" then
            local a=p.discovery_link
            if type(open_discovery)=="function" and discovery_anchor(s,a) and p.page==a.page
                and not (p.quote or p.result or p.duty_mode or p.active_page or p.house_choices
                    or p.contract_origin or p.alliance_origin or p.knowledge_origin or p.paid_return or p.house_return)
                and s.pixel_paint and s.pixel_paint.cam.mode=="orbit" then
                s.projects_preview=nil
                local _,_,last=state(s)
                local c,o=discovery(s.world,p.region,last)
                if last and last.ref==a.raw_ref and c==a.chapter and o==a.opened then open_discovery(s,a) end
            end
        elseif action=="projects_choice_card" and not (p.quote or p.result or p.duty_mode or p.active_page
            or p.house_choices or p.contract_origin or p.alliance_origin or p.knowledge_origin or p.paid_return or p.house_return) then
            state(s)
            local cards=s.projects_preview and s.projects_preview.choice_cards
            if cards and #cards>0 then p.choice_card_open,p.choice_card_page,p.choice_card_index=true,1,1 end
        elseif action=="projects_choice_other" and p.choice_card_open then
            state(s)
            local cards=s.projects_preview and s.projects_preview.choice_cards
            if cards and #cards>1 then
                p.choice_card_index=(p.choice_card_index or 1)%#cards+1
                p.choice_card_page=1
            end
        elseif action=="projects_choice_page" and p.choice_card_open then
            state(s)
            local cards=s.projects_preview and s.projects_preview.choice_cards
            local card=cards and cards[p.choice_card_index or 1]
            if card then
                local page,pages=current_choice_page(s,p,card)
                p.choice_card_page=page%pages+1
            end
        elseif action:match("^projects_choice_next_%d+$") and p.choice_card_open then
            local items=state(s)
            local cards=s.projects_preview and s.projects_preview.choice_cards
            local card=cards and cards[p.choice_card_index or 1]
            local index=tonumber(action:match("(%d+)$"))
            local q
            if card then
                local _,_,first,last=current_choice_page(s,p,card)
                if index>=first and index<=last then q=card.nexts[index] end
            end
            local item=q and items[q.index]
            if item and item.quote.key==q.key and item.quote.stamp==q.stamp then
                p.choice_card_open,p.choice_card_page,p.choice_card_index=nil,nil,nil
                p.quote,p.flow,p.error=item.quote,item.flow,nil
                p.page=math.ceil(q.index/2)
            end
        elseif action=="projects_list" then
            DutyPanel.clear(p)
            p.choice_card_open,p.choice_card_page,p.choice_card_index=nil,nil,nil
            p.active_page=nil
            p.quote,p.flow,p.error,p.result,p.result_title,p.result_note=nil,nil,nil,nil,nil,nil
        elseif p.active_page then
            if action=="projects_active_next" then
                local _,active=visible_state(s,p)
                local pages=active and math.ceil(#active/3) or 1
                p.active_page=p.active_page%pages+1
            end
        elseif action=="projects_active_open" and not (p.quote or p.result or p.duty_mode) then
            local _,active=visible_state(s,p)
            if active and #active>1 then p.active_page=1 end
        elseif action:match("^projects_duty_") then
            if p.knowledge_origin then return true end
            DutyPanel.action(s,p,action,Turn,function(q)
                local previous=s.world
                local w,r=Turn.act_on_house_duty(previous,q,guarded_save(s,p,persist))
                if not w then p.duty_cache=nil;return false,r end
                accepted(s,p,previous,w)
                probe(s,"DUTY SAVED",q.key)
                return true
            end)
        elseif action=="projects_mentor_map" then
            local q,link=p.quote,p.partner_link
            if q and p.flow=="project" and not p.result and link and link.key==q.key
                and link.stamp==q.stamp and type(focus)=="function" then
                for _,live in ipairs(Turn.strategic_offers(s.world,p.region) or {}) do
                    if valid(live,p.region) and live.key==link.key and live.stamp==link.stamp
                        and partner_site(s,live)==link.region then
                        s.selected_region,s.region_species_pinned=link.region,false
                        s.projects_sheet,s.projects_preview=nil,nil
                        focus(s,link.region)
                        probe(s,"MENTOR MAP",live.key)
                        break
                    end
                end
            end
        elseif action=="projects_signed_work" then
            if p.result and p.result.kind=="passage_signed" then
                local work=signed_work(p,Passage.entries(s.world,p.region))
                if work and work.available==true then
                    p.quote,p.flow,p.error,p.result,p.result_title,p.result_note=work,"passage_act",nil,nil,nil,nil
                end
            end
        elseif action=="projects_next" and not (p.quote or p.result) then
            local items=visible_state(s,p)
            local n=math.max(1,math.ceil(#items/2))
            p.page=p.page%n+1
        elseif action=="projects_confirm" and p.quote and not p.result then
            local q,flow=p.quote,p.flow
            if p.knowledge_origin and (flow~="project" or not KnowledgeProjects.matches(p.knowledge_origin.target,q)) then return true end
            local previous=s.world
            local title=quote_view(previous,q,flow).title
            local commit=flow=="project" and Turn.support_project or Passage.commit(flow)
            if not commit then return true end
            local appointment=DutyPanel.appointment(s,p,Turn)
            if p.duty_mode and not appointment then return true end
            local save=guarded_save(s,p,persist)
            local w,r
            if appointment then w,r=commit(previous,q,save,appointment)
            else w,r=commit(previous,q,save) end
            if w then
                -- Support changes the ledger and Echo, not terrain, climate,
                -- population, routing or clock. Keep existing streamed geometry.
                accepted(s,p,previous,w)
                DutyPanel.clear(p)
                p.quote,p.flow,p.error,p.result,p.result_title=nil,nil,nil,r,title
                p.result_note=flow=="project" and School.result_note(q,r) or nil
                probe(s,"SAVED",r and (r.ref or (r.data and r.data.id)))
            else
                s.projects_preview=nil
                p.error=failures[r] or "Не удалось поддержать проект."
                if p.duty_mode=="appoint" then p.duty_error=p.error;p.duty_cache=nil end
                probe(s,"REJECTED",r)
            end
        elseif not (p.quote or p.result) then
            local i=tonumber(action:match("^projects_pick_(%d+)$"))
            if i and p.visible and p.visible[i] then
                p.quote,p.flow,p.error=p.visible[i].quote,p.visible[i].flow,nil
                probe(s,"DETAIL",p.quote.key)
            end
        end
    end
    if action~="projects_block" then s.scene_dirty=true end
    return true
end
return M
