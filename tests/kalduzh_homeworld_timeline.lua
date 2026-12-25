local E = require "scripts.eon"
local Timeline = require "tests.homeworld_timeline"
local function same(a,b)
    for k,v in pairs(a) do if type(v)=="table" then same(v,assert(b[k])) else assert(v==b[k]) end end
    for k in pairs(b) do assert(a[k]~=nil) end
end

local function verify(seed,kind,site,shelter)
    local before=E.WorldGen.generate(seed)
    local trial=Timeline.inspect(seed)
    local route=assert(trial[kind])
    assert(route.site==site and route.shelter==shelter)
    local a,b=route.witness.outbound,route.witness.inbound
    assert(a[1].node==site and a[1].t==0)
    assert(a[#a].node==shelter and a[#a].t<=3)
    assert(route.witness.shelter_until==6 and b[1].node==shelter and b[1].t==6)
    assert(b[#b].node==site and b[#b].t<=9)
    same(trial,Timeline.inspect(seed))
    same(before,E.WorldGen.generate(seed))
    print(("PASS %s seed %d: %d → %d, reach=%d return=%d"):format(kind,seed,site,shelter,a[#a].t,b[#b].t))
end
verify(1152019,"tidal",12,11)
verify(15050,"subglacial",2,3)

local neither=Timeline.inspect(3874973)
assert(not neither.tidal and not neither.subglacial)
local no_water=Timeline.inspect(15050,{water=.05,tide_strength=.12,surface_warmth=.25,
    deep_heat=.75,salts=.52,substrate=.72})
assert(not no_water.tidal and not no_water.subglacial)
print("PASS explicit no-witness controls")

-- A paired resource projection is neither an arrival nor an occupied shelter.
local DarkMats=require "scripts.kalduzh_dark_mats"
local function pair(seed,site,shelter,expected_stock)
    local world=E.WorldGen.generate(seed)
    local route=assert(Timeline.inspect_map(seed,world.planet.map).subglacial)
    assert(route.site==site and route.shelter==shelter)
    local candidate=assert(route.dispersal_candidate)
    assert(candidate.first_tick==0 and candidate.last_tick==9)
    assert(candidate.source.region_id==site and candidate.target.region_id==shelter)
    assert(candidate.source~=candidate.target and candidate.target.population==nil)
    assert(math.abs(candidate.target.stock-expected_stock)<1e-10)
    assert(not DarkMats.initial_supply(shelter,route.dark_source))
    same(world,E.WorldGen.generate(seed))
    return candidate
end
local near=pair(15495,118,119,.25577206840602)
assert(math.abs(near.source.salts-.45306869578368)<1e-10)
assert(math.abs(near.target.salts-.47101201046818)<1e-10)
pair(15050,2,3,.36975718064997)
pair(15662,113,114,.28902270093942)
for _,seed in ipairs({15159,16091,16023,15299}) do
    -- First three shelters fail some calendar ticks; 15299 lacks starting food.
    local route=assert(Timeline.inspect(seed).subglacial)
    assert(route.witness and not route.dispersal_candidate)
    local a=assert(DarkMats.initial_supply(route.site,route.dark_source))
    assert(a.can_start==(seed~=15299))
end
assert(not Timeline.inspect(1152019).tidal.dispersal_candidate)
print("PASS K2: 3 potential pairs, 3 seasonal shelters and 1 insufficient stock")
