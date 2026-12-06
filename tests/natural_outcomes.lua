-- Targeted G16 evidence; run manually rather than repeating the wide campaign.
-- Seeds are fixed verified examples, not estimates of outcome frequencies.
local E = require "scripts.eon"
local view = require "scripts.outcome_view"
local cases = {
    {4817534, 145, "collapse", "25 лет", 240},
    {94570287, 174, "collapse", "25 лет"},
    {41158497, 500, "unrealized", "500 лет", 503},
    {92894623, 595, "fragile", "не удержало"},
    {20841071, 614, "sustainable", "десять лет"}
}
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local files={}
sys={
    save=function(path,data) files[path]=copy(data); return true end,
    load=function(path) return copy(files[path]) or {} end
}
local function advance(world,rng)
    E.Biosphere.step(world,rng)
    world.rng_states.biosphere=rng:get_state()
end
for _,case in ipairs(cases) do
    local seed,year,kind,reason,expected_recovery=unpack(case)
    files={}
    local world=E.WorldGen.generate(seed,6)
    local rng=E.RNG.for_biosphere(world)
    for i=1,year-1 do
        advance(world,rng)
        assert(world.meta.year==i and not world.planetary.outcome,"unexpected early outcome for "..seed)
    end
    assert(E.Save.save(world,"before"))
    local loaded=assert(E.Save.load("before"))
    local restored=E.RNG.for_biosphere(loaded)
    assert(restored:get_state()==rng:get_state())
    advance(world,rng); advance(loaded,restored)
    local outcome=assert(loaded.planetary.outcome)
    assert(outcome.kind==kind and outcome.year==year and not loaded.planetary.observing)
    assert(E.Save.save(world,"control") and E.Save.save(loaded,"first"))
    assert(files.control.meta.integrity_checksum==files.first.meta.integrity_checksum,
        "different timeline after save and reload for "..seed)
    loaded=assert(E.Save.load("first"))
    restored=E.RNG.for_biosphere(loaded)
    local first=view.present(E.Planetary.summary(loaded),false)
    assert(first.outcome.kind==kind and first.reason:find(reason,1,true) and first.stats.year==year)

    assert(E.Planetary.observe(loaded),"cannot observe after "..kind)
    local recovered
    repeat
        advance(loaded,restored)
        if loaded.civilization.living_societies>0 then recovered=loaded.meta.year end
    until not expected_recovery or recovered or loaded.meta.year>=1000
    assert(not expected_recovery or recovered==expected_recovery,"unexpected emergence after outcome for "..seed)
    assert(E.Save.save(loaded,"observing"))
    local resumed=assert(E.Save.load("observing"))
    local summary=E.Planetary.summary(resumed)
    local past,now=view.present(summary,false),view.present(summary,true)
    assert(resumed.planetary.observing and past.outcome.kind==kind and past.stats.year==year
        and not now.outcome and now.stats.year>year,"first outcome was overwritten")
    if expected_recovery then
        assert(past.stats.living_societies==0 and now.stats.living_societies>0)
        local status,recorded,explanation=view.after_first(kind,year,now.stats.year,now.stats.living_societies)
        assert(status and recorded and now.reason==explanation)
        assert(not view.after_first(kind,year,year,1) and not view.after_first(kind,year,now.stats.year,0))
    end
    print(string.format("PASS seed=%d v6 %s first=%d observing=%d first_societies=%d current_societies=%d",
        seed,kind,year,now.stats.year,past.stats.living_societies,now.stats.living_societies))
end
