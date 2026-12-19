-- Isolated GUI contract only; the EON Defold screen and real transactions
-- use the same presentation with Turn supplied by the actual game.
local UI=require "scripts.house_duty_panel"
local h={world={meta={year=120},planet={climate={season_index=1}},chronicle={sequence=17}}}
local q={family="workshop_retool",available=true,title="Оснастить производство",cost=0,materials=.2,region=75,technology_target={id="metallurgy",name="Металлургия",years=32}}
local p={quote=q,flow="project",region=75}
local one={id="actor1",name="Ориель",house_id="known",house_name="Номам",first_seen=100}
local two={id="actor2",name="Ориель",house_id="known",house_name="Номам",birth_year=108}
local four={id="actor4",name="Руан",house_id="known",house_name="Номам",birth_year=101}
local hand={key="h",stamp="sig",id="d",region=75,command="handoff",target="actor2",target_name="Ориель",target_birth_year=108}
local remove={key="r",stamp="sig",id="d",region=75,command="withdraw"}
local rows={{id="d",region=75,family="workshop_retool",title="Оснастить производство",house_name="Номам",
    person_name="Ориель",completed=0,work=1,deadline=122,handoffs={hand},withdraw=remove,
    terms={family=q.family,region=75,cost=0,materials=.2,paid=0,technology_target=q.technology_target}}}
local T={house_duty_candidates=function(_,x) assert(x==q);return {one,two,{},four,two} end,
    house_duties=function(_,r) assert(r==75);return rows end,act_on_house_duty=function() end}
