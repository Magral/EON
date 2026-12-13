-- EON's shared valley compositor. The presentation bands are quantized by
-- the caller; no simulation state, files, or unbounded caches are consumed.
local Random = require "visual_core.random"
local M = {}
local HabitatRecipe=require "scripts.habitat_recipe"
local Geology=require "scripts.habitat_geology"
local Composition=require "scripts.habitat_composition"
local Projection=require "scripts.habitat_projection"
local Botany=require "scripts.habitat_botany"
local project_relief=sys and sys.get_config_int and sys.get_config_int("eon.habitat_relief_probe",0)==1
local trees,undergrowth,midland,conifers,arid_assets,riverbank,emergent,basalt_asset,glassfern,drought_bough
local abs, floor, max, min, sin, sqrt = math.abs, math.floor, math.max, math.min, math.sin, math.sqrt
local function unit(x) return max(0,min(1,x)) end
local function pixel(r,g,b)
    return string.char(floor(unit(r)*255+.5),floor(unit(g)*255+.5),floor(unit(b)*255+.5),255)
end
local function fleck(x,y,salt)
    local q=(x*374761+y*668265+salt)%65521
    return ((q*(q+7919))%65521)/65521-.5
end
local function mottle(x,y,salt)
    local ix,iy=floor(x),floor(y)
    local dx,dy=x-ix,y-iy
    dx,dy=dx*dx*(3-2*dx),dy*dy*(3-2*dy)
    local a,b,c,d=fleck(ix,iy,salt),fleck(ix+1,iy,salt),fleck(ix,iy+1,salt),fleck(ix+1,iy+1,salt)
    return (a+(b-a)*dx)*(1-dy)+(c+(d-c)*dx)*dy
end
-- Near scarps frame, rather than fill, the pass. Each side is one
-- continuous bank; its structural breaks carry through silhouette, light
-- and strata. Climate changes whether the shelf holds rime or rust.
local function forebank(x,salt,side,elevation,moisture)
    local half=x<.5 and -1 or 1
    local reach=half<0 and x or 1-x
    local shoulder=half==side
    local bend=mottle(reach*12.7,half*1.63,salt+789)
    local joint=mottle(reach*33.8+bend*.40,half*2.88,salt+167)
    local length=(shoulder and .35 or .29)+bend*.031+moisture*.023
    local t=reach/length
    local crown=(shoulder and .268 or .195)+elevation*.042
        -t*(shoulder and .13 or .16)+bend*.066+joint*.031
    local scarp=unit((1-t)*4.7)
    return crown*scarp,t,bend,joint,shoulder
end

-- High ice clouds and valley moisture are separate depth layers. The
-- sky is evaluated behind the projection; it never floats over the rock.
local function alpine_ceiling(v,y,shaft,side,salt,weather,moisture,frost,solar)
    local x=v+side*y*.32
    local flow=mottle(x*2.7+weather,y*4.4,salt+1391)
    local center=.83+.040*flow+(moisture-.38)*.033
    local belt=unit(1-abs(y-center)*(4.7+solar*.7))
    local warp=mottle(x*7.7+y*1.6,y*11.4+flow*2.8,salt+7987)
    local mass=mottle(x*3.1+(warp+flow)*.88,y*9.3+flow*1.63,salt+7709)
    local curl=mottle(x*17.1+warp*2.9,y*32.5-warp*5.2,salt+3667)
    local seam=mottle(x*28.6-y*3.1+curl*2.7,y*41.4+flow*7.5,salt+8641)
    local optical=mass*.73+warp*.45+curl*.28+seam*.11+belt*.43+moisture*.22-.34
    local shape=unit(optical*5.8)*belt
    local above=unit(.53+(y-center)*3.1+(warp-curl*.38)*.67)
    local cap=unit((seam*.37+curl*.51+above*.60-.13)*2.65)
    local rim=unit(1-abs(optical-.047)*19.5)*unit(.38+above*.58+curl*.61)
    -- The crest catches the direct light while the thicker interior
    -- keeps its shadow. A high, separate veil drifts beyond the bank.
    local lee=shape*unit(.58-above*.71+mass*.36)
    local iris=mottle(x*5.7-y*4.26,y*22.2+x*1.52+flow*2.3,salt+3229)
    local cirrus=unit((iris*.72+curl*.27-.20)*3.3)*unit((y-.79)*6.8)
        *(.14+frost*.18)*(1-shape*.54)
    local glow=shape*(.083+above*.20+shaft*.21+cap*.094)+rim*belt*.13+cirrus
    return glow,lee*(.087+moisture*.073)
end

-- Bounds apply to decoded art as well as the final raster cache.
local function load_elements(family, names)
    if not sys or not image then return nil end
    local result={}
    for i,name in ipairs(names) do
        local png=sys.load_resource("/assets/landscape/"..family.."/"..name..".png")
        local art=png and image.load(png,{premultiply_alpha=true,flip_vertically=true})
        if not art or art.type~=image.TYPE_RGBA or art.width>256 or art.height>256
            or #art.buffer~=art.width*art.height*4 then return false end
        result[i]=art
    end
    return result
end

-- A reusable geological element, shared with the coastal illustration.
function M.terrace()
    if midland==nil then midland=load_elements("middle-ground",{"terrace","grove"}) end
    return midland and midland[1]
end

function M.orbital_stands()
    if midland==nil then midland=load_elements("middle-ground",{"terrace","grove"}) end
    if conifers==nil then conifers=load_elements("boreal",{"firs","canopy"}) end
    if emergent==nil then emergent=load_elements("riverbank",{"umbrella"}) end
    if trees==nil then trees=load_elements("trees",{"ridgewood","fernwood"}) end
    if arid_assets==nil then arid_assets=load_elements("desert",{"arches","talus"}) end
    if basalt_asset==nil then
        local elements=load_elements("middle-ground",{"basalt-slope"})
        basalt_asset=elements and elements[1] or false
    end
    return {temperate_forest=midland and {midland[2],trees and trees[1]},
        boreal_forest=conifers and {conifers[1],conifers[2]},
        rainforest=emergent and {emergent[1],trees and trees[2]},
        geology={alpine=basalt_asset and {basalt_asset,midland and midland[1]},
            desert=arid_assets and {arid_assets[2],arid_assets[1]},
            savanna=midland and {midland[1],basalt_asset or nil},
            grassland=basalt_asset and {basalt_asset,midland and midland[1]},
            temperate_forest=basalt_asset and {basalt_asset,midland and midland[1]},
            boreal_forest=basalt_asset and {basalt_asset},
            rainforest=basalt_asset and {basalt_asset}}}
end

local function no_checkpoint() end

function M.supports(biome)
    return HabitatRecipe.supports(biome)
end

