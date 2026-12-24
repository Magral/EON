-- A local accounting sample, not the creation of additional inhabitants.
local M={}
local function finite(n) return type(n)=="number" and n>=0 and n<math.huge end
function M.permit(w,c,l,t,y,active,eligible)
 local old=l.birth_carry;l.birth_carry=nil
 local source=l.founding or l.colony
 if not(active and eligible and source and source.region_id==t.region_id and t.civilization_id==l.society_id and l.settlement_id==t.id
    and finite(t.population) and #active<math.floor(t.population) and finite(t.births)) then return false end
 local count=0
 for _,r in ipairs{c.figures,c.figures.colonies or {}} do
  for _,other in ipairs(r.lines or {}) do if not other.untraced and other.settlement_id==t.id then count=count+1 end end
 end
 if count~=1 then return false end
 local f=0
 if type(old)=="table" and old.y==y-1 and old.seed==w.meta.seed and old.site==t.id and old.region==t.region_id
    and old.civ==l.society_id and old.line==l.id and old.species==l.species_id and finite(old.f) and old.f<1 then f=old.f end
 local mass=f+t.births;local units=math.floor(mass)
 l.birth_carry={y=y,seed=w.meta.seed,site=t.id,region=t.region_id,civ=l.society_id,line=l.id,species=l.species_id,f=mass-units}
 return t.births>0 and units>=1 -- unused integers cannot purchase later birthdays
end
-- Registry sampling only. Do not assign a physical death or a named migration
-- from fractional settlement totals. Keep the most recent local family
-- observations and individually receipted work. An unresolved tie crossing
-- the cutoff is not broken by name, ID, array order, seniority or player status.
function M.trim(l,t,y,active,finish,note)
 if not(active and finite(t.population) and #active>math.floor(t.population)) then return 0 end
 local cap=math.floor(t.population)
 local rank={}
 for _,i in ipairs(active) do local p=l.people[i];rank[#rank+1]={i=i,y=math.max(p.first_seen,p.last_birth or 0,p.sample_last_deed or 0)} end
 table.sort(rank,function(a,b) return a.y>b.y end)
 local drop={}
 local ambiguous=cap>0 and rank[cap].y==rank[cap+1].y and rank[cap].y
 for j,row in ipairs(rank) do if j>cap or (ambiguous and row.y==ambiguous) then drop[row.i]=row.y end end
 local kept=0
 for _,i in ipairs(active) do local p=l.people[i]
  if drop[i] then
   p.status="untraced";p.sample_end_year=y;p.sample_last_confirmed=drop[i];finish(p,"sample_capacity");note(p)
  else kept=kept+1;active[kept]=i end
 end
 for i=#active,kept+1,-1 do active[i]=nil end
 return #rank-kept
end
return M
