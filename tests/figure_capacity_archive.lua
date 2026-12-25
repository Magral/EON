local Sample=require "scripts.figure_birth_sample"
local Ark=require "scripts.figure_archive"
local R=require "scripts.figures_reader";local K=require "scripts.figure_kin_story";local T=require "scripts.figure_observation_end"
local l={id="H",species_id="sp",people={}}
for i=1,5 do local b=i*10;l.people[i]={id="H."..i,name="P"..i,status="resident",lineage_id="H",species_id="sp",adult_year=b+3,first_seen=b,birth_year=b,aging_year=b+40,relation="biological",parent_id=i>1 and "H."..(i-1) or nil} end
local active={1,2,3,4,5}; local notes={};local t={population=2.8}
assert(Sample.trim(l,t,60,active,Ark.finalize,function(p) notes[#notes+1]=p.id end)==3 and #active==2 and #notes==3)
assert(l.people[1].status=="untraced" and l.people[1].end_reason=="sample_capacity" and not l.people[1].death_year and not l.untraced)
local known,up=K.links(l,80);assert(known(1)==l.people[1] and up(4)==3 and up(5)==4)
assert(T.before(l.people[1],59) and not T.before(l.people[1],60) and T.paid_by(l.people[1],60) and not T.paid_by(l.people[1],61))
local labels=table.concat(R.life_labels({line=l,person=l.people[1]},80)," ");assert(labels:find("Последняя запись: 10 · учёт прерван: 60",1,true) and not labels:find("Смерть",1,true))
local kid={id="H.6",name="P6",status="resident",species_id="sp",lineage_id="H",first_seen=70,birth_year=70,adult_year=74,relation="biological",parent_id="H.3"};l.people[6]=kid
assert(not select(2,K.links(l,80))(6),"cannot assign a child after parent was lost")
l.people[1].sample_end_year=25;l.people[2].sample_end_year=35;l.people[3].sample_end_year=45
local kin=K.trace(l,4,80);assert(not kin.overlap and not kin.four,"unknown fate is not proof of survival")
print("sample capacity: loss distinct from death/migration, prior edges survive, later births and overlapping lives rejected")

-- Timestamp ties cross one remaining slot: neither individual gets an invented privilege.
local function tied(permutation)
 local q={people={{id="Z",status="resident",first_seen=6},{id="A",status="resident",first_seen=7,last_birth=10},{id="B",status="resident",first_seen=9,sample_last_deed=10}}}
 assert(Sample.trim(q,{population=1.99},11,permutation,Ark.finalize,function() end)==3 and #permutation==0)
 assert(q.people[2].sample_last_confirmed==10 and q.people[3].sample_last_confirmed==10)
end
tied({1,2,3});tied({3,2,1})

local q={people={{id="k",first_seen=6,status="resident"}}};local a={1}
assert(Sample.trim(q,{population=.8},8,a,Ark.finalize,function() end)==1 and #a==0 and not q.people[1].death_year)

-- Complete annual pass, including the parent-selection and add_person boundary.
-- Three equally documented adults occupy a settlement estimated at 2.8.
-- After the ambiguous group is no longer tracked the sampler must not retain
-- either an eligible-parent flag or a stale reference to an archived person.
do
 local w={meta={year=60,seed=12},civilization={societies={{id="c"}},settlements={},founding_families_version=1,
    figure_birth_sampling_version=1,figure_capacity_sampling_version=1,figure_mortality_carry_version=1}}
 local c=w.civilization;local t={id="t",region_id=1,civilization_id="c",population=2.8,births=4,deaths=.1}
 local line={id="HH",settlement_id="t",society_id="c",species_id="sp",founding={version=1,region_id=1},people={}}
 c.figures={last_year=59,lines={line},events={},sequence=0,started={c=true}}
 c.settlements[1]=t
 for i=1,3 do line.people[i]={id="HH."..i,species_id="sp",lineage_id="HH",status="resident",first_seen=30,adult_year=31,aging_year=100,children=0} end
 line.archive={version=1,active={1,2,3},next_ordinal=4}
 local would_pick=false;for _,p in ipairs(line.people) do local n=12;local s=p.id..":60"
    for j=1,#s do n=(n*131+s:byte(j))%2147483647 end
    if ((n*48271)%2147483647)%100<46 then would_pick=true end
 end;assert(would_pick,"fixture did not exercise stale eligibility")
 require("scripts.figures").step(w,60)
 assert(#line.people==3 and #line.archive.active==0 and not line.birth_carry and c.figures.sequence==3)
 for _,p in ipairs(line.people) do assert(p.status=="untraced" and not p.death_year and not p.children) end
end
