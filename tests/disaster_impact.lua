local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Impact=require "scripts.disaster_impact"
local C=E.Chronicle
local function copy(v)
    if type(v)~="table" then return v end
    local t={} for k,x in pairs(v) do t[k]=copy(x) end
    return t
end
local function equal(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,p) return p end,
        save=function(k,v) files[k]=copy(v);return true end,
        load=function(k) return copy(files[k] or {}) end}
end
local function digest(w) return assert(E.Save.boundary_stamp(w)) end
local function entry(w,archive_id)
    for _,e in ipairs(w.chronicle.entries) do if e.id==archive_id then return e end end
end
local function event(w,native_id)
    for _,e in ipairs(w.planet.climate.disaster_log) do if e.id==native_id then return e end end
end
local function until_year(seed,y)
    local w=Slots.new_standard(seed,true)
    local rng=E.RNG.for_biosphere(w)
    while w.meta.year<y do
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"))
            C.collect(w)
        end
    end
    return w
end
local function legacy_until(seed,y)
    local current=C.collect
    C.collect=function(w) return current(w) end -- exact old archival call, same simulation
    local ok,w=pcall(until_year,seed,y)
    C.collect=current
    return assert(ok and w,w)
end
local function paired(seed,year,id,archive_id,kind,area,region,index)
    local old=legacy_until(seed,year)
    local world=until_year(seed,year)
    local raw=assert(event(world,id));local e=assert(entry(world,archive_id))
    local p=assert(C.disaster_impact(e))
    assert(raw.year==year and raw.kind==kind and #raw.region_ids==area and raw.region_ids[1]==region)
    assert(p.model==Impact.MODEL and p.version==1 and p.id==id and p.year==year and p.kind==kind)
    assert(p.intensity==raw.severity and p.wild_population_loss==raw.population_loss and p.wild_population_loss>0)
    assert(equal(p.region_ids,raw.region_ids) and equal(p.extinctions,raw.extinctions))
    assert(#p.extinctions==0) -- recorded none; not an unknown old value
    assert(e.ref==tostring(p.id) and e.region_id==region and not C.disaster_impact(entry(old,archive_id)))
    p.region_ids[1]=0;p.extinctions[1]="invalid"
    assert(C.disaster_impact(e).region_ids[1]==region and #C.disaster_impact(e).extinctions==0)
    local before=digest(world)
    assert(C.collect(world)==0 and digest(world)==before) -- don't regenerate a proof during reading
    assert(E.Save.save(world,"typed_disaster_"..index))
    local loaded=assert(E.Save.load("typed_disaster_"..index))
    assert(digest(loaded)==before and equal(C.disaster_impact(entry(loaded,archive_id)),C.disaster_impact(e)))
    local physical=copy(loaded)
    for _,h in ipairs(physical.chronicle.entries) do h.disaster_impact=nil end
    assert(digest(physical)==digest(old),"non-optional physics/RNG/history/cursor changed")
    print(("EON REAL DISASTER seed=%d year=%d archive=%d native=%d kind=%s area=%d intensity=%.12f wild_loss=%.12f"):format(
        seed,year,archive_id,id,kind,area,raw.severity,raw.population_loss))
    return loaded,old
end

local wide,old=paired(1466206,90,2,109,"volcanic_winter",128,1,1)
local local_case=paired(87867631,141,5,96,"heatwave",1,67,2)
local actual=assert(event(wide,2))
local good=assert(entry(wide,109))
local map=wide.planet.map.regions
local species=wide.planet.biosphere.species

-- Corrupt or absent input is unavailable, not zero. No default values from
-- today's map and no inference from the old localized severity string.
local function reject(callback)
    local bad=copy(actual);callback(bad)
    assert(not Impact.project(bad,map,species))
end
reject(function(d) d.population_loss=nil end)
reject(function(d) d.population_loss=-1 end)
reject(function(d) d.population_loss=math.huge end)
reject(function(d) d.population_loss=0/0 end)
reject(function(d) d.severity=0 end)
reject(function(d) d.severity=1.5 end)
reject(function(d) d.id=0 end)
reject(function(d) d.kind="unknown" end)
reject(function(d) d.region_ids={} end)
reject(function(d) d.region_ids={1,1} end)
reject(function(d) d.region_ids={1,99999} end)
reject(function(d) d.region_ids={[1]=1,[3]=3} end)
reject(function(d) d.extinctions=nil end)
reject(function(d) d.extinctions={"unknown_species"} end)
reject(function(d) d.extinctions={42} end)
local zero=copy(actual);zero.population_loss=0
assert(Impact.project(zero,map,species).wild_population_loss==0)
local function reject_read(callback)
    local bad=copy(good);callback(bad)
    assert(not C.disaster_impact(bad))
end
reject_read(function(e) e.ref="99" end)
reject_read(function(e) e.year=e.year+1 end)
reject_read(function(e) e.source="biome" end)
reject_read(function(e) e.region_id=2 end)
reject_read(function(e) e.extinctions={"unrelated"} end)
reject_read(function(e) e.disaster_impact.version=2 end)
reject_read(function(e) e.disaster_impact.region_ids={} end)

-- A legacy world can need to recreate its index from raw history (even at
-- the same year as the disaster). Recollection without the fresh roll proof
-- must not backfill the optional receipt.
local reread=copy(old)
reread.chronicle.entries={};reread.chronicle.sequence=0;reread.chronicle.cursors={}
assert(C.collect(reread)>0)
local found
for _,e in ipairs(reread.chronicle.entries) do
    if e.source=="disaster" and e.ref=="2" then assert(not C.disaster_impact(e));found=true end
end
assert(found and C.collect(reread)==0)

-- Synthetic linkage control only: the naturally sampled rows have no named
-- extinctions. An exact native listed ID keeps the old same-year link; no
-- different species can acquire that relationship just because it vanished.
local function controlled_links(project)
    local w=E.WorldGen.generate(19);w.meta.year=1
    local b=w.planet.biosphere
    local selected,other=b.species[1],b.species[2]
    selected.extinct=true;other.extinct=true
    local d={id=1,year=1,kind="storm",severity=.2,population_loss=.01,
        region_ids={3},extinctions={selected.id}}
    b.extinction_log={{year=1,species_id=selected.id},{year=1,species_id=other.id}}
    w.planet.climate.disaster_log={d};w.planet.climate.event_sequence=1
    assert(C.collect(w,project and d or nil)>=3)
    local r,x,z
    for _,e in ipairs(w.chronicle.entries) do
        if e.source=="disaster" then r=e
        elseif e.kind=="extinction" and e.species_id==selected.id then x=e
        elseif e.kind=="extinction" and e.species_id==other.id then z=e end
    end
    assert(r and x and z and x.related_id==r.id and not z.related_id)
    return r, x, z, selected.id
end
local r,x,z,l=controlled_links(true)
local a,b,c=controlled_links(false)
local recorded=assert(C.disaster_impact(r))
assert(#recorded.extinctions==1 and recorded.extinctions[1]==l)
r.disaster_impact=nil; assert(equal(r,a) and equal(x,b) and equal(z,c))

-- This optional recorded consequence is not a new meaningful-turn stop.
local w=assert(Slots.new_standard(87867631,true))
assert(T.enable_observations(w))
local status
repeat
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));C.collect(w) end
    status=T.status(w)
    if not status or status.phase~="seeking" then status=assert(T.start(w))
    else w,status=T.advance_detached(w,function() return true end);assert(w,status) end
until w.meta.year>=18
local archival=assert(entry(w,11))
assert(archival.kind=="disaster" and C.disaster_impact(archival))
assert(status.phase=="seeking") -- an actual event, without stopping/pausing the turn

assert(Slots.save(1,wide) and Slots.save(2,local_case) and Slots.save(3,old))
print("EON DISASTER IMPACT PASS: detached measured scope/units, protected legacy/no backfill, determined actual extinction link, strict physical and original journal parity")
return true
