-- Use empty isolated storage, including in the native runner.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Normal=require "scripts.civilization_turn_situations"
local Turn=require "scripts.civilization_turn"
local First=require "scripts.first_society_preview"
local View=require "scripts.first_society_preview_view"
local policy="observe_new_evolution"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,n) return root.."/"..n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function path(s) return sys.get_save_file("eon",s) end
local function bytes(slot)
    local f=io.open(path(slot),"rb")
    if f then local s=f:read("*a");f:close();return s end
end
local save,load=sys.save,sys.load
local calls,reject,occupied=0
sys.save=function(k,w)
    calls=calls+1
    if reject==k then return false,"injected_failure" end
    return save(k,w)
end
sys.load=function(k)
    if occupied==k then return load(path("eon_world")) end
    return load(k)
end
local active=assert(Slots.new_standard(99257,true))
assert(Slots.active()==1 and E.Save.write_new(active,"eon_world"))
local original,stamp=bytes("eon_world"),E.Save.boundary_stamp(active)
local function unchanged()
    assert(Slots.active()==1 and original==bytes("eon_world"))
    assert(stamp==E.Save.boundary_stamp(active) and stamp==E.Save.boundary_stamp(assert(Slots.load(1))))
end
local function prepare(slot,seed)
    local before=calls
    local job,p=Slots.begin_first_society(slot,seed,policy)
    assert(job,p)
    assert(p.phase=="preparing" and p.year==0 and p.seed==seed and p.seasons==0)
    while p.phase=="preparing" do
        local n=p.seasons
        p=assert(Slots.step_first_society(job))
        assert(p.seasons==n+1 and p.seasons<=640 and p.echo_spent==0 and p.creator_expired==0)
    end
    assert(calls==before and E.Save.can_write_new("eon_world_"..slot))
    assert(p.phase=="ready" and Slots.step_first_society(job).seasons==p.seasons)
    unchanged()
    print(("EON PREVIEW seed=%d y%d seasons=%d stop=%s observations=%d"):format(
        p.seed,p.year,p.seasons,p.stop,p.creator_observed))
    return job,p
end
local count=calls
assert(not Slots.begin_first_society(1,1047290,policy))
assert(not Slots.begin_first_society(2,1047290))
assert(not Slots.begin_first_society(2,0,policy))
local cancelled=assert(Slots.begin_first_society(2,1047290,policy))
assert(Slots.step_first_society(cancelled).seasons==1)
assert(select(2,Slots.create_from_first_society(2,cancelled))=="first_society_incomplete")
Slots.cancel_first_society(cancelled)
assert(not Slots.step_first_society(cancelled))
local superseded=assert(Slots.begin_first_society(2,1047290,policy))
local rejected,early=prepare(2,216579572)
assert(not Slots.step_first_society(superseded))
assert(early.stop=="creator" and early.creator_kind=="recovery" and early.year==6 and early.creator_observed==0)
assert(calls==count)
reject=path("eon_world_2")
assert(select(2,Slots.create_from_first_society(2,rejected))=="injected_failure")
reject=nil
assert(not Slots.step_first_society(rejected) and E.Save.can_write_new("eon_world_2"))
unchanged()

-- A backup-only occupant must never trigger automatic recovery on Begin
-- or be overwritten if it appears while the forecast is in progress.
local stale=prepare(2,216579572)
occupied=path("eon_world_2_backup")
count=calls
assert(select(2,Slots.create_from_first_society(2,stale))=="new_world_slot_not_empty")
assert(select(2,Slots.begin_first_society(2,1047290,policy))=="new_world_slot_not_empty")
assert(calls==count)
occupied=nil
local capped,cap=prepare(2,5)
assert(cap.stop=="limit" and cap.year==160 and cap.seasons==640 and cap.creator_observed==10 and not cap.founding_id)
Slots.cancel_first_society(capped)
assert(not Slots.create_from_first_society(2,capped))
local screen={view="worlds",world_index=1,world=active,seed_slot=2,seed_entry="1331161550",
    turn_clock=true,world_slots=Slots.list(1,active),archive_previews={}}
local vm=vmath
if not vm then vmath={vector4=function() return {} end} end
local function controls()
    local buttons={}
    local function noop() end
    local function button(_,_,_,_,_,_,key) buttons[key]=true end
    for _,width in ipairs({960,1200}) do
        assert(View.draw(screen,{width=width,height=540},
            {button=button,box=noop,text=noop,planet=noop,colors={}}))
        assert(buttons.first_society_cancel)
    end
    return buttons
end
for _,field in ipairs({"seed_shaorn","seed_replace","archive_preview_enabled","save_blocked","chronicle_entry"}) do
    screen[field]=true
    assert(not View.allowed(screen))
    screen[field]=nil
