local E=require "scripts.eon"
local S=require "scripts.world_slots"
local N=require "scripts.civilization_turn_situations"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,save=function(n,w) files[n]=copy(w);return true end,
         load=function(n) return copy(files[n] or {}) end}
end
local seed=1047290
local old=assert(S.new_standard(seed,false))
assert(not N.enabled(old) and S.save(1,old))
local old_read=assert(S.open(1,{active=1,normal_turns=true}))
assert(not N.enabled(old_read) and old_read.meta.seed==seed)
local marked=assert(S.open(2,{active=1,seed=seed,normal_turns=true}))
assert(marked.meta.seed==seed and marked.meta.year==0 and N.enabled(marked))
assert(N.enabled(S.load(2)) and not N.enabled(S.load(1)))
local ticket=assert(S.preview_new_world(16619,function(_,map) return #map.regions==128 end))
local preview=assert(S.create_from_preview(3,ticket,true))
assert(preview.meta.seed==16619 and N.enabled(preview) and S.active()==2)
assert(N.enabled(S.load(3)) and not N.enabled(S.load(1)))
assert(not N.enabled(E.WorldGen.generate(seed)))
print("EON STANDARD COMMUNITY CREATION PASS marked only new standard worlds; exact seeds, old slots, no startup conversion")
