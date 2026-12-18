-- Compact family evidence. Never a replacement for a full Chronicle chapter.
-- No writes on load/read; capture only a real, consecutively evicted row.
local House=require "scripts.house_duties"
local Civic=require "scripts.civic_technology_rules"
local M={MAX_SOCIETIES=32,MAX_PAID=12,ERA_SLOTS=5,WINDOW=384}
local function natural(n) return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function key(s) return type(s)=="string" and #s>0 and #s<=256 end
local function finite(n) return type(n)=="number" and math.abs(n)<math.huge end
local function state(w)
    local a=w.chronicle.figure_evidence
    return type(a)=="table" and a.v==1 and type(a.societies)=="table" and a or nil
end
local function society(w,id)
    local found
    for _,s in ipairs(w.civilization.societies or {}) do
        if s.id==id then if found then return end;found=s end
    end
    return found
end
local function epoch_slot(w,e)
    if e.source~="civilization" or e.region_id~=0 or type(e.detail)~="string" or #e.detail>256 then return end
    if e.kind~="technology" and e.kind~="era_transition" then return end
    local s=society(w,e.society_id); if not s or not natural(s.origin_year) or s.origin_year>e.year then return end
    if e.kind=="technology" then
        for i,tech in ipairs(Civic.list) do
            local id,name=Civic.native_outcome(s,tech)
            if i<=4 and name==e.detail and s.technologies and s.technologies[i]==id then return i end
        end
    else
        local eras=require("scripts.technology").eras()
        if e.detail~=eras[1].name.." → "..eras[2].name then return end
        for _,h in ipairs(s.technology and s.technology.history or {}) do
            if h.era==1 and h.year==e.year and h.name==eras[2].name then return 5 end
        end
    end
