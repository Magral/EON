local mode=arg and arg[1]or"all"
local verify=assert(loadfile("tests/chronicle_deep_reader.lua"))("shared_episode_probe")
local function run(q,fn)if mode==q or mode=="all"then fn()end end
local function check(w,e)local p=assert(require("scripts.chronicle_deep_reader").read(w,e),"missing "..e.kind.." #"..e.id)
 local og,ov,os,or_=gui,vmath,sys,resource
 verify(w.meta.seed,w.meta.year,e.id,w,p.family)
 gui,vmath,sys,resource=og,ov,os,or_
end
for _,row in ipairs{{"workshop","chronicle_workshop_story"},{"research","research_provenance"},{"pacts","passage_contracts"}}do
 run(row[1],function()local old=arg;arg={};assert(loadfile("tests/"..row[2]..".lua"))(check);arg=old end)
end
run("heir",function()
 local w,_,_,job=require("tests.figure_founding_later").cases(15050)
 for _,e in ipairs(w.chronicle.entries)do if e.kind=="strategic_finished" and e.data.id==job then check(w,e);return end end
 error("no ordinary handoff completion")
end)
run("university",function()
 local E=require "scripts.eon";local W=require "scripts.world_slots";local V=require "scripts.chronicle_view"
 for _,v in ipairs{{3874973,232},{1466206,227},{87867631,260}}do
  local w=assert(W.new_standard(v[1],true,true));while w.meta.year<v[2]do local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
   if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)end end
  local full=0;for _,e in ipairs(w.chronicle.entries)do if e.kind=="university" and e.year==v[2] and require("scripts.chronicle_deep_reader").read(w,e)then check(w,e);full=full+1 end end
  assert(full>=1)
 end
end)
