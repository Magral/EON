local E=require "scripts.eon"
local V=require "scripts.story_view"
local Editor=require "scripts.story_editor"
local R=require "scripts.story_route_evidence"
local function clone(x)
    if type(x)~="table" then return x end
    local out={}
    for k,v in pairs(x) do out[k]=clone(v) end
    return out
end
local function run(seed,goal)
    local w=E.WorldGen.generate(seed)
    local s={world=w,rng=E.RNG.for_biosphere(w),season_duration=.65}
    V.connect(s,true)
    while w.meta.year<goal or s.story_step do
        if not V.advance(s) then V.action(s,"story_skip") end
    end
    V.action(s,"story_open")
    return w,s
end
local function find(book,id)
    for _,c in ipairs(book.chapters) do if c.id==id then return c end end
    error("missing generated chapter "..id)
end
local function fact(c)
    return {route=R.from_chapter(c)}
end
local function context(w,c)
    local h={}
    for _,p in ipairs(w.chronicle.book.chapters) do
        if p.id<c.id then h[#h+1]=fact(p) end
    end
    return h
end
local function visible(s,c)
    for i,line in ipairs(s.story_lines) do
        for p,page in ipairs(line.pages) do
            if page==c then return i,p,line.region end
        end
    end
end
local function route_log(w,s,p,c)
    assert(Editor.select(w.chronicle.book)[c])
    local line,page,region=visible(s,c)
    assert(line,"the evidence must lead to a curated chapter")
    print("PASS",w.meta.seed,w.meta.year,c.id,p.kind,region,line,page,R.render(p))
end

local w,s=run(210086374,196)
local archive=w.chronicle.book
local earlier,found,shift,return_home=find(archive,40),find(archive,47),find(archive,59),find(archive,61)
assert(earlier.year==180 and found.year==184 and shift.year==194 and return_home.year==196)
assert(earlier.route.via_site==41 and shift.route.via_site==26)
assert(earlier.route.via=="settlement_1" and shift.route.via=="settlement_6")
assert(earlier.route.from=="settlement_3" and shift.route.from=="settlement_3")
assert(earlier.route.to=="settlement_2" and shift.route.to=="settlement_2")
assert(found.arrival.id==shift.route.via and found.after.hunger and found.moved>0)
assert(math.abs(shift.cost-shift.delivered-.05)<1e-8)
assert(shift.before.low and not shift.after.low and not shift.after.hunger)
local p=assert(R.select(fact(shift),context(w,shift)))
assert(p.kind=="new_stop" and p.previous.id==earlier.id and p.foundation.id==found.id)
route_log(w,s,p,shift)
local q=assert(R.select(fact(return_home),context(w,return_home)))
assert(q.kind=="from_the_stop" and q.previous.id==shift.id and q.foundation.id==found.id)
assert(q.current.from==p.current.via and q.current.to==p.current.to)
assert(q.current.cost==q.current.delivered and not return_home.before.hunger)
route_log(w,s,q,return_home)

local same_sector=clone(shift)
same_sector.route.via="replaced_settlement_6"
assert(R.from_chapter(same_sector).via_site==p.current.via_site)
assert(not R.select(fact(same_sector),context(w,shift)),
    "identity, not location, proves this was the settlers' town")
local older_save=clone(shift)
older_save.route=nil
assert(not R.from_chapter(older_save),"never backfill a route from the present world")
local missing_origin=clone(shift)
missing_origin.enabled_by=nil
assert(not R.select(fact(missing_origin),context(w,shift)))
local no_arrival={}
for _,ch in ipairs(w.chronicle.book.chapters) do
    if ch.id<shift.id then
        local c=clone(ch)
        if c.id==found.id then c.arrival=nil end
        no_arrival[#no_arrival+1]=fact(c)
    end
end
assert(not R.select(fact(shift),no_arrival),"the founding destination must be recorded")
local obsolete=clone(shift)
obsolete.route.year=shift.year-1
assert(not R.from_chapter(obsolete))
local age=clone(shift)
age.route.from_site=shift.region
assert(not R.from_chapter(age))

-- Save API regression. A confirmed shipment's terrain is the recorded
-- terrain, even if the sector now has entirely different surroundings.
local previous_sys=sys
local saves={}
sys={load=function(path) return clone(saves[path] or {}) end,
    save=function(path,x) saves[path]=clone(x); return true end}
assert(E.Save.save(w,"route"))
local loaded=assert(E.Save.load("route"))
local loaded_shift=find(loaded.chronicle.book,59)
loaded.planet.map.regions[26].biome="ocean"
assert(R.from_chapter(loaded_shift).biome=="grassland")
assert(R.select(fact(loaded_shift),context(loaded,loaded_shift)).kind=="new_stop")
loaded_shift.route=nil
assert(E.Save.save(loaded,"legacy"))
local legacy=assert(E.Save.load("legacy"))
assert(not R.from_chapter(find(legacy.chronicle.book,59)))
sys=previous_sys

local mountain,ms=run(87867631,222)
local bridge=find(mountain.chronicle.book,36)
local m=assert(R.select(fact(bridge),context(mountain,bridge)))
assert(m.kind=="mountain_stop" and m.current.via_site==60 and m.current.from_site==44 and m.current.to_site==59)
assert(m.current.biome=="alpine" and R.render(m)=="Припасы пришли через горный посёлок.")
route_log(mountain,ms,m,bridge)
print("PASS no tile-only ancestry or retrospective capture")

-- Verify the actual prose and not only its underlying tags.
local N=require "scripts.narrator"
local title,body,ending=N.read(w.chronicle.book,shift)
assert(title=="Теперь через новых соседей" and body:find("через другой посёлок",1,true))
assert(ending:find("тех самых переселенцев",1,true))
local direct=assert((function()
    for _,c in ipairs(w.chronicle.book.chapters) do if c.id==61 then return c end end
end)())
local name,line,last=N.read(w.chronicle.book,direct)
assert(name=="Из нового дома в старый" and line:find("сами новосёлы",1,true)
    and last:find("откуда они когда%-то ушли") and not line:find("спасли",1,true))
local _,_,through=N.read(mountain.chronicle.book,bridge)
assert(through:find("горный посёлок",1,true))
print("PASS actual Chronicle links changed route and later own shipment",title,name)
