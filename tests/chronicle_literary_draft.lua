local function dup(x)
 if type(x)~="table" then return x end
 local y={} for k,v in pairs(x) do y[k]=dup(v) end;return y
end
local stash={}
sys={get_save_file=function(a,b)return b end,load=function(k)return dup(stash[k]) end,
 save=function(k,v)stash[k]=dup(v);return true end}
local E=require "scripts.eon"
local Q=require "tests.figure_founding_later"
local H=require "scripts.house_duties"
local F=require "scripts.figures_reader"

local N=require "scripts.chronicle_literary"
local V=require "scripts.chronicle_view"
local T=require "scripts.civilization_turn";local W=require "scripts.world_slots";local Needs=require "scripts.settlement_needs"
-- Execute the same decision block as the normal record viewer, not a second
-- implementation of its selector. Metrics below model the shipped 18px mono font
-- (advance 10.84px, height 22px); runtime uses Defold's own font-resource metrics.
local select_for_view,archive_view,beforeDraw,afterDraw=require("tests.chronicle_literary_view_probe")(E,V,F,"duties")
local function saved(w,id)for _,e in ipairs(w.chronicle.entries)do if e.id==id then return e end end end
local function panel(w,x,k)
 if k.kind=="settlement_need" then assert(not N.chapter(w,{id=k.id,kind="settlement_need"}));return end
 local e=assert(saved(w,x.terminal_id or k.id));local pr=V.project_result(e,w.chronicle.entries,w)
 local practice=require("scripts.chronicle_subsistence").read(w,e)
 local old=practice or pr and pr.body
 assert(old and N.chapter(w,e,pr).text==x.text)
 if x.terminal_id then
  local pay=assert(saved(w,k.id));assert(not N.chapter(w,pay,V.project_result(pay,w.chronicle.entries,w)),"premature date")
 end
 assert(not N.chapter(w,dup(e),pr),"foreign copy accepted")
 local shown=0
 for _,width in ipairs{960,1200}do
  local box=math.min(width-2*math.max(14,.018*width),1060)
  local tw=box*.57-46;local prior,kind=require("scripts.chronicle_exchange_scene").read({world=w},e,pr)
  local desc,scene,who=select_for_view({world=w},e,pr,practice,old,prior,kind,false,false,tw)
  assert((desc==x.text and practice) or (desc==old and (scene==x.text or scene==prior)),"unsupported record replaced")
  local was,wa=archive_view(w,e,width,beforeDraw);local now,na=archive_view(w,e,width,afterDraw)
  assert(wa==na,"navigation was replaced")
  local has=false;for _,p in ipairs(now)do if p.text==x.text then has=true end end
  if has then shown=shown+1 end
  print("ARCHIVE",width,e.id,has,na);
  local d2,s2=select_for_view({world=w},e,pr,practice,old,prior,kind,false,false,36)
  assert(d2==old and s2==prior,"overflow must retain original")
  if x.terminal_id then local a,b=select_for_view({world=w},e,pr,practice,old,prior,kind,true,true,tw);assert(a==old and b==prior)end
  print("GUI_GATE",width,e.id,desc==x.text or scene==x.text,pr and pr.record_note and "record_note" or "",old,prior)
 end
 if k.kind=="technology" then assert(shown>=1) end
 return shown
end
local openings,gates={},0
local function expired()
 local f=assert(io.open('tests/house_duties.lua'));local t=f:read('*a');f:close()
 local prefix=t:sub(1,assert(t:find('local craft=assert',1,true))-1)
 return assert(loadstring(prefix..[[
 local world=assert(Slots.new_standard(15050,true,true))
 while world.meta.year<452 do world=next_boundary(world,true) end
 local offer=get(world,11,"partnership");local holder=assert(find(T.house_duty_candidates(world,offer),"id","lineage.civilization_3.3"))
 local staged,receipt=assert(T.support_project(world,offer,yes,intent(holder)))
 local out=until_year(staged,456)
 return out,3,3,receipt.data.id,staged
 ]]))()
end

