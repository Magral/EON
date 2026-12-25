-- Exploratory calendar for K2. Ticks and travel budgets are design inputs, not v6 physics.
local E = require "scripts.eon"
local Model = require "scripts.kalduzh_homeworld_scenario"
local Screen = require "scripts.kalduzh_homeworld_screen"
local Access = require "scripts.kalduzh_homeworld_access"
local DarkMats = require "scripts.kalduzh_dark_mats"
local M = {}
local LOW, RETURN, LAST = 3, 6, 9
local strength = {[0]=0,.25,.5,1,1,1,.5,.25,0,0}

local function positive(facts, name)
    for _, f in ipairs(facts or {}) do if f.key==name then return f.value==true end end
    return false
end

local function add(dst,t)
    dst[#dst+1]={first=t,last=t+1,open=true}
end

local function map_for(regions)
    local by_id={}
    for _,r in ipairs(regions) do by_id[r.id]=r end
    return by_id
end

local function adjacency(a,b)
    for _,id in ipairs(a.neighbors) do if id==b.id then return true end end
    return false
end

-- A shelter can be usable for the journey yet fail outside that window.
-- A candidate needs both sites to pass every tick, including the endpoints.
-- This projection neither seeds a colony nor changes the selected route.
local function potential_site(id,work,source)
    local windows=work[id]
    for t=0,LAST do
        local w=windows[t+1]
        if not w or not w.open or w.first~=t or w.last~=t+1 then return nil end
    end
    local supply=DarkMats.initial_supply(id,source[id])
    if supply and supply.can_start then return supply end
end

function M.inspect_map(seed, map, override)
    local by_id=map_for(map.regions)
    local profile=override or Model.profile(seed)
    local out={}
    for _,kind in ipairs({"tidal","subglacial"}) do
        local live, work, refuge, edges, source={},{},{},{},{}
        for _,r in ipairs(map.regions) do live[r.id]={};work[r.id]={};refuge[r.id]={};edges[r.id]={} end
        for t=0,LAST do
            local k=strength[t]
            local raw=Model.project(map,profile,{id="test:tick:"..t,
                surface_delta=.045-.1*k,exchange_scale=.91+.15*k})
            for _,r in ipairs(raw) do
                local facts=r[kind]
                if facts then
                    local id=r.region_id
                    if t==0 and kind=="subglacial" then source[id]=r.dark_source end
                    local habitat=positive(facts,"liquid") and positive(facts,"chemistry") and
                        (kind~="subglacial" or positive(facts,"ice_overhead"))
                    if habitat then
                        live[id][t]=true
                        if positive(facts,"refuge") then add(refuge[id],t) end
                    end
                end
            end
            for _,r in ipairs(Screen.kalduzh(raw)) do
                if r[kind].state=="pass" then add(work[r.region_id],t) end
            end
        end
        for _,a in ipairs(map.regions) do
            for _,id in ipairs(a.neighbors) do
                local b=by_id[id]
                local rise=math.abs(a.elevation-b.elevation)
                if adjacency(b,a) and rise<=.18 then
                    local windows={}
                    for t=0,LAST do if live[a.id][t] and live[id][t] then add(windows,t) end end
                    if #windows>0 then edges[a.id][#edges[a.id]+1]={to=id,duration=rise>.065 and 2 or 1,windows=windows} end
                end
            end
            table.sort(edges[a.id],function(x,y) return x.to<y.to end)
        end
        -- Work and refuge have different criteria. A non-working intermediate site
        -- is safe to wait only if it is a modeled shelter, not just wet transit.
        local function search()
            for _,a in ipairs(map.regions) do
                if work[a.id][1] and work[a.id][1].first==0 and #edges[a.id]>0 then
                    for _,b in ipairs(map.regions) do
                        if a.id~=b.id and #refuge[b.id]>=RETURN-LOW+1 and #edges[b.id]>0 then
                            local nodes={}
                            for id,safe in pairs(refuge) do nodes[id]=safe end
                            nodes[a.id]=work[a.id]
                            local witness=Access.prove(nodes,edges,a.id,b.id,0,LOW,RETURN,LAST)
                            if witness then
                                return {site=a.id,shelter=b.id,witness=witness,dark_source=source[a.id]}
                            end
                        end
                    end
                end
            end
        end
        local route=search()
        if route and kind=="subglacial" then
            local a=potential_site(route.site,work,source)
            local b=potential_site(route.shelter,work,source)
            if a and b then
                route.dispersal_candidate={first_tick=0,last_tick=LAST,source=a,target=b}
            end
        end
        out[kind]=route
    end
    return out
end

function M.inspect(seed, override)
    return M.inspect_map(seed,E.WorldGen.map_for_seed(seed),override)
end

return M
