-- Current scene only: never borrow the modern town for a historical chapter.
-- These are illustrative silhouettes, not an inventory of constructed buildings.
local Art=require "scripts.chronicle_art"
local Homes=require "scripts.settlement_close_art"
local ShellArt=require "scripts.civic_shell_art"
local MatureHomes=require "scripts.civic_mature_homes"
local Fauna=require "hybrid.story_fauna"
local Names=require "scripts.species_names"
local Portrait=require "hybrid.figure_portrait"
local M={}
local continuous={temperate_forest=true,boreal_forest=true,rainforest=true,grassland=true,savanna=true}
local resident_depths={{.169,.158,.96},{.122,.205,.86}}

-- Only the currently active founding site from this society's own record.
-- Six registered families at most; no scan of people, species or the Chronicle.
function M.nornik_settlement_ratio(world,region,town,society)
    local c=world.civilization
    if c.founding_families_version~=1 or not region or town.region_id~=region.id
        or town.civilization_id~=society.id or town.population<=0 or society.extinct
        or society.species_id~="burrower" or society.predecessor_id then return end
    local match
    for _,line in ipairs(c.figures and c.figures.lines or {}) do
        if line.society_id==society.id then
            if match then return end
            match=line
        end
    end
    local f=match and match.founding
    if not (type(f)=="table" and match.species_id==society.species_id and f.region_id==region.id
        and f.settlement_id==town.id and type(f.year)=="number" and f.year%1==0 and f.year>0
        and f.year==society.origin_year and f.year<=world.meta.year
        and type(f.event_id)=="number" and f.event_id%1==0 and f.event_id>0
        and type(f.cohort)=="number" and f.cohort>0 and f.cohort<math.huge) then return end
    local file,ratio=Portrait.founding_population_body(match)
    if file=="burrow_upright" then return ratio end
end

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

function M.is_aquatic_filter(id)
    return type(id)=="string" and (id=="filter_feeder" or id:match("^filter_feeder_s%d+$")~=nil)
end

local function year(n)
    return type(n)=="number" and n>=1 and n<math.huge and n%1==0
end

-- A current inhabited native site is not the ecological range or a new
-- colony. Both illustrations use the exact saved family's founding recipe.
local function local_founding(world,region,town,society,species,role)
    local planet=world and world.planet
    local c=world and world.civilization
    local bio=planet and planet.biosphere
    if not (c and c.founding_families_version==1 and region and planet.map
        and planet.map.regions[region.id]==region and current(c.settlements,town) and current(c.societies,society)
        and town.region_id==region.id and town.civilization_id==society.id and type(town.population)=="number"
        and town.population>0 and town.population<math.huge and type(society.population)=="number"
        and society.population>0 and society.population<math.huge and not society.extinct and not society.predecessor_id
        and bio and current(bio.species,species) and species.id==society.species_id
        and species.role==(role or "herbivore") and species.sapient and not species.extinct) then return end
    local id="lineage."..society.id
    local match
    for _,line in ipairs(c.figures and c.figures.lines or {}) do
        if line.society_id==society.id or line.id==id then
            if match or line.id~=id or line.society_id~=society.id then return end
            match=line
        end
    end
    local f=match and match.founding
    if not (type(f)=="table" and not match.untraced and match.species_id==species.id and match.settlement_id==town.id
        and f.version==1 and f.region_id==region.id and f.settlement_id==town.id and f.society_id==society.id
        and year(f.year) and f.year==society.origin_year and f.year<=world.meta.year and year(f.event_id)
        and year(f.cohort) and f.cohort>=20 and f.cohort<=60) then return end
    local body,ratio=Portrait.founding_population_body(match)
    return body,ratio,f.year,match
end

-- The atlas shows the ecological lineage. A settlement panel or panorama
-- needs the neutral body recorded at its own founding, never a named founder,
-- a later costume, or the wild atlas as a proxy for a resident.
local local_plates={
    fern_branch_walker={atlas="figure_fern_branch",source="plant",role="producer",economy="general"},
    filter_a_risen={atlas="figure_filter_risen",source="filter_a",role="herbivore",economy="aquatic"},
    filter_branch_upright={atlas="figure_filter_risen",source="filter_a",role="herbivore",economy="aquatic"},
}
function M.is_nested_fern(s)
    return type(s)=="table" and type(s.id)=="string" and s.id:match("^spore_fern_s%d+_s%d+$")~=nil
