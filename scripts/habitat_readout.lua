-- EON's climate fields are relative indexes, not physical measurements.
-- These bands are presentation only: no conversion to degrees, relative
-- humidity, irradiance, mass, or a change to any simulation threshold.
local M={}
local labels={
    heat={"прохладно","умеренно","жарко"},
    moisture={"сухо","умеренно","влажно"},
    fertility={"низкое","среднее","высокое"},
    biomass={"мало","умеренно","много"},
    disturbance={"слабое","умеренное","сильное"},
    light={"слабый","средний","сильный"}
}
function M.level(field,value)
    local words=labels[field]
    if not words or type(value)~="number" or value~=value or value==math.huge or value==-math.huge then
        return "—"
    end
    -- Generated relative light is ordinarily .65–.90, unlike the 0–1 habitat
    -- fields. Use bands that separate worlds within that design range.
    local low,high=1/3,2/3
    if field=="light" then low,high=.72,.84 end
    return words[value<low and 1 or value<high and 2 or 3]
end
return M
