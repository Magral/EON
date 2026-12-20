-- Real accepted seasons supply the held states; edge and corruption stimuli
-- below are explicit negative fixtures, not a result about natural movement.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local M=require "scripts.local_nornik_cohort"
local View=require "scripts.local_nornik_view"
local function copy(t)
    if type(t)~="table" then return t end
    local x={};for k,v in pairs(t) do x[k]=copy(v) end;return x
end
local function equal(a,b)
    if a==b then return true end
    if type(a)~=type(b) or type(a)~="table" then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function clock(w) return w.meta.year*4+(w.planet.climate.season_index-1) end
local function next_clock(w)
    local n=clock(w)+1
    w.meta.year=math.floor(n/4);w.planet.climate.season_index=n%4+1
end
local function yes() return true end
local function through(w,at)
    while clock(w)<at do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        local r=assert(T.start(w))
        if r.phase=="choice" and r.choice_kind=="community" then
            w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
        else w=assert(T.advance_detached(w,yes)) end
    end
    return w
end
local function plant(w,fn)
    local x=copy(w)
    fn(x.chronicle[M.KEY],x)
    assert(not M.read(x),"invalid evidence admitted")
    assert(not View.read(x,"burrower_s13"),"the card must use the strict reader")
    local strict=assert(E.Save.boundary_stamp(x))
    local quote=assert(E.Save.civic_quote_stamp(x))
    x.chronicle[M.KEY]=nil
    assert(E.Save.boundary_stamp(x)==quote and strict~=quote,"only the reserved passive key is excluded from a quote")
end

local w=assert(W.new_standard(235245964,true,true))
assert(M.read(w).status=="armed")
assert(not M.read(W.new_standard(235245964,true)))
assert(not View.read(w,"burrower_s13"),"armed world cannot show inheritance")
assert(not M.read(E.WorldGen.generate(235245964)))
do
    local manual=assert(W.new_standard(1466206,true,true))
    local child=assert(E.Biosphere.speciate(manual,"burrower",{15},"synthetic explicit split"))
    assert(child.id and M.read(manual).status=="armed")
    -- An unsupported in-place calendar is no source of accepted evidence.
    E.Biosphere.season_step(manual,E.RNG.for_biosphere(manual))
    assert(not M.read(manual))
end
w=through(w,112) -- A's second winter is accepted; B is not born yet.
local prior=assert(M.read(w))
local s=prior.proof
assert(prior.status=="active" and s.A and not s.B and s.last.a>0 and s.A.tick==105)
assert(not View.read(w,s.child),"active A is not verified inheritance")
do
    local f=copy(w)
    local c=assert(M.begin(f))
    c.sp.populations[s.site]=s.last.n*.88
    assert(not M.read(f),"an active public witness cannot report stale local stock")
    assert(assert(M.begin(f)).stop=="carryover","the writer still sees the carryover checkpoint")
    f=through(f,113) -- Get closure via the legitimate saved-turn entry point.
    local closed=assert(M.read(f))
    assert(closed.status=="closed" and closed.closed.kind=="carryover" and closed.tick==112
        and closed.closed.tick==113 and equal(closed.proof,s))
end
do
    local f=copy(w)
    local c=assert(M.begin(f))
    local p=f.chronicle[M.KEY].proof
    -- Synthetic tiny-positive checkpoints catch values hidden by ROUND.
    p.last.n,p.last.a=1.5e-10,1.2e-10
    p.winters[2].n,p.winters[2].a=p.last.n,p.last.a
    c.sp.populations[s.site]=p.last.n
    assert(M.read(f),"the tiny fixture is otherwise structurally valid")
    c.sp.populations[s.site]=0
    assert(not M.read(f),"young mass cannot survive at zero native stock")
    c.sp.populations[s.site]=5e-11
    assert(not M.read(f),"a positive but smaller stock cannot cover the marked mass")
end
do
    local f=copy(w)
    local c=assert(M.begin(f))
    local n=c.n
    -- Exact positive retained count in this explicit synthetic birth case.
    M.birth(c,c.sp,s.site,n,.01,.001,n+1,n+.01-.001,f.planet.map.regions[s.site])
    assert(c.next.B and c.next.B.amount>0)
    local edge=f.planet.map.regions[s.site].neighbors[1]
    M.edge(c,c.sp,edge,s.site,.012)
    M.edge(c,c.sp,s.site,edge,.012) -- equal gross in/out, net zero
    M.after_migrate(c)
    next_clock(f)
    M.finish(c)
    local r=assert(M.read(f))
    assert(r.status=="closed" and r.closed.kind=="outgoing" and r.closed.tick==113
        and r.tick==112 and r.proof.B==nil and equal(r.proof,s))
