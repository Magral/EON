-- Civic lifecycle evidence, not a population graph or a scene invented
-- from the current state. "Rebuilding" is the beginning, not completion.
local M={}
local stable="устойчивое снабжение и стабильность"
local causes={
    ["голод"]="пищи не хватало",
    ["разрушение среды"]="среда вокруг поселений была нарушена",
    ["загрязнение"]="поселения жили в загрязнённой среде",
    ["энергетический кризис"]="продолжался энергетический кризис",
    ["социальная нестабильность"]="общество теряло устойчивость",
    ["сокращение населения"]="число жителей сократилось",
}
local function natural(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function occurrence(h,e)
    if type(e)~="table" or e.source~="lifecycle" or e.region_id~=0 or not natural(e.id)
        or not natural(e.year) or type(e.society_id)~="string" or e.society_id=="" then return end
    local entry
    for _,x in ipairs(h.entries) do
        if type(x)=="table" and x.id==e.id then
            if entry or x~=e then return end
            entry=x
        end
    end
    if not entry then return end
    local native
    for _,x in ipairs(h.lifecycle_events) do
        if type(x)=="table" and x.year==e.year and x.kind==e.kind and x.civilization_id==e.society_id then
            if native or x.detail~=e.detail then return end
            native=x
        end
    end
    return native
end
local lifecycle={decline=true,formation=true,rebuilding=true,flourishing=true,collapse_record=true}
local function prior_decline(h,e)
    local prior
    for _,x in ipairs(h.entries) do
        if type(x)=="table" and x.source=="lifecycle" and x.society_id==e.society_id and lifecycle[x.kind]
            and natural(x.year) and natural(x.id) and x.id<e.id and x.year<=e.year
            and (not prior or x.id>prior.id) then prior=x end
    end
    if not prior or prior.kind~="decline" or prior.year>e.year-5 or not occurrence(h,prior)
        or type(prior.detail)~="string" then return end
    local ordered,seen,keys={},{},{}
    for key in prior.detail:gmatch("[^,]+") do
        key=key:gsub("^%s+",""):gsub("%s+$","")
        if not causes[key] or seen[key] then return end
        ordered[#ordered+1]=causes[key];seen[key]=true;keys[#keys+1]=key
    end
    if #ordered==0 or table.concat(keys,", ")~=prior.detail then return end
    return prior,ordered[1],#ordered
end
function M.read(w,e)
    local h=w and w.chronicle
    if not (type(h)=="table" and type(h.entries)=="table" and type(h.lifecycle_events)=="table"
        and type(e)=="table" and e.kind=="rebuilding" and e.detail==stable and w.meta
        and natural(w.meta.year) and natural(e.year) and e.year<=w.meta.year and occurrence(h,e)) then return end
    local prior,why,count=prior_decline(h,e)
    local opening=""
    if prior then
        local line=count==1 and "В %d-м летопись отметила упадок: %s. "
            or "В %d-м общество переживало упадок. Одна из отмеченных причин: %s. "
        opening=line:format(prior.year,why)
    end
    return {title="Началось восстановление",previous=prior,
        body=opening..("К %d-му году общество пять лет подряд сохраняло устойчивость, а снабжение держалось. Тогда началось восстановление."):format(e.year)}
end
function M.subject(w,e)
    local recorded=e.subject_name
    if type(recorded)~="string" or recorded=="" then return e.title end
    -- Use the same names as other archive text, but never replace a different
    -- archived name with today's. This is display normalization, not renaming.
    for _,v in ipairs(w.civilization.societies or {}) do
        if v.id==e.society_id and v.name==recorded then
            return require("scripts.species_names").society(w,v) or recorded
        end
    end
    return recorded
end
return M
