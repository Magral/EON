local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn';local H=require'scripts.house_duties'
local function copy(t) if type(t)~="table" then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(a,b)return b end,load=function(k)return copy(files[k])end,save=function(k,v)files[k]=copy(v);return true end}
local function yes()return true end
local function step(w)local s=assert(T.start(w));while s.phase=='seeking' do local detail;w,s,detail=T.advance_detached(w,yes);assert(w,tostring(s)..':'..tostring(detail))end;if s.choice_kind=='creator' then assert(E.Creator.choose(w,s.choice_id,'observe'));E.Chronicle.collect(w)elseif s.choice_kind=='community' then w=assert(T.resolve_community(w,s.choice_id,'delegate',yes))end;return w end
local function start(seed,on) local w=assert(W.new_standard(seed,true,true));local c=w.civilization;assert(c.figure_birth_sampling_version==1 and c.figure_capacity_sampling_version==1);c.figure_birth_sampling_version=on and 1 or nil;c.figure_capacity_sampling_version=on and 1 or nil;return w end
local seed,goal=tonumber(arg[1]),tonumber(arg[2]);local a,b=start(seed,false),start(seed,true);local stops,qs,different,extra=0,0,0,0
local old_candidates={};local function each(w,fn)
 local h=w.civilization.figures;if h then for _,r in ipairs{h,h.colonies or {}} do for _,l in ipairs(r.lines or {})do fn(l,r) end end end
end
local selected={};local function snap(w,side)
 local towns={};local qa,ids={},{}
 for _,t in ipairs(w.civilization.settlements or {}) do
  for _,q in ipairs(T.strategic_offers(w,t.region_id)) do local sig=table.concat({q.key,q.cost,q.materials,q.partner_materials or '-',q.recipient_materials or '-',tostring(q.available)},':')
   qa[#qa+1]=sig;local candidates=q.available and (q.family=="workshop_retool" or q.family=="partnership") and T.house_duty_candidates(w,q) or {};ids[q.key]={}
   for _,x in ipairs(candidates)do ids[q.key][x.id]=true end
   if side then
    for _,x in ipairs(candidates)do local j=tonumber(x.id:match("%.(%d+)$"));local actual;each(w,function(l)if l.id==x.house_id then actual=l.people[j]end end)
      assert(actual and actual.status=="resident" and not actual.death_year and not actual.sample_end_year and actual.adult_year<=w.meta.year)
    end
    -- Keep only currently possible ordinary orders, not past or assumed appointments.
    if #candidates>0 then local known=selected[q.town] or {};selected[q.town]=known
      for _,x in ipairs(candidates)do known[x.id]={year=w.meta.year,region=t.region_id,house=x.house_id,family=q.family,dest=q.destination}end
    end
   end
  end
 end
 return qa,ids
end
local matches={}
while a.meta.year<goal do a=step(a);b=step(b);assert(a.meta.year==b.meta.year and a.creator.influence==b.creator.influence and a.planet.climate.season_index==b.planet.climate.season_index)
 stops=stops+1;local x,xi=snap(a,false);local y,yi=snap(b,true);assert(table.concat(x,"|")==table.concat(y,"|"),"public options diverged");qs=qs+#x
 for key,q in pairs(xi)do local z=yi[key];for k in pairs(q)do if not z[k] then different=different+1 end end;for k in pairs(z)do if not q[k]then extra=extra+1 end end end
 each(b,function(l)for _,p in ipairs(l.people)do local prev=selected[l.settlement_id] and selected[l.settlement_id][p.id]
  if p.end_reason=="sample_capacity" and prev and prev.year<p.sample_end_year and prev.year>=p.sample_end_year-4 and not matches[p.id] then
   matches[p.id]=true;print("POSSIBLE",seed,prev.year,prev.region,prev.family,prev.dest,prev.house,p.id,p.name,p.sample_last_confirmed,p.sample_end_year)
  end end end)
end
local old=assert(E.Save.boundary_stamp(b));assert(E.Save.save(b,"census"));local z=assert(E.Save.load("census"));assert(E.Save.boundary_stamp(z)==old)
local im,after=snap(b,false);local im2,after2=snap(z,false);assert(table.concat(im,"|")==table.concat(im2,"|"))
for key,rows in pairs(after)do for i in pairs(rows)do assert(after2[key][i]) end;for i in pairs(after2[key])do assert(rows[i]) end end
print("PUBLIC",seed,b.meta.year,stops,qs,different,extra)
