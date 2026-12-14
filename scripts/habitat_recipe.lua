-- EON owns climate policy; the painter owns projection and drawing.
-- Switch material, growth and erosion through a recipe, not an image per biome.
local M={}
local function unit(x) return math.max(0,math.min(1,x)) end
local families={
    temperate_forest="forest", boreal_forest="boreal", desert="desert",
    savanna="open", tundra="treeless_cold", alpine="treeless_cold",
}
function M.supports(biome) return families[biome]~=nil end
function M.land(biome,temperature,moisture,elevation,biomass)
    local f=families[biome] or "forest"
    temperature=temperature or .55
    local open,arid,boreal=f=="open",f=="desert",f=="boreal"
    local treeless=f=="treeless_cold"
    return {
        family=f, boreal=boreal or treeless, treeless=treeless, arid=arid, open=open,
        frost=(boreal or treeless) and unit((.47-temperature)*3.1+elevation*.29) or 0,
        runoff=not arid and moisture>=(open and .59 or .50),
        heat=(arid or open) and unit((temperature-.32)*1.6) or 0,
        dryness=unit((.46-moisture)*2.1),
        salt=arid and unit((.30-moisture)*3.1) or 0,
        growth=unit(biomass*(.32+.92*moisture)),
        geology={
            oxide=unit((temperature-.35)*1.55+(1-moisture)*.38),
            patina=unit(biomass*moisture*1.6),
            cool=unit((.59-temperature)*1.19+elevation*.15),
        },
        openness=open and (.53+unit((.48-moisture)*1.2)*.38) or 0,
    }
end
return M
