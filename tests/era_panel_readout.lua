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
