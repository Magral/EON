-- Historical evidence of an ordinary founding, copied from the committed
-- settlement, never reconstructed from today's population or climate.
local M={}
local profiles=require("scripts.civic_technology_rules").subsistence
local places={
    ocean="в океане",tundra="в тундре",boreal_forest="в хвойном лесу",
    temperate_forest="в лесу умеренного пояса",rainforest="во влажном лесу",
    grassland="в степи",savanna="в саванне",desert="в пустыне",
    wetland="среди болот",alpine="в высокогорье"
}
local subsistence={
    general="",
    aquatic=" Корм община добывала в воде.",
    pastoral=" Хозяйство общины опиралось на смену мест выпаса."
}
local function natural(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function id(s) return type(s)=="string" and s~="" end
local function check(e,r)
    if type(e)~="table" or e.kind~="founding" or
        (e.source~=nil and e.source~="civilization") or type(r)~="table" or r.version~=1
        or not natural(r.year) or not natural(r.region_id) or not id(r.society_id)
        or r.year~=e.year or r.region_id~=e.region_id or r.society_id~=(e.society_id or e.civilization_id)
        or not natural(r.headcount) or r.headcount<20 or r.headcount>60
        or not places[r.biome] or subsistence[r.subsistence]==nil or not id(r.species_id)
        or (profiles[r.subsistence].biomes and not profiles[r.subsistence].biomes[r.biome]) then return end
    return {version=1,year=r.year,region_id=r.region_id,society_id=r.society_id,species_id=r.species_id,
        headcount=r.headcount,biome=r.biome,subsistence=r.subsistence}
end
function M.capture(event,settlement,society,biome)
    if event.detail~=society.species_id or settlement.civilization_id~=society.id
        or settlement.region_id~=event.region_id then return end
    return check(event,{version=1,year=event.year,region_id=settlement.region_id,society_id=society.id,
        headcount=settlement.population,biome=biome,subsistence=society.subsistence,species_id=society.species_id})
end
function M.normalize(event,snapshot) return check(event,snapshot) end
function M.read(event)
    return type(event)=="table" and check(event,event.society_origin) or nil
end
local function resident(n)
    if n%100>=11 and n%100<=14 then return "жителей" end
    local last=n%10
    return last==1 and "житель" or (last>=2 and last<=4) and "жителя" or "жителей"
end
function M.body(event,name)
    local f=M.read(event)
    if not f then return end
    local label=name and name(f.species_id)
    return ("Первое поселение этого общества возникло %s. В день основания в нём было %d %s.%s%s"):
        format(places[f.biome],f.headcount,resident(f.headcount),
            subsistence[f.subsistence],label and " Вид: "..label.."." or "")
end
return M
