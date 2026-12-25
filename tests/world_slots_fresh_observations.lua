local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local Slots=require "scripts.world_slots"
local Policy=require "scripts.turn_observation_policy"

local function copy(x)
    if type(x)~="table" then return x end
    local o={} for k,v in pairs(x) do o[k]=copy(v) end
    return o
end
local fixtures={}
if not sys or not sys.get_save_file then
    local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    sys={get_save_file=function(_,n) return root.."/"..n end,
        save=function(path,w)
            local file=assert(io.open(path,"wb"));file:write("test-save");file:close()
            fixtures[path]=copy(w);return true
        end,load=function(path) return copy(fixtures[path] or {}) end}
end
local source_path=sys.get_save_file
local function isolated(name,fn)
    sys.get_save_file=function(app,n) return source_path(app,"ordinary_observation_"..name.."_"..n) end
    local ok,e=pcall(fn)
    sys.get_save_file=source_path
    if not ok then error(e,0) end
end
local function seed_in_slot(index,current,seed)
    return Slots.open(index,{active=Slots.active(),current=current,seed=seed,time=0,
        normal_turns=true,fresh_standard=true})
end
local function file(name)
    return sys.get_save_file("eon",name)
end
local function missing(index)
    local w,why=Slots.load(index);assert(not w and why=="save_not_found",tostring(why))
end
local function stamp(w) return assert(E.Save.boundary_stamp(w)) end

local function civil_until(w,y)
    local least
    while w.meta.year<y or not least do
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe")); E.Chronicle.collect(w)
        end
        local s=T.status(w)
        if s and s.phase=="choice" and s.choice_kind=="community" then
            local q=assert(T.community_quote(w))
            w=assert(T.resolve_community(w,q.id,q.can_decline and "decline" or "delegate",function() return true end))
        elseif not s or s.phase~="seeking" then T.start(w)
        else w=assert(T.advance_detached(w,function() return true end)) end
        s=T.status(w)
        if s and s.phase=="chapter" then
            if s.event_id==134 then assert(w.meta.year==114); least=true end
            if s.event_id==282 then
                local e=assert(T.observation(w,282))
                assert(w.meta.year==227 and e.from==0 and e.to==1 and least)
                return w
            end
        end
        assert(w.meta.year<=y,"missed live Archive-generated chapter")
    end
    error("missed valid era chapter")
end

isolated("boot",function()
    assert(Slots.active()==1);missing(1);missing(2);missing(3)
    local w,f=Slots.new_bootstrap(1466206,true,1,"save_not_found")
    assert(f and w.meta.year==0 and w.meta.seed==1466206 and Policy.enabled(w))
    assert(w.civilization.figure_mortality_carry_version==1 and w.civilization.figure_birth_sampling_version==1 and w.civilization.figure_capacity_sampling_version==1) -- genuine committed first launch, not load-time migration
    local saved=assert(Slots.load(1));assert(stamp(w)==stamp(saved))
    -- The y0 startup writes once, before any attempt to display it.
    assert(not io.open(file("eon_world_backup"),"rb"))
end)

isolated("archive",function()
    local current=Slots.new_standard(15050,true)
    local r=E.RNG.for_biosphere(current)
    while not current.creator.pending do E.Biosphere.season_step(current,r) end
    current.rng_states.biosphere=r:get_state()
    assert(not Policy.enabled(current) and Slots.save(1,current))
    local parent=stamp(current)
    local requested=assert(seed_in_slot(2,current,1466206))
    assert(requested.meta.year==0 and requested.meta.seed==1466206 and Policy.enabled(requested))
    assert(stamp(requested)==stamp(assert(Slots.load(2))) and Slots.active()==2)
    local retained=assert(Slots.load(1));assert(stamp(retained)==parent and retained.creator.pending)
    local old=assert(Slots.open(1,{active=2,current=requested,time=0}))
    assert(stamp(old)==parent and not Policy.enabled(old) and Slots.active()==1)
    -- A stale empty-slot UI request cannot replace an existing new world.
    local not_new,why=seed_in_slot(2,old,17)
    assert(not not_new and why=="new_world_slot_not_empty")
    assert(stamp(assert(Slots.load(2)))==stamp(requested) and Slots.active()==1)
    -- Same actual Archive-produced, re-opened world through official turns.
    local w=assert(Slots.open(2,{active=1,current=old,time=0}))
    assert(Policy.enabled(w))
    w=civil_until(w,228)
    assert(w.meta.year==227 and T.status(w).event_id==282)
    assert(Slots.save(2,w));local resumed=assert(Slots.load(2))
    assert(stamp(resumed)==stamp(w) and T.observation(resumed,282).to==1)
    assert(T.start(resumed).event_id==283 and T.related(resumed,283)[1]==284)
end)

