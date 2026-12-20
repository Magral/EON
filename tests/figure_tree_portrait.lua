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
 local era=Era.resolve(w,l,l.people[1],Era.date(w,l,l.people[1]))
 assert(era and era.source and era.kit)
 local labels={}
 local ui={colors={},button=function()end,text=function(_,_,y,label)labels[label]=y end,box=function()return {} end}
 local named="ВИД РОДА  ·  "..Names.display(w.meta.seed,assert(Names.find(w,l.species_id)))
 local legend="Линия связывает родителя и ребёнка. Под именем указан год первой записи."
 ui.portrait=function(line,p,x,y,d,look)
  local f=assert(F.describe(line,p))
  assert(line==l and f.file==file)
  if d>75 then
   assert(p==l.people[1] and look and look.source==era.source and look.year==era.year)
   rendered=rendered+1
  end
  return {}
 end
 local s={world=w,nodes={},buttons={}}
 Tree.draw(s,{width=960,height=540,margin=15},{line=l},v,ui)
 Tree.draw(s,{width=1200,height=540,margin=15},{line=l},v,ui)
 assert(rendered==2 and #s.buttons>0 and labels[named]==433 and labels[legend]==104)
 -- Exact historical ID only: leave the relation legend in place if the
 -- register no longer contains this species. Never substitute another taxon.
 local registry=w.planet.biosphere.species
 local without={}
 for _,sp in ipairs(registry) do if sp.id~=l.species_id then without[#without+1]=sp end end
 w.planet.biosphere.species=without
 for k in pairs(labels) do labels[k]=nil end
 Tree.draw(s,{width=960,height=540,margin=15},{line=l},v,ui)
 w.planet.biosphere.species=registry
 assert(labels[named]==nil and labels[legend]==433 and rendered==3)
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
    portrait=function(line,m,_,_,d,look)
     assert(line==l and F.describe(line,m).file=="grazer_a")
     if d>75 then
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
   portrait=function(_,_,_,_,d)if d>75 then big=big+1 end end}
 Tree.draw(s,{width=960,height=540,margin=15},{line=l},legacy,legacy_ui)
 assert(big==0 and not legacy.focus_look.eligible)
 l.portrait_base=saved
 assert(E.Save.boundary_stamp(w)==stamp)
 print("TREE PORTRAIT",seed,l.name,file,era.year,era.source,era.kit,#v.nodes)
end
run(3874973,128,"filter_a")
run(87867631,128,"plant_mobile_frond")
run(104729,118,"grazer_upright")
