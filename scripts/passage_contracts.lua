-- Narrow rights between two actual neighbouring settlements, not a global treaty.
local Projects=require "scripts.strategic_projects"
local Ready=require "scripts.research_readiness"
local M={MODEL="eon:passage-contract-v1"}
local TERMS={
    materials={title="Приоритет материалов",action="Заказать материалы",term=3,price=.12},
    schools={title="Открытые школы",action="Отправить исследователей",term=3,price=.08,host_price=.04}
}
local FIELDS={"energy","engineering","biology","information"}
local function n(x) return type(x)=="number" and x==x and math.abs(x)<math.huge and x or 0 end
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function store(w)
    local c=w and w.civilization
    local p=c and c.politics and c.politics.passage_contracts
    if type(p)=="table" and p.model==M.MODEL and p.version==1
        and type(p.active)=="table" and type(p.used)=="table" and type(p.journal)=="table" then return p end
end
local function edge(a,b) return a<b and a.."|"..b or b.."|"..a end
local function pair(w,r)
    local c,map=w.civilization,w.planet.map
    local a,b,guest,host
    for _,t in ipairs(c.settlements) do
        if n(t.population)>0 and not t.k2_local then
            if t.id==r.town and t.region_id==r.region and t.civilization_id==r.actor then a=t end
            if t.id==r.other and t.region_id==r.destination and t.civilization_id==r.partner then b=t end
        end
    end
    if not a or not b or a==b or r.actor==r.partner then return end
    local ra,rb=map.regions[a.region_id],map.regions[b.region_id]
    if not ra or not rb or ra.id~=a.region_id or rb.id~=b.region_id or ra==rb then return end
    local adjacent=false
    for _,id in ipairs(ra.neighbors or {}) do if id==rb.id then adjacent=true;break end end
    if not adjacent then return end
    for _,v in ipairs(c.societies) do
        if not v.extinct and n(v.population)>0 then
            if v.id==r.actor then guest=v end
            if v.id==r.partner then host=v end
        end
    end
    local rel=c.politics.relations[edge(r.actor,r.partner)]
    if not guest or not host or not rel or not ((rel.a_id==r.actor and rel.b_id==r.partner)
        or (rel.a_id==r.partner and rel.b_id==r.actor)) then return end
    return a,b,guest,host,rel
end
local function credential(e)
    local x=e.data
    local p=x and x.measure and x.measure.last and x.measure.last.route
    if e.kind~="strategic_finished" or not x or x.family~="partnership"
        or not x.town or not x.other or x.town==x.other or not x.actor or not x.partner or not x.id
        or n(x.completed)<2 or not p or n(p.amount)<=0 then return end
    local a,b=e.region_id,x.destination
    if not ((p.from==x.town and p.from_region==a and p.to==x.other and p.to_region==b)
        or (p.from==x.other and p.from_region==b and p.to==x.town and p.to_region==a)) then return end
    return {project=x.id,town=x.town,region=a,other=x.other,destination=b,actor=x.actor,partner=x.partner}
end
local function consent(rel)
    if rel.treaty=="war" then return "war" end
    if n(rel.attitude)<.25 then return "no_consent" end
    if n(rel.tension)>=.75 then return "border_tension" end
end
local function field_known(b,av,bv,f)
    return b.science and n(b.science.institute)>0 and n(av.technology and av.technology.literacy)>=.12
        and bv.science and bv.science.discoveries[f] and av.science and not av.science.discoveries[f]
end
local function cargo(a,b,av)
    local amount=math.min(.30,n(b.materials)-1.8,.85-n(a.materials))
    if amount>1e-8 and n(av.treasury)>=TERMS.materials.price then return amount end
    if n(b.materials)-1.8<=1e-8 then return nil,"supplier_stock" end
    if .85-n(a.materials)<=1e-8 then return nil,"buyer_stock" end
    return nil,"buyer_treasury"
end
local function visit(a,b,av,bv,field)
    local q=TERMS.schools
    if not field_known(b,av,bv,field) then return false,"school_field" end
    if field=="energy" then
        -- Guests practise on their grid; only the teaching site needs a university.
        local grid=Ready.measured_grid(av)
        if not grid then return false,"guest_energy_grid" end
        if not Ready.institution(field,b.science,grid) then return false,"host_energy_university" end
    end
    if n(a.materials)<q.price then return false,"guest_stock" end
    if n(b.materials)<q.host_price then return false,"host_stock" end
    return true
