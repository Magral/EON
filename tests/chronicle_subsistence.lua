local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Story=require "scripts.chronicle_subsistence"
local function copy(t)
 if type(t)~="table" then return t end
 local c={} for k,v in pairs(t) do c[k]=copy(v) end return c
end
local bundled=msg and sys and sys.get_save_file
if not bundled then
 local files={}
 sys={save=function(k,t) files[k]=copy(t);return true end,load=function(k) return copy(files[k] or {}) end}
end
local cases={{1047290,120,103,"pastoral","менять пастбища по времени года"},{3874973,119,142,"aquatic","забирая из воды меньше живого корма"}}
local function run(q)
 local seed,year,id,profile,text=unpack(q)
 local w=assert(W.new_standard(seed,true,true))
 -- Standard biosphere, no manufactured holdings or events. Cross the opening
 -- through ordinary Turn, then reopen the real save under the shipped reader.
 local function observe()
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
 end
 local r=E.RNG.for_biosphere(w)
 while w.meta.year<year-1 do
    E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state();observe()
 end
 local function yes() return true end
 for _=1,80 do
    if w.meta.year>=year then break end
    local t=T.status(w)
    if not t or t.phase~="seeking" then t=assert(T.start(w)) end
    if t.phase=="seeking" then w,t=T.advance_detached(w,yes);assert(w,t) end
    if t.phase=="choice" and t.choice_kind=="creator" then observe()
    elseif t.phase=="choice" and t.choice_kind=="community" then w=assert(T.resolve_community(w,t.choice_id,"delegate",yes)) end
 end
 local function event(w)
    for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end
 end
 local e=assert(event(w));assert(e.year==year and e.kind=="technology")
 local stamp=assert(E.Save.boundary_stamp(w))
 local body=assert(Story.read(w,e));assert(body:find(text,1,true))
 assert(stamp==E.Save.boundary_stamp(w))
 assert(W.save(1,w));local fresh=assert(W.load(1))
 assert(stamp==E.Save.boundary_stamp(fresh) and Story.read(fresh,event(fresh))==body)
 local original=assert(event(fresh))
 assert(not Story.read(fresh,copy(original)))
 fresh.chronicle.entries[#fresh.chronicle.entries+1]=copy(original)
 assert(not Story.read(fresh,original));table.remove(fresh.chronicle.entries)
 local founding
 for _,p in ipairs(fresh.chronicle.entries) do if p.kind=="founding" and p.society_id==original.society_id then founding=p;break end end
 assert(founding and founding.society_origin.subsistence==profile)
 local snap=founding.society_origin;founding.society_origin=nil;assert(not Story.read(fresh,original))
 founding.society_origin=snap;snap.society_id="civilization_unrelated";assert(not Story.read(fresh,original))
 print("EON SUBSISTENCE READY",seed,year,id,founding.year,stamp,body)
end
if bundled then return {run=function(i) run(assert(cases[i])) end} end
for _,q in ipairs(cases) do run(q) end
