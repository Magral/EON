local E=require "scripts.eon"
local V=require "scripts.story_view"
local N=require "scripts.narrator"
local Editor=require "scripts.story_editor"
local Observations=require "scripts.story_observations"
local Institutions=require "scripts.story_institutions"
local Science=require "scripts.science"

local function clone(x)
    if type(x)~="table" then return x end
    local out={}
    for k,v in pairs(x) do out[k]=clone(v) end
    return out
end
local world=E.WorldGen.generate(210086374)
local s={world=world,rng=E.RNG.for_biosphere(world),season_duration=.65}
V.connect(s,true)
local original=Science.step
local measured={}
Science.step=function(w,y)
    local town
    if y==215 or y==266 then
        for _,t in ipairs(w.civilization.settlements) do
            if t.id=="settlement_6" then town=t break end
        end
    end
    local before,stage
    if town then before,stage=town.science.knowledge,town.science.institute end
    local r=original(w,y)
    if town then
        measured[y]={stage,town.science.institute,
            town.science.knowledge-before-town.science.imported,town.region_id,town.civilization_id}
    end
    return r
end
while world.meta.year<266 or s.story_step do
    if not V.advance(s) then V.action(s,"story_skip") end
end
Science.step=original

local raw=world.civilization.science.events
local function institution(kind,year)
    for _,e in ipairs(raw) do
        if e.kind==kind and e.year==year and e.region_id==26 then return e end
    end
    error("missing generated institute "..kind)
end
local first,last=institution("school",215),institution("university",266)
for _,e in ipairs{first,last} do
    local h,m=e.institution,measured[e.year]
    assert(h.settlement=="settlement_6" and e.civilization_id=="civilization_1")
    assert(h.from==m[1] and h.to==m[2] and math.abs(h.work-m[3])<1e-10)
    assert(e.region_id==m[4] and e.civilization_id==m[5])
    assert(h.paid==(h.to==1 and .8 or 2))
end
assert(first.institution.field=="energy" and last.institution.field=="information")
local lines={}
Observations.append(world,lines)
local selected
for _,line in ipairs(Editor.notes(lines)) do if line.source=="institution" then selected=line end end
assert(selected and #selected.pages==2)
local school,univ=unpack(selected.pages)
assert(school.year==215 and univ.year==266 and school.region==26 and univ.region==26)
assert(univ.observation.institution.school.id==school.id)
local _,opening=N.read(world.chronicle.book,school)
local title,body,tail=N.read(world.chronicle.book,univ)
assert(opening:find("энергетикой",1,true))
assert(title=="От школы к университету" and body:find("215",1,true))
assert(tail:find("способами передачи знаний",1,true))
print("PASS",210086374,26,first.institution.settlement,school.year,univ.year)
print(opening)
print(title,body,tail)

-- Location alone, the wrong society and unrecorded work cannot explain a
-- different town's change. Legacy events remain usable in their old journal.
local changed=clone(first)
changed.institution.settlement="replaced_settlement_6"
assert(not Institutions.pages({changed,last})[2].observation.institution.school)
changed=clone(first)
changed.civilization_id="other_society"
assert(not Institutions.pages({changed,last})[2].observation.institution.school)
changed=clone(first)
changed.institution=nil
assert(#Institutions.pages({changed,last})==1)
changed=clone(last)
changed.institution.work=nil
local page=Institutions.pages({changed})[1]
assert(not page.observation.institution.field)
assert(not select(2,N.read(world.chronicle.book,page)):find("способами передачи знаний",1,true))

local previous_sys=sys
local saves={}
sys={load=function(path) return clone(saves[path] or {}) end,
    save=function(path,x) saves[path]=clone(x); return true end}
assert(E.Save.save(world,"science_215_266"))
local loaded=assert(E.Save.load("science_215_266"))
sys=previous_sys
local records=Institutions.pages(loaded.civilization.science.events)
local after
for _,c in ipairs(records) do if c.id==univ.id then after=c end end
assert(after and after.observation.institution.school.id==school.id)
assert(loaded.meta.year==266)
print("PASS save/load, read-only rendering, legacy and mismatched identity")

