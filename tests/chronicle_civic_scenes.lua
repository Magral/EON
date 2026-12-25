local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local V=require'scripts.chronicle_view';local F=require'scripts.figures_reader'
local N=require'scripts.chronicle_literary';local C=require'scripts.chronicle_civic_scenes'
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local store={};sys={get_save_file=function(a,b)return b end,load=function(k)return copy(store[k])end,save=function(k,v)store[k]=copy(v);return true end}
local _,view,before,after=require('tests.chronicle_literary_view_probe')(E,V,F,'civic')
local function find(w,id)for i,q in ipairs(w.chronicle.entries)do if q.id==id then return q,i end end end
local function remove(t,f)for i=#t,1,-1 do if f(t[i])then table.remove(t,i)end end end
local totals={worlds=0,pages=0,placements=0};local represented={}
local cases={{3874973,168,181,false,{180,179,228}},{1466206,156,180,true,{185,226,233}},
 {1047290,154,158,false,{128}},{87867631,267,270,false,{216}},{1780393,0,254,false,{292}}}
for _,q in ipairs(cases)do
 local w=assert(W.new_standard(q[1],true,true))
 local function choose()if w.creator.pending then local i=w.creator.pending.id;if not (q[4] and E.Creator.choose(w,i,'conserve')) then assert(E.Creator.choose(w,i,'observe')) end;E.Chronicle.collect(w) end end
 local r=E.RNG.for_biosphere(w);while w.meta.year<q[2]do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state();choose()end
 local st=assert(T.start(w));while w.meta.year<q[3]do if st.phase=='seeking' then local a,b=T.advance_detached(w,function()return true end);w,st=assert(a,b),b else
 if st.phase=='choice' and st.choice_kind=='creator' then choose()elseif st.phase=='choice' and st.choice_kind=='community' then w=assert(T.resolve_community(w,st.choice_id,'delegate',function()return true end)) end;st=assert(T.start(w))end end
 local stamp=assert(E.Save.boundary_stamp(w));assert(E.Save.save(w,'civic-scenes'));local reload=assert(E.Save.load('civic-scenes'))
 local keys={};local closing={}
 for _,id in ipairs(q[5])do
  local e=assert(find(w,id));local key={kind='civic_scene',seed=w.meta.seed,id=id};
  if id==216 and q[1]==87867631 then
   local expected=assert(require('scripts.chronicle_discovery').read(w,e)).body
   assert(expected:find('топливо',1,true) and not expected:find('ниверситет',1,true))
   for _,z in ipairs{w,reload} do
    local entry=assert(find(z,id));assert(not N.read(z,key) and not N.chapter(z,entry) and C.original(z,entry)==expected)
    for _,width in ipairs{960,1200}do
     local original,buttons=view(z,entry,width,before);local current,controls=view(z,entry,width,after)
     local found=false;assert(#original==#current and buttons==controls)
     for i,line in ipairs(current)do assert(line.text==original[i].text);if line.text==expected then found=true end end
     assert(found,'original discovery missing');print('RETAIN',q[1],id,width)
    end
   end
  else
  local p=assert(N.read(w,key),'not supported: '..q[1]..' '..id)
  assert(p.subject==e.society_id and p.terminal_id==e.id and p.year==e.year)
  local function equivalent(z)local x=assert(N.read(z,key));return x.text==p.text and x.form==p.form and x.subject==p.subject and table.concat(x.refs,'|')==table.concat(p.refs,'|')end
  assert(equivalent(reload) and equivalent(w));keys[#keys+1]=key;closing['chapter:'..e.id]=true
  local old=C.original(w,e);assert(old and p.text~=old)
  if p.compact then
   local lower=N.fit(w,e,nil,130,.59,68,function(s)return s==p.compact and 18 or 340 end)
   assert(lower==p.compact and not lower:find("%d"),"short version leaked later date")
  end
  -- A real past is unchanged when later entries *and* their native peers disappear.
  local past=copy(w);past.meta.year=e.year
  remove(past.chronicle.entries,function(x)return x.id>e.id or x.year>e.year end)
  remove(past.civilization.politics.events,function(x)return x.year>e.year end)
  if e.kind~='revival' then assert(equivalent(past))end
  local earlier=copy(w);earlier.meta.year=e.year-1;assert(not N.read(earlier,key))
  local wrong=copy(w);find(wrong,id).society_id='foreign_society';assert(not N.read(wrong,key))
  local twice=copy(w);table.insert(twice.chronicle.entries,copy(e));assert(not N.read(twice,key))
  local damaged=copy(w)
  if e.kind=='government' then
   local prior=assert(require('scripts.chronicle_government').past(w,e)).prior
   remove(damaged.civilization.politics.events,function(v)return v.year==prior.year and v.a_id==prior.society_id and v.kind=='government' end)
  elseif e.kind=='scientific_discovery' then
   remove(damaged.civilization.science.events,function(z)return z.year==e.year and z.kind==e.kind and z.civilization_id==e.society_id and z.detail==e.detail end)
  else find(damaged,e.related_id).society_id=e.society_id end
  assert(not N.read(damaged,key),'accepted wrong witness')
  -- The composed local-voice fallback can already replace a bare civic
  -- caption in the old renderer. Allow that exact witnessed passage only.
  local voice=require("scripts.chronicle_local_voice").read(w,e)
  local used=0
  for _,width in ipairs{960,1200}do
   local function capture(world,draw)
     local ink,buttons=view(world,assert(find(world,id)),width,draw)
     local lines={};for _,n in ipairs(ink)do lines[#lines+1]=n.text end
     return lines,buttons
   end
   local was,buttons=capture(w,before);local now,same=capture(w,after);local replay,again=capture(reload,after)
   assert(buttons==same and same==again and table.concat(now,"|")==table.concat(replay,"|"))
   local changes=0;assert(#now==#was)
   for i,str in ipairs(now)do if str~=was[i] then
    assert(was[i]==old or voice and was[i]==voice.text,"unexpected original prose")
    assert(str==p.text or p.compact and str==p.compact,"unexpected replacement prose")
    changes=changes+1
   end end
   assert(changes<=1 and (not p.keep_original or changes==0));used=used+changes
   print("ARCHIVE",width,q[1],id,changes,same)
  end
  if used>0 then represented[p.form]=true end;totals.placements=totals.placements+used;totals.pages=totals.pages+1
  print("PAGE",q[1],e.id,e.year,e.kind,e.region_id,p.form,table.concat(p.refs,"|"));print("BEFORE",old);print("AFTER",p.text);io.flush()
  end
 end
 local backwards={};for i=#keys,1,-1 do backwards[#backwards+1]=keys[i];backwards[#backwards+1]=keys[i] end
 if #keys>0 then assert(N.choose(w,keys).terminal_id==N.choose(w,backwards).terminal_id) else assert(not N.choose(w,keys)) end
 local spent={};for i=1,#keys do local got=N.choose(w,keys,{spent=spent});if not got then break end
  local anchor='chapter:'..got.terminal_id;assert(not spent[anchor] and closing[anchor]);spent[anchor]=true
 end;assert(not N.choose(w,keys,{spent=spent}))
 assert(stamp==E.Save.boundary_stamp(w) and stamp==E.Save.boundary_stamp(reload));totals.worlds=totals.worlds+1
end
assert(represented.order_change and represented.means_and_limit and represented.place_after_loss)
print('PASS',totals.worlds,totals.pages,totals.placements)
