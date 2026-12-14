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
local collapse=run(E.WorldGen.generate(104729),140).civilization.figures.lines[1]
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
-- A repeated name and numeric position are not genealogical evidence.
child.person.relation=nil
assert(not Reader.select(world,1,child.person_index).parent)
assert(not Reader.story({person={name="Тал",first_seen=6,status="untraced"}}):find("умер",1,true))
print("Figures: ancestry, death vs lost contact, deterministic reload, unchanged world")

E.FiguresWork.step=original_work
