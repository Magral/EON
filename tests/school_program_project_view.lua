-- Readout/transaction test using natural school data; no Defold GUI renderer.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local P=require "scripts.strategic_projects"
local Chronicle=require "scripts.chronicle_view"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function save()return true end
local function pick(list,family)
    for _,q in ipairs(list)do if q.family==family then return q end end
end
local function record(w,family,kind)
    for _,e in ipairs(T.strategic_journal(w)) do
        if e.data.family==family and e.kind==kind then return e end
    end
end
local function chronicle_result(w,raw)
    for _,e in ipairs(w.chronicle.entries) do
        if e.source=="strategy" and e.ref==raw.ref then
            return e,assert(Chronicle.project_result(e),e.ref)
        end
    end
    error("missing actual Chronicle receipt")
end
local function important(phase)
    return phase=="chapter" or phase=="choice" or phase=="community_result" or phase=="outcome"
end
local function until_year(w,goal,settle)
    local stops=0
    for _=1,130 do
        local r=T.status(w)
        if w.meta.year>=goal and not w.creator.pending and (not settle or not r or r.phase~="seeking") then return w,stops end
        if not r or r.phase~="seeking" then
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
            elseif r and r.phase=="choice" and r.choice_kind=="community" then
                w=assert(T.resolve_community(w,r.choice_id,"delegate",save))
            end
            r=assert(T.start(w))
            if important(r.phase) then stops=stops+1 end
        end
        if r.phase=="seeking" then
            local world,next= T.advance_detached(w,save)
            assert(world,next);w=world
            if important(next.phase) then stops=stops+1 end
        end
    end
    error("ordinary turn did not reach requested stop")
end
local function natural(seed,year)
    local w=assert(W.new_standard(seed,true,true))
    while #w.civilization.settlements==0 and w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    local count=0
    for _=1,10 do
        local r=assert(T.start(w))
        while r.phase=="seeking" do
            local a,b=T.advance_detached(w,save)
            assert(a,b);w,r=a,b
        end
        if important(r.phase) then count=count+1 end
        if r.phase=="choice" then
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
            elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",save)) end
        end
        if count==5 then break end
    end
    assert(count==5 and w.meta.year==year, "not an actual 5th early turn")
    return w
end
local UI=require "scripts.strategic_project_panel"
vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
gui={set_size=function()end,set_line_break=function()end}
local slots={}
sys={get_save_file=function(_,slot)return slot end,
    save=function(p,w)slots[p]=copy(w);return true end,
    load=function(p)return copy(slots[p]) end}
local function host(w,r)
    local cam={mode="orbit",x=2.41,z=-8.2,drag={}}
    return {world=w,world_index=1,selected_region=r,turn_clock=true,view="map",
        layer="biome",paused=true,pixel_job={world=w,cam=cam},pixel_paint={cam=cam}}