end
function M.local_resident_plate(world,region,town,society,species)
    if not species or not society or not region then return end
    local fern=M.is_nested_fern(species)
    if fern then
        if region.biome~="rainforest" and region.biome~="temperate_forest" then return end
    elseif not M.is_aquatic_filter(species.id) or region.biome~="ocean" then return end
    local body,ratio,founded,line=local_founding(world,region,town,society,species,fern and "producer" or "herbivore")
    local plate=local_plates[body]
    if not plate or species.role~=plate.role or society.subsistence~=plate.economy
        or Portrait.founding_likeness(line,line.people[1],founded)~=body then return end
    local shape,_,_,_,plan=Fauna.shape(species,world.meta.seed)
    if plan or shape~=plate.source then return end
    return body,ratio,founded
end
function M.paint_local_plate(self,body,x,y,w,h,box,mirror)
    local plate=local_plates[body]
    if not plate then return end
    local n=box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_texture(n,plate.atlas)
    gui.play_flipbook(n,body)
    if mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end
    return n
end

function M.filter_settlement_ratio(world,region,town,society,species)
    if not (region and region.biome=="ocean" and society and society.subsistence=="aquatic"
        and M.is_aquatic_filter(society.species_id)) then return end
    local body,ratio,year=local_founding(world,region,town,society,species)
    if body=="filter_b_swimming" and require("scripts.planet_map").sea_ice_strength(region)<.53
        and Fauna.shape(species,world.meta.seed)=="filter_b" then return ratio,year end
end

local function grazing_source(s)
    return type(s)=="table" and (s.id=="grazer" or
        s.parent_species_id=="grazer" and s.role=="herbivore" and type(s.id)=="string" and s.id:match("^grazer_s%d+$"))
end

function M.is_grazer_a(species,seed)
    if not grazing_source(species) then return false end
    local file,_,_,_,plan=Fauna.shape(species,seed)
    return file=="grazer_a" and not plan
end

function M.grazer_settlement_ratio(world,region,town,society,species)
    if not (region and continuous[region.biome] and society and society.subsistence=="pastoral"
        and grazing_source(species) and society.species_id==species.id) then return end
    local body,ratio,year=local_founding(world,region,town,society,species)
    if body=="grazer_upright" and M.is_grazer_a(species,world.meta.seed) then return ratio,year end
end

-- The low, broad grazing form is not the long-necked grazer_a. Do not
-- take the root's appearance as proof for a split species or later town.
function M.is_grazer_b(species,seed)
    if not grazing_source(species) then return false end
    local file,_,_,_,plan=Fauna.shape(species,seed)
    return file=="grazer_b" and not plan
end

function M.grazer_hump_settlement_ratio(world,region,town,society,species)
    if not (world and world.meta and region and continuous[region.biome] and society
        and society.subsistence=="pastoral" and grazing_source(species) and society.species_id==species.id
        and M.is_grazer_b(species,world.meta.seed)) then return end
    local body,ratio,year=local_founding(world,region,town,society,species)
    if body=="grazer_hump" then return ratio,year end
end

function M.paint_grazer_hump(self,x,y,w,h,box,mirror,light)
    local tint=light and vmath.vector4(.94,.94,.89,1) or vmath.vector4(1,1,1,1)
    local n=box(self,x,y,w,h,tint)
    gui.set_texture(n,"figure_grazer_hump")
    gui.play_flipbook(n,"grazer_hump")
    if mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end
end

-- Only flat, registered spore-fern lineages with the same source recipe.
-- A split taxon remains independent; a matching ID prefix alone proves no body.
function M.is_flat_fern(species,seed)
    if not (type(species)=="table" and species.role=="producer" and type(species.id)=="string"
        and (species.id=="spore_fern" or species.id:match("^spore_fern_s%d+$"))) then return end
    local file,_,_,_,plan=Fauna.shape(species,seed)
    return file=="plant" and not plan
end

function M.fern_settlement_ratio(world,region,town,society,species)
    if not (world and world.meta and region and (region.biome=="rainforest" or region.biome=="temperate_forest")
        and society and society.subsistence=="general" and M.is_flat_fern(species,world.meta.seed)) then return end
    local body,ratio,year=local_founding(world,region,town,society,species,"producer")
    if body=="plant_mobile_frond" then return ratio,year end
end

function M.paint_fern(self,x,y,w,h,box,mirror,light)
    local tint=light and vmath.vector4(.93,.93,.87,1) or vmath.vector4(1,1,1,1)
    local n=box(self,x,y,w,h,tint)
    gui.set_texture(n,"figure_mobile_frond")
    gui.play_flipbook(n,"plant_mobile_frond")
    if mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end
end

function M.paint_swimmer(self,x,y,w,ratio,box)
    local n=box(self,x,y,w,w/ratio,vmath.vector4(1,1,1,1))
    gui.set_texture(n,"figure_swimming")
    gui.play_flipbook(n,"filter_b_swimming")
    return n
