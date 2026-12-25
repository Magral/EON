-- Ordinary player turns; exact society/year, own split and personal recipe, no forecast.
local E=require'scripts.eon';local Slots=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local P=require'hybrid.figure_portrait';local S=require'scripts.figure_epoch_style';local G=require'scripts.figure_epoch_gallery'
local function yes()return true end
local function step(w)local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end return w end
local tool='citizen_filter_swimming_tools';local bed='citizen_filter_swimming_bed'
local function check(w,case)
 local l=w.civilization.figures.lines[case[2]];assert(l.species_id==case[7]);local checkpoint=E.Save.boundary_stamp(w)
 local date={year=case[3],id=case[4]};local count,pairs=0,0;local first
 for _,p in ipairs(l.people) do
  local known=S.resolve(w,l,p,date)
  if p.adult_year and p.adult_year<date.year and p.first_seen<date.year and (not p.death_year or p.death_year>date.year) then
   assert(known and known.tools_source==date.id and known.source==date.id and P.civic_image(l,p,known)==tool)
   first=first or p;count=count+1
   local r=G.rows({world=w,world_index=1},{person=p,line=l})
   if #r>=2 and P.civic_image(l,p,r[1].outfit)==tool and P.civic_image(l,p,r[2].outfit)==bed then
    assert(r[1].year==case[3] and r[1].event_id==case[4] and r[2].event_id==case[6] and r[2].year==case[5]);pairs=pairs+1
    print('EARLY PAIR',case[1],l.species_id,l.name,p.name,p.id,p.portrait.k,r[1].year,r[2].year)
   end
  else assert(not known or P.civic_image(l,p,known)~=tool) end
 end
 assert(first and count==case[8]);local k=first.portrait.k;local y=first.adult_year
 local known=assert(S.resolve(w,l,first,date));local ts=known.tools_source;known.tools_source=nil;assert(not P.civic_image(l,first,known));known.tools_source=ts
 first.adult_year=date.year;assert(not P.civic_image(l,first,known));first.adult_year=y
 first.portrait.k=k+1;assert(not P.civic_image(l,first,known));first.portrait.k=k
 local row;for _,e in ipairs(w.chronicle.entries) do if e.id==date.id then row=e end end;assert(row)
 local detail=row.detail;row.detail='Нет подтверждения';assert(not S.resolve(w,l,first,date));row.detail=detail
 assert(E.Save.boundary_stamp(w)==checkpoint);print('EARLY COVERAGE',case[1],l.species_id,count,pairs)
 return pairs
end
local all=0
for _,case in ipairs{{1466206,1,93,119,114,133,'filter_feeder',2},{15050,1,130,102,150,119,'filter_feeder',2},{15050,2,252,207,272,228,'filter_feeder_s11',1}} do
 local w=assert(Slots.new_standard(case[1],true,true));while w.meta.year<case[5] do w=step(w) end;all=all+check(w,case)
end
assert(all>0);print('SWIMMING EARLY PASS',all)