function M.rasterize(seed, region_id, width, height, aspect, light, elevation, moisture, life, checkpoint, season, arid, close, biome, scene_light)
    local pause=checkpoint or no_checkpoint
    local recipe=HabitatRecipe.land(biome or (arid and "desert" or season~=nil and "boreal_forest" or "temperate_forest"),
        season,moisture,elevation,life)
    local boreal,openland,steppe=recipe.boreal,recipe.open,recipe.steppe
    arid=recipe.arid
    local frost=recipe.frost
    local rng=Random.new((seed+region_id*371)%2147483647):fork(
        recipe.cold and ("eon.valley.cold.v1."..recipe.family) or steppe and "eon.valley.steppe.v1" or openland and "eon.valley.open.v1" or arid and "eon.valley.desert.v1" or (boreal and "eon.forest.boreal.v1" or "eon.forest.valley.v1"))
    local phase,weather=rng:float(0,6.283),rng:float(0,6.283)
    local side=rng:integer(0,1)==0 and -1 or 1
    local sun=.5+side*.26
    local solar=unit((light-3)/10)
    -- Same light field for the valley, cast shadows, foliage and the river.
    local function sunfield(x,y)
        local d=(x-sun)*aspect+side*(.83-y)*.51
        return unit(1-abs(d)*1.6)^2
    end
    local gain=.59+solar*.45
    local l=scene_light
    local key_r,key_g,key_b=l and l.sun_r or 1,l and l.sun_g or .99,l and l.sun_b or .97
    local sky_r,sky_g,sky_b=l and l.sky_r or .25,l and l.sky_g or .47,l and l.sky_b or .74
    local sky_fill=l and l.strength or 1
    local ridge_gain=.74+elevation*.39
    local wet=recipe.runoff
    -- A wet region has runoff, but an exposed, steep face is needed
    -- for a visible falling sheet; shallow faces keep the river only.
    local steep_drop=boreal or (elevation*.42+abs(sin(phase))*.44)>.43
    local joined_falls=project_relief and not arid and not openland and not boreal
    local cliff_waterfall=(close or joined_falls) and wet and elevation>.25 and life>.12 and steep_drop
    local valley_air=close and unit((moisture-.29)*1.47) or 0
    local heat,salt_dry=recipe.heat,recipe.salt
    local salt=seed%65521+region_id*371
    local cloth={}
    -- Place the source behind a bend at the foot of the distant hills;
    -- the channel should recede into the valley, not climb up the backdrop.
    local channel_top=.432+elevation*.018+(boreal and -.016 or 0)-(arid and .071 or 0)
        +(close and .037 or 0)
    local function course(y)
        local d=unit((channel_top-y)/channel_top)
        local curve=boreal and (.098*d-.073*d*d) or (.18*d-.08*d*d)
        local width=boreal and (.006+.093*d^1.42) or (.006+.129*d^1.57)
        if close then width=width*(.72+.28*d) end
        local x=.48+side*curve+sin(phase+y*18)*(.005+d*.081)
        if arid then
            return x+side*.048*d, (.006+.149*d*d)*(.72+salt_dry*.22)
        end
        return x,width*(wet and (.80+moisture*.37) or .36)
    end
    -- Dry valleys are eroded plateaus, not the forest profile with a warm
    -- palette. Each plane gets an independent, broad broken rim.
    local mesa={}
    if arid then
        local relief=rng:fork("valley.desert.plateaus.v1")
        for plane=1,3 do
            mesa[plane]={center=relief:float(-.72,.72),width=relief:float(.26,.64),
                lean=relief:float(-.18,.18),height=relief:float(.78,1.12)}
        end
    end
    local gorge=course(channel_top)
    local ravine_style=close and not boreal and not arid and not openland
    -- A flooded, mature valley can support a rooted emergent. The
    -- seed places it on one real bank; the opposite bank and the gap
    -- to the falls remain open. No extra scene or draw node is needed.
    local hero
    if ravine_style and wet and life>.19 and moisture>=.625
        and life*.68+moisture*.49>.46 and elevation<.76 then
        if glassfern==nil then glassfern=load_elements("riverbank",{"glassfern"}) end
        if glassfern then
            local shape=rng:fork("riverbank.glassfern.v1")
            local y=shape:float(.080,.121)
            local river,breadth=course(y)
            local x=river+side*(breadth+shape:float(.129,.191))
            hero={x=x,y=y,h=.64+life*.135+moisture*.060,v=shape:float(.90,1.10)}
        end
    end

    local boreal_relief=boreal and project_relief
    local composition=(openland or not arid and (not boreal or boreal_relief)) and Composition.new(
        rng,gorge,side,aspect,elevation,openland)
    -- Low, extended boreal shoulders, not the pointed alpine recipe.
    local peak_height=boreal_relief and .19+elevation*.68 or elevation
    local projected=project_relief and composition and Projection.new(rng,gorge,side,aspect,peak_height,openland,recipe.alpine)
    if projected and basalt_asset==nil then
        local elements=load_elements("middle-ground",{"basalt-slope"})
        basalt_asset=elements and elements[1] or false
    end
    local skyline={}
    do
        local grid=projected and Projection.prepare(projected,pause)
        local skyline_batch=projected and 8 or 64
        for i=0,width-1 do
            local x=(i+.5)/width
            if projected then
                local rows,edge=Projection.column(projected,grid,x,height)
                skyline[i]={rows=rows,edge=edge}
            else
                local v=(x-.5)*aspect
                local slopes,faces,runnels={},{},{}
                for plane=1,3 do
                    local u=v+(plane-1)*.92
                    local spine=.5+.36*sin(u*3.1+phase)+.12*sin(u*8.9+weather)
                    local ledge=sin(u*19.1-weather)+sin(u*27.3+phase)*.36
                    local crest=mottle(u*22,plane*17.3,salt+81)
                    slopes[plane]=(0.70-plane*.09)+(spine*.125+ledge*.014+crest*.049)*ridge_gain
                    local normal=.36*3.1*math.cos(u*3.1+phase)
                        +.12*8.9*math.cos(u*8.9+weather)+.22*math.cos(u*19.1-weather)
                    faces[plane]=unit(.53-side*normal*.31)
                    if composition then
                        slopes[plane],faces[plane],runnels[plane]=Composition.column(composition,x,plane)
                    end
                    if arid then
                        local m=mesa[plane]
                        local function height_at(t)
                            local draw=(t-m.center)/m.width
                            local wear=mottle(t*19,plane*5.7,salt+700)
                            local head=unit((1.36-abs(draw+wear*.20))*1.68)
                            return (.716-plane*.103)+(head*(.098+m.height*.089)*ridge_gain
                                +wear*.031+m.lean*unit(draw+.5))*1.02
                        end
                        slopes[plane]=height_at(v)
                        faces[plane]=unit(.55-side*(height_at(v+.012)-height_at(v-.012))*16)
                    end
                end
                skyline[i]={slopes=slopes,faces=faces,runnels=runnels}
            end
            if i%skyline_batch==0 then pause() end
        end
    end
    -- Column terms are invariant across rows. Keep this table local
    -- to one raster pass; it avoids repeated trigonometry per pixel.
    local columns={}
    for i=0,width-1 do
        local x=(i+.5)/width
        local v=(x-.5)*aspect
        local dx=(x-sun)*aspect
        columns[i]={x=x,v=v,dx=dx,strata=sin(v*7)*2,
            bank=.418+.060*sin(v*1.49+phase)+.017*sin(v*10.4)}
        if recipe.alpine and projected then
            local crown,t,bend,joint,shoulder=forebank(x,salt,side,elevation,moisture)
            columns[i].foreground={crown,t,bend,joint,shoulder}
        end
    end
    for j=0,height-1 do
        local y=(j+.5)/height
        local glow_y=(y-.82)^2
        local mist=unit(1-abs(y-.54)*8)
        local horizon=unit(1-(y-.49)*2.12)
        local air_bank=horizon^2*(.31+moisture*.61)
        local sky_dust=recipe.dryness*air_bank
        local cel=.12+.16*solar
        local sun_offset=side*(.83-y)*.51
        local cloud_envelope=unit((y-.57)*7)*unit((1-y)*8)
        local open,w=course(y)
        local terrain_depth,terrain_bend,terrain_cut,terrain_shelf
        if composition then
            local scale
            terrain_depth,scale,terrain_bend,terrain_cut,terrain_shelf=Composition.section(composition,y,channel_top)
        end
        for i=0,width-1 do
            local c=columns[i]
            local x,v,dx=c.x,c.v,c.dx
            local seam=fleck(i,j,salt)
            local strata=mottle(v*11+y*3,y*23+c.strata,salt)*1.25+seam*.53
            local glow=unit(1-(dx*dx+glow_y)*3.2)^3
            local shaft=unit(1-abs(dx+sun_offset)*1.6)^2*(.26+solar*.74)
            local profile=skyline[i]
            local cloud=0
            if not projected and y>.69 then
                local vapor=mottle(v*10.4+y*3,y*50-v*2,salt+317)
                local drift=mottle(v*4+y*2,y*18-v*.9,salt+113)
                local edge=unit((drift+vapor*.36-.05)*4)
                cloud=edge*unit(1-abs(y-.85)*6)*(.11+shaft*.12)
            end
            local r,g,b=.14+.46*(1-y)+glow*.28+cloud+shaft*.068,
                .32+.49*(1-y)+glow*.23+cloud+shaft*.054,
                .52+.36*(1-y)+glow*.13+cloud+shaft*.032
            if openland then
                local amber=unit(1-abs(y-.62)*2.8)*(steppe and (.075+heat*.18) or (.24+heat*.26))
                r,g,b=r+(.86-r)*amber,g+(.64-g)*amber,b+(.49-b)*amber
            end
            if arid then
                local dust=unit((1-y)*.60+mist*.13+heat*.25)*(.64+salt_dry*.36)
                r,g,b=r+(.85-r)*dust,g+(.61-g)*dust,b+(.45-b)*dust
            end
            if projected then
                -- Directional sky and distance fog come from the same
                -- climate/light as the slopes. Dry dust stays at the
                -- horizon rather than desaturating the whole sky.
                local face_light=shaft*.31+glow*.23
                local dust=sky_dust
                local vapor,shade=0,0
                -- Seeded broad cloud banks, broken into lobes; depth
                -- darkens the lower surface while the rim catches sunlight.
                if recipe.alpine and y>.65 then
                    vapor,shade=alpine_ceiling(v,y,shaft,side,salt,weather,moisture,frost,solar)
                elseif not recipe.alpine and y>.57 then
                    local front=mottle(v*3.6+y*1.53,y*13.2-v*.64,salt+682)
                    local pocket=mottle(v*12.1-y*2.68,(y-.57)*54+phase,salt+841)
                    local envelope=cloud_envelope
                    local density=unit((front*1.24+pocket*.92-.16+moisture*.14)*3.1)
                    if density>0 then
                        local detail=mottle(v*29+y*3.2,y*86-v*.8,salt+283)
                        local volume=unit(density+detail*.72)*unit(density*2.5)
                        local cap=unit((y-.60)*3.4+front*.52+shaft*.24+detail*.54)
                        local rim=unit(1-abs(density-.56)*2.5)*unit(.48+cap*.66+detail*.68)
                        vapor=envelope*volume*(.12+cap*.26+rim*.11)*(.27+moisture*.46)
                        shade=envelope*volume*(1-cap)*(.035+moisture*.055)
                    end
                end
                r=cel+horizon*(.12+sky_r*.46)+face_light*.43*key_r+vapor*.94-shade*.82+dust*.102
                g=cel+.13+horizon*(.18+sky_g*.46)+face_light*.42*key_g+vapor*.91-shade*.79+dust*.040
                b=cel+.30+horizon*(.07+sky_b*.38)+face_light*.33*key_b+vapor*.77-shade*.59-dust*.040
                if recipe.alpine then
                    local amber=(shaft*.47+glow*.53)*unit(1-abs(y-.67)*2.6)
                        *(.65+solar*.35)
                    local low_air=unit(1-(y-.49)*3.6)
                    local broad_light=unit(1-abs(dx*.87+sun_offset*.28))
                    local scatter=low_air*low_air*(.055+moisture*.092)*(.49+broad_light*.51)
                    r,g,b=r+amber*.23+scatter*.56,g+amber*.16+scatter*.87,b+amber*.056+scatter
                end
            end
            if projected then
                local q=profile.rows[j]
                if q then
                    local z,normal,face,rill,height_at,wx,strata_depth=Projection.sample(q,j+.5)
                    local terrain_z=strata_depth or z
                    local oxide=recipe.geology.oxide
                    local fracture=mottle(wx*15.3+terrain_z*4.9,height_at*20+y*3.0,salt+139)
                    local dust=mottle(wx*25-terrain_z*8,height_at*43+y*4,salt+1209)
                    local fold=mottle(wx*6.4+terrain_z*.91,height_at*8.6+terrain_z*2.1,salt+319)
                    local beds=(height_at*.88+wx*.083+z*.17+fracture*.047+fold*.074+rill*.028)*21
                    local chipped=1
                    if strata_depth then
                        -- Incline rock strata through the massif, and end
                        -- individual bands at fractures instead of painting
                        -- repeated level lines across every snowfield.
                        local tilt=(side==1 and .39 or -.39)+fold*.23
                        local slip=unit(.5+fracture*3.1)
                        beds=(height_at*.61+wx*tilt+strata_depth*.44+fold*.17+rill*.037+slip*.029)*14.4
                        chipped=unit((face*.83+fold*.61+fracture*.83-.22)*1.79)
                    end
                    beds=beds-floor(beds)
                    local bedding=unit(1-abs(beds-.31)*6.8)*unit(.24+fracture*1.4+fold*.9)*unit(face*1.4+.22)*chipped
                    local wear=unit(rill*2.7+.38+fracture*.57)
                    local ledges=unit((face*.83+fracture*.49+bedding*.19-.25)*2.1)
                    local exposed=ledges*(1-life*.41)*(.39+.61*elevation)
                    local glare=unit(normal+shaft*.18-wear*.13)
                    local grain=Geology.relief_material(basalt_asset,wx,terrain_z,height_at,face,rill,salt)
                    local accretion=unit((face*.68+fracture*.79+bedding*.19-.26)*2)
                    local rockgrain=grain*(.32+accretion*.36)*(.52+z*.48)
                    -- Broad rock ribs share the projected world position
                    -- with scree; fine joint detail never defines the mass.
                    local dry_face=unit((face*.91+fold*.74+rill*.42-.42)*2.1)
                    local exposure=unit(exposed+dry_face*(.19+elevation*.19))
                    local beam=unit((normal-.31)*1.86+shaft*.24)
                    -- Fractures form angular facets rather than a smooth gray wash.
                    -- Reuse the world-space fields so material variation is stable
                    -- across camera angles and requires no additional noise samples.
                    local fissure=unit(1-abs(fracture+fold*.36+rill*.16-.045)*13)
                    local bevel=unit(1-abs(fracture+fold*.36+rill*.16-.12)*11)
                    local slab=unit((face*.57+fold*.91-fracture*.36-.08)*2.1)
                    local gray=.084+beam*(.39+slab*.13)+fracture*.17+dust*.085
                        +exposure*(bedding*.077-wear*.116-fissure*.085+bevel*.066)
                        +seam*.016+rockgrain
                    local soil_r=.077+glare*.199+oxide*(openland and .19 or .042)+dust*.030
                    local soil_g=.136+glare*.263+moisture*.052+dust*.034
                    local soil_b=.112+glare*.16+recipe.geology.cool*.083+dust*.026
                    local scrub=unit((1-face)*.72+.18+fracture*.53)*grain*(.15+life*.19)
                    soil_r,soil_g,soil_b=soil_r+scrub*.92,soil_g+scrub*1.09,soil_b+scrub*.96
                    if openland then
                        soil_g=soil_g-.058+oxide*.049
                        soil_b=soil_b-.032+oxide*.032
                    end
                    local iron=oxide*(.58+fold*.65+bedding*.36)
                    local rr=soil_r+(gray+iron*.149-soil_r)*exposure
                    local gg=soil_g+(gray*.97+iron*.055-soil_g)*exposure
                    local bb=soil_b+(gray*1.10-iron*.061-soil_b)*exposure
                    local low=unit(1-abs(y-.51)*5.7)
                    -- The luminous valley air stays low. Crests keep a
                    -- clear lit/shaded break without changing the route.
                    local mist_light=(1-z)^2*(.065+moisture*.115+low^2*(.14+moisture*.21))
                    local air=unit((1-z)*(.30+valley_air*.22)+mist*.035+mist_light)
                    if recipe.alpine then
                        -- Layer separation follows actual projected
                        -- distance. Only the recess and distant saddle
                        -- catch the main blue scattering.
                        local distance=1-z
                        local saddle=unit((.46-height_at)*2.45)
                        local opening=unit(1-abs(x-gorge)*aspect*1.56)
                        local pool=unit(1-abs(y-(.49+distance*.055))*6.2)
                            *opening*opening*saddle
                        -- Clear air on raised ridges, scattering in the
                        -- recess. The mountain retains its own stone color.
                        local crest=unit((height_at-.39)*4.50+face*.34)
                        local ground_haze=air*(.52+.37*distance)*(1-crest*.52)
                        air=unit(ground_haze+distance*distance*(.024+moisture*.044+saddle*.087)
                            +distance*pool*(.22+moisture*.26))
                    end
                    local cover=unit(profile.edge-j)
                    local cool=air*(.40+moisture*.24)
                    local sunlit=glare*unit(shaft*.44+normal*.38)*(1-air*.69)
                    local bounce=sky_fill*(1-normal)*(1-air*.64)*(.032+.052*exposure)
                    rr,gg,bb=rr+sunlit*(.23+.085*oxide)*key_r+bounce*sky_r,
                        gg+sunlit*.21*key_g+bounce*sky_g,bb+sunlit*.162*key_b+bounce*sky_b
                    if boreal_relief and frost<=.65 then
                        -- Cool slate and darker evergreen belts follow
                        -- sheltered slopes, not a row of tree silhouettes.
                        local canopy=unit((1-face)*.67+rill*.69+fold*.48+
                            moisture*.33+life*.35-(height_at-.25)*.37-.58)
                        canopy=canopy*unit((1-frost)*1.31)
                        rr=rr+(rr*.55+.033-rr)*canopy
                        gg=gg+(gg*.74+.050-gg)*canopy
                        bb=bb+(bb*.64+.049-bb)*canopy
                    end
                    if recipe.cold or boreal_relief then
                        -- Snow follows shelter and altitude. Exposed bedrock
                        -- stays dark; strata catch silver light along the rim.
                        local wind=mottle(wx*3.1+z*.44,height_at*5.2-z*1.6,salt+193)
                        local hold=.60+wind*.66+fold*.23+rill*.12-face*.65
                        local melt=boreal_relief and (.21+moisture*.085) or 0
                        local drift=unit((frost*.54+(height_at-.39)*.69+hold-.57-melt)*2.85)
                        local edge_snow=unit(1-abs(drift-.48)*4.3)*bedding*.083
                        local snowlight=.33+beam*.43+glare*.10+edge_snow
                        local cold_r,cold_g,cold_b=rr*.73,gg*.84,bb*.96+.017
                        if recipe.alpine then
                            -- Wind leaves continuous cornices on sheltered
                            -- ledges but strips the windward rock ribs.
                            -- Keep the shadowed stone cool, not grey snow.
                            local ridges=unit((face*.77+fold*.55+fracture*.20-.38)*2.4)
                            -- Overlapping strata preserve a dark cliff face
                            -- below each windward cornice. Snow pockets taper
                            -- into the same gullies and leave exposed slate.
                            local notch=unit((rill*1.35+wear*.44+(1-normal)*.33-.58)*2.22)
                            -- Snow occupies pockets between connected ribs.
                            -- Let more of the bedrock carry the shape in low
                            -- light, where diffuse snow otherwise hides it.
                            local spill=unit((face*.83+fold*.61+wear*.23-.44)*2.65)
                            -- Snow pours out of sheltered headwalls in
                            -- coherent tongues, rather than equal flecks
                            -- at every elevation. Climate sets their extent.
                            local basin=unit((1-face)*.54+(1-normal)*.33+wind*.53+rill*.32-.21)
                            local drape=unit(.41+wind*.54+rill*.27-bedding*.16-spill*.49-notch*.15)
                            -- Form one accumulation field in the upper
                            -- hollows and let its runnels reach down the
                            -- actual slope. Do not mix snow into every
                            -- facade; dry slabs and ice have their own tone.
                            local windbreak=mottle(wx*3.1+terrain_z*.91,
                                height_at*6.7+terrain_z*2.7,salt+9917)
                            local channel=mottle(wx*10.9+fold*2.1+terrain_z*.58,
                                height_at*13.4+rill*.69,salt+9427)
                            local pack=frost*(.77+moisture*.27)+unit((height_at-.23)*1.62)*.35
                            local chute=unit((basin*.65+drape*.46+.22-spill*.24)*1.29)
                            local accumulation=pack+(height_at-.34)*.64+chute*.42
                                +windbreak*.39+channel*.19-spill*.32-.77
                            local scoured=unit((spill*.75+fissure*.40-notch*.34-.32)*3.2)
                            local coverage=unit((accumulation+(channel-.07)*.09)*3.9+.10)
                            local settled=frost*(.61+moisture*.42)+unit((height_at-.22)*1.8)*.37
                                +(height_at-.31)*.92+chute*.58-.77
                            local retained=unit(settled*7.4)*(1-spill*.90)*(1-fissure*.38)*(1-notch*.34)
                            -- New accumulation overlays the retained
                            -- snowpack without cutting dark outlines into it.
                            drift=max(retained,coverage*coverage*(3-2*coverage)*(1-scoured*.82)*.84)
                            local lip=unit(1-abs(accumulation-.095)*7.0)*chute*beam
                            local undercut=unit((beds-.28)*5.5)*unit((.74-beds)*4.0)
                                *ridges*unit(.42+fold*.61)*chipped
                            local day=unit((normal-.22)*1.68+shaft*.53+fold*.36)
                                *(.62+solar*.38)
                            local shade=unit((.59-normal)*1.28+notch*.46+rill*.30)
                            local fluting=unit((fold*.71+wind*.81-dust*.26+rill*.42+.21)*2.1)
                                *(.027+.088*day)
                            snowlight=.39+day*.59+lip*.135+fluting+glare*.031-shade*.090
                            local rock_rib=unit((slab*.66+fracture*.57+fold*.49-.38)*2.12)
                            local iron_rust=rock_rib*unit(1-drift*1.3)*unit(.22+windbreak*.83)
                            local stoneface=day*unit(spill*.72+slab*.47)*.16
                            local strata_light=unit(face*.51+beam*.48+slab*.34-.17)
                            local dark_face=(1-strata_light)*unit(.41+spill*.39+notch*.23)
                            local iron_band=oxide*strata_light*(.38+.62*bedding)*(1-drift*.73)
                            cold_r=rr*(.43+day*.42)-wear*.025-undercut*.073+bedding*.069
                                +stoneface+iron_band*.24-dark_face*.052+iron_rust*.048
                            cold_g=gg*(.61+day*.31)-undercut*.061+bedding*.052
                                +stoneface*.74+iron_band*.089-dark_face*.047+iron_rust*.024
                            cold_b=bb*(.82+day*.19)+.034+shade*.052-undercut*.028
                                +stoneface*.36-dark_face*.022-iron_rust*.016
                            -- Broad faces share a continuous inclined bed
                            -- with the actual relief. Dark competent slate is
                            -- separated from lighter fractured shale; neither
                            -- is a screen-space filter or a texture on the fog.
                            local erosion=mottle(wx*7.4+terrain_z*3.1,
                                height_at*12.9+terrain_z*4.7,salt+8317)
                            local formation=height_at*1.52+wx*(side*.33+.14)
                                +terrain_z*.74+fold*.36+erosion*.15
                            local phase=formation*4.8
                            local layer=phase-floor(phase)
                            local slate=unit((layer-.30)*13.2)*unit((.83-layer)*11.8)
                            local contact=unit(1-abs(layer-.33)*21)*unit((.59+rill-erosion)*1.13)
                            local joint=unit(1-abs(fracture+erosion*.32+fold*.18-.045)*17)
                                *unit((face*.85+.25)*.95)
                            local exposed_face=unit((spill*.72+slab*.45+face*.26-.16)*1.43)
                            local mica=unit((dust*.71+erosion*.41+beam*.26+.12)*2.1)*.063
                            local mineral=exposed_face*(.44+day*.56)
                            local cold_shadow=(1-day)*exposed_face
                            local rock_r=.128+beam*.39+mineral*(.118+bedding*.086+mica)
                                -slate*(.065+cold_shadow*.034)-joint*.042
                            local rock_g=.163+beam*.365+mineral*(.091+bedding*.072+mica)
                                -slate*(.053+cold_shadow*.023)-joint*.039
                            local rock_b=.235+beam*.341+mineral*(.058+bedding*.051+mica)
                                -slate*.048-joint*.029
                            local edge=contact*mineral*(.105+oxide*.079)
                            local mineral_weight=exposed_face*(.55+slate*.29)
                            cold_r=cold_r+(rock_r+edge-cold_r)*mineral_weight
                            cold_g=cold_g+(rock_g+edge*.77-cold_g)*mineral_weight
                            cold_b=cold_b+(rock_b+edge*.59-cold_b)*mineral_weight
                            -- Compressed blue ice follows thin down-slope
                            -- flow lines, with fresh snow on its shoulders.
                            local wet_ice=unit((frost-.34)*2.58)*unit(.33+moisture*.79)
                            local trace=unit(1-abs(channel+windbreak*.42+rill*.29-.04)*6.8)
                            local glacier=wet_ice*unit((chute*.53+trace*.44+shade*.21-.40)*3.7)
                                *unit((.87-height_at)*2.94)*(1-scoured*.81)
                            local crack=unit(1-abs(channel-bedding*.11+fold*.17-.065)*17)
                                *(.13+.26*shade)
                            local ice=drift*glacier*(.51-.22*retained)
                            local snow=drift-ice
                            local shine=.31+day*.45+lip*.14+fluting-crack*.10
                            rr=cold_r*(1-drift)+(snowlight+day*.064)*snow
                                +(shine*.62+day*.078)*ice
                            gg=cold_g*(1-drift)+(snowlight+.073)*snow
                                +(shine*.87+.064)*ice
                            bb=cold_b*(1-drift)+(snowlight+.125+shade*.039-day*.047)*snow
                                +(shine*.96+.149+shade*.047)*ice
                        else
                            rr=cold_r+(snowlight-cold_r)*drift
                            gg=cold_g+(snowlight+.073-cold_g)*drift
                            bb=cold_b+(snowlight+.154-cold_b)*drift
                        end
                    end
                    local sky_r=r*(.71+.20*recipe.dryness)
                    local sky_g=g*(.71+.19*moisture)
                    local sky_b=b*(.68+.21*moisture)+cool*.053
                    r,g,b=r+(rr+(sky_r-rr)*air-r)*cover,
                        g+(gg+(sky_g-gg)*air-g)*cover,b+(bb+(sky_b-bb)*air-b)*cover
                end
            else
                for plane=1,3 do
                    local below=profile.slopes[plane]-y
                    local cover=unit(below*height)
                    if cover>0 then
                        local air=.18+(3-plane)*.23
                        local face=profile.faces[plane]
                        local gully=sin(v*64+(y+v*.49)*31+phase)
                        local bedding=sin((below+gully*.021)*180+v*13+weather)
                        local rock=unit((face+.24*gully+strata*.22-.49)*2.1)*(.34+elevation*.66)
                        local rim=unit(1-below*48)*face
                        local illumination=(face*.24+shaft*.29)*(1-air*.48)
                        local grain=(strata*.079+bedding*rock*.053)*(1-air)
                        local haze=air*(.77+mist*.20)
                        if close then
                            -- Aerial perspective stays in the distant valley.
                            -- Local canopy and rock keep their edge contrast.
                            local distance=(3-plane)*.5
                            local gap=unit(1-abs(x-open)*aspect*1.39)
                            local ribbon=unit(1-abs(y-(.48+gully*.021))*9)
                            haze=unit(haze+distance*valley_air*(.12+gap*ribbon*.30)
                                +(cliff_waterfall and gap*ribbon*valley_air*.072 or 0))
                        end
                        local lr=.073+illumination*.63+rock*.22+grain+rim*.052
                        local lg=.185+illumination*.87+rock*.13+grain+rim*.048
                        local lb=.124+illumination*.53+rock*.098+grain+rim*.026
                        if composition then
                            local near=(plane-1)*.5
                            local ravine=profile.runnels[plane]
                            local stroke=sin((below+ravine*.017)*94+v*15+weather)
                            local joint=unit((.20-abs(ravine+.26*stroke+strata*.23))*2.8)
                            local exposure=unit((face*.61+stroke*.16+ravine*.12+strata*.34-.34)*2.5)
                            exposure=exposure*unit((.28+elevation*.79)*(1-.57*life))
                            local sun=unit(.27+face*.58+shaft*.32-joint*.37)
                            local frost=unit((.41-(season or .62))*.94+(.26-below)*.31)
                            local oxide=recipe.geology.oxide
                            local stone_r=.17+oxide*.31+sun*(.24+oxide*.15)
                            local stone_g=.20+oxide*.13+sun*.26
                            local stone_b=.27+frost*.16+sun*.19-oxide*.055
                            local leaf_r=.075+sun*.21+.21*oxide*(openland and 1 or .24)
                            local leaf_g=.14+sun*.25+.050*moisture
                            local leaf_b=.17+sun*.055+frost*.07-.055*near
                            local rough=(strata*.052+stroke*.021*exposure)*(near*.61+.39)
                            lr=leaf_r+(stone_r-leaf_r)*exposure+rough
                            lg=leaf_g+(stone_g-leaf_g)*exposure+rough
                            lb=leaf_b+(stone_b-leaf_b)*exposure+rough
                            -- Cool distance without whitening near surfaces or
                            -- hiding the crest and shadow boundary in a blur.
                            haze=unit(haze+.22*(1-near)-.10*near)
                        end
                        if arid then
                            -- Broad bevels and broken strata, with better
                            -- separation between the lit rim and shaded face.
                            local depth=unit(below*4.4)
                            local joint=mottle(v*(19+depth*8)+depth*.36,y*9,salt+plane*149)
                            local crumb=mottle(v*31+joint*.44,below*47+joint*.72,salt+509)
                            local bands=unit((crumb+.24*strata-.09)*4.8)
                            local cut=unit((.14-abs(joint))*3.9)*depth
                            local light=unit(face*.63+rim*.27+shaft*.18-cut*.23+crumb*.19)
                            local shelf=bands*(.19+light*.23)
                            lr=.28+light*.47+heat*.044+shelf*.25+strata*.053
                            lg=.146+light*.33+shelf*.20+strata*.045
                            lb=.113+light*.22+shelf*.17+strata*.050
                        elseif boreal then
                            local snow=unit((frost*.84+rock*.39+rim*.55-below*2.7-.41)*2.65)
                            local ice_light=.55+face*.26
                            lr,lg,lb=lr+(ice_light-lr)*snow,lg+(ice_light+.10-lg)*snow,lb+(ice_light+.20-lb)*snow
                        end
                        if ravine_style then
                            local distance=(3-plane)*.5
                            local belt=unit(1-abs(x-open)*aspect*1.52)
                            local veil=unit(1-abs(y-(.491+gully*.021+seam*.012))*8)
                            haze=unit(haze+veil*(.12+distance*.21)*(.36+valley_air*.64)*belt)
                            local cold=distance*(.34+valley_air*.36)
                            local backlight=shaft*veil*(.19+distance*.78)
                            lr=lr+(r*(.78+cold*.21)+backlight*.133-lr)*haze
                            lg=lg+(g*(.90+cold*.13)+backlight*.139-lg)*haze
                            lb=lb+(b*(.97+cold*.23)+backlight*.120-lb)*haze
                        elseif close then
                            lr,lg,lb=lr+(r*.95+shaft*.045-lr)*haze,
                                lg+(g*.96+shaft*.031-lg)*haze,lb+(b*.99-lb)*haze
                        else
                            lr,lg,lb=lr+(r*.84-lr)*haze,lg+(g*.88-lg)*haze,lb+(b*.88-lb)*haze
                        end
                        r,g,b=r+(lr-r)*cover,g+(lg-g)*cover,b+(lb-b)*cover
                    end
                end
            end
            local bank=c.bank+strata*.0045
            local grade,terrain_sun,ledge,talus
            if composition then
                bank,grade,terrain_sun,ledge,talus=Composition.bank(composition,x,open,w,channel_top,strata,
                    terrain_depth,terrain_bend,terrain_cut,terrain_shelf)
                bank=bank+strata*.013
            elseif arid then
                bank=bank-.057+sin(v*4+phase)*.036
            end
            local land=unit((bank-y)*height)
            local escarp,backslab,gully_shade,stone_bench
            if recipe.alpine and projected then
                -- The near valley is cut into bedrock. A terrace is one
                -- connected ground surface: the same field moves the bank
                -- outline and lays out its faces, shaded breaks and talus.
                local dist=abs(x-open)
                local wall=unit((dist-w*.68)/max(.04,w*3.2))
                local reach=unit((channel_top-y)/channel_top)
                local sidebank=x<open and -1 or 1
                local traverse=dist/max(.15,w+.16+reach*.095)
                local offset=mottle(v*7.1+y*2.7,salt*.001+phase,salt+547)
                local fracture=mottle(v*16.1+y*17.9,phase+y*13.4,salt+1807)
                local bed=mottle(v*3.72+sidebank*y*1.6,y*6.37+phase,salt+1237)
                local folded=traverse*(1.09+sidebank*.11)+bed*.47
                    +offset*.42+fracture*.093+terrain_bend*.22
                local bedrock=unit((wall*.58+reach*.32+bed*.39-.27)*2.65)
                local lip1=unit(1-abs(folded-(.81+reach*.17))*5.0)
                local lip2=unit(1-abs(folded-(1.64-reach*.15))*5.6)
                local lip=max(lip1*(.60+unit(.45+offset*1.6)*.40),
                    lip2*unit(.55+bed*1.18+fracture*.71))
                escarp=lip*bedrock
                backslab=unit((lip*.54+bed*.86+traverse*.12-.10)*2.1)*bedrock
                gully_shade=unit((.14-bed+fracture*.46-lip*.48)*3.25)*wall
                stone_bench=folded
                local joggle=(offset*.085+fracture*.062)*wall+escarp*.049
                local recess=unit(1-dist/max(.10,w*2.8))
                local apron=unit((bank+joggle+wall*.032-recess*.046-y)*31)
                local surface=profile.rows[j]
                local ground=surface and unit((surface[1]-.46)*2.65+(.39-y)*1.46) or 1
                land=apron*apron*(3-2*apron)*ground
            end
            if land>0 then
                local damp=unit(1-abs(x-open)/(w*2.7+.05))
                local d=unit((bank-y)*3.2)
                local patch=mottle(v*(9+6*d),y*(15+14*d),salt+173)
                local moss=unit((patch+.28*strata+.13+moisture*.21)*2.7)*(.48+life*.52)
                local shear=sin(v*31+phase+y*22+patch*4)
                local lit=unit(.58+shaft*.34+shear*.17+patch*.17)
                local strata_edge=unit((patch+strata*.21-.18)*5)*d
                local grit=(strata*.12+seam*.040)*(.53+.47*d)
                local clay=.4+.2*(1-moisture)+strata_edge*.16
                local lr=(clay+(.22-clay)*moss)*lit+grit+shaft*.050-damp*.031
                local lg=(.26+(.42-.26)*moss)*lit+grit+shaft*.048-damp*.027
                local lb=(.18+(.11-.18)*moss)*lit+grit+shaft*.022+damp*.018
                if arid then
                    -- Wind aligns the sand: broad dune faces, a short
                    -- lee slope and fine ripples fading into the distance.
                    local wind=(1-y)^2*7.9+side*v*(1.9+d*.52)+patch*.13
                    local roll=sin(wind+phase*.57+sin(v*4.1+weather)*.76)
                    local lee=unit((roll-.56)*2.6)*unit((d+.12)*1.24)
                    local slope=unit(.54+sin(wind+phase*.57+1.23)*.27+shaft*.35-lee*.47)
                    local ripples=sin(wind*16+weather+patch*.82)*d*.018
                    local grit=strata*.031+seam*.021+ripples
                    local mineral=unit(patch*.54+moisture*.30+.32)
                    lr=.27+slope*.47+mineral*.11+grit
                    lg=.138+slope*.37+mineral*.095+grit
                    lb=.085+slope*.28+mineral*.075+grit
                elseif boreal then
                    -- Snow belongs on cold exposed patches, not all surfaces.
                    local cover=unit((frost*.73+patch*.47+strata*.57-damp*.11-.31)*4.3)
                    local ice_light=.48+lit*.31+grit*.77
                    lr,lg,lb=lr+(ice_light-lr)*cover,lg+(ice_light+.085-lg)*cover,lb+(ice_light+.17-lb)*cover
                end
                if openland then
                    local thatch=unit(.47+patch*.82+strata*.23)*recipe.growth
                    local warm=recipe.dryness
                    local rib=sin(v*12.7+y*26+patch*1.3+phase)
                    local crust=unit((patch*.69+rib*.23+seam*.37-.32)*3.1)
                    local apron=unit(1-abs(x-open)/(w*2.7+.033))*unit((bank-y)*2.8)
                    local slate=(crust*.17+strata*.039)*(1-apron*.66)
                    local face=unit(lit*.87+rib*.13+shaft*.21)
                    lr=.28+face*(.26+warm*.14)+grit*.63-thatch*.17-damp*.059-slate*.46
                    lg=.18+face*(.22+warm*.10)+grit*.53+thatch*.066+slate*.30
                    lb=.13+face*.16+grit*.42-thatch*.068+slate*.57+apron*.075
                    if steppe then
                        local straw=unit((patch*.91+strata*.45-.23)*2.6)*(.25+life*.49)
                        local rime=unit((recipe.frost+crust*.24-strata*.34-.17)*2.4)*(.31+face*.26)
                        lr=lr*(.84+straw*.12)+rime*.21
                        lg=lg+straw*.12+rime*.23
                        lb=lb+slate*.12+rime*.29
                    end
                end
                if ravine_style then
                    -- Near-bank soil stays shaded under mature crowns;
                    -- a few warm rock shelves catch light, the whole bank
                    -- no longer reads as a single orange sheet.
                    local canopy=unit((moss*.84+.30*patch-.28)*2.1)*life
                    local gravel_cut=unit((seam*.68+patch*.65-.36)*2.6)*(1-canopy)*elevation
                    local bounce=unit(.14+shear*.18+shaft*.78)
                    lr=lr*(1-canopy*.67)+gravel_cut*(.079+bounce*.24)
                    lg=lg*(1-canopy*.30)+gravel_cut*(.051+bounce*.12)
                    lb=lb+canopy*.075+gravel_cut*.088
                end
                if composition then
                    -- Soil settles on the sheltered floor, exposed faces
                    -- show the same bands as the banks; growth diminishes
                    -- on the cut. Rock, grass and sediment meet at one edge.
                    local cover
                    if openland then
                        cover=unit((moisture*.62+.29+patch*.47)*recipe.growth)*(1-ledge*.79)
                    else
                        local shelter=unit(1.16-grade*.42+patch*.39-ledge*.29)
                        cover=unit((moisture*.79+.19+patch*.36)*(.68+life*.95)*shelter)
                    end
                    local stone=unit(ledge*.83+talus*.39)
                    local gain=.70+solar*.26
                    local light=unit(terrain_sun*.88+shaft*.32)
                    local oxide=recipe.geology.oxide
                    local dust=unit((1-grade)*.66+patch*.28)
                    local noise=seam*(.031+.021*grade)*(1-terrain_depth*.68)+strata*.043
                    local soil_r=(.27+oxide*.15+light*.23+dust*.061)*gain
                    local soil_g=(.18+oxide*.075+light*.20+dust*.073)*gain
                    local soil_b=(.14+light*.153+dust*.066)*gain
                    local veg_r=.057+light*.15+oxide*.049
                    local veg_g=.147+light*.29
                    local veg_b=.055+light*.103
                    if steppe then
                        -- Seeded carpets follow sheltered swales and windward ribs;
                        -- bare, rocky slopes interrupt rather than blanket the grass.
                        local swale=unit(.53+patch*.82+strata*.34-grade*.56)
                        local ribbon=unit(.55+seam*.94+patch*.38)
                        local stubble=swale*(.24+recipe.growth*.67)*(.70+ribbon*.30)
                        local rime=unit((frost*.76+strata*.44-grade*.27-.19)*2.5)
                            *unit(.76-light*.57)*(.43+swale*.57)
                        cover=unit(cover+stubble*(1-stone*.71))
                        soil_r,soil_g,soil_b=soil_r*.91+rime*.17,soil_g*.99+rime*.23,soil_b+rime*.28
                        veg_r,veg_g,veg_b=.22+light*.31,.22+light*.26,.10+light*.13
                        noise=noise*(.58+grade*.20)
                        if recipe.alpine then
                            -- Coherent debris fans flow from the windward
                            -- slabs onto the sheltered valley floor. Snow
                            -- breaks on the ribs, not at a flat mask edge.
                            local lateral=(x-open)/max(.11,w+.15)
                            local silt=mottle(lateral*2.7+terrain_bend*.51, y*8.0+phase,salt+887)
                            -- Overlapping tongues of scree widen from the
                            -- pass. Their edges break on boulders and ridges,
                            -- not on a single periodic band across the card.
                            local from_pass=unit((channel_top-y)/max(.10,channel_top))
                            local flow=abs(lateral)*2.77/(.61+from_pass*.77)
                            local side_salt=lateral<0 and 123 or 271
                            local spreading=mottle(flow*2.7+terrain_bend*.61,
                                y*7.7+from_pass*1.41,salt+side_salt)
                            -- Grain is tied to the ground plane, not the
                            -- spreading coordinate: no repeated furrows.
                            local debris=mottle(v*34.7+spreading*1.7,y*29.4+phase,salt+619)
                            local grit=mottle(v*97.8+debris*2.7,y*91.0+strata*2.1,salt+1889)
                            local chute=flow+spreading*.59+silt*.35+terrain_bend*.26
                            local first=unit(1-abs(chute-.83)*1.75)
                            local second=unit(1-abs(chute-1.94)*1.13)
                            local fan=unit(.64-abs(lateral)*.12+talus*.52-grade*.20)
                            local tongue=unit(max(first,second*(.69+spreading*.43))
                                *(1+debris*.57)+spreading*.26-.16)
                            local rib=unit(tongue*1.40+debris*.81+grit*.28-.23)*fan
                            local lip=unit((debris+grit*.45+.17)*2.8)*rib
                            local hollow=unit(.43+spreading*.48+patch*.26-grade*.36-rib*.52)
                            -- Large patches of snow in the troughs, not an
                            -- even grey film. Sheltered bowls hold snow;
                            -- dark rocks define the noses of both near fans.
                            local basin=unit((1-grade)*.73-spreading*.70
                                -rib*.58+lip*.19+.16)
                            local snow_pack=frost*.82+hollow*.44+basin*.51
                                +strata*.19-silt*.32-.69
                            local drift=unit(snow_pack*6.4)*(1-rib*.91)
                            local sunward=unit(light*.85+shaft*.46+spreading*.42-grade*.25-.08)
                                *(.50+solar*.50)
                            local shade=unit((1-sunward)*.46+rib*.34+grade*.20)
                            local edge=unit(1-abs(snow_pack-.05)*13.2)*unit(.61+spreading)*sunward
                            local snow=.36+sunward*.46+rime*.067+edge*.15+grit*.073
                            local slate=.109+light*.29+rib*.15+silt*.20+lip*.11
                                +debris*(.14+rib*.14)+grit*(.054+lip*.052)-shade*rib*.094
                            local diffuse=shade*(.081+.039*terrain_depth)*sky_fill
                            soil_r=(slate*(.88+oxide*.33)+diffuse*sky_r)*(1-drift)
                                +(snow*key_r+diffuse*sky_r)*drift
                            soil_g=(slate*(.94+oxide*.075)+diffuse*sky_g)*(1-drift)
                                +(snow*key_g+.031+diffuse*sky_g)*drift
                            soil_b=(slate*(1.16-oxide*.27)+diffuse*sky_b)*(1-drift)
                                +(snow*key_b+.065+diffuse*sky_b)*drift
                            if escarp then
                                -- Different materials on the terrace floor,
                                -- cleaved face and apron. Cooler bounce on
                                -- the shaded side keeps the fracture visible.
                                local litface=unit(shaft*.51+light*.61+.17)
                                local split=mottle(v*26+y*4.8,stone_bench*11.2+phase,salt+721)
                                local lamina=unit(1-abs(split+grit*.22-.071)*6)
                                local plate=unit(backslab*(.66+lamina*.34))
                                local cut=escarp*unit(.37+gully_shade*.54+split*.27)
                                local base=.15+litface*.27+lamina*.059
                                    +split*.08-grit*.040-cut*.086
                                local snowedge=unit((frost*.76+gully_shade*.55+basin*.33
                                    -escarp*.60-.49)*4.7)*plate
                                local chill=unit(frost*1.63+(1-recipe.heat)*.44)
                                local warm=(1-chill)*(.54+oxide*.46)
                                soil_r=soil_r+(base*(.79+oxide*.43)+warm*.053-soil_r)*plate+snowedge*.28
                                soil_g=soil_g+(base*.96+warm*.027-soil_g)*plate+snowedge*.37
                                soil_b=soil_b+(base*(.89+chill*.28)+chill*.028-soil_b)*plate+snowedge*.42
                                soil_r,soil_g,soil_b=soil_r*(1-cut*.19),soil_g*(1-cut*.14),soil_b*(1-cut*.08)
                                cover=cover*(1-plate*.88)
                            end
                            stone=stone*(.38+rib*.48)*(1-drift)
                            cover=cover*(1-drift*.95)*(1-rib*.75)*.26
                            noise=noise*.20
                            veg_r,veg_g,veg_b=.16+light*.21,.19+light*.19,.14+light*.14
                        elseif recipe.cold then
                            local wind=mottle(v*4.8+terrain_depth*.84,y*6.6+terrain_bend*.31,salt+193)
                            local drift=unit((frost*.58+wind*.57+patch*.19-grade*.42
                                -talus*.23+.13)*3.15)
                            local crust=unit(.42+light*.40)
                            soil_r=soil_r+(crust*.89-soil_r)*drift
                            soil_g=soil_g+(crust*.99-soil_g)*drift
                            soil_b=soil_b+((crust+.077)-soil_b)*drift
                            cover=cover*(1-drift*.91)*.86
                            noise=noise*.37
                            veg_r,veg_g,veg_b=.18+light*.33,.22+light*.23,.11+light*.12
                        end
                    end
                    if boreal_relief then
                        local sheltered=unit((.48-grade*.53+patch*.33+talus*.29)*1.45)
                        local drift=unit((frost*.74+sheltered*.49+strata*.23-.54)*2.55)
                        local cool=.39+light*.40
                        soil_r=soil_r+(cool*.88-soil_r)*drift
                        soil_g=soil_g+(cool*.97-soil_g)*drift
                        soil_b=soil_b+(cool+.064-soil_b)*drift
                        cover=cover*(1-drift*.67)
                        noise=noise*.65
                    end
                    lr=soil_r+(veg_r-soil_r)*cover+stone*(.12+light*.12)+noise
                    lg=soil_g+(veg_g-soil_g)*cover+stone*(.077+light*.13)+noise
                    lb=soil_b+(veg_b-soil_b)*cover+stone*(.11+light*.11)+noise
                    local air=terrain_depth*.25
                    lr,lg,lb=lr+(r-lr)*air,lg+(g-lg)*air,lb+(b-lb)*air
                end
                local veil=unit(1-d)*mist*(recipe.alpine and .21 or .36)
                lr,lg,lb=lr+(r-lr)*veil,lg+(g-lg)*veil,lb+(b-lb)*veil
                r,g,b=r+(lr-r)*land,g+(lg-g)*land,b+(lb-b)*land
            end
            local foreground=c.foreground
            if foreground and y<foreground[1]+1/height then
                local crown,t,bend,joint,shoulder=foreground[1],foreground[2],foreground[3],foreground[4],foreground[5]
                -- Preserve the projected channel, including the wet
                -- profile's wider foreground. The lip can be crisp where
                -- it is nearest the viewer, but the toe joins the scree.
                local safe=unit((abs(x-open)-w*(wet and 1.28 or 2.46)-.017)*29)
                local alpha=unit((crown-y)*height+.50)*safe*unit((1-t)*5.5)
                local depth=unit((crown-y)/max(.10,crown))
                local chip=mottle(v*38.0+depth*.79,y*42.1+bend*.95,salt+729)
                local grain=mottle(v*105.3+chip*.86,y*115.7,salt+397)
                local fracture=mottle(v*10.4+bend*.7,y*8.6+joint*.63,salt+1193)
                local fold=depth*(2.9+elevation*.76)+depth*depth*.68+bend*.87+joint*.32+chip*.16
                local bed=fold-floor(fold)
                local ledge=unit((.40-bed+fracture*.23)*6.7)
                local shelf=ledge*unit(.56+joint+chip*.61+fracture*.49)
                local seamshade=unit(1-abs(bed-.47+fracture*.11)*6.9)
                local lithic=unit(.42+shelf*.28+shaft*.32+(shoulder and .07 or -.03)
                    +joint*.52+chip*.28+grain*.19-seamshade*.21)*(.63+solar*.37)
                local warm=recipe.geology.oxide
                local frost_lip=unit((frost*.84+bend*.49+joint*.36+.13-depth*2.9)*4.4)
                    *unit(.58+shelf*.38+chip*.53)
                local reflect=unit((.78-depth)*.16+seamshade*.055)*sky_fill
                local stone_r=.068+lithic*(.35+warm*.21)+reflect*sky_r
                local stone_g=.087+lithic*(.37+warm*.077)+reflect*sky_g
                local stone_b=.117+lithic*(.45-warm*.095)+reflect*sky_b
                local snow=.41+shaft*.38+shelf*.092+grain*.08
                local lr=stone_r+(snow*key_r-stone_r)*frost_lip
                local lg=stone_g+(snow*key_g+.031-stone_g)*frost_lip
                local lb=stone_b+(snow*key_b+.072-stone_b)*frost_lip
                r,g,b=r+(lr-r)*alpha,g+(lg-g)*alpha,b+(lb-b)*alpha
            end
            if openland and not wet and y<channel_top then
                -- A dry wash is a bed with eroded edges, never an even
                -- path painted to the far bend. Feed occasional dark
                -- forked deposits from the same material as the bank.
                local cover,mud=Geology.wash(x,y,open,w,channel_top,side,
                    unit(.38+strata*.67+seam*.58),moisture,phase)
                if cover>0 then
                    local silt=unit(.39+strata*.64+seam*.41)
                    local lr=.48+silt*.12-mud*.14
                    local lg=.33+silt*.092-mud*.107
                    local lb=.20+silt*.12+mud*.022
                    if recipe.alpine then
                        -- A dry highland channel is an irregular string
                        -- of deposits, leaving local ground between pools.
                        local lateral=(x-open)/max(.008,w)
                        local broken=mottle(v*11.7+lateral*1.4,y*37.4+phase,salt+493)
                        local stones=mottle(v*42.1,y*58.2+strata*2.3,salt+661)
                        local bar=unit((broken*.93+strata*.57+stones*.39-.13)*3.4)
                        local wet_patch=unit(.42+moisture*.41+mud*.30-broken*.53)
                        cover=cover*(.19+bar*.61+wet_patch*.10)
                        local slate=.23+silt*.15-wet_patch*.091+stones*.103+shaft*.038
                        lr,lg,lb=slate*.88,slate*1.01,slate*1.15
                    elseif steppe then
                        -- Cold sediment and clumped grasses break up the
                        -- channel edge instead of a bright continuous stripe.
                        cover=cover*(.45+unit(.43+strata*.62+seam*.73)*.51)
                        lr,lg,lb=lr*.76,lg*.92,lb*1.14
                    end
                    r,g,b=r+(lr-r)*cover,g+(lg-g)*cover,b+(lb-b)*cover
                end
            elseif arid and y<channel_top then
                -- A seasonal wash is braided mineral sediment, not a road
                -- or a water surface dyed brown. Banks bleed into the sand.
                local d=unit((channel_top-y)/channel_top)
                local flood=w*(.94+.56*strata)
                local u=(x-open+(strata-.1)*w*.19)/max(.002,flood)
                local fan=unit(1.11-abs(u))*unit((channel_top-y)*16)
                if fan>0 then
                    local braid=sin(u*18+y*23+strata*2.7)*.5+.5
                    local plume=unit(.53+strata*.51+braid*.21+seam*.12)
                    local salt_skin=unit((salt_dry*.55+strata*.46+braid*.23-.38)*2.1)*d
                    local lr=.48+plume*.27+salt_skin*.14
                    local lg=.29+plume*.17+salt_skin*.22
                    local lb=.16+plume*.13+salt_skin*.21
                    local cover=unit(fan*1.17)*(.56+plume*.39)
                    r,g,b=r+(lr-r)*cover,g+(lg-g)*cover,b+(lb-b)*cover
                end
            elseif y<channel_top then
                local edge=abs(x-open)-w*(1+.11*strata)
                local channel=unit(.5-edge*width*.85)*unit((channel_top-y)*38)
                local d=unit((channel_top-y)/channel_top)
                local shelf=.0025+w*.17
                local gravel=unit(1-abs(edge-shelf*.57)/(shelf+.003))*unit((channel_top-y)*35)
                local face=unit(.56+side*(x<open and .30 or -.30)+strata*.58)
                local bank_grit=unit(.5+strata*1.14+seam*.54)
                local wet_edge=unit(1-max(0,edge)/max(.002,shelf*.70))
                local sand=.24+.17*face+.14*strata+shaft*.135
                local wetland=moisture*bank_grit*(1-wet_edge*.72)
                local sr,sg,sb=sand*(1-wet_edge*.32),
                    sand*(.79-wet_edge*.21)+wetland*.061,sand*(.57-wet_edge*.06)
                r,g,b=r+(sr-r)*gravel*.90,g+(sg-g)*gravel*.90,b+(sb-b)*gravel*.90
                if channel>0 then
                    local ripple=unit(sin(y*207+sin(v*39+y*22)*1.1+weather)*.58-.36)
                        *unit(.66+strata*1.1)
                    local depth=unit(-edge/(w*.67+.006))
                    local reflection=shaft*unit(.27+strata*.76+ripple*.50)
                    local spray=unit(1-abs(edge)*width*.75)*ripple*(.25+d*.75)
                    local lr,lg,lb=.46+strata*.064,.39+strata*.072,.25+strata*.050
                    if wet then
                        local bottom=unit(1-depth*2.7)*bank_grit
                        local flow=unit((ripple+.21)*(1+strata*.40))
                        lr=.112-depth*.070+flow*.092+reflection*.24+spray*.19+bottom*.117
                        lg=.302-depth*.099+flow*.155+reflection*.25+spray*.24+bottom*.078
                        lb=.284+depth*.070+flow*.15+reflection*.27+spray*.19-bottom*.069
                        if close then
                            -- Reflected canopy darkens the outside of the bend;
                            -- light falls through to the gravel on the inner shelf.
                            local mirror=unit(.64+(x-open)*side/(w+.004)*.54)
                            local bright=unit(.31+solar*.72+shaft*.24)
                            local caustic=unit(.47+strata*.53+seam*.40+ripple*.72)
                            local shallow=unit(1-depth*1.72)*bright
                            local leaf=mirror*unit(.47+seam*.39+strata*.18)
                            lr=lr*(1-leaf*.33)+shallow*caustic*.095
                            lg=lg*(1-leaf*.24)+shallow*(.12+caustic*.14)
                            lb=lb*(1-leaf*.37)+shallow*(.052+caustic*.14)
                            if ravine_style then
                                local light_gap=unit(1-abs(x-open)/(.013+w*.94))
                                local bend=unit((strata+.23*seam-.25)*1.77)
                                local glade=light_gap*bend*(.30+solar*.70)
                                lr=lr+glade*.051
                                lg=lg+glade*.19
                                lb=lb+glade*.096
                                if hero then
                                    local bank=unit(.58+side*(x-open)/(w+.006)*.65)
                                    local reflection=unit(1-abs(y-hero.y)*5.7)*bank*(.56+.44*seam)
                                    local sparkle=reflection*ripple*shaft
                                    lr=lr*(1-reflection*.23)+sparkle*.023
                                    lg=lg*(1-reflection*.15)+sparkle*.069
                                    lb=lb*(1-reflection*.27)+sparkle*.032
                                end
                            end
                        end
                        if boreal then
                            local sheet=unit((frost*.91+bottom*.33+strata*.51-depth*.18-.42)*3.1)
                            local trapped=unit(.42+strata*.83+seam*.51)
                            lr,lg,lb=lr+(.32+trapped*.31-lr)*sheet,lg+(.51+trapped*.18-lg)*sheet,
                                lb+(.69+trapped*.15-lb)*sheet
                        end
                    end
                    r,g,b=r+(lr-r)*channel,g+(lg-g)*channel,b+(lb-b)*channel
                end
            end
            cloth[j*width+i+1]=pixel(r*gain,g*gain,b*gain)
        end
        pause()
    end
    local function blend(x,y,r,g,b,a)
        if x<0 or y<0 or x>=width or y>=height or a<=0 then return end
        local idx=y*width+x+1
        local br,bg,bb=cloth[idx]:byte(1,3)
        cloth[idx]=pixel(br/255+(r*gain-br/255)*a,bg/255+(g*gain-bg/255)*a,bb/255+(b*gain-bb/255)*a)
    end
    if not arid and not openland and trees==nil then trees=load_elements("trees",{"ridgewood","fernwood"}) end
    if not arid and not openland and undergrowth==nil then undergrowth=load_elements("undergrowth",{"shale","silverfrond"}) end
    if boreal and conifers==nil then conifers=load_elements("boreal",{"firs","canopy"}) end
    local botanical=not boreal and not openland and trees
    -- Contact is a property of the seeded bank under the specimen, not
    -- an opaque oval asset on top of it. Follow the reach across rows,
    -- preserve its shoreline, and modulate the current ground material.
    local function root_contact(q,w,activity)
        local range=max(2,min(w*.29,q.h*.44))
        local depth=max(1,q.h*.081)
        for y=max(0,floor(q.y-depth*1.6)),min(height-1,floor(q.y+depth*.84)) do
            pause()
            local v=(y+.5-q.y)/depth
            local river,breadth=course((y+.5)/height)
            local cx=q.x-side*v*range*.14
            for x=max(0,floor(cx-range)),min(width-1,floor(cx+range)) do
                local u=(x+.5-cx)/range
                local edge=abs((x+.5)/width-river)-breadth
                if edge>0 then
                    local core=unit(1-u*u-(v+.23)^2*.62)
                    local grain=mottle(x/width*48,y/height*92,salt+1799)
                    local taper=unit(edge*width*.66)
                    local dark=core^2*(.48+grain*.14)*activity*taper
                    local moss=core*(1-core)*grain*moisture*life*activity*taper
                    local i=y*width+x+1
                    local r,g,b=cloth[i]:byte(1,3)
                    cloth[i]=pixel(r/255*(1-dark)+moss*.21,
                        g/255*(1-dark*.89)+moss*.36,b/255*(1-dark*.81)+moss*.08)
                end
            end
        end
    end
    local function composite_element(q,source,mirror,haze,tint,shadow)
        local sh,sw=source.height,source.width
        local h=q.h
        local w=h*(sw/sh)*width/height/aspect*q.v
        local anchor=q.anchor or .49
        local left=q.x-w*anchor
        local form=q.form
        local rx,ry=w*.78,max(1,h*.11)
        local length=min(h*.97,w*1.45)
        if shadow>0 then
            for y=max(0,floor(q.y-ry*1.9)),min(height-1,floor(q.y+ry)) do
                pause()
                local dy=(y-q.y)/ry
                local open,river=course((y+.5)/height)
                local cx=q.x-side*(.40-dy*.27)*length
                if form then cx=cx+form.bend*w*.54 end
                for x=max(0,floor(cx-rx)),min(width-1,floor(cx+rx)) do
                    if abs((x+.5)/width-open)>river then
                        local dx=(x-cx)/rx
                        local shade=unit(1-dx*dx-(dy+.45)^2*.46)
                        local stipple=.86+fleck(x,y,salt+871)*.24
                        blend(x,y,arid and .139 or .060,arid and .073 or .094,arid and .057 or .069,
                            shade*(.31+solar*.33)*stipple*shadow)
                    end
                end
            end
        end
        if projected and q.root then root_contact(q,w,q.root) end
        local cast=sunfield(q.x/width,q.y/height)*solar
        local src=source.buffer
        for y=max(0,floor(q.y)),min(height-1,floor(q.y+h)-1) do
            pause()
            local v=unit((y+.5-q.y)/h)
            local blend_base=q.soft_base and unit(v/q.soft_base) or 1
            local sy=v*(sh-1)
            local iy=floor(sy);local dy=sy-iy
            local row,next_row=iy*sw,min(sh-1,iy+1)*sw
            local row_width,row_left=w,left
            if form then
                local crown=unit((v-.24)*2)
                local flare=crown*(1-.67*v)
                row_width=w*(1+form.shoulder*flare-form.pull*v*v)
                row_left=q.x+w*form.bend*v*v-row_width*anchor
            end
            for x=max(0,floor(row_left)),min(width-1,floor(row_left+row_width)-1) do
                local u=unit((x+.5-row_left)/row_width)
                local sx=(mirror and 1-u or u)*(sw-1)
                local ix=floor(sx);local dx=sx-ix
                local k,l=(row+ix)*4+1,(next_row+ix)*4+1
                local step=ix<sw-1 and 4 or 0
                local r1,g1,b1,a1=src:byte(k,k+3)
                local r2,g2,b2,a2=src:byte(k+step,k+step+3)
                local r3,g3,b3,a3=src:byte(l,l+3)
                local r4,g4,b4,a4=src:byte(l+step,l+step+3)
                local p,s,t,u=(1-dx)*(1-dy),dx*(1-dy),(1-dx)*dy,dx*dy
                local a=(a1*p+a2*s+a3*t+a4*u)*blend_base/255
                if a>.01 then
                    local r,g,b=(r1*p+r2*s+r3*t+r4*u)*blend_base/255,
                        (g1*p+g2*s+g3*t+g4*u)*blend_base/255,
                        (b1*p+b2*s+b3*t+b4*u)*blend_base/255
                    local front=1-haze
                    local i=y*width+x+1
                    local br,bg,bb=cloth[i]:byte(1,3)
                    local rim=unit(.52+side*((x+.5-row_left)/row_width-.5)*.51+sy/sh*.50)*cast
                    local canopy=1
                    if form then
                        -- Ambient occlusion on the base, local side light
                        -- on the irregular crown, not a second sun baked in.
                        canopy=(.74+unit(v*3.1)*.26)*form.shade
                    end
                    cloth[i]=pixel(br/255*(1-a)+gain*(r*front*(tint+rim*.48)*canopy+a*haze*.26),
                        bg/255*(1-a)+gain*(g*front*(.89+moisture*.14+rim*.39)*canopy+a*haze*.41),
                        bb/255*(1-a)+gain*(b*front*(.95+rim*.22)*canopy+a*haze*.47))
                end
            end
        end
        return left,w
    end
    -- The waterfall lip and both connected walls are baked from a continuous
    -- profile at the target raster size, not from a stretched terrace sprite.
    -- The profile determines outline, projected ledges, shadow and lithology.
    local function composite_falls_shelf(q,aspect_ratio,mirror,shoulder,haze)
        local h=q.h
        local w=h*aspect_ratio*width/height/aspect*q.v
        local left=q.x-w*.49
        local phase_salt=salt+(shoulder and 917 or 617)
        local du=1/max(w,1)
        local edge_aa=max(du,1/h)
        local drift=.126+elevation*.057
        local profiles={}
        -- A few faults displace the same beds at every height. Their widths
        -- and displacement come from the region seed, rather than equal bands.
        local slip_a=.20+mottle(1.7,2.1,phase_salt)*.21
        local slip_b=.55+mottle(3.2,1.3,phase_salt)*.18
        local slip_c=.79+mottle(7.5,8.1,phase_salt)*.17
        local function profile(u)
            local swell=mottle(u*4.5,1.9,phase_salt)
            local blocks=mottle(u*13.4,8.2,phase_salt)
            local chips=mottle(u*37.8,5.3,phase_salt)
            local fall=mirror and .57 or .43
            local wing=(mirror and 1-u or u)
            local a1=unit((wing-slip_a)*32)
            local a2=unit((wing-slip_b)*25)
            local a3=unit((wing-slip_c)*29)
            local fractured=a1*.062-a2*.055+a3*.052
            local notch=max(0,1-abs(u-fall)*17)*.016
            local cap=.951-drift*.71*wing-fractured-notch+swell*.065+blocks*.028+chips*.015
            local step1=.676-.104*wing-fractured*1.21+swell*.067+blocks*.035
            local step2=.368+.02*wing-fractured*.68+swell*.101+blocks*.036
            local exposure=mottle(wing*6.9,4.7,phase_salt+1471)
            local outer=unit(wing*8.6)*unit((1-wing)*7.2)
            local breakup=unit(.25+outer*.57+exposure*1.12)
            local block_face=unit(.71-wing*.27+a1*.19-a2*.32+a3*.07)
            return cap,step1,step2,blocks,breakup,block_face
        end
        -- Cache only the small integer lattices shared across neighboring
        -- pixels. Fine detail is sampled as before; no raster is rescaled.
        local function lattice(noise_salt)
            local rows={}
            local function at(ix,iy)
                local row=rows[iy]
                if not row then row={}; rows[iy]=row end
                local value=row[ix]
                if value==nil then
                    value=fleck(ix,iy,noise_salt)
                    row[ix]=value
                end
                return value
            end
            return function(x,y)
                local ix,iy=floor(x),floor(y)
                local dx,dy=x-ix,y-iy
                dx,dy=dx*dx*(3-2*dx),dy*dy*(3-2*dy)
                local a,b,c,d=at(ix,iy),at(ix+1,iy),at(ix,iy+1),at(ix+1,iy+1)
                return (a+(b-a)*dx)*(1-dy)+(c+(d-c)*dx)*dy
            end
        end
        local joint_field=lattice(phase_salt+293)
        local warp_field=lattice(phase_salt+811)
        local fluting=lattice(phase_salt+199)
        local streak_field=lattice(phase_salt+911)
        local function ledge(d,reach)
            -- Narrow lit lip and a shallow occlusion below it.
            return unit(1-abs(d-.005)/reach)*.32
                -unit(1-abs(d+.018)/(.021+reach))*.23
        end
        local x0=max(0,floor(left-w*.04))
        local x1=min(width-1,math.ceil(left+w*1.04))
        for x=x0,x1 do
            local u=(x+.5-left)/w
            local a,b,c,j,broken,face=profile(u)
            profiles[x]={u,a,b,c,j,broken,face,max(0,.15-min(u,1-u))*.70}
        end
        local exposed=.60+solar*.28
        for y=max(0,floor(q.y)),min(height-1,math.ceil(q.y+h)-1) do
            pause()
            local v=(y+.5-q.y)/h
            local alpha_fade=unit(v/.155)
            local apron=unit((.49-v)*2.5)
            local air=haze*(.61+v*.36)
            local flank=v*(mirror and 4.1 or -4.1)
            for x=x0,x1 do
                local p=profiles[x]
                local u,top,shelf1,shelf2,block,broken,face=p[1],p[2],p[3],p[4],p[5],p[6],p[7]
                local crown=top-v-p[8]
                if crown > -.5*edge_aa and alpha_fade>.004 then
                    local joint=joint_field(u*9.4+v*.78,v*4.8)
                    local warp=warp_field(u*6.7-v*2.9,v*4.1)
                    local ledges=(unit(1-abs(v-shelf1)*24)*.068+unit(1-abs(v-shelf2)*18)*.053)*broken
                    local left_edge=.045-apron*.105+v*.062+joint*.13-ledges
                    local right_edge=.028-apron*.046+v*.093-warp*.069-ledges*.64
                    local side_limit=min(u-left_edge,1-u-right_edge)
                    local a=unit(.5+min(side_limit,crown)/edge_aa)*alpha_fade
                    if a>.004 then
                        local folded=u*16+flank+warp*3.1+joint
                        local fluted=fluting(folded,v*3.8)
                        local flute_next=fluting(folded+.11,v*3.8)
                        local fracture=mottle(u*41+warp*3.7-v*6.5,v*12.9+joint*1.27,phase_salt+103)
                        local chisel=mottle(u*89+warp*3.6-v*11,v*30+joint*1.61,phase_salt+2711)
                        local grain=mottle(u*172+warp*1.6,v*116,phase_salt+227)
                        local strata=v*(33+elevation*8)+(mirror and 1-u or u)*3.1+warp*1.62+joint*.85
                        local bedding=sin(strata*6.2831853)
                        local flake=sin((strata+.26*fracture)*13.93)
                        local lips=ledge(v-shelf1,.014)*broken+ledge(v-shelf2,.027)*(.31+broken*.64)
                            +ledge(v-top,.012)*(.41+face*.38)
                        local fissure=unit((-.15-fluted-fracture*.28-joint*.26)*5.3)
                        local ridge=unit(.15+face*.62+block*.61
                            +joint*.54+(flute_next-fluted)*8.1+fracture*.29-fissure*.45)
                        local lit=unit((ridge-.50)*2.3)
                        local shade=.50+ridge*exposed*.69+lips+bedding*.052+flake*.020
                            +chisel*.27+grain*.22
                        local fracture_chalk=unit((.41+ridge*.56+warp*.74-fluted*.34+chisel*.42-.51)*2.15)
                        local mineral=unit(.48+warp*.85+joint*.7+fluted*.44+grain*.49+chisel*.38)
                        local shelf_moss=unit(1-min(abs(v-top),abs(v-shelf1),abs(v-shelf2))*20)
                        local streaks=streak_field(folded*2.2,v*3.7)
                        local wet_face=unit(.45+fracture*.59+fluted*.73+streaks*.62+grain*.43)
                        local moss=unit((shelf_moss*(.29+broken*.37)+wet_face*.58-.51)*3.2)*moisture*life*2.1
                        local sun_mask=lit*(.50+fracture_chalk*.50)
                        local r=(.225+mineral*.16+sun_mask*.205)*shade*(1-moss*.30)+moss*.065
                        local g=(.261+mineral*.16+sun_mask*.171)*shade*(1-moss*.18)+moss*.099
                        local b=(.278+mineral*.13+sun_mask*.099)*shade*(1-moss*.57)+moss*.023
                        blend(x,y,gain*(r*(1-air)+air*.24),gain*(g*(1-air)+air*.39),
                            gain*(b*(1-air)+air*.45),a)
                    end
                end
            end
        end
        local spring=profile(mirror and .57 or .43)
        return left,w,spring
    end
    if arid then
        if arid_assets==nil then arid_assets=load_elements("desert",{"arches","talus"}) end
        if arid_assets then
            local placement=rng:fork("valley.desert.formations.v1")
            local source=course(channel_top)
            -- Keep one legible landmark instead of repeating its
            -- silhouette along both banks. Lower plains stay open.
            local x=source+side*(.21+placement:float(-.033,.046))
            local y=.306+placement:float(-.022,.028)
            local h=.27+elevation*.31
            if elevation>.16 then
                composite_element({x=x*width,y=y*height,h=h*height,
                    v=placement:float(.98,1.24),soft_base=.07},arid_assets[1],
                    side==1,.16+(.12*(1-elevation)),.89,.56)
            end
            -- Vegetated detail enters only where the simulation reports life.
            if life>.08 then
                local parcels={}
                for i=1,2+floor(life*13) do
                    local y=placement:float(.014,.205)
                    local x,w=course(y)
                    local bank=i%2==0 and 1 or -1
                    local near=unit(1-y*3)
                    parcels[#parcels+1]={x=(x+bank*(w+placement:float(.04,.31)))*width,
                        y=y*height,h=(.064+.11*near)*height*placement:float(.57,1.18),v=placement:float(.76,1.35)}
                end
                table.sort(parcels,function(a,b) return a.y>b.y or a.y==b.y and a.x<b.x end)
                for _,q in ipairs(parcels) do
                    composite_element(q,arid_assets[2],side==1,.1,.79,.43)
                end
            end
        end
    elseif midland==nil then midland=load_elements("middle-ground",{"terrace","grove"}) end
    local falls_head,falls_foot,falls_window
    if not arid and not openland and midland then
        local placement=rng:fork("valley.landmarks.v1")
        local source=course(channel_top)
        if not boreal and basalt_asset==nil then
            local elements=load_elements("middle-ground",{"basalt-slope"})
            basalt_asset=elements and elements[1] or false
        end
        local basalt=not boreal and basalt_asset or nil
        local seep=wet and elevation>.25 and frost<.69 and (steep_drop or not basalt)
        local slope_face=basalt and not cliff_waterfall and not seep
        -- Across from the close canopy, the escarpment and water stay visible.
        local bank=cliff_waterfall and -side or side
        -- A distant flank, then the main escarpment. Bases are occluded by
        -- the middle canopy; sprites are profiles, not premade landscapes.
        if elevation>.28 then
            local x=source-bank*placement:float(.26,.35)
            composite_element({x=x*width,y=.40*height,h=(.15+elevation*.14)*height,v=1.27,soft_base=.18},
                basalt or midland[1],side==1,.56,.77,0)
        end
        local focal_falls=(ravine_style or joined_falls) and cliff_waterfall
        local cliff_y=slope_face and (.298+elevation*.048) or .338
        local cliff_h=.29+elevation*.19+(cliff_waterfall and .06 or 0)
        local x=source+bank*placement:float(.093,.125)
        if focal_falls then
            -- Ground the raised cliff at the far bank of the pool.
            cliff_y=.328
            cliff_h=cliff_h+.041+elevation*.025
            x=x-bank*.025
        end
        -- Several offset faces make a connected shelf rather than a single
        -- freestanding spike, with the ground transition behind vegetation.
        if elevation>.20 and not slope_face then
            local shoulder=x+bank*(.050+elevation*.045)
            local q={x=shoulder*width,y=(cliff_y+.022)*height,h=cliff_h*height*.84,
                v=basalt and 1.17 or 1.51,soft_base=.20}
            if cliff_waterfall then
                composite_falls_shelf(q,.89,side~=1,true,.33)
            else
                composite_element(q,basalt or midland[1],side~=1,.35,.77,0)
            end
        end
        local cliff={x=x*width,y=cliff_y*height,h=cliff_h*height,
            v=slope_face and (1.21+elevation*.45) or (1.31+elevation*.35),soft_base=.18}
        local l,w,spring
        if cliff_waterfall then
            -- Preserve the composition width of the former terrace.
            l,w,spring=composite_falls_shelf(cliff,.8047,side==1,false,.16)
        else
            l,w=composite_element(cliff,slope_face and basalt or midland[1],side==1,slope_face and .17 or .21,.85,0)
        end
        -- Seasonal spring veils only appear in wet, elevated regions.
        -- The sheet disappears into the canopy over the base.
        if cliff_waterfall then
            local toe=(cliff_y+(focal_falls and .042 or .10)*cliff_h)*height
            local crest=(cliff_y+(spring-.014)*cliff_h)*height
            local fall_x=l+w*(side==1 and .57 or .43)
            if focal_falls then
                local pool,edge=course(toe/height)
                local toward=(pool+bank*edge*.68)*width-fall_x
                local drift=max(-w*.26,min(w*.26,toward))
                falls_head,falls_foot=fall_x/width,(fall_x+drift)/width
                falls_window=.018+moisture*.017
            end
            local length=crest-toe
            for py=max(0,floor(toe-3)),min(height-1,floor(crest)+1) do
                pause()
                local t=unit((py-toe)/max(1,length))
                local tail=1-t
                local x=fall_x+side*tail*tail*w*.103
                if focal_falls then
                    x=fall_x+(falls_foot*width-fall_x)*tail*tail+sin(t*19+phase)*tail*w*.012
                end
                local stream=max(.65,w*(.034+(focal_falls and .061 or .045)*tail)*(.80+moisture*.24))
                local spread=stream+tail*w*.081
                local starts=unit(t*7+.18)*unit((1-t)*21+.18)
                for ix=max(0,floor(x-spread-1)),min(width-1,math.ceil(x+spread+1)) do
                    local q=(ix+.5-x)/stream
                    local veil=unit(1-abs(q+.53-t*.24)*1.13)
                    local thread=unit(1-abs(q-.45-tail*.37)*1.49)
                    local shadow=unit(1-abs(q+.12)*.65)
                    local texture=mottle((ix+.5)/width*431+t*.54,(py+.5)/height*103,salt+1631)
                    local shimmer=.63+.37*texture
                    local jet=unit(veil*.84+thread*.63)*starts
                    local scatter=unit(.39+solar*.43+texture*.19)
                    blend(ix,py,.080,.169,.193,shadow*starts*.43)
                    blend(ix,py,.34+veil*.47,.55+veil*.37,.63+veil*.34,jet*shimmer*scatter)
                    if focal_falls then
                        local ribbon=unit(1-abs(q+.30+sin(t*25+phase)*.12)*2.1)*starts
                        local edge_light=unit(.54+solar*.28+texture*.31)
                        blend(ix,py,.71+ribbon*.21,.86+ribbon*.12,.91+ribbon*.081,
                            ribbon*(.47+edge_light*.42))
                    end
                    -- Droplets catch the light beyond the sheet and feather
                    -- into vegetation rather than ending at a white ledge.
                    local mist=unit(1-abs(q)*.32)^2*unit(1-t*6)^2
                    local spray=mist*(.18+shimmer*.58)*(.73+solar*.27)
                    if spray>0 then blend(ix,py,.73,.84,.83,spray*.56) end
                end
            end
            if focal_falls then
                -- Spray merges into an elliptical pool at the foot and
                -- tapers into the same valley; it is not a floating stripe.
                local edge=falls_foot*width
                if joined_falls then
                    -- From the plunge pool to the seeded course: a short
                    -- branch over the bank, aligned with the same valley.
                    local start_y=(toe/height)-.074-moisture*.019
                    for py=max(0,floor(start_y*height)),min(height-1,floor(toe)) do
                        pause()
                        local yn=(py+.5)/height
                        local run=unit((yn-start_y)/max(.001,toe/height-start_y))
                        local river,bank_width=course(yn)
                        local join=(river+bank*bank_width*.81)*width
                        local cx=join+(edge-join)*run^1.35
                        local span=w*(.061+.041*moisture)*(1.02-.51*run)
                        for ix=max(0,floor(cx-span)),min(width-1,math.ceil(cx+span)) do
                            local amount=unit(1-abs(ix+.5-cx)/max(.8,span))
                            local shine=unit(.64+fleck(ix,py,salt+830)*.56)
                            blend(ix,py,.08+shine*.091,.22+shine*.21,.24+shine*.24,
                                amount*(.64+.24*run)*unit(1-run*.31))
                        end
                    end
                end
                for py=max(0,floor(toe-height*.055)),min(height-1,math.ceil(toe+height*.069)) do
                    pause()
                    local t=(py+.5-toe)/(height*.069)
                    local center=edge+side*(.32-t*.25)*w*.19
                    local radius=w*(.16+.15*unit(1-t))*moisture
                    for ix=max(0,floor(center-radius)),min(width-1,math.ceil(center+radius)) do
                        local u=(ix+.5-center)/max(1,radius)
                        local plume=unit(1-u*u-t*t)
                        local light=unit(.62+fleck(ix,py,salt+2281)*.39)
                        local foam=plume*plume*light*(.29+solar*.36)
                        blend(ix,py,.57,.79,.80,foam)
                    end
                end
            end
        elseif seep then
            local y0=(cliff_y+.18*cliff_h)*height
            local y1=(cliff_y+.79*cliff_h)*height
            local edge=l+w*(side==1 and .57 or .43)
            for py=floor(y0),min(height-1,floor(y1)) do
                pause()
                local t=unit((py-y0)/max(1,y1-y0))
                local px=edge+side*(1-t)*w*.085+sin(t*19+phase)*w*.009
                local breadth=max(.65,w*(.036+.052*(1-t))*moisture)
                local sheet=unit(t*5)*unit((1-t)*17)
                for ix=floor(px-breadth-1),floor(px+breadth+1) do
                    local d=abs(ix+.5-px)/breadth
                    local filament=unit(1-d)*(.61+fleck(ix,py,salt+461)*.37)
                    blend(ix,py,.67+filament*.24,.80+filament*.18,.82+filament*.17,
                        unit(1.05-d)*sheet*(.52+.42*filament))
                end
            end
        end
        -- Distinct forest belts near the ravine; ambient color and vertical
        -- scale increase as distance decreases, leaving a gap for the river.
        for band=2,1,-1 do
            local trees_per_bank=2+floor(life*2.7+moisture*.9)
            if boreal and not conifers then break end
            local ybase=band==2 and .401 or .329
            if ravine_style then ybase=band==2 and .426 or .315 end
            for bank_side=-1,1,2 do
                for i=1,trees_per_bank do
                    local y=ybase+placement:float(-.016,.019)
                    local open,river=course(y)
                    local dx=(i-.40)/trees_per_bank
                    local px=open+bank_side*(river+.031+dx*.53+placement:float(-.025,.025))
                    local silhouette=placement:float(.088,.153)*(1.26-band*.19)*(.84+life*.35)
                    if ravine_style then
                        local recede=band==2 and .71 or 1.06
                        silhouette=silhouette*recede*(.79+dx*.33)
                        px=open+bank_side*(river+.061+dx*.51+placement:float(-.039,.039))
                    end
                    local v,tint=placement:float(1.15,1.73),placement:float(.80,1.01)
                    local veils_falls=falls_foot and
                        abs(px-falls_foot)<falls_window+silhouette*v*.19
                    if not veils_falls then
                        composite_element({x=px*width,y=y*height,h=silhouette*height,
                                v=v,soft_base=.14},(boreal and conifers and conifers[2]) or midland[2],side==1,
                            (band==2 and (ravine_style and .62 or .43) or .234),tint,0)
                    end
                end
            end
        end
    end
    local function stone(cx,cy,radius,distance,shape)
        local rx=max(1,radius*width/height/aspect)
        local ry=max(.8,radius*.48)
        for y=max(0,floor(cy-ry-1)),min(height-1,floor(cy+ry+1)) do
            pause()
            for x=max(0,floor(cx-rx-1)),min(width-1,floor(cx+rx+1)) do
                local u,v=(x-cx)/rx,(y-cy)/ry
                local facet=abs(u+.17*v)+abs(v*.76-u*.19)
                local rough=fleck(x,y,salt+shape)
                local a=unit((1-facet+rough*.13)*min(rx,ry)*1.35)
                if a>0 then
                    local bedding=(v+u*.36+shape)%1
                    local lit=unit(.47+v*.35+(sun-.5)*u+rough*.27)
                    local grit=(bedding<.16 and -.08 or 0)+lit*.22
                    local moss=moisture*unit(v*.55+.33+rough*.56)
                    blend(x,y,.23+grit+distance*.21,.245+grit+moss*.14+distance*.26,
                        .20+grit*.89-moss*.05+distance*.25,a*.95)
                end
            end
        end
    end
    local shore=rng:fork("shore.pebbles")
    for k=1,(arid and 0 or 36) do
        local t=1-(k-1)/35
        local yn=.025+t*t*.345
        local open,w=course(yn)
        local bank=k%2==0 and 1 or -1
        local xn=open+bank*(w+shore:float(-.011,.033))
        stone(xn*width,yn*height,height*(.012+(1-t)*.045)*shore:float(.42,1.15),t*.32,k)
    end
    local function limb(x,y,tx,ty,thickness,distance)
        local count=max(1,floor(max(abs(tx-x),abs(ty-y))))
        for i=0,count do
            local t=i/count
            local px,py=floor(x+(tx-x)*t+.5),floor(y+(ty-y)*t+.5)
            local wx=max(0,floor(thickness*(1-t*.7)))
            for d=-wx,wx do
                local face=d/max(1,wx)
                local grain=sin((py+px*.21)*1.84)*.021
                blend(px+d,py,.17+face*.042+distance*.21+grain,
                    .16+face*.033+distance*.27+grain,.095+face*.021+distance*.23,.92)
            end
        end
    end
    local function crown(cx,cy,rx,ry,dist,tint,shade)
        rx,ry=max(1,rx),max(1,ry)
        for y=max(0,floor(cy-ry-1)),min(height-1,floor(cy+ry+1)) do
            pause()
            for x=max(0,floor(cx-rx-1)),min(width-1,floor(cx+rx+1)) do
                local u,v=(x-cx)/rx,(y-cy)/ry
                local flecks=fleck(x,y,salt+floor(tint*974))*1.65
                local rim=1-u*u-v*v+flecks*.22
                if rim>0 then
                    local lit=unit(.48+v*.39+(sun-.5)*u+flecks*.22+shade)
                    local moss=unit(.65+tint*.38)
                    local r=.062+lit*(.24+moss*.10)+dist*.17
                    local g=.15+lit*.37+dist*.09
                    local b=.077+lit*.095+dist*.24
                    blend(x,y,r,g,b,unit(rim*min(rx,ry)*.91)*(.96-dist*.23))
                end
            end
        end
    end
    if project_relief and openland and life>0 and drought_bough==nil then
        local elements=load_elements("savanna",{"drought-bough"})
        drought_bough=elements and elements[1] or false
    end
    local function dryland(q,dist,specimen)
        local x,y,h=q.x,q.y,q.h*1.14
        local sx=q.v*width/height/aspect
        local wood,buds=Botany.dryland(specimen,moisture,life,season or .55)
        local rx=max(1,h*sx*.39)
        local ry=max(1,h*.14)
        local shadow_x=x+side*h*sx*.24
        for py=max(0,floor(y-ry)),min(height-1,floor(y+ry*.37)) do
            pause()
            local vy=(py+.5-y+ry*.29)/ry
            local water,w=course((py+.5)/height)
            for px=max(0,floor(shadow_x-rx)),min(width-1,floor(shadow_x+rx)) do
                local vx=(px+.5-shadow_x)/rx
                local shade=unit(1-vx*vx-vy*vy*2.35)
                if shade>0 and abs((px+.5)/width-water)>w then
                    blend(px,py,.133,.119,.097,shade^1.4*(.44-dist*.22))
                end
            end
        end
        local bark=unit(.48+moisture*.28)
        for _,w in ipairs(wood) do
            local dx,dy=(w[3]-w[1])*h*sx,(w[4]-w[2])*h
            local n=max(1,floor(max(abs(dx),abs(dy))*1.13))
            for i=0,n do
                local t=i/n
                local arc=4*t*(1-t)*w[6]*h*sx
                local px=x+w[1]*h*sx+dx*t+arc
                local py=floor(y+w[2]*h+dy*t+.5)
                local radius=max(.46,w[5]*h*(1-w[7]*t))
                for ix=floor(px-radius),floor(px+radius+1) do
                    local d=(ix+.5-px)/radius
                    local a=unit((1-abs(d))*radius+.40)
                    if a>0 then
                        local shade=unit(.40+d*side*.31+(1-abs(d))*.24+fleck(ix,py,salt+129)*.27)
                        local grain=.15+shade*.23
                        blend(ix,py,grain+dist*.12,grain*(.77+bark*.18)+dist*.17,
                            grain*.56+dist*.17,a*.90)
                    end
                end
            end
            pause()
        end
        for _,v in ipairs(buds) do
            composite_element({x=x+v.x*h*sx,y=y+v.y*h,h=v.h*h,v=v.w*q.v,soft_base=.09},
                drought_bough,v.mirror,dist*.62,v.tint,0)
        end
    end
    -- For the small region card look from the near bank, not from a high
    -- viewpoint rescaled from the panorama. The same seed, water and plant
    -- conditions still decide what the scene can contain.
    local framed=close and not boreal and not arid and life>.06
    local density=floor(4+life*16)
    -- Far crowns mix with fog; the same valley opens between the closer banks.
    for layer=(arid and 0 or 3),1,-1 do
        local dist=(layer-1)*.34
        local trees={}
        local count=density+layer*5-(framed and layer==1 and 5 or 0)
        if openland then count=steppe and 0 or floor(recipe.growth*(1-recipe.openness)*(15+layer*24)+.5) end
        if ravine_style then
            -- A close plant, a bank, and the distant forest should read
            -- as distinct sizes. Leave space around the focal cliff.
            count=layer==1 and max(3,floor(count*.48)) or floor(count*.72)
        end
        local ground=(openland and drought_bough) and rng:fork("dryland.layout."..layer)
            or (projected and rng:fork("woodland.layout."..layer) or rng)
        local groves={}
        if projected and not openland then
            for i=1,3+layer do
                groves[i]={x=ground:float(.04,.96), spread=ground:float(.035,.13),
                    age=ground:float(.63,1.30)}
            end
        end
        if openland and drought_bough and layer==1 and count>0 and life>.12 then
            local yn=ground:float(.081,.109)
            local river,breadth=course(yn)
            -- Keep the landmark crown on the bank opposite the large
            -- outcrop. The position and size remain world-derived.
            local xn=unit(river+side*(breadth+ground:float(.22,.31)))
            trees[1]={x=xn*width,y=yn*height,h=(.29+life*.34)*height,v=ground:float(.85,1.20)}
            count=count-1
        end
        for k=1,count do
            local y=(layer==3 and .374 or layer==2 and .285 or .09)+ground:float(0,.075)
            local open,w=course(y)
            local x=ground:float(-.024,1.024)
            if ravine_style and layer==1 then
                local edge=ground:float(.018,.262)
                x=k%2==0 and edge or 1-edge
            end
            local age=1
            if projected and not openland and layer>1 then
                local grove=groves[(k-1)%#groves+1]
                x=grove.x+ground:float(-1,1)*grove.spread
                age=grove.age
            end
            local yr=(layer==3 and .055 or layer==2 and .135 or .31)*ground:float(.54,1.42)*age
            if projected and not openland and layer==1 then
                -- A few old specimens frame the view; younger growth leaves
                -- openings in the canopy rather than a uniform wall of trees.
                yr=yr*(k%4==1 and 1.24 or .73)
            end
            local clearing=hero and layer==1 and abs(x-hero.x)<.115 and abs(y-hero.y)<.105
            clearing=clearing or (falls_head and y+yr*1.52>.34 and
                abs(x-(falls_foot+falls_head)*.5)<falls_window+yr*.11)
            if not clearing and abs(x-open)>w+.045+yr/aspect*.25 then
                trees[#trees+1]={x=x*width,y=y*height,h=yr*height,v=ground:float(.7,1.38)}
            end
        end
        table.sort(trees,function(a,b) return a.y>b.y or a.y==b.y and a.x<b.x end)
        local placement=rng:fork("detailed.specimens."..layer)
        for _,q in ipairs(trees) do
            if boreal and conifers then
                composite_element({x=q.x,y=q.y,h=q.h*(layer==1 and 1.57 or 1.18),v=q.v},
                    conifers[layer==1 and 1 or 2],side==1,dist*.72,
                    placement:float(.72,1.00),layer==1 and .78 or .26)
            elseif openland and drought_bough then
                local name=string.format("dryland.bud.%d.%d",floor(q.x/width*8192+.5),floor(q.y/height*8192+.5))
                dryland(q,dist,placement:fork(name))
            elseif botanical and (layer==1 or (layer==2 and placement:float(0,1)<.47)) then
                local index=placement:float(0,1)<(.19+.62*moisture) and 2 or 1
                local tint=placement:float(.73,1.02)
                local form,mirror=nil,side==1
                local size=1.52
                if projected then
                    local x,y=q.x/width,q.y/height
                    local river=course(y)
                    local bank=x<river and -1 or 1
                    local name=string.format("woodland.crown.%d.%d",floor(x*8192+.5),floor(y*8192+.5))
                    form=Botany.woodland(placement:fork(name),moisture,life,bank,solar)
                    size=size*form.stretch
                    mirror=form.mirror
                end
                composite_element({x=q.x,y=q.y,h=q.h*size,v=q.v,root=layer==1 and .95 or .46,form=form},
                    botanical[index],mirror,dist*.74,tint,1)
            else
                local x,y,h=q.x,q.y,q.h
                local sx=q.v*width/height/aspect
                local lean=rng:float(-.23,.23)*h*sx
                local tx,ty=x+lean,y+h*.91
                if openland then
                    limb(x,y,tx,y+h*.68,h*.038,dist)
                    for k=-2,2 do
                        local bx=tx+k*h*sx*.26+rng:float(-.08,.08)*h
                        local by=y+h*(.81+.14*(1-abs(k)*.35)+rng:float(-.08,.07))
                        limb(tx,y+h*.53,bx,by,h*.018,dist)
                        crown(bx,by,h*sx*rng:float(.21,.36),h*rng:float(.06,.12),dist,
                            rng:float(.09,1.08),.09)
                    end
                else
                limb(x,y,tx,ty,h*.045,dist)
                for k=1,4 do
                    local f=h*(.46+k*.09)
                    local spread=(k%2==0 and 1 or -1)*h*sx*rng:float(.16,.50)
                    local bx,by=x+lean*.68+spread,y+f+h*rng:float(.01,.18)
                    limb(x+lean*.25,y+f-h*.14,bx,by,h*.022,dist)
                    crown(bx,by,h*sx*rng:float(.17,.32),h*rng:float(.14,.24),dist,rng:float(-.5,.9),-.11)
                    for _=1,3 do
                        crown(bx+h*sx*rng:float(-.17,.17),by+h*rng:float(-.06,.15),
                            h*sx*rng:float(.10,.19),h*rng:float(.09,.15),dist,rng:float(-.5,1.4),.075)
                    end
                end
                crown(tx,ty,h*sx*.26,h*.16,dist,rng:float(.1,1.1),.16)
                end
            end
        end
    end
    -- Make a mature overstory a readable landmark, not a row of identical
    -- foreground trees. A dry/young forest retains its existing low canopy.
    local mature_crown = framed and life>.19 and moisture>=.625
    if mature_crown then
        local group=rng:fork("riverbank.mature.crown.v2")
        if riverbank==nil then riverbank=load_elements("riverbank",{"archwood","lacefern","canopy"}) end
        local crown_asset=riverbank and riverbank[3]
        -- An emergent broad canopy is a profile, not a prepainted scene.
        -- Open, young forests keep smaller crowns. Place the roots on the
        -- valley's actual near bank and offset the entire silhouette by seed.
        local broad=life*0.68+moisture*.49>.46 and elevation<.76
        if broad then
            if emergent==nil then emergent=load_elements("riverbank",{"umbrella"}) end
            crown_asset=emergent and emergent[1] or crown_asset
        end
        if hero then
            -- Root placement is independent of the silhouette's off-center
            -- trunk. Reflect the canopy toward the open water, not away.
            composite_element({x=hero.x*width,y=hero.y*height,h=hero.h*height,
                v=hero.v,anchor=side<0 and .36 or .64,soft_base=.038,root=1},
                glassfern[1],side>0,.045,.93,.87)
        elseif crown_asset then
            local yn=group:float(.086,.119)
            local river,breadth=course(yn)
            local x=side*group:float(.214,.262)+river+side*breadth*.39
            local crown_height=(.63+life*.15+moisture*.095)*height
            composite_element({x=x*width,y=yn*height,h=crown_height,v=group:float(.94,1.065),soft_base=.028,root=.90},
                crown_asset,side==-1,.055,.96,.78)
        else
            mature_crown=false
        end
    end
    if openland then
        if basalt_asset==nil then
            local elements=load_elements("middle-ground",{"basalt-slope"})
            basalt_asset=elements and elements[1] or false
        end
        local shapes=rng:fork("open.foreground.geology.v2")
        local parcels={}
        local function place(x,y,h,depth,stretch)
            local ww=h*stretch*width/aspect
            local q=Geology.shape(shapes,x*width,y*height,ww,h*height,depth)
            if recipe.alpine then
                q.frost=frost
                q.sky=solar
                -- Keep flat ledges and fractured ribs near the ground,
                -- instead of two oversized, similarly shaped boulders.
                q.h=q.h*(.50+.32*depth)
                q.w=q.w*(.82+.14*q.rust)
                q.yaw=q.yaw*.84+side*.20
            end
            parcels[#parcels+1]=q
        end
        -- One near escarpment and a broken group on the opposite bank;
        -- their terrain lines are built independently, not cloned sprites.
        local face=side==1 and .18 or .82
        local scale=recipe.alpine and (.24+elevation*.18) or steppe and (.39+elevation*.31) or 1
        place(face,.035,(.32+elevation*.26)*scale,.03,shapes:float(1.76,2.4))
        place(face+(side==1 and .07 or -.07),.022,(.23+elevation*.13)*scale,.05,shapes:float(1.61,2.21))
        -- Those two props used to stand in for the closest escarpment.
        -- Keep the remaining scatter's seed sequence intact.
        if recipe.alpine and projected then parcels={} end
        for k=1,3+floor(elevation*5) do
            local y=shapes:float(.016,.32)
            local x,w=course(y)
            local bank=k%3==0 and side or -side
            local _,scale,bend,cut,shelf=Composition.section(composition,y,channel_top)
            local offset=w+cut+(shelf-cut)*shapes:float(.41,1.04)+bend*.02*scale
            place(x+bank*offset,y,
                (.137-y*.29)*shapes:float(.51,1.38)*(recipe.alpine and .58 or steppe and (.51+elevation*.36) or 1),
                unit(y*1.7),shapes:float(1.12,2.6))
        end
        table.sort(parcels,function(a,b) return a.y>b.y or a.y==b.y and a.x<b.x end)
        for _,q in ipairs(parcels) do
            Geology.paint(q,blend,width,height,side,recipe.geology,pause,basalt_asset,course)
        end
    end
    if steppe then
        local grass=rng:fork("steppe.windward.tufts")
        local count=floor((7+life*22+moisture*18)*(recipe.cold and (1-frost*.66) or 1))
        for k=1,count do
            local x,y=grass:float(.015,.985),grass:float(.012,.29)
            local river,breadth=course(y)
            if abs(x-river)>breadth+.017 then
                local light=sunfield(x,y)
                for tuft=1,grass:integer(4,8) do
                    local tx=unit(x+grass:float(-.028,.028)*(1-y*1.7))
                    local ty=unit(y+grass:float(-.009,.009))
                    local stem=height*grass:float(.025,.077)*(1-y*2.8)*(.74+life*.46)
                    local wind=width*grass:float(.002,.007)*side
                    local straw=grass:float(.24,.56)+light*.16
                    for blade=-2,2 do
                        local rise=stem*(1-abs(blade)*.13)
                        for dy=0,floor(rise) do
                            local t=dy/max(1,rise)
                            local reach=tx*width+blade*stem*.22*t+wind*t*t
                            local cx=floor(reach)
                            local row=floor(ty*height)+dy
                            local br,bg,bb=.15+straw*t*.72,.16+straw*t*.61,
                                .08+recipe.frost*.22+t*.12
                            local opacity=.37+t*.46
                            blend(cx,row,br,bg,bb,opacity*(1-(reach-cx)))
                            blend(cx+1,row,br,bg,bb,opacity*(reach-cx))
                        end
                    end
                end
            end
            if k%4==0 then pause() end
        end
    end
    -- Frame the valley with nearby botanical shapes, leaving the central
    -- water passage open. Rocks are more frequent on exposed high slopes;
    -- plant clumps expand toward wet ground in biologically rich regions.
    if undergrowth and not arid and not openland then
        local parcels={}
        local layout=rng:fork("undergrowth.parcels.v1")
        local function place(kind,x,y,h,squash)
            parcels[#parcels+1]={kind=kind,x=x*width,y=y*height,h=h*height,v=squash}
        end
        for bank=-1,1,2 do
            for i=1,2+floor(elevation*3) do
                local y=layout:float(.014,.22)
                local x,w=course(y)
                place(1,x+bank*(w+layout:float(.022,.18)),y,
                    (.098-y*.25)*layout:float(.65,1.40),layout:float(.77,1.27))
            end
        end
        if life>.06 and not boreal then
            local vitality=unit(.29+life*.59+moisture*.38)
            place(2,side==1 and .041 or .945,.015,.19+vitality*.30,layout:float(.85,1.09))
            for k=1,1+floor(vitality*6) do
                local y=layout:float(.009,.17)
                local x,w=course(y)
                local bank=k%2==0 and 1 or -1
                place(2,x+bank*(w+layout:float(.045,.23)),y,
                    (.21-y*.56)*vitality*layout:float(.52,1.09),layout:float(.76,1.16))
            end
        end
        table.sort(parcels,function(a,b) return a.y>b.y or a.y==b.y and a.x<b.x end)
        -- A seed-specific rock family, independent of plant placement.
        -- On the projected terrain rocks share its local exposed strata,
        -- rather than repeating the orange silhouette of an entire asset.
        local shapes=rng:fork("woodland.foreground.geology.v1")
        local bank_row,bank_center,bank_width
        local function grounded_blend(x,y,r,g,b,a)
            if bank_row~=y then
                bank_row=y
                bank_center,bank_width=course((y+.5)/height)
            end
            local edge=abs((x+.5)/width-bank_center)-bank_width
            blend(x,y,r,g,b,a*unit(edge*width*.75))
        end
        for _,q in ipairs(parcels) do
            local depth=unit(q.y/height*2)
            -- Keep the original layout draws for plants and fallback.
            local tint=(q.kind==1 and .94 or .80)+layout:float(0,.15)
            if projected and q.kind==1 then
                local ww=q.h*shapes:float(1.37,2.42)*q.v*width/height/aspect
                local rock=Geology.shape(shapes,q.x,q.y,ww,
                    q.h*shapes:float(.68,1.15),depth*.44)
                rock.woodland=unit(moisture*.62+life*.44)
                Geology.paint(rock,grounded_blend,width,height,side,recipe.geology,
                    pause,basalt_asset,course)
            else
                composite_element(q,undergrowth[q.kind],side==1,depth*.34,tint,
                    q.kind==1 and .67 or .51)
            end
        end
    end
    if framed then
        local feature=rng:fork("riverbank.card.anchor.v1")
        if riverbank==nil then riverbank=load_elements("riverbank",{"archwood","lacefern","canopy"}) end
        local bark=riverbank and riverbank[1] or botanical and botanical[1]
        local frond=riverbank and riverbank[2] or undergrowth and undergrowth[2]
        local edge=side==1 and .10 or .90
        local height_bias=.75+life*.25+moisture*.12
        if bark and not mature_crown then
            composite_element({x=edge*width,y=-.066*height,h=height_bias*height,
                v=.96+feature:float(0,.15)},bark,side~=1,.005,.88,.32)
        end
        if frond and moisture>.38 then
            local x=side==1 and feature:float(.80,.88) or feature:float(.12,.20)
            composite_element({x=x*width,y=-.028*height,h=(.26+life*.17+moisture*.13)*height,
                v=.88+feature:float(0,.26)},frond,side==1,.01,.89,.16)
        end
    end
    -- Fronds meet the open water in small groups rather than random dots.
    -- Their bending stems and paired leaflets give a readable near scale.
    local brush=rng:fork("bank.ferns")
    for k=1,((boreal or arid or openland) and 0 or 5+floor(life*15)) do
        pause()
        local t=brush:float(0,1)
        local yn=.018+t*t*.24
        local open,w=course(yn)
        local bank=k%2==0 and 1 or -1
        local xn=open+bank*(w+brush:float(.018,.21))
        local x,y=floor(xn*width),floor(yn*height)
        local h=height*(.085-.053*t)*brush:float(.70,1.18)
        local ratio=width/height/aspect
        local shade=.83+.17*t
        for blade=-2,2 do
            local bend=blade*ratio*h*.25+brush:float(-.093,.093)*h
            local rise=max(2,floor(h*brush:float(.66,1.07)*(1-abs(blade)*.13)))
            for j=0,rise do
                local u=j/rise
                local px=floor(x+bend*u*u+.5)
                blend(px,y+j,.27*shade,.44*shade,.142*shade,.84)
                if j%2==0 and u>.22 then
                    local spread=max(1,floor(h*ratio*.13*(1-u)*2))
                    for d=1,spread do
                        local light=d/spread
                        blend(px-d,y+j+floor(d*.38),.19+.085*light,.34+.21*light,.105+.032*light,.75)
                        blend(px+d,y+j+floor(d*.44),.15+.09*light,.29+.23*light,.088+.04*light,.81)
                    end
                end
            end
        end
    end
    pause()
    return table.concat(cloth)
end

return M