end

function M.paint_grazer(self,x,y,w,h,box,mirror,light)
    local tint=light and vmath.vector4(.87,.91,.92,1) or vmath.vector4(1,1,1,1)
    local n=box(self,x,y,w,h,tint)
    gui.set_texture(n,"figure_grazer_upright")
    gui.play_flipbook(n,"grazer_upright")
    if mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end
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
    -- Same validated site and the same era-sized lots. No racial architecture
    -- inferred from anatomy; these are the existing biome illustration forms.
    p.roof_form=Homes.story_roof_form(region)
    p.species=planet.biosphere and Names.find(world,society.species_id)
    p.water=p.biome=="ocean" or p.biome=="wetland"
    p.connected_ground=continuous[p.biome]==true
    if p.connected_ground and p.species and p.species.id=="burrower" and not p.species.extinct then
        p.nornik_body_ratio=M.nornik_settlement_ratio(world,region,town,society)
    elseif p.connected_ground and M.is_grazer_a(p.species,world.meta.seed) then
        p.grazer_body_ratio=M.grazer_settlement_ratio(world,region,town,society,p.species)
    elseif p.connected_ground and M.is_grazer_b(p.species,world.meta.seed) then
        p.grazer_hump_ratio=M.grazer_hump_settlement_ratio(world,region,town,society,p.species)
    elseif p.connected_ground and M.is_flat_fern(p.species,world.meta.seed) then
        p.fern_body_ratio=M.fern_settlement_ratio(world,region,town,society,p.species)
    end
    if M.is_nested_fern(p.species) and p.connected_ground then
        p.local_plate,p.local_ratio=M.local_resident_plate(world,region,town,society,p.species)
    end
    -- A marine visual vocabulary is not evidence that a natural reef,
    -- a bridge, or rock below the platforms actually exists.
    p.marine=p.biome=="ocean" and (p.ice or 0)<.53
    -- The resident card identifies a body even on ice fringes. The
    -- panorama implies open foreground water, so do not paint a swimmer
    -- on a partly frozen or unmeasured surface.
    local temp=region.climate_mean_temperature or region.temperature
    if p.marine and p.ice==0 and type(temp)=="number" and temp>=0 and temp<=1
        and M.is_aquatic_filter(society.species_id) then
        p.local_plate,p.local_ratio=M.local_resident_plate(world,region,town,society,p.species)
        p.swimmer_ratio=p.local_ratio or M.filter_settlement_ratio(world,region,town,society,p.species)
    end
    p.key,p.side,p.sun=Art.land_light(world.meta.seed,region.id)
    -- Ocean and wetland have separate reflection/light recipes; the special
    -- alpine renderer also uses a different sun. Leave those pictures alone.
    p.house_light=not p.water and p.biome~="alpine" and p.side or 0
    return p
end

-- Picture composition only. Put recognisable examples of the current
-- species on open ground outside the rendered buildings, not on their
-- roofs or at invented workplaces. The near and far plans are not people
-- records and do not stand for a population count.
function M.resident_poses(p,seed,population,left,right,x,w,bottom,h,span)
    if not (p.connected_ground and not p.water and p.species and not p.species.extinct
        and left and right and population>0) then return {} end
    local is_nornik=p.species.id=="burrower"
    local is_grazer=M.is_grazer_a(p.species,seed)
    local branch=M.is_nested_fern(p.species)
    local is_fern=M.is_flat_fern(p.species,seed) or branch
    local is_hump=M.is_grazer_b(p.species,seed)
    local file,ratio,_,swims
    if is_nornik then
        -- The natural quadruped is not a substitute for a pictured settler.
        ratio=p.nornik_body_ratio
        if not ratio then return {} end
        file="burrow_upright"
    elseif is_grazer then
        -- An old or disconnected record must not turn a natural grazer
        -- into a settler by resemblance. This is a population plate, not a person.
        ratio=p.grazer_body_ratio
        if not ratio then return {} end
        file="grazer_upright"
    elseif is_hump then
        ratio=p.grazer_hump_ratio
        if not ratio then return {} end
        file="grazer_hump"
    elseif is_fern then
        if branch then
            if p.local_plate~="fern_branch_walker" then return {} end
            file,ratio=p.local_plate,p.local_ratio
        else
            file,ratio="plant_mobile_frond",p.fern_body_ratio
        end
        if not ratio then return {} end
    else
        file,ratio,_,swims=Fauna.shape(p.species,seed)
    end
    if not file or swims then return {} end
    local plans={}
    for i,depth in ipairs(resident_depths) do
        if i==2 and (is_nornik or is_grazer or is_fern or is_hump or population<3) then break end
        local side=i==1 and p.side or -p.side
        local width=math.min(span*.20,h*(is_fern and .225 or is_hump and .206 or is_grazer and .177 or depth[1])*ratio)
        local xx=(side<0 and left or right)+side*(width*.5+h*.024)
        -- Each plan stays on the painting and away from the decorative
        -- wooded rims on narrow panes.
        if xx-width*.5>=x-w*.36 and xx+width*.5<=x+w*.36 then
            plans[#plans+1]={x=xx,y=bottom+h*depth[2],width=width,height=width/ratio,
                facing=-side,shade=depth[3]}
        end
    end
    return plans,file
