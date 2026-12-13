-- Shared visual climate on the single geography used by both levels.
-- The parent world uses dimensionless indices. Do not present these as temperatures in degrees.
local M={}
local function clamp(t)return math.max(0,math.min(1,t))end
local function ease(t)t=clamp(t);return t*t*(3-2*t)end
function M.temperature(t,y,height,profile)
 local latitude=math.abs(y)
 local edge=ease((latitude-.70)/.30)
 local warm=clamp(.65*(profile.insolation or .775)+.35*(profile.greenhouse_strength or .5))
 return clamp(t-edge*(.29-.105*warm)-math.max(0,height-.15)*.10)
end
function M.aridity(wet,t)
 return clamp((.43-wet)*4+math.max(0,t-.55)*.76)
end
-- Annual mean sea-ice baseline matches the main map's normalized temperature
-- rule; this layer never creates water or changes the region's climate.
function M.cover(h,wet,land_temp,mean_temp,pattern,ridge)
 if h<=0 then
  return clamp((.41-mean_temp)*7.1+(.5-pattern)*.14)
 end
 local moisture=ease((wet-.10)/.22)
 local line=.265+.065*clamp(h*1.1)+(pattern-.50)*.046
 local blanket=ease((line-land_temp)/.17)
 local alpine=clamp((h-.29)*2.60+(ridge-.55)*1.45)*clamp((.54-land_temp)*3)
 return math.max(blanket,alpine)*moisture
end
return M
