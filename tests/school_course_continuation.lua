local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Turn=require "scripts.civilization_turn"
local TurnUI=require "scripts.civilization_turn_ui"
local Panel=require "scripts.strategic_project_panel"
local View=require "scripts.chronicle_view"

local function copy(t)
    if type(t)~="table" then return t end
    local o={}
    for k,v in pairs(t) do o[k]=copy(v) end
    return o
end
local function save() return true end
local function clock(w) return w.meta.year*4+w.planet.climate.season_index end
local function choose(w,r)
    if r.phase=="choice" and r.choice_kind=="creator" then
        assert(E.Creator.choose(w,r.choice_id,"observe"))
        E.Chronicle.collect(w)
    elseif r.phase=="choice" and r.choice_kind=="community" then
        w=assert(Turn.resolve_community(w,r.choice_id,"delegate",save))
    end
    return w
end
local function step(w)
    local r=assert(Turn.start(w))
    local seasons=0
    while r.phase=="seeking" do
        w,r=Turn.advance_detached(w,save)
        assert(w,r)
        seasons=seasons+1
        assert(seasons<400)
    end
    return w,r
end
local function first_courses(seed,year)
    local w=assert(Slots.new_standard(seed,true,true))
    while #w.civilization.settlements==0 and w.meta.year<year do
        local rng=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"))
            E.Chronicle.collect(w)
        end
    end
    for _=1,5 do
        local r
        w,r=step(w)
        w=choose(w,r)
    end
    assert(w.meta.seed==seed and w.meta.year==year)
    return w
end
local function offer(w,region,family)
    for _,q in ipairs(Turn.strategic_offers(w,region)) do
        if q.family==family and q.available==true then return q end
    end
end
local function stop_on_completion(w,course)
    for _=1,10 do
        local r
        w,r=step(w)
        local e=r.phase=="chapter" and View.links(w,r.event_id)
        if e and e.kind=="strategic_finished" and e.data.family==course then return w,e end
        w=choose(w,r)
    end
    error("ordinary turn did not stop at course completion")
end
local function host(w)
    local s={world=w,world_index=1,selected_region=1,turn_clock=true,view="map",layer="biome"}
    TurnUI.restore(s)
    return s,assert(View.links(w,s.history_event))
end
local function enter(s,r)
    s.view,s.selected_region,s.layer="map",r,"biome"
