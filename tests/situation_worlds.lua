-- Unmodified generated worlds. No forced stocks, map edges, societies or choices.
local E=require "scripts.eon"
local function simulate(seed,years)
    local w=E.WorldGen.generate(seed)
    local run=E.Situations.configure(w,"active")
    local rng=E.RNG.for_biosphere(w)
    local series={}
    for year=1,years do
        E.Biosphere.step(w,rng)
        local routes=w.civilization.politics.trade_routes
        local pairs_seen={}
        for _,r in ipairs(routes) do
            if r.year==year and r.food>0 then
                assert(not pairs_seen[r.to],"duplicate supply")
                pairs_seen[r.to]=true
            end
        end
        if seed==1466206 and year>=266 then
            local delivered=0
            for _,r in ipairs(routes) do
                if r.year==year and r.from=="settlement_2" and r.to=="settlement_1" then
                    delivered=delivered+r.food
                end
            end
            assert(delivered==.35,"interrupted cooperation "..year)
        end
        series[year]={population=w.civilization.population,sequence=run.sequence}
    end
    return {events=run.events,series=series,rng=rng}
end

local function same(a,b)
    if a==b then return end
    assert(type(a)=="table" and type(b)=="table","diverging replay")
    for k,v in pairs(a) do same(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end

local function replay(seed,years)
    local run=simulate(seed,years)
    same(run,simulate(seed,years))
    return function(year,region,action)
        for _,e in ipairs(run.events) do
            if e.year==year and e.region==region and e.action==action then
                print(seed,year,region,e.reason,e.action,e.result,e.delivered or e.moved or e.after.population or "-")
                return e
            end
        end
        error("missing "..action.." at "..year)
    end
end

local loss=replay(4817534,121)
loss(94,28,"habitat_change")
assert(loss(96,28,"shortfall").after.security<1)
assert(loss(96,28,"isolation").blockers)
assert(loss(121,28,"abandoned").after.population==0)
loss(121,28,"collapse")

local help=replay(1466206,280)
assert(not help(265,75,"send_food").before.hunger)
local aid=help(266,75,"aid")
assert(aid.before.hunger and aid.other_region==76 and aid.after.food==aid.before.food+.35)
assert(help(271,75,"aid").previous==aid.id)

local move=replay(3874973,194)
local first=move(175,101,"resettle")
assert(first.other_region==85 and first.moved==11)
assert(move(191,101,"receive").other==first.other)
assert(move(194,101,"send_food").enabled_by==first.id)
assert(move(193,93,"resettle").other_region==109)
assert(move(194,93,"receive").other_region==94)

local route=replay(87867631,222)
local via=route(222,59,"detour")
assert(via.via==60 and via.other_region==44)
assert(math.abs(via.cost-via.delivered-.05)<1e-10)
