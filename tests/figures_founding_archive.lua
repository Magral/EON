local E=require "scripts.eon"
local Turn=require "scripts.civilization_turn"
local Slots=require "scripts.world_slots"
local Figures=require "scripts.figures_reader"

local function copy(x)
    if type(x)~="table" then return x end
    local out={}; for k,v in pairs(x) do out[k]=copy(v) end
    return out
end
local function save() return true end
local function ordinary(seed,year)
    local w=assert(Slots.new_standard(seed,true))
    local r=assert(Turn.start(w))
    while w.meta.year<year do
        if r.phase=="seeking" then w,r=Turn.advance_detached(w,save);assert(w,r)
        elseif r.phase=="choice" then
            assert(r.choice_kind=="creator")
            assert(E.Creator.choose(w,r.choice_id,"observe"))
            E.Chronicle.collect(w);r=assert(Turn.start(w))
        else
            assert(r.phase=="chapter" or r.phase=="quiet")
            r=assert(Turn.start(w))
        end
    end
    assert(not w.civilization.figures_work_enabled)
    return w
end

local function records(w)
    local founding
    for off=0,80,4 do
        for i,e in ipairs(E.Chronicle.page(w,off,"civilization",4)) do
            print("EON KIN ARCHIVE ROW",w.meta.seed,off,i,e.id,e.year,e.region_id,e.kind)
            if e.kind=="founding" and e.society_id=="civilization_1" then founding=e end
        end
    end
    return assert(founding)
end
local function saved(slot,w)
    if not sys or not sys.get_save_file then return w end
    assert(Slots.save(slot,w))
    local loaded=assert(Slots.load(slot))
    assert(E.Save.boundary_stamp(w)==E.Save.boundary_stamp(loaded))
    return loaded
end

local main=saved(1,ordinary(104729,120))
local first=records(main)
assert(first.id==82 and first.year==97 and first.region_id==23)
local before=assert(E.Save.boundary_stamp(main))
local l=assert(Figures.founding_target(main,first.id))
assert(l.line_index==1 and l.line_id=="lineage.civilization_1" and l.event_id==first.id)
local a=assert(Figures.select(main,l.line_index,1))
local b=assert(Figures.select(main,l.line_index,a.child))
assert(a.person.name=="Саиен" and b.person.name=="Севам" and b.parent==a.person_index)
assert((table.concat(Figures.life_labels(a,120),"|"))=="Первая запись: 97|Смерть: 117")
assert((table.concat(Figures.life_labels(b,120),"|"))=="Рождение: 101|Зрелость: 109")
assert(#Figures.episodes(a.line)==0 and before==E.Save.boundary_stamp(main))
local gone=copy(b);gone.person.status="untraced";gone.line.untraced=119
assert((table.concat(Figures.life_labels(gone,120),"|"))=="Рождение: 101|Зрелость: 109|След потерян: 119")
assert((table.concat(Figures.life_labels(b,108),"|"))=="Рождение: 101")
local old_death=copy(a);old_death.line.untraced=119
assert((table.concat(Figures.life_labels(old_death,120),"|"))=="Первая запись: 97|Смерть: 117")

local other=saved(2,ordinary(3874973,110))
local second=records(other)
local matched=assert(Figures.founding_target(other,second.id))
assert(second.year==88 and second.region_id~=first.region_id and matched.event_id~=first.id)
local alien=assert(Figures.select(other,matched.line_index,1))
assert(alien.person.name=="Ориель")
assert(not Figures.founding_target(other,first.id))

local function reject(change)
    local w=copy(main)
    local target=assert(Figures.founding_target(w,first.id))
    local f=w.civilization.figures
    local event
    for _,e in ipairs(w.chronicle.entries) do if e.id==first.id then event=e end end
    change(w,f,f.lines[target.line_index],event)
    assert(not Figures.founding_target(w,first.id))
end
reject(function(w) w.civilization.figures=nil end) -- genuine old schema
reject(function(_,f) table.remove(f.events,1) end) -- bounded witness aged out
reject(function(_,f,l) f.lines[2]=copy(l) end)
reject(function(_,f) f.events[3]=copy(f.events[1]) end)
reject(function(w,_,_,e) w.chronicle.entries[#w.chronicle.entries+1]=copy(e) end)
reject(function(_,_,l) l.people[2].id=l.people[1].id end)
reject(function(_,_,l) l.society_id="civilization_unrelated" end)
reject(function(w) table.insert(w.civilization.societies,copy(w.civilization.societies[1])) end)
reject(function(_,_,_,e) e.species_id="unrelated_species" end)
reject(function(_,f) f.events[1].settlement_id="other_town" end)
reject(function(_,f) f.events[1].region_id=99 end)
reject(function(_,f) f.events[1].year=96 end)
reject(function(_,_,_,e) e.kind="settlement" end)
reject(function(_,_,_,e) e.predecessor_id="civilization_restored" end)
reject(function(_,_,_,e) e.region_id=0 end)
print("EON FIGURES FOUNDING ARCHIVE PASS",first.id,second.id,"ordinary demographic records only")
