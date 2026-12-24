-- Pure decoding of recorded biome transitions, independent of presentation and simulation.
local M={}
local biome_by_name={
    ["океан"]="ocean", ["тундра"]="tundra", ["хвойный лес"]="boreal_forest",
    ["умеренный лес"]="temperate_forest", ["влажный лес"]="rainforest", ["луга"]="grassland",
    ["саванна"]="savanna", ["пустыня"]="desert", ["болотистые земли"]="wetland",
    ["горные области"]="alpine"
}
function M.biomes(event)
    if event.source~="biome" or type(event.region_id)~="number" or event.region_id%1~=0
        or event.region_id<1 or type(event.detail)~="string" then return end
    local from,to=event.detail:match("^(.-) → (.-)$")
    return biome_by_name[from],biome_by_name[to]
end
return M
