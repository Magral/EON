-- A page about the place, not a reconstruction of residents at a later date.
-- Both receipts are already in the ordinary archive. Today's biome, stocks,
-- residents and policies say nothing about either of these historical pages.
local Origin=require "scripts.society_origin"
local Rules=require "scripts.situation_rule_catalog"
local View=require "scripts.chronicle_view"
local M={}
local subject={
    temperate_forest={title="На месте лугов",line="Знакомый край не исчез: со временем на месте его открытых лугов появился лес."},
    boreal_forest={title="На месте лугов",line="Во второй сцене на той же земле уже хвойный лес."},
    rainforest={title="На месте лугов",line="Во второй сцене на той же земле уже влажный лес."},
    desert={title="Там, где были луга",line="Там, где знакомая местность открывалась лугами, летопись теперь отмечает пустыню."}
}
local function natural(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function beginning(e,from)
    if e.kind=="founding" and not e.predecessor_id then
        local f=Origin.read(e)
        if f and f.biome==from then
            return "ПОЯВЛЕНИЕ ОБЩЕСТВА","Первое поселение общества основали среди лугов."
        end
    elseif e.kind=="settlement" and e.detail=="expansion" then
        local proof=Rules.observation(e)
        if proof and proof.rule_id=="settlement_expansion" and proof.site.biome==from then
            return "ОСНОВАНИЕ ПОСЁЛКА",("Сюда переселились %d жителей, когда вокруг были луга."):format(proof.after.founded.population)
        end
    end
end
local function interval(n)
    local last=n%10
    return n..(n%100>=11 and n%100<=14 and " лет" or last==1 and " год" or last>=2 and last<=4 and " года" or " лет")
end

function M.read(w,e)
    local from,to
    if type(e)=="table" then from,to=View.biomes(e) end
    local next_land=from=="grassland" and subject[to]
    local map=w and w.planet and w.planet.map
    local clock=w and w.meta and w.meta.year
    local archive=w and w.chronicle and w.chronicle.entries
    if not (next_land and type(e)=="table" and e.source=="biome" and e.kind=="biome" and natural(e.id)
        and natural(e.year) and natural(clock) and e.year<=clock and natural(e.region_id)
        and map and map.regions and map.regions[e.region_id] and map.regions[e.region_id].id==e.region_id
        and type(archive)=="table") then return end
    local active,anchor,last_change,conflict=nil,nil,0,0
    for _,row in ipairs(archive) do
        if type(row)=="table" then
            if row.id==e.id then
                if active or row~=e then return end
                active=true
            elseif row.region_id==e.region_id and natural(row.year) and row.year<=e.year then
                if row.source=="biome" and row.kind=="biome" then
                    last_change=math.max(last_change,row.year)
                elseif row.source=="civilization" then
                    if row.kind=="founding" or row.kind=="settlement" then
                        if row.year==e.year then return end
                        if not anchor or row.year>anchor.year then anchor=row;conflict=0
                        elseif row.year==anchor.year then conflict=row.year end
                    elseif row.kind=="abandoned" then
                        last_change=math.max(last_change,row.year)
                    end
                end
            end
        end
    end
    if not (active and anchor and anchor.year>last_change and conflict==0
        and natural(anchor.id) and anchor.id<e.id) then return end
    local label,text=beginning(anchor,from)
    if not label then return end
    for _,row in ipairs(archive) do
        if type(row)=="table" and row~=anchor and row.id==anchor.id then return end
    end
    local gap=e.year-anchor.year
    if gap<=5 then
        local change=to=="desert" and "у этой знакомой открытой земли в летописи уже другое имя: пустыня."
            or "знакомый открытый край в летописи уже стал лесным."
        -- No new landmark, survival or cause is asserted in the newer page.
        text=text.." Прошло всего "..interval(gap)..", и "..change
    else
        text=text.." "..next_land.line
    end
    return {anchor=anchor,label=label,title=next_land.title,body=text}
end

return M