isolated("old",function()
    local old=Slots.new_standard(1234567,true)
    assert(Slots.save(2,old) and not Policy.enabled(old))
    local bootstrap,committed=Slots.new_bootstrap(1466206,true,1,"save_not_found")
    assert(committed and not Policy.enabled(bootstrap)) -- not another first install
    assert(stamp(assert(Slots.load(2)))==stamp(old)) -- even y0 old saves are unchanged
    local replacement=assert(Slots.open(2,{active=1,current=bootstrap,replace=true,
        seed=1047290,time=0,normal_turns=true}))
    assert(replacement.meta.seed==1047290 and replacement.meta.year==0 and not Policy.enabled(replacement))
end)

isolated("preview",function()
    local ticket,card=Slots.preview_new_world(1466206,function(_,map) return #map.regions==128 end)
    assert(ticket and card.seed==1466206 and card.year==0)
    local height=card.preview.regions[1].elevation
    card.preview.regions[1].elevation=-99 -- the game's held planet is not a GUI view
    missing(2)
    local w=assert(Slots.create_from_preview(2,ticket,true))
    local control=assert(Slots.new_standard(1466206,true,true))
    assert(w.planet.map.regions[1].elevation==height and Policy.enabled(w) and Slots.active()==1)
    assert(stamp(w)==stamp(control) and stamp(w)==stamp(assert(Slots.load(2))))
    w=assert(Slots.load(2))
    local F=require "scripts.figures_reader"
    local function founding(z)
        while not z.civilization.societies[1] and z.meta.year<90 do
            if z.creator.pending then assert(E.Creator.choose(z,z.creator.pending.id,"observe")); E.Chronicle.collect(z) end
            assert(T.start(z)); z=assert(T.advance_detached(z,function() return true end))
        end
        local l,p,art=F.founding_portrait(z,93)
        assert(z.meta.year==81 and l and p and p.id==l.id..".1" and p.name=="Каор" and l.founding.event_id==1 and l.founding.person_id==p.id and l.founding.region_id==75 and art=="filter_b_swimming")
        return z,p.id
    end
    local id;w,id=founding(w)
    control=founding(control)
    assert(stamp(w)==stamp(control) and Slots.save(2,w) and stamp(assert(Slots.load(2)))==stamp(w))
    print("Ordinary preview + direct start: same founding #93/81",id,stamp(w))
    -- A real decline is a player choice, not a save failure. Both forks start at the same stop.
    local forked=false
    for _=1,80 do
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,function() return true end);assert(w,r) end
        if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.choice_kind=="community" then
            local q=assert(T.community_quote(w))
            if q.can_decline then
                local basis=stamp(w)
                local reject,why=T.resolve_community(w,q.id,"decline",function() return false end)
                assert(not reject and why=="normal_situation_save_failed" and stamp(w)==basis)
                local take,res=assert(T.resolve_community(w,q.id,"delegate",function() return true end))
                local pass,rp=assert(T.resolve_community(w,q.id,"decline",function() return true end))
                assert(res.receipt.status=="acted" and rp.receipt.status=="declined" and stamp(take)~=stamp(pass) and stamp(w)==basis)
                assert(Slots.save(2,pass) and stamp(assert(Slots.load(2)))==stamp(pass))
                print("Fresh preview branches",w.meta.year,q.id,res.receipt.command,rp.receipt.command)
                forked=true;break
            else w=assert(T.resolve_community(w,q.id,"delegate",function() return true end)) end
        end
    end
    assert(forked)
    local first=assert(Slots.begin_first_society(3,1466206,"observe_new_evolution"))
    local step
    repeat step=assert(Slots.step_first_society(first)) until step.phase=="ready"
    local prior=assert(Slots.create_from_first_society(3,first))
    assert(prior.meta.year>0 and not Policy.enabled(prior) and Slots.active()==1)
end)

