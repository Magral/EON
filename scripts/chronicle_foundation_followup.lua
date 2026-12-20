-- The archived founding stays an old receipt. These are current observations
-- of the same living town, not a reconstruction, an estimate of yield, or
-- evidence about a successor in the same sector.
local Founding=require "scripts.civic_founding"
local Materials=require "scripts.settlement_materials_view"
local M={}
local function positive(n) return type(n)=="number" and n>0 and n<math.huge end
function M.read(w,record)
    if type(record)~="table" or not positive(record.event_id) or not positive(record.year) then return end
    local h=w.chronicle
    if not (h and h.entries and w.meta.year>record.year) then return end
    local entry
    for _,v in ipairs(h.entries) do
        if v.id==record.event_id then
            if entry then return end
            entry=v
        end
    end
    if not (entry and entry.year==record.year and entry.region_id==record.region_id) then return end
    local receipt=Founding.read(entry)
    if not (receipt and receipt.rule_id=="settlement_expansion") then return end
    local place=w.planet.map.regions[receipt.event.other_region]
    if not (place and place.id==record.region_id) then return end
    local c,id,owner=w.civilization,receipt.event.other,receipt.society_id
    local town,society
    for _,v in ipairs(c.settlements) do
        if v.id==id or (v.region_id==place.id and positive(v.population)) then
            if town or v.id~=id or v.civilization_id~=owner or v.region_id~=place.id
                or not positive(v.population) then return end
            town=v
        end
    end
    for _,v in ipairs(c.societies) do
        if v.id==owner then
            if society or v.extinct or not positive(v.population) then return end
            society=v
        end
    end
    if not (town and society) then return end
    local balance=Materials.read(w,place,town,society)
    if not balance then return end
    local annual=balance.mined:match("^Добыто за ") and balance.mined.." усл. ед." or balance.mined
    return {founded=record.year,current=w.meta.year,region=place.id,town=id,
        title=("ТОТ ЖЕ ПОСЁЛОК · СЕЙЧАС %d Г."):format(w.meta.year),
        line=("Жителей: %.0f · %s"):format(town.population,annual)}
end
return M
