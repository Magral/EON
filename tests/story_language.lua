local N=require "scripts.narrator"
local f={acts={{subject="существо",verb="свернуло",object="плавники"}}}
local _,body,tail=N.describe(f)
assert(body=="Существо свернуло плавники." and not tail)
f.conditions={{subject="течение",verb="усилилось"}}
f.effects={{subject="скорость",verb="снизилась",weight=2},{subject="окраска",verb="изменилась"}}
_,body,tail=N.describe(f)
assert(body=="Течение усилилось. Существо свернуло плавники." and tail=="Скорость снизилась.")
print("PASS story language")
for biome,form in pairs{desert="была пустыня",grassland="была степь",wetland="были болота",alpine="было высокогорье"} do
    local _,text=N.describe{acts={{verb="изменился"}},transition={from=biome,to="ocean"}}
    assert(text=="Прежде здесь "..form..".")
end
local Planner=require "scripts.story_plan"
local actor={name="манта",forms={"манта","манты","манте"}}
local drift={subject="a",year=4,participants={actor},acts={{verb="изменила",object="курс"}},
    scales={{key="depth",subject="глубина",up="увеличилась",down="уменьшилась"}},
    before={depth=2},after={depth=3}}
_,body,tail=N.describe(drift)
assert(body=="Манта изменила курс." and tail=="Глубина увеличилась." and not drift.effects)
drift.after.depth=2
assert(select(3,N.describe(drift))==nil)
drift.axis="course"
local past={id=5,subject="a",year=3,axis="course",acts={{subject="манта",verb="плыла",object="на север"}}}
assert(Planner.build(drift,{past}).mode=="echo")
assert(select(2,N.describe(drift,{past}))=="Прежде манта плыла на север. Теперь манта изменила курс.")
past.year=6
assert(Planner.build(drift,{past}).mode=="observation")
local sparse={acts={{subject="тень",verb="исчезла"}}}
assert(select(2,N.describe(sparse))=="Тень исчезла.")
