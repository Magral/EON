-- Real ordinary worlds, using only normal season advancement and observation.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local S=require "scripts.figure_epoch_style"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function same(a,b)
    if a==b then return true end
    if type(a)~=type(b) or type(a)~="table" then return false end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function step(w,year)
    while w.meta.year<year do
        local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
end
local function event(w,id)
    for i,e in ipairs(w.chronicle.entries) do
        if e.id==id then return e,i end
    end
end
local function focus(w,index)
    local line=w.civilization.figures.lines[1]
    return line,line.people[index]
end
local function verify(w,line,p,want)
    local before=assert(E.Save.boundary_stamp(w))
    local got=S.history(w,line,p)
    assert(#got==#want)
    for i,a in ipairs(want) do
        local row=got[i]
        assert(row.year==a[1] and row.event_id==a[2] and row.kin_id==a.kin_id
            and row.outfit.kit==a[3] and row.is_current==false)
        if a.kin_id then
            assert(same(row.when,{year=a[1],kin_id=a.kin_id}) and row.outfit.source==a.source)
        else
            assert(same(S.date(w,line,p,row.event_id),row.when))
        end
        assert(same(S.resolve(w,line,p,row.when),row.outfit))
    end
    assert(E.Save.boundary_stamp(w)==before)
    return got
end

local plant=assert(W.new_standard(87867631,true,true))
step(plant,128)
local line,p=focus(plant,1)
assert(p.id=="lineage.civilization_1.1" and p.name=="Реиам" and p.portrait.k==1931601191)
verify(plant,line,p,{})
step(plant,148)
local fern={{128,82,1},{147,100,2}}
local first=verify(plant,line,p,fern)
assert(p.status=="resident" and first[1].outfit.style=="Ранние орудия" and first[2].outfit.style=="Земледелие и разведение")
assert(first[2].year<plant.meta.year and not S.resolve(plant,line,p,S.date(plant,line,p,74)))

local ocean=assert(W.new_standard(1466206,true,true))
step(ocean,142)
local school,member=focus(ocean,9)
assert(member.name=="Таран" and member.id=="lineage.civilization_1.9" and member.portrait.k==1271062809)
-- The society knew filtration in 114, four years before Taran reached adulthood.
local early_date=assert(S.date(ocean,school,member,133))
assert(early_date.year==114 and member.adult_year==118 and not S.resolve(ocean,school,member,early_date))
local taran=verify(ocean,school,member,{{123,nil,2,kin_id=21,source=133},{142,180,3}})
step(ocean,227)
local person2=school.people[84]
assert(person2.name=="Таиис" and person2.first_seen==192)
local current=assert(S.resolve(ocean,school,person2,S.date(ocean,school,person2)))
assert(current.kit==4 and current.source==282 and current.style=="Механические сети")
verify(ocean,school,person2,{}) -- no invented pre-birth metallurgy picture

local ground=assert(W.new_standard(1047290,true,true))
step(ground,120)
local ground_line,ground_person=focus(ground,2)
assert(ground_person.name=="Таиун" and ground_person.portrait.k==1129239951)
verify(ground,ground_line,ground_person,{{99,86,1},{120,103,2}})

-- Isolated damaged/different saves: no accumulation, no label-only history,
-- no wrong owner, and no inferred temporal order at a life boundary.
local function negative(rewrite)
    local w=copy(plant);local l,x=focus(w,1)
    rewrite(w,l,x)
    assert(#S.history(w,l,x)==0)
end
negative(function(w) local _,i=event(w,82);table.remove(w.chronicle.entries,i) end)
negative(function(w) event(w,100).society_id="civilization_unrelated" end)
negative(function(w) event(w,100).region_id=95 end)
negative(function(w) event(w,100).kind="founding" end)
negative(function(w) w.chronicle.entries[#w.chronicle.entries+1]=copy(event(w,100)) end)
negative(function(_,l) l.founding.version=2 end)
negative(function(_,_,x) x.portrait.v=2 end)
negative(function(_,_,x) x.id="lineage.civilization_1.753" end)
negative(function(_,_,x) x.first_seen=128 end)
negative(function(_,_,x) x.status="dead";x.death_year=147 end)
negative(function(_,l,x) x.status="untraced";l.untraced=147 end)
assert(#S.history(plant,line,copy(p))==0) -- clone/name is not a registry record

-- ID order is authoritative within a year, even when storage order differs.
local reordered=copy(plant)
local rline,rp=focus(reordered,1)
event(reordered,82).year=147
for i=1,math.floor(#reordered.chronicle.entries/2) do
    local j=#reordered.chronicle.entries-i+1
    reordered.chronicle.entries[i],reordered.chronicle.entries[j]=reordered.chronicle.entries[j],reordered.chronicle.entries[i]
end
verify(reordered,rline,rp,{{147,82,1},{147,100,2}})
print("EON FIGURE EPOCH HISTORY",p.name,first[1].event_id,first[2].event_id,member.name,taran[1].kin_id,taran[1].outfit.source,taran[2].event_id,ground_person.name,86,103)
