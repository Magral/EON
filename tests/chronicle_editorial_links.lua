-- Real ordinary history chapters, not artificial event IDs or causal claims.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local V=require "scripts.chronicle_view"
local function yes() return true end
local function copy(t)
 if type(t)~="table" then return t end
 local r={} for k,v in pairs(t) do r[k]=copy(v) end return r
end
local function find(w,id)
 for _,entry in ipairs(w.chronicle.entries or {}) do if entry.id==id then return entry end end
end
for _,case in ipairs{
 {1466206,134,{{161,137,"СВЯЗАНО С МЕСТОМ"}}},
 {1047290,214,{{148,111,"СВЯЗАНО С МЕСТОМ"},{180,168,"В ЛЕТОПИСИ ОБЩЕСТВА"}}},
 {69651375,241,{{226,224,"В ЛЕТОПИСИ ОБЩЕСТВА"}}}
} do
 local w=assert(W.new_standard(case[1],true,true))
 local done={}
 local function inspect()
  for i,c in ipairs(case[3]) do
   local e=find(w,c[1]);local old=find(w,c[2])
   if not done[i] and e and old then
    local stamp=E.Save.boundary_stamp(w)
    local ref,label,caption=V.editorial_link(w,e)
    assert(ref and ref.id==c[2] and label==c[3] and type(caption)=="string" and #caption>0,
      table.concat({case[1],c[1],ref and ref.id or "nil",label or "nil"},"/"))
    assert(E.Save.boundary_stamp(w)==stamp and ref.year<=e.year and ref.society_id==e.society_id)
    -- Same archive content after ordinary model serialization; no disk/native claim.
    local previous=sys;local data={}
    sys={save=function(path,v)data[path]=copy(v);return true end,load=function(path)return copy(data[path] or {})end}
    assert(E.Save.save(w,"editorial"));local restored=assert(E.Save.load("editorial"));sys=previous
    local actual=assert(find(restored,c[1]))
    local rr,rl,rc=V.editorial_link(restored,actual)
    assert(rr and rr.id==c[2] and rl==label and rc==caption)
    local missing=copy(w)
    for n,r in ipairs(missing.chronicle.entries) do
     if r.id==c[2] then table.remove(missing.chronicle.entries,n);break end
    end
    assert(not V.editorial_link(missing,find(missing,c[1])))
    assert(E.Save.boundary_stamp(w)==stamp)
    print("EDITORIAL LINK",case[1],e.id,e.year,ref.id,ref.year,label)
    done[i]=true
   end
  end
 end
 local r=assert(T.start(w))
 while w.meta.year<case[2] do
  if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r)
  else
   if r.phase=="choice" and r.choice_kind=="creator" then
    assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
   elseif r.phase=="choice" and r.choice_kind=="community" then
    local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes))
   else assert(r.phase=="chapter" or r.phase=="quiet") end
   r=assert(T.start(w))
  end
  inspect()
 end
 for i in ipairs(case[3]) do assert(done[i],"missing natural chapter "..case[3][i][1]) end
end