end

-- Compose one representative in open water. Conservative bounds include
-- the reflected hulls; no painting overlaps a roof, pier or border. These
-- positions are illustration coordinates, not a location in the world.
function M.swimmer_pose(p,x,bottom,w,h,hulls,hero)
    local ratio=p.swimmer_ratio
    if not (p.marine and p.ice==0 and ratio and #hulls>0 and w>=482 and h>=205) then return end
    local width=math.min(w*.203,h*.54)
    -- Preserve the taller heads/working lobes inside the open-water slot.
    if p.local_plate then width=math.min(width,h*.23*ratio) end
    local function fit(size,offsets)
        local height=size/ratio
        for _,band in ipairs({.134,.179,.095}) do
            for _,offset in ipairs(offsets) do
                local dx=p.side*offset
                local xx,yy=x+w*dx,bottom+h*band
                local l,r,b,t=xx-size*.5,xx+size*.5,yy-height*.5,yy+height*.5
                if b>=bottom+9 and l>=x-w*.5+4 and r<=x+w*.5-4 then
                    local clear=true
                    for _,q in ipairs(hulls) do
                        if l<q.right+5 and r>q.left-5 and b<q.top+4 and t>q.bottom-4 then clear=false;break end
                    end
                    if clear then return {x=xx,y=yy,width=size,height=height,ratio=ratio,mirror=dx>0} end
                end
            end
        end
    end
    local pose=fit(width,{.24,.32,-.24,-.32,.16,-.16})
    if pose or not hero then return pose end
    -- The hero pane is narrower than the full settlement view. Use an
    -- actual clear side margin before scaling a single representative;
    -- never push it across a hull or past the edge of the picture.
    return fit(width,{.39,-.39,.36,-.36})
        or fit(math.min(width,w*.153,h*.195*ratio),{.39,-.39,.36,-.36})
end

local function paint_near_swimmer(self,q,ui,body)
    local n=body and M.paint_local_plate(self,body,q.x,q.y,q.width,q.height,ui.box)
        or M.paint_swimmer(self,q.x,q.y,q.width,q.ratio,ui.box)
    local a=gui.get_screen_position(n)
    gui.set_position(n,vmath.vector3(q.x+q.width,q.y+q.height,0))
    local b=gui.get_screen_position(n)
    gui.set_position(n,vmath.vector3(q.x,q.y,0))
    gui.set_material(n,"civic_swimmer")
    gui.set(n,"swimmer_frame",vmath.vector4(a.x,a.y,b.x-a.x,b.y-a.y))
    if q.mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end
end

function M.paint_nornik(self,x,y,w,h,box,mirror,light)
    local tint=light and vmath.vector4(.87,.91,.92,1) or vmath.vector4(1,1,1,1)
    local n=box(self,x,y,w,h,tint)
    gui.set_texture(n,"story_fauna")
    gui.play_flipbook(n,"burrow_upright")
    if mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end
end

-- Sample the already available, premultiplied Valley foreground at the
-- projected foot of a lot. This is a material colour, not a local land survey.
-- No additional image, terrain generation or simulation RNG is involved.
local function valley_ground(self,valley,x,bottom,w,h,xx,foot,ww,hh)
    local raw=self.civic_valley_cache and self.civic_valley_cache.pixels
    if type(raw)~="string" or #raw~=valley.WIDTH*valley.HEIGHT*4 then return end
    local r,g,b,count=0,0,0,0
    for _,dx in ipairs({-.40,0,.40}) do
        for _,dy in ipairs({-.075,-.025}) do
            local u=(xx+ww*dx-(x-w*.5))/w
            local v=(foot+hh*dy-bottom)/h
            local i,j=math.floor(u*valley.WIDTH),math.floor(v*valley.HEIGHT)
            if i>=0 and i<valley.WIDTH and j>=0 and j<valley.HEIGHT then
                local a,c,d,alpha=raw:byte((j*valley.WIDTH+i)*4+1,(j*valley.WIDTH+i)*4+4)
                if alpha>=245 then r,g,b,count=r+a/alpha,g+c/alpha,b+d/alpha,count+1 end
            end
        end
    end
    if count>=4 then return {r/count,g/count,b/count} end
end

function M.draw(self,region,town,society,x,y,w,h,ui)
    local p=M.profile(self.world,region,town,society)
    if not p then
        ui.box(self,x,y,w,h,ui.colors.panel_alt)
        ui.text(self,x,y,"НЕТ ДАННЫХ О МЕСТЕ",.38,ui.colors.muted)
        return
    end
    local seed=self.world.meta.seed
    -- The Civilization hero is a larger view of the same confirmed site,
    -- not another type of town. Use the already proven local resident art
    -- only; unknown bodies and plant concepts retain their previous fallback.
    local hero_close=ui.civic_hero and self.view=="civilization"
        and w>=482 and h>=205 and (p.nornik_body_ratio or p.grazer_body_ratio
        or p.grazer_hump_ratio or p.swimmer_ratio)
    local close=self.view=="settlement" or hero_close
    local supported=close and p.connected_ground
    local valley=require "scripts.civic_valley"
    local layered=false
    if supported and ui.upload then
        local profile,reason=valley.profile(self.world,region,w/h,p.side,p.sun)
        layered=valley.prepare(self,profile,ui.upload)
        if not profile then
            if self.android_probe and p.biome=="temperate_forest" then
                local key=table.concat({seed,region.id,self.world.meta.year,reason,tostring(w/h)},":")
                if self.civic_valley_skip_probe~=key then
                    self.civic_valley_skip_probe=key
                    print(("EON ANDROID CIVIC VALLEY SKIP seed=%d region=%d year=%d reason=%s aspect=%.4f"):format(
                        seed,region.id,self.world.meta.year,reason,w/h))
                end
            end
            valley.clear(self)
        end
    elseif ui.upload and self.view=="settlement" then valley.clear(self) end
    -- Continue the Pixel settlement's rooted fern vaults in this view.
    -- Use only a verified local mobile-fern recipe and the same rooted
    -- lineage/forest condition as pixel/towns.lua, never the atlas alone.
    local lineage=p.species and (p.species.lineage_id or p.species.id)
    local rooted_home=supported and p.fern_body_ratio~=nil and not p.water
        and p.species.role=="producer" and lineage and lineage:match("^[^/]+")=="spore_fern"
        and (p.biome=="rainforest" or p.biome=="temperate_forest")
    local water_close=close and p.swimmer_ratio~=nil
    local hulls=water_close and {} or nil
    local mature_homes=close and not ui.compact_preview and not ui.sites_only
        and MatureHomes.eligible(p,society,self.view,w,h,self.world.meta.year)
    local entrance
    local vx,vy,vw,vh,outer_ui=x,y,w,h,ui
    if mature_homes then x,y,w,h,ui=MatureHomes.camera(self,x,y,w,h,ui) end
    local shell_view=water_close and ShellArt.eligible(p,society,"settlement",w,h)
    -- Use the three established shell cross-sections and the already planned
    -- high central lot in verified open-water scenes at an attained era.
    -- This is a material/architecture illustration, not a local building ledger.
    local era=society.technology and society.technology.era or 0
    local mature_shell=water_close and p.marine and p.ice==0 and society.subsistence=="aquatic"
        and (era==1 or era==2) and w>=482 and h>=205
    if p.biome~="alpine" or not require("scripts.alpine_panorama").draw(self,region,x,y,w,h,ui) then
        local land_ui=ui
        if supported then
            land_ui={box=ui.box,text=ui.text,colors=ui.colors,civic=true,civic_ground=true,civic_layer=layered,civic_mature_ground=mature_homes,local_climate=mature_homes or ui.local_climate}
        end
        Art.habitat(self,region,x,y,w,h,land_ui,false)
        if layered then
            gui.set_texture(ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1)),valley.NAME)
            if self.android_probe and self.civic_valley_target then
                local key=self.civic_valley_target.profile.key
                if self.civic_valley_probe~=key then
                    self.civic_valley_probe=key
                    print(("EON ANDROID CIVIC VALLEY READY seed=%d region=%d year=%d"):format(seed,region.id,self.world.meta.year))
                end
            end
        end
    end
    local bottom=y-h*.5
    -- A compact decision illustration enlarges only the existing lot projection.
    -- Default settlement views retain exactly their prior scale and label.
    -- Uniform projection magnification of the existing lot plan, never
    -- individual relocation. Reserve the viewer's open water/ground margins.
    local span=ui.compact_preview and math.min(w*.72,h*2.30)
        or math.min(w*(hero_close and .74 or .64),h*(hero_close and 1.50 or 1.36))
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
    local nearest,left,right
    -- One projection plan: the same existing lots determine the visible
    -- foundations and the subdued ground they occupy, not two arrangements.
    local projected={}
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
                local soil=layered and not rooted_home and valley_ground(self,valley,x,bottom,w,h,xx,ground,width,height)
                projected[#projected+1]={q=q,dx=dx,x=xx,y=ground,w=width,h=height,soil=soil}
            end
        end
    end
    -- A single low clearing in perspective, bounded by the occupied lots.
    -- It is an illustrative material wash (no roads or new site inventory).
    -- Preserve the background's painted texture and let the existing dirt
    -- and vegetation show through its ragged edges.
    if layered and #projected>1 and not rooted_home then
        local rows={{left=math.huge,right=-math.huge},{left=math.huge,right=-math.huge}}
        local lo,hi,rl,rr=math.huge,-math.huge,math.huge,-math.huge
        local sr,sg,sb,count=0,0,0,0
        for _,place in ipairs(projected) do
            local soil,rrr=place.soil,rows[place.q.row]
            if soil then
                local pad=place.w*(place.q.row==1 and .70 or .85)
                rrr.left=math.min(rrr.left,place.x-pad);rrr.right=math.max(rrr.right,place.x+pad)
                lo=math.min(lo,place.y-place.h*.31);hi=math.max(hi,place.y+place.h*.23)
                rl=math.min(rl,rrr.left);rr=math.max(rr,rrr.right)
                sr,sg,sb,count=sr+soil[1],sg+soil[2],sb+soil[3],count+1
            end
        end
        -- Both depth bands must be supported by opaque, sampled foreground.
        if count==#projected and rows[1].left<rows[1].right and rows[2].left<rows[2].right
            and rl>=x-w*.5 and rr<=x+w*.5 and lo>=bottom and hi<=bottom+h then
            local center=(rl+rr)*.5
            local function u(at)return 2*(at-center)/(rr-rl) end
            local n=ui.box(self,center,(lo+hi)*.5,rr-rl,hi-lo,vmath.vector4(1,1,1,1))
            gui.set_material(n,"civic_home")
            gui.set(n,"building",vmath.vector4(p.key%113/113,0,-3,u(rows[1].left)))
            gui.set(n,"pigment",vmath.vector4(sr/count,sg/count,sb/count,poll))
            gui.set(n,"site_light",vmath.vector4(p.house_light,u(rows[1].right),u(rows[2].left),u(rows[2].right)))
        end
    end
    if shell_view or mature_homes then
        -- Reorder drawing only, never the existing aquatic lot geometry.
        -- The land projection and its sampled soil keep their own order.
        table.sort(projected,function(a,b)
            if a.q.row~=b.q.row then return a.q.row<b.q.row end
            return a.y>b.y or a.y==b.y and a.q.id<b.q.id
        end)
    end
    if mature_homes then
        MatureHomes.margin(self,Art.habitat_profile(self.world,region,true),p,vx,vy,vw,vh,projected,ui)
        for _,place in ipairs(projected) do MatureHomes.ground(self,place,p,ui) end
    end
    for _,place in ipairs(projected) do
                local q,dx,xx,ground,width,height,soil=place.q,place.dx,place.x,place.y,place.w,place.h,place.soil
                local row=q.row
                local use_shell=shell_view and q.id==1
                if use_shell then height=ShellArt.height(width) end
                local k=((p.key+q.id*47)%113)/113
                if supported then
                    left=math.min(left or math.huge,xx-width*.5)
                    right=math.max(right or -math.huge,xx+width*.5)
                end
                if row==2 and (not nearest or math.abs(dx-.12*p.side)<math.abs(nearest.dx-.12*p.side)) then
                    nearest={dx=dx,x=xx,y=ground,w=width}
                end
                local back=row==1 and 1 or 0
                if mature_homes then
                    local door=MatureHomes.paint(self,place,p,ui)
                    if row==2 and (not entrance or q.hub) then entrance=door end
                elseif use_shell then
                    local _,reflection=ShellArt.paint(self,xx,ground,width,height,p,ui)
                    hulls[#hulls+1]={left=xx-width*.5,right=xx+width*.5,
                        bottom=ground-reflection,top=ground+height}
                else
                -- Keep the footing covered by the same soft texture, but
                -- shift its penumbra away from the actual painted sun.
                -- No extra shadow node, texture or layout movement.
                local shadow_side=p.house_light==0 and 1 or -p.house_light
                -- The real loaded Valley supplies the ground tone. Reuse
                -- this lot's projected footing for its matte contact patch;
                -- if the foreground is absent or not opaque, retain the old
                -- shadow. Rooted homes have a separate tested contact shape.
                if soil then
                    local patch=ui.box(self,xx,ground+height*.05,width*1.72,height*.36,vmath.vector4(1,1,1,1))
                    gui.set_material(patch,"civic_home")
                    gui.set(patch,"building",vmath.vector4(k,0,-2,back))
                    gui.set(patch,"pigment",vmath.vector4(soil[1],soil[2],soil[3],poll))
                    gui.set(patch,"site_light",vmath.vector4(p.house_light,0,0,0))
                elseif supported then
                    ui.shadow(self,xx+shadow_side*width*(p.house_light==0 and .10 or .15),
                        ground+height*.026,width*1.46,height*.24,back==1 and .45 or .58)
                else
                    ui.shadow(self,xx+shadow_side*width*(p.house_light==0 and .054 or .11),
                        ground+height*.056,width*(wet>0 and 1.05 or 1.38),height*.25,wet>0 and .44 or .64)
                end
                -- Draw the reflection inside the same quad, below its footing.
                local reflection=.40*wet*height
                if hulls then hulls[#hulls+1]={left=xx-width*.5,right=xx+width*.5,
                    bottom=ground-reflection,top=ground+height} end
                local n=ui.box(self,xx,ground+(height-reflection)*.5,width,height+reflection,vmath.vector4(1,1,1,1))
                gui.set_material(n,"civic_home")
                local view_grade=rooted_home and 4 or soil and 6 or supported and 2 or 0
                gui.set(n,"building",vmath.vector4(k,q.h/(q.h+q.roof),wet,back+view_grade))
                local pigment
                if cold then pigment=vmath.vector4(.49,.69,.78,poll)
                elseif p.marine then
                    if shell_view then
                        if k<.25 then pigment=vmath.vector4(.40,.55,.44,poll)
                        elseif k>.83 then pigment=vmath.vector4(.57,.44,.32,poll)
                        else pigment=vmath.vector4(.42+.13*k,.55+.06*k,.53+.07*k,poll) end
                    elseif k<.25 then pigment=vmath.vector4(.50,.62,.47,poll)
                    elseif k>.83 then pigment=vmath.vector4(.51,.43,.27,poll)
                    else pigment=vmath.vector4(.29+.15*k,.59,.63+.10*k,poll) end
                elseif k<.27 then pigment=vmath.vector4(.25,.49,.43,poll)
                else pigment=vmath.vector4(.68+.25*k,.22+.25*k,.08+.08*k,poll) end
                gui.set(n,"pigment",pigment)
                local form=p.roof_form
                if mature_shell then
                    gui.set(n,"site_light",vmath.vector4(.30+(p.key%71)/220>.5 and 1 or -1,
                        4+era,q.hull,q.hub and 1 or 0))
                else
                gui.set(n,"site_light",vmath.vector4(shell_view and (.30+(p.key%71)/220>.5 and 1 or -1) or p.house_light,soil and soil[1] or shell_view and 3 or form and form.code or 0,
                    soil and soil[2] or form and form.a or 0,soil and soil[3] or form and form.b or 0))
                end
                end
    end
    local drawn,sprite=0,nil
    -- Some read-only comparisons depict the actual settlement forms only.
    -- They have no evidence of an individual or an encounter at the site.
    if supported and not ui.sites_only then
        local poses
        poses,sprite=M.resident_poses(p,seed,town.population,left,right,x,w,bottom,h,span)
        for i=#poses,1,-1 do
            local q=poses[i]
            local node
            if sprite=="burrow_upright" then
                -- The source looks left. Bidirectional town margin always faces
                -- inward. Anchor the two feet, not the endpoint of the tail.
                local mirror=-q.facing
                ui.shadow(self,q.x-mirror*q.width*.19,q.y+q.height*.026,q.width*.54,q.height*.15,.83)
                M.paint_nornik(self,q.x,q.y+q.height*.5,q.width,q.height,ui.box,mirror<0,true)
                drawn=drawn+1
            elseif sprite=="grazer_upright" then
                -- Right-facing art; its two feet sit left of the original
                -- picture centre. Shade the feet, not the reaching forelimb.
                if entrance then
                    -- The resident stands closer to the camera than the front
                    -- row. Scale from the actual height of its central doorway,
                    -- allowing headroom; leave all older town depictions alone.
                    local h1=math.min(q.height,entrance*.95)
                    q.width=q.width*h1/q.height
                    q.height=h1
                end
                ui.shadow(self,q.x-q.facing*q.width*.17,q.y+q.height*.035,q.width*.61,q.height*.14,.83)
                M.paint_grazer(self,q.x,q.y+q.height*.49,q.width,q.height,ui.box,q.facing<0,true)
                drawn=drawn+1
            elseif sprite=="grazer_hump" then
                ui.shadow(self,q.x-q.facing*q.width*.04,q.y+q.height*.024,q.width*.61,q.height*.14,.83)
                M.paint_grazer_hump(self,q.x,q.y+q.height*.49,q.width,q.height,ui.box,q.facing<0,true)
                drawn=drawn+1
            elseif sprite=="fern_branch_walker" then
                ui.shadow(self,q.x,q.y+q.height*.024,q.width*.61,q.height*.14,.83)
                M.paint_local_plate(self,sprite,q.x,q.y+q.height*.50,q.width,q.height,ui.box,q.facing<0)
                drawn=drawn+1
            elseif sprite=="plant_mobile_frond" then
                -- Three rhizome supports contact the same foreground as the houses.
                ui.shadow(self,q.x+q.facing*q.width*.04,q.y+q.height*.030,q.width*.68,q.height*.15,.83)
                M.paint_fern(self,q.x,q.y+q.height*.49,q.width,q.height,ui.box,q.facing<0,true)
                drawn=drawn+1
            else
                ui.shadow(self,q.x,q.y+q.height*.035,q.width*.94,q.height*.22,.77)
                node=Fauna.draw(p.species,seed,q.x,q.y,q.height,
                    {anchored=true,facing=q.facing,shade=q.shade})
            end
            if node then self.nodes[#self.nodes+1]=node;drawn=drawn+1 end
        end
    elseif water_close and not ui.sites_only then
        local pose=M.swimmer_pose(p,x,bottom,w,h,hulls,hero_close)
        if pose then
            paint_near_swimmer(self,pose,ui,p.local_plate)
            drawn,sprite=1,p.local_plate or "filter_b_swimming"
        end
    end
    if mature_homes then x,y,w,h,ui=vx,vy,vw,vh,outer_ui end
    if drawn>0 and not ui.compact_preview then
        local label_w=212
        local label_x,label_y=x+w*.5-label_w*.5-8,y+h*.5-22
        local portrait=entrance and sprite=="grazer_upright" and drawn==1
        local name=ui.compact and ui.compact(Names.display(seed,p.species),label_w-(portrait and 48 or 18),.49)
        ui.box(self,label_x,label_y,label_w,name and 34 or 24,vmath.vector4(.025,.055,.085,.90))
        if portrait then
            -- Detail in the existing labelled reconstruction card, not a
            -- second figure on the ground, or a new resident/person record.
            local ph=name and 30 or 20
            M.paint_grazer(self,label_x-label_w*.5+17,label_y,ph*p.grazer_body_ratio,ph,ui.box,false,true)
            label_x=label_x+12
        end
        ui.text(self,label_x,label_y+(name and 8 or 0),(local_plates[sprite] or sprite=="burrow_upright" or sprite=="grazer_upright" or sprite=="grazer_hump" or sprite=="plant_mobile_frond" or sprite=="filter_b_swimming")
            and "ЖИТЕЛИ  ·  РЕКОНСТРУКЦИЯ" or "ОБЛИК ЖИТЕЛЕЙ  ·  ИЛЛЮСТРАЦИЯ",.39,ui.colors.muted)
        if name then ui.text(self,label_x,label_y-7,name,.49,ui.colors.text) end
    end
    if not ui.sites_only and drawn==0 and nearest and p.species and not p.species.extinct and not p.water
        and (not close or p.species.id~="burrower" and not M.is_grazer_a(p.species,seed)
            and not M.is_flat_fern(p.species,seed) and not M.is_grazer_b(p.species,seed))
        and not M.is_nested_fern(p.species) then
        local file,ratio,_,swims=Fauna.shape(p.species,seed)
        if file and not swims then
            local foot=nearest.y-h*.055
            local xx=nearest.x-p.side*nearest.w*.30
            local size=math.min(h*.120,span*.136/ratio)
            ui.shadow(self,xx-size*.08,foot+size*.064,size*ratio*.99,h*.041,.85)
            local node=Fauna.draw(p.species,seed,xx,foot,size,{anchored=true,facing=p.side,shade=.80})
            if node then self.nodes[#self.nodes+1]=node end
        end
    end
    if self.android_probe then
        local key=table.concat({self.view,seed,self.world.meta.year,region.id,town.id,society.id},":")
        if self.civic_paint_probe~=key then
            self.civic_paint_probe=key
            print(("EON CIVIC PAINT %s biome=%s lots=%d species=%s residents=%d sprite=%s"):format(
                key,p.biome,#p.lots,tostring(society.species_id),drawn,tostring(sprite)))
        end
    end
end
return M
