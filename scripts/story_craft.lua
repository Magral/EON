-- Story craft is a reader of event evidence, not a simulator of people.
local M={}
local function later(f,p)
    return type(f.year)=="number" and type(p.year)=="number" and p.year<f.year
end
local function best(acts)
    local found
    for _,act in ipairs(acts or {}) do
        if not found or (act.weight or 1)>(found.weight or 1) then found=act end
    end
    return found
end
function M.select(f,history,head)
    local mark,custom,inherit,legacy
    local named=f.continuity
    local m=f.motif
    local inherited=f.legacy
    for _,p in ipairs(history or {}) do
        if p~=f and p.id~=f.id and later(f,p) then
            local old=p.continuity
            if inherited and inherited.detail and inherited.detail.verb and inherited.detail.subject
                and inherited.source==p.id and inherited.id and p.legacy and p.legacy.id==inherited.id
                and named and old and named.id and named.id==old.id and best(p.acts) then
                legacy=p
            end
            if named and old and named.id and named.id==old.id and named.predecessor
                and named.holder~=old.holder and named.predecessor==old.holder
                and old.name and best(p.acts) and (not inherit or p.year>inherit.year) then
                inherit=p
            end
            if m and p.motif and m.id==p.motif.id and m.site==p.motif.site
                and best(p.acts) and (not mark or p.year>mark.year) then
                mark=p
            end
            if m and m.routine and p.motif and p.motif.routine and m.id==p.motif.id
                and m.site==p.motif.site and p.motif.state==m.state and best(p.acts)
                and (not custom or p.year>custom.year) then
                custom=p
            end
        end
    end
    if legacy then
        return {kind="legacy",prior=legacy,recall=best(legacy.acts),detail=inherited.detail,years=f.year-legacy.year}
    end
    if inherit then
        return {kind="succession",prior=inherit,recall=best(inherit.acts),years=f.year-inherit.year}
    end
    if mark and mark.motif.state~=m.state then
        return {kind="return",prior=mark,recall=best(mark.acts),years=f.year-mark.year}
    end
    if custom then return {kind="custom",prior=custom,years=f.year-custom.year} end
    if m and m.detail and m.detail.verb and m.detail.subject then
        return {kind="custom",detail=m.detail}
    end
    if named and named.name and head then return {kind="identity",name=named.name} end
end
return M
