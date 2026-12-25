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

local Voice=require "scripts.story_voice"
local function time_jump(years)
    local f={motif={state="recovery"}}
    return Voice.shape({fact=f,craft={kind="return",years=years,
        prior={motif={state="shortfall"},after={food=0}}}},
        {opening="",lead="",tail=""},function() error("unexpected extra action") end,function(s) return s end).lead
end
local known={[1]="на следующий год",[11]="одиннадцать лет спустя",[20]="двадцать лет спустя",
    [21]="двадцать один год спустя",[32]="тридцать два года спустя",
    [40]="сорок лет спустя",[50]="пятьдесят лет спустя",[60]="шестьдесят лет спустя",
    [70]="семьдесят лет спустя",[80]="восемьдесят лет спустя",[89]="восемьдесят девять лет спустя",
    [90]="девяносто лет спустя",[99]="девяносто девять лет спустя",
    [100]="век спустя",[101]="больше века спустя"}
for years=1,130 do
    local actual=time_jump(years)
    if known[years] then
        assert(actual==known[years].." в том же поселении снова хватило еды на всех",actual)
    end
end
print("PASS story time jumps")


-- Chronicle keeps the direction of the model value, not biomass in kilos,
-- a counted population, or the settlement's stock of provisions.
local Russian=require "scripts.story_ru"
for verb,when in pairs{["@increase"]="больше",["@decrease"]="меньше"} do
    local fact={biome="ocean"}
    local change={subject="@producers",verb=verb,place="in"}
    local expected="В океане стало "..when.." жизни, которая создаёт себе пищу."
    local title,lead=Russian.render{fact=fact,head=change,mode="observation"}
    assert(title=="В океане" and lead==expected)
    local _,_,detail=Russian.render{fact=fact,head={subject="течение",verb="изменилось"},detail=change,mode="observation"}
    assert(detail==expected)
end
print("PASS story food base direction")
