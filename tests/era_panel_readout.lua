local EraPanel=require "scripts.era_panel_readout"
local eras=require("scripts.technology").eras()
local function project(v,t,materials) return EraPanel.read(v,t,eras,materials) end
local early={tech_level=1,subsistence="aquatic",technologies={"tools"},knowledge=3.25}
local progress={era=0,progress=.44,history={}}
local pane=project(early,progress,.8)
assert(pane.mastered=="Ранние орудия" and pane.current==eras[1] and pane.year==nil)
assert(pane.target.kind=="tech" and pane.target.name=="Управляемые фильтрационные угодья")
assert(pane.target.knowledge==3.25 and pane.target.needed_knowledge==5)
assert(pane.target.materials==.8 and pane.target.needed_materials==1.2 and pane.target.research==nil)
assert(early.technologies[2]==nil and progress.era==0 and progress.history[1]==nil)
local heir={tech_level=4,technologies={"tools","seasonal_ranges","unknown"}}
pane=project(heir,progress,9)
assert(pane.mastered=="Сезонные маршруты выпаса" and pane.target.kind=="era")
assert(pane.target.name==eras[2].name and pane.target.research==nil)
local late={era=3,progress=1,history={{era=2,year=400},{era=3,year=571}}}
pane=project(heir,late,9)
assert(pane.current==eras[4] and pane.year==571 and pane.target.kind=="era")
assert(pane.target.name==eras[5].name and pane.target.research==1)
assert(late.era==3 and #late.history==2 and #heir.technologies==3)
pane=project({tech_level=4,technologies={"unknown"}},{era=4,progress=1,history={{era=3,year=571}}},9)
assert(pane.target==nil and pane.next_stage==nil and pane.year==nil and pane.mastered==nil)
print("EON EPOCH READOUT: native next target, known discoveries, no timing or acquisition inferred")

-- UI shows the actual requirements, not only the tally of research.
local function by_key(rows,key)
    for _,row in ipairs(rows) do if row.key==key then return row end end
end
pane=EraPanel.read(early,progress,eras,.8,100)
assert(#pane.target.requirements==2 and not by_key(pane.target.requirements,"materials").met)
pane=EraPanel.read(heir,{era=0,industry=.099,energy_access=.18},eras,9,80)
assert(by_key(pane.target.requirements,"population").met and by_key(pane.target.requirements,"energy_access").met)
assert(not by_key(pane.target.requirements,"industry").met and by_key(pane.target.requirements,"industry").needed==.10)
local power_state={era=3,research=8.5,literacy=.76,infrastructure=.55,industry=.40}
local function late_gate(demand,coverage)
    local v={tech_level=4,science={energy_demand=demand,energy_coverage=coverage}}
    local r=EraPanel.read(v,power_state,eras,9,500).target.requirements
    assert(#r==5 and by_key(r,"research").met and by_key(r,"literacy").met)
    return by_key(r,"network")
end
assert(late_gate(0,1).value==nil and not late_gate(0,1).met)
assert(late_gate(1,.899).value==.899 and not late_gate(1,.899).met)
assert(late_gate(1,.90).value==.90 and late_gate(1,.90).met)