end
local function draw(s)
    local nav,text={},{}
    local g={width=1200,height=540,margin=21.6,side_left=853.6,side_width=324.8}
    s.buttons={}
    UI.draw(s,g,{
        box=function(_,x,y,w,h)return {x=x,y=y,w=w,h=h}end,
        text=function(_,x,y,v)
            assert(type(v)=="string" and x>=0 and x<=1200 and y>=0 and y<=540)
            text[#text+1]=v;return {}
        end,
        button=function(_,x,y,w,h,caption,id)
            assert(x-w*.5>=0 and x+w*.5<=1200 and y-h*.5>=0 and y+h*.5<=540)
            s.buttons[#s.buttons+1]={action=id};text[#text+1]=caption
        end,colors={},
    })
    for _,button in ipairs(s.buttons) do nav[button.action]=true end
    return nav,table.concat(text," ")
end
local function press(s,action,persist)
    assert(UI.action(s,action,persist or function()error("unexpected write")end))
end
local function open(w,r)
    local s=host(w,r)
    assert(draw(s).projects_open)
    press(s,"projects_open")
    return s
end
local function stop_choice(w)
    local t=T.status(w)
    if t and t.phase=="choice" and t.choice_kind=="community" then
        return assert(T.resolve_community(w,t.choice_id,"delegate",save))
    end
    return w
end
local function ordinary_stop(w)
    local r=assert(T.start(w))
    local count=0
    while r.phase=="seeking" do
        w,r=T.advance_detached(w,save)
        assert(w,r)
        count=count+1
        assert(count<400)
    end
    if r.phase=="choice" and r.choice_kind=="creator" then
        assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
    elseif r.phase=="choice" and r.choice_kind=="community" then
        w=assert(T.resolve_community(w,r.choice_id,"delegate",save))
    end
    return w
end
local function choose(s,k)
    for _=1,4 do
        local buttons=draw(s)
        for i,q in ipairs(s.projects_sheet.visible) do
            if q.quote.family==k then press(s,"projects_pick_"..i);return end
        end
        if not buttons.projects_next then break end
        press(s,"projects_next")
    end
    error("missing " .. k)
end
local function committed(s,k,delta)
    local previous=s.world
    local last=E.Save.boundary_stamp(previous)
    local calls=0
    press(s,"projects_confirm",function()return false end)
    assert(s.world==previous and E.Save.boundary_stamp(s.world)==last and s.projects_sheet.error)
    press(s,"projects_confirm",function(nextw)
        calls=calls+1
        assert(nextw~=previous and E.Save.save(nextw,k))
        return true
    end)
    assert(s.projects_sheet.result and s.projects_sheet.result.data.family==k)
    local _,readout=draw(s)
    assert(s.world.meta.year==previous.meta.year and
        s.world.planet.climate.season_index==previous.planet.climate.season_index and
        math.abs(previous.creator.influence-s.world.creator.influence-delta)<1e-10
        and s.pixel_job.world==s.world and s.pixel_job.cam.x==2.41)
    press(s,"projects_confirm")
    assert(calls==1 and E.Save.boundary_stamp(s.world)==E.Save.boundary_stamp(assert(E.Save.load(k))))
    press(s,"projects_close")
    return assert(E.Save.load(k)),readout
end
local world0=assert(W.new_standard(1466206,true,true))
assert(not draw(host(world0,75)).projects_open)
if not P.school_program then print("PASS without school program domain");return end
for _,case in ipairs({{1466206,118,75,76},{87867631,150,95,111}}) do
    local seed,year,region,neighbor=unpack(case)
    local w=natural(seed,year)
    local base=assert(E.Save.boundary_stamp(w))
    local setup=open(w,region)
    local _,list=draw(setup)
    assert(list:find("Практическая мастерская",1,true) and list:find("Выездное обучение",1,true))
    for _,names in ipairs({
        {"workshop_program","workshop_retool","Оснастить производство","Производство усилено"},
        {"outreach_program","outreach_lesson","Провести выездной урок","Поселение региона "..neighbor.." получило"}
    }) do
        local s=open(w,region);choose(s,names[1])
        local buttons,text=draw(s)
        local quote=s.projects_sheet.quote
        assert(quote.materials==.04 and quote.work==2 and quote.cost==6)
        assert(buttons.projects_confirm and text:find("У школы одна программа за раз",1,true)
            and text:find("0,04 ед. материалов за каждую выполненную работу",1,true)
            and text:find("Эхо списывается разово",1,true) and text:find("РАБОТ   2",1,true)
            and text:find("ПОДДЕРЖАТЬ · 6 ЭХО",1,true))
        assert(text:find("Научная школа · регион "..region,1,true)
            or text:find("Университет · регион "..region,1,true))
        if names[1]=="outreach_program" then
            assert(text:find("Кого можно будет обучить: поселение региона "..neighbor,1,true))
        end
        press(s,"turn_go")
        assert(E.Save.boundary_stamp(w)==base)
        local started,payment=committed(s,names[1],6)
        assert(payment:find("Подготовка ещё не началась",1,true))
        assert(not pick(T.strategic_offers(started,region),names[2]))
        local ready=stop_choice(until_year(started,year+2,true))
        local program=assert(record(ready,names[1],"strategic_finished"))
        assert(program.data.completed==2 and program.data.measure.last.materials==quote.materials
            and math.abs(program.data.measure.materials-2*quote.materials)<1e-10)
        local view=open(ready,region)
        local _,unlocked=draw(view)
        assert(unlocked:find("новое действие открыто",1,true))
        choose(view,names[2])
        local allowed,detail=draw(view)
        local candidate=view.projects_sheet.quote.technology_target
        assert(allowed.projects_confirm and detail:find(names[3],1,true)
            and detail:find(candidate and "Открытие не гарантировано" or "Эхо не расходуется",1,true))
        if names[2]=="workshop_retool" then
            assert(detail:find("ПРОИЗВОДСТВЕННЫЙ ПРОЕКТ",1,true)
                and detail:find("Производство поселения · регион "..region,1,true)
                and detail:find("Поселение вложит материалы в оснащение производства.",1,true)
                and detail:find("оснащение до 0,2",1,true)
                and not detail:find("Научная школа",1,true) and not detail:find("Университет",1,true))
        end
        if candidate then
            assert(detail:find("После оснащения возможна подготовка: «"..candidate.name.."».",1,true)
                and detail:find("Для открытия обществу нужно ",1,true)
                and detail:find("оснащение до 0,2",1,true) and detail:find("подготовка отдельно 0,1",1,true))
        end
        if names[2]=="outreach_lesson" then
            local q=view.projects_sheet.quote
            assert(q.materials==.06 and q.recipient_materials==.02 and q.cost==0)
            assert(detail:find("школа 0,06 ед., принимающее поселение 0,02 ед.",1,true)
                and detail:find("поселение региона "..neighbor,1,true))
        end
        local working,plan=committed(view,names[2],0)
        assert(plan:find(candidate and "ещё не началась" or "Работа назначена, но ещё не выполнена",1,true))
        local done=stop_choice(until_year(working,year+3,true))
        local verify=open(done,region)
        local _,result=draw(verify)
        assert(result:find(names[4],1,true),result)
        local before=assert(E.Save.boundary_stamp(done))
        local strategic=assert(record(done,names[2],"strategic_finished"))
        local event,prose=chronicle_result(done,strategic)
        if names[2]=="outreach_lesson" then
            local paid=strategic.data.measure.last
            assert(paid.materials==.06 and paid.recipient_materials==.02
                and math.abs(paid.material_before-paid.material_after-.06)<1e-10
                and math.abs(paid.recipient_before-paid.recipient_after-.02)<1e-10)
            assert(prose.recipient==neighbor and prose.body:find("Оба поселения выделили материалы на урок.",1,true)
                and prose.body:find("знают и в соседнем посёлке",1,true)
                and not prose.body:find("очка знаний",1,true) and not prose.body:find("приехали",1,true))
            -- The historical readout must not credit both sides unless both actually paid.
            for _,side in ipairs({"material","recipient"}) do
                local unpaid=copy(event)
                local m=unpaid.data.measure.last
                m[side.."_after"]=m[side.."_before"]
                assert(not Chronicle.project_result(unpaid),side.." debit must be proven")
            end
            local historical=assert(Chronicle.recorded_site(done,event.id,"recipient"))
            assert(historical.event_id==event.id and historical.region_id==neighbor and historical.year==event.year)
            assert(Chronicle.recorded_site(done,event.id).region_id==region)
            local moved=copy(done)
            local town=assert(E.Civilization.region(moved,neighbor))
            town.region_id=town.region_id+1
            assert(Chronicle.recorded_site(moved,event.id,"recipient").region_id==neighbor)
            for _,e in ipairs(moved.chronicle.entries) do
                if e.id==event.id then e.data.measure.last.to="wrong";assert(not Chronicle.project_result(e));break end
            end
            assert(not Chronicle.recorded_site(moved,event.id,"recipient"))
            local bad_grid=copy(done)
            bad_grid.planet.map.regions[neighbor].x=0
            assert(not Chronicle.recorded_site(bad_grid,event.id,"recipient"))
            assert(not Chronicle.recorded_site(done,event.id+1000,"recipient"))
        else
            assert(prose.body:find("Промышленный показатель",1,true))
            assert(not Chronicle.recorded_site(done,event.id,"recipient"))
        end
        assert(E.Save.boundary_stamp(done)==before)
        print("PROJECT CHRONICLE",seed,event.id,prose.title,prose.body)
        if candidate then
            assert(result:find("ещё не списаны",1,true) and not result:find("Открыта технология",1,true))
            local School=require "scripts.school_project_view"
            local _,actor=E.Civilization.region(done,region)
            local target=assert(T.strategic_technology_preparations(done)[actor.id])
            local opened=stop_choice(until_year(copy(done),seed==1466206 and 141 or 174,true))
            local effect=assert(record(opened,"workshop_practical","strategic_finished"))
            local native=effect.data.measure.last
            -- Follow the recorded opening from the second page without writing or starting a turn.
            local Links=require "scripts.project_discovery_link"
            local stamp=assert(E.Save.boundary_stamp(opened))
            local journal=T.strategic_journal(opened)
            local applied,chapter=Links.read(opened,region,effect,journal)
            assert(applied and chapter and chapter==Chronicle.links(opened,chapter.id))
            assert((seed==1466206 and applied.id==186 and chapter.id==183)
                or (seed==87867631 and applied.id==122 and chapter.id==119))
            assert(not Links.read(opened,region+1,effect,journal))
            local duplicate=copy(journal)
            duplicate[#duplicate+1]=copy(effect)
            assert(not Links.read(opened,region,effect,duplicate))
            local damaged=copy(opened)
            for _,e in ipairs(damaged.chronicle.entries) do
                if e.id==chapter.id then e.source="creator"; break end
            end
            assert(not Links.read(damaged,region,effect,journal))
            local menu=open(opened,region)
            assert(draw(menu).projects_next)
            press(menu,"projects_next")
            assert(menu.projects_sheet.page==2 and draw(menu).projects_discovery)
            assert(UI.action(menu,"projects_discovery",function() error("reading must not write") end,nil,nil,nil,
                function(s,anchor)
                    assert(anchor.chapter==applied and anchor.opened==chapter and anchor.page==2)
                    s.projects_sheet,s.projects_preview=nil,nil
                    s.view,s.project_discovery_return="history",anchor
                    s.history_event,s.history_reading_site=chapter.id,chapter.id
                end))
            assert(UI.discovery_back_at(menu,chapter))
            menu.selected_region=region+1
            assert(not UI.discovery_return(menu))
            menu.selected_region=region
            assert(UI.discovery_return(menu)==chapter and menu.view=="map" and menu.paused
                and menu.projects_sheet.region==region and menu.projects_sheet.page==2)
            assert(E.Save.boundary_stamp(opened)==stamp)
            print("PROJECT DISCOVERY NAV",seed,region,applied.id,chapter.id,menu.projects_sheet.page,opened.meta.year)
            assert(native.native_opened==true and native.native_technology==candidate.id
                and native.native_name==candidate.name and native.native_ref)
            local found=false
            for _,e in ipairs(opened.civilization.events) do
                if e.ref==native.native_ref then
                    assert(e.kind=="technology" and e.civilization_id==actor.id and e.detail==candidate.name)
                    found=true
                end
            end
            assert(found and target.target.id==candidate.id)
            local chapter,summary=chronicle_result(opened,effect)
            assert(summary.body:find("открыло технологию",1,true) and summary.body:find(candidate.name,1,true))
            assert(assert(Chronicle.links(opened,chapter.related_id)).ref==native.native_ref)
            local uncertain=copy(chapter)
            uncertain.data.measure.last.native_technology="different"
            assert(not Chronicle.project_result(uncertain))
            print("PROJECT CHRONICLE TECH",seed,chapter.id,summary.body)
            local _,complete=draw(open(opened,region))
            assert(complete:find("Открыта технология «"..candidate.name.."»",1,true)
                and complete:find("Расход на подготовку: 0,1",1,true))
            local blocked=copy(done)
            local _,group=E.Civilization.region(blocked,region)
            group.knowledge=candidate.knowledge
            blocked=stop_choice(until_year(blocked,done.meta.year+5,true))
            local ended=assert(record(blocked,"workshop_practical","strategic_preparation_ended"))
            local explanation=assert(School.outcome(ended))
            assert(explanation:find("Расхода не было",1,true) and not explanation:find("Открыта технология",1,true))
            print("TECH UI READOUT",seed,complete,explanation)
        elseif names[2]=="outreach_lesson" and T.strategic_mentorships then
            local joint_year=seed==1466206 and 166 or 198
            local ready=copy(done)
            for _=1,10 do
                ready=ordinary_stop(ready)
                if pick(T.strategic_offers(ready,neighbor),"joint_research") then break end
            end
            assert(ready.meta.year==joint_year)
            local unchanged=assert(E.Save.boundary_stamp(ready))
            local map=host(ready,neighbor)
            local _,map_labels=draw(map)
            assert(map_labels:find("СОВМЕСТНАЯ РАБОТА",1,true) or map_labels:find("ПРОЕКТЫ  •",1,true))
            local _,before_labels=draw(host(done,neighbor))
            assert(not before_labels:find("СОВМЕСТНАЯ РАБОТА",1,true)
                and not before_labels:find("ПРОЕКТЫ  •",1,true))
            press(map,"projects_open")
            local _,projects=draw(map)
            assert(map.projects_sheet.visible[1].quote.family=="joint_research"
                and projects:find("С НАСТАВНИКОМ ИЗ РЕГИОНА "..region,1,true))
            assert(E.Save.boundary_stamp(ready)==unchanged)
            local two=map;choose(two,"joint_research")
            local buttons,qtext=draw(two)
            assert(buttons.projects_mentor_map and qtext:find("К НАСТАВНИКУ",1,true))
            local route=open(ready,neighbor);choose(route,"joint_research");draw(route)
            local target
            local hold=assert(E.Save.boundary_stamp(ready))
            assert(UI.action(route,"projects_mentor_map",function()error("unexpected write")end,
                function(_,id)target=id end))
            assert(target==region and route.selected_region==region and not route.projects_sheet
                and route.world==ready and E.Save.boundary_stamp(ready)==hold)

            local stale=copy(ready)
            local gone=open(stale,neighbor);choose(gone,"joint_research");draw(gone)
            assert(draw(gone).projects_mentor_map)
            assert(E.Civilization.region(stale,region)).materials=0
            assert(UI.action(gone,"projects_mentor_map",function()error("unexpected write")end,
                function()error("stale research must not open another location")end))
            assert(gone.selected_region==neighbor and gone.projects_sheet)

            local theme=seed==1466206 and "Инженерия" or "Биология"
            local subject=seed==1466206 and "по инженерии" or "по биологии"
            assert(qtext:find("Общая тема: "..theme,1,true)
                and qtext:find("ученик 0,08",1,true) and qtext:find("наставник 0,04",1,true)
                and qtext:find("не гарантировано",1,true))
            local ordered,receipt=committed(two,"joint_research",0)
            assert(receipt:find("Материалы не списаны",1,true))
            local worked=ordinary_stop(ordered)
            assert(worked.meta.year==joint_year+1)
            local effect=assert(record(worked,"joint_research","strategic_finished"))
            assert(effect.data.measure.last.knowledge>0)
            local chapter,prose=chronicle_result(worked,effect)
            assert(prose.body:find("работу "..subject,1,true) and prose.body:find(tostring(region),1,true)
                and prose.body:find(tostring(neighbor),1,true) and not prose.recipient)
            assert(not Chronicle.recorded_site(worked,chapter.id,"recipient"))
            local snapshot=assert(E.Save.boundary_stamp(worked))
            local entries=worked.chronicle.entries
            local connected=assert(Chronicle.project_result(chapter,entries))
            local earlier=assert(connected.lesson)
            assert(earlier.data.id==effect.data.measure.last.lesson and earlier.region_id==region
                and earlier.data.destination==neighbor and earlier.year<chapter.year)
            assert((seed==1466206 and earlier.id==146 and chapter.id==218)
                or (seed==87867631 and earlier.id==107 and chapter.id==148))
            assert(connected.body:find(("В %d-м"):format(earlier.year),1,true)
                and connected.body:find("оба поселения вложили труд и материалы",1,true)
                and not connected.body:find("обе школы",1,true)
                and connected.body:find(subject,1,true) and not connected.body:find("основан",1,true)
                and not connected.body:find("очка исследований",1,true))
            local missing={}
            for _,e in ipairs(entries) do if e.id~=earlier.id then missing[#missing+1]=e end end
            assert(Chronicle.project_result(chapter,missing).body==prose.body
                and not prose.body:find("с уроком",1,true) and not prose.body:find("очка исследований",1,true)
                and not Chronicle.project_result(chapter,missing).lesson)
            local mismatches={
                function(e) e.data.other="wrong_town" end,
                function(e) e.region_id=region-1 end,
                function(e) e.data.actor="wrong_society" end,
                function(e) e.year=chapter.year end,
                function(e) e.data.measure.last.to="wrong_recipient" end,
            }
            for _,corrupt in ipairs(mismatches) do
                local spoof=copy(earlier);corrupt(spoof)
                assert(not Chronicle.project_result(chapter,{spoof}).lesson)
            end
            local conflicting=copy(chapter);conflicting.related_id=earlier.id-1
            assert(not Chronicle.project_result(conflicting,entries).lesson)
            conflicting.related_id=earlier.id
            assert(Chronicle.project_result(conflicting,entries).lesson.id==earlier.id)
            assert(not Chronicle.project_result(chapter,{earlier,copy(earlier)}).lesson)
            assert(E.Save.boundary_stamp(worked)==snapshot)
            print("PROJECT CHRONICLE FOLLOWUP",seed,earlier.id,chapter.id,connected.body)
            local failed=copy(chapter)
            failed.kind="strategic_failed";failed.data.stage=failed.kind
            failed.ref=failed.data.id.."/"..failed.kind.."/"..failed.year
            failed.data.measure={reason="deadline",materials=0}
            local blocked=assert(Chronicle.project_result(failed))
            assert(blocked.body:find("в срок",1,true) and not blocked.recipient)
            failed.data.measure.reason="not_a_rule";assert(not Chronicle.project_result(failed))
            print("PROJECT CHRONICLE JOINT",seed,chapter.id,prose.body)
            local _,summary=draw(open(worked,neighbor))
            assert(summary:find("к исследованиям",1,true) and summary:find("ученик 0,08",1,true)
                and summary:find("наставник 0,04",1,true) and not summary:find("Открыта технология",1,true))
            print("JOINT UI READOUT",seed,qtext,receipt,summary)
        end
        print("SCHOOL PROJECT UI",seed,year,region,names[1],"unlocked",ready.meta.year,"outcome",done.meta.year,result)
    end
    assert(E.Save.boundary_stamp(w)==base)
end
print("PASS: real early project plans, unlock, locally funded follow-up, and separate native economy/knowledge receipts")

-- The ordinary map context of a civic founding can show a course offered
-- by the actual founding settlement, but not another available school.
local function founding_boundary(w)
    local r=T.status(w)
    if not r or r.phase~="seeking" then r=assert(T.start(w)) end
    for _=1,256 do
        if r.phase~="seeking" then return w,r end
        w,r=T.advance_detached(w,save);assert(w,r)
    end
    error("no ordinary turn stop")
end
local function release_choice(w,r)
    if r.phase=="choice" and r.choice_kind=="creator" then
        assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
    elseif r.phase=="choice" then
        w=assert(T.resolve_community(w,r.choice_id,"delegate",save))
    end
    return w
end
for _,k in ipairs({{1331161550,142,150,109,110,108},{69651375,159,166,50,66,51}}) do
    local seed,founding_year,course_year,parent,a,b=unpack(k)
    local w=assert(W.new_standard(seed,true,true))
    local q,r
    for _=1,240 do
        w,r=founding_boundary(w)
        q=T.community_quote(w)
        if q and q.rule_id=="settlement_expansion" and q.year==founding_year then break end
        w=release_choice(w,r)
        assert(w.meta.year<=founding_year)
    end
    assert(q and q.region==parent and q.actions[1].region==a and q.actions[2].region==b)
    for i,region in ipairs({a,b}) do
        local other=i==1 and b or a
        local nextw,receipt=T.resolve_community(copy(w),q.id,q.actions[i].key,save)
        assert(nextw and receipt and receipt.receipt.event.other_region==region)
        nextw=release_choice(founding_boundary(nextw))
        nextw=release_choice(founding_boundary(nextw))
        assert(nextw.meta.year==course_year and nextw.planet.climate.season_index==1)
        local before=assert(E.Save.boundary_stamp(nextw))
        local stale=host(nextw,region)
        local nav,caption=draw(stale)
        assert(nav.projects_founding_course and (caption:find("КУРС ИЗ РЕГИОНА "..parent,1,true) or caption:find("КУРС ИЗ "..parent,1,true)))
        assert(not draw(host(nextw,other)).projects_founding_course)
        assert(not draw(host(nextw,parent)).projects_founding_course)
        local available=T.available_plan_regions
        T.available_plan_regions=function(world)
            -- UI-only negative control: a different locator destination must
            -- retain the normal slot. This does not model an additional town.
            return {[127]=true}
        end
        local rival_site=host(nextw,region)
        local busy=draw(rival_site)
        T.available_plan_regions=available
        assert(busy.projects_find and not busy.projects_founding_course
            and rival_site.projects_locator.target==127)

        local unknown=copy(nextw)
        local marked=0
        for _,e in ipairs(unknown.chronicle.entries) do
            if e.region_id==region and e.civic then e.civic=nil;marked=marked+1 end
        end
        assert(marked==1 and not draw(host(unknown,region)).projects_founding_course)
        local function no_write() error("looking at the project must not save") end
        local visited=0
        local function focus(s,r)
            assert(r==parent and s.selected_region==r);visited=visited+1
        end
        stale.selected_region=other
        assert(UI.action(stale,"projects_founding_course",no_write,focus)
            and not stale.projects_sheet and visited==0)
        local fresh=host(nextw,region)
        assert(draw(fresh).projects_founding_course)
        assert(UI.action(fresh,"projects_founding_course",no_write,focus) and visited==1)
        local opened=fresh.projects_sheet and fresh.projects_sheet.quote
        assert(opened and opened.family=="outreach_program" and opened.destination==region
            and opened.region==parent and opened.actor==opened.partner and opened.cost==6)
        local inner,text=draw(fresh)
        assert(inner.projects_confirm and text:find("Кого можно будет обучить: поселение региона "..region,1,true))
        assert(E.Save.boundary_stamp(nextw)==before and fresh.world==nextw)
        print("FOUNDING COURSE UI",seed,course_year,region,parent,opened.key,"read only")
    end
end

local Sites=require "scripts.chronicle_passage_sites"
local Art=require "scripts.chronicle_art"
local TurnUI=require "scripts.civilization_turn_ui"
-- Take the same paid course on both branches. An old genuine lesson can
-- expose an actionable current collaboration, but not create either school.
local function teaching_offer(w,region,family,destination)
    for _,q in ipairs(T.strategic_offers(w,region)) do
        if q.family==family and q.destination==destination and q.available then return q end
    end
end
local function finished(w,family)
    for _=1,20 do
        local row=record(w,family,"strategic_finished")
        if row then return w,row end
        w=release_choice(founding_boundary(w))
    end
    error("No completed "..family)
end
local function exact_stop(w,year)
    for _=1,20 do
        if w.meta.year>=year then assert(w.meta.year==year);return w end
        w=release_choice(founding_boundary(w))
    end
    error("No ordinary stop in "..year)
end
local function lesson_screen(w,chapter)
    local s=host(w,chapter.region_id)
    s.view,s.history_event="history",chapter.id
    return s
end
for _,k in ipairs({{1331161550,142,150,157,109,108,"engineering"},
    {69651375,159,166,174,50,51,"biology"}}) do
    local seed,founding_year,course_year,joint_year,teacher,learner,field=unpack(k)
    local w=assert(W.new_standard(seed,true,true))
    local q,r
    for _=1,240 do
        w,r=founding_boundary(w)
        q=T.community_quote(w)
        if q and q.rule_id=="settlement_expansion" and q.year==founding_year then break end
        w=release_choice(w,r);assert(w.meta.year<=founding_year)
    end
    assert(q and q.region==teacher)
    w=assert(T.resolve_community(w,q.id,"site:"..learner,save))
    w=exact_stop(w,course_year)
    w=assert(T.support_project(w,assert(teaching_offer(w,teacher,"outreach_program",learner)),save))
    w=finished(w,"outreach_program")
    local course_only=w
    w=assert(T.support_project(w,assert(teaching_offer(w,teacher,"outreach_lesson",learner)),save))
    local raw
    w,raw=finished(w,"outreach_lesson")
    local earlier=chronicle_result(w,raw)
    assert(not UI.lesson_target(lesson_screen(w,earlier),earlier),"an existing lesson needs two schools")
    w=exact_stop(w,joint_year)
    course_only=exact_stop(course_only,joint_year)
    assert(w.meta.year==course_only.meta.year and w.planet.climate.season_index==course_only.planet.climate.season_index)
    local a,b=E.Civilization.region(course_only,teacher),E.Civilization.region(course_only,learner)
    assert(a.science.institute==1 and b.science.institute==1 and a.science.focus==field and b.science.focus==field)
    assert(not teaching_offer(course_only,learner,"joint_research",teacher))
    assert(not UI.lesson_target(lesson_screen(course_only,earlier),earlier),"foreign archive IDs are not enough")
    assert(not Sites.read_lesson(course_only,earlier),"a course alone must not get lesson artwork")
    local e=chronicle_result(w,raw)
    local s=lesson_screen(w,e)
    local before=assert(E.Save.boundary_stamp(w))
    local pages=assert(Sites.read_lesson(w,e))
    assert(#pages==2 and pages[1].region==w.planet.map.regions[teacher]
        and pages[2].region==w.planet.map.regions[learner])
    assert(pages[1].region.biome==pages[2].region.biome and pages[1].region.moisture~=pages[2].region.moisture)
    if pages[1].region.biome=="grassland" then
        local a,b=Art.habitat_profile(w,pages[1].region,true),Art.habitat_profile(w,pages[2].region,true)
        assert(a.meadow_relief>b.meadow_relief*2 and a.meadow_moisture>b.meadow_moisture)
        assert(Art.habitat_profile(w,pages[1].region).meadow_relief==nil,"other archive views keep their composition")
    end
    assert(not Sites.read_lesson(w,copy(e)),"detached copy is not the world's retained chapter")
    local alternate=copy(w)
    local history=alternate.chronicle.entries
    local retained
    for _,row in ipairs(history) do if row.id==e.id then retained=row;break end end
    assert(retained and Sites.read_lesson(alternate,retained))
    history[#history+1]=copy(retained)
    assert(not Sites.read_lesson(alternate,retained))
    history[#history]=nil
    local receipt=retained.data.measure
    local cost=receipt.last.recipient_materials
    receipt.last.recipient_materials=nil
    assert(not Sites.read_lesson(alternate,retained),"legacy receipt lacks paid work on both ends")
    receipt.last.recipient_materials=cost
    local confirmed=receipt.materials
    receipt.materials=0
    assert(not Sites.read_lesson(alternate,retained),"corrupt completed debit")
    receipt.materials=confirmed
    local map=alternate.planet.map.regions
    local site=map[learner]
    map[learner]=nil
    assert(not Sites.read_lesson(alternate,retained),"do not create a site missing from the world")
    map[learner]=site
    local wrong
    for _,region in ipairs(map) do
        if region.id~=teacher and region.id~=learner and region.biome==site.biome then
            wrong=region.id;break
        end
    end
    retained.data.destination=assert(wrong)
    assert(not Sites.read_lesson(alternate,retained),"another real site of the same biome is not the recipient")
    retained.data.destination=learner
    local civic=alternate.civilization.settlements
    for i=#civic,1,-1 do
        if civic[i].region_id==learner then table.remove(civic,i) end
    end
    assert(Sites.read_lesson(alternate,retained),"no current settlement is implied by a current biome")
    assert(E.Save.boundary_stamp(w)==before)
    local quote=assert(UI.lesson_target(s,e))
    assert(quote.region==learner and quote.destination==teacher and quote.field==field and quote.mentorship==e.data.id)
    assert(not Chronicle.project_result(e,w.chronicle.entries).completed_joint,"a real offer is not an archival result")
    local function enter(host,r)
        assert(r==learner);host.view,host.selected_region="map",r
    end
    s.world_index=2
    assert(not UI.open_lesson(s,e,function() error("stale slot opened") end))
    s.world_index=1
    s.view,s.history_visit,s.history_reading_site="map",e.id,e.id
    assert(not UI.lesson_target(s,e) and not TurnUI.ready(s),"a passive map visit cannot offer work or advance time")
    s.view,s.history_visit="history",nil
    s.history_reading_site=e.id+1
    assert(not UI.lesson_target(s,e),"must return from the same historical receipt")
    s.history_reading_site=e.id
    assert(UI.lesson_target(s,e) and s.history_reading_site==e.id and not TurnUI.can_continue_chapter(s),
        "the exact archived return may offer work but cannot advance time")
    assert(UI.open_lesson(s,e,enter) and s.history_reading_site==nil)
    local actions,labels=draw(s)
    assert(actions.projects_confirm and labels:find("Ученик — регион "..learner,1,true))
    assert(s.world==w and E.Save.boundary_stamp(w)==before)
    local done=assert(T.support_project(w,quote,save))
    local actual
    done,actual=finished(done,"joint_research")
    local settlement_cost=actual.data.measure.last
    assert(settlement_cost.lesson==e.data.id and settlement_cost.knowledge>0)
    local archived=chronicle_result(done,raw)
    assert(not UI.lesson_target(lesson_screen(done,archived),archived),"an expended mentorship is not an available project")
    assert(Sites.read_lesson(done,archived),"historical sites outlast the live offer")
    local final=chronicle_result(done,actual)
    local stamp=assert(E.Save.boundary_stamp(done))
    local entries=done.chronicle.entries
    local outcome=assert(Chronicle.project_result(archived,entries).completed_joint)
    local subject=({engineering="инженерии",biology="биологии"})[field]
    assert(outcome.entry==final and outcome.field==field and outcome.knowledge==settlement_cost.knowledge
        and outcome.caption=="Поселения вместе завершили работу по "..subject)
    assert(Chronicle.project_result(final,entries).lesson==archived,"existing earlier-lesson link stays intact")
    assert(not Chronicle.project_result(copy(archived),entries).completed_joint)
    assert(not Chronicle.project_result(archived,{archived,copy(archived),final}).completed_joint)
    assert(not Chronicle.project_result(archived,{archived,final,copy(final)}).completed_joint)
    local spoiled=copy(final)
    spoiled.data.measure.last.learner=spoiled.data.measure.last.teacher
    assert(not Chronicle.project_result(archived,{archived,spoiled}).completed_joint)
    spoiled=copy(final)
    spoiled.data.measure.last.partner_after=spoiled.data.measure.last.partner_before
    assert(not Chronicle.project_result(archived,{archived,spoiled}).completed_joint)
    assert(E.Save.boundary_stamp(done)==stamp)
    print("ARCHIVED LESSON WORK",seed,archived.id,final.id,settlement_cost.knowledge,outcome.caption)
    print("LIVE LESSON LINK",seed,e.id,joint_year,learner,teacher,field,actual.year,settlement_cost.knowledge)
end

-- A completed course can lose a real next action without becoming a failed
-- course. The menu must distinguish the paid preparation from the lesson.
local School=require "scripts.school_project_view"
local function course_access(seed,year,teacher,learner,finished_year,available)
    local w=assert(W.new_standard(seed,true,true))
    local origin,q
    for _=1,240 do
        local st
        w,st=founding_boundary(w)
        w=release_choice(w,st)
        if w.meta.year>=year then
            q=teaching_offer(w,teacher,"outreach_program",learner)
            assert(w.meta.year==year and q)
            origin=w
            break
        end
    end
    assert(origin and q)
    local s=open(origin,teacher)
    choose(s,"outreach_program")
    local _,preview=draw(s)
    assert(preview:find("пока подходит получатель и есть чему учить",1,true))
    local started,result=committed(s,"outreach_program",q.cost)
    assert(result:find("Условия отдельной работы проверят после курса",1,true))
    local settled,raw=finished(started,"outreach_program")
    assert(settled.meta.year==finished_year and raw.data.destination==learner and raw.data.completed==2)
    local status=E.Save.boundary_stamp(settled)
    local a,b=E.Civilization.region(settled,teacher),E.Civilization.region(settled,learner)
    local gap=a.science.knowledge-b.science.knowledge
    local project=teaching_offer(settled,teacher,"outreach_lesson",learner)
    assert((project~=nil)==available and (gap>=.08)==available)
    local _,menu=draw(open(settled,teacher))
    if available then
        local choice=copy(project);choice.available=false
        assert(menu:find("новое действие открыто",1,true))
        assert(School.outcome(raw,{{flow="project",quote=choice}})=="Курс завершён. Урок пока недоступен.")
    else
        assert(menu:find("Курс завершён. Урок пока недоступен.",1,true) and not menu:find("новое действие открыто",1,true))
    end
    assert(E.Save.boundary_stamp(settled)==status)
    print("COURSE AVAILABILITY COPY",seed,finished_year,teacher,learner,gap,available)
end
course_access(1047290,127,93,109,129,false)
course_access(1466206,117,75,76,119,true)

-- Two natural, simultaneously available school programs may share a price and
-- a name. The ordinary Projects list must distinguish their real recipients
-- before opening either detail. Reading every page does not advance time.
do
    local w=assert(W.new_standard(1466206,true,true))
    while w.meta.year<133 do w=ordinary_stop(w) end
    assert(w.meta.year==133)
    local stamp=assert(E.Save.boundary_stamp(w))
    local s=open(w,75)
    local visited,targets={},{}
    while not visited[s.projects_sheet.page] do
        visited[s.projects_sheet.page]=true
        local buttons,labels=draw(s)
        for _,item in ipairs(s.projects_sheet.visible) do
            local q=item.quote
            if q.family=="outreach_program" and q.available then
                local label="Выездное обучение → регион "..q.destination
                assert(labels:find(label,1,true),"same-price course lacks actual recipient: "..label)
                assert(not targets[q.destination] and q.cost==6)
                targets[q.destination]=true
            end
        end
        if not buttons.projects_next then break end
        press(s,"projects_next")
    end
    assert(targets[76] and targets[91] and E.Save.boundary_stamp(w)==stamp)
    print("SCHOOL LIST RECIPIENTS", w.meta.seed,w.meta.year,75,76,91)
end

-- The learner can support a local subject while the same topic is not
-- ready for joint work. Explain only the real, still-live lesson edge.
do
    local function run_to(w,y)
        while w.meta.year<y do w=ordinary_stop(w) end
        assert(w.meta.year==y)
        return w
    end
    local w=run_to(assert(W.new_standard(1466206,true,true)),133)
    local base=assert(E.Save.boundary_stamp(w))
    local function take(world,region,family,destination)
        local q=assert(teaching_offer(world,region,family,destination))
        return finished(assert(T.support_project(world,q,save)),family)
    end
    local taught=take(w,75,"outreach_program",76)
    local lesson
    taught,lesson=take(taught,75,"outreach_lesson",76)
    local studied=take(w,75,"research")
    studied=take(studied,75,"dissemination",76)
    assert(taught.meta.year==136 and studied.meta.year==136 and lesson.data.id=="project_2")
    local taught_stamp=assert(E.Save.boundary_stamp(taught))
    local elder,learner=E.Civilization.region(taught,75),E.Civilization.region(taught,76)
    assert(elder.science.institute==1 and learner.science.institute==1
        and elder.science.focus=="information" and learner.science.focus=="information")
    local hint="С регионом 75: для совместной информатики нужна эпоха «Планетарная энергетика»."
    local panel=open(taught,76)
    local _,shown=draw(panel)
    assert(shown:find(hint,1,true),"learner needs the actual joint-Informatics requirement")
    assert(shown:find("Информатика",1,true) and shown:find("10 ЭХО",1,true))
    assert(not teaching_offer(taught,76,"joint_research",75))
    local _,control=draw(open(studied,76))
    assert(not control:find(hint,1,true),"a knowledge transfer is not a teaching link")
    local _,teacher=draw(open(taught,75))
    assert(not teacher:find(hint,1,true),"only the learner can open this work")
    -- Isolate the exact threshold on disposable snapshots. These are UI
    -- guard cases, not observed historical transitions: change only the era.
    local function actor(world)
        for _,v in ipairs(world.civilization.societies) do
            if v.id==learner.civilization_id then return v end
        end
    end
    assert(actor(taught).technology.era==0)
    local level=require("scripts.research_readiness").INFORMATION_RESUME_ERA
    for era=level-1,level do
        local boundary=copy(taught)
        actor(boundary).technology.era=era
        local _,menu=draw(open(boundary,76))
        assert((menu:find(hint,1,true)~=nil)==(era<level))
        local quote=teaching_offer(boundary,76,"joint_research",75)
        assert((quote~=nil)==(era==level))
        if quote then assert(quote.field=="information" and quote.mentorship==lesson.data.id) end
    end
    assert(E.Save.boundary_stamp(taught)==taught_stamp and E.Save.boundary_stamp(w)==base)
    taught,studied=run_to(taught,166),run_to(studied,166)
    local work=assert(teaching_offer(taught,76,"joint_research",75))
    assert(work.mentorship==lesson.data.id and work.field=="engineering"
        and work.cost==0 and work.materials==.08 and work.partner_materials==.04)
    assert(not teaching_offer(studied,76,"joint_research",75))
    panel=open(taught,76)
    local _,ready=draw(panel)
    assert(not ready:find(hint,1,true) and ready:find("Совместное исследование",1,true))
    choose(panel,"joint_research")
    local buttons,card=draw(panel)
    assert(buttons.projects_confirm and card:find("Общая тема: Инженерия.",1,true)
        and card:find("ученик 0,08 ед., наставник 0,04 ед.",1,true))
    print("JOINT INFORMATION ERA READOUT",taught.meta.seed,136,76,75,166,work.field,work.cost,work.materials,work.partner_materials)
end
