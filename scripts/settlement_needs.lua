-- Prospective observations of ordinary annual intake. Trade delivered after
-- consumption is a recorded response, never a cause inferred from chronology.
local M={MODEL="eon:settlement-needs-v1",STATE_KEY="need_aftermath",MAX_HISTORY=32,MAX_TOWNS=64}
local SLOT=M.STATE_KEY
local function finite(x) return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function natural(x) return finite(x) and x>=1 and x%1==0 end
local function id(x) return type(x)=="string" and #x>0 end
local function near(a,b) return finite(a) and finite(b) and math.abs(a-b)<1e-9 end
local function copy(v)
    if type(v)~="table" then return v end
    local out={} for k,x in pairs(v) do out[k]=copy(x) end
    return out
end
local function state(w)
    local h=w.chronicle and w.chronicle[SLOT]
    if type(h)=="table" and h.model==M.MODEL and h.version==1
        and type(h.towns)=="table" and type(h.entries)=="table"
        and #h.entries<=M.MAX_HISTORY and (h.year==0 or natural(h.year)) then return h end
end
function M.enable(w)
    local h=w.chronicle
    if not (h and not h[SLOT] and not h.book and w.meta.year==0
        and w.planet.climate.season_index==1) then return end
    h[SLOT]={model=M.MODEL,version=1,year=0,towns={},entries={}}
    return true
end
local function measured(x,e,hungry)
    return type(x)=="table" and x.actor==e.actor and x.society==e.society and x.region==e.region
        and natural(x.year) and finite(x.demand) and x.demand>0 and finite(x.intake)
        and x.intake>=0 and x.intake<=x.demand and x.hungry==hungry and (x.intake<x.demand)==hungry
