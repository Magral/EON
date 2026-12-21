-- Read the recorded opening as a change in a community's means of subsistence.
-- The old founding is a place in the past; gaining a method is not a harvest.
local Origin=require "scripts.society_origin"
local civic=require "scripts.civic_technology_rules"
local M={}
local profiles={
    [civic.subsistence.aquatic.technology]="aquatic",
    [civic.subsistence.pastoral.technology]="pastoral"
}
local places={ocean="в океане",wetland="среди болот",grassland="в степи",savanna="в саванне"}
local function valid(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
function M.read(w,e)
    if type(e)~="table" or e.kind~="technology" or e.source~="civilization" or e.region_id~=0 then return end
    local profile=profiles[e.detail]
    if not profile or not valid(e.year) or not valid(e.id) or type(e.society_id)~="string" or e.society_id==""
        or not (w and w.meta and valid(w.meta.year) and e.year<=w.meta.year and w.chronicle and w.chronicle.entries) then return end
    local current,origin
    for _,p in ipairs(w.chronicle.entries) do
        if p.id==e.id then
            if current or p~=e then return end
            current=true
        elseif p.source=="civilization" and p.kind=="founding" and p.society_id==e.society_id
            and valid(p.id) and valid(p.year) and p.id<e.id and p.year<e.year then
            if origin then return end
            origin=p
        end
    end
    local f=origin and Origin.read(origin)
    if not current or not f or f.subsistence~=profile or not places[f.biome] then return end
    local where=places[f.biome]
    if profile=="aquatic" then
        return ("Первое поселение возникло %s в %d-м году. Теперь на фильтрационных угодьях ту же порцию пищи можно было получить, забирая из воды меньше живого корма."):format(where,f.year)
    end
    return ("В %d-м году община обосновалась %s. Сезонные маршруты позволяли менять пастбища по времени года. На сухих землях это помогало бы собрать больше корма, а когда еды хватало — больше оставить про запас."):format(f.year,where)
end
return M
