-- Two ordinary worlds, one reuse of each actual historical record. No
-- native gameplay screenshot is claimed by this draw-contract check.
local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view'
local T=require'scripts.civilization_turn';local A=require'scripts.chronicle_era_sites'
local _,view,_,draw=require('tests.chronicle_literary_view_probe')(E,V,require'scripts.figures_reader','deep',true)
local function copy(t)if type(t)~='table'then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k])end}
local function play(seed,y)
 local w=assert(W.new_standard(seed,true,true));local n=0
 repeat local r=assert(T.start(w));n=n+1
  while r.phase=="seeking"do w,r=T.advance_detached(w,function()return true end);assert(w,r)end
  if r.choice_kind=="creator"then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
  elseif r.choice_kind=="community"then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
  else assert(r.phase=="chapter" or r.phase=="quiet" or r.phase=="limit")end
 until w.meta.year>=y
 return w,n
end
local function words(ink)local s={}for i,v in ipairs(ink)do s[i]=v.text end;return table.concat(s,"|")end
for _,p in ipairs{{87867631,260,28,204,'6d3fa68c',74,123,153,95,79,'rainforest','alpine',206},
                  {20841071,242,25,248,'137c17ca',92,124,232,29,28,'grassland','temperate_forest',226}}do
 local w,n=play(p[1],p[2]);assert(n==p[3] and E.Save.boundary_stamp(w)==p[5])
 local e=assert(V.links(w,p[4]));local plate=assert(V.society_milestone(w,e))
 local fact=assert(A.read(w,e,plate),'no authentic scene');assert(fact.f.id==p[6] and fact.x.id==p[7] and fact.t.id==p[8])
 assert(fact.f.region_id==p[9] and fact.x.region_id==p[10] and fact.o.biome==p[11] and fact.exp.site.biome==p[12] and fact.t.year==p[13])
 local function bad(label,mutate)
  local z=copy(w);local q=V.links(z,e.id);mutate(z,q)
  assert(not A.read(z,q,V.society_milestone(z,q)),label)
 end
 bad("retained native mismatch",function(z)for _,r in ipairs(z.civilization.events)do if r.kind=="founding" and r.society_origin and r.region_id==fact.f.region_id then r.society_origin.headcount=r.society_origin.headcount-1 end end end)
 bad("retained site mismatch",function(z)local a=V.links(z,fact.x.id);a.situation.site.biome="desert"end)
 bad("historical opening missing",function(z)local t=V.links(z,fact.t.id);t.detail="?"end)
 bad("wrong scope",function(_,q)q.region_id=fact.x.region_id end)
 -- Neither panel may read today's changed biome as an archive receipt.
 local r=w.planet.map.regions[fact.x.region_id];local old=r.biome;r.biome="wrong";assert(A.read(w,e,plate).exp.site.biome==p[12]);r.biome=old
 for _,width in ipairs{960,1200}do
  local original=A.draw
  local ink,keys,marks=view(w,e,width,draw)
  assert(marks:find("ПОСЕЛЕНИЯ ДО СМЕНЫ ЭПОХИ",1,true) and marks:find("Переселились: 26",1,true)
   and marks:find(fact.t.year.." г. · Городское хозяйство",1,true) and marks:find(e.year.." г. · Механические сети",1,true))
  A.draw=function()return false end
  local prev,actions,oldmarks=view(w,e,width,draw);A.draw=original
  assert(words(prev)==words(ink) and actions==keys and not oldmarks:find("ПОСЕЛЕНИЯ ДО СМЕНЫ ЭПОХИ",1,true))
  print("GUI",p[1],e.id,width,p[9],p[10],p[11],p[12],fact.o.headcount,fact.exp.after.founded.population,p[13],e.year)
 end
 assert(E.Save.boundary_stamp(w)==p[5] and W.save(1,w))
 local z=assert(W.load(1));local q=V.links(z,e.id);assert(E.Save.boundary_stamp(z)==p[5] and A.read(z,q,V.society_milestone(z,q)))
 print("ORDINARY ARCHIVE",p[1],n,p[5],e.id,"PASS")
end
