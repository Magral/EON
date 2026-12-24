local E=require "scripts.eon"
local V=require "scripts.chronicle_view"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local A=require "scripts.chronicle_house_arc"
local function copy(t)if type(t)~="table"then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k])end}
local function yes()return true end
local function find(list,p)for _,x in ipairs(list)do if p(x)then return x end end end
local function stamp(w)return assert(E.Save.boundary_stamp(w))end
local function spin(w,p,n)
 for _=1,n or 120 do
  local x=p(w);if x then return w,x end
  local r=assert(T.start(w));while r.phase=="seeking"do w,r=T.advance_detached(w,yes);assert(w,r)end
  if r.phase=="choice" and r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
  elseif r.phase=="choice" and r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
  else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet")end
 end
 error("missing terminal receipt")
end
local function start(seed,year)
 local w=assert(W.new_standard(seed,true,true))
 while w.meta.year<year do local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)end end
 return w
end
local function receipt(w,id)return find(w.chronicle.entries,function(e)return e.id==id end)end
local function hold(w,q,id)
 local p=assert(find(T.house_duty_candidates(w,q),function(a)return a.id==id end))
 return assert(T.support_project(w,q,yes,{house=p.house_id,person=p.id}))
end
local function craft(seed,startyear,reg,p,id)
 local s=start(seed,startyear)
 local function offer(w,kind)return find(T.strategic_offers(w,reg),function(q)return q.family==kind and q.available end)end
 local began=assert(T.support_project(s,assert(offer(s,"workshop_program")),yes))
 local ready,ret=spin(began,function(w)return offer(w,"workshop_retool")end)
 local armed=hold(ready,ret,p)
 return spin(armed,function(w)return receipt(w,id)end)
end
local function deal(begin,reg,dest,p,year,id)
 local w=start(15050,begin)
 local q=assert(find(T.strategic_offers(w,reg),function(a)return a.family=="partnership" and a.available and a.destination==dest end))
 local armed,order=hold(w,q,p)
 local old=spin(armed,function(v)return v.meta.year>=year end)
 local term=assert(find(T.passage_offers(old,reg),function(a)return a.project==order.data.id and a.work_possible and not a.consent and a.kind=="schools"end))
 local signed=assert(T.sign_passage(old,term,yes))
 local act=assert(find(T.passage_actions(signed,reg),function(a)return a.project==order.data.id and a.command=="use" and a.available end))
 return spin(assert(T.act_on_passage(signed,act,yes)),function(w)return receipt(w,id)end)
end
local _,view,_,render=require("tests.chronicle_literary_view_probe")(E,V,F,"house_arc")
local function contents(a)local s={}for i,item in ipairs(a)do s[i]=item.text end;return table.concat(s,"|")end
local function at(w,e)
 local old=assert(V.project_result(e,w.chronicle.entries,w));return A.read(w,e,old)
end
local function check(w,e,key)
 assert(w.civilization.figure_mortality_carry_version==1,"not current fresh demography");local before=stamp(w);local arc=at(w,e)
 if not key then assert(not arc,"two generations must not manufacture a third");local _,buttons=view(w,e,960,render);assert(not buttons:find("chronicle_house_arc",1,true));print("PASS NO EXTRA",w.meta.seed,e.id);return end
 assert(arc and arc.role==key,"no valid "..key.." at "..e.id)
 local ids={};for _,x in ipairs(arc.events)do ids[#ids+1]=x.id.."/"..x.year end
 print("ARC",w.meta.seed,e.id,arc.line,arc.thread,arc.dates,table.concat(ids,","),arc.text)
 for _,width in ipairs{960,1200}do
  local host={world=w,world_index=1,history_event=e.id,nodes={},view='history'}
  require("tests.chronicle_house_arc_input")(w,e,width,view,render,arc.text)
  local ordinary,b1=view(w,e,width,render,host)
  assert(b1:find("chronicle_house_arc",1,true),"not offered @ "..width)
  local old=contents(ordinary);print("ORDINARY",width,e.id,old)
  assert(not old:find(arc.text,1,true) and not host.house_arc_read)
  assert(A.toggle(host));local open,b2=view(w,e,width,render,host);local current=contents(open)
  assert(current:find(arc.text,1,true) and current:find(arc.thread,1,true) and b2==b1,"open lost ordinary navigation")
  assert(A.toggle(host));local again,b3=view(w,e,width,render,host);assert(contents(again)==old and b3==b1,"not same default")
  host.world_index=2;assert(not A.toggle(host));host.world_index=1;host.history_event=e.id-1;assert(not A.toggle(host))
 end
 for _,mode in ipairs{"middlelink","receipt","duplicate","untraced","wrongworldyear","foreignspecies"}do
  local altered=copy(w);local x=receipt(altered,e.id);local line=assert(find(F.lines(altered),function(l)return l.id==arc.line_id end))
  if mode=="middlelink" or mode=="foreignspecies" then local p=assert(find(line.people,function(v)return v.id==arc.chain[2].id end));if mode=="middlelink"then p.parent_id="no such parent"else p.species_id="foreign" end
  elseif mode=="receipt"then for i,v in ipairs(altered.chronicle.entries)do if v.id==arc.events[2].id then table.remove(altered.chronicle.entries,i);break end end
  elseif mode=="duplicate"then local logs=altered.chronicle.entries;logs[#logs+1]=copy(arc.events[1])
  elseif mode=="untraced"then line.untraced=e.year else altered.meta.year=e.year-1 end
  assert(not at(altered,x),mode.." falsely accepted")
 end
 assert(before==stamp(w));assert(W.save(1,w));local b=assert(W.load(1));assert(stamp(b)==before)
 local restored=assert(at(b,receipt(b,e.id)));assert(restored.thread==arc.thread and restored.text==arc.text and restored.dates==arc.dates)
 print("PASS ROUTE",key,w.meta.seed,e.id,before)
end
local mode=arg and arg[1]or"all"
if mode=="craft" or mode=="all"then
 local w,e=craft(1466206,118,75,"lineage.civilization_1.4",187);check(w,e,"workshop")
 local w2,e2=craft(87867631,150,95,"lineage.civilization_1.2",123);check(w2,e2)
end
if mode=="pact" or mode=="all"then
 local w,e=deal(459,11,27,"lineage.civilization_3.5",465,424);check(w,e,"pact")
 local w2,e2=deal(449,11,12,"lineage.civilization_3.3",453,412);check(w2,e2)
end
if mode=="handoff" or mode=="all"then
 local w,_,_,job=require("tests.figure_founding_later").cases(15050)
 local e=assert(find(w.chronicle.entries,function(x)return x.kind=="strategic_finished" and x.data.id==job end));check(w,e,"handoff")
end
