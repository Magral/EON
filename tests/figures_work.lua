local E=require "scripts.eon"
local Reader=require "scripts.figures_reader"

local function approx(a,b)
    return math.abs(a-b)<.000001
end

-- Natural planetary fixture: only the deterministic observational decision.
local world=E.WorldGen.generate(104729)
E.FiguresWork.enable(world)
local r=E.RNG.for_biosphere(world)
while world.meta.year<120 do
    E.Biosphere.season_step(world,r)
    if world.creator.pending then assert(E.Creator.choose(world,world.creator.pending.id,"observe")) end
end
local v=assert(Reader.select(world,1,1))
local author=v.person
local heir=assert(Reader.select(world,1,v.child)).person
local reserve=assert(v.line.reserve)
local created=reserve.created
local used=assert(heir.reserve_first_used)
assert(author.name=="Саиен" and heir.name=="Севам")
assert(created.year==99 and author.death_year==117 and heir.reserve_taken.year==117 and used.year==119)
assert(created.region_id==23 and used.settlement_id==created.settlement_id)
assert(heir.reserve_taken.from_id==author.id and heir.parent_id==author.id and heir.relation=="biological")
assert(created.stock_after>0 and approx(created.food_before,created.food_after+created.stock_after))
assert(used.food_after>used.food_before and approx(used.stock_before-used.stock_after,used.food_after-used.food_before))
assert(Reader.story(v):find("излишка",1,true))
local pages=Reader.episodes(v.line)
assert(#pages==2 and pages[1].event==created and pages[2].event==used)
assert(created.site.id==used.site.id and created.site.id==23)
assert(created.site~=world.planet.map.regions[23] and used.site~=world.planet.map.regions[23])
assert(pages[2].prose:find("всё, что осталось",1,true))
local region=used.region_id
used.region_id=region+1
assert(#Reader.episodes(v.line)==1,"a use from another place must not close the chapter")
used.region_id=region
assert(Reader.story(Reader.select(world,1,v.child)):find("Два года спустя",1,true))

-- An unrelated resident with the same name must not take over based on a matching name.
local unrelated={id="stranger",name="А",status="resident",adult_year=1,parent_id="old",relation="apprentice"}
local test={meta={year=32},civilization={settlements={{id="s",civilization_id="c",region_id=9,population=20,
    food=.01,food_security=.4}},figures={lines={{id="l",settlement_id="s",society_id="c",people={
        {id="old",name="А",status="dead",adult_year=1},unrelated},
        reserve={created={person_id="old"},keeper_id="old",last_year=31,stock=.1}}}}}}
E.FiguresWork.step(test,32)
assert(test.civilization.figures.lines[1].reserve.stock==.1,"default worlds must not run this trial")
E.FiguresWork.enable(test)
E.FiguresWork.step(test,32)
assert(test.civilization.settlements[1].food==.01 and not unrelated.reserve_taken)
assert(approx(test.civilization.figures.lines[1].reserve.stock,.094))
E.FiguresWork.step(test,32)
assert(approx(test.civilization.figures.lines[1].reserve.stock,.094),"same year must not repeat transactions")
print("Figure work: real heir, same reserve, conserved transfers, no fictional relief")
