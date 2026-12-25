-- Read-only comparison. Building happens only when explicitly requested.
local M={}
local function admitted(w,T,q)
 if not(q and q.available==true and type(q.stamp)=="string" and q.town and q.actor and q.region and
  (q.family=="partnership" or q.family=="workshop_retool") and q.cost<=w.creator.influence)then return {} end
 local houses,rows={},{}
 for _,p in ipairs(T.house_duty_candidates(w,q) or {})do
  if p.house_id and p.house_name and p.id then
   local r=houses[p.house_id];if not r then r={house=p.house_id,title=p.house_name,n=0,person=p};houses[p.house_id]=r;rows[#rows+1]=r end
   r.n=r.n+1
  end
 end
 return rows
end
local function row(q,h) return {q=q,house=h.house,title=h.title,n=h.n,person=h.person} end
function M.find(w,T,P,drawn)
 if not drawn then return {} end
 local selected
 for _,q in ipairs(T.strategic_offers(w,drawn.region)or {})do
  if q.key==drawn.key and q.stamp==drawn.stamp and q.available then selected=q;break end
 end
 if not selected then return {} end
 local homes=admitted(w,T,selected);if #homes==0 then return {} end
 local slots=P.MAX_ACTIVE-#P.active(w);local out,sites={},{}
 for _,t in ipairs(w.civilization.settlements or {})do
  if t.population>0 and t.region_id~=selected.region then sites[t.region_id]=true end
 end
 local regions={};for r in pairs(sites)do regions[#regions+1]=r end;table.sort(regions)
 for _,r in ipairs(regions)do for _,q in ipairs(T.strategic_offers(w,r) or {})do
  for _,h in ipairs(admitted(w,T,q))do for _,me in ipairs(homes)do
   if h.house~=me.house and q.town~=selected.town then
    local why
    if q.family==selected.family and q.actor==selected.actor then why="one_family"
    elseif slots==1 then why="last_slot"
    elseif q.cost+selected.cost>w.creator.influence then why="echo"
    -- These are the only families we compare; all other access is requoted before confirmation.
    else why="separate" end
    out[#out+1]={a=row(selected,me),b=row(q,h),why=why}
   end
  end end
 end end
 table.sort(out,function(x,y)
  local function rank(r)return r=="one_family" and 1 or r=="last_slot" and 2 or r=="echo" and 3 or 4 end
  if x.why~=y.why then return rank(x.why)<rank(y.why) end
  if x.b.q.key~=y.b.q.key then return x.b.q.key<y.b.q.key end
  if x.a.house~=y.a.house then return x.a.house<y.a.house end
  return x.b.house<y.b.house
 end)
 return out
end
function M.same(x,y)
 return x and y and x.why==y.why and x.a.house==y.a.house and x.b.house==y.b.house
  and x.a.q.key==y.a.q.key and x.a.q.stamp==y.a.q.stamp and x.b.q.key==y.b.q.key and x.b.q.stamp==y.b.q.stamp
end
return M
