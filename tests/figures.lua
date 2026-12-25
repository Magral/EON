local E=require "scripts.eon"
-- Isolate the demographic tracker from the separate, deliberate stock transfers.
local original_work=E.FiguresWork.step
E.FiguresWork.step=function() end

local function clone(x)
    if type(x)~="table" then return x end
    local out={}
    for k,v in pairs(x) do out[k]=clone(v) end
    return out
end

local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

local function run(w,until_year)
    local r=E.RNG.for_biosphere(w)
    while w.meta.year<until_year do
        E.Biosphere.season_step(w,r)
        w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe")) end
    end
    return w
end

-- The pilot samples actual births/deaths in an oceanic settlement, without
-- consuming the planet RNG or changing a count, route, or founding date.
local seed=3874973
local world=run(E.WorldGen.generate(seed),138)
local figures=world.civilization.figures
local line=assert(figures.lines[1])
local root=assert(line.people[1])
assert(line.settlement_id=="settlement_1" and line.species_id=="filter_feeder")
assert(root.first_seen==88 and not root.birth_year and not root.parent_id)
assert(root.status=="dead" and root.death_year>root.first_seen)
local by_id,has_descendant={},false
for _,p in ipairs(line.people) do
    if p.parent_id then
        local parent=assert(by_id[p.parent_id])
        assert(p.relation=="biological" and p.birth_year>=parent.adult_year)
        assert(not parent.death_year or p.birth_year<parent.death_year)
        if p.birth_year>root.death_year and parent.parent_id~=nil then has_descendant=true end
    end
    by_id[p.id]=p
end
assert(has_descendant,"a later descendant born after the initial parent's death should exist in the fixture")
local baseline
local step=E.Figures.step
E.Figures.step=function() end
baseline=run(E.WorldGen.generate(seed),138)
E.Figures.step=step
world.civilization.figures=nil
assert(equal(world,baseline),"individual tracking changed the existing simulation")
world.civilization.figures=figures

-- Preserve the whole personal timeline at current save revision.
local previous_sys,storage=sys,{}
sys={
    load=function(path) return clone(storage[path] or {}) end,
    save=function(path,record) storage[path]=clone(record); return true end,
}
assert(E.Save.save(world,"figures_checks"))
local loaded=assert(E.Save.load("figures_checks"))
assert(equal(loaded.civilization.figures,figures))
assert(equal(run(loaded,144),run(world,144)),"save/load changed the next personal events")
sys=previous_sys

-- An old save has no personal record. Do not invent past births or names.
local loaded_old=baseline
step(loaded_old,loaded_old.meta.year)
assert(loaded_old.civilization.figures==nil)
local lost=run(E.WorldGen.generate(104729),140)
local collapse=lost.civilization.figures.lines[1]
assert(collapse.untraced==139)
local unknown=0
for _,p in ipairs(collapse.people) do
    if p.status=="untraced" then unknown=unknown+1; assert(not p.death_year) end
end
assert(unknown>0,"loss of a settlement should not fabricate a death record")
local Reader=require "scripts.figures_reader"
local ancestor=assert(Reader.select(world,1,1))
assert(ancestor.person.id==root.id and ancestor.child and not ancestor.parent)
local child=assert(Reader.select(world,1,ancestor.child))
assert(child.parent==1 and child.person.parent_id==root.id)
assert(Reader.story(ancestor):find(tostring(root.death_year),1,true))
assert(not Reader.select(E.WorldGen.generate(1)))
assert(Reader.select(world,1,1000).person_index==#world.civilization.figures.lines[1].people)
-- Ordinary register, no reserve actions: a birth, the oldest generation
-- dying and the next birth shift the three names by exactly one generation.
local third=Reader.select(world,1,child.child)
assert(third.person.birth_year==108 and third.person.death_year==139 and third.kin.turn)
assert(third.parent==2 and third.kin.grandparent==1 and third.child==8)
local tale=Reader.story(third)
assert(tale:find("Ориель, Шелун, Реиор",1,true) and tale:find("Шелун, Реиор, Илис",1,true))
assert(tale:find("119",1,true) and tale:find("122",1,true) and tale:find("139",1,true))
assert(Reader.story(Reader.select(world,1,third.child)):find("три поколения",1,true))
local later=Reader.select(world,1,10)
assert(later.parent==third.person_index and later.kin.gap and later.person.birth_year==128)
assert(Reader.story(later):find("не пересеклись",1,true))
local fourth_world=run(E.WorldGen.generate(1466206),140)
local four=Reader.select(fourth_world,1,8)
assert(four.kin.four and Reader.story(four):find("Саиир, Ориэ, Нарош и Вейель",1,true))
local missing=Reader.select(lost,1,4)
assert(missing.kin.overlap and Reader.story(missing):find("139-м след теряется",1,true))
assert(not Reader.story(missing):find("умирает",1,true))
local same_year=Reader.select(lost,1,5)
assert(same_year.person.birth_year==collapse.people[same_year.kin.grandparent].death_year)
assert(not same_year.kin.overlap and not same_year.kin.gap)
-- Reading every card must not mutate the reloaded simulation, even after
-- the rolling list of birth events has discarded the oldest names.
for li,family in ipairs(Reader.lines(loaded)) do
    for i in ipairs(family.people) do
        assert(Reader.story(Reader.select(loaded,li,i))==Reader.story(Reader.select(world,li,i)))
    end
end
assert(equal(loaded,world))
local detached={meta=world.meta,civilization={figures={lines={clone(line)},events={}}}}
assert(Reader.story(Reader.select(detached,1,4))==tale)
local people=detached.civilization.figures.lines[1].people
people[2].lineage_id="foreign"
assert(not Reader.select(detached,1,4).parent)
assert(not Reader.story(Reader.select(detached,1,4)):find("Шелун",1,true))
people[2]=clone(line.people[2])
people[2].death_year=people[4].birth_year
assert(not Reader.select(detached,1,4).parent)
people[2]=clone(line.people[2])
people[3].id=people[2].id
assert(not Reader.select(detached,1,4).parent)
assert(equal(run(loaded,145),run(world,145)),"reading relatives changed next season")
-- A repeated name and numeric position are not genealogical evidence.
child.person.relation=nil
assert(not Reader.select(world,1,child.person_index).parent)
assert(not Reader.story({person={name="Тал",first_seen=6,status="untraced"}}):find("умер",1,true))
print("Figures: ancestry, death vs lost contact, deterministic reload, unchanged world")

E.FiguresWork.step=original_work
