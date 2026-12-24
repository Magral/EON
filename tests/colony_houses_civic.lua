-- New ordinary world, real shortage; two branches from the same paused choice.
local E=require'scripts.eon';local T=require'scripts.civilization_turn';local W=require'scripts.world_slots'
local H=require'scripts.figures';local Civic=require'scripts.civic_founding';local Arr=require'scripts.civic_arrival'
local function yes()return true end
local function dup(x)
 if type(x)~='table' then return x end;local o={};for k,v in pairs(x)do o[k]=dup(v) end;return o
end
local function same(a,b)
 if type(a)~=type(b) then return false elseif type(a)~='table' then return a==b end
 for k,v in pairs(a)do if not same(v,b[k]) then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end;return true
end
local disk={};sys={load=function(k)return dup(disk[k]) end,save=function(k,v)disk[k]=dup(v);return true end}
local function seek(w)
 local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end;return w,r
end
local function auto(w,r)
 if r.choice_kind=='community' then return assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w) end
 return w
end
local function isolate(a,b)
 local x=a.civilization.figures.colonies;local y=b.civilization.figures.colonies
 a.civilization.figures.colonies=nil;b.civilization.figures.colonies=nil
 assert(same(a,b),'non-house state diverged')
 a.civilization.figures.colonies=x;b.civilization.figures.colonies=y
end
local function n(w) local q=w.civilization.figures.colonies;return q and #q.lines or 0 end
local seed=1047290;local w=assert(W.new_standard(seed,true,true));local quote
for i=1,35 do local r;w,r=seek(w);if r.choice_kind=='community' then local q=T.community_quote(w)
 if q.year==127 then quote=q;break end end;w=auto(w,r) end
assert(quote and quote.region==93);local before=assert(E.Save.boundary_stamp(w));local checked={};local ids={}
for _,action in ipairs(quote.actions) do if action.kind=='receive' or action.kind=='resettle' then
 local initial=n(w);assert(not T.resolve_community(w,quote.id,action.key,function()return false,'controlled' end))
 assert(E.Save.boundary_stamp(w)==before and n(w)==initial)
 local original=H.at_civic_colony;H.at_civic_colony=function()end
 local a,ra=assert(T.resolve_community(w,quote.id,action.key,yes));H.at_civic_colony=original
 local b,rb=assert(T.resolve_community(w,quote.id,action.key,yes));assert(same(ra,rb));isolate(a,b)
 local proof
 for _,e in ipairs(b.chronicle.entries)do local p=Civic.read(e) or Arr.read(e);if p and p.id==quote.id then assert(not proof);proof=p end end
 assert(proof and proof.event.action==action.kind and proof.event.moved==21)
 if action.kind=='receive' then assert(n(a)==n(b));assert(not H.at_civic_colony(b,proof));checked.receive=true
 else
  assert(n(b)==n(a)+1,'new town had no local house')
  local house=b.civilization.figures.colonies.lines[n(b)]
  assert(house.colony.civic_entry==proof.event.id and house.colony.cohort==21 and house.colony.region_id==action.region
    and house.settlement_id==proof.event.other and house.colony.source_settlement==quote.actor and house.colony.source_region_id==93)
  local p=house.people[1];assert(not ids[p.id]);ids[p.id]=true;assert(p.first_seen==127 and not p.parent_id and not p.birth_year and not p.death_year)
  assert(not H.at_civic_colony(b,proof) and n(b)==n(a)+1)
  local damaged=dup(proof);damaged.event.moved=p.first_seen
  -- Same clean baseline, no prior destination record; cannot pass with damaged proof.
  assert(not H.at_civic_colony(a,damaged) and n(a)+1==n(b))
  assert(E.Save.save(b,'civic'));local read=assert(E.Save.load('civic'))
  assert(same(read.civilization.figures,b.civilization.figures));checked.resettle=true
  print('NEW',seed,proof.year,quote.region,action.region,proof.event.id,house.name,p.name,p.id,house.species_id,'cohort',house.colony.cohort)
 end
 print('CHOICE',action.kind,proof.year,action.region,proof.event.id,proof.event.cost,n(a),n(b),'same accepted receipt/rest')
 assert(E.Save.boundary_stamp(w)==before)
end end
assert(checked.resettle and checked.receive)