end
local function forbidden() error("a stale or historical offer must not open or save") end
local worlds={{1466206,118,120,144,75,76},{87867631,150,152,106,95,111}}
local courses={{"workshop_program","workshop_retool"},{"outreach_program","outreach_lesson"}}
for _,world in ipairs(worlds) do
    local seed,year,finished,chapter,region,destination=unpack(world)
    local base=first_courses(seed,year)
    local base_stamp=assert(E.Save.boundary_stamp(base))
    if seed==1466206 then
        -- Synthetic capacity boundary on an otherwise untouched natural pause.
        -- Economic change is neither a new discovery nor a naturally reached cap.
        local b=copy(base)
        local town,v=E.Civilization.region(b,region)
        local function quote(f)
            for _,x in ipairs(Turn.strategic_offers(b,region)) do if x.family==f then return x end end
        end
        v.technology.industry=.9992
        local blocked=assert(quote("workshop_program"))
        local stamp=assert(E.Save.boundary_stamp(b))
        assert(not blocked.available and blocked.unavailable=="workshop_capacity_full" and blocked.cost==6)
        local rejected,why=Turn.support_project(b,blocked,forbidden)
        assert(not rejected and why=="strategic_unavailable" and E.Save.boundary_stamp(b)==stamp)
        assert(#Turn.strategic_journal(b)==0 and quote("outreach_program").available)
        local school=require "scripts.school_project_view"
        assert(school.describe(blocked,town).unavailable=="К началу оснащения производство достигнет предела и без проекта.")
        -- Remaining room might be lost to investment, but that is not guaranteed.
        -- The fractional boundary uses the same FP additions as the annual step.
        v.technology.industry=1-.0015-1e-10
        assert(quote("workshop_program").available)
        v.technology.industry=1-.0015+1e-10
        assert(not quote("workshop_program").available)
    end
    if seed==87867631 then
        -- Controlled boundaries on the same live pair. Only a saturated
        -- teacher and guaranteed ordinary same-society exchange can stop
        -- the offer. A non-saturated teacher or a marginal gap may change.
        local Ready=require "scripts.research_readiness"
        local School=require "scripts.school_project_view"
        local trial=copy(base)
        local a,v=E.Civilization.region(trial,region)
        local b=E.Civilization.region(trial,destination)
        a.science.focus,b.science.focus="biology","information"
        a.science.knowledge,b.science.knowledge=Ready.TOWN_KNOWLEDGE_CAP,11.9
        local function outreach()
            for _,q in ipairs(Turn.strategic_offers(trial,region)) do
                if q.family=="outreach_program" and q.destination==destination then return q end
            end
        end
        assert(outreach().available) -- ordinary fallback does not guarantee failure
        local cap=Ready.TOWN_KNOWLEDGE_CAP
        local share=Ready.ordinary_town_study(1,true,false)
        b.science.knowledge=cap-Ready.DIRECTED_STUDY_GAP/(1-share)
        local at_floor=cap-math.min(cap,b.science.knowledge+math.min(Ready.TOWN_STUDY_IMPORT_LIMIT,
            Ready.ordinary_town_study(cap-b.science.knowledge,true,false)))
        assert(math.abs(at_floor-Ready.DIRECTED_STUDY_GAP)<1e-12 and outreach().available)
        a.science.knowledge,b.science.knowledge=11.9995,11.919
        assert(outreach().available)
        a.science.knowledge=Ready.TOWN_KNOWLEDGE_CAP
        local r=trial.planet.map.regions[destination]
        local edges=r.neighbors;r.neighbors={}
        assert(outreach().available) -- a one-way legacy edge does not prove annual transfer
        r.neighbors=edges
        for _,information in ipairs({false,true}) do
            v.science.discoveries.information=information and year-1 or nil
            local q=assert(outreach())
            assert(not q.available and q.unavailable=="outreach_gap_absorbed" and q.cost==6 and q.work==2)
            local before=assert(E.Save.boundary_stamp(trial))
            local denied,why=Turn.support_project(trial,q,forbidden)
            assert(not denied and why=="strategic_unavailable" and E.Save.boundary_stamp(trial)==before
                and #Turn.strategic_active(trial)==0 and #Turn.strategic_journal(trial)==0)
            local reason="Обычный обмен сократит разницу в знаниях настолько, что второй этап курса не состоится."
            assert(assert(School.describe(q,a,nil,b)).unavailable==reason)
            local system={world=trial,buttons={},world_index=1,selected_region=region,turn_clock=true,view="map",layer="biome",
                projects_sheet={world=trial,slot=1,region=region,page=1,quote=q,flow="project"}}
            local captions,buttons={},{}
            vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
            gui={set_size=function()end,set_line_break=function()end}
            Panel.draw(system,{width=960,height=540,margin=17,side_left=654,side_width=280},{
                colors={},box=function()return {}end,
                text=function(_,_,_,line)captions[line]=true;return {}end,
                button=function(_,_,_,_,_,_,action)buttons[action]=true end})
            assert(captions[reason] and not buttons.projects_confirm)
        end
        print("OUTREACH BOUNDARY",seed,year,region,destination,"only provably absorbed gap blocks a new course")
    end
    for _,pair in ipairs(courses) do
        local program,after=unpack(pair)
        local q=assert(offer(base,region,program))
        local w,e=stop_on_completion(assert(Turn.support_project(base,q,save)),program)
        assert(w.meta.year==finished and e.id==chapter and e.region_id==region
            and e.kind=="strategic_finished" and e.source=="strategy" and e.data.id=="project_1")
        local next_quote=assert(offer(w,region,after))
        assert(next_quote.town==q.town and next_quote.actor==q.actor)
        assert((program=="workshop_program" and next_quote.other==nil)
            or (next_quote.other==q.other and next_quote.destination==destination))
        local checksum=assert(E.Save.boundary_stamp(w))
        local s=host(w)
        assert(s.school_chapter_origin==e and s.history_event==e.id and TurnUI.can_continue_chapter(s))
        local old_read=Turn.strategic_offers
        local reads=0
        Turn.strategic_offers=function(...) reads=reads+1;return old_read(...) end
        for _=1,20 do
            local r,family=Panel.chapter_target(s,e)
            assert(r==region and family==next_quote.family)
        end
        assert(reads==1 and Panel.open_school(s,e,enter) and reads==2)
        Turn.strategic_offers=old_read
        local opened=assert(s.projects_sheet)
        assert(s.view=="map" and opened.region==region and opened.flow=="project"
            and opened.quote.key==next_quote.key and opened.quote.stamp==next_quote.stamp and not opened.result)
        assert(E.Save.boundary_stamp(s.world)==checksum and E.Save.boundary_stamp(base)==base_stamp
            and #Turn.strategic_active(w)==0)
        local writes=0
        assert(Panel.action(s,"projects_confirm",function(candidate,slot)
            writes=writes+1
            assert(slot==1 and clock(candidate)==clock(w))
            return true
        end))
        local receipt=assert(opened.result)
        assert(writes==1 and receipt.data.family==after and receipt.kind=="strategic_supported"
            and s.world.creator.influence==w.creator.influence and #Turn.strategic_active(s.world)==1)
        assert(clock(s.world)==clock(w) and E.Save.boundary_stamp(w)==checksum)
        -- The same right really pays when scheduled before its last year.
        local progressed=step(copy(s.world))
        local job
        for _,raw in ipairs(Turn.strategic_journal(progressed)) do
            if raw.kind=="strategic_finished" and raw.data.id==receipt.data.id then job=raw end
        end
        assert(job and job.year==finished+1 and job.data.measure.materials==next_quote.materials)
        if after=="outreach_lesson" then assert(job.data.measure.last.recipient_materials==.02) end
        if seed==1466206 then
            if after=="workshop_retool" then
                local b=copy(w)
                local _,v=E.Civilization.region(b,region)
                v.technology.industry=.9996
                local found
                for _,x in ipairs(Turn.strategic_offers(b,region)) do
                    if x.family==after then found=x end
                end
                assert(found and not found.available and found.unavailable=="workshop_capacity_full")
                local denied,why=Turn.support_project(b,found,forbidden)
                assert(not denied and why=="strategic_unavailable")
                v.technology.industry=1-.0005-1e-10
                assert(offer(b,region,after))
            end
            -- Explicit inclusive control: only the stored right's date changes.
            local last=copy(w)
            last.chronicle.strategic_projects.certificates[q.town].expires=finished+1
            local allowed=assert(offer(last,region,after))
            local queued,approval=assert(Turn.support_project(last,allowed,save))
            local paid=step(queued)
            local found
            for _,raw in ipairs(Turn.strategic_journal(paid)) do
                if raw.kind=="strategic_finished" and raw.data.id==approval.data.id then found=raw end
            end
            assert(found and found.year==finished+1 and found.data.measure.materials==allowed.materials)
        end
        if seed==87867631 then
            -- No fabricated year or certificate: delaying reaches a normal
            -- winter stop at the very last year of the unused right.
            local late,stop=step(copy(w));late=choose(late,stop)
            assert(late.meta.year==160 and late.planet.climate.season_index==1)
            local expired=assert(late.chronicle.strategic_projects.certificates[q.town])
            assert(expired.expires==late.meta.year and expired.project==e.data.id and not expired.used)
            local closed
            for _,x in ipairs(Turn.strategic_offers(late,region)) do if x.family==after then closed=x end end
            assert(closed and not closed.available and closed.unavailable=="first_year_after_deadline")
            local old=assert(E.Save.boundary_stamp(late))
            local impossible,why=Turn.support_project(late,closed,forbidden)
            assert(not impossible and why=="strategic_unavailable" and #Turn.strategic_active(late)==0
                and E.Save.boundary_stamp(late)==old)
            assert(#Turn.house_duty_candidates(late,closed)==0)
            local school=require "scripts.school_project_view"
            local label=assert(school.describe(closed,(E.Civilization.region(late,region))))
            local issue="Срок курса истечёт до начала работ."
            assert(label.unavailable==issue)
            local system={world=late,buttons={},world_index=1,selected_region=region,turn_clock=true,view="map",layer="biome",
                projects_sheet={world=late,slot=1,region=region,page=1,quote=closed,flow="project"}}
            local captions,buttons={},{}
            vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
            gui={set_size=function()end,set_line_break=function()end}
            Panel.draw(system,{width=960,height=540,margin=17,side_left=654,side_width=280},{
                colors={},box=function()return {}end,
                text=function(_,_,_,text)captions[text]=true;return {}end,
                button=function(_,_,_,_,_,_,action)buttons[action]=true end})
            assert(captions[issue] and not buttons.projects_confirm and not buttons.projects_duty_choose)
            print("COURSE DEADLINE",seed,late.meta.year,after,closed.unavailable)
        end
        print(("COURSE NEXT %d #%d y%d r%d %s -> %s (%s); read-only bridge, separate confirmation")
            :format(seed,chapter,finished,region,program,after,next_quote.key))

        local archived,entry=host(w)
        archived.school_chapter_origin=nil
        assert(not Panel.chapter_target(archived,entry) and not Panel.open_school(archived,entry,forbidden))
        local visit=host(w)
        visit.history_visit_kind="CHRONICLE REGION"
        assert(not Panel.chapter_target(visit,e))
        local untimed=host(w)
        untimed.turn_clock=false
        assert(not Panel.chapter_target(untimed,e))
        local later=copy(w)
        later.meta.year=later.meta.year+1
        local old,older_entry=host(later)
        assert(not Panel.chapter_target(old,older_entry))
        local poor=copy(w)
        local p,live=host(poor)
        assert(Panel.chapter_target(p,live)==region)
        E.Civilization.region(poor,program=="workshop_program" and region or destination).materials=0
        assert(not Panel.open_school(p,live,forbidden) and not Panel.chapter_target(p,live))
        local wrong=copy(w)
        local moved,same=host(wrong)
        assert(Panel.chapter_target(moved,same)==region)
        local cert=assert(wrong.chronicle.strategic_projects.certificates[q.town])
        cert.project="project_999"
        assert(offer(wrong,region,after))
        assert(not Panel.open_school(moved,same,forbidden) and not Panel.chapter_target(moved,same))
        local legacy=copy(w)
        legacy.chronicle.strategic_projects=nil
        local l,retained=host(legacy)
        assert(not Panel.chapter_target(l,retained))
        assert(E.Save.boundary_stamp(w)==checksum)
    end
end
print("PASS: archive, visit, untimed, later, lost affordability, different certificate, legacy")
