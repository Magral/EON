local N=require "scripts.narrator"
local function fact(id,year,holder,name,predecessor,verb,site)
    return {id=id,year=year,subject=holder,where=site,acts={{subject="род Порогов",verb=verb}},
        continuity={id="house/7",name=name,holder=holder,predecessor=predecessor}}
end
local oldest=fact("a",18,"ancestor","Род Порогов",nil,"построил причал",7)
local unrelated=fact("x",130,"stranger","Род Порогов",nil,"разрушил причал",7)
local newest=fact("c",141,"heir","Род Порогов","ancestor","вернулся к причалу",7)
local plan=N.scene({chapters={}},{observation=newest,known={oldest,unrelated}})
assert(plan.craft.kind=="succession" and plan.craft.prior.id=="a" and plan.craft.years==123)
local title,body=N.describe(newest,{oldest,unrelated})
assert(title=="Род Порогов" and body:find("Больше века спустя",1,true))
assert(body:find("построил причал",1,true) and not body:find("разрушил",1,true))
assert(body==select(2,N.describe(newest,{oldest,unrelated})))
local p={id="p",year=3,where=9,acts={{subject="путь",verb="закрылся"}},
    motif={id="ford/2",site=9,state="closed",label="Переправа"}}
local q={id="q",year=17,where=9,acts={{subject="путь",verb="открылся"}},
    motif={id="ford/2",site=9,state="open",label="Переправа"}}
local future={id="r",year=26,where=9,acts={{subject="путь",verb="исчез"}},
    motif={id="ford/2",site=9,state="gone",label="Переправа"}}
local other={id="x",year=8,where=10,acts={{subject="путь",verb="разрушился"}},
    motif={id="ford/2",site=10,state="destroyed",label="Переправа"}}
local t,b=N.describe(q,{future,p,other})
assert(t=="Переправа" and b:find("закрылся",1,true) and b:find("открылся",1,true))
assert(not b:find("исчез",1,true) and not b:find("разрушился",1,true))
local k={id="k",year=19,where=9,acts={{subject="соседи",verb="передали припасы"}},
    motif={id="gesture/3",site=9,detail={subject="жители",verb="оставили корзину у переправы"}}}
local _,scene=N.describe(k,{})
assert(scene:find("оставили корзину",1,true) and scene:find("передали припасы",1,true))
oldest.legacy={id="lens/1"}
newest.legacy={id="lens/1",source="a",detail={subject="преемники",verb="воспользовались картой в новом поселении"}}
local _,_,inheritance=N.describe(newest,{oldest,unrelated})
assert(inheritance and inheritance:find("картой",1,true))
newest.legacy.source="x"
local _,_,no_legacy=N.describe(newest,{oldest,unrelated})
assert(not no_legacy or not no_legacy:find("картой",1,true))
local action={id="d",year=94,acts={{subject="посёлки",verb="возобновили обмен"}},
    scene_beat={source="witness/21",kind="gesture",act={subject="старейшина",verb="развязала первую корзину"}}}
local _,gesture=N.describe(action,{})
assert(gesture=="Старейшина развязала первую корзину. Посёлки возобновили обмен.")
action.scene_beat.kind="trace"
local _,lead,trace=N.describe(action,{})
assert(lead=="Посёлки возобновили обмен." and trace=="Старейшина развязала первую корзину.")
action.scene_beat.source=nil
local _,clean,no_trace=N.describe(action,{})
assert(clean==lead and not no_trace)
print("Приёмы рассказчика: преемник, возвращение места, обычай в действии; вымысел не добавляется.")

-- A travel contrast needs both measurements and an explicit recorded expense.
local trip={acts={{subject="@neighbors",verb="@send",object="@food"}},
    effects={{subject="@part",verb="@spent",object="@journey"}},
    path={from="A",to="B",goods="@food"},after={id="B",society="host"},
    transfer={metric="food",sent=20,received=10}}
local function contrast()
    return N.scene({chapters={}},{observation=trip}).trace.journey
end
assert(contrast()=="equal" and select(3,N.describe(trip)):find("ушло столько же",1,true))
trip.transfer.sent=21
assert(contrast()=="greater" and select(3,N.describe(trip)):find("ушло больше",1,true))
trip.transfer.sent=19
assert(contrast()=="near")
trip.transfer.sent=18
assert(not contrast())
trip.transfer.sent=nil
assert(not contrast())
trip.transfer.sent=20
trip.transfer.metric="materials"
assert(not contrast())
trip.transfer.metric="food"
trip.after.id="another_place"
assert(not contrast())
trip.after.id="B"
trip.effects={}
assert(not contrast() and not select(3,N.describe(trip)))
