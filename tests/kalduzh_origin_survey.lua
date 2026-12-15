local E=require "scripts.eon"
local Timeline=require "scripts.kalduzh_homeworld_timeline"
local function scenario(seed,kind,choice,region_id)
    local world=E.WorldGen.generate(seed)
    assert(not E.Creator.origin_survey(world))
    local route=assert(Timeline.inspect_map(seed,world.planet.map)[kind])
    world.planet.kalduzh_origin={version=1,model="k2:experimental-timeline-v1",kind=kind,
        site=route.site,shelter=route.shelter,witness=route.witness}
    assert(E.Creator.origin_survey(world).cost==4 and not world.creator.kalduzh_survey)
    assert(not E.Creator.choose_origin_survey(world,choice))
    for _=1,6 do E.Biosphere.step(world) end
    local c=world.creator
    local before=c.influence
    local pending=c.pending
    local spent=c.accounting.spent
    local ctx={}
    for i,r in ipairs(world.planet.map.regions) do
        ctx[i]=r.disturbance
    end
    local rng=world.rng_states.biosphere
    assert(not E.Creator.choose_origin_survey(world,"unexpected"))
    assert(E.Creator.choose_origin_survey(world,choice))
    local saved=c.kalduzh_survey
    assert(saved.region_id==region_id and saved.year==world.meta.year)
    assert(saved.season==world.planet.climate.current_season_index and saved.kind==kind)
    assert(saved.temperature==world.planet.map.regions[region_id].temperature)
    assert(c.influence==before-4 and c.accounting.spent==spent+4)
    assert(c.pending==pending and rng==world.rng_states.biosphere)
    assert(not E.Creator.choose_origin_survey(world,choice))
    assert(c.influence==before-4)
    for i,r in ipairs(world.planet.map.regions) do assert(ctx[i]==r.disturbance) end
    local item=c.log[#c.log]
    assert(item.region_id==region_id and item.cost==4 and item.event_id=="k2-origin-survey-v1")
    E.Chronicle.collect(world)
    local entries=E.Chronicle.page(world,0,nil,512)
    local found=false
    for _,v in ipairs(entries) do
        if v.ref=="k2-origin-survey-v1" then assert(v.region_id==region_id); found=true end
    end
    assert(found)
    print("PASS K2 survey "..kind.." "..choice.." region "..region_id)
end
scenario(1152019,"tidal","site",12)
scenario(15050,"subglacial","shelter",3)
