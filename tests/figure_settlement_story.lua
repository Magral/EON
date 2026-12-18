local Stories=require "scripts.figure_settlement_story"
local Activities=require "scripts.figure_activities_view"
-- Fixture covers wording and exact direction; separate native test runs the
-- full archive reader on two actually played saves.
local w={meta={year=493},chronicle={entries={}},planet={map={regions={
    {id=1,biome="temperate_forest"},{id=2,biome="alpine"}}}}}
local function post(row)
    w.chronicle.entries[#w.chronicle.entries+1]=row
    return assert(Activities.chapter(w,row))
end
local workshop_id="project_2"
local e={id=146,source="strategy",kind="strategic_finished",year=121,region_id=2,society_id="c",
    ref=workshop_id.."/strategic_finished/121",data={id=workshop_id,family="workshop_retool",stage="strategic_finished",
    actor="c",town="t",completed=1,measure={reason="completed",last={industry_before=.3,industry_after=.301367,
    industry_added=.001367,materials=.2,material_before=1,material_after=.8}}}}
local row=post(e)
local trade=assert(Stories.read(w,row,2))
assert(trade.title=="Переоснастили мастерскую" and trade.effect=="Переоснащение усилило производство общества."
    and not trade.effect:find(".001367",1,true) and not trade.effect:find("Металлургия",1,true))
local function passage(id,kind,year,measure)
    local project="project_3";local action="passage/"..project
    return {id=id,source="passage",kind=kind,year=year,region_id=2,society_id="c",ref=action.."/"..kind.."/"..year,
        data={id=action,project=project,actor="c",town="t",other="u",partner="d",destination=1,phase=kind,
        mode="materials",measure=measure}}
end
local signed=post(passage(373,"passage_signed",492,{until_year=497}))
local permission=assert(Stories.read(w,signed,1))
assert(not permission.direction and permission.effect:find("не означало поставку",1,true))
local actual=post(passage(374,"passage_traded",493,{amount=.3,price=.12,posting={
    from="u",to="t",from_region=1,to_region=2,from_before=1,from_after=.7,to_before=.2,to_after=.5}}))
local cargo=assert(Stories.read(w,actual,1))
assert(cargo.direction and cargo.places[1].region.id==1 and cargo.places[2].region.id==2
    and cargo.places[1].index:find("это поселение",1,true) and cargo.source:find("договор 373",1,true)
    and cargo.effect:find("0,3 ед.",1,true))
local pact=post({id=375,source="strategy",kind="strategic_finished",year=493,region_id=2,society_id="c",
    ref="project_4/strategic_finished/493",data={id="project_4",family="partnership",stage="strategic_finished",
    actor="c",town="t",other="u",partner="d",destination=1,completed=2,measure={reason="completed",
    materials=.08,last={materials=.04,route={year=493,amount=.2,goods="food",from="t",to="u",from_region=2,to_region=1}}}}})
local exchanges=assert(Stories.read(w,pact,1))
assert(exchanges.places[1].region.id==2 and exchanges.effect:find("передали пищу",1,true))
local help=assert(Stories.read(w,{scope="settlement",status="completed",family="community_aid",year=491,region_id=2,
    delivery={other_region=1,food_received=.1548}},2))
assert(help.direction and help.effect:find("не доказывает",1,true))
assert(not Stories.read(w,{scope="person",status="completed",holder_id="same name"},2))
print("EON SETTLEMENT STORY PASS craft, signed right, directed cargo, exchange, aid; no inferred actor or technology")
