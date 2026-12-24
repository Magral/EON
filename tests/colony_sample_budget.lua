-- Independent per-town event bound for the named colony samplers. Calculate
-- the prior fraction before Figures.step mutates it. An integer can be spent
-- once; active record storage is not itself evidence of an additional birth.
local M={}
function M.before(w,y)
 local c=w.civilization;local h=c.figures;local carried={};local old={}
 for _,g in ipairs(h and {h,h.colonies or {}} or {}) do for _,l in ipairs(g.lines or {}) do
  if not l.untraced then assert(not old[l.settlement_id],"duplicate sampler");old[l.settlement_id]=l
   carried[l.id]={}
   for _,k in ipairs{"birth","death"} do
    local prev=k=="birth" and l.birth_carry or nil;if k=="death" then prev=l.mortality_carry end
    if type(prev)=="table" and prev.y==y-1 and prev.seed==w.meta.seed and prev.site==l.settlement_id
        and prev.line==l.id and prev.species==l.species_id and prev.civ==l.society_id and type(prev.f)=="number" and prev.f>=0 and prev.f<1 then
     carried[l.id][k]={f=prev.f,region=prev.region}
    end
   end
  end
 end end
 local seen={};local noop=h and h.last_year>=y
 return function(t,e,n)
  if noop then return end -- a duplicate Figures.step cannot create fresh events
  local h=w.civilization.figures;local line=old[t.id]
  if not line then for _,l in ipairs(h and h.colonies and h.colonies.lines or {}) do if l.id==e.lineage_id then line=l end end end
  assert(line and line.id==e.lineage_id and line.society_id==t.civilization_id)
  local id=e.kind.."/"..e.figure_id;assert(not seen[id],"same named person booked twice in year");seen[id]=true
  local birth=e.kind=="birth";local flow=birth and t.births or t.deaths
  local prev=carried[line.id] and carried[line.id][e.kind];local carry=prev and prev.region==t.region_id and prev.f or 0
  local integral=(birth and c.figure_birth_sampling_version==1) or (not birth and c.figure_mortality_carry_version==1)
  local budget=math.floor(flow+(integral and carry or 0))
  assert(flow>0 and n<=budget,"budget overspent for "..line.id.."/"..y.."/"..e.kind)
  if integral then
   local saved=birth and line.birth_carry or nil;if not birth then saved=line.mortality_carry end
   assert(saved and saved.y==y and saved.seed==w.meta.seed and saved.region==t.region_id and saved.site==t.id
    and saved.line==line.id and saved.civ==line.society_id and saved.species==line.species_id
    and math.abs(saved.f-(flow+carry-budget))<1e-8,"carry identity/remainder")
   if birth then assert(n==1,"one named birth per town and year") end
  end
 end
end
return M
