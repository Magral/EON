-- Uses the real generator and revision-2 save codec, with an in-memory sys adapter.
local E = require "scripts.eon"
local Slots = require "scripts.world_slots"
local Timeline = require "tests.homeworld_timeline"
local function copy(t)
    if type(t)~="table" then return t end
    local x={};for k,v in pairs(t) do x[k]=copy(v) end;return x
end
local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
local function path(s) return tmp.."/"..s end
local files,writes={},{}
local wrong_readback=false
sys={
    get_save_file=function(_,s)return path(s) end,
    load=function(p)return copy(files[p] or {}) end,
    save=function(p,w)
        writes[#writes+1]=p
        files[p]=copy(wrong_readback and files[path("eon_world")] or w)
        return true
    end
}
assert(Slots.save(1,E.WorldGen.generate(99257)))
files[path("active_world")]={index=1}
local old=files[path("eon_world")].meta.integrity_checksum
writes={}

local examined
local function candidate(seed,kind)
    return Slots.preview_new_world(seed,function(s,map)
        local result=Timeline.inspect_map(s,map)[kind]
        if not result then return false end
        examined=map.regions[result.site].elevation
        map.regions[result.site].elevation=-99 -- checker cannot alter held world
        return true
    end)
end
local ticket,card=candidate(1152019,"tidal")
assert(ticket and card.seed==1152019 and card.year==0)
assert(#writes==0 and Slots.active()==1)
assert(not Slots.create_from_preview(1,ticket))
local starting_height=card.preview.regions[12].elevation
assert(starting_height==examined)
card.preview.regions[12].elevation=-99 -- UI cannot alter held world
local world=assert(Slots.create_from_preview(2,ticket))
assert(world.planet.map.regions[12].elevation==starting_height and world.meta.seed==1152019)
assert(#writes==1 and writes[1]==path("eon_world_2"))
assert(not Slots.create_from_preview(3,ticket) and #writes==1)
assert(Slots.active()==1 and files[path("eon_world")].meta.integrity_checksum==old)

-- An unreadable/empty physical backup is not a free slot, even if sys.load gives {}.
local backup=path("eon_world_3_backup")
assert(io.open(backup,"wb")):close()
local denied=candidate(15050,"subglacial")
local _,why=Slots.create_from_preview(3,denied)
assert(why=="new_world_slot_not_empty" and #writes==1)
assert(os.remove(backup))

local recovered_slot=candidate(15050,"subglacial")
assert(not Slots.create_from_preview(2,recovered_slot) and #writes==1)
local stale=candidate(15050,"subglacial")
assert(not candidate(3874973,"subglacial"))
assert(not Slots.create_from_preview(3,stale) and #writes==1)

wrong_readback=true
local mistaken=candidate(15050,"subglacial")
local _,mismatch=Slots.create_from_preview(3,mistaken)
assert(mismatch=="new_world_readback_mismatch" and #writes==2)
assert(writes[2]==path("eon_world_3") and Slots.active()==1)
assert(files[path("eon_world")].meta.integrity_checksum==old)
print("PASS K2 same world from preview, empty inactive slot only, actual checksum, mismatch and old save protected")

-- With the evidence stored, the first year still plays exactly like an ordinary world.
wrong_readback=false
files[path("eon_world_3")]=nil
local origin_ticket,origin_card=Slots.preview_kalduzh_world(15050,"subglacial")
assert(origin_ticket and origin_card.preview.kalduzh_origin.site==2)
local tagged=assert(Slots.create_from_preview(3,origin_ticket))
local normal=E.WorldGen.generate(15050)
E.Biosphere.step(tagged)
E.Biosphere.step(normal)
assert(tagged.meta.year==normal.meta.year and tagged.planet.kalduzh_origin.kind=="subglacial")
tagged.planet.kalduzh_origin=nil
local function equal(a,b,path)
    assert(type(a)==type(b),path)
    if type(a)~="table" then assert(a==b,path); return end
    for k,v in pairs(a) do equal(v,b[k],path.."."..tostring(k)) end
    for k in pairs(b) do assert(a[k]~=nil,path.."."..tostring(k)) end
end
equal(tagged,normal,"world")
print("PASS goal seed 15050: first year unchanged except for the stored origin")
