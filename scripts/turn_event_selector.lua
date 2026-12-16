-- Presentation only. Call with candidates already accepted by the phase and
-- captured from ONE committed simulation boundary. Without this provenance,
-- held/old records are always separate. IDs remain in their native journal.
local M={MAX_RELATED=8}
local function exact(s) return type(s)=="string" and s~="" end
local function optional(e)
    -- Explicit actions/outcomes must never be swallowed as background.
    return e.source=="civilization" and exact(e.society_id) and not e.decision and not e.explicit_outcome
end
local function same_fate(head,other)
    if not optional(other) or head.year~=other.year or head.society_id~=other.society_id then return false end
    if head.kind=="collapse" and other.kind=="abandoned" then
        -- A shared recorded lifecycle result, not merely two events in a year.
        return exact(head.detail) and head.detail==other.detail and head.detail~="legacy"
    end
    if head.kind=="revival" and other.kind=="founding" then
        return exact(head.predecessor_id) and type(head.region_id)=="number"
            and head.region_id>0 and other.region_id==head.region_id
    end
    return false
end

function M.packets(entries,tick,committed_year,observed)
    local owner={}
    if committed_year~=nil then
        for _,h in ipairs(entries) do
            if optional(h) and h.year==committed_year and (h.kind=="collapse" or h.kind=="revival")
                and not owner[h.id] then
                local packet={id=h.id,tick=tick,related={}}
                for _,e in ipairs(entries) do
                    if #packet.related>=M.MAX_RELATED then break end
                    if not owner[e.id] and same_fate(h,e) then
                        owner[e.id]=packet
                        packet.related[#packet.related+1]=e.id
                    end
                end
                if #packet.related>0 then owner[h.id]=packet end
            end
        end
    end
    if committed_year and observed then
        local batches={}
        for _,e in ipairs(entries) do
            local p=observed[e.id]
            if p and p.group_key and not owner[e.id] and e.year==committed_year then
                local b=batches[p.group_key]
                if not b or #b.packet.related>=M.MAX_RELATED then
                    b={packet={id=e.id,tick=tick,related={}},towns={},regions={}}
                    batches[p.group_key]=b
                elseif not b.towns[p.subject_key] and not b.regions[p.region_id] then
                    owner[b.packet.id],owner[e.id]=b.packet,b.packet
                    b.packet.related[#b.packet.related+1]=e.id
                end
                b.towns[p.subject_key]=true
                b.regions[p.region_id]=true
            end
        end
    end
    return M.partition(entries,owner,function() return true end,tick)
end

-- Shared stable packing, driven by source-specific eligibility and meaning.
-- A related record can move into its primary packet, never vanish from its
-- own journal. Unrelated admitted entries preserve the original source order.
function M.partition(entries,owner,include,tick)
    local out,emitted={},{}
    for _,e in ipairs(entries) do
        local packet=owner[e.id]
        if not packet then
            if include(e) then out[#out+1]={id=e.id,tick=tick} end
        elseif not emitted[packet.id] then
            out[#out+1]=packet
            emitted[packet.id]=true
        end
    end
    return out
end
return M
