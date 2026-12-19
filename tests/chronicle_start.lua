local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Start=require "scripts.chronicle_start"
local Legacy=require "scripts.civilization_turn_legacy"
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
    sys={get_save_file=function(_,n) return tmp.."/"..n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
-- Native save codec and fresh archive route. No prepared save, manual age,
-- synthetic events/choices, or auto-observe entries.
local active=E.WorldGen.generate(99257)
assert(Slots.save(1,active))
local cancel,initial=Slots.begin_chronicle_start()
assert(initial.year==0 and initial.season==1 and initial.seasons==0)
assert(select(2,Slots.create_from_chronicle_start(1,cancel))=="new_world_slot_active")
assert(select(2,Slots.create_from_chronicle_start(2,cancel))=="chronicle_start_incomplete")
local early=assert(Slots.step_chronicle_start(cancel,10000))
assert(early.seasons==Start.MAX_CHUNK and early.phase=="preparing")
Slots.cancel_chronicle_start(cancel);Slots.cancel_chronicle_start(nil)
assert(select(2,Slots.step_chronicle_start(cancel))=="chronicle_start_expired")
assert(select(2,Slots.load(2))=="save_not_found" and equal(active,assert(Slots.load(1))))
local job,status=Slots.begin_chronicle_start()
assert(status.year==0 and not status.offer)
while status.phase=="preparing" do
    local count=status.seasons
    status=assert(Slots.step_chronicle_start(job,7))
    assert(status.seasons-count<=7)
end
assert(status.phase=="ready" and status.stop=="choice" and status.seasons==779)
assert(status.year==194 and status.season==4 and status.first_society_year==88 and status.first_society_region==97)
assert(status.creator_observed==0 and status.creator_expired==12)
local offer=assert(status.offer)
assert(offer.year==195 and offer.region==93 and #offer.actions==3)
assert(status.card.seed==3874973 and status.card.preview.chronicle_start)
local raw_height=status.card.preview.regions[93].elevation
status.card.preview.regions[93].elevation=-99
status.offer.actions[1].cost=-99
local clean=assert(Slots.step_chronicle_start(job,8))
assert(clean.card.preview.regions[93].elevation==raw_height and clean.offer.actions[1].cost>0)
assert(select(2,Slots.load(2))=="save_not_found")
local ready=assert(Slots.create_from_chronicle_start(2,job))
assert(select(2,Slots.create_from_chronicle_start(3,job))=="chronicle_start_expired")
assert(Slots.active()==1 and equal(active,assert(Slots.load(1))))
local before=assert(Slots.open(2,{active=1,current=active,time=0}))
assert(Slots.active()==2 and equal(before,ready))
assert(before.meta.year==194 and before.planet.climate.season_index==4)
assert(Start.is_episode(before) and before.chronicle.episode_start.first_society.region==97)
assert(before.creator.pending==nil and before.creator.accounting.chosen==0 and before.creator.accounting.observed==0)
assert(#before.chronicle.book.choices==0 and before.chronicle.book.sequence==48)
assert(equal(clean.offer,Legacy.status(before)))
assert(equal(active,assert(Slots.load(1))))
local routes={}
for _,choice in ipairs(clean.offer.actions) do routes[choice.kind]=choice end
assert(routes.receive.region==94 and routes.receive.count==9 and routes.receive.cost==.1925)
assert(routes.resettle.region==77 and routes.resettle.count==9 and routes.resettle.cost==.77)
assert(routes.aid.region==94 and math.abs(routes.aid.benefit-.032272576934085)<1e-12)

local function run_branch(slot,choice)
    local function save(w) return Slots.save(slot,w) end
    local w=assert(Legacy.resolve(before,clean.offer.id,choice.key,save))
    assert(w.meta.year==195 and w.planet.climate.season_index==1)
    local initial=w.chronicle.book.choices[#w.chronicle.book.choices]
    assert(initial.selected==choice.kind and initial.key==choice.key and initial.outcome>48)
    local actual
    for _,chapter in ipairs(w.chronicle.book.chapters) do if chapter.id==initial.outcome then actual=chapter;break end end
    assert(actual and actual.action==choice.kind and actual.actor==clean.offer.actor and actual.year==195)
    for i=1,4 do
        local next_world,phase=Legacy.start(w,save)
        assert(next_world and phase.phase=="complete" and phase.ticks==1)
        w=next_world
    end
    assert(w.meta.year==196 and equal(w,assert(Slots.load(slot))))
    for _,c in ipairs(w.chronicle.book.chapters) do
        if c.id==51 and c.year==196 and c.region==93 and c.other_region==94 then
            assert(c.action=="aid" and c.before.hunger and c.after.hunger and c.before.food==0 and c.after.food==c.delivered)
            return c.delivered
        end
    end
    error("missing y196 actual aid")
end
local received=run_branch(2,routes.receive)
local resettled=run_branch(3,routes.resettle)
assert(math.abs(received-.30849974923019)<1e-12 and math.abs(resettled-.25809974923019)<1e-12)

-- Passing the same seed through the old ordinary new-world route still starts
-- at year zero with no historical script, player choices, or optional feature.
local ordinary,card=Slots.preview_new_world(Start.SEED,function() return true end)
assert(ordinary and card.year==0 and not card.preview.chronicle_start)
assert(select(2,Slots.create_from_preview(1,ordinary))=="new_world_slot_not_empty")
assert(equal(active,assert(Slots.load(1))))
print(("EON FRESH CHRONICLE START PASS: 779 seasons from seed %d, first society r97 y88, real first r93 y195 choice; y196 actual aid %.10f vs %.10f without ending hunger"):format(Start.SEED,received,resettled))
return true