-- The optional normal sandbox and authored previews are not generic normal commits.
isolated("preview_refusal",function()
    local old=assert(Slots.new_standard(1047290,true));assert(Slots.save(1,old))
    local prior=stamp(old)
    local function ordinary() return assert(Slots.preview_new_world(1466206,function() return true end)) end
    local t=ordinary();local init=T.enable_observations
    T.enable_observations=function() return nil,"controlled_marker_refusal" end
    local no,why=Slots.create_from_preview(2,t,true)
    T.enable_observations=init
    assert(not no and why=="controlled_marker_refusal")
    assert(select(2,Slots.create_from_preview(2,t,true))=="new_world_preview_expired")
    t=ordinary();local writer=E.Save.write_new
    E.Save.write_new=function() return nil,"controlled_storage_refusal" end
    no,why=Slots.create_from_preview(2,t,true);E.Save.write_new=writer
    assert(not no and why=="controlled_storage_refusal" and Slots.active()==1)
    missing(2);assert(stamp(assert(Slots.load(1)))==prior)
    t=ordinary();assert(select(2,Slots.create_from_preview(1,t,true))=="new_world_slot_active")
    local plain=assert(Slots.create_from_preview(2,t,false))
    assert(stamp(plain)==stamp(E.WorldGen.generate(1466206)) and not Policy.enabled(plain))
end)

local function authored(mode,prepare)
    isolated("preview_"..mode,function()
        local t=assert(prepare());local no,why=Slots.create_from_preview(2,t,true)
        assert(not no and why=="normal_situation_standard_required" and Slots.active()==1);missing(2)
        local origin=assert(Slots.create_from_preview(2,assert(prepare()),false))
        assert(origin.planet[mode.."_origin"] and not Policy.enabled(origin)
            and not origin.civilization.founding_families_version and not origin.civilization.figure_mortality_carry_version)
        assert(stamp(origin)==stamp(assert(Slots.load(2))) and Slots.active()==1)
    end)
end
authored("shaorn",function() return Slots.preview_shaorn_world(47128050) end)
authored("kalduzh",function() return Slots.preview_kalduzh_world(15050,"subglacial") end)

isolated("no_fake_new",function()
    local old=Slots.new_standard(1047290,true)
    assert(Slots.save(1,old));local fixed=stamp(old)
    local f=assert(io.open(file("eon_world_2_backup"),"wb"));f:write("unreadable backup");f:close()
    local rejected,why=seed_in_slot(2,old,1466206)
    assert(not rejected and why=="new_world_slot_not_empty" and Slots.active()==1)
    local a=assert(io.open(file("eon_world_2_backup"),"rb"))
    assert(a:read("*a")=="unreadable backup");a:close()
    assert(stamp(assert(Slots.load(1)))==fixed)
end)

isolated("failure",function()
    local old=Slots.new_standard(1047290,true)
    assert(Slots.save(1,old));local fixed=stamp(old)
    local mark=T.enable_observations
    T.enable_observations=function() return nil,"controlled_marker_refusal" end
    local rejected,why=seed_in_slot(2,old,1466206)
    T.enable_observations=mark
    assert(not rejected and why=="controlled_marker_refusal" and Slots.active()==1)
    missing(2);assert(stamp(assert(Slots.load(1)))==fixed)
    local writer=E.Save.write_new
    E.Save.write_new=function() return nil,"controlled_storage_refusal" end
    rejected,why=seed_in_slot(2,old,1466206)
    E.Save.write_new=writer
    assert(not rejected and why=="controlled_storage_refusal" and Slots.active()==1)
    missing(2);assert(stamp(assert(Slots.load(1)))==fixed)
end)

isolated("boot_failure",function()
    local writer=E.Save.write_new
    E.Save.write_new=function() return nil,"controlled_storage_refusal" end
    local w,committed,why=Slots.new_bootstrap(1466206,true,1,"save_not_found")
    E.Save.write_new=writer
    assert(not w and not committed and why=="controlled_storage_refusal");missing(1)
end)

print("EON FRESH SLOT PASS: clean boot and real Archive ingress; 1466206 school #134 and era #282; old/pending, Replace and authored previews unchanged; fresh preview matches direct birth of house; refusal remains atomic")
return true