local function never() error("read/leave changed the world") end
local function press(a,f) UI.action(h,p,a,T,f or never) end
local function draw(width)
    local nodes,raw={},{}
    local function text(_,x,y,v)
        assert(x>=0 and x<=width and y>=0 and y<=540 and type(v)=="string")
        raw[#raw+1]=v
    end
    local u={colors={},button=function(_,x,y,w,height,v,id)
        assert(x-w*.5>=0 and x+w*.5<=width and y-height*.5>=0 and y+height*.5<=540)
        for _,cmd in pairs(nodes) do
            if math.abs(cmd.y-y)<(cmd.h+height)*.5 then
                assert(math.abs(cmd.x-x)>=(cmd.w+w)*.5,"overlapping controls")
            end
        end
        nodes[id]={x=x,y=y,w=w,h=height,label=v}
    end}
    local function scene(_,_,_,height)return width*.5,270+height*.5,270-height*.5,math.min(620,width-36)end
    local function wrap(_,_,x,y,_,v)text(nil,x,y,v)end
    assert(UI.draw(h,p,{},u,T,scene,wrap,tostring,{title="Дело рода",site="Поселение региона 75"}))
    return nodes,table.concat(raw," ")
end
assert(#UI.choices(h,p,{family="research",available=true},T)==0)
assert(#UI.choices(h,p,q,{})==0 and #UI.rows(h,p,{})==0)
press("projects_duty_choose")
local list,terms=draw(960)
assert(terms:find("до 0.2 ед.",1,true) and terms:find("Назначение не расходует Эхо",1,true))
assert(terms:find("подготовка: «Металлургия»",1,true) and terms:find("не гарантировано",1,true))
assert(list.projects_duty_more and not list.projects_confirm and list.projects_duty_row_2.label:find("р. 108",1,true))
assert(list.projects_duty_row_1.label:find("запись 100",1,true))
press("projects_duty_row_2")
local picked=assert(UI.appointment(h,p,T))
assert(picked.house=="known" and picked.person=="actor2")
local step,selected=draw(1200)
assert(step.projects_confirm and draw(960).projects_confirm)
assert(selected:find("Ответственный: Ориель",1,true))
press("projects_duty_back")
assert(not p.duty_mode and not UI.appointment(h,p,T))
p.quote,p.flow=nil,nil
press("projects_duty_open");assert(draw(960).projects_duty_row_1)
press("projects_duty_row_1")
local active,shown=draw(960)
assert(active.projects_duty_handoff and shown:find("Уже потрачено: 0 Эхо · 0 ед.",1,true))
assert(shown:find("Оснащение усилит производство",1,true))
assert(not shown:find("Передал поручение",1,true))
rows[1].inherited={from=one,to=two,year=120}
local _,source=draw(960)
assert(source:find("Ориель  ·  р. 108",1,true)
    and source:find("Передал поручение: Ориель  ·  запись 100  ·  120-й год",1,true))
press("projects_duty_back");assert(draw(960).projects_duty_row_1)
press("projects_duty_row_1");press("projects_duty_handoff")
assert(draw(960).projects_duty_row_1 and not draw(960).projects_duty_apply)
press("projects_duty_row_1");assert(draw(960).projects_duty_apply)
press("projects_duty_apply",function(raw)assert(raw==hand);return false,"house_duty_save_failed"end)
local _,failed=draw(960);assert(failed:find("Поручение не изменено",1,true))
press("projects_duty_apply",function(raw) assert(raw==hand);return true end)
assert(p.duty_notice:find("Ориель",1,true))
assert(draw(960).projects_duty_row_1)
press("projects_duty_row_1");draw(960);press("projects_duty_withdraw")
local controls,caption=draw(960)
assert(controls.projects_duty_apply and caption:find("Выполненное останется",1,true))
press("projects_duty_apply",function(raw)assert(raw==remove);return true end)
assert(p.duty_notice=="Незавершённые работы сняты.")
-- A second family uses the same rows and contracted price, not the workshop drop.
q={family="partnership",available=true,title="Поддержка обмена",cost=8,materials=.04,region=75,destination=76}
p.quote,p.flow=q,"project"
press("projects_duty_back")
press("projects_duty_choose")
local _,bid=draw(960)
assert(bid:find("При назначении спишется 8 Эхо",1,true) and bid:find("0.04 ед. местных",1,true))
assert(bid:find("75 и 76",1,true) and bid:find("Подписание отдельно",1,true))
assert(not bid:find("Металлургия",1,true) and not bid:find("договор подписан",1,true))
press("projects_duty_row_1");assert(draw(1200).projects_confirm)
-- A live projection with no candidates does not expose a stale confirm/terms.
q.available=false
p.duty_cache=nil
local empty,no_bid=draw(960)
assert(not empty.projects_confirm and not empty.projects_duty_row_1)
assert(no_bid:find("нет подтверждённых кандидатов",1,true) and not no_bid:find("спишется",1,true))
press("projects_duty_back");p.quote,p.flow=nil,nil
rows={{id="d",region=75,family=q.family,title=q.title,house_name="Номам",person_name="Ориель",
    completed=1,work=2,deadline=124,handoffs={},withdraw=remove,
    terms={family=q.family,region=75,cost=q.cost,materials=q.materials,paid=.04,destination=76}}}
p.duty_cache=nil
press("projects_duty_open");draw(960);press("projects_duty_row_1")
local still,paid=draw(960)
assert(still.projects_duty_withdraw and not still.projects_duty_handoff)
assert(paid:find("Уже потрачено: 8 Эхо · 0.04 ед.",1,true) and paid:find("Этапов осталось: 1",1,true))
assert(paid:find("Передача недоступна",1,true) and paid:find("Подписание отдельно",1,true))
rows={};p.duty_cache=nil
local gone,not_live=draw(960)
assert(gone.projects_duty_back and not gone.projects_duty_withdraw)
assert(not_live:find("больше не действует",1,true) and not not_live:find("Уже потрачено",1,true))
assert(h.world.meta.year==120 and h.world.chronicle.sequence==17)
print("EON HOUSE DUTY PANEL PASS responsive choices, same-name people, explicit confirmation, stale write, keep/back, handoff and withdraw")
