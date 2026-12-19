local E=require "scripts.eon"
local V=require "scripts.outcome_view"
local Art=require "scripts.chronicle_art"
_G.vmath={vector4=function(...)return {...} end}
_G.gui={set_material=function(n,v)n.material=v end,set=function(n,k,v)n[k]=v end}
local painted
local ui={box=function(_,x,y,w,h)painted={x=x,y=y,w=w,h=h};return painted end}
local function read(id)
    Art.milestone({},id,29,14,208,45,ui)
    assert(painted.material=="chronicle_plate" and painted.plate_view[4]==6)
    assert(painted.plate_view[3]==208/45)
    return painted.plate_view[1]
end
local world=E.WorldGen.generate(1466206)
local info=E.Planetary.summary(world)
local palette,count={},0
for _,achievement in ipairs(info.achievements) do
    local mark=read(achievement.id)
    assert(not palette[mark] and mark~=10)
    palette[mark]=true
    count=count+1
end
assert(count==9 and read("new future unknown")==10)
assert(#V.present(info,true).milestones==0)
-- Model projection contract; these dates aren't a gameplay seed claim.
for _,achievement in ipairs(info.achievements) do
    if achievement.id=="life" then achievement.year=10 end
    if achievement.id=="sapience" then achievement.year=80 end
    if achievement.id=="science" then achievement.year=92 end
end
info.outcome={kind="collapse",title="Закат цивилизаций",year=85,
    stats={year=85,living_species=3,living_societies=0},achievements={life=10,sapience=80}}
info.current={year=100,living_species=6,living_societies=1}
local now=V.present(info,true)
local first=V.present(info,false)
assert(#now.milestones==3 and now.milestones[3].id=="science" and now.milestones[3].year==92)
assert(#first.milestones==2 and first.milestones[1].id=="life" and first.milestones[2].id=="sapience")
assert(first.title=="Закат цивилизаций" and first.stats.year==85 and first.reason:find("25 лет",1,true))
assert(now.stats.year==100 and now.reason:find("снова появились",1,true))
assert(info.outcome.achievements.science==nil and info.outcome.stats.year==85)
print("PASS: nine real milestone identities; unknown sign; first-vs-live dates/reasons and order unchanged")