end
do
    local f=copy(w)
    local c=assert(M.begin(f))
    local edge=f.planet.map.regions[s.site].neighbors[1]
    -- Unresolved incoming mass is not tagged or a new child.
    M.edge(c,c.sp,edge,s.site,.012)
    c.sp.populations[s.site]=c.n+.012
    M.after_migrate(c)
    next_clock(f)
    M.finish(c)
    local r=assert(M.read(f))
    assert(r.proof.last.n==s.last.n+.012 and r.proof.last.a==s.last.a
        and r.proof.last.b==0 and not r.proof.B)
end
do
    local f=copy(w)
    local c=assert(M.begin(f))
    local site=f.planet.map.regions[s.site]
    -- Exercise the real native hook upstream of the public cap, on a
    -- contrived low-fitness source. This does not change the live test world.
    local source=c.sp
    site.biome="ocean"
    local dest=f.planet.map.regions[site.neighbors[1]]
    dest.biome="grassland"
    dest.temperature=source.traits.thermal_optimum
    dest.moisture=source.traits.moisture_optimum
    source.populations[dest.id]=0
    local bios=f.planet.biosphere
    bios.last_migration_events={}
    for i=1,256 do bios.last_migration_events[i]={id=i} end
    local before=source.migration_out[s.site] or 0
    E.Biosphere.migrate(f.planet.map,bios,.25,true,nil,c)
    assert(c.stop=="outgoing" and source.migration_out[s.site]>before and #bios.last_migration_events==256)
    next_clock(f);M.finish(c)
    local r=assert(M.read(f))
    assert(r.status=="closed" and r.proof.last.a==s.last.a and not r.proof.B)
end
do
    local f=copy(w)
    local c=assert(M.begin(f))
    c.sp.populations[s.site]=c.n-.02
    M.check(c,"annual_society")
    assert(c.stop=="annual_society")
    next_clock(f);M.finish(c)
    local r=assert(M.read(f))
    assert(r.status=="closed" and r.closed.kind=="annual_society" and equal(r.proof,s))
end

w=through(w,119)
do
    local f=copy(w)
    local c=assert(M.begin(f))
    assert(c.next.B and c.tick==120)
    M.edge(c,c.sp,c.next.site,1,.005)
    next_clock(f);M.finish(c)
    local r=assert(M.read(f))
    assert(r.status=="closed" and r.tick==119 and r.closed.tick==120 and #r.proof.winters==3)
end
w=through(w,120)
local active=assert(M.read(w))
assert(active.status=="verified" and active.proof.B.parent==active.proof.A.id and #active.proof.winters==4)
local stamp=assert(E.Save.boundary_stamp(w))
assert(equal(View.read(w,active.proof.child),{site=100,origin=26,verified=30}))
assert(not View.read(w,"burrower") and not View.read(w,"filter_feeder") and not View.read(w,"burrower_s999"),
    "the origin species, another family and another branch own no local record")
assert(E.Save.boundary_stamp(w)==stamp,"reading the card does not alter the world")
do
    local old=through(assert(W.new_standard(235245964,true)),120)
    assert(not View.read(old,active.proof.child),"old save-equivalent world without the optional witness")
end
do
    local f=copy(w)
    for _,sp in ipairs(f.planet.biosphere.species) do
        if sp.id==active.proof.child then sp.extinct=true;sp.populations[active.proof.site]=0 end
    end
    assert(equal(M.read(f),active),"verified history is not a census of today's living stock")
end
for _,mut in ipairs({
    function(x)x.version=99 end,
    function(x)x.seed=x.seed+1 end,
    function(x)x.generator=x.generator+1 end,
    function(x)x.tick=x.tick+10 end,
    function(x)x.proof.site=x.proof.site+1 end,
    function(x)x.proof.parent_lineage="unrelated" end,
    function(x)x.proof.source_before=x.proof.source_before+.02 end,
    function(x)x.proof.split=x.proof.split+1 end,
    function(x)x.proof.child="burrower_s99" end,
    function(x)x.proof.A.trait="portrait_body" end,
    function(x)x.proof.A.tick=math.huge end,
    function(x)x.proof.B.parent="unrelated:A" end,
    function(x)x.proof.B.tick=x.proof.A.tick+1 end,
    function(x)x.proof.B.share=0 end,
    function(x)x.proof.B.amount=0/0 end,
    function(x)x.proof.last.a=-.01 end,
    function(x)x.proof.last.b=x.proof.last.n+1 end,
    function(x)x.proof.winters[4]=copy(x.proof.winters[3]) end,
    function(x)x.proof.outside_sources={"unrelated"} end,
    function(x,z)z.planet.biosphere.speciation_log={}end,
    function(x,z)
        local e=copy(z.planet.biosphere.speciation_log[1])
        for _,q in ipairs(z.planet.biosphere.speciation_log) do if q.id==x.proof.split then e=copy(q);break end end
        z.planet.biosphere.speciation_log[#z.planet.biosphere.speciation_log+1]=e
    end,
    function(x,z)z.planet.map.regions[x.proof.site].geological_activity=.99 end
}) do plant(w,mut) end
print("EON LOCAL NOR PASS: real native births, capped and zero-net gross outgoing, frozen B and winter, exact incoming, future/alien/tampered proof")
