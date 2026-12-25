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
-- Same fresh model and actual map, with or without the optional ordinary debug preview.
assert(marked.civilization.figure_mortality_carry_version==1 and preview.civilization.founding_families_version==1 and preview.civilization.figure_mortality_carry_version==1)
assert(E.Save.boundary_stamp(preview)==E.Save.boundary_stamp(assert(S.new_standard(16619,true,true))))
-- Ordinary fresh entry points retain the same complete census. Authored/unmarked and older saves are not upgraded.
local function has_sample(z,b,c)
    assert(z.civilization.figure_birth_sampling_version==b and z.civilization.figure_capacity_sampling_version==c)
end
has_sample(marked,1,1);has_sample(preview,1,1);has_sample(assert(S.load(3)),1,1)
has_sample(old,nil,nil);has_sample(E.WorldGen.generate(seed),nil,nil)
local old_census=assert(S.new_standard(seed,true,true))
old_census.civilization.figure_birth_sampling_version=nil;old_census.civilization.figure_capacity_sampling_version=nil
local old_stamp=assert(E.Save.boundary_stamp(old_census));assert(S.save(1,old_census))
local legacy=assert(S.open(1,{active=1,normal_turns=true}));has_sample(legacy,nil,nil)
assert(legacy.civilization.figure_mortality_carry_version==1 and E.Save.boundary_stamp(legacy)==old_stamp)
-- Loading or visiting a pre-version normal-world save is not migration.
local previous=assert(S.new_standard(seed,true,true))
previous.civilization.figure_birth_sampling_version=nil;previous.civilization.figure_capacity_sampling_version=nil
previous.civilization.figure_mortality_carry_version=nil -- explicit previous-version fixture
assert(S.save(1,previous))
local before_stamp=assert(E.Save.boundary_stamp(previous))
local retained=assert(S.open(1,{active=1,normal_turns=true}))
assert(not retained.civilization.figure_mortality_carry_version and E.Save.boundary_stamp(retained)==before_stamp)
assert(not old.civilization.figure_mortality_carry_version and not E.WorldGen.generate(seed).civilization.figure_mortality_carry_version)

assert(not N.enabled(E.WorldGen.generate(seed)))
print("EON STANDARD COMMUNITY CREATION PASS marked only new standard worlds; exact seeds, old slots, no startup conversion")