end
count=calls
View.open(screen)
assert(controls().first_society_prepare and not controls().first_society_play)
View.action(screen,"first_society_prepare")
View.tick(screen)
local discarded=screen.first_society_preview.ticket
assert(not controls().first_society_prepare and not controls().first_society_play)
View.action(screen,"first_society_play")
View.action(screen,"first_society_cancel")
assert(not Slots.step_first_society(discarded) and calls==count)
View.open(screen)
View.action(screen,"first_society_prepare")
screen.seed_entry="123"
View.tick(screen)
assert(not screen.first_society_preview and calls==count)
screen.seed_entry="1331161550"
View.open(screen)
View.action(screen,"first_society_prepare")
local function cheap_clock() return 0 end
local t=0
local function exhausted_clock() t=t+.006;return t end
View.tick(screen,exhausted_clock)
assert(screen.first_society_preview.progress.seasons==1)
screen.scene_dirty=nil
View.tick(screen,cheap_clock)
assert(screen.first_society_preview.progress.seasons==9 and not screen.scene_dirty)
View.tick(screen,cheap_clock)
assert(screen.first_society_preview.progress.seasons==17 and screen.scene_dirty)
while screen.first_society_preview.phase=="preparing" do
    local n=screen.first_society_preview.progress.seasons
    View.tick(screen,cheap_clock)
    local diff=screen.first_society_preview.progress.seasons-n
    assert(diff>=1 and diff<=8)
end
local p=screen.first_society_preview.progress
assert(p.stop=="creator" and p.year==22 and p.creator_kind=="recovery" and p.creator_observed==1 and p.seasons==88)
assert(controls().first_society_play and not controls().first_society_prepare and calls==count)
assert(p.card.seed==1331161550 and p.card.year==22 and p.card.preview.regions[1])
p.card.preview.regions[1].biome="forged"
reject=path("eon_world")
assert(not View.action(screen,"first_society_play"))
reject=nil
assert(not screen.first_society_preview and screen.world_slots[2].seed==1331161550 and screen.archive_preview_saved)
if not vm then vmath=nil end
local held=assert(Slots.load(2))
assert(held.planet.map.regions[1].biome~="forged" and held.creator.pending.kind=="recovery")
count=calls
local strict={active=1,current=active,expected_world=held}
assert(select(2,Slots.open(3,strict))=="world_target_changed" and calls==count)
strict.expected_world=active
assert(select(2,Slots.open(2,strict))=="world_target_changed" and calls==count)
strict.expected_world=held
reject=path("active_world")
assert(select(2,Slots.open(2,strict))=="selection_save_failed")
reject=nil
assert(Slots.active()==1 and E.Save.boundary_stamp(held)==E.Save.boundary_stamp(assert(Slots.load(2))))
assert(Turn.start(held).choice_id==p.creator_id and held.meta.year==22)
assert(not Slots.begin_first_society(2,1047290,policy))
-- A selector failure happens *after* the ordinary active-save safeguard;
-- Defold may reorder serialized table keys. Compare validated world values.
assert(stamp==E.Save.boundary_stamp(assert(Slots.load(1))))
original=bytes("eon_world")

-- Owner's prior pending evolution is never mistaken for a newly issued one.
local manual=assert(Slots.new_standard(1047290,true))
local prior=assert(First.begin(manual))
local function ram() return true end
assert(Turn.start(manual))
for _=1,24 do manual=assert(Turn.advance_detached(manual,ram)) end
prior.world,prior.seasons=manual,24
local saved=assert(First.step(prior))
assert(saved.stop=="creator" and saved.creator_kind=="evolution" and saved.creator_observed==0)
-- Control: same ordinary driver and explicit manual observe choices.
while not manual.civilization.societies[1] do
    if manual.creator.pending then
        assert(E.Creator.choose(manual,manual.creator.pending.id,"observe"));E.Chronicle.collect(manual)
    end
    assert(Turn.start(manual))
    manual=assert(Turn.advance_detached(manual,ram))
end
local job,found=prepare(3,1047290)
assert(found.stop=="founding" and found.year==87 and found.founding_id==77 and found.first_society_region==93)
assert(found.creator_observed==6 and found.seasons==348)
found.year,found.founding_id=0,0
assert(Slots.step_first_society(job).founding_id==77)
count=calls
local ready=assert(Slots.create_from_first_society(3,job))
assert(calls==count+1 and not Slots.create_from_first_society(3,job))
assert(E.Save.boundary_stamp(ready)==E.Save.boundary_stamp(manual))
local fresh=assert(Slots.load(3))
assert(Normal.enabled(fresh) and not fresh.chronicle.book and not E.Situations.session(fresh))
assert(Turn.status(fresh).event_id==77 and fresh.creator.accounting.observed==6)
assert(fresh.creator.accounting.chosen==0 and fresh.creator.accounting.spent==0 and fresh.creator.accounting.expired==0)
assert(E.Save.boundary_stamp(fresh)==E.Save.boundary_stamp(manual))
unchanged()
local switched=assert(Slots.open(3,{active=1,current=active,expected_world=ready}))
assert(Slots.active()==3 and Turn.status(switched).event_id==77)
sys.save,sys.load=save,load
print("EON PREVIEW PASS private cancel, invalidation, rejection, backup, cap, real recovery, exact manual founding + reload")
return true