end
-- Current conditions, not a forecast of the next simulation year.
local function current_work(q,a,b,av,bv)
    if q.kind=="materials" then
        local amount,reason=cargo(a,b,av)
        return amount~=nil,reason,amount
    end
    return visit(a,b,av,bv,q.field)
end
local function offers(w,region,journal)
    if not Projects.enabled(w) then return {} end
    local s=store(w)
    local out,seen={},{}
    for i=#journal,1,-1 do
        local e=journal[i]
        local r=e.region_id==region and credential(e)
        if r and e.year<=w.meta.year and w.meta.year-e.year<=6 then
            local k=edge(r.town,r.other)
            if not seen[k] and (not s or (not s.active[k] and not s.used[r.project])) then
                local a,b,av,bv,rel=pair(w,r)
                if a then
                    seen[k]=true
                    local function add(kind,f)
                        local q=copy(r)
                        q.kind,q.field,q.edge,q.title,q.years=kind,f,k,TERMS[kind].title,TERMS[kind].term
                        q.key="sign/"..r.project.."/"..kind..(f and "/"..f or "")
                        q.consent=consent(rel)
                        q.price,q.host_price=TERMS[kind].price,TERMS[kind].host_price
                        q.work_possible,q.work_reason,q.current_amount=current_work(q,a,b,av,bv)
                        out[#out+1]=q
                    end
                    add("materials")
                    for _,f in ipairs(FIELDS) do if field_known(b,av,bv,f) then add("schools",f) end end
                end
            end
        end
    end
    return out
end
function M.offers(w,region)
    return offers(w,region,Projects.journal(w))
end
local function record(w,s,p,kind,measure)
    local row={year=w.meta.year,kind=kind,civilization_id=p.actor,region_id=p.region,
        ref=p.id.."/"..kind.."/"..w.meta.year,detail=p.title,data={
            id=p.id,mode=p.kind,phase=kind,project=p.project,town=p.town,actor=p.actor,other=p.other,
            destination=p.destination,partner=p.partner,field=p.field,measure=copy(measure)}}
    s.journal[#s.journal+1]=row
    if #s.journal>96 then table.remove(s.journal,1) end
    return copy(row)
end
function M.journal(w)
    local s=store(w)
    return s and copy(s.journal) or {}
end
local function live(w,p,year)
    if year>p.expires then return nil,"expired" end
    local a,b,av,bv,rel=pair(w,p)
    if not a then return nil,"lost_endpoint" end
    if rel.treaty=="war" then return nil,"war" end
    if n(rel.attitude)<=-.55 then return nil,"hostility" end
    return a,b,av,bv,rel
end
function M.sign(w,q)
    local p=w.civilization.politics
    local s=store(w)
    if not s and p.passage_contracts~=nil then return end
    local a,b,av,bv,rel=pair(w,q)
    if not a then return end
    if not s then
        s={version=1,model=M.MODEL,active={},used={},journal={}}
        p.passage_contracts=s
    end
    if s.active[q.edge] or s.used[q.project] then return end
    local why=consent(rel)
    local r=copy(q);r.stamp=nil
    r.work_possible,r.work_reason,r.current_amount=nil,nil,nil
    r.id="passage/"..q.project
    if why then
        for _,previous in ipairs(s.journal) do
            if previous.data.id==r.id and previous.kind=="passage_refused" and previous.year==w.meta.year then return end
        end
        return record(w,s,r,"passage_refused",{reason=why})
    end
    r.expires=w.meta.year+TERMS[q.kind].term
    s.active[q.edge]=r
    s.used[q.project]=w.meta.year
    return record(w,s,r,"passage_signed",{until_year=r.expires})
end
-- Map-facing rights are stationary markers with exact endpoints, never cargo.
function M.rights(w)
    local s=Projects.enabled(w) and store(w)
    local out={}
    if s then
        for _,p in pairs(s.active) do
            if live(w,p,w.meta.year+1) then
                out[#out+1]={id=p.id,mode=p.kind,from=p.destination,to=p.region,
                    source=p.other,recipient=p.town,until_year=p.expires,planned=p.plan and p.plan.year}
            end
        end
        table.sort(out,function(a,b)return a.id<b.id end)
    end
    return out
end
function M.actions(w,region)
    local s=Projects.enabled(w) and store(w)
    if not s then return {} end
    local out={}
    for _,p in pairs(s.active) do
        if p.region==region then
            local a,b,av,bv=live(w,p,w.meta.year+1)
            if a then
                local q=copy(p)
                q.command,q.key="use","use/"..p.id
                q.title=TERMS[p.kind].action
                q.work_possible,q.work_reason,q.amount=current_work(q,a,b,av,bv)
                q.available=not p.plan and q.work_possible
                out[#out+1]=q
            end
            local close=copy(p);close.command,close.key,close.title,close.available="close","close/"..p.id,"Расторгнуть договор",true
            out[#out+1]=close
        end
    end
    table.sort(out,function(a,b)return a.key<b.key end)
    return out
end
-- This is discovery only: use the same local alternatives as the sheet,
-- without cloning the whole project journal or stamping each region.
function M.plan_regions(w,candidates,out)
    if not Projects.enabled(w) then return end
    local journal
    for region in pairs(candidates) do
        if not out[region] then
            for _,q in ipairs(M.actions(w,region)) do
                if q.command=="use" and q.available==true then out[region]=true;break end
            end
        end
        if not out[region] then
            journal=journal or Projects.journal(w)
            for _,q in ipairs(offers(w,region,journal)) do
                if not q.consent then out[region]=true;break end
            end
        end
    end
end
function M.commit(w,q)
    local s=store(w)
    local p=s and s.active[q.edge]
    if not p or p.id~=q.id or not q.available then return end
    if q.command=="close" then
        s.active[q.edge]=nil
        return record(w,s,p,"passage_ended",{reason="cancelled"})
    elseif q.command=="use" and not p.plan then
        p.plan={year=w.meta.year+1,amount=q.amount}
        return record(w,s,p,"passage_planned",{year=p.plan.year,amount=q.amount,price=p.price})
    end
end
local function ordered(s)
    local keys={}
    for k in pairs(s.active) do keys[#keys+1]=k end
    table.sort(keys)
    return keys
end
-- A paid contract order is in addition to ordinary transfers, not a replacement.
function M.procure(w,year,post)
    local s=Projects.enabled(w) and store(w)
    if not s then return end
    for _,k in ipairs(ordered(s)) do
        local p=s.active[k]
        if p.kind=="materials" and p.plan and p.plan.year==year then
            local a,b,av,bv,rel=live(w,p,year)
            local amount=a and cargo(a,b,av)
            if amount then
                amount=math.min(amount,p.plan.amount)
                local fee=TERMS.materials.price
                local delivery=post(b,a,amount,rel,p.id)
                av.treasury=av.treasury-fee
                bv.treasury=n(bv.treasury)+fee
                record(w,s,p,"passage_traded",{price=fee,amount=amount,posting=delivery})
                p.plan=nil
            end
        end
    end
end
-- The existing science stage decides discoveries from measured contributions.
function M.teach(w,society,field,room,year,ordinary_school_gain)
    local s=Projects.enabled(w) and store(w)
    local gained=0
    if not s or room<=0 then return gained end
    for _,k in ipairs(ordered(s)) do
        local p=s.active[k]
        if p.kind=="schools" and p.actor==society.id and p.field==field and p.plan and p.plan.year==year then
            local a,b,av,bv=live(w,p,year)
            if a and av==society and visit(a,b,av,bv,field) then
                local work=math.min(room-gained,ordinary_school_gain*n(b.science.institute))
                if work>0 then
                    local q=TERMS.schools
                    a.materials=a.materials-q.price;b.materials=b.materials-q.host_price
                    gained=gained+work
                    record(w,s,p,"passage_trained",{guest_paid=q.price,host_paid=q.host_price,work=work,field=field})
                    p.plan=nil
                end
            end
        end
    end
    return gained
end
function M.finish(w,year)
    local s=Projects.enabled(w) and store(w)
    if not s then return end
    for _,k in ipairs(ordered(s)) do
        local p=s.active[k]
        local a,why=live(w,p,year+1)
        if p.plan and p.plan.year<=year then
            record(w,s,p,"passage_unused",{reason=a and "conditions_changed" or why})
            p.plan=nil
        end
        if not a then
            record(w,s,p,"passage_ended",{reason=why})
            s.active[k]=nil
        end
    end
    for id,year_used in pairs(s.used) do
        if year-year_used>6 then s.used[id]=nil end
    end
end
return M
