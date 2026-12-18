-- Isolated GUI contract only; the EON Defold screen and real transactions
-- use the same presentation with Turn supplied by the actual game.
local UI=require "scripts.house_duty_panel"
local h={world={meta={year=120},planet={climate={season_index=1}},chronicle={sequence=17}}}
local q={family="workshop_retool",available=true,title="Оснастить производство",cost=0,materials=.2}
local p={quote=q,flow="project",region=75}
local one={id="actor1",name="Ориель",house_id="known",house_name="Номам",first_seen=100}
local two={id="actor2",name="Ориель",house_id="known",house_name="Номам",birth_year=108}
local four={id="actor4",name="Руан",house_id="known",house_name="Номам",birth_year=101}
local hand={key="h",stamp="sig",id="d",region=75,command="handoff",target="actor2",target_name="Ориель",target_birth_year=108}
local remove={key="r",stamp="sig",id="d",region=75,command="withdraw"}
local rows={{id="d",region=75,family="workshop_retool",title="Оснастить производство",house_name="Номам",
    person_name="Ориель",completed=0,work=1,deadline=122,handoffs={hand},withdraw=remove}}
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
    local function scene()return width*.5,430,110,math.min(620,width-36)end
    local function wrap(_,_,x,y,_,v)text(nil,x,y,v)end
    assert(UI.draw(h,p,{},u,T,scene,wrap,tostring,{title="Мастерская"}))
    return nodes,table.concat(raw," ")
end
assert(#UI.choices(h,p,{family="research",available=true},T)==0)
assert(#UI.choices(h,p,q,{})==0 and #UI.rows(h,p,{})==0)
press("projects_duty_choose")
local list=draw(960)
assert(list.projects_duty_more and not list.projects_confirm and list.projects_duty_row_2.label:find("р. 108",1,true))
assert(list.projects_duty_row_1.label:find("запись 100",1,true))
press("projects_duty_row_2")
local picked=assert(UI.appointment(h,p,T))
assert(picked.house=="known" and picked.person=="actor2")
assert(draw(1200).projects_confirm and draw(960).projects_confirm)
press("projects_duty_back")
assert(not p.duty_mode and not UI.appointment(h,p,T))
p.quote,p.flow=nil,nil
press("projects_duty_open");assert(draw(960).projects_duty_row_1)
press("projects_duty_row_1");assert(draw(960).projects_duty_handoff)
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
assert(h.world.meta.year==120 and h.world.chronicle.sequence==17)
print("EON HOUSE DUTY PANEL PASS responsive choices, same-name people, explicit confirmation, stale write, keep/back, handoff and withdraw")
