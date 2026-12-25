-- Real vanilla world and native choices; no characters, events or towns injected.
local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local Runtime=require "scripts.situation_runtime"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
if not sys or not sys.get_save_file then
    local root=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,n) return root.."/"..n end,
        save=function(p,w) files[p]=copy(w);return true end,load=function(p) return copy(files[p] or {}) end}
end
local slot="civilization-turn-test"
local function step(w)
    local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r)
    w.rng_states.biosphere=r:get_state()
end
local function answer(w)
    assert(w.creator.pending)
    assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
end
local function finish(w,budget)
    local t=assert(T.status(w))
    while t.phase=="seeking" do
        t=assert(T.advance(w,budget))
        assert(t.steps<=T.MAX_CHUNK and t.total<=T.MAX_SEASONS)
    end
    return t
end
local function chapter(w,id,region,kind,year)
    for _,e in ipairs(w.chronicle.entries) do
        if e.id==id then
            assert(e.source=="civilization" and e.region_id==region and e.kind==kind and e.year==year)
            return e
        end
    end
    error("missing actual Chronicle chapter")
end

local w=E.WorldGen.generate(87867631)
while w.meta.year<206 do
    step(w)
    if w.creator.pending then answer(w) end -- explicit prior choices only in fixture setup
end
local start=copy(w)
assert(not T.status(w) and not T.advance(w,7) and equal(start,w))
assert(select(2,T.start(w,{regions={59,59}}))=="invalid_scope" and equal(start,w))
Runtime.configure(w,"active",function() error("must not resume old chooser") end)
assert(select(2,T.start(w,{regions={59,60}}))=="legacy_story_active" and equal(start,w))
Runtime.configure(w,"off")
assert(T.start(w,{regions={60,59}}).phase=="seeking")
local peeled=copy(w);peeled.chronicle.world_turn=nil
assert(equal(peeled,start)) -- an explicitly started but unpumped turn has done no simulation
local partial=assert(T.advance(w,2))
assert(partial.steps==2 and partial.phase=="seeking" and partial.total==2 and w.meta.year==206)
local wait=copy(w)
assert(T.status(w).total==2 and T.status(w).steps==0 and equal(wait,w))
assert(select(2,T.advance(w,-1))=="invalid_budget" and equal(wait,w))
assert(E.Save.save(w,slot))
local resumed=assert(E.Save.load(slot))
assert(equal(w,resumed))
local first=finish(w,100)
local same=finish(resumed,3)
assert(first.phase=="chapter" and first.total==8 and first.event_id==same.event_id and equal(w,resumed))
assert(chapter(w,first.event_id,60,"settlement",208).detail=="expansion")
local plain=copy(start)
for _=1,8 do step(plain) end
local bare=copy(w);bare.chronicle.world_turn=nil
assert(equal(plain,bare)) -- exact ordinary tick path, no bonus or extra state change
local reading=copy(w)
assert(T.advance(w,8).steps==0 and equal(reading,w)) -- finished chapter is read-only
assert(T.start(w).phase=="seeking")
local blocked=finish(w,8)
assert(blocked.phase=="choice" and blocked.choice_kind=="creator" and blocked.choice_id==w.creator.pending.id
    and blocked.total==24 and w.meta.year==214)
local before=copy(w)
assert(T.advance(w,2).steps==0 and equal(before,w))
assert(T.start(w).phase=="choice" and w.creator.pending.id==blocked.choice_id and w.meta.year==214)
answer(w)
assert(T.start(w).phase=="seeking")
local founded=finish(w,8)
assert(founded.phase=="chapter" and founded.total==32)
chapter(w,founded.event_id,59,"founding",222)
assert(E.Save.save(w,slot) and equal(w,assert(E.Save.load(slot))))
print(("EON TURN PASS 87867631 r59/r60: y208 chapter %d, y214 creator choice %s (untouched), y222 chapter %d; sliced reload and read do not add ticks"):
    format(first.event_id,tostring(blocked.choice_id),founded.event_id))
