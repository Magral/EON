-- Existing slot/backups are an immutable transport: even storage returning a shared table may not
-- see revision/checksum stripping or migrations performed by the backup admission check.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local function copy(t)if type(t)~='table'then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function equal(a,b) if a==b then return true end;if type(a)~='table' or type(b)~='table' then return false end;for k,v in pairs(a)do if not equal(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local slots,shared,writes,fail={},false,{},nil
sys={get_save_file=function(a,b)return b end,load=function(k) if shared then return slots[k] end;return copy(slots[k])end,
 save=function(k,x)writes[#writes+1]=k;if fail==k then return false,"controlled_write_failure" end;slots[k]=copy(x);return true end}
local function yes()return true end
local function go(w,cb)local r=assert(T.start(w));while r.phase=='seeking'do w,r=T.advance_detached(w,cb or yes);assert(w,r)end;if r.choice_kind=='creator'then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',cb or yes))end;return w end
local w=assert(W.new_standard(3874973,true,true));while w.meta.year<125 do w=go(w)end
local house=w.civilization.figures.lines[1];assert(house.people[2].id==house.id..'.2' and house.people[2].parent_id==house.id..'.1')
assert(E.Save.save(w,'slot'));local once=copy(slots.slot)
shared=true;assert(E.Save.save(w,'slot'));assert(equal(once,slots.slot_backup) and slots.slot_backup.meta.save_revision==2 and #writes==3)
local saved=slots.slot;assert(E.Save.save(w,'slot') and equal(saved,once));shared=false
local prior=copy(slots.slot_backup)
-- A malformed or unsupported earlier revision must not replace the good backup; new input still saves.
for _,bad in ipairs{'bad_check','future_revision'} do
 slots.slot=copy(once);if bad=='bad_check'then slots.slot.civilization.figures.lines[1].people[2].name='other' else slots.slot.meta.save_revision=99 end
 local corrupt=slots.slot;local expected=copy(corrupt);shared=true;writes={};assert(E.Save.save(w,'slot'));shared=false
 assert(#writes==1 and writes[1]=='slot' and equal(prior,slots.slot_backup) and equal(expected,corrupt))
end
-- Current revision 1 and a genuinely older format retain legacy full validation semantics and their original transport bytes.
for _,legacy in ipairs{(function()local x=copy(once);x.meta.save_revision=1;x.meta.integrity_checksum=nil;return x end)(),{meta={seed=12,year=1,generator_version=2},planet={}}}do
 slots.slot=copy(legacy);local raw=slots.slot;shared=true;assert(E.Save.save(w,'slot'));shared=false
 assert(equal(raw,legacy) and equal(slots.slot_backup,legacy),'prior schema changed while validating backup')
end
-- Ordinary advancement uses the same durable publication on each confirmed seasonal boundary.
local true_save=function(z)return E.Save.save(z,'slot')end
for j=1,3 do
 local rr=T.status(w);while not rr or rr.phase~='seeking' do local r=assert(T.start(w)); if r.phase=='seeking' then rr=r;break end;w=go(w) end
 assert(true_save(w));local stamp=E.Save.boundary_stamp(w)
 for _,key in ipairs{'slot_backup','slot'}do fail=key
  local bad,why=T.advance_detached(w,true_save);assert(not bad and why=='normal_situation_save_failed');fail=nil
  assert(E.Save.boundary_stamp(w)==stamp and E.Save.boundary_stamp(assert(E.Save.load('slot')))==stamp)
 end
 local expected=assert(T.advance_detached(w,yes));w=assert(T.advance_detached(w,true_save))
 assert(E.Save.boundary_stamp(expected)==E.Save.boundary_stamp(w) and E.Save.boundary_stamp(assert(E.Save.load('slot')))==E.Save.boundary_stamp(w))
end
print('SAVE INSPECTION PASS: genuine recorded kin; revision-2/revision-1/old-schema original preserved; bad previous does not evict backup; primary/backup refusal and restart at three exact season boundaries')
