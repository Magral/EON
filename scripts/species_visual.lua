-- Project-specific adapter from EON lineages to the shared visual-core portrait API.
local M = {}

function M.root_lineage(species)
    species = species or {}
    local lineage = tostring(species.lineage_id or species.parent_lineage_id or species.id or "organism")
    return lineage:match("^([^/]+)") or lineage
end

function M.portrait_source(species)
    species = species or {}
    return {
        id = M.root_lineage(species),
        role = species.role,
        habitats = species.habitats or {},
        traits = species.traits or {}
    }
end

return M
