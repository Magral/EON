-- An accepted ordinary order after a real transfer + ordinary archival eviction.
-- Corruption and early trace ending are deliberate negative controls, not extra histories.
local W=require'scripts.world_slots';local old=W.new_standard;W.new_standard=function(...) local w=assert(old(...));w.civilization.figure_birth_sampling_version=1;w.civilization.figure_capacity_sampling_version=1;return w end
local m=assert(loadfile('tests/figure_evidence_retention_worlds.lua'))('skip');local w=m.craft();W.new_standard=old
local R=require "scripts.figures_reader";local P=require "scripts.figure_personal_duties";local A=require "scripts.figure_evidence_archive";local H=require "scripts.house_interest_profile";local E=require "scripts.eon"
local l=w.civilization.figures.lines[1];local p=l.people[8];assert(p.name=="Нарош" and p.sample_last_deed==121)
local function docs(w)
 local v=R.select(w,1,8);local rows=P.rows({world=w},v)
 local src;for e in A.reader(w,l.society_id,false,true) do if e.id==146 then src=e end end
 local hist=H.read(w,v.line).projects.project_2
 return rows,src,hist,v
end
local rows,receipt,hist,v=docs(w);assert(#rows==1 and receipt.compact_evidence and hist.stages[1].who==p.id)
local cached=rows[1];assert(P.document(w,v,cached))
-- The real original died in 139. On a copied *control*, replace that terminal observation.
local function cp(a) if type(a)~="table" then return a end;local o={};for k,v in pairs(a)do o[k]=cp(v)end;return o end
for _,z in ipairs{{130,true},{121,true},{120,false}}do
 local q=cp(w);local x=q.civilization.figures.lines[1].people[8];x.status="untraced";x.death_year=nil;x.end_reason="sample_capacity";x.sample_end_year=z[1];x.sample_last_confirmed=math.min(121,z[1]-1)
 local stamp=E.Save.boundary_stamp(q);local rr,src,prof,m=docs(q)
 assert((#rr==1)==z[2] and (src~=nil)==z[2] and (prof~=nil)==z[2] and (P.document(q,m,cached)~=nil)==z[2])
 local other=R.select(q,1,4);assert(#P.rows({world=q},other)==0 and not P.document(q,other,cached))
 assert(E.Save.boundary_stamp(q)==stamp)
end
print("REGISTRY PAID: real Narosh work 121; still his at 383/440. Earlier unknown contact rejects later archived personal evidence; no transfer by surname.")
