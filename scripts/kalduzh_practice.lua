-- Optional elementary cooperative work. Two task groups are simulated,
-- not additional organisms, named people, or a civilization.
local M={}
local BATCH,RATION,SHORE_MINERAL=.003,.002,.006
local METHODS={tidal="braced_shore_cache",subglacial="screened_mats_cache"}
local function role(site) return {region_id=site,phase="idle",work=0,known=false} end
function M.new(kind,site)
    return {version=1,kind=kind,region_id=site,method=METHODS[kind],last_tick=0,
        phase="waiting",groups={role(site),role(site)},spoiled=0}
end

local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
local function number(n) return finite(n) and n>=0 end
local function group(g,site)
    return type(g)=="table" and g.region_id==site and number(g.work) and g.work<=2
        and type(g.known)=="boolean"
end
local function trial(t)
    return type(t)=="table" and type(t.start)=="table" and number(t.control) and number(t.protected)
        and number(t.control_expires) and number(t.protected_expires)
        and t.protected_expires>t.control_expires
end
local function active(p,c)
    return type(p)=="table" and p.version==1 and p.kind==c.kind and p.method==METHODS[c.kind]
        and p.region_id==c.site and type(p.groups)=="table" and group(p.groups[1],c.site)
        and group(p.groups[2],c.site) and number(p.last_tick) and number(p.spoiled)
        and (not p.first_trial or trial(p.first_trial)) and (not p.repeat_trial or trial(p.repeat_trial))
        and (p.phase~="confirmed" or p.repeat_trial~=nil)
end
local function job_receipt(c,lead,p)
    return {year=c.year,season=c.season,tick=c.tick,region_id=c.site,
        lead=lead,partner=3-lead,method=p.method}
end
-- Batch capacity is not population. Two matched lots draw from the exact
-- same local stock. Food used in work has left the food budget; lots alone
-- can remain edible. Coast support uses material; deep screening uses mats.
local function quote(c,lesson)
    if not c.available or not number(c.stock) or not number(c.floor) then return end
    local mineral=(not lesson and c.kind=="tidal") and SHORE_MINERAL or 0
    local effort=lesson and RATION*.5 or (RATION+(c.kind=="subglacial" and .001 or 0))
    local amount=effort+(lesson and 0 or BATCH*2)
    if c.stock-amount<c.floor or not number(c.minerals) or c.minerals<mineral then return end
    return amount,effort,mineral
end
local function pay(c,r,lesson)
    local amount,effort,mineral=quote(c,lesson)
    if not amount then return false end
    r.source_id=c.source_id
    r.food_before=c.stock; r.food_after=c.stock-amount
    r.food_cost=amount; r.work_food=effort
    r.mineral_cost=mineral
    c.debit(amount,mineral)
    return true
end
local function start(p,c,lead)
    if p.groups[lead].work~=0 then return end
    local r=job_receipt(c,lead,p)
    if not pay(c,r) then return end
    local t={start=r,control=BATCH,protected=BATCH,control_expires=c.tick+8,protected_expires=c.tick+12}
    p.groups[lead].phase,p.groups[3-lead].phase="leading","assisting"
    p.groups[lead].work=p.groups[lead].work+1
    return t
end
local function age(p,t,c)
    if not t then return end
    if t.control>0 and c.tick>=t.control_expires then
        p.spoiled=p.spoiled+t.control
        t.control=0
    end
    if t.protected>0 and c.tick>=t.protected_expires then
        p.spoiled=p.spoiled+t.protected
        t.protected=0
    end
    if not t.proof and c.available and t.control==0 and t.protected>0 then
        t.proof=job_receipt(c,t.start.lead,p)
        t.proof.control=t.control
        t.proof.protected=t.protected
        t.proof.gain=t.protected-t.control
        p.groups[t.start.lead].phase,p.groups[t.start.partner].phase="tested","observing"
        return true
    end
end

function M.season(p,c)
    if not active(p,c) or c.tick<=p.last_tick then return end
    if p.phase=="confirmed" and c.tick>=p.repeat_trial.protected_expires
        and p.repeat_trial.protected==0 then return end
    p.last_tick=c.tick
    local initial=age(p,p.first_trial,c)
    local repeated=age(p,p.repeat_trial,c)
    if initial and p.phase=="testing" then
        p.groups[1].known=true
        p.phase="awaiting_lesson"
        return
    elseif repeated and p.phase=="repeating" then
        p.phase="confirmed"
        return
    end
    if p.phase=="waiting" and c.trigger then
        p.first_trial=start(p,c,1)
        if p.first_trial then p.phase="testing" end
    elseif p.phase=="awaiting_lesson" and p.groups[1].known and p.first_trial.proof then
        local lesson=job_receipt(c,1,p)
        if pay(c,lesson,true) then
            lesson.receiver=2
            p.lesson=lesson
            p.groups[2].known=true
            p.groups[1].phase,p.groups[2].phase="taught","trained"
            p.phase="trained"
        end
    elseif p.phase=="trained" and p.groups[2].known and p.lesson and c.trigger then
        p.repeat_trial=start(p,c,2)
        if p.repeat_trial then p.phase="repeating" end
    end
end

return M
