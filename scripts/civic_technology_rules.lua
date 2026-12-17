-- Shared native prerequisites for civic technologies and factual project quotes.
local M={}
M.list={
    {id="tools",name="Ранние орудия",knowledge=1.5,materials=.3},
    {id="agriculture",name="Земледелие и разведение",knowledge=5,materials=1.2},
    {id="metallurgy",name="Металлургия",knowledge=12,materials=3},
    {id="urbanism",name="Городское хозяйство",knowledge=24,materials=5}
}
M.subsistence = {
    general = {name="Смешанное хозяйство", technology="Земледелие и разведение"},
    kalduzh_subglacial = {name="Подлёдные маты",technology="Защищённое хранение"},
    kalduzh_tidal = {name="Береговые маты",technology="Береговые упоры"},
    aquatic = {name="Водное хозяйство", innovation="managed_filtration", technology="Управляемые фильтрационные угодья",
        biomes={ocean=true, wetland=true}},
    pastoral = {name="Маршрутное хозяйство", innovation="seasonal_ranges", technology="Сезонные маршруты выпаса",
        biomes={grassland=true, savanna=true}}
}

function M.native_outcome(society,tech)
    local profile=M.subsistence[society.subsistence]
    if tech.id=="agriculture" and profile and profile.innovation then return profile.innovation,profile.technology end
    return tech.id,tech.name
end
function M.next(society)
    return M.list[(tonumber(society.tech_level) or 0)+1]
end
function M.annual_knowledge(curiosity,security,population)
    return (.045+.12*curiosity)*security*math.min(3,.5+population/100)
end
return M
