-- Book pacing is a projection of already observed settlement facts. The
-- curator's existing chapters remain valid; this layer does not change any
-- story log, choose for the player, or forecast an incident.
local Editor=require "scripts.story_editor"
local Pack=require "scripts.turn_event_selector"
local M={MAX_CONTEXT=12,CONTEXT_TICKS=12,WARNING_YEARS=12}
local foods={aid=true,exchange=true,detour=true,send_food=true}
local need={shortfall=true,recovery=true,isolation=true}

local function same_place(a,b)
    return type(a.actor)=="string" and a.actor~="" and a.actor==b.actor and a.region==b.region
end
local function same_route(a,b)
    return same_place(a,b) and a.other and a.other==b.other and a.other_region==b.other_region and a.via==b.via
end
local function unchanged_need(c)
    local b,z=c.before,c.after
    return b and z and type(b.hunger)=="boolean" and type(b.low)=="boolean"
        and b.hunger==z.hunger and b.low==z.low
end
local function same_state(a,b)
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do
        if type(v)=="table" then
            if not same_state(v,b[k]) then return false end
        elseif v~=b[k] then return false end
    end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

local function no_payment(c)
    return (c.cost==nil or c.cost==0) and (c.delivered==nil or c.delivered==0)
        and (c.moved==nil or c.moved==0) and (c.amount==nil or c.amount==0)
end

-- An unsuccessful search for help can explain an observed first shortage,
-- but is not a second consequence when absolutely nothing changes. Require
-- the original committed batch rather than joining old rows by calendar year.
local function isolation_context(head,detail,committed_year)
    return head.year==committed_year and detail.year==committed_year
        and head.id<detail.id and head.action=="shortfall"
        and type(head.before)=="table" and head.before.hunger==false
        and type(head.after)=="table" and head.after.hunger==true
        and detail.action=="isolation" and detail.reason=="no_feasible_option" and detail.result=="unserved"
        and not detail.other and not detail.other_region and not detail.via and no_payment(detail)
        and same_place(head,detail) and same_state(head.after,detail.before)
        and same_state(detail.before,detail.after)
end

local function producer_loss(c)
    local b,z=c.before,c.after
    return c.action=="habitat_change" and c.reason=="producer_threshold" and c.result=="below_threshold"
        and b and z and type(b.producers)=="number" and type(z.producers)=="number" and b.producers>=3 and z.producers<3
end
local function observed_warning(c)
    return producer_loss(c) or c.action=="shortfall" and c.after and c.after.hunger==true
        or c.action=="close_passage" and c.after and c.after.open==false
end

function M.select(book,cursor,tick,context,forced,committed_year)
    local entries,by_id={},{}
    local active=Editor.select(book)
    local admissions,routines,protected={},{},{}
    local route_seen,warnings={},{}

    for _,c in ipairs(book.chapters) do
        by_id[c.id]=c
        local site=tostring(c.actor).."/"..tostring(c.region)
        local warning_key=site.."/"..tostring(c.after and c.after.biome)
        local previous=warnings[warning_key]
        local lost=producer_loss(c)
        local shows_loss=lost and (not previous or c.year-previous>=M.WARNING_YEARS)
        if shows_loss then warnings[warning_key]=c.year end

        local new_route
        if foods[c.action] and c.other and c.other_region and c.delivered and c.delivered>0 then
            local route=table.concat({site,c.other,c.other_region,c.via or "-"},"/")
            new_route=not route_seen[route]
            route_seen[route]=true
        end
        if c.id>cursor then
            entries[#entries+1]=c
            -- Even explicit "delegate" has a confirmed action in the Book.
            protected[c.id]=c.id==forced or c.decision~=nil
            local routine=new_route==false and unchanged_need(c)
            if protected[c.id] or shows_loss or active[c] and not routine then admissions[c.id]=true end
            if routine and not admissions[c.id] then routines[c.id]=true end
        end
    end

    local carried,seen_context={},{}
    local function remember(id,when)
        local c=by_id[id]
        if c and not seen_context[id] and not admissions[id] and c.decision==nil
            and foods[c.action] and type(when)=="number" and when<=tick and tick-when<=M.CONTEXT_TICKS then
            carried[#carried+1]={id=id,tick=when}
            seen_context[id]=true
        end
    end
    for _,p in ipairs(context or {}) do remember(p.id,p.tick) end
    for _,c in ipairs(entries) do if routines[c.id] then remember(c.id,tick) end end

    local owners,used={},{}
    for _,c in ipairs(entries) do
        if admissions[c.id] and not owners[c.id] then
            local packet={id=c.id,tick=tick,warning=observed_warning(c) and true or nil}
            owners[c.id]=packet
            if need[c.action] or foods[c.action] then
                local links={}
                if committed_year and not protected[c.id] and c.action=="shortfall" then
                    for _,v in ipairs(entries) do
                        if not owners[v.id] and admissions[v.id] and not protected[v.id]
                            and isolation_context(c,v,committed_year) then
                            links[#links+1]=v.id
                            owners[v.id]=packet
                            if #links>=Pack.MAX_RELATED then break end
                        end
                    end
                end
                for _,p in ipairs(carried) do
                    if #links>=Pack.MAX_RELATED then break end
                    local z=by_id[p.id]
                    if not used[z.id] and same_place(c,z) and (need[c.action] or same_route(c,z)) then
                        links[#links+1]=z.id
                        owners[z.id],used[z.id]=packet,true
                        if #links>=Pack.MAX_RELATED then break end
                    end
                end
                if #links>0 then packet.related=links end
            end
        end
    end
    local kept={}
    for i=math.max(1,#carried-M.MAX_CONTEXT+1),#carried do
        local p=carried[i]
        if not used[p.id] then kept[#kept+1]=p end
    end
    return Pack.partition(entries,owners,function(e) return admissions[e.id] end,tick),kept
end
return M
