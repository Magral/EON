-- Compact, read-only context for the ordinary biography. When a predecessor
-- can't be authenticated, the reader still has the original personal receipt.
local House=require "scripts.house_duties"
local M={}
local function key(s) return type(s)=="string" and #s>0 and #s<=256 end
local function number(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function year(n) return number(n) and n>=1 and n%1==0 end

-- Strictly adjacent evidence in the same project history, not every nearby
-- civic event. Like the handoff index, ambiguous IDs have no binding.
function M.finished(journal)
    local by_id={}
    for i,j in ipairs(journal) do
        if type(j)=="table" and j.kind=="strategic_finished" and type(j.data)=="table" and key(j.data.id) then
            local id=j.data.id
            if by_id[id]==nil then by_id[id]=i else by_id[id]=false end
        end
    end
    return by_id
end

function M.course(e,journal,positions,finished)
    local w=House.evidence(e)
    if not (w and w.family=="craft" and not e.compact_evidence) then return end
    local d,m=e.data,e.data.measure
    local id=m.school_program
    if not (key(id) and id~=d.id) then return end
    local at,prior=positions[e.ref],finished[id]
    if not (at and prior and prior<at) then return end
    local r,c=journal[at],journal[prior]
    local rd,cd=r.data,c.data
    if type(rd)~="table" or type(rd.measure)~="table" then return end
    local rm,cm=rd.measure,cd.measure
    local rw=rm.house_work
    if not (r.kind==e.kind and r.year==e.year and r.region_id==e.region_id and r.civilization_id==w.society
        and rd.id==d.id and rd.family==d.family and rd.stage==r.kind and rd.actor==w.society and rd.town==w.town
        and rd.completed==w.stage and type(rw)=="table" and rw.person==w.person and rw.house==w.house
        and rm.school_program==id and rm.materials==m.materials and rm.industry_added==m.industry_added) then return end
    if not (year(c.year) and c.year<e.year and positions[c.ref]==prior and c.ref==id.."/strategic_finished/"..c.year
        and c.region_id==e.region_id and c.civilization_id==w.society and cd.actor==w.society and cd.town==w.town
        and cd.stage==c.kind and cd.family=="workshop_program" and cd.completed==2
        and type(cm)=="table" and cm.reason=="completed" and not cm.house_work
        and type(cm.last)=="table" and cm.last.program==d.family and not cm.last.house_work
        and number(cm.materials) and cm.materials>0) then return end
    return c.year
end

local function lower(m)
    return number(m.tension_before) and number(m.tension_after)
        and m.tension_before<=1 and m.tension_after>=0 and m.tension_after<m.tension_before
end
function M.two_deliveries(first,last)
    local a,b=House.evidence(first),House.evidence(last)
    if not (a and b and a.family=="pact" and b.family=="pact" and a.stage==1 and b.stage==2
        and a.project==b.project and a.house==b.house and a.town==b.town and a.society==b.society
        and first.id<last.id and first.year<last.year and first.region_id==last.region_id
        and first.data.partner==last.data.partner and first.data.other==last.data.other) then return end
    local m,n=first.data.measure,last.data.measure
    local r,s=m.route,n.route
    if not (r.goods==s.goods and (s.goods=="food" or s.goods=="materials")
        and r.from==s.from and r.to==s.to and r.from_region==s.from_region and r.to_region==s.to_region) then return end
    return {start=first.year,finish=last.year,tension=lower(n) and (lower(m) and "again" or "down") or nil,
        from_home=s.from_region==last.region_id,goods=s.goods}
end
return M
