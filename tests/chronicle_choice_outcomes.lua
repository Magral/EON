-- Run each verified ordinary choice branch: luajit tests/chronicle_choice_outcomes.lua [research|workshop|passage|decline|lesson]
local E=require "scripts.eon";local V=require "scripts.chronicle_view";local F=require "scripts.figures_reader"
local N=require "scripts.chronicle_choice_consequences"
local paths={research="research_provenance",workshop="chronicle_workshop_story",passage="passage_contracts",decline="chronicle_recovery_sequel",lesson="chronicle_lesson_prose"}
local GUI,VM,RS=gui,vmath,resource
local _,view,before,after=require("tests.chronicle_literary_view_probe")(E,V,F,"choices")
local gv,vm,rs=gui,vmath,resource
gui,vmath,resource=GUI,VM,RS
local function copy(t)if type(t)~="table" then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function at(w,id)for _,e in ipairs(w.chronicle.entries)do if e.id==id then return e end end end
local expected={research=2,workshop=0,passage=2,decline=0,lesson=0}
local bins,shown=0,0
local function inspect(w,e,mode)
 local stamp=E.Save.boundary_stamp(w)
 local r=V.project_result(e,w.chronicle.entries,w)
 local text,note,anchors=N.read(w,e,r)
 local original=r and r.body or require("scripts.chronicle_rebuilding").read(w,e).body
 if mode=="decline" or mode=="lesson" or mode=="production" then
  assert(not text)
  if mode=="production" then
   local family=assert(require("scripts.chronicle_founders_work").read(w,e,r))
   assert(family.who and family.line and family.founding and family.opening and family.paid)
   original=family.body
  end
  local pg,pv,pr=gui,vmath,resource;gui,vmath,resource=gv,vm,rs
  for _,width in ipairs{960,1200}do
   local a,b=view(w,e,width,before);local y,c=view(w,e,width,after)
   assert(#a==#y and b==c);local present=false
   for i,z in ipairs(a)do assert(z.text==y[i].text);if z.text==original then present=true end end
   assert(present,"stronger page was silently replaced")
  end
  gui,vmath,resource=pg,pv,pr
  print("WISE",mode,w.meta.seed,e.id,original);return
 end
 assert(text and anchors and anchors[#anchors]==e,mode.." "..e.id)
 local oldsys=sys;local blob={}
 sys={get_save_file=function(_,n)return n end,save=function(k,v)blob[k]=copy(v);return true end,load=function(k)return copy(blob[k]) end}
 assert(E.Save.save(w,"literary-choices"));local reload=assert(E.Save.load("literary-choices"));sys=oldsys
 assert(E.Save.boundary_stamp(reload)==stamp)
 local re=at(reload,e.id)
 local rt,rn,ra=N.read(reload,re,V.project_result(re,reload.chronicle.entries,reload))
 assert(text==rt and rn==note and #ra==#anchors)
 local bad=copy(w);local first=at(bad,anchors[1].id);first.ref=first.ref.."/wrong";local b=at(bad,e.id)
 assert(not N.read(bad,b,V.project_result(b,bad.chronicle.entries,bad)),"wrong source accepted")
 local duplicate=copy(w);local again=at(duplicate,e.id);table.insert(duplicate.chronicle.entries,copy(again))
 assert(not N.read(duplicate,again,r),"duplicate terminal")
 local past=copy(w);past.meta.year=e.year-1;assert(not N.read(past,at(past,e.id),r),"future")
 local oldgui,oldvm,oldrs=gui,vmath,resource;gui,vmath,resource=gv,vm,rs
 for _,width in ipairs{960,1200}do
  local a,actions=view(w,e,width,before);local y,buttons=view(w,e,width,after)
  assert(actions==buttons);local count,had,has=0,false,false
  for _,i in ipairs(a)do if i.text==original then had=true end end
  for _,i in ipairs(y)do if i.text==text then has=true end;if i.text==note then count=count+1 end end
  assert(had);assert(not has or not note or count==1);shown=shown+(has and 1 or 0)
  print("LAY",mode,w.meta.seed,e.id,width,has and "new" or "fallback",buttons)
 end
 gui,vmath,resource=oldgui,oldvm,oldrs
 assert(stamp==E.Save.boundary_stamp(w));bins=bins+1
 local ids={}for _,a in ipairs(anchors)do ids[#ids+1]=a.id end
 print("CHECK",mode,w.meta.seed,e.id,e.year,table.concat(ids,">"));print("OLD",original);print("NEW",text,note)
end
local selected=arg and arg[1];local allargs=arg;arg={}
for _,family in ipairs{"research","workshop","passage","decline","lesson"} do if not selected or selected==family then
 bins,shown=0,0;assert(loadfile("tests/"..paths[family]..".lua"))(inspect)
 assert(bins==expected[family] and shown>=bins,"not enough witnessed closings");print("FINAL",family,bins,shown)
end end
arg=allargs
