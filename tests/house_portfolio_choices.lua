-- Presentation-only fixture. The three stamped offers coexist artificially; no frequency claim.
-- Run from repository root with LuaJIT. The normal project screen and its action handlers are real.
local no=function() end
local function rows() return {} end
local function forbid() error("opening or paging attempted an action/save") end
local offers,active={},{}
local Turn={status=no,support_project=forbid,running_projects=rows,
 strategic_offers=function() return offers end,house_duties=function() return active end,
 house_duty_candidates=function(_,q) return q.family~="research" and {{house_id="h"}} or {} end}
for k,v in pairs({civilization_turn=Turn,eon={},situation_rule_catalog={},chronicle_project_result={},house_duties={},
 civilization_turn_ui={},passage_project_view={entries=rows,history=rows},
 school_project_view={order=function()return 4 end,preparation=no,is_followup=no},
 house_duty_panel={draw=no,rows=rows,clear=no,choices=rows}}) do package.loaded["scripts."..k]=v end
local Panel=require "scripts.strategic_project_panel"
local world={creator={influence=40},meta={year=123,seed=1},chronicle={sequence=17,entries={{id=17}}},
 planet={map={regions={}},climate={season_index=1}},civilization={settlements={}}}
local line={id="h",founding={version=1,region_id=1,settlement_id="t1",society_id="c1"},settlement_id="t1",society_id="c1"}
for i=1,4 do world.planet.map.regions[i]={id=i}
 world.civilization.settlements[i]={id="t"..i,region_id=i,population=20,civilization_id="c"..i}
end
local v={line=line,person={id="member"},line_index=1,person_index=1}
local function quote(f,d,c,m)
 return {family=f,title=f,actor="c1",region=1,town="t1",destination=d,other=d and "t"..d,
 partner=d and "c"..d,key=f..(d or ""),available=true,stamp="stamp",cost=c,materials=m}
end
local workshop=quote("workshop_retool",nil,0,.2)
local ex2=quote("partnership",2,8,.04)
local ex3=quote("partnership",3,8,.04)
local unavailable=quote("partnership",4,8,.04);unavailable.available=false
local other=quote("research",nil,5,.04)
offers={workshop,ex2,ex3,other,unavailable}
local function snap(x)
 if type(x)~="table" then return type(x)..":"..tostring(x) end
 local r={};for k,v in pairs(x) do r[#r+1]=snap(k).."="..snap(v) end;table.sort(r);return "{"..table.concat(r,";").."}"
end
local before=snap(world)
local function history() return {world=world,world_index=1,view="history",turn_clock=true,figure_line=1,buttons={}} end
local function enter(s,r) s.figure_line,s.view,s.layer,s.selected_region=nil,"map","biome",r end
local h=history()
local first=assert(Panel.house_target(h,line))
assert(first.choices and not first.quote and first.choices[workshop.key] and first.choices[ex2.key] and first.choices[ex3.key])
assert(not first.choices[other.key] and not first.choices[unavailable.key])
offers={workshop,ex3,other,unavailable}
assert(not Panel.open_house(h,v,enter) and h.view=="history","stale set must not open")
offers={workshop,ex2,ex3,other,unavailable}
assert(Panel.house_target(h,line,true) and Panel.open_house(h,v,enter))
local g={width=900,height=440,margin=8};local labels={}
local function show(_,x,y,line) labels[#labels+1]=line;return {} end
local u={colors={},text=show,button=no,box=function()return {} end}
gui={set_size=no,set_line_break=no};vmath={vector3=no,vector4=no}
local seen={}
for page=1,2 do
 labels={};Panel.draw(h,g,u)
 for _,item in ipairs(h.projects_sheet.visible) do seen[item.quote.key]=true end
 local t=table.concat(labels,"|")
 if page==1 then assert(t:find("регион 2",1,true) and t:find("регион 3",1,true) and t:find("8 ЭХО · 0,04 МАТ.",1,true))
 else
  assert(t:find("0 ЭХО · ДО 0,2 МАТ. ЗА ЭТАП",1,true),"workshop debits only the materials actually used")
 end
 Panel.action(h,"projects_next",forbid)
end
assert(seen[workshop.key] and seen[ex2.key] and seen[ex3.key] and not seen[other.key] and not seen[unavailable.key])
Panel.draw(h,g,u);Panel.action(h,"projects_pick_2",forbid);assert(h.projects_sheet.quote==ex3,"same-family partners must not collapse")
Panel.draw(h,g,u);Panel.action(h,"projects_list",forbid)
assert(h.projects_sheet.house_choices and not h.projects_sheet.quote)
local returned=false;Panel.action(h,"projects_close",forbid,nil,function(_,r) returned=(r.person=="member" and r.line=="h") end)
assert(returned and not h.projects_sheet and snap(world)==before)
offers={workshop};local one=history();assert(Panel.house_target(one,line).quote==workshop)
assert(Panel.open_house(one,v,enter) and one.projects_sheet.quote==workshop)
active={{house="h",town="t1",id="active"}};offers={workshop,ex2,ex3}
local busy=history();assert(Panel.house_target(busy,line).duty=="active" and Panel.open_house(busy,v,enter))
assert(busy.projects_sheet.duty_mode=="detail" and not busy.projects_sheet.house_choices and snap(world)==before)
print("PASS: synthetic two partners + workshop; pagination, prices, target, stale refusal, direct/active priority, return and unchanged world")

-- A community workshop course must not disappear behind two family duties.
-- It is the only civic option projected into this narrow portfolio.
local course=quote("workshop_program",nil,6,.04)
active={}
offers={workshop,ex2,ex3,course,other,unavailable}
local mixed=history()
local portfolio=assert(Panel.house_target(mixed,line))
assert(portfolio.label=="ПРОЕКТЫ · 4" and portfolio.course==course.key
    and portfolio.choices[course.key]==course.stamp and not portfolio.choices[other.key])
-- A price/quote revision in the civic row invalidates the displayed set
-- just as a change in a named row does. No implicit default confirmation.
local replaced={}
for k,x in pairs(course) do replaced[k]=x end
replaced.stamp="replaced"
offers={workshop,ex2,ex3,replaced,other,unavailable}
assert(not Panel.open_house(mixed,v,enter) and mixed.view=="history")
offers={workshop,ex2,ex3,course,other,unavailable}
assert(Panel.house_target(mixed,line,true) and Panel.open_house(mixed,v,enter))
assert(mixed.projects_sheet.house_course==course.key)
labels={};Panel.draw(mixed,g,u)
assert(mixed.projects_sheet.visible[1].quote==course
    and table.concat(labels,"|"):find("Общинное обучение: ",1,true)
    and table.concat(labels,"|"):find("Дело рода: ",1,true))
local direct=history();offers={course,other}
assert(Panel.house_target(direct,line).quote==course and Panel.open_house(direct,v,enter)
    and direct.projects_sheet.quote==course and not direct.projects_sheet.house_choices)
local single=history();offers={ex2,course,other}
local pair=assert(Panel.house_target(single,line))
assert(pair.label=="ПРОЕКТЫ · 2" and pair.choices[ex2.key] and pair.choices[course.key])
assert(snap(world)==before,"viewing the civic option must not alter the world")
print("PASS: community workshop visible first among family jobs; stale civic quote, civic-only and single-duty cases")
