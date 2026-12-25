local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Story=require "scripts.chronicle_discovery"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local bundled=msg and sys and sys.get_save_file
if not bundled then
    local files={}
    sys={save=function(k,t) files[k]=copy(t);return true end,load=function(k) return copy(files[k] or {}) end}
end
local cases={{1047290,155,128,"engineering","Точное производство"},
    {87867631,268,216,"energy","Эффективные энергосети"}}
local function run(q)
    local seed,year,id,field,title=unpack(q)
    local w=assert(W.new_standard(seed,true,true))
    local function observe()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    local r=E.RNG.for_biosphere(w)
    while w.meta.year<year-1 do
        E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state();observe()
    end
    local function yes() return true end
    for _=1,80 do
        if w.meta.year>=year then break end
        local t=T.status(w)
        if not t or t.phase~="seeking" then t=assert(T.start(w)) end
        if t.phase=="seeking" then w,t=T.advance_detached(w,yes);assert(w,t) end
        if t.phase=="choice" and t.choice_kind=="creator" then observe()
        elseif t.phase=="choice" and t.choice_kind=="community" then w=assert(T.resolve_community(w,t.choice_id,"delegate",yes)) end
    end
    local function find(world)
        for _,e in ipairs(world.chronicle.entries) do if e.id==id then return e end end
    end
    local function society(world)
        for _,v in ipairs(world.civilization.societies) do if v.id=="civilization_1" then return v end end
    end
    local e=assert(find(w))
    assert(w.meta.year==year and e.year==year and e.society_id=="civilization_1" and e.detail==title)
    assert(society(w).science.discoveries[field]==year)
    local stamp=assert(E.Save.boundary_stamp(w))
    local p=assert(Story.read(w,e))
    assert(p.title==title and p.field==field and type(p.society)=="string" and p.society~="")
    assert(stamp==E.Save.boundary_stamp(w))
    assert(W.save(1,w))
    local f=assert(W.load(1))
    local retained=assert(find(f))
    assert(stamp==E.Save.boundary_stamp(f) and Story.read(f,retained).body==p.body)
    assert(not Story.read(f,copy(retained)))
    f.chronicle.entries[#f.chronicle.entries+1]=copy(retained)
    assert(not Story.read(f,retained));table.remove(f.chronicle.entries)
    local alternate=copy(f)
    local alt=assert(society(alternate))
    alt.science.discoveries[field]=year+1
    assert(not Story.read(alternate,find(alternate)))
    alt.science.discoveries[field]=nil
    assert(not Story.read(alternate,find(alternate)))
    -- Factor isolation on a disposable replay, never written to the game save;
    -- both copies start with the actual same resources and society on open.
    local replay=copy(f)
    local report
    if field=="engineering" then
        local start=society(replay).technology.industry
        assert(E.Technology.step(replay,year+1) and E.Technology.step(alternate,year+1))
        local improved=society(replay).technology.industry
        local narrow=alt.technology.industry
        assert(improved>narrow and narrow>start)
        local remaining=0
        for i,s in ipairs(replay.civilization.settlements) do
            local twin=alternate.civilization.settlements[i]
            assert(s.id==twin.id and math.abs(s.materials-twin.materials)<1e-10)
            remaining=remaining+s.materials
        end
        report=("industry %0.6f vs %0.6f, same materials %0.6f"):format(improved,narrow,remaining)
    else
        assert(E.Science.step(replay,year+1) and E.Science.step(alternate,year+1))
        local a,b=society(replay).science,alt.science
        assert(a.energy_demand>0 and math.abs(a.energy_demand-b.energy_demand)<1e-10 and a.clean_share>b.clean_share)
        assert(a.energy_coverage>=b.energy_coverage-1e-10 and a.fuel_used<=b.fuel_used+1e-10)
        assert(a.energy_coverage>b.energy_coverage+1e-10 or a.fuel_used<b.fuel_used-1e-10)
        report=("same demand %0.6f, clean share %0.6f vs %0.6f, fuel %0.6f vs %0.6f"):format(a.energy_demand,a.clean_share,b.clean_share,a.fuel_used,b.fuel_used)
    end
    assert(stamp==E.Save.boundary_stamp(assert(W.load(1))))
    print("EON DISCOVERY READY",seed,year,id,stamp,report,p.body)
end
if bundled then return {run=function(i) run(assert(cases[i])) end} end
for _,q in ipairs(cases) do run(q) end
