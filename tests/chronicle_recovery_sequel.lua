local inspect=...
-- EON focused local regression; not used by the app or mandatory CI.
-- From the EON repository root:
--     luajit tests/chronicle_recovery_sequel.lua
-- Natural standard worlds, ordinary turn from warmup; synthetic cases only
-- corrupt copied receipt data to prove that the view omits an unsafe link.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local function yes() return true end
local function observe(w)
 if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe")); E.Chronicle.collect(w) end
end
local function passive(w,y)
 while w.meta.year<y do
  local rng=E.RNG.for_biosphere(w); E.Biosphere.season_step(w,rng); w.rng_states.biosphere=rng:get_state();observe(w)
 end
end
local function one(w)
 local r=T.status(w)
 if not r or r.phase~="seeking" then r=assert(T.start(w)) end
 if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.phase=="choice" and r.choice_kind=="creator" then observe(w)
 elseif r.phase=="choice" and r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes))
 else assert(r.phase=="seeking" or r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet",r.phase) end
 return w
end
local R=require "scripts.chronicle_rebuilding"
local function copy(t)
 if type(t)~="table" then return t end
 local r={};for k,v in pairs(t) do r[k]=copy(v) end;return r
end
local files={}
sys={get_save_file=function(_,n)return n end, save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k])end}
local function search(w,id)
 for i,e in ipairs(w.chronicle.entries) do if e.id==id then return e,i end end
end
local function raw(w,e)
 for i,x in ipairs(w.chronicle.lifecycle_events) do
  if x.civilization_id==e.society_id and x.year==e.year and x.kind==e.kind then return x,i end
 end
end
local function proof(q)
 local w=assert(W.new_standard(q.seed,true,true))
 passive(w,q.warm)
 for i=1,1300 do if search(w,q.later) then break end w=one(w) end
 local before=assert(E.Save.boundary_stamp(w))
 local early,e=assert(search(w,q.earlier)),assert(search(w,q.later))
 local p,n=assert(R.read(w,early)),assert(R.read(w,e))
 assert(p.next==e and n.previous==early and p.previous.id==q.prior)
 assert(p.previous.society_id==early.society_id and early.society_id==e.society_id and early.region_id==0 and e.region_id==0)
 if q.seed==3874973 and e.kind=="flourishing" then
  local neighbor=assert(search(w,292))
  assert(neighbor.kind=="rebuilding" and neighbor.society_id~=early.society_id
     and neighbor.year>early.year and neighbor.year<e.year and raw(w,neighbor))
  assert(p.next~=neighbor and n.previous~=neighbor)
  print("INDEPENDENT NEARBY SOCIETY IGNORED",neighbor.id,neighbor.year,neighbor.society_id)
 end
 assert(raw(w,early) and raw(w,e) and e.year==w.meta.year and n.body:find(q.text,1,true))
 assert(W.save(1,w))
 local reload=assert(W.load(1))
 assert(E.Save.boundary_stamp(reload)==before and E.Save.boundary_stamp(w)==before)
 local again=assert(R.read(reload,search(reload,e.id)))
 assert(again.previous.id==q.earlier and again.body==n.body)
 local mutations={
 function(b,x,y) local _,i=raw(b,y);table.remove(b.chronicle.lifecycle_events,i) end,
 function(b,x,y) table.insert(b.chronicle.lifecycle_events,copy(raw(b,y))) end,
 function(b,x,y) table.insert(b.chronicle.lifecycle_events,{year=y.year,civilization_id=y.society_id,kind="other",detail="tied"}) end,
 function(b,x,y) table.insert(b.chronicle.entries,copy(y)) end,
 function(b,x,y) table.insert(b.chronicle.lifecycle_events,{year=x.year+1,civilization_id=y.society_id,kind="collapse_record",detail="fell"}) end,
 function(b,x,y) table.insert(b.chronicle.entries,{id=x.id+100000,year=x.year+1,source="civilization",region_id=0,
     kind="collapse",society_id=y.society_id,detail="fell"}) end,
 function(b,x,y) y.related_id=q.prior end,
 function(b,x,y) y.region_id=4 end,
 function(b,x,y) y.society_id="civilization_unrelated" end,
 function(b,x,y) b.meta.year=y.year-1 end,
 function(b,x,y) local _,i=search(b,q.prior);table.remove(b.chronicle.entries,i) end,
 function(b,x,y) y.detail="неродственная поздняя запись" end,
 function(b,x,y) x.related_id=9876543 end,
 }
 for i,mutate in ipairs(mutations) do
  local bad=copy(w);local x,y=search(bad,early.id),search(bad,e.id)
  mutate(bad,x,y)
  local p=assert(R.read(bad,x))
  assert(not p.next and not R.read(bad,y),"unexpected fallback "..i)
 end
 if type(inspect)=="function" then inspect(w,e,"decline")end
 print("EON RECOVERY SEQUEL PASS",q.seed,p.previous.id,early.id,e.id,e.year,e.kind,before,n.body)
end
proof{seed=15050,warm=198,prior=158,earlier=167,later=173,text="Через пять лет"}
proof{seed=3874973,warm=209,prior=267,earlier=280,later=335,text="прошло 36 лет"}
proof{seed=3874973,warm=194,prior=229,earlier=256,later=268,text="упадок вернулся"}
