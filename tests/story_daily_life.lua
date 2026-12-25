local E=require "scripts.eon"
local V=require "scripts.story_view"
local Civ=require "scripts.civilization"
local Daily=require "scripts.story_daily_life"

local function clone(x)
    if type(x)~="table" then return x end
    local r={}
    for k,v in pairs(x) do r[k]=clone(v) end
    return r
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function world_at(seed)
    local w=E.WorldGen.generate(seed)
    local s={world=w,rng=E.RNG.for_biosphere(w),season_duration=.65}
    V.connect(s,true)
    return w,s
end
local function until_year(w,s,year)
    while w.meta.year<year or s.story_step do
        if not V.advance(s) then V.action(s,"story_skip") end
    end
end
local function page(w,id)
    for _,c in ipairs(w.chronicle.book.chapters) do if c.id==id then return c end end
    error("missing generated chapter "..id)
end
local function producers(w,where)
    local out={}
    for _,v in ipairs(w.planet.biosphere.species) do
        if v.role=="producer" and not v.extinct then out[v.id]=v.populations[where] end
    end
    return out
end

-- Independently measure species counts at the actual civilization step.
-- Nothing is inserted into the simulated world or transferred from its future.
local probes={ [3874973]={[193]=93,[197]=93,[243]=93,[300]=75},[87867631]={[239]=111} }
local captures={}
local original=Civ.step
Civ.step=function(w,y)
    local where=probes[w.meta.seed][y]
    local old=where and producers(w,where)
    local result=original(w,y)
    if where then captures[w.meta.seed.."/"..y]={old,producers(w,where)} end
    return result
end
local world,s=world_at(3874973)
until_year(world,s,197)
local pastoral=clone(page(world,52))
local moving=clone(page(world,46))
local early_book=clone(world.chronicle.book)
until_year(world,s,243)
local land_shortage=clone(page(world,88))
until_year(world,s,300)
local water=page(world,149)
local departure=page(world,151)
local forest,sf=world_at(87867631)
until_year(forest,sf,239)
local planted=page(forest,42)
Civ.step=original

for _,entry in ipairs({
    {3874973,moving,"before",193,93,"grazer","cyanobacteria","seasonal_ranges","before_action"},
    {3874973,land_shortage,"after",243,93,"grazer","spore_fern","seasonal_ranges","context"},
    {3874973,pastoral,"after",197,93,"grazer","spore_fern","seasonal_ranges","context"},
    {3874973,water,"after",300,75,"filter_feeder_s13","cyanobacteria","managed_filtration","context"},
    {3874973,departure,"before",300,75,"filter_feeder_s13","cyanobacteria","managed_filtration","before_action"},
    {87867631,planted,"after",239,111,"spore_fern","spore_fern",nil,"context"},
}) do
    local seed,c,side,year,region,species,source,method,position=unpack(entry,1,9)
    local h=c[side].harvest_note
    local e=assert(Daily.from_chapter(c))
    assert(h.year==year and h.region==region and e.year==year and h.species==species)
    assert(h.source==source and h.method==method and e.position==position)
    assert((h.method_gain~=nil)==(method~=nil))
    if h.method_gain then assert(h.method_gain>0 and h.method_gain<h.food) end
    local counts=captures[seed.."/"..year]
    local total,largest=0,0
    for id,n in pairs(counts[1]) do
        local lost=n-counts[2][id]
        if lost>largest then largest=lost end
        total=total+lost
    end
    assert(math.abs(largest-h.amount)<1e-10 and math.abs(total-h.total)<1e-10)
    assert(math.abs(counts[1][h.source]-counts[2][h.source]-h.amount)<1e-10)
    print("PASS",seed,c.id,year,region,species,source,h.amount/h.total,h.food/h.demand,Daily.render(e))
end
local w=Daily.from_chapter(water)
local d=Daily.from_chapter(departure)
assert(w.problem and d.problem and w.source==d.source)
assert(not Daily.select({daily=d},{{daily=w}}),"repeating the year's already narrated sample")
assert(Daily.select({daily=d},{{year=300,where=d.where,subject=d.subject}}),"a ledger row is not a narrated meal")
local previous=clone(w)
previous.year=299
previous.problem=false
assert(Daily.select({daily=w},{{daily=previous}}),"first recorded struggle after the same resource")
assert(not Daily.select({daily=previous},{{daily=clone(previous)}}))
local synthetic=clone(water)
synthetic.after.harvest_note=nil
assert(not Daily.from_chapter(synthetic),"species name is not evidence of diet or production")
for _,bad in ipairs({"year","region","settlement","society","species","biome"}) do
    synthetic=clone(water)
    synthetic.after.harvest_note[bad]=false
    assert(not Daily.from_chapter(synthetic))
end
synthetic=clone(water)
synthetic.after.harvest_note.method_gain=nil
assert(Daily.from_chapter(synthetic).method==nil,"the technology label alone is not a recorded gain")
synthetic.after.harvest_note.amount=0
assert(not Daily.from_chapter(synthetic),"do not render a zero harvest")

-- Defold save API exercised with a memory-backed file store. Archives retain
-- their copy; active towns are transient and cannot backfill older records.
local previous_sys=sys
local saves={}
sys={load=function(path) return clone(saves[path] or {}) end,
    save=function(path,record) saves[path]=clone(record); return true end}
assert(E.Save.save(world,"daily"))
local loaded=assert(E.Save.load("daily"))
sys=previous_sys
assert(equal(Daily.from_chapter(page(loaded,149)),w))
for _,t in ipairs(loaded.civilization.settlements) do
    assert(t.harvest_note==nil and Civ.harvest_note(t)==nil)
end
print("PASS save/load, historic identity, no duplicate reading or data from species name")

-- Read the actual player-facing book, not a resource fixture. A historic
-- population note cannot use up a detail the player never saw.
local N=require "scripts.narrator"
local Editor=require "scripts.story_editor"
local book=world.chronicle.book
local grazer_move
for _,c in ipairs(early_book.chapters) do if c.id==46 then grazer_move=c end end
local eligible=Editor.select(book)
assert(eligible[water] and eligible[departure] and grazer_move and Editor.select(early_book)[grazer_move])
local title,body,ending=N.read(book,water)
assert(title=="Когда опустели запасы" and body:find("фильтрационных угодий",1,true)
    and body:find("сине-зелёные маты",1,true) and ending=="Запасы иссякли.")
local _,land=N.read(early_book,grazer_move)
assert(land:find("Сезонные маршруты",1,true) and land:find("основали новое поселение",1,true))
local _,sequel=N.read(book,departure)
assert(not sequel:find("фильтрационных угодий",1,true),"same-year observation repeated on next page")
print("PASS actual Chronicle presents distinct methods and suppresses duplicated details")
