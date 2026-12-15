-- Only a projection of the retained history. Raw records still drive prose,
-- references and observation tools. Never invent causal weight from headcount.
local M={}
local lasting={abandoned=true,collapse=true,fragmentation=true}
local access={open_passage=true,close_passage=true,negotiate=true,treaty_change=true}
local function first(seen,key)
    if seen[key] then return false end
    seen[key]=true
    return true
end
local function site(c)
    return tostring(c.actor).."/"..tostring(c.region)
end

function M.select(book)
    local selected,contacts,pressures={},{},{}
    for _,c in ipairs(book.chapters) do
        local kind,b,a=c.action,c.before or {},c.after or {}
        local place=site(c)
        local featured
        if c.decision and c.decision~="observe" or c.continuity then
            featured=true
        elseif kind=="settlement" then
            featured=b.present==false and (a.population or 0)>0
        elseif lasting[kind] then
            featured=true
        elseif (kind=="resettle" or kind=="receive") and (c.moved or 0)>0 then
            featured=c.other and c.other_region and c.other_region~=c.region
        elseif (c.delivered or 0)>0 and c.other and c.other_region then
            local route=table.concat({place,c.other,c.other_region,c.via or "-"},"/")
            local first_delivery=first(contacts,route)
            local gain=type(b.food)=="number" and type(a.food)=="number" and a.food>b.food
            -- A new supplier/route or goods exchanged can be a story. A copy
            -- of a recorded delivery is not. Keep a delivery that actually
            -- changed the recipient's condition in its own before/after record.
            featured=first_delivery or gain and (b.hunger==true and a.hunger==false
                or b.low==true and a.low==false)
        elseif kind=="shortfall" and a.hunger==true and b.hunger==false
            or kind=="recovery" and a.hunger==false and b.hunger==true then
            -- Common annual swings do not need a full page every time.
            -- A shortage with empty stores is distinct from a short ration;
            -- a recovery without a reserve is distinct from restocking.
            local state=a.food==0 and "empty" or a.low==true and "scant" or "reserve"
            featured=first(pressures,place.."/"..kind.."/"..state)
        elseif kind=="isolation" and b.hunger==true and a.hunger==true then
            featured=first(pressures,place.."/isolation")
        elseif access[kind] and c.other and c.other_region then
            featured=true
        elseif kind=="habitat_change" and b.biome and a.biome and b.biome~=a.biome then
            -- The recorder attaches these environmental changes to active
            -- settlements, not to the unrelated biosphere migration log.
            featured=true
        end
        if featured then selected[c]=true end
    end
    return selected
end

-- An optional field notebook, not another linear epoch. Open with one
-- or two illustrated observations from different roles, then selected facts.
function M.notes(lines)
    local result,by_source={},{}
    for _,line in ipairs(lines) do by_source[line.source]=line end
    for _,source in ipairs{"field","institution","origin","biome","diet","trait"} do
        local line=by_source[source]
        if line then
            local sample={}
            if source=="field" then
                local roles={}
                for _,c in ipairs(line.pages) do
                    local role=c.portrait and c.portrait.role
                    if c.land and role and not roles[role] then
                        sample[#sample+1]=c
                        roles[role]=true
                        if #sample==2 then break end
                    end
                end
            end
            if source=="institution" then
                -- Keep the verified school with the featured university.
                local last=line.pages[#line.pages]
                local evidence=last and last.observation.institution
                if evidence and evidence.school then
                    for _,c in ipairs(line.pages) do
                        if c.id==evidence.school.id then sample[1]=c break end
                    end
                end
                if last then sample[#sample+1]=last end
            end
            if #sample==0 then sample[1]=line.pages[#line.pages] end
            if #sample>0 then
                result[#result+1]={label=line.label,source=source,pages=sample,region=sample[1].region}
            end
        end
    end
    return result
end

return M