end
local function owner(w,e,a)
    local found
    for _,l in ipairs(w.civilization.figures and w.civilization.figures.lines or {}) do
        if l.society_id==a.society then
            if found or l.id~=a.house or l.settlement_id~=a.town or not l.founding
                or l.founding.version~=1 or l.founding.region_id~=e.region_id
                or l.founding.society_id~=a.society or l.founding.settlement_id~=a.town then return end
            local n=tonumber(a.person:sub(#l.id+2))
            local p=n and l.people[n]
            if not (p and p.id==a.person and p.name==a.name and p.lineage_id==l.id
                and natural(p.first_seen) and p.first_seen<=e.year and natural(p.adult_year) and p.adult_year<=e.year
                and (not p.death_year or e.year<=p.death_year) and (not l.untraced or e.year<l.untraced)) then return end
            found=l
        end
    end
    return found
end
local function scalar_copy(t,keys)
    local a={}
    for k in keys:gmatch("%S+") do
        local v=t[k]
        if v~=nil then
            if not (finite(v) or key(v)) then return end
            a[k]=v
        end
    end
    return a
end
local function pack(e,a)
    local d,m=e.data,e.data.measure
    local r={i=e.id,y=e.year,r=e.region_id,p=a.project,k=a.family,h=a.house,t=a.town,
        who=a.person,n=a.name,ref=e.ref,s=a.stage,b=m.materials}
    if not(key(r.h) and key(r.t) and key(r.p) and key(r.who) and key(r.n) and key(r.ref)) then return end
    if a.family=="craft" then r.lo,r.hi,r.add=m.material_before,m.material_after,m.industry_added
    else
        r.peer,r.ps,r.dest=d.other,d.partner,d.destination
        if not (key(r.peer) and key(r.ps) and natural(r.dest)) then return end
        r.route=scalar_copy(m.route,"from to from_region to_region year amount goods")
        r.rel=scalar_copy(m,"attitude_before attitude_after tension_before tension_after")
        if not r.route or not r.rel then return end
    end
    return r
end
local function unpack_paid(v,sid)
    if type(v)~="table" or not(key(sid) and key(v.h) and key(v.t) and key(v.p) and key(v.who)
        and key(v.n) and key(v.ref) and natural(v.s)) then return end
    local m={materials=v.b}
    local family
    if v.k=="craft" then
        family="workshop_retool";m.material_before,m.material_after,m.industry_added=v.lo,v.hi,v.add
    elseif v.k=="pact" and type(v.route)=="table" and type(v.rel)=="table" then
        family="partnership";m.route=scalar_copy(v.route,"from to from_region to_region year amount goods")
        local rel=scalar_copy(v.rel,"attitude_before attitude_after tension_before tension_after")
        if not (rel and m.route) then return end
        for k,x in pairs(rel) do m[k]=x end
    else return end
    m.house_work={version=House.VERSION,house=v.h,person=v.who,name=v.n,project=v.p,stage=v.s,
        remaining=(family=="partnership" and 2 or 1)-v.s,town=v.t,society=sid,family=v.k}
    local e={id=v.i,year=v.y,region_id=v.r,source="strategy",kind="strategic_work",society_id=sid,ref=v.ref,
        data={id=v.p,family=family,stage="strategic_work",actor=sid,town=v.t,other=v.peer,
            destination=v.dest,partner=v.ps,completed=v.s,measure=m},compact_evidence=true}
    return House.evidence(e) and e or nil
end
local function group(w,sid)
    local h=w.chronicle
    if h.figure_evidence==nil then h.figure_evidence={v=1,societies={}} end
    local a=state(w); if not a then return end
    local g=a.societies[sid]
    if g==nil then
        local n=0;for _ in pairs(a.societies) do n=n+1 end
        if n>=M.MAX_SOCIETIES then return end
        g={epochs={},paid={}};a.societies[sid]=g
    end
    return type(g)=="table" and type(g.epochs)=="table" and type(g.paid)=="table" and g or nil
end
local function remember(w,e)
    if not (w.civilization.founding_families_version==1 and key(e.society_id)
        and natural(e.id) and natural(e.year) and e.year<=w.meta.year and e.id==w.chronicle.sequence-M.WINDOW) then return end
    local slot=epoch_slot(w,e)
    local work,paid
    if not slot then
        work=House.evidence(e)
        if not work or not owner(w,e,work) then return end
        paid=pack(e,work)
        if not (paid and unpack_paid(paid,e.society_id)) then return end
    end
    -- Conflicting IDs must not become an apparently unique record after the window moves.
    for i=2,#w.chronicle.entries do if w.chronicle.entries[i].id==e.id then return end end
    local g=group(w,e.society_id);if not g then return end
    if slot then
        -- First native timestamp of each of the four civic tiers plus
        -- the one industrial transition actually used by the wardrobe.
        if g.epochs[slot]==nil then g.epochs[slot]={e.id,e.year,e.detail} end
        return
    end
    local q=g.paid
    if #q>M.MAX_PAID then return end
    for _,v in ipairs(q) do if type(v)~="table" or v.i==e.id or v.ref==e.ref then return end end
    q[#q+1]=paid
    if #q>M.MAX_PAID then
        local first={}
        for i,v in ipairs(q) do
            if first[v.k] then table.remove(q,i);break end
            first[v.k]=true
        end
    end
end
function M.append(w,e)
    local h=w.chronicle
    local rows=h.entries
    if #rows==M.WINDOW then remember(w,rows[1]) end
    rows[#rows+1]=e
    if #rows>M.WINDOW then table.remove(rows,1) end
end
-- Current chapters always remain authoritative. Never reinsert a short
-- archived fact in pagination, the turn clock, map links, or project logs.
function M.reader(w,sid,want_period,want_paid)
    local h=w.chronicle
    local rows=h.entries
    local a=state(w);local g=a and a.societies[sid]
    local first=rows[1] and rows[1].id
    local saved={}
    if type(g)=="table" and natural(first) then
        if want_period and type(g.epochs)=="table" then for i=1,M.ERA_SLOTS do
            local v=g.epochs[i]
            if type(v)=="table" and natural(v[1]) and v[1]<first and natural(v[2]) and key(v[3]) then
                saved[#saved+1]={id=v[1],year=v[2],detail=v[3],source="civilization",
                    kind=i==5 and "era_transition" or "technology",region_id=0,society_id=sid,compact_evidence=true}
            end
        end end
        if want_paid and type(g.paid)=="table" then for i=1,math.min(#g.paid,M.MAX_PAID) do
            local v=g.paid[i]
            if type(v)=="table" and natural(v.i) and v.i<first then
                local e=unpack_paid(v,sid);if e then saved[#saved+1]=e end
            end
        end end
    end
    local i=0
    return function()
        i=i+1
        if i<=#saved then return saved[i] end
        return rows[i-#saved]
    end
end
return M
