-- K2 preflight helper. Time is an integer tick; all intervals are half-open.
-- Keep it off the gameplay path until it has actual generated corridor data.
local M = {}

local function tick(n)
    return type(n) == "number" and n >= 0 and n < math.huge and n == math.floor(n)
end

local function covers(windows, first, last)
    for t = first, last - 1 do
        local known = false
        for _, w in ipairs(windows or {}) do
            if tick(w.first) and tick(w.last) and t >= w.first and t < w.last then
                if w.open ~= true then return false end
                known = true
            end
        end
        if not known then return false end
    end
    return true
end

local function walk(nodes, edges, source, start, deadline, accept)
    local buckets = {[start] = {{node=source,t=start}}}
    local seen = {[start] = {[source]=true}}
    local function add(from, id, t, action)
        if t > deadline or not covers(nodes[id], t, t+1) then return end
        seen[t] = seen[t] or {}
        if seen[t][id] then return end
        seen[t][id] = true
        buckets[t] = buckets[t] or {}
        table.insert(buckets[t], {node=id,t=t,from=from,action=action})
    end
    if not covers(nodes[source],start,start+1) then return nil end
    for t = start, deadline do
        for _, step in ipairs(buckets[t] or {}) do
            if accept(step) then return step end
            add(step,step.node,t+1,"wait")
            for _, edge in ipairs(edges[step.node] or {}) do
                local arrival = tick(edge.duration) and edge.duration > 0 and t+edge.duration
                if arrival and nodes[edge.to] and arrival<=deadline and covers(edge.windows,t,arrival) then
                    add(step,edge.to,arrival,"move")
                end
            end
        end
    end
end

local function trace(step)
    local route={}
    while step do
        table.insert(route,1,{node=step.node,t=step.t,action=step.action})
        step=step.from
    end
    return route
end

function M.prove(nodes, edges, site, shelter, start, low_start, low_end, deadline)
    if site==shelter or not nodes[site] or not nodes[shelter] or
       not tick(start) or not tick(low_start) or not tick(low_end) or not tick(deadline) or
       start>=low_start or low_start>=low_end or low_end>deadline or deadline-start>512 then
        return nil,"invalid_schedule"
    end
    local out=walk(nodes,edges,site,start,low_start,function(s)
        return s.node==shelter and covers(nodes[shelter],s.t,low_end+1)
    end)
    if not out then return nil,"no_safe_shelter_window" end
    local back=walk(nodes,edges,shelter,low_end,deadline,function(s) return s.node==site end)
    if not back then return nil,"no_safe_return_window" end
    return {outbound=trace(out),shelter_until=low_end,inbound=trace(back)}
end

return M
