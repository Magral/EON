-- Run with LuaJIT, optional --until=YEAR followed by integer seeds.
-- Stop at the real outcome or an unhandled choice rather than hanging or inventing a decision.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn';local A=require'hybrid.figure_portrait';local G=require'scripts.figure_epoch_style';local C=require'scripts.civic_technology_rules';local ar=require'scripts.figure_evidence_archive'
local function yes()return true end
local until_year=309
if arg[1] and type(arg[1])=="string" and arg[1]:match("^%-%-until=") then
 until_year=tonumber(arg[1]:match("^%-%-until=(%d+)$"));assert(until_year and until_year>0 and until_year<=1000,"invalid survey horizon")
 table.remove(arg,1)
end
local seeds=#arg>0 and arg or {3874973,1780393,1466206,87867631,1047290,69651375,102606106,15050,1865790641,35230650}
for n=1,#seeds do
 local seed=tonumber(seeds[n]);local w=assert(W.new_standard(seed,true,true))
 while w.meta.year<until_year do local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes))
 elseif r.phase=='outcome' or r.phase=='choice' then print('STOP',seed,w.meta.year,r.phase,r.choice_kind or '-');break
 else assert(r.phase=='quiet' or r.phase=='chapter',r.phase) end end
 local houses=w.civilization.figures and w.civilization.figures.lines or {};local by={}
 for _,l in ipairs(houses) do by[l.society_id]=true end
 print('WORLD',seed,w.meta.year,#w.civilization.societies,#houses)
 for _,s in ipairs(w.civilization.societies) do if not by[s.id] then print('NO_HOUSE',seed,s.id,s.species_id,s.origin_year) end end
 for _,l in ipairs(houses) do
  local s;for _,q in ipairs(w.civilization.societies) do if q.id==l.society_id then s=q end end
  local b=l.portrait_base;local body=A.reconstructed_body(l,l.people[1]);local details={}
  for ev in ar.reader(w,s.id,true,false) do if ev.kind=='technology' and ev.society_id==s.id and ev.source=='civilization' and ev.region_id==0 then
    local c,ok=0,0
    for i,person in ipairs(l.people) do if person.adult_year and person.first_seen<ev.year and person.adult_year<ev.year and (not person.death_year or ev.year<person.death_year) and (not l.untraced or ev.year<l.untraced) then
      local era=G.resolve(w,l,person,{year=ev.year,id=ev.id});local img=era and A.civic_image(l,person,era);c=c+1
      if img then ok=ok+1 end

    end end
    details[#details+1]=ev.detail..':'..ev.year..':'..ev.id..':'..c..':'..ok
    -- Totals are (person, milestone) pairs, not population or artwork count.
  end end
  print('SOCIETY',seed,w.meta.year,l.society_id,l.origin_year,l.species_id,b.f,b.kind or '-',body or '-',table.concat(details,'|'))
 end
end
