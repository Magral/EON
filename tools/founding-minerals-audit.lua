-- Two alternative sites for the same real settlement decision, no modified stocks, map, or RNG.
local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local W=require "scripts.world_slots"
local ok=function()return true end
local function choose(w,r)
 if r.phase=="choice" and r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
 elseif r.phase=="choice" and r.choice_kind=="community" then
  local q=assert(T.community_quote(w)); w=assert(T.resolve_community(w,r.choice_id,q.rule_id=="settlement_expansion" and "delegate" or "decline",ok))
 end
 return w
end
local function step(w,r)
 if r.phase=="seeking" then local n,s=T.advance_detached(w,ok);assert(n,s);return n,s end
 w=choose(w,r)
 return w,assert(T.start(w))
end
local function gate(seed,year)
 local w=assert(W.new_standard(seed,true,true))
 local rng=E.RNG.for_biosphere(w)
 while #w.civilization.settlements==0 and w.meta.year<year do
  E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
 end
 local r=assert(T.start(w))
 while w.meta.year<year+1 do
  local q=r.phase=="choice" and r.choice_kind=="community" and T.community_quote(w)
  if q and q.rule_id=="settlement_expansion" and q.year==year then return w,q end
  w,r=step(w,r)
 end
 error("no standard founding choice at "..year)
end
local function audit(seed,year,horizon)
 local w,q=gate(seed,year)
 local a,b=q.actions[1].region,q.actions[2].region
 local function minerals(x,i)return x.planet.map.regions[i].minerals end
 print(("GATE %d y%d %d→%d/%.8f vs %d/%.8f"):format(seed,year,q.region,a,minerals(w,a),b,minerals(w,b)))
 if sys and sys.get_save_file then assert(E.Save.save(w,"minerals_pending_"..seed)) end
 for i,branch in ipairs({"delegate",q.actions[2].key}) do
  local region=q.actions[i].region
  local n,r=T.resolve_community(w,q.id,branch,ok);assert(n,r)
  local born
  for _,town in ipairs(n.civilization.settlements) do if town.region_id==region and town.civilization_id==q.society_id and town.population>0 then assert(not born);born=town.id end end
  assert(born)
  local when=year-1
  local total,dry,lastPositive=0,nil,nil
  local opened={}
  while n.meta.year<=year+horizon do
   if n.meta.year>when then
    assert(n.meta.year==when+1);when=n.meta.year
    local town
    for _,v in ipairs(n.civilization.settlements) do if v.id==born then town=v end end
    if town and town.population>0 then
     if when>year then
      local got=assert(town.mined);total=total+got
      if got>0 then lastPositive=when end
      if not dry and got==0 and minerals(n,region)<1e-8 then dry=when end
     end
     if when==year+1 or when==year+10 or when==year+15 or when==year+30 or when==year+60 or when==year+horizon then
      print(("MEASURE %d %s %d r%d y%d: left=%.8f mined_last=%.8f total_local=%.8f food=%.8f materials=%.8f pop=%.8f institute=%d"):format(seed,branch,year,region,when,minerals(n,region),town.mined or 0,total,town.food,town.materials,town.population,town.science and town.science.institute or 0))
     end
    end
   end
   if r.phase~="seeking" and r.phase~="choice" then
    for _,o in ipairs(T.strategic_offers(n,region)) do if o.available and not opened[o.family] then
     opened[o.family]=n.meta.year
     if o.family=="workshop_program" then
      local before=assert(E.Save.boundary_stamp(n))
      local paid=assert(T.support_project(n,o,ok))
      assert(paid.meta.year==n.meta.year and math.abs(n.creator.influence-paid.creator.influence-o.cost)<1e-8)
      assert(E.Save.boundary_stamp(n)==before)
      print(("ACTION %d %s r%d y%d: checked ordinary acceptance of %s for %g Echo on a separate branch"):format(seed,branch,region,n.meta.year,o.family,o.cost))
     end
    end end
   end
   n,r=step(n,r)
  end
  local facts={};for k,v in pairs(opened) do facts[#facts+1]=k..":"..v end;table.sort(facts)
  if horizon==35 then
   assert(not dry and total>0 and lastPositive==year+35)
   if i==1 then assert(not next(opened)) else assert(opened.workshop_program==year+15 and opened.research==year+15) end
  end
  print(("END %d %s r%d last_mining=%s first_zero=%s offers_at_observed_stops=%s"):format(seed,branch,region,tostring(lastPositive),tostring(dry),table.concat(facts,",")))
 end
end
local yr={[1331161550]=142,[69651375]=159}
local seed=tonumber(arg and arg[1]) or 1331161550
audit(seed,assert(yr[seed]),tonumber(arg and arg[2]) or 35)
