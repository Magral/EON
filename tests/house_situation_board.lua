local E=require'scripts.eon';local T=require'scripts.civilization_turn';local W=require'scripts.world_slots';local P=require'scripts.strategic_projects';local H=require'scripts.house_duties';local B=require'scripts.house_situation_board'
local yes=function()return true end
local function step(w)local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r)end;if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w) elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes))end;return w end
local function at(w,y)while w.meta.year<y do w=step(w)end;return w end
local function get(w,r,d)for _,q in ipairs(T.strategic_offers(w,r))do if q.family=='partnership' and q.destination==d and q.available then return q end end end
local function result(w,rec)
 local j=rec.data.id;local n=0;local ships={};local outcome
 for _,e in ipairs(w.chronicle.entries)do local d=e.data
  if d and d.id==j then local a=H.evidence(e)
   if a then n=n+1;ships[e.year..'/'..math.min(d.destination,e.region_id)..'/'..math.max(d.destination,e.region_id)]=true end
   if e.kind=='strategic_finished' or e.kind=='strategic_failed' then outcome=e.kind end end
 end;assert(outcome);return n,ships,outcome
end
local function enact(w,x)
 local q=assert(get(w,x.q.region,x.q.destination));local p;for _,p2 in ipairs(T.house_duty_candidates(w,q))do if p2.id==x.person.id then p=p2;break end end
 assert(p and p.house_id==x.house);return T.support_project(w,q,yes,{house=p.house_id,person=p.id})
end
for _,c in ipairs{{15050,403,12,11,27,11,"one_family",1,0},{15050,452,11,12,12,11,"separate",1,2},{235245964,320,71,87,87,71,"separate",2,2}}do
 local seed,y,r,d,other,od,why,n1,n2=unpack(c)
 -- A meaningful stop need not exist in every year (e.g. 319 -> 320).
 local z=at(assert(W.new_standard(seed,true,true)),y);assert(z.meta.year==y,z.meta.year)
 local original=E.Save.boundary_stamp(z);local q=assert(get(z,r,d))
 local pair;for _,p in ipairs(B.find(z,T,P,q))do if p.b.q.region==other and p.b.q.destination==od then pair=p;break end end
 assert(pair and pair.why==why);assert(E.Save.boundary_stamp(z)==original)
 for i,x in ipairs{pair.a,pair.b}do local zz,e=enact(z,x);assert(zz,e);assert(zz.meta.year==y and math.abs(z.creator.influence-zz.creator.influence-x.q.cost)<1e-8)
  local otherx=i==1 and pair.b or pair.a;assert((get(zz,otherx.q.region,otherx.q.destination)~=nil)==(why=='separate'))
  local endw=at(zz,y+5);local paid,_,out=result(endw,e);assert(paid==(i==1 and n1 or n2),paid)
  print('FORK',seed,y,why,x.title,x.person.name,x.n,x.q.region,x.q.destination,x.q.cost,x.q.materials,paid,out)
 end
 if why=='separate' then local z1,e1=enact(z,pair.a);local z2,e2=enact(z1,pair.b);assert(z2,e2)
  assert(z.creator.influence-z2.creator.influence==16 and z2.meta.year==y)
  local endw=at(z2,y+5);local a,s1=result(endw,e1);local b,s2=result(endw,e2)
  local cnt=0;for k in pairs(s2)do s1[k]=true end;for k in pairs(s1)do cnt=cnt+1 end
  assert(a+b==n1+n2 and cnt==2);print('BOTH',seed,y,a,b,cnt)
 end
end
