-- Current scene only: never borrow the modern town for a historical chapter.
-- These are illustrative silhouettes, not an inventory of constructed buildings.
local Art=require "scripts.chronicle_art"
local Homes=require "scripts.settlement_close_art"
local Fauna=require "hybrid.story_fauna"
local Names=require "scripts.species_names"
local M={}
local continuous={temperate_forest=true,boreal_forest=true,rainforest=true,grassland=true,savanna=true}

local function current(rows,row)
    if type(row)~="table" or not row.id then return false end
    local match
    for _,v in ipairs(rows or {}) do
        if v.id==row.id then
            if match or v~=row then return false end
            match=true
        end
    end
    return match
end

function M.profile(world,region,town,society)
    local c=world and world.civilization
    local planet=world and world.planet
    local regions=planet and planet.map and planet.map.regions
    if not c or not regions or type(region)~="table" or not current(c.settlements,town) or not current(c.societies,society)
        or town.civilization_id~=society.id or town.region_id~=region.id
        or regions[region.id]~=region or type(town.population)~="number"
        or not (town.population>0 and town.population<math.huge)
        or type(society.population)~="number" or not (society.population>0)
        or society.extinct then return end
    local p=Art.habitat_profile(world,region)
    if not p then return end
    local era=society.technology and society.technology.era or 0
    p.lots=Homes.story_sites(world.meta.seed,region,era,town.population)
    p.species=planet.biosphere and Names.find(world,society.species_id)
    p.water=p.biome=="ocean" or p.biome=="wetland"
    p.connected_ground=continuous[p.biome]==true
    -- A marine visual vocabulary is not evidence that a natural reef,
    -- a bridge, or rock below the platforms actually exists.
    p.marine=p.biome=="ocean" and (p.ice or 0)<.53
    p.key=((world.meta.seed%65521)*53+region.id*7907)%65521
    p.side=p.key%2==0 and 1 or -1
    return p
end

function M.draw(self,region,town,society,x,y,w,h,ui)
    local p=M.profile(self.world,region,town,society)
    if not p then
        ui.box(self,x,y,w,h,ui.colors.panel_alt)
        ui.text(self,x,y,"НЕТ ДАННЫХ О МЕСТЕ",.38,ui.colors.muted)
        return
    end
    local seed=self.world.meta.seed
    local supported=self.view=="settlement" and p.connected_ground
    if p.biome~="alpine" or not require("scripts.alpine_panorama").draw(self,region,x,y,w,h,ui) then
        local land_ui=ui
        if supported then
            land_ui={box=ui.box,text=ui.text,colors=ui.colors,civic=true,civic_ground=true}
        end
        Art.habitat(self,region,x,y,w,h,land_ui,false)
    end
    local bottom=y-h*.5
    local span=math.min(w*.64,h*1.36)
    local cx=x+p.side*w*.017
    local frozen=(p.ice or 0)>=.53
    local wet=p.marine and 1 or 0
    local poll=math.min(1,math.max(0,region.pollution or 0))
    local cold=frozen or p.biome=="alpine" or p.biome=="tundra"
    if not supported then
        local bed=ui.box(self,cx,bottom+h*.29,span*1.46,h*.456,vmath.vector4(1,1,1,1))
        gui.set_material(bed,"civic_home")
        gui.set(bed,"building",vmath.vector4(p.key%41/41,0,-1,wet))
        gui.set(bed,"pigment",vmath.vector4(.55,.41,.24,poll))
    end
    local nearest
    for row=1,2 do
        for _,q in ipairs(p.lots) do
            if q.row==row then
                local dx=(q.x-48)/96
                local xx=cx+span*dx
                local ground=bottom+h*(.208+(q.base-25)*.0113+.102*dx*dx+.027*math.sin(11*dx+p.key))
                local width=span*q.w*(row==1 and .024 or .030)
                if wet>0 then
                    width=width*(q.id==1 and 1.94 or 1.42)
                    ground=ground+h*(.016*math.sin(18*dx+p.key)-.01)
                end
                local height=math.min(.425*h,span*(q.roof+q.h)*(row==1 and .0072 or .0092))
                local k=((p.key+q.id*47)%113)/113
                if row==2 and (not nearest or math.abs(dx-.12*p.side)<math.abs(nearest.dx-.12*p.side)) then
                    nearest={dx=dx,x=xx,y=ground,w=width}
                end
                local back=row==1 and 1 or 0
                if supported then
                    ui.shadow(self,xx+width*.10,ground+height*.026,width*1.46,height*.24,back==1 and .45 or .58)
                else
                    ui.shadow(self,xx+width*.054,ground+height*.056,width*(wet>0 and 1.05 or 1.38),height*.25,wet>0 and .44 or .64)
                end
                -- Draw the reflection inside the same quad, below its footing.
                local reflection=.40*wet*height
                local n=ui.box(self,xx,ground+(height-reflection)*.5,width,height+reflection,vmath.vector4(1,1,1,1))
                gui.set_material(n,"civic_home")
                gui.set(n,"building",vmath.vector4(k,q.h/(q.h+q.roof),wet,back+(supported and 2 or 0)))
                local pigment
                if cold then pigment=vmath.vector4(.49,.69,.78,poll)
                elseif p.marine then
                    if k<.25 then pigment=vmath.vector4(.50,.62,.47,poll)
                    elseif k>.83 then pigment=vmath.vector4(.51,.43,.27,poll)
                    else pigment=vmath.vector4(.29+.15*k,.59,.63+.10*k,poll) end
                elseif k<.27 then pigment=vmath.vector4(.25,.49,.43,poll)
                else pigment=vmath.vector4(.68+.25*k,.22+.25*k,.08+.08*k,poll) end
                gui.set(n,"pigment",pigment)
            end
        end
    end
    local file,ratio,_,swims=Fauna.shape(p.species,seed)
    if nearest and file and not p.species.extinct and not p.water and not swims then
        local foot=nearest.y-h*.055
        local xx=nearest.x-p.side*nearest.w*.30
        local size=math.min(h*.120,span*.136/ratio)
        ui.shadow(self,xx-size*.08,foot+size*.064,size*ratio*.99,h*.041,.85)
        local node=Fauna.draw(p.species,seed,xx,foot,size,{anchored=true,facing=p.side,shade=.80})
        if node then self.nodes[#self.nodes+1]=node end
    end
    if self.android_probe then
        local key=table.concat({self.view,seed,self.world.meta.year,region.id,town.id,society.id},":")
        if self.civic_paint_probe~=key then
            self.civic_paint_probe=key
            print(("EON CIVIC PAINT %s biome=%s lots=%d species=%s"):format(key,p.biome,#p.lots,tostring(society.species_id)))
        end
    end
end
return M
