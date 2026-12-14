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
