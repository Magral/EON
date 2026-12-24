-- Fresh census flags are acquired only by world creation. Reading an older, populated slot does not resample it.
local E,W,T=require'scripts.eon',require'scripts.world_slots',require'scripts.civilization_turn'
local function copy(t) if type(t)~='table' then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k] or {})end}
local function yes()return true end
local function step(w) local s=assert(T.start(w));while s.phase=='seeking' do w,s=T.advance_detached(w,yes);assert(w,s) end
 if s.choice_kind=='creator' then assert(E.Creator.choose(w,s.choice_id,'observe'));E.Chronicle.collect(w)
 elseif s.choice_kind=='community' then w=assert(T.resolve_community(w,s.choice_id,'delegate',yes)) end
 return w end
local stamps={}
for slot=1,2 do local w=assert(W.new_standard(3874973,true,true));local c=w.civilization
 assert(c.figure_mortality_carry_version==1 and c.figure_birth_sampling_version==1 and c.figure_capacity_sampling_version==1)
 if slot==1 then c.figure_birth_sampling_version=nil;c.figure_capacity_sampling_version=nil end
 while w.meta.year<210 do w=step(w) end
 local h=w.civilization.figures;local l=h.lines[1];assert(h and l.archive and #l.people>32)
 local before=assert(E.Save.boundary_stamp(w));assert(W.save(slot,w))
 local z=assert(W.open(slot,{active=slot,normal_turns=true}));assert(E.Save.boundary_stamp(z)==before)
 local f=slot==2 and 1 or nil;assert(z.civilization.figure_birth_sampling_version==f and z.civilization.figure_capacity_sampling_version==f and z.civilization.figure_mortality_carry_version==1)
 assert(z.meta.year==w.meta.year and #z.civilization.figures.lines[1].people==#l.people)
 local zr,wr=step(z),step(w);assert(E.Save.boundary_stamp(zr)==E.Save.boundary_stamp(wr))
 print('MATURE CENSUS SLOT',slot,w.meta.year,#l.people,before,zr.meta.year,E.Save.boundary_stamp(zr));stamps[slot]=before
end
assert(stamps[1]~=stamps[2],'distinct versions must not silently converge')
