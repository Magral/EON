-- LuaJIT/Lua 5.1. Real turn and save logic; UI nodes are in-memory, not visual acceptance.
-- Optional arg points at the separate UI checkout while testing before integration.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local P=assert(loadfile((arg[1] or ".").."/scripts/strategic_project_panel.lua"))()
local UI=assert(loadfile((arg[1] or ".").."/scripts/civilization_turn_ui.lua"))()
local save_data={}
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
sys={get_save_file=function(_,slot)return slot end,
    save=function(p,w)save_data[p]=copy(w);return true end,
    load=function(p)return copy(save_data[p]) end}
vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
gui={set_size=function()end,set_line_break=function()end}
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function host(w,r)
    local cam={mode="ground",x=2.41,z=-8.2,drag={}}
    return {world=w,world_index=1,selected_region=r,turn_clock=true,view="map",
        layer="biome",paused=true,pixel_job={world=w,cam=cam},pixel_paint={cam=cam}}
end
local function draw(s,width,height)
    local nav,writes={},{buttons={},texts={}}
    local g={width=width,height=height,margin=math.max(14,width*.018)}
    g.side_left=g.margin+.67*width+28;g.side_width=math.max(180,width-.67*width-2*g.margin-28)
    s.buttons={}
    P.draw(s,g,{
        box=function(_,x,y,w,h)return {x=x,y=y,w=w,h=h}end,
        text=function(_,x,y,v)
            assert(type(v)=="string" and x>=0 and x<=width and y>=0 and y<=height)
            writes.texts[#writes.texts+1]=v;return {}
        end,
        button=function(_,x,y,w,h,_,id)
            assert(x-w*.5>=0 and x+w*.5<=width and y-h*.5>=0 and y+h*.5<=height)
            s.buttons[#s.buttons+1]={action=id};writes.buttons[id]={x=x,y=y,w=w,h=h}
        end,
        colors={},
    })
    for _,button in ipairs(s.buttons) do nav[button.action]=true end
    return nav,writes
end
local function press(s,action,persist)
    assert(P.action(s,action,persist or function()error("unexpected write")end))
end
local w=assert(W.new_standard(87867631,true,true))
assert(not draw(host(w,95),1200,540).projects_open)
if not T.strategic_offers then
    print("PASS without strategic domain: no false offer")
    return
end
local saw_creator,saw_community
local function next_stop(world)
    local r=assert(T.start(world))
    while r.phase=="seeking" do
        local a,b=T.advance_detached(world,function()return true end)
        assert(a,b);world,r=a,b
    end
    if r.phase=='choice' then
        local s=host(world,95)
        assert(not draw(s,1200,540).projects_open)
        if r.choice_kind=='creator' then
            saw_creator=true
            assert(E.Creator.choose(world,r.choice_id,'observe'));E.Chronicle.collect(world)
        elseif r.choice_kind=='community' then
            saw_community=true
            local a,b=T.resolve_community(world,r.choice_id,'delegate',function()return true end)
            assert(a,b);world=a
        else error('unexpected choice '..tostring(r.choice_kind)) end
    end
    return world,r
end
-- An ordinary new society can inspect its goal before it has a school.
local early=assert(W.new_standard(1865790641,true,true))
local school,site
for i=1,21 do
    early=next_stop(early)
    for _,town in ipairs(early.civilization.settlements) do
        school=T.school_requirements(early,town.region_id)
        if school then site=town.region_id;break end
    end
    if school then break end
end
assert(school and not school.ready and early.meta.year==86 and site==58)
assert(school.population==60 and school.min_population==35 and school.min_materials==.8)
assert(#T.strategic_offers(early,site)==0)
assert(not T.available_plan_regions(early)[site] and not T.running_project_regions(early)[site])
local early_stamp=stamp(early)
local early_ui=host(early,site)
assert(draw(early_ui,1200,540).projects_open)
press(early_ui,"projects_open")
for _,width in ipairs({960,1200}) do
    local nav,drawn=draw(early_ui,width,540)
    local gathered=table.concat(drawn.texts,"\n")
    assert(nav.projects_close and not nav.projects_confirm and not nav.projects_pick_1)
    assert(gathered:find("УСЛОВИЯ ДЛЯ ПЕРВОЙ ШКОЛЫ",1,true)
        and gathered:find("Местные материалы: 0 / 0,8",1,true)
        and gathered:find("Школу открывает само поселение",1,true))
end
press(early_ui,"projects_close")
assert(stamp(early)==early_stamp and early.meta.year==86)

for n=1,24 do w=next_stop(w) end
assert(saw_creator and w.meta.year==222 and w.planet.climate.season_index==1)
if not saw_community then
    local c=assert(W.new_standard(1047290,true,true))
    for n=1,20 do
        c=next_stop(c)
        if saw_community then break end
    end
    assert(saw_community,"existing community check did not reach a real quote")
end
local base=stamp(w)
assert(E.Save.save(w,"same-world"))
local function run(region,family,cost)
    local start=assert(E.Save.load("same-world"))
    local s=host(start,region)
    local cam=s.pixel_job.cam
    local phase=T.status(start).phase
    assert(draw(s,960,540).projects_open and draw(s,1200,540).projects_open and UI.ready(s))
    press(s,"projects_open")
    assert(s.projects_sheet and not cam.drag and not UI.ready(s))
    local function choose_family()
        for _=1,8 do
            local page=draw(s,1200,540)
            assert(page.projects_block and page.projects_pick_1 and not page.projects_confirm)
            for i,card in ipairs(s.projects_sheet.visible) do
                if card.flow=="project" and card.quote.family==family then
                    press(s,"projects_pick_"..i)
                    return
                end
            end
            if not page.projects_next then break end
            press(s,"projects_next")
        end
        error("missing strategic card: "..family)
    end
    choose_family()
    assert(s.projects_sheet.quote.family==family and s.projects_sheet.quote.cost==cost)
    for _,width in ipairs({1200,960}) do
        local buttons,art=draw(s,width,540)
        local text=table.concat(art.texts," ")
        assert(buttons.projects_confirm and text:find("из местного запаса",1,true))
        assert(not text:find("0,08",1,true) and not text:find("0,04",1,true))
        local row=art.buttons.projects_confirm
        for _,id in ipairs({"projects_list","projects_close"}) do
            local side=art.buttons[id]
            assert(side.y==row.y and math.abs(side.x-row.x)>(side.w+row.w)*.5)
        end
        if family=="research" then
            assert(text:find("Биология",1,true))
            assert(text:find("Научная школа · регион 44",1,true) or text:find("Университет · регион 44",1,true))
            assert(text:find("получит дополнительные знания",1,true))
        else
            assert(text:find("Поселения регионов 60 и 59",1,true))
            assert(text:find("Записанная поставка: пища, из 60 в 59 · год 222",1,true))
            assert(text:find("Если состоятся новые поставки",1,true))
        end
    end
    -- Stale/malformed references must not be interpreted as a known local
    -- institution or as a confirmed trading partner.
    local quote=s.projects_sheet.quote
    local broken=copy(quote)
    if family=="research" then broken.town="not-a-current-settlement"
    else broken.other="not-a-current-settlement" end
    s.projects_sheet.quote=broken
    local _,unknown=draw(s,1200,540)
    local text=table.concat(unknown.texts," ")
    if family=="research" then
        assert(not text:find("Научная школа",1,true) and not text:find("Университет",1,true))
    else
        assert(not text:find("Поселения регионов 60 и 59",1,true) and not text:find("Записанная поставка",1,true))
    end
    s.projects_sheet.quote=quote
    draw(s,1200,540)
    for _,action in ipairs({"turn_go","view_creator","view_worlds","creator_choice_1_observe","projects_block"}) do press(s,action) end
    assert(stamp(s.world)==base and s.world==start and s.selected_region==region)
    assert(cam.x==2.41 and cam.z==-8.2)
    press(s,"projects_confirm",function()return false,"test_error"end)
    assert(stamp(s.world)==base and s.world==start and s.projects_sheet.error)
    press(s,"projects_close")
    assert(s.projects_sheet==nil and s.pixel_job.cam==cam and UI.ready(s))
    draw(s,1200,540);press(s,"projects_open");choose_family()
    local writes=0
    press(s,"projects_confirm",function(candidate,slot)
        assert(candidate~=start and slot==1)
        writes=writes+1
        return E.Save.save(candidate,family)
    end)
    local loaded=assert(E.Save.load(family))
    local r=assert(T.strategic_journal(loaded)[1])
    assert(r.kind=="strategic_supported" and r.data.family==family and r.region_id==region
        and r.year==222 and loaded.planet.climate.season_index==1 and T.status(loaded).phase==phase)
    assert(math.abs(loaded.creator.influence-(start.creator.influence-cost))<1e-10)
    assert(stamp(s.world)==stamp(loaded) and stamp(start)==base
        and s.pixel_job.world==s.world and s.pixel_job.cam==cam and s.selected_region==region)
    assert(not draw(s,1200,540).projects_confirm and s.projects_sheet.result.ref==r.ref)
    press(s,"projects_confirm")
    assert(writes==1 and stamp(s.world)==stamp(loaded))
    press(s,"projects_close")
    assert(s.projects_sheet==nil and UI.ready(s) and draw(s,1200,540).projects_open)
    assert(draw(host(loaded,region),1200,540).projects_open)
    local stop
    local count=0
    while loaded.meta.year<227 do loaded,stop=next_stop(loaded);count=count+1;assert(count<20)end
    local rows=T.strategic_journal(loaded);local last=rows[#rows]
    assert(last and last.data.family==family and last.region_id==region and last.kind~="strategic_supported")
    if family=="research" then
        assert(last.kind=="strategic_finished" and last.data.field=="biology")
        assert(E.Save.save(loaded,"research-completed"))
        local restored=assert(E.Save.load("research-completed"))
        local old_stamp=stamp(restored)
        local outcome=host(restored,region)
        assert(draw(outcome,960,540).projects_open)
        press(outcome,"projects_open")
        for _,width in ipairs({960,1200}) do
            local buttons,art=draw(outcome,width,540)
            local read=table.concat(art.texts," ")
            assert(read:find("ИССЛЕДОВАНИЕ ЗАВЕРШЕНО",1,true)
                and read:find("Тема: Биология.",1,true) and not buttons.projects_confirm)
        end
        press(outcome,"projects_close")
        assert(stamp(restored)==old_stamp and outcome.selected_region==region)
        -- The family alone cannot turn an incomplete legacy/mismatched
        -- receipt into a named research outcome.
        for _,remove in ipairs({
            function(e) e.data.stage=nil end,
            function(e) e.data.actor="other_society" end,
            function(e) e.data.measure.reason=nil end,
        }) do
            local uncertain=copy(restored)
            local journal=uncertain.chronicle.strategic_projects.journal
            remove(journal[#journal])
            local h=host(uncertain,region)
            assert(draw(h,960,540).projects_open)
            press(h,"projects_open")
            local _,art=draw(h,960,540)
            local read=table.concat(art.texts," ")
            assert(read:find("ПОСЛЕДНЯЯ ЗАПИСЬ",1,true)
                and not read:find("ИССЛЕДОВАНИЕ ЗАВЕРШЕНО",1,true)
                and not read:find("Тема: Биология.",1,true))
        end
    end
    print("UI DOMAIN",w.meta.seed,region,r.data.family,cost,r.year,last.kind,last.year,last.data.completed)
end
run(44,"research",10)
run(60,"partnership",8)
-- Two unrelated approved orders can run in the same settlement. They
-- must both remain findable after save/load and without advancing the turn.
local mature=assert(E.Save.load("same-world"))
while mature.meta.year<491 do mature=next_stop(mature) end
assert(mature.meta.year==491 and T.status(mature).event_id==368)
local function order(world,family)
    for _,q in ipairs(T.strategic_offers(world,59)) do
        if q.family==family and q.available then
            return assert(T.support_project(world,q,function()return true end))
        end
    end
    error("missing natural quote: "..family)
end
local alone=order(mature,"partnership")
local parallel=order(alone,"workshop_program")
assert(E.Save.save(parallel,"parallel-works"))
parallel=assert(E.Save.load("parallel-works"))
assert(#T.running_projects(parallel,59)==2 and T.running_project_regions(parallel)[59])
local saved=stamp(parallel)
for _,width in ipairs({960,1200}) do
    local h=host(parallel,59)
    assert(draw(h,width,540).projects_open)
    press(h,"projects_open")
    assert(draw(h,width,540).projects_active_open)
    press(h,"projects_active_open")
    local buttons,art=draw(h,width,540)
    local combined=table.concat(art.texts," ")
    assert(combined:find("Поддержка обмена · регион 60",1,true)
        and combined:find("Практическая мастерская",1,true)
        and combined:find("СРОК: 495-Й ГОД",1,true)
        and combined:find("СРОК: 494-Й ГОД",1,true))
    assert(buttons.projects_list and not buttons.projects_confirm and not buttons.projects_pick_1)
    press(h,"projects_confirm");press(h,"projects_pick_1")
    assert(h.projects_sheet.active_page==1 and not h.projects_sheet.quote)
    press(h,"projects_list")
    assert(draw(h,width,540).projects_active_open)
    press(h,"projects_close")
    assert(h.selected_region==59 and stamp(h.world)==saved)
end
local function single(world,family)
    local rows=T.running_projects(world,59)
    assert(#rows==1 and rows[1].family==family and T.running_project_regions(world)[59])
    local h=host(world,59)
    assert(draw(h,960,540).projects_open)
    press(h,"projects_open")
    local buttons,art=draw(h,960,540)
    assert(not buttons.projects_active_open and table.concat(art.texts," "):find("В РАБОТЕ:",1,true))
end
single(alone,"partnership")
local expired=copy(parallel)
expired.chronicle.strategic_projects.active[2].deadline=expired.meta.year
assert(#T.strategic_active(expired)==2)
single(expired,"partnership")
local lost=copy(parallel)
local missing=lost.chronicle.strategic_projects.active[1].other
for _,t in ipairs(lost.civilization.settlements) do if t.id==missing then t.population=0 end end
assert(#T.strategic_active(lost)==2)
single(lost,"workshop_program")
print("PASS: real A/B quote support, one debit, no time on reads, rollback, restore, pending and concurrent works")
