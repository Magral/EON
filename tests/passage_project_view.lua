-- LuaJIT real pair (seed 87867631): normal project started y488; two future
-- supply records will open treaty alternatives after y492. GUI nodes are mocks.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local P=require "scripts.strategic_project_panel"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local files={}
sys={get_save_file=function(_,slot)return slot end,
    save=function(p,w)files[p]=copy(w);return true end,
    load=function(p)return copy(files[p]) end}
vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
gui={set_size=function()end,set_line_break=function()end}
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end
local function host(w,r)
    local cam={mode="orbit",x=2.41,z=-8.2,drag={}}
    return {world=w,world_index=1,selected_region=r,turn_clock=true,view="map",
        layer="biome",paused=true,pixel_job={world=w,cam=cam},pixel_paint={cam=cam}}
end
local function draw(s)
    local actions,text={},{}
    local g={width=1200,height=540,margin=21.6,side_left=853.6,side_width=324.8}
    s.buttons={}
    P.draw(s,g,{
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
    for _,button in ipairs(s.buttons) do actions[button.action]=true end
    return actions,table.concat(text," ")
end
local function press(s,action,persist)
    assert(P.action(s,action,persist or function()error("unexpected write")end))
end
local function seek(w,year)
    for _=1,140 do
        if w.meta.year>=year and not w.creator.pending then
            local r=T.status(w)
            if not r or r.phase~="seeking" then return w end
        end
        local r=T.status(w)
        if not r or r.phase~="seeking" then
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
            elseif r and r.phase=="choice" and r.choice_kind=="community" then
                w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
            end
            r=assert(T.start(w))
        end
        if r.phase=="seeking" then w=assert(T.advance_detached(w,function()return true end)) end
    end
    error("ordinary turn did not reach requested stop")
end
local w=assert(W.new_standard(87867631,true,true))
assert(not draw(host(w,60)).projects_open)
if not T.passage_offers then
    print("PASS without Treaties domain")
    return
end
while w.meta.year<488 do
    local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local quote
for _,q in ipairs(T.strategic_offers(w,60)) do if q.family=="partnership" then quote=q end end
assert(quote and quote.destination==59 and #T.passage_offers(w,60)==0)
w=seek(assert(T.support_project(w,quote,function()return true end)),492)
assert(w.meta.year==492 and w.planet.climate.season_index==1)
local before=stamp(w)
assert(E.Save.save(w,"same-world"))
local function run(kind)
    local s=host(assert(E.Save.load("same-world")),60)
    local old=s.world
    local echo=old.creator.influence
    local slots=0
    local function save(nextw,slot)
        assert(nextw~=s.world and slot==1);slots=slots+1
        return E.Save.save(nextw,kind)
    end
    assert(draw(s).projects_open)
    press(s,"projects_open")
    local opts,labels=draw(s)
    assert(opts.projects_pick_1 and opts.projects_pick_2 and labels:find("Поставка материалов",1,true)
        and labels:find("Занятия: Энергетика · регион 59",1,true))
    local first
    for i,rec in ipairs(s.projects_sheet.visible) do if rec.quote.kind==kind then first=i;break end end
    press(s,"projects_pick_"..assert(first))
    local offer,text=draw(s)
    assert(offer.projects_confirm)
    assert(text:find("Подпись бесплатна.",1,true)
        and text:find("только один договор",1,true))
    if kind=="materials" then
        assert(text:find("Сейчас можно заказать до 0,3 ед. материалов.",1,true)
            and text:find("0,12 ед. из казны покупателя.",1,true))
    else
        assert(text:find("Сейчас можно назначить занятия",1,true)
            and text:find("0,08 ед. материалов у гостей, 0,04 у хозяев.",1,true))
    end
    local expected=kind=="materials" and "Из региона 59 в поселение региона 60"
        or "Ученики региона 60 · университет региона 59"
    assert(text:find(expected,1,true))
    assert(stamp(old)==before)
    press(s,"turn_go")
    press(s,"projects_confirm",function()return false end)
    assert(s.world==old and stamp(old)==before and s.projects_sheet.error)
    press(s,"projects_confirm",save)
    assert(s.projects_sheet.result.kind=="passage_signed" and #T.passage_journal(s.world)==1)
    local next_step,signed=draw(s)
    assert(next_step.projects_signed_work and signed:find("К НАЗНАЧЕНИЮ",1,true))
    assert(signed:find("Работа ещё не назначена.",1,true))
    assert(s.world.meta.year==492 and s.world.creator.influence==echo)
    local signed_stamp=stamp(s.world)
    local false_receipt=copy(s.projects_sheet.result)
    false_receipt.data.other="wrong-settlement"
    local actual=s.projects_sheet.result
    s.projects_sheet.result=false_receipt
    assert(not draw(s).projects_signed_work)
    press(s,"projects_signed_work")
    assert(s.projects_sheet.result==false_receipt and not s.projects_sheet.quote)
    s.projects_sheet.result=actual
    local revised=host(copy(s.world),60)
    local _,soc=E.Civilization.region(revised.world,60)
    local _,partner=E.Civilization.region(revised.world,59)
    local relation=assert(E.Politics.relation(revised.world,soc.id,partner.id))
    relation.treaty="war"
    draw(revised)
    press(revised,"projects_open")
    assert(revised.projects_sheet)
    revised.projects_sheet.result=actual
    assert(not draw(revised).projects_signed_work)
    press(revised,"projects_signed_work")
    assert(revised.projects_sheet.result==actual and not revised.projects_sheet.quote)
    press(s,"projects_signed_work")
    assert(stamp(s.world)==signed_stamp and s.projects_sheet.quote.command=="use"
        and not s.projects_sheet.result and slots==1 and #T.passage_journal(s.world)==1)
    local right=T.passage_rights(s.world)[1]
    assert(right.mode==kind and right.to==60 and right.from==59)
    local cmd,price=draw(s)
    assert(cmd.projects_confirm and price:find("не списывает ресурсы",1,true))
    press(s,"projects_confirm",save)
    local _,armed=draw(s)
    assert(armed:find("Назначено на 493 год. Работа ещё не состоялась.",1,true))
    assert(s.projects_sheet.result.kind=="passage_planned" and s.world.meta.year==492
        and s.world.creator.influence==echo and #s.world.civilization.politics.trade_routes==#old.civilization.politics.trade_routes)
    press(s,"projects_confirm")
    assert(slots==2 and #T.passage_journal(s.world)==2 and s.pixel_job.world==s.world and s.pixel_job.cam.x==2.41)
    local loaded=assert(E.Save.load(kind))
    local planned_stamp=stamp(loaded)
    assert(planned_stamp==stamp(s.world))
    -- Same persisted order: keep it in one branch, explicitly cancel in the other.
    local fork=host(assert(E.Save.load(kind)),60)
    draw(fork);press(fork,"projects_open");draw(fork)
    local cancel
    for i,rec in ipairs(fork.projects_sheet.visible) do
        if rec.flow=="passage_act" and rec.quote.command=="close" then cancel=i;break end
    end
    press(fork,"projects_pick_"..assert(cancel))
    local menu,warning=draw(fork)
    assert(menu.projects_confirm and warning:find(kind=="materials" and "Поставка на 493-й год отменится."
        or "Занятия на 493-й год отменятся.",1,true)
        and warning:find("Тот же обмен не даст нового договора.",1,true),warning)
    assert(stamp(fork.world)==planned_stamp and fork.world.meta.year==492)
    press(fork,"projects_confirm",function(nextw)
        assert(nextw.meta.year==492 and nextw.creator.influence==echo)
        return E.Save.save(nextw,kind.."-cancelled")
    end)
    assert(fork.projects_sheet.result.kind=="passage_ended" and #T.passage_actions(fork.world,60)==0)
    local cancelled=seek(assert(E.Save.load(kind.."-cancelled")),493)
    local cp=T.status(cancelled)
    if cp and cp.phase=="choice" and cp.choice_kind=="community" then
        cancelled=assert(T.resolve_community(cancelled,cp.choice_id,"delegate",function()return true end))
    end
    assert(#T.passage_actions(cancelled,60)==0 and #T.passage_rights(cancelled)==0)
    for _,q in ipairs(T.passage_offers(cancelled,60)) do assert(q.project~=right.id:match("^passage/(.+)$")) end
    for _,receipt in ipairs(T.passage_journal(cancelled)) do
        assert(receipt.kind~="passage_traded" and receipt.kind~="passage_trained")
    end
    assert(stamp(assert(E.Save.load(kind)))==planned_stamp)
    local done=seek(loaded,493)
    local phase=T.status(done)
    if phase and phase.phase=="choice" and phase.choice_kind=="community" then
        assert(not draw(host(done,60)).projects_open)
        done=assert(T.resolve_community(done,phase.choice_id,"delegate",function()return true end))
    end
    assert(done.meta.year==cancelled.meta.year
        and done.planet.climate.season_index==cancelled.planet.climate.season_index)
    -- With work already performed, the same control must not say it is still pending.
    local later=host(done,60)
    draw(later);press(later,"projects_open");draw(later)
    local close
    for i,rec in ipairs(later.projects_sheet.visible) do
        if rec.flow=="passage_act" and rec.quote.command=="close" then close=i;break end
    end
    press(later,"projects_pick_"..assert(close))
    local later_buttons,later_text=draw(later)
    assert(later_buttons.projects_confirm and later_text:find("Новые работы по договору станут недоступны.",1,true)
        and not later_text:find("отменится",1,true) and not later_text:find("отменятся",1,true))
    local _,used=E.Civilization.region(done,60)
    local _,retained=E.Civilization.region(cancelled,60)
    if kind=="materials" then assert(math.abs(retained.treasury-used.treasury-.12)<1e-10)
    else
        local got
        for _,receipt in ipairs(T.passage_journal(done)) do
            if receipt.kind=="passage_trained" then got=receipt.data.measure.work end
        end
        assert(got and math.abs(used.science.progress.energy-retained.science.progress.energy-got)<1e-10)
    end
    local next_action
    for _,q in ipairs(T.passage_actions(done,60)) do
        if q.command=="use" and q.kind==kind then next_action=q;break end
    end
    assert(next_action and next_action.expires==495)
    print("KEPT VS CANCELLED",kind,done.meta.year,done.planet.climate.season_index,
        next_action.available,next_action.work_reason,retained.treasury-used.treasury,
        used.science.progress.energy-retained.science.progress.energy)
    local after=host(done,60)
    assert(draw(after).projects_open)
    press(after,"projects_open")
    local _,answer=draw(after)
    for _,receipt in ipairs(T.passage_journal(done)) do
        print("PASSAGE RECEIPT",kind,receipt.kind,receipt.year,receipt.region_id)
    end
    print("PASSAGE UI READOUT",kind,T.status(done).phase,answer)
    if kind=="materials" then
        assert(answer:find("ПОСТАВКА ПОЛУЧЕНА",1,true) and answer:find("Из 59 в 60 получено",1,true))
    else
        assert(answer:find("ЗАНЯТИЯ ПРОШЛИ",1,true) and answer:find("Энергетика: получены дополнительные знания.",1,true))
    end
    print("TREATY VIEW",kind,"y492 sign/schedule; y493",answer)
end
run("materials")
run("schools")
print("PASS: real treaty alternatives, effect only after a turn, correct route, save rollback, read-only view")

-- A real trade credential can present several subjects at the same host.
-- Name the actual subject before the player uses up the shared signature.
do
    local function step(world)
        local r=assert(T.start(world))
        while r.phase=="seeking" do world,r=T.advance_detached(world,function()return true end);assert(world,r) end
        if r.phase=="choice" and r.choice_kind=="creator" then
            assert(E.Creator.choose(world,r.choice_id,"observe"));E.Chronicle.collect(world)
        elseif r.phase=="choice" and r.choice_kind=="community" then
            world=assert(T.resolve_community(world,r.choice_id,"delegate",function()return true end))
        end
        return world
    end
    local function at(world,year)
        for _=1,800 do
            if world.meta.year>=year then assert(world.meta.year==year);return world end
            world=step(world)
        end
        error("ordinary turn did not reach trade comparison")
    end
    local initial=at(assert(W.new_standard(15050,true,true)),449)
    local project
    for _,q in ipairs(T.strategic_offers(initial,11)) do
        if q.family=="partnership" and q.destination==12 and q.available then project=q;break end
    end
    local paid=at(assert(T.support_project(initial,assert(project),function()return true end)),452)
    local control=at(initial,452)
    assert(#T.passage_offers(control,11)==0 and #T.passage_actions(control,11)==0)
    local before_paid=stamp(paid)
    local s=host(paid,11)
    assert(draw(s).projects_open)
    press(s,"projects_open")
    local visited,seen={},{}
    local names={energy="Энергетика",biology="Биология",information="Информатика",engineering="Инженерия"}
    while not visited[s.projects_sheet.page] do
        local page=s.projects_sheet.page
        visited[page]=true
        local actions,labels=draw(s)
        for _,item in ipairs(s.projects_sheet.visible) do
            local q=item.quote
            if item.flow=="passage_sign" and q.kind=="schools" and q.destination==12 then
                local label="Занятия: "..names[q.field].." · регион 12"
                assert(labels:find(label,1,true) and not seen[q.field],"missing distinct subject: "..label)
                seen[q.field]=true
                if q.field=="energy" then assert(not q.work_possible and q.work_reason=="guest_energy_grid")
                else assert(q.work_possible and not q.work_reason) end
            end
        end
        if not actions.projects_next then break end
        press(s,"projects_next")
    end
    for f in pairs(names) do assert(seen[f],f) end
    assert(stamp(paid)==before_paid)
    print("SCHOOL TREATY SUBJECTS",paid.meta.seed,paid.meta.year,11,12,4)
end

-- Natural 69651375, ordinary Turn: a route can yield a signed right without
-- a usable order. Keep the current supplier reason visible on that receipt.
do
    local function step(world)
        local r=assert(T.start(world))
        while r.phase=="seeking" do world,r=T.advance_detached(world,function()return true end);assert(world,r) end
        if r.phase=="choice" and r.choice_kind=="creator" then
            assert(E.Creator.choose(world,r.choice_id,"observe"));E.Chronicle.collect(world)
        elseif r.phase=="choice" and r.choice_kind=="community" then
            world=assert(T.resolve_community(world,r.choice_id,"delegate",function()return true end))
        end
        return world
    end
    local function at(world,year)
        for _=1,800 do
            if world.meta.year>=year then assert(world.meta.year==year,world.meta.year);return world end
            world=step(world)
        end
        error("ordinary turn did not reach blocked procurement")
    end
    local seed,region,dest=69651375,65,66
    local w=at(assert(W.new_standard(seed,true,true)),470)
    local project
    for _,q in ipairs(T.strategic_offers(w,region)) do
        if q.family=="partnership" and q.destination==dest and q.available then project=q end
    end
    w=at(assert(T.support_project(w,assert(project),function()return true end)),474)
    assert(w.meta.year==474)
    local before,s=stamp(w),host(w,region)
    draw(s);press(s,"projects_open")
    local found
    for _=1,10 do
        local buttons=draw(s)
        for i,row in ipairs(s.projects_sheet.visible) do
            if row.flow=="passage_sign" and row.quote.kind=="materials" and row.quote.destination==dest then
                local q=row.quote
                assert(not q.consent and not q.work_possible and q.work_reason=="supplier_stock" and q.price==.12)
                press(s,"projects_pick_"..i);found=true;break
            end
        end
        if found or not buttons.projects_next then break end
        press(s,"projects_next")
    end
    assert(found)
    local blocker="У поставщика сейчас нет излишка материалов."
    local actions,before_sign=draw(s)
    assert(actions.projects_confirm and before_sign:find(blocker,1,true))
    press(s,"projects_confirm",function(nextw)
        assert(nextw.meta.year==474 and nextw.creator.influence==w.creator.influence)
        local buyer,b=E.Civilization.region(w,region)
        local vendor,h=E.Civilization.region(w,dest)
        local bb,bs=E.Civilization.region(nextw,region)
        local vv,hs=E.Civilization.region(nextw,dest)
        assert(buyer.materials==bb.materials and vendor.materials==vv.materials
            and b.treasury==bs.treasury and h.treasury==hs.treasury)
        return E.Save.save(nextw,"material-right")
    end)
    assert(s.projects_sheet.result.kind=="passage_signed" and #T.passage_journal(s.world)==1)
    local btn,memo=draw(s)
    assert(memo:find("ДОГОВОР ПОДПИСАН",1,true) and not btn.projects_signed_work)
    assert(memo:find("Право действует до 477 года.",1,true) and memo:find(blocker,1,true))
    local actual=s.projects_sheet.result
    local wrong=copy(actual);wrong.data.other="unrelated";s.projects_sheet.result=wrong
    local gone,wrong_note=draw(s)
    assert(not gone.projects_signed_work and not wrong_note:find(blocker,1,true))
    s.projects_sheet.result=actual
    press(s,"projects_signed_work")
    assert(s.projects_sheet.result==actual and not s.projects_sheet.quote)
    press(s,"projects_list")
    local blocked_row
    for _=1,10 do
        local buttons,labels=draw(s)
        for i,row in ipairs(s.projects_sheet.visible) do
            local q=row.quote
            if row.flow=="passage_act" and q.command=="use" and q.id==actual.data.id then
                assert(q.available==false and q.work_possible==false and q.work_reason=="supplier_stock")
                assert(buttons["projects_pick_"..i] and labels:find("РАБОТА ПОКА НЕДОСТУПНА · ПРИЧИНА ›",1,true))
                press(s,"projects_pick_"..i);blocked_row=true;break
            end
        end
        if blocked_row or not buttons.projects_next then break end
        press(s,"projects_next")
    end
    assert(blocked_row and s.projects_sheet.quote.id==actual.data.id)
    local blocked,detail=draw(s)
    assert(not blocked.projects_confirm and blocked.projects_list and detail:find(blocker,1,true)
        and detail:find("Поставка пока недоступна.",1,true) and not detail:find("если условия сохранятся",1,true))
    press(s,"projects_confirm")
    assert(stamp(s.world)==stamp(assert(E.Save.load("material-right"))) and stamp(w)==before)
    print("BLOCKED PROCUREMENT RECEIPT",seed,474,region,dest,477,"supplier_stock")
end

local PV=require "scripts.passage_project_view"
local function read(kind,key,a,possible,flow,plan)
    local q={kind=kind,work_reason=key,available=a,work_possible=possible,command="use",plan=plan,
        amount=.3,price=.12}
    return PV.blocked_work(flow,q),PV.describe(q,flow).aim
end
local _,materials=read("materials","buyer_stock",false,false,"passage_act")
local _,schools=read("schools","guest_energy_grid",false,false,"passage_act")
assert(materials=="Поставка пока недоступна." and schools=="Занятия пока недоступны.")
for _,q in ipairs({{"materials","future_unknown"},{"schools","buyer_stock"},{"materials","guest_stock"}}) do
    local why,aim=read(q[1],q[2],false,false,"passage_act")
    assert(not why and not aim:find("пока недоступ",1,true) and not aim:find("если условия",1,true))
    assert(not PV.work_limit({kind=q[1],work_reason=q[2]}))
end
local why,plan=read("materials","supplier_stock",false,false,"passage_act",{year=495})
assert(not why and plan=="Работа уже назначена. Результат появится только после хода.")
local active,forecast=read("materials",nil,true,true,"passage_act")
assert(not active and forecast:find("если условия сохранятся",1,true))
assert(not read("materials","supplier_stock",false,false,"passage_sign"))
print("PASSAGE WORK READOUT reason known and right kind; unknown/future terms, plans and signature stay separate")
