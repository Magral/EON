-- Current full-screen alpine illustration, not a reconstruction of terrain.
local Map=require "scripts.planet_map"
local M={}
local function number(x)
    return type(x)=="number" and x==x and x>=0 and x<=1
end
local function unit(x) return math.max(0,math.min(1,x)) end

-- Relief is the gradient of actual neighboring region heights, not a local
-- camera slope. Upper neighbors and moisture select a sheltered art family;
-- neither one implies that a particular ridge, direction or watershed exists.
local function ridge_shape(map,r,e,m)
    local rise,cover,count=0,0,0
    local seen={}
    for _,id in ipairs(r.neighbors or {}) do
        local n=map.regions[id]
        if id~=r.id and not seen[id] and n and n.id==id and number(n.elevation) then
            seen[id]=true
            count=count+1
            rise=rise+math.abs(e-n.elevation)
            if n.elevation>=e-.075 then cover=cover+1 end
        end
    end
    if count<2 then return "summit" end
    local grade=rise/count
    local sheltered=m*.76+(cover/count)*.24>=.57
    -- A broad saddle belongs only to a high, moderately sloped open profile.
    -- Near boundaries the decision is still deterministic, not a random roll.
    local shape=e>=.86 and grade>=.035 and grade<=.16 and not sheltered and "saddle" or "summit"
    return shape,grade,sheltered
end

function M.profile(world,region)
    local map=world.planet.map
    local id=region and region.id
    if type(id)~="number" or id<1 or id%1~=0 or region.biome~="alpine" then return end
    local r=map.regions[id]
    if not r or r.id~=id or r.biome~="alpine" then return end
    local kind,impact=Map.landscape_impact(r)
    -- Only a recorded drought has a compatible painted ground material.
    -- Keep the original route for other recognized disturbance bands.
    if impact>0 and (kind~="drought" or not number(r.disturbance)) then return end
    local e=r.elevation
    local t=r.climate_mean_temperature or r.temperature
    local m=r.climate_mean_moisture or r.moisture
    if not (number(e) and number(t) and number(m)) then return end
    local frost=unit((.47-t)*2.9+e*.29)
    local key=((world.meta.seed%65521)*53+id*7907+math.floor(e*31)*83)%65521
    -- These are compositions, not reported directions on the planet.
    -- Moist sheltered sites and dry open sites get distinct silhouettes.
    local ridge,grade,terrain_sheltered=ridge_shape(map,r,e,m)
    return {id=id,key=key,sheltered=m>=.60,elevation=e,frost=frost,wet=m,
        ridge=ridge,grade=grade,terrain_sheltered=terrain_sheltered,drought_band=impact,
        relief=unit(.34+e*.24+math.abs(m-.55)*.76+(key%37)/110),
        rocky=frost<.42}
end

local ratios={alpine_ridge=1000/284,alpine_saddle=1000/219,alpine_shelf=660/260,slate=330/134,a_stones=330/106}
local textures={alpine_ridge="alpine_kit",alpine_saddle="alpine_kit",alpine_shelf="alpine_kit",slate="species_bank",a_stones="species_bank"}
function M.draw(self,region,x,y,w,h,ui)
    local p=M.profile(self.world,region)
    if not p then return false end
    local sun=p.sheltered and .71 or .28
    local function mat(mode)
        local node=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
        gui.set_material(node,"alpine_backdrop")
        gui.set(node,"alpine_view",vmath.vector4((p.key%179)/23,sun,w/h,mode))
        gui.set(node,"alpine_land",vmath.vector4(p.elevation,p.frost,p.wet,p.relief))
        gui.set(node,"alpine_impact",vmath.vector4(mode==1 and p.drought_band/8 or 0,0,0,0))
    end
    local function sprite(name,u,base,span,light,alpha,flip)
        -- Keep the outline and source proportions, on the same shaded plane.
        local width=math.min(w*span,w*(1-2*math.abs(u))-.5)
        local height=width/ratios[name]
        local node=ui.box(self,x+u*w,y+(base-.5)*h+height*.5,width,height,
            vmath.vector4(light,light,light,alpha or 1))
        gui.set_texture(node,textures[name])
        gui.play_flipbook(node,name)
        if flip then gui.set_scale(node,vmath.vector3(-1,1,1)) end
    end
    mat(0)
    local drift=(p.key%31)/190-.080
    local low=p.rocky and "slate" or "alpine_shelf"
    local stones=p.rocky and "slate" or "a_stones"
    if not p.rocky and p.ridge=="saddle" then
        -- The broad silhouette reads across the valley, unlike the pointed
        -- motif on the other shoulder. The original source is still used.
        sprite("alpine_saddle",-.122+drift*.28,.257,.584+p.relief*.058,.92,1,p.sheltered)
    elseif not p.rocky then
        local u=p.sheltered and .13+drift*.36 or -.22+drift*.24
        local span=p.sheltered and .58-p.wet*.046 or .44+p.relief*.044
        sprite("alpine_ridge",u,p.sheltered and .24 or .26,span,.88,1,p.sheltered)
    end
    mat(1)
    local function contact(u,base,span)
        local shadowH=h*math.min(.085,base*1.98)
        local node=ui.box(self,x+u*w,y+(base-.50)*h,span*w,shadowH,vmath.vector4(1,1,1,1))
        gui.set_material(node,"alpine_backdrop")
        gui.set(node,"alpine_view",vmath.vector4(0,sun,1,2))
    end
    if p.sheltered then
        local u=-.297+drift*.19
        contact(u,.028,.34)
        sprite(low,u,.006,.31,.94,1,true)
        contact(.35,.061,.17)
        sprite(stones,.35,.051,.172,.84,.99,true)
    else
        local u=.284+drift*.17
        contact(u,.034,.36)
        sprite(low,u,.005,.35,.99,1,false)
        contact(-.34,.046,.16)
        sprite(stones,-.34,.03,.158,.82,1,false)
    end
    if self.android_probe then
        local key=p.id.."/"..self.world.meta.year.."/"..p.drought_band
        if key~=self.alpine_panorama_probe then
            self.alpine_panorama_probe=key
            print(("EON ALPINE PAINTED region=%d frost=%.3f wet=%.3f relief=%.3f set=%s composition=%s ridge=%s grade=%s water=none drought_band=%d"):
                format(p.id,p.frost,p.wet,p.relief,p.rocky and "scree" or "ridge+shelf",
                    p.sheltered and "lee" or "open",p.rocky and "none" or p.ridge,
                    p.grade and ("%.3f"):format(p.grade) or "unknown",p.drought_band))
        end
    end
    return true
end
return M