end
local function response_valid(r,e,family)
    if type(r)~="table" or (r.authorization~="selected" and r.authorization~="delegated")
        or not (natural(r.year) and r.year>=e.first_shortfall.year and r.year<=e.last_shortfall.year)
        or not (id(r.quote_id) and id(r.other) and r.other~=e.actor and id(r.other_society)
            and natural(r.other_region) and r.other_region~=e.region) then return end
    local digest,year,region=r.quote_id:match("^eon:normal%-situation%-turn%-v1:([a-f0-9]+):(%d+):(%d+)$")
    if not (digest and #digest==8 and tonumber(year)==r.year and tonumber(region)==e.region) then return end
    if family=="delivery" then return r.action=="aid" and finite(r.food_received) and r.food_received>0
        and near(r.food_debited,r.food_received) and r.chronicle_id==nil end
    if family=="movement" then return (r.action=="resettle" or r.action=="receive") and natural(r.people_moved)
        and r.people_moved>=2 and natural(r.chronicle_id) and r.other_society==e.society
        and finite(r.materials_debited) and r.materials_debited>0 end
end
local function sample_record(x)
    return {actor=x.actor,society=x.society,region=x.region,year=x.year,
        demand=x.demand,intake=x.intake,hungry=x.hungry}
end
local function same_sample(a,b)
    return a.year==b.year and a.demand==b.demand and a.intake==b.intake and a.hungry==b.hungry
end
local function responses_record(responses,e)
    local out={}
    if type(responses)~="table" then return out end
    -- Inspect the two supported receipt types, not arbitrary saved keys.
    for _,family in ipairs({"delivery","movement"}) do
        local r=responses[family]
        if response_valid(r,e,family) then
            local clean={year=r.year,quote_id=r.quote_id,action=r.action,authorization=r.authorization,
                other=r.other,other_region=r.other_region,other_society=r.other_society}
            if family=="delivery" then clean.food_debited,clean.food_received=r.food_debited,r.food_received
            else clean.chronicle_id,clean.people_moved,clean.materials_debited=r.chronicle_id,r.people_moved,r.materials_debited end
            out[family]=clean
        end
    end
    return out
end
local function evidence(e,max_year)
    if not (type(e)=="table" and e.model==M.MODEL and e.version==1 and e.family=="food_access"
        and id(e.actor) and id(e.society) and natural(e.region) and natural(e.year) and e.year<=max_year
        and measured(e.first_shortfall,e,true) and measured(e.sustained_shortfall,e,true)
        and e.sustained_shortfall.year==e.first_shortfall.year+1
        and (e.kind=="sustained_shortfall" or e.kind=="confirmed_recovery")
        and e.id==table.concat({e.kind,e.society,e.actor,e.region,e.first_shortfall.year},":")) then return end
    local out={model=M.MODEL,version=1,family=e.family,kind=e.kind,year=e.year,id=e.id,
        actor=e.actor,society=e.society,region=e.region,first_shortfall=sample_record(e.first_shortfall),
        sustained_shortfall=sample_record(e.sustained_shortfall)}
    if e.kind=="sustained_shortfall" then
        return e.year==e.sustained_shortfall.year and out or nil
    end
    if not (measured(e.last_shortfall,e,true) and e.last_shortfall.year>=e.sustained_shortfall.year
        and measured(e.first_full,e,false) and e.first_full.year==e.last_shortfall.year+1
        and measured(e.confirmed_full,e,false) and e.confirmed_full.year==e.first_full.year+1
        and e.year==e.confirmed_full.year) then return end
    out.last_shortfall,out.first_full,out.confirmed_full=sample_record(e.last_shortfall),
        sample_record(e.first_full),sample_record(e.confirmed_full)
    out.responses=responses_record(e.responses,out)
    return out
end
function M.history(w)
    local h=state(w)
    local out,seen={},{}
    if h then
        for _,entry in ipairs(h.entries) do
            local observed=evidence(entry,w.meta.year)
            if observed and not seen[observed.id] then
                out[#out+1]=observed
                seen[observed.id]=true
            end
        end
    end
    return out
end

-- A saved active episode is optional input, not a precondition of advancing
-- the world. Carry only a coherent sequence of exact measured years for this
-- town/owner/site. Bad chronology resets this one episode; a bad response
-- can be removed independently of sound measurements or other towns.
local function active(t,identity,previous)
    if type(t)~="table" then return end
    local first,sustained,low,full,last=t.first,t.sustained,t.last_shortfall,t.first_full,t.last
    if not (type(last)=="table" and type(last.hungry)=="boolean" and measured(last,identity,last.hungry)
        and last.year==previous and measured(first,identity,true) and measured(low,identity,true)
        and first.year<=low.year and low.year<=last.year) then return end
    if sustained~=nil then
        if not (measured(sustained,identity,true) and sustained.year==first.year+1 and sustained.year<=low.year
            and (sustained.year~=low.year or same_sample(sustained,low))) then return end
    elseif not (last.hungry and same_sample(first,low) and same_sample(first,last)) then return end
    if last.hungry then
        if full~=nil or not same_sample(last,low) then return end
    elseif not (sustained and measured(full,identity,false) and full.year==low.year+1 and same_sample(last,full)) then return end
    return {first=sample_record(first),sustained=sustained and sample_record(sustained),
        first_full=full and sample_record(full),last=sample_record(last),last_shortfall=sample_record(low),
        responses=responses_record(t.responses,{first_shortfall=first,last_shortfall=low,actor=identity.actor,
            region=identity.region,society=identity.society})}
end

function M.sample(w,year)
    local h=state(w)
    if not h or year<=h.year then return end
    local samples={}
    return samples,function(t,demand,intake)
        local a,s,r=t.id,t.civilization_id,t.region_id
        if not (id(a) and id(s) and natural(r)) then return end
        if samples[a]~=nil then samples[a]=false;return end
        if not (finite(demand) and demand>0 and finite(intake) and intake>=0 and intake<=demand) then return end
        samples[a]={actor=a,society=s,region=r,year=year,demand=demand,intake=intake,hungry=intake<demand}
    end
end
local function same(a,b)
    return a and b and a.actor==b.actor and a.society==b.society and a.region==b.region
end
local function append(h,t,kind,year,first_full,confirmed)
    local a=t.first
    local e={model=M.MODEL,version=1,family="food_access",kind=kind,year=year,
        id=table.concat({kind,a.society,a.actor,a.region,a.year},":"),
        actor=a.actor,society=a.society,region=a.region,first_shortfall=copy(a),
        sustained_shortfall=copy(t.sustained)}
    if first_full then
        e.last_shortfall=copy(t.last_shortfall)
        e.first_full,e.confirmed_full=copy(first_full),copy(confirmed)
        e.responses=copy(t.responses)
    end
    local list=h.entries
    list[#list+1]=e
    if #list>M.MAX_HISTORY then table.remove(list,1) end
end
function M.finish(w,year,samples)
    local h=state(w)
    if not (h and samples and year==w.meta.year and year>h.year) then return end
    local live={}
    for _,t in ipairs(w.civilization.settlements) do
        if id(t.id) then
            if live[t.id]~=nil then live[t.id]=false
            elseif not t.k2_local and finite(t.population) and t.population>0 then live[t.id]=t
            else live[t.id]=false end
        end
    end
    local next_towns,total={},0
    for _,site in ipairs(w.civilization.settlements) do
        local now=samples[site.id]
        if now and live[site.id]==site and now.region==site.region_id and now.society==site.civilization_id
            and total<M.MAX_TOWNS then
            local t=active(h.towns[now.actor],now,year-1)
            if now.hungry then
                t=t or {first=now,responses={}}
                if not t.sustained and t.last and t.last.hungry then
                    t.sustained=now
                    append(h,t,"sustained_shortfall",year)
                end
                t.last_shortfall=now
                t.first_full=nil
            elseif t and t.sustained then
                if t.first_full and t.first_full.year==year-1 then
                    append(h,t,"confirmed_recovery",year,t.first_full,now)
                    t=nil
                else t.first_full=now end
            else t=nil end
            if t then
                t.last=now
                next_towns[now.actor]=t
                total=total+1
            end
        end
    end
    h.towns,h.year=next_towns,year
end

-- Only a successfully replayed normal choice supplies these source objects.
-- Save failure discards the entire candidate, including any observation.
function M.response(w,q,command,key,event,archived)
    local h=state(w)
    if not (h and type(q)=="table" and type(q.actions)=="table" and type(event)=="table" and h.year==w.meta.year and event.year==h.year
        and q.year==event.year and q.actor==event.actor and q.region==event.region
        and q.rule_id==nil and event.reason=="hunger" and id(key) and (command==key or command=="delegate")) then return end
    local a,b=event.before,event.after
    if not (type(a)=="table" and type(b)=="table" and a.hunger==true
        and a.id==event.actor and a.region==event.region) then return end
    local identity={actor=a.id,society=a.society,region=a.region}
    local t=active(h.towns[event.actor],identity,h.year)
    if not (t and t.last.hungry and same(identity,{actor=b.id,society=b.society,region=b.region})
        and id(event.other) and natural(event.other_region) and event.other~=event.actor
        and event.other_region~=event.region and finite(event.cost) and event.cost>0) then return end
    local option
    for _,o in ipairs(q.actions) do if o.key==key and o.kind==event.action then option=o;break end end
    if not (option and option.region==event.other_region and near(option.cost,event.cost)) then return end
    local r={year=h.year,quote_id=q.id,action=event.action,authorization=command=="delegate" and "delegated" or "selected",
        other=event.other,other_region=event.other_region}
    local family
    if event.action=="aid" then
        local src,dst=event.source_before,event.source_after
        if not (src and dst and src.id==event.other and dst.id==event.other and src.region==event.other_region
            and dst.region==event.other_region and src.society==dst.society and id(src.society) and option.from==event.other
            and not option.payment and finite(event.delivered) and event.delivered>0 and near(event.cost,event.delivered)
            and near(option.benefit,event.delivered) and finite(src.food) and finite(dst.food)
            and finite(a.food) and finite(b.food) and near(src.food-dst.food,event.cost)
            and near(b.food-a.food,event.delivered)) then return end
        family="delivery"
        r.other_society=src.society
        r.food_debited,r.food_received=event.cost,event.delivered
    elseif event.action=="resettle" or event.action=="receive" then
        local e=archived and archived.event
        if not (e and natural(e.id) and archived.id==q.id and archived.society_id==a.society
            and archived.command==command and e.action==event.action and e.actor==event.actor and e.region==event.region
            and e.other==event.other and e.other_region==event.other_region and e.year==event.year
            and natural(event.moved) and e.moved==event.moved and option.count==event.moved and near(e.cost,event.cost)) then return end
        family="movement"
        r.other_society=a.society
        r.chronicle_id,r.people_moved,r.materials_debited=e.id,event.moved,event.cost
    else return end
    if t.responses[family] then return end
    t.responses[family]=r
    h.towns[event.actor]=t
    return true
end
return M
