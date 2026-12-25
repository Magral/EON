-- Real founding families retain a single body identity; the focus plate
-- may depict only equipment supported by this individual's lived era.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local Tree=require "scripts.figure_family_tree"
local F=require "hybrid.figure_portrait"
local Era=require "scripts.figure_epoch_style"
local Names=require "scripts.species_names"
local function run(seed,last,file)
 local w=assert(W.new_standard(seed,true,true))
 local rng=E.RNG.for_biosphere(w)
 while w.meta.year<last do
  E.Biosphere.season_step(w,rng)
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
 end
 local l=w.civilization.figures.lines[1]
 local stamp=E.Save.boundary_stamp(w)
 local v=Tree.view(l,1,w.meta.year)
 assert(v.leaves>=1)
 local rendered=0
 local members={}
 local unknown=0
 local era=Era.resolve(w,l,l.people[1],Era.date(w,l,l.people[1]))
 assert(era and era.source and era.kit)
 local function personal_era(p)
  -- Shelun actually lived through the founding of the filtration beds.
  -- His archive in year 128 must show the supported 119 look, not 125 (death).
  if seed==3874973 and p.id=="lineage.civilization_1.2" and l.portrait_base.body=="filter_a_risen" then
   assert(p.death_year==125 and p.adult_year==103)
   local source=assert(Era.date(w,l,p,142))
   assert(source.year==119)
   return assert(Era.resolve(w,l,p,source))
  end
  local when=Era.date(w,l,p)
  if when and p.adult_year and p.adult_year<=when.year then return Era.resolve(w,l,p,when) end
 end
 local labels={}
 local ui={colors={},button=function()end,text=function(_,_,y,label)labels[label]=y; if label=="Облик не установлен" then unknown=unknown+1 end end,box=function()return {} end}
 local named="ВИД РОДА  ·  "..Names.display(w.meta.seed,assert(Names.find(w,l.species_id)))
 local legend="Золотые линии: родитель и дети выбранного. Под именем — год первой записи."
 local legend_roomy="Золотые линии: родитель и дети выбранного. Рожд. — рождение; запись — первая фиксация. Облики — реконструкции."
 ui.portrait=function(line,p,x,y,d,look,fit)
  local f=assert(F.describe(line,p))
  assert(line==l and f.file==file)
  if d>75 and not fit.tree_large then
   assert(p==l.people[1] and look and look.source==era.source and look.year==era.year)
   rendered=rendered+1
  else
   assert(fit and fit.w>=38 and fit.h==fit.w and d<=(fit.tree_large and 94 or 56),"unframed wildlife thumbnail")
   local expected=personal_era(p)
   local grazing=f.body=="grazer_upright" or f.body=="grazer_hump"
   assert((not not fit.grazer_thumb)==grazing)
   assert(fit.citizen==(not grazing and not fit.swimmer_thumb and F.civic_frame(l,p,expected)) and (fit.citizen or F.reconstructed_body(l,p)))
   assert((look and look.source)==(expected and expected.source) and (look and look.year)==(expected and expected.year))
   members[p]=(members[p] or 0)+1
  end
  return {}
 end
 local s={world=w,nodes={},buttons={}}
 Tree.draw(s,{width=960,height=540,margin=15},{line=l},v,ui)
 Tree.draw(s,{width=1200,height=540,margin=15},{line=l},v,ui)
 local n=0
 for _,node in ipairs(v.nodes) do
  local p=node.person
  local expected=personal_era(p)
  if F.reconstructed_body(l,p) or F.civic_frame(l,p,expected) then assert(members[p]==2);n=n+1
  else assert(not members[p]) end
 end
 assert(n>0 and unknown==2*(#v.nodes-n))
 assert(rendered==2 and #s.buttons>0 and labels[named]==433 and (labels[legend] or labels[legend_roomy])==104)
 -- Exact historical ID only: leave the relation legend in place if the
 -- register no longer contains this species. Never substitute another taxon.
 local registry=w.planet.biosphere.species
 local without={}
 for _,sp in ipairs(registry) do if sp.id~=l.species_id then without[#without+1]=sp end end
 w.planet.biosphere.species=without
 for k in pairs(labels) do labels[k]=nil end
 Tree.draw(s,{width=960,height=540,margin=15},{line=l},v,ui)
 w.planet.biosphere.species=registry
 assert(labels[named]==nil and (labels[legend] or labels[legend_roomy])==433 and rendered==3)
 for _,width in ipairs({640,800}) do
    Tree.draw(s,{width=width,height=540,margin=15},{line=l},v,ui)
    assert(rendered==3)
 end
 local p=l.people[1]
 assert(F.civic_frame(l,p,era) and not F.civic_frame(l,p,nil))
 for _,kv in ipairs({{"year",p.first_seen-1},{"kit",2},{"form",99},{"source",0},{"material_source",0}}) do
    local bad={};for k,val in pairs(era) do bad[k]=val end;bad[kv[1]]=kv[2]
    assert(not F.civic_frame(l,p,bad))
 end
 local foreign={};for k,val in pairs(p) do foreign[k]=val end
 foreign.species_id="other"; assert(not F.civic_frame(l,foreign,era))
 local saved=l.portrait_base
 if file=="grazer_upright" then
  -- Same family in a save written before the upright reconstruction.
  assert(saved.f=="grazer_a" and saved.body==file)
  saved.body=nil
  local old_stamp=E.Save.boundary_stamp(w)
  local old=assert(Tree.view(l,1,w.meta.year))
  assert(#old.nodes==#v.nodes and #old.edges==#v.edges and #old.edges>0)
  for i,tie in ipairs(v.edges) do
   assert(old.edges[i][1]==tie[1] and old.edges[i][2]==tie[2])
  end
  local old_focus=0
  local old_ui={colors={},button=ui.button,text=ui.text,box=ui.box,
    portrait=function(line,m,_,_,d,look,fit)
     assert(line==l and F.describe(line,m).file=="grazer_a")
     if d>75 and not fit.tree_large then
      assert(m==p and look and look.source==era.source and look.year==era.year)
      assert(F.civic_image(line,m,look)=="citizen_grazer_a")
      old_focus=old_focus+1
     end
     return {}
    end}
  Tree.draw(s,{width=960,height=540,margin=15},{line=l},old,old_ui)
  assert(old_focus==1 and E.Save.boundary_stamp(w)==old_stamp)
  saved.body=file
 end
 l.portrait_base=nil;local legacy=Tree.view(l,1,w.meta.year)
 local big=0;local legacy_ui={colors={},button=ui.button,text=ui.text,box=ui.box,
   portrait=function(_,_,_,_,d,_,fit)if d>75 and not fit.tree_large then big=big+1 end end}
 Tree.draw(s,{width=960,height=540,margin=15},{line=l},legacy,legacy_ui)
 assert(big==0 and not legacy.focus_look.eligible)
 l.portrait_base=saved
 assert(E.Save.boundary_stamp(w)==stamp)
 print("TREE PORTRAIT",seed,l.name,file,era.year,era.source,era.kit,#v.nodes)
end
run(3874973,128,"filter_a_risen")
run(87867631,128,"plant_mobile_frond")
run(104729,118,"grazer_upright")
