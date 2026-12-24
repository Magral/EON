-- EON ordinary turns. A politically related society starts a separate genealogy.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local F=require'scripts.figures';local R=require'scripts.figures_reader';local G=require'scripts.figure_family_tree'
local function copy(t) if type(t)~='table' then return t end;local o={};for k,v in pairs(t) do o[k]=copy(v) end;return o end
local function equal(a,b,path)
 if type(a)~=type(b) then return false,path end;if type(a)~='table' then return a==b,path end
 for k,v in pairs(a)do local ok,p=equal(v,b[k],(path or '')..'/'..k);if not ok then return false,p end end
 for k in pairs(b)do if a[k]==nil then return false,(path or '')..'/'..k end end;return true
end
local disk={};sys={save=function(k,v)disk[k]=copy(v);return true end,load=function(k)return copy(disk[k])end}
local function save(w)
 assert(E.Save.save(w,'revival-check'));local v=assert(E.Save.load('revival-check'))
 assert(equal(w,v));assert(E.Save.boundary_stamp(w)==E.Save.boundary_stamp(v));return v
end
local yes=function()return true end
local function turn(w)
 local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end
 return w,r
end
local hook=F.at_revival
local real=F.step;local old,closed,observed
local function observation(w,y)
 if w.meta.seed~=1780393 then return end
 local h=w.civilization.figures
 if y<239 then return end
 local l=h.lines[1]
 assert(l.id=='lineage.civilization_1' and l.settlement_id=='settlement_1' and l.untraced==239 and #l.archive.active==0 and #l.people==5)
 assert(l.people[1].death_year==225 and l.people[1].status=='dead')
 local expected={{209,234,1},{215,237,1},{222,234,2},{231,237,3}}
 for i,rec in ipairs(expected) do local p=l.people[i+1]
  assert(p.birth_year==rec[1] and p.parent_id==l.people[rec[3]].id and p.status=='untraced' and not p.death_year
      and p.end_reason=='sample_capacity' and p.sample_end_year==rec[2] and p.sample_end_year<l.untraced)
 end
 if not old then old=copy(l) end;assert(equal(l,old))
 if y<254 then assert(#h.lines==1);return end
 local n=h.lines[2];local p=n and n.people[1]
 assert(n and n.id=='lineage.civilization_2' and n.origin_year==254 and n.founding.revival==true and n.founding.region_id==19 and n.founding.cohort==50 and n.settlement_id=='settlement_2')
 assert(n.species_id==l.species_id and n.id~=l.id and n.name~=l.name and p and p.id==n.id..'.1' and not p.parent_id and not p.birth_year and p.first_seen==254 and p.adult_year==254)
 local sel=assert(R.select(w,2,1));assert(sel.line==n and sel.person==p and not sel.parent)
 local page=assert(G.page({line=n,focus=1},y))
 for _,edge in ipairs(page.edges)do assert(n.people[edge[2]].parent_id==n.people[edge[1]].id)end
 for i,v in ipairs(n.people)do assert(v.id==n.id..'.'..i and v.first_seen>=254 and v.first_seen<=y and v.lineage_id==n.id)
  if i>1 then local q=R.select(w,2,i);assert(q.parent and n.people[q.parent].id==v.parent_id and n.people[q.parent].adult_year<=v.birth_year) end
 end
 if y==254 then observed=n.name..' / '..p.name;assert(#n.people==1 and p.status=='resident' and #page.edges==0 and p.portrait.k~=l.people[1].portrait.k) end
 if y==316 then closed=n.untraced;assert(n.untraced==292 and #n.archive.active==0 and #n.people==5 and p.death_year==272) end
end
for _,pair in ipairs({{1780393,316},{3874973,182}})do
 local seed,limit=unpack(pair);local a=assert(W.new_standard(seed,true,true));local b=copy(a);local turns=0
 while b.meta.year<limit do
  F.at_revival=function()end;F.step=real;local x;a,x=turn(a)
  F.at_revival=function(w,soc,t,origin,ev,prior)
   local n=#w.civilization.figures.lines
   hook(w,soc,t,copy(origin),ev,prior);hook(w,soc,t,origin,copy(ev),prior)
   assert(#w.civilization.figures.lines==n,'uncommitted event was accepted')
   hook(w,soc,t,origin,ev,prior);hook(w,soc,t,origin,ev,prior)
   assert(#w.civilization.figures.lines==n+1,'exactly one new local line required')
  end;F.step=function(w,y)real(w,y);observation(w,y)end;local z;b,z=turn(b);turns=turns+1
  assert(x.phase==z.phase and x.choice_kind==z.choice_kind and x.choice_id==z.choice_id and x.event_id==z.event_id)
  local ca,cb=a.civilization,b.civilization;local fa,fb=ca.figures,cb.figures
  if seed~=1780393 or b.meta.year<254 then assert(equal(a,b)) else
   ca.figures=nil;cb.figures=nil;assert(equal(a,b));ca.figures=fa;cb.figures=fb
   assert(equal(fa.lines[1],fb.lines[1]) and #fa.lines==1)
  end
  if b.meta.year==254 or b.meta.year==316 or b.meta.year==limit then b=save(b) end
  assert(turns<100)
 end
 print('PASS ordinary',seed,turns,b.meta.year,E.Save.boundary_stamp(b),#b.civilization.figures.lines)
end
assert(observed and closed);print('Revived house,' ,observed,'old lost 239, new 254..'..closed)
F.step=real;F.at_revival=hook
