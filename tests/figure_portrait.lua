-- Two ordinary worlds, real births, no invented relatives or screen state.
local S=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local E=require "scripts.eon"
local Reader=require "scripts.figures_reader"
local Art=require "hybrid.figure_portrait"
local function yes() return true end
local function copy(t) if type(t)~="table" then return t end local o={} for k,v in pairs(t) do o[k]=copy(v) end return o end
local function eq(a,b) if type(a)~=type(b) then return false end if type(a)~="table" then return a==b end
 for k,v in pairs(a) do if not eq(v,b[k]) then return false end end for k in pairs(b) do if a[k]==nil then return false end end return true end
local function run(seed)
 local w=assert(S.new_standard(seed,true,true))
 local ph=assert(T.start(w))
 while w.meta.year<180 do
  if ph.phase=="seeking" then w,ph=T.advance_detached(w,yes);assert(w,ph)
  else
   if ph.phase=="choice" and ph.choice_kind=="creator" then assert(E.Creator.choose(w,ph.choice_id,"observe"));E.Chronicle.collect(w)
   elseif ph.phase=="choice" and ph.choice_kind=="community" then local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes)) end
   ph=assert(T.start(w))
  end
  local h=w.civilization.figures
  local l=h and h.lines[1]
  local i=l and Reader.follow_generation(l,w.meta.year)
  if i then
   local p,c=l.people[1],l.people[i]
   assert(c.relation=="biological" and c.parent_id==p.id and p.death_year)
   local f,g=assert(Art.describe(l,p)),assert(Art.describe(l,c))
   assert(f.file==g.file and eq(f.family,g.family) and p.portrait.k~=c.portrait.k)
   assert(f.ratio~=g.ratio and f.pose~=g.pose and f.mark_x~=g.mark_x)
   local stamp=E.Save.boundary_stamp(w)
   local prior,store=sys,{}
   sys={get_save_file=function(_,n)return "./"..n end,
        save=function(k,v)store[k]=copy(v);return true end,load=function(k)return copy(store[k] or {})end}
   assert(E.Save.save(w,"portrait-contract"));local z=assert(E.Save.load("portrait-contract"));sys=prior
   local lz=z.civilization.figures.lines[1];assert(eq(f,Art.describe(lz,lz.people[1])) and eq(g,Art.describe(lz,lz.people[i])))
   local orig=copy(l.portrait_base);local newer=copy(l.people[1]);newer.id=newer.id..".test";newer.portrait=nil
   Art.record(w,l,newer);assert(eq(l.portrait_base,orig) and newer.portrait)
   local legacy=copy(p);legacy.portrait=nil;assert(not Art.describe(l,legacy) and not legacy.portrait)
   local unknown=copy(p);unknown.portrait.v=99;assert(not Art.describe(l,unknown))
   assert(E.Save.boundary_stamp(w)==stamp)
   print(("EON PORTRAIT SAVE PASS seed=%d year=%d family=%s art=%s founder=%s:%d heir=%s:%d"):format(seed,w.meta.year,l.name,f.file,p.name,p.portrait.k,c.name,c.portrait.k))
   return f.file
  end
 end
 error("no living successor by bounded horizon")
end
assert(run(104729)~=run(3874973))
-- An actual available layered morphology also stays shareable and accepts
-- separate stable individual poses without changing the recorded organ count.
local w={meta={seed=123},civilization={founding_families_version=1},
 planet={biosphere={species={{id="kalduzh_precursor",traits={defense=.70}}}}}}
local l={id="lineage.k",species_id="kalduzh_precursor"}
local a={id="p1",lineage_id=l.id,species_id=l.species_id}
local b={id="p2",lineage_id=l.id,species_id=l.species_id}
Art.record(w,l,a);Art.record(w,l,b);local aa,bb=Art.describe(l,a),Art.describe(l,b)
assert(aa.plan.kind=="mineral_colony" and #aa.plan.parts==#bb.plan.parts and not eq(aa.plan.parts,bb.plan.parts))
print("EON PORTRAIT LAYERED PASS parts="..#aa.plan.parts)


-- Large reader frames preserve the identity's ratio, fit the safe
-- label-to-border gap, and never exceed either native texture dimension.
local F=require "hybrid.figure_portrait"
local function fit(file,ratio,sx,sy,pw,ph)
 local box={w=430,h=124}
 local w,h=F.fit_frame({file=file,ratio=ratio},box,sx,sy)
 assert(w<=box.w and h<=box.h and math.abs(w/h-ratio)<1e-8)
 assert(w*sx<=pw+1e-8 and h*sy<=ph+1e-8)
 return w,h
end
local w,h=fit("filter_b",2.69,2,2,480,181)
assert(w>224 and h<91)
w,h=fit("plant",1.33,2,2,480,340)
assert(w>160 and h==124)
fit("burrow",2.06,2.4,2.4,471,226)
fit("grazer_a",1.13,3,3,480,419)
assert(not F.fit_frame({file="filter_b",ratio=2.69,plan={}}, {w=430,h=124},2,2))
assert(not F.fit_frame({file="unrecorded",ratio=1.5}, {w=430,h=124},2,2))
print("EON PORTRAIT FIT PASS native dimensions, same ratio, and conservative multipart fallback")
