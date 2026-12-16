local E=require "scripts.eon"
local N=require "scripts.narrator"
local Slots=require "scripts.world_slots"
local Legacy=require "scripts.civilization_turn_legacy"
local Book=require "scripts.civilization_turn_book"
local Select=require "scripts.book_event_selector"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,name) return tmp.."/"..name end,
        save=function(path,w) files[path]=copy(w);return true end,
        load=function(path) return copy(files[path] or {}) end}
end
local function save(slot) return function(w) return Slots.save(slot,w) end end
local function no_write() error("attempted a save during a read or pending guard") end
local function refuse() return false,"controlled_save_failure" end
local function read(w,id)
    for _,c in ipairs(w.chronicle.book.chapters) do if c.id==id then return c end end
    error("missing exact retained chapter "..tostring(id))
end
local function observe(w)
    assert(w.creator.pending and E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
end
local function next(w,slot)
    for i=1,128 do
        local n,r=Book.step(w,save(slot))
        if not n then return w,r end
        w=n
        if r.phase~="complete" or w.creator.pending then return w,r end
    end
    error("no boundary in test window")
end

-- Real fresh archive timeline. Setup calls old native season logic, never
-- an age override, and pauses before a true explicit choice.
local job,p=Slots.begin_chronicle_start()
while p.phase=="preparing" do p=assert(Slots.step_chronicle_start(job,8)) end
assert(p.offer.year==195 and Slots.create_from_chronicle_start(2,job))
local w=assert(Slots.open(2,{active=1,time=0}))
local untouched=copy(w)
local candidate,offer=Book.step(w,no_write)
assert(candidate==w and equal(Legacy.status(w),offer) and equal(w,untouched))
local receive
for _,a in ipairs(offer.actions) do if a.kind=="receive" then receive=a;break end end
assert(receive and select(2,Book.resolve(w,offer.id,receive.key,refuse))=="legacy_turn_save_failed")
assert(equal(w,untouched) and equal(w,assert(Slots.load(2))))
local branch,pick=Book.resolve(w,offer.id,receive.key,save(2))
assert(branch and pick.phase=="chapter" and pick.event_id==49 and pick.ticks==1)
assert(read(branch,49).decision==receive.key and read(branch,49).moved==9)
local direct=assert(Legacy.resolve(w,offer.id,receive.key,function() return true end))
local visible_only=copy(branch);visible_only.chronicle.book_turn=nil
assert(equal(direct,visible_only)) -- includes identical seeded RNG and both journals
local r
branch,r=next(branch,2)
assert(r.event_id==51 and branch.meta.year==196 and read(branch,51).after.hunger)
branch,r=next(branch,2)
assert(r.event_id==52 and branch.meta.year==197 and r.related_ids[1]==53 and #r.related_ids==1)
local routine=read(branch,53)
assert(routine.action=="send_food" and routine.region==93 and routine.other_region==94)
assert(routine.before.hunger==routine.after.hunger and routine.before.low==routine.after.low)
assert(read(branch,52).action=="recovery")
local state=assert(Slots.load(2))
local frozen=copy(state)
local grp=assert(Book.group_for(state,53))
assert(grp.primary_id==52 and grp.related_ids[1]==53 and Book.last(state).event_id==52)
grp.related_ids[1]=0
assert(Book.group_for(state,53).related_ids[1]==53 and equal(state,frozen))
assert(not Book.group_for(state,"53") and not Book.group_for(state,-53))
state,r=next(state,2)
assert(state.meta.year==198 and state.creator.pending.id==13 and not Book.last(state))
assert(select(2,Book.step(state,no_write))=="creator_pending")
observe(state);assert(Slots.save(2,state))
state,r=next(state,2)
assert(state.meta.year==199 and r.event_id==57 and read(state,57).before.low and not read(state,57).after.low)
assert(Book.group_for(state,53).primary_id==52)

-- Truly modelled active Book in other generated worlds. Scenario records
-- below are expected values, never application-side trigger constants.
local function natural_book(seed,target)
    local f=E.WorldGen.generate(seed)
    local rng=E.RNG.for_biosphere(f)
    local run=N.attach(f,true,function() return nil end)
    while f.meta.year<target do
        local _,annual=E.Biosphere.season_step(f,rng)
        f.rng_states.biosphere=rng:get_state()
        if annual then
            N.collect(f,run)
            if f.creator.pending then observe(f) end
        end
    end
    return f
end
local land=natural_book(16619,149)
assert(Slots.save(1,land))
land,r=next(land,1)
assert(land.meta.year==150 and land.creator.pending.id==10 and r.phase=="complete")
local held=assert(Slots.load(1))
assert(equal(land,held) and select(2,Book.step(held,no_write))=="creator_pending")
observe(held);assert(Slots.save(1,held))
local deferred_before=copy(held)
assert(select(2,Book.step(held,refuse))=="legacy_turn_save_failed" and equal(held,deferred_before))
held=assert(Slots.load(1))
local warned,q=Book.step(held,save(1))
assert(warned.meta.year==150 and q.event_id==2 and q.warning and q.ticks==0)
local bare_held,bare_warned=copy(held),copy(warned)
bare_held.chronicle.book_turn=nil;bare_warned.chronicle.book_turn=nil
assert(equal(bare_held,bare_warned)) -- displaying the deferred warning is not a season
local changed=read(warned,2)
assert(changed.action=="habitat_change" and changed.region==46 and changed.before.biome==changed.after.biome
    and changed.before.producers>3 and changed.after.producers<3)
local seen
while warned.meta.year<154 do
    warned,r=next(warned,1)
    if r.event_id==6 then
        local m=read(warned,6)
        assert(m.action=="resettle" and m.region==46 and m.other_region==30 and m.moved>0)
        seen=true
    end
    if warned.creator.pending then observe(warned) end
end
assert(seen and read(warned,2).before.producers==changed.before.producers)

local diplomacy=natural_book(15050,492)
assert(Slots.save(3,diplomacy))
diplomacy,r=next(diplomacy,3)
assert(r.event_id==181 and diplomacy.meta.year==493)
local treaty=read(diplomacy,181)
assert(treaty.action=="treaty_change" and treaty.region==11 and treaty.other_region==27
    and treaty.before.treaty=="neutral" and treaty.after.treaty=="trade" and not r.related_ids)
local pact=assert(Slots.load(3))
pact,r=next(pact,3)
assert(r.event_id==182 and r.ticks==0 and pact.meta.year==493)
assert(read(pact,182).action=="treaty_change" and pact.creator.accounting.spent==0)
assert(not Book.group_for(pact,181)) -- different recorded contacts do not collapse into one by date

-- Negative semantics on comparator inputs: opposite direction or changed
-- need stays separately admissible, even with the same material/channel.
local x,y,z=copy(read(branch,51)),copy(read(branch,52)),copy(routine)
z.other_region=75
local packets=Select.select({chapters={x,y,z}},51,197*4)
assert(#packets==2 and packets[1].id==52 and packets[2].id==53)
print("EON BOOK PACING PASS: #52/#53 context, #57 genuine change; y150 deferred ecology then y153 movement; y493 distinct treaty contacts; explicit choices and reload preserved")
return true