local count=0;local flags={};local competing=0
local function check(w,key,plain,damage)
 local x=N.read(w,key);assert(x and #x.text>100 and #x.refs>1);local stamp=assert(E.Save.boundary_stamp(w))
 assert(x.text~=plain and x.year<=w.meta.year and not x.text:find("сектор"))
 local function equal(a,b)return a.title==b.title and a.year==b.year and a.subject==b.subject and a.text==b.text and table.concat(a.refs,"|")==table.concat(b.refs,"|")end
 assert(equal(x,N.read(w,key)));assert(E.Save.save(w,"literary"));local r=assert(E.Save.load("literary"))
 assert(equal(x,N.read(r,key)) and E.Save.boundary_stamp(w)==stamp)
 local gate=panel(w,x,key);assert(gate==panel(r,x,key));gates=gates+(gate or 0)
 local start=x.text:match("^([^.!?]+)");assert(not openings[start] and not x.text:match("^В %d+%-м"));openings[start]=true
 local many={key,key};for _,event in ipairs(w.chronicle.entries)do if event.kind=="technology" then many[#many+1]={seed=key.seed,kind="technology",id=event.id} end end
 local back={};for i=#many,1,-1 do back[#back+1]=many[i] end
 local chosen=N.choose(w,many,{form=x.form,subject=x.subject});assert(chosen)
 local second=N.choose(w,back,{form=x.form,subject=x.subject});assert(equal(chosen,second))
 local seen={};for _,s in ipairs(chosen.refs)do seen[s]=true end
 local nextc=N.choose(w,many,{spent=seen});if nextc then
  for _,s in ipairs(nextc.refs)do assert(not seen[s] or s:match("^house:")) end;competing=competing+1
 end
 assert(not N.choose(w,{key,key},{spent=seen,subject=chosen.subject}) or x.text~=chosen.text)
 assert(not N.choose(w,{key},{until_year=x.year-1}));assert(not N.choose(w,{key},{subject="not-a-subject"}))
 local k=dup(key);k.seed=k.seed+1;assert(not N.read(w,k))
 local future=assert(E.Save.load("literary"));future.meta.year=x.year-1;assert(not N.read(future,key),"future leaked")
 damage(r);assert(not N.read(r,key),"missing evidence accepted")
 print("SCENE",w.meta.seed,w.meta.year,x.form,x.title,x.subject,x.year,table.concat(x.refs,'|'))
 print("BEFORE",plain);print("AFTER",x.text);count=count+1;io.flush()
end
for _,seed in ipairs{1047290,1466206,3874973}do
 local w=assert(W.new_standard(seed,true,true));local r=assert(T.start(w))
 while w.meta.year<235 and not (seed==1047290 and flags['Время менять пастбище'] or seed==1466206 and flags['То, что остаётся в воде'] or seed==3874973 and flags.food) do if r.phase=='seeking' then local nextw,nr=T.advance_detached(w,function()return true end);w,r=assert(nextw,nr),nr else
  for _,e in ipairs(w.chronicle.entries)do if e.source=="civilization" and e.kind=="technology" then
   local key={kind="technology",seed=seed,id=e.id};local x=N.read(w,key)
   if x and not flags[x.title] then flags[x.title]=true;check(w,key,V.detail(e,w),function(copy)
     for _,q in ipairs(copy.chronicle.entries)do if q.id==e.id then q.detail="" end end end)end
  end end
  if seed==3874973 and not flags.food then for _,e in ipairs(Needs.history(w))do if e.kind=="confirmed_recovery" and e.responses and e.responses.delivery and e.responses.delivery.year==e.last_shortfall.year and e.first_shortfall.year<e.last_shortfall.year-2 then
    flags.food=true;local key={kind="settlement_need",seed=seed,id=e.id}
    check(w,key,("Пища: нехватка %d; доставка %d; последние два замера: еды достаточно."):format(e.first_shortfall.year,e.responses.delivery.year),function(copy)
      for _,q in ipairs(copy.chronicle[Needs.STATE_KEY].entries)do if q.id==e.id then q.first_full.intake=0 end end end)
    break end end end
  local sel={kind="technology",seed=seed,id=-3};assert(not N.read(w,sel))
  if r.phase=="choice" and r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
  elseif r.phase=="choice" and r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
  else assert(r.phase=="quiet" or r.phase=="limit" or r.phase=="chapter")end;r=assert(T.start(w))
 end end
end
for _,mode in ipairs{'workshop','handoff','expired'} do
 local w,li,pi,job,pre;if mode=='expired' then w,li,pi,job,pre=expired() else w,li,pi,job,pre=Q.cases(mode=='workshop' and 1466206 or 15050)end
 local l=F.lines(w)[li];local id=l.people[pi].id;local receipt
 for _,e in ipairs(w.chronicle.entries)do local x=H.evidence(e);if x and x.project==job and x.person==id then assert(not receipt);receipt=e end end
 local key={kind="paid_duty",seed=w.meta.seed,id=receipt.id,house=l.id,person=id}
 assert(not N.read(pre,key),"future duty");check(w,key,V.detail(receipt,w),function(copy)
   for _,q in ipairs(copy.chronicle.entries)do if q.id==receipt.id then q.data.measure.house_work.person="stranger" end end end)
end
assert(count==6,"represented "..count);assert(competing>0);assert(gates>=5,"only "..gates.." visible placements");print("PASS",count,competing,gates)
