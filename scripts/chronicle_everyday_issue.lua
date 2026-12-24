-- Opt-in editor for ordinary snapshots: no time, UI, RNG, snapshots or player writes.
-- Recompute current scenes from their own saved world ONLY, never a later map.
local Rules=require "scripts.situation_rule_catalog"
local Needs=require "scripts.settlement_needs"
local Materials=require "scripts.settlement_materials_view"
local M={}
local places={ocean="в океане",tundra="в тундре",boreal_forest="в хвойном лесу",temperate_forest="в лесу",
 rainforest="во влажном лесу",grassland="в степи",savanna="в саванне",desert="в пустыне",wetland="среди болот",alpine="в высокогорье"}
local function n(x)return type(x)=="number" and x>=0 and x<math.huge end
local function int(x)return n(x) and x>=1 and x%1==0 end
local function named(s)return type(s)=="string" and #s>0 and #s<120 end
local function index(list)
 local out={}
 for _,v in ipairs(list or {})do if type(v)=="table" and named(v.id) then if out[v.id]~=nil then out[v.id]=false else out[v.id]=v end end end
 return out
end
local function debit(post)return post and post.actors[1].id end
local function credit(post)return post and post.actors[2].id end
function M.sample(w,scope,id)
 local out={};local y=w.meta.year
 local c=w.civilization
 if not int(y) or c.last_year~=y or type(w.meta.seed)~="number" then return out end
 local towns,owners=index(c.settlements),index(c.societies)
 local function emit(family,actor,sig,rank,when,source,body)
  out[#out+1]={seed=w.meta.seed,family=family,actor=actor,shape=sig,rank=rank,year=when,proof=source,text=body}
 end
 local function site(id)
  local t=towns[id];local v=t and owners[t.civilization_id];local r=t and w.planet.map.regions[t.region_id]
  if t and v and r and r.id==t.region_id and places[r.biome] and not v.extinct and not t.k2_local and not v.k2_community
   and n(v.population) and v.population>0 and n(t.population) and t.population>0 then return t,v,r end
 end
 -- Kind 1: a measured positive extraction and the end-of-year stock are distinct receipts.
 for tid in pairs(towns)do if not scope or scope=='town' and tid==id then local t,v,r=site(tid)
  if t and n(t.mined) and t.mined>0 and r.minerals==0 and n(t.materials) and t.materials>0 then
    local b=Materials.read(w,r,t,v)
    if b and b.mined then
     emit("geology",tid,"exhausted_stock",4,y,tid..":mine:"..r.id..":"..y,
      ("В %d-м в посёлке %s ещё добывали минералы. В залежи минералов больше не осталось. На складе, однако, материалы ещё были."):format(y,places[r.biome]))
    end
  end
  local q=t and t.science
  if q and v.science and c.science and c.science.last_year==y and q.institute==0 and n(q.knowledge)
   and n(q.imported) and q.imported>=.002 and q.imported<=q.knowledge and n(v.science.exchange)
   and q.imported<=v.science.exchange+1e-8 then
   -- Same-town amount copied after own work. Neither the carrier nor source town is recorded.
   local match,invalid
   for _,e in ipairs(w.chronicle.entries or {}) do
    if e.kind=="settlement" and e.source=="civilization" and e.society_id==v.id and e.region_id==r.id then
     local fact=Rules.observation(e)
     if fact and fact.rule_id=="settlement_expansion" and fact.actors[2].id==tid and fact.actors[2].region_id==r.id then
      if match or not int(e.id) or not int(e.year) or e.year>y then invalid=true end;match=e
     end
    end
   end
   if match and not invalid and y-match.year<=8 then
    local head=match.year==y and ("Посёлок %s в %d-м ещё только возник."):format(places[r.biome],y)
     or ("Посёлок возник в %d-м. В %d-м своей школы в нём ещё не было."):format(match.year,y)
    local close=match.year==y and " Своей школы у него не было, но знания из других поселений пришли уже в год основания."
     or " Часть знаний в тот год здесь переняли извне."
    emit("knowledge",tid,"learning_without_institution",4,y,tid..":knowledge:"..r.id..":"..y..":origin:"..match.id,head..close)
   end
  end
 end end
 -- Kind 2: two postings, not a bilateral contract inferred from two numbers.
 local routes=c.politics and c.politics.trade_routes or {};local seen={}
 for _,rt in ipairs(routes)do if rt.year==y and named(rt.from) and named(rt.to) and (not scope or scope=="town" and (rt.from==id or rt.to==id)) then
  local a,b=rt.from,rt.to;if b<a then a,b=b,a end;local k=a.."/"..b
  if seen[k]~=nil then seen[k]=false else seen[k]=rt end
 end end
 for k,rt in pairs(seen)do if rt then
  local p=Rules.trade_postings(rt);local f,m=p[1],p[2]
  if f and m and f.resource=="food" and m.resource=="materials" then
   local a,av,ar=site(debit(f));local b,bv,br=site(credit(f))
   if a and b and ar.id==f.actors[1].region_id and br.id==f.actors[2].region_id
    and ((av.id==rt.a_civilization_id and bv.id==rt.b_civilization_id) or (av.id==rt.b_civilization_id and bv.id==rt.a_civilization_id)) then
    local suffix=k..":food+materials:"..y
    if debit(f)==credit(m) and credit(f)==debit(m) and ar.id==m.actors[2].region_id and br.id==m.actors[1].region_id then
      emit("exchange",k,"opposite_goods",5,y,suffix,
       ("В %d-м из посёлка %s отправили пищу. Тем же двум поселениям нашлось что передать и в обратную сторону: материалы."):format(y,places[ar.biome]));out[#out].town=a.id
    elseif debit(f)==debit(m) and credit(f)==credit(m) and ar.id==m.actors[1].region_id and br.id==m.actors[2].region_id then
      emit("exchange",k,"two_stores",5,y,suffix,
       ("В %d-м в посёлке %s пополнился не один запас, а сразу два. Из одного и того же соседнего поселения пришли и пища, и материалы."):format(y,places[br.biome]));out[#out].town=b.id
    end
   end
  end
 end end
 -- Kind 3: society totals, never an individual workshop's claimed power source.
 if scope~="town" and c.science and c.science.last_year==y then for cid,v in pairs(owners)do local s=(not scope or cid==id) and v and v.science
  if s and not v.extinct and v.technology and n(v.technology.era) and v.technology.era>=1 and n(v.population) and v.population>0
   and n(s.energy_demand) and s.energy_demand>0 and n(s.energy_supply) and s.energy_supply>0
   and s.energy_supply<=s.energy_demand+1e-8 and n(s.energy_coverage) and math.abs(s.energy_coverage-s.energy_supply/s.energy_demand)<1e-8
   and n(s.clean_share) and s.clean_share<=1 and n(s.fuel_used) then
   if s.clean_share>=.999999999 and s.fuel_used==0 and s.energy_coverage>=.999999999 then
    emit("energy",cid,"no_fuel",3,y,cid..":grid:"..y,
     ("В %d-м топлива на выработку энергии не потратили вовсе. Обществу хватило возобновляемых источников."):format(y))
   elseif s.crisis and s.energy_coverage<.72 and s.fuel_used>0 and s.clean_share>0 and s.clean_share<1 then
    emit("energy",cid,"two_sources_short",6,y,cid..":grid:"..y,
     ("В %d-м общество использовало и возобновляемую энергию, и топливо. Вместе они не покрыли даже трёх четвертей потребности."):format(y))
   end
  end
 end end
 -- Kind 4: a real interval of insufficient intake and documented recovery, never attributed to unrelated trade.
 if scope~="society" then local ns=w.chronicle[Needs.STATE_KEY];local count={}
 for _,r in ipairs(ns and ns.entries or {})do if named(r.id) then count[r.id]=(count[r.id] or 0)+1 end end
 for _,e in ipairs(Needs.history(w))do if e.kind=="confirmed_recovery" and count[e.id]==1 and (not scope or e.actor==id and e.year==y) then
  local first,last=e.first_shortfall.year,e.last_shortfall.year
  if last-first>=2 and e.year<=y then
   local d=e.responses and e.responses.delivery;local body
   if d then
    local middle=d.year==first and "В том же году" or ("В "..d.year.."-м")
    local later=d.year==last and "В тот год еды всё ещё не хватало." or ("Недостача была и в "..last.."-м.")
    body=("В %d-м посёлку не хватило пищи. %s соседи прислали еду. %s"):format(first,middle,later)
   else body=("В %d-м посёлку не хватило пищи. Недостачу отметили и в %d-м."):format(first,last) end
   emit("food",e.actor,d and "relief_recovery" or "two_full_years",d and 7 or 4,e.year,e.id,
    body..(" В %d-м и %d-м еды наконец хватило два года подряд."):format(e.first_full.year,e.confirmed_full.year))
  end
 end end end
 table.sort(out,function(a,b)return a.proof<b.proof end);return out
end
-- Stable issue from same-world observations. Different actors alone do not make a new plot.
-- At most one passage per thematic family; no click order, no gameplay state, no invented continuity.
function M.issue(snapshots,seed)
 local by_id={}
 for _,list in ipairs(snapshots)do for _,q in ipairs(list)do if q.seed==seed then
  local old=by_id[q.proof];if old==nil then by_id[q.proof]=q elseif old==false or old.text~=q.text or old.shape~=q.shape then by_id[q.proof]=false end
 end end end
 local all={};for _,q in pairs(by_id)do if q then all[#all+1]=q end end
 table.sort(all,function(a,b)if a.rank~=b.rank then return a.rank>b.rank end;if a.year~=b.year then return a.year<b.year end;return a.proof<b.proof end)
 local seen,out={},{};for _,q in ipairs(all)do if not seen[q.family] then seen[q.family]=true;out[#out+1]=q end end
 table.sort(out,function(a,b)if a.year~=b.year then return a.year<b.year end;return a.proof<b.proof end);return out
end
-- Kept outside the record layer: render the present snapshot only. No UI/turn writes.
function M.card(w,scope,actor,region,width)
 if not (w and w.meta and w.civilization and w.planet and w.chronicle and named(actor) and int(region)
   and n(width) and width>=320 and (scope=="town" or scope=="society")) then return end
 local owner,town
 for _,t in ipairs(w.civilization.settlements or {}) do if t.region_id==region and n(t.population) and t.population>0 then
    if town then return end;town=t
 end end
 if not town or town.k2_local then return end
 for _,v in ipairs(w.civilization.societies or {}) do if v.id==town.civilization_id then
   if owner then return end;owner=v
 end end
 if not owner or owner.extinct or owner.k2_community or not n(owner.population) or owner.population<=0 then return end
 if actor~=(scope=="town" and town.id or owner.id) then return end
 local best
 for _,q in ipairs(M.sample(w,scope,actor))do
  local target=q.town or q.actor
  if q.year==w.meta.year and q.seed==w.meta.seed and target==actor and (q.family=="energy")==(scope=="society") and
    (not best or q.rank>best.rank or q.rank==best.rank and q.proof<best.proof) then best=q end
 end
 if not best then return end
 local cap=math.floor((width-28)/(12*1.3*.56))
 local function wrap(body) local rows={};local len=0
 for word in body:gmatch("%S+") do local k=0;for _ in word:gmatch("[^\128-\191]")do k=k+1 end
  if k>cap then return end
  if len==0 or len+k+1>cap then rows[#rows+1]=word;len=k
  else rows[#rows]=rows[#rows].." "..word;len=len+1+k end
  if #rows>2 then return end
 end
 return rows end
 local body=best.text
 -- Widget already gives the year. Keep the contrast; no duplicated chapter opening or date.
 if best.shape=="exhausted_stock" then body="Здесь ещё в этом году добывали минералы. Теперь залежь пуста, а на складе материалы остались."
 elseif best.shape=="no_fuel" then body="Топлива на выработку энергии не потратили вовсе. Обществу хватило возобновляемых источников."
 elseif best.shape=="two_stores" then body="У посёлка стало больше и пищи, и материалов. И то и другое пришло из одного соседнего поселения."
 elseif best.shape=="learning_without_institution" and best.text:find("в год основания",1,true) then
   body="Посёлок только возник, а до него уже дошли знания из других поселений. Своей школы здесь пока нет."
 end
 local rows=wrap(body)
 if not rows then
  local compact={two_stores="От соседа пришли и пища, и материалы.",opposite_goods="Пища ушла соседям. Материалы пришли обратно.",
      learning_without_institution="Своей школы нет. Знания пришли извне.",exhausted_stock="Залежь исчерпана. На складе ещё есть материалы.",
      two_sources_short="Топлива и чистой энергии вместе не хватило.",no_fuel="Спрос покрыт без сжигания топлива.",
      relief_recovery="После нехватки пищи два года подряд еды хватало.",two_full_years="После нехватки пищи два года подряд еды хватало."}
  rows=compact[best.shape] and wrap(compact[best.shape]);if not rows then return end
 end
 return {label=(scope=="town" and "ЖИЗНЬ ПОСЕЛЕНИЯ" or "ЭНЕРГИЯ ОБЩЕСТВА").." · "..w.meta.year,
    rows=rows,proof=best.proof,shape=best.shape,h=#rows==1 and 39 or 54}
end
-- Explicit text rows, never block hits. Bottom measured from actual scene area.
function M.draw(card,self,x,bottom,width,ink)
 if not card then return end
 ink.box(self,x,bottom+card.h*.5,width,card.h,ink.colors.panel_alt)
 ink.text(self,x,bottom+card.h-8,card.label,.39,ink.colors.accent)
 for i,line in ipairs(card.rows)do ink.text(self,x,bottom+card.h-25-(i-1)*15,line,.56,ink.colors.text) end
end
return M
