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

-- Biosphere abundance is a model quantity, unlike the inhabitants of a settlement.
function M.model_population(value)
    if not finite(value) or value<0 then return "нет данных" end
    return (value>0 and value<1 and "<1" or string.format("%.0f",value)).." усл. ед."
end

-- A pinned species can have a trace population below the discovery cutoff.
-- Do not turn a nonzero model estimate into "not present" or bare "+0.0".
function M.species_population(value)
    if not finite(value) or value<0 then return "Нет данных о численности",false end
    if value==0 then return "В регионе не отмечен",false end
    return "В регионе: "..M.model_population(value),true
end

function M.species_migration(incoming,outgoing)
    if not finite(incoming) or not finite(outgoing) or incoming<0 or outgoing<0 then return end
    if incoming==0 and outgoing==0 then return end
    local function amount(value)
        if value>0 and value<.1 then return "<0,1" end
        return (string.format("%.1f",value):gsub("%.",","):gsub(",0$",""))
    end
    if outgoing==0 then return "Прибыло: "..amount(incoming) end
    if incoming==0 then return "Ушло: "..amount(outgoing) end
    return "Прибыло "..amount(incoming).." · ушло "..amount(outgoing)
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
