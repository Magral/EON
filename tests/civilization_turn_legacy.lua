local E=require "scripts.eon"
local View=require "scripts.story_view"
local Slots=require "scripts.world_slots"
local Turn=require "scripts.civilization_turn"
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
local files={}
if not sys or not sys.get_save_file then
    sys={get_save_file=function(_,n) return n end,save=function(p,w) files[p]=copy(w);return true end,
         load=function(p) return copy(files[p] or {}) end}
end
local function save(slot)
    return function(w) return Slots.save(slot,w) end
end
local function reject_save()
    return false,"controlled_save_failure"
end
local function no_write()
    error("validation attempted a save")
end

-- Construct the old save with the actual old annual simulation and reader
-- kernel. Never inject an offer, town, person, resource or branch.
local original=E.WorldGen.generate(3874973)
local old={world=original,story_raw=true,rng=E.RNG.for_biosphere(original),season_duration=.65}
View.connect(old,true)
while original.meta.year<194 do
    assert(View.advance(old))
    original.rng_states.biosphere=old.rng:get_state()
end
for j=1,3 do assert(View.advance(old));original.rng_states.biosphere=old.rng:get_state() end
assert(original.meta.year==194 and original.planet.climate.season_index==4)
if original.creator.pending then
    local blocked=copy(original)
    assert(select(2,Legacy.start(original,no_write))=="creator_pending" and equal(original,blocked))
    assert(E.Creator.choose(original,original.creator.pending.id,"observe"));E.Chronicle.collect(original)
end
assert(Slots.save(1,original))
assert(Slots.save(2,original))
local w=assert(Slots.load(1))
assert(w.chronicle.book.active and #w.chronicle.book.chapters>0)
local baseline=copy(w)
assert(not Legacy.status(w))
assert(select(2,Legacy.start(w,reject_save))=="legacy_turn_save_failed")
assert(equal(w,baseline) and equal(assert(Slots.load(1)),baseline))
local saved,quote=Legacy.start(w,save(1))
assert(saved,quote)
assert(quote.phase=="choice" and quote.year==195 and quote.region==93 and #quote.actions>1)
assert(saved.meta.year==194 and saved.planet.climate.season_index==4)
assert(equal(w,baseline))
assert(save(2)(saved))
assert(save(3)(saved))
local pending=assert(Slots.load(1))
local sanitized=copy(pending);sanitized.chronicle.legacy_turn_pending=nil
assert(equal(sanitized,baseline))
assert(equal(Legacy.status(pending),quote))
local modified_read=Legacy.status(pending)
modified_read.fact.food=-1;modified_read.actions[1].key="test-only"
assert(equal(Legacy.status(pending),quote))
local reopened,same_quote=Legacy.start(pending,no_write)
assert(reopened==pending and equal(same_quote,quote))
assert(select(2,Legacy.resolve(pending,"other",quote.actions[1].key,no_write))=="stale_legacy_choice")
assert(select(2,Legacy.resolve(pending,quote.id,nil,no_write))=="invalid_legacy_action")
assert(select(2,Legacy.resolve(pending,quote.id,"none",no_write))=="invalid_legacy_action")
local changed=copy(pending)
changed.planet.map.regions[1].pollution=changed.planet.map.regions[1].pollution+.01
assert(select(2,Legacy.resolve(changed,quote.id,"delegate",no_write))=="stale_legacy_choice")
local tampered=copy(pending)
tampered.chronicle.legacy_turn_pending.actions[1].cost=-.01
assert(select(2,Legacy.resolve(tampered,quote.id,"delegate",no_write))=="stale_legacy_choice")
local picked
for _,action in ipairs(quote.actions) do if action.kind=="resettle" then picked=action;break end end
assert(picked and quote.actions[1].kind=="receive")
local aid
for _,action in ipairs(quote.actions) do if action.kind=="aid" then aid=action;break end end
assert(aid and aid.benefit>0)
assert(select(2,Legacy.resolve(pending,quote.id,picked.key,reject_save))=="legacy_turn_save_failed")
assert(equal(pending,assert(Slots.load(1))))
local a,ap=Legacy.resolve(pending,quote.id,picked.key,save(1))
assert(a,ap)
local b,bp=Legacy.resolve(assert(Slots.load(2)),quote.id,"delegate",save(2))
assert(b,bp)
local c,cp=Legacy.resolve(assert(Slots.load(3)),quote.id,aid.key,save(3))
assert(c,cp)
assert(cp.phase=="complete" and cp.ticks==1 and equal(c,assert(Slots.load(3))))
assert(ap.phase=="complete" and bp.phase=="complete" and ap.ticks==1 and bp.ticks==1)
assert(a.meta.year==195 and b.meta.year==195 and a.planet.climate.season_index==1)
assert(not Legacy.status(a) and not Legacy.status(b))
assert(select(2,Legacy.resolve(a,quote.id,picked.key,no_write))=="no_legacy_choice")
assert(equal(a,assert(Slots.load(1))) and equal(b,assert(Slots.load(2))))
local function recorded(world)
    local book=world.chronicle.book
    local last=book.choices[#book.choices]
    for _,c in ipairs(book.chapters) do if c.id==last.outcome then return c,last end end
end
local cc,ac=recorded(a)
local bc,bb=recorded(b)
assert(ac.key==picked.key and ac.selected==picked.kind and cc.moved==picked.count and cc.other_region==picked.region)
assert(bb.key=="observe" and bb.selected==quote.actions[1].kind and bc.moved==quote.actions[1].count
    and bc.other_region==quote.actions[1].region)
local carry,aid_choice=recorded(c)
assert(aid_choice.key==aid.key and aid_choice.selected=="aid" and carry.delivered==aid.benefit and carry.other_region==aid.region)
assert(not equal(a.civilization,b.civilization) and not equal(b.civilization,c.civilization))
local l={world=copy(baseline),story_raw=true,season_duration=.65}
l.rng=E.RNG.for_biosphere(l.world)
View.connect(l,nil)
assert(not View.advance(l) and l.story_wait.fact.region==93)
assert(select(2,Legacy.start(l.world,no_write))=="partially_applied_legacy_frame")
for i,v in ipairs(l.story_wait.actions) do
    if v.key==picked.key then View.action(l,"story_pick_"..i);break end
end
assert(View.advance(l));l.world.rng_states.biosphere=l.rng:get_state()
assert(equal(l.world,a))
assert(not Turn.status(pending))
assert(select(2,Turn.start(pending))=="legacy_story_active")
assert(select(2,Turn.advance(pending))=="legacy_story_active")
assert(select(2,Legacy.start(E.WorldGen.generate(1),no_write))=="not_legacy_book")
print(("EON LEGACY TURN NATIVE RULES PASS: pre-y195 r93 %s; %s to r%d %s moved=%d cost=%.8f; delegate %s to r%d %s moved=%d cost=%.8f; aid r%d->r%d %.8f"):
    format(quote.actor,cc.action,cc.other_region,cc.other,cc.moved,cc.cost,bc.action,bc.other_region,bc.other,bc.moved,bc.cost,carry.other_region,carry.region,carry.delivered))
return true
