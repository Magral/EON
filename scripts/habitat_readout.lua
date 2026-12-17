-- EON's climate fields are relative indexes, not physical measurements.
-- These bands are presentation only: no conversion to degrees, relative
-- humidity, irradiance, mass, or a change to any simulation threshold.
local M={}
local labels={
    moisture={"сухо","умеренно","влажно"},
    fertility={"низкое","среднее","высокое"},
    biomass={"мало","умеренно","много"},
    disturbance={"слабое","умеренное","сильное"},
    light={"слабый","средний","сильный"}
}
local function finite(value)
    return type(value)=="number" and value==value and math.abs(value)<math.huge
end

-- Compare the completed season with this region's annual model baseline.
-- A tiny equality band avoids presenting insignificant rounding as a trend.
function M.heat_vs_year(temperature,annual,compact)
    if not finite(temperature) or not finite(annual) or temperature<0 or temperature>1 or annual<0 or annual>1 then
        return "нет данных"
    end
    local offset=temperature-annual
    if offset<-.005 then return compact and "ниже годового" or "ниже среднего за год" end
    if offset>.005 then return compact and "выше годового" or "выше среднего за год" end
    return compact and "около годового" or "около среднего за год"
end

-- Latitude rows have different areas on the same spherical macro-map.
-- Return no fraction for a missing/malformed map, never a partial census.
function M.ocean_area_share(map)
    if type(map)~="table" or type(map.regions)~="table" then return end
    local w,h=map.width,map.height
    if not finite(w) or not finite(h) or w<1 or h<1 or w%1~=0 or h%1~=0 or #map.regions~=w*h then return end
    local area=0
    for y=1,h do
        local north=math.pi*(.5-(y-1)/h)
        local south=math.pi*(.5-y/h)
        local cell=(math.sin(north)-math.sin(south))/(2*w)
        for x=1,w do
            local r=map.regions[(y-1)*w+x]
            if type(r)~="table" or r.x~=x or r.y~=y or type(r.biome)~="string" or r.biome=="" then return end
            if r.biome=="ocean" then area=area+cell end
        end
    end
    return math.max(0,math.min(1,area))
end

function M.level(field,value)
    local words=labels[field]
    if not words or not finite(value) then
        return "—"
    end
    -- Generated relative light is ordinarily .65–.90, unlike the 0–1 habitat
    -- fields. Use bands that separate worlds within that design range.
    local low,high=1/3,2/3
    if field=="light" then low,high=.72,.84 end
    return words[value<low and 1 or value<high and 2 or 3]
end
return M
