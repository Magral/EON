-- Read-only Chronicle illustrations. The paired plates share a viewpoint;
-- neither one samples the present map, current populations or climate.
local Names=require "scripts.species_names"
local Fauna=require "hybrid.story_fauna"
local M={}

-- An archived ID is not a licence to use today's appearance or a related
-- species. Cross-check the branch's original record against the retained log.
function M.subject(world,event)
    local bio=world.planet.biosphere
    if not bio or type(bio.speciation_log)~="table" or type(bio.species)~="table" then return end
    local id=event.species_id
    if event.source~="speciation" or event.kind~="speciation" or type(id)~="string" or id==""
        or type(event.region_id)~="number" or event.region_id<1 or type(event.year)~="number" then return end
    local s=Names.find(world,id)
    if not s or s.origin_year~=event.year or type(s.founder_traits)~="table"
        or type(s.founder_traits.thermal_optimum)~="number" or type(s.founder_traits.moisture_optimum)~="number"
        or type(s.parent_species_id)~="string" or type(s.parent_lineage_id)~="string" then return end
    local match
    for _,v in ipairs(bio.speciation_log) do
        if type(v)=="table" and v.child_species_id==id then
            if match or event.year~=v.year or type(v.region_ids)~="table" or v.region_ids[1]~=event.region_id
                or v.parent_species_id~=s.parent_species_id or v.child_lineage_id~=s.lineage_id
                or v.parent_lineage_id~=s.parent_lineage_id or type(v.id)~="number"
                or s.lineage_id~=s.parent_lineage_id.."/S"..v.id
                or s.founder_traits.thermal_optimum~=v.thermal_optimum
                or s.founder_traits.moisture_optimum~=v.moisture_optimum then return end
            match=v
        end
    end
    if match then
        local subject={id=id,role=s.role,lineage_id=s.lineage_id,traits=s.founder_traits,
            founder_traits=s.founder_traits}
        if Fauna.supported(subject,world.meta.seed) then return subject end
    end
end

-- No historical portrait from the current snapshot. A retained,
-- verified split supports only a labelled reconstruction at origin.
-- Founding species without a recorded split have no such picture.
function M.origin(world,id,as_of)
    local bio=world.planet.biosphere
    if type(id)~="string" or type(as_of)~="number" or as_of~=as_of
        or as_of>world.meta.year or as_of%1~=0
        or not bio or type(bio.speciation_log)~="table" then return end
    for _,v in ipairs(bio.speciation_log) do
        if type(v)=="table" and v.child_species_id==id then
            local region=type(v.region_ids)=="table" and v.region_ids[1]
            if type(v.year)=="number" and v.year<=as_of and region then
                local subject=M.subject(world,{source="speciation",kind="speciation",
                    species_id=id,year=v.year,region_id=region})
                if subject then return subject,v.year end
            end
            return
        end
    end
end

-- Only verified site records can attach an event to a place. A Creator
-- insight without an explicit site may refer to a society but not its town.
local themes={
    recovery={"ВОССТАНОВЛЕНИЕ СРЕДЫ",.24,.63,.52,1},
    disease={"ЗДОРОВЬЕ ПОПУЛЯЦИЙ",.60,.31,.52,2},
    famine={"ПИЩА И ЗАПАСЫ",.86,.55,.24,2},
    war={"ОТНОШЕНИЯ ОБЩЕСТВ",.76,.37,.31,3},
    insight={"ЗНАНИЯ И ОТКРЫТИЯ",.34,.66,.84,4},
    evolution={"РАЗВИТИЕ ЖИЗНИ",.32,.68,.44,1},
    extinction={"БИОСФЕРА",.48,.57,.60,1},
    adaptation={"АДАПТАЦИЯ",.32,.60,.48,1},
    disaster={"БЕДСТВИЯ",.80,.49,.27,2},
    civilization={"ИСТОРИЯ ОБЩЕСТВА",.30,.64,.59,3},
    politics={"ОТНОШЕНИЯ ОБЩЕСТВ",.66,.47,.71,3},
    lifecycle={"ЭПОХИ ПЛАНЕТЫ",.32,.55,.79,4},
    creator={"РЕШЕНИЕ СОЗДАТЕЛЯ",.85,.61,.32,4},
    unconfirmed_habitat={"СРЕДА НЕ ПОДТВЕРЖДЕНА",.38,.58,.67,4},
    other={"ЗАПИСЬ ХРОНИКИ",.38,.58,.67,4}
}

-- Editorial signs are themes, not pictures of past/future places or facts.
-- Discrete, paired choices of line marks and ink coexist with shared 2D plates.
local topics={
    biosphere={1,.15,.65,.49}, reason={2,.32,.67,.67},
    society={3,.58,.49,.79}, technosphere={4,.76,.57,.29},
    agrarian={5,.69,.70,.34}, industrial={6,.82,.50,.30},
    scientific={7,.29,.69,.81}, information={8,.64,.54,.81},
    prespace={9,.39,.61,.72}, science_unlocated={10,.39,.56,.67}
}
function M.topic(self,key,x,y,w,h,ui,visible)
    local ink=topics[key] or topics.science_unlocated
    local n=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_material(n,"chronicle_plate")
    gui.set(n,"plate_view",vmath.vector4(ink[1],.5,w/h,6))
    gui.set(n,"plate_land",vmath.vector4(ink[2],ink[3],ink[4],visible and 1 or .57))
end

-- Large editorial signs on the read-only technology/science cards. Use the
-- existing topic keys; do not make a picture of an unrecorded invention.
function M.epoch_topic(self,key,x,y,w,h,ui,visible,compact)
    local ink=topics[key] or topics.science_unlocated
    local n=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_material(n,"chronicle_plate")
    gui.set(n,"plate_view",vmath.vector4(ink[1],compact and .39 or .5,w/h,8))
    gui.set(n,"plate_land",vmath.vector4(ink[2],ink[3],ink[4],visible and 1 or .57))
end

-- Achievements store a name and a year, not a town, creature, or view.
-- Consistent with the era panels, use a sign rather than an invented scene.
local milestone_topics={
    life="biosphere", sapience="reason", cities="industrial", alliance="society",
    science="technosphere", clean="scientific", heritage="agrarian",
    prespace="prespace", balance="information"
}
function M.milestone(self,id,x,y,w,h,ui)
    M.topic(self,milestone_topics[id],x,y,w,h,ui,true)
end

-- This is a living town of the selected society, not the site of a
-- school/discovery. A missing or mismatched map record cannot lend its image.
function M.science_site(world,society)
    local leading,region
    for _,town in ipairs(world.civilization.settlements or {}) do
        local id=town.region_id
        if town.civilization_id==society.id and town.population>0 and type(id)=="number" and id>=1 then
            local site=world.planet.map.regions[id]
            if site and site.id==id and (not leading or town.population>leading.population or
                (town.population==leading.population and id<leading.region_id)) then
                leading,region=town,site
            end
        end
    end
    return region,leading
end

M.creator_site=require("scripts.creator_scene_context").region

-- Palette keys are illustrative, not inferred temperatures or moisture.
local palette={
    tundra={.64,.82,.87,0}, alpine={.77,.84,.93,0},
    grassland={.92,.66,.20,.02}, savanna={.96,.52,.16,.17},
    desert={.86,.39,.19,0}, boreal_forest={.17,.54,.51,.98},
    temperate_forest={.52,.73,.27,.87}, rainforest={.10,.64,.40,1.},
    wetland={.27,.68,.59,.56}, ocean={.08,.57,.72,0},
    study={.12,.47,.42,.18}
}
local ratio={a_grasses=330/138,a_stones=330/106,d_stones=330/118,d_succulent=330/137,
    f_fern=330/210,slate=330/134,grove=254/256,archwood=256/194,lacefern=256/215,firs=193/256}
local source_width={grove=254,firs=193,archwood=256,lacefern=256}
-- The painted land sun is a composition choice, not a compass heading
-- or simulated time of day. Dwelling light uses the very same recipe.
function M.land_light(seed,region_id)
    local key=((seed%65521)*53+(region_id or 0)*7907)%65521
    local side=key%2==0 and 1 or -1
    return key,side,.5+side*(.10+key%11/100)
end
local function plate(self,event,biome,x,y,w,h,ui)
    local key,side,sun=M.land_light(self.world.meta.seed,event.region_id)
    local p=palette[biome]
    -- For two local meadow views, use current moisture to show dry
    -- yellow grass versus greener growth; the brushwork is still artistic.
    if ui.local_climate and biome=="grassland" and event.meadow_moisture then
        local wet=math.max(0,math.min(1,(event.meadow_moisture-.24)/.28))
        p={.96-.47*wet,.56+.24*wet,.16+.15*wet,.02+.12*wet}
        -- The compact town scene may use the same verified current meadow
        -- material without replacing its own grounding/view geometry.
        if (ui.civic_ground or ui.meadow_bank) and event.meadow_growth~=nil then
            p[4]=math.min(.19,math.max(0,event.meadow_growth)*.62)
        end
    end
    local mode=biome=="study" and 1 or biome=="ocean" and 2 or biome=="wetland" and 3 or (ui.civic_ground and -1 or 0)
    if ui.civic_mature_ground and biome=="grassland" and event.meadow_moisture and event.meadow_growth and event.meadow_relief then
        mode=-1.32-.10*math.min(1,math.max(0,event.meadow_relief)) -- neighbouring relief; moisture in RGB, living cover in A
    end
    if mode==0 and ui.local_climate and event.meadow_relief then
        -- Fractional land mode scales the ridge relief from neighbouring
        -- elevations. It does not claim a camera heading or precise profile.
        mode=math.min(.95,.17+2.55*event.meadow_relief)
    end
    -- The signed interval is reserved for live meadows. Carry no remembered
    -- pixels: relief, biomass, moisture and the site seed rebuild the scene.
    local meadow_bank=ui.meadow_bank and biome=="grassland" and event.meadow_relief~=nil
    if meadow_bank then
        mode=-2-math.min(.94,.11+1.66*event.meadow_relief)
        -- Pigment is separate from foliage height: a bare meadow has no canopy.
        p={p[1],p[2],p[3],math.min(.19,math.max(0,event.meadow_growth or 0)*.62)}
    end
    local n=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_material(n,"chronicle_plate")
    gui.set(n,"plate_view",vmath.vector4((key%179)/23,sun,w/h,mode))
    gui.set(n,"plate_land",vmath.vector4(p[1],p[2],p[3],p[4]))
    if ui.civic_layer or (ui.civic_mature_ground and mode< -1.30 and mode> -1.45) then return end
    -- Local painted cutouts. Keep their native ratios and contain both
    -- edges without a stencil: no tree can trespass on the adjacent leaf.
    local function spr(name,u,base,size,light,alpha,flip)
        local width=math.min(size*h*ratio[name],w*(1-2*math.abs(u)),(source_width[name] or 330)*.5)
        local height=width/ratio[name]
        -- Bury the basal cut edge of foreground pieces under the caption.
        if not base then base=ui.panorama and 0 or 16/h end
        local node=ui.box(self,x+u*w*side,y+(base-.5)*h+height*.5,width,height,
            vmath.vector4(light,light,light,alpha or 1))
        gui.set_texture(node,"species_bank")
        gui.play_flipbook(node,name)
        if (side<0 and not flip) or (side>0 and flip) then gui.set_scale(node,vmath.vector3(-1,1,1)) end
    end
    if meadow_bank then
        -- Positions and sizes are in units of panel height (scene units),
        -- not percentages of the panel width. No drift on opening Panorama.
        -- Keep a site's central crop clean; parent edges may reveal more.
        local growth=math.max(0,math.min(1,event.meadow_growth or 0))
        local focus=.24+(key%13)*.013
        local bounds=w/h*.5
        local function anchored(asset,at,size,light,flip)
            -- Skip distant clumps that would clip into the card's frame;
            -- do not squeeze the remaining clumps to fit a narrower panel.
            local hw=size*ratio[asset]*.5
            if math.abs(at)+hw < bounds-.002 then
                spr(asset,at*h/w,0,size,light,1,flip)
            end
        end
        if event.meadow_relief>.24 then
            anchored("slate",.68+(key%9)*.018,.22+event.meadow_relief*.105,.76)
        end
        if growth>.035 then
            local height=.16+.18*math.sqrt(growth)
            anchored("a_grasses",-focus-.09,height,.94)
            anchored("a_grasses",focus+.22,height*.63,.81,true)
            anchored("a_grasses",-1.0-(key%17)*.011,height*1.14,.90,true)
        end
        return
    end
    if biome=="study" then return spr end
    if biome=="ocean" then return end
    local woods=biome=="temperate_forest" or biome=="boreal_forest" or biome=="rainforest"
    local cold=biome=="tundra" or biome=="alpine"
    local dry=biome=="desert"
    -- The open middle belongs to the actual town. No caption to hide
    -- cut edges here: foreground plants meet the lower edge instead.
    if ui.civic then
        if woods or biome=="savanna" then
            local tree=biome=="rainforest" and "archwood" or biome=="boreal_forest" and "firs" or "grove"
            spr(tree,.419,.205,.41,.69,.90,true)
            spr(tree,-.382,.171,.46,.88)
            spr(tree,-.437,.098,.37,.71,1,true)
        end
        local tuft=woods and (biome=="rainforest" and "lacefern" or "f_fern") or dry and "d_succulent" or "a_grasses"
        if biome~="wetland" then
            if not (ui.local_climate and event.meadow_relief and event.meadow_relief<.20) then
                spr(cold and "a_stones" or dry and "d_stones" or "slate",.311,0,.203,.74)
            end
            if not (ui.local_climate and biome=="grassland" and event.meadow_growth and event.meadow_growth<=.035) then
                spr(tuft,-.412,0,.226,.88)
                spr(tuft,.389,0,.193,.94,1,true)
            end
        end
        return
    end
    if woods or biome=="savanna" or biome=="wetland" then
        local tree=biome=="rainforest" and "archwood" or biome=="boreal_forest" and "firs" or "grove"
        if woods then
            if biome=="rainforest" then spr("grove",.07,.19,.28,.60,.68) end
            spr(tree,.35,.20,.27,.68,.85,true)
            spr(tree,-.35,.17,.22,.59,.88)
        end
        spr(tree,-.18,.10,woods and .60 or .32,.96)
    end
    local tuft=woods and (biome=="rainforest" and "lacefern" or "f_fern") or dry and "d_succulent" or "a_grasses"
    if woods then
        spr("slate",.17,nil,.23,.70)
        spr(tuft,-.29,nil,.21,.85)
        spr(tuft,.29,nil,.16,1,1,true)
    elseif dry or cold then
        spr(cold and "a_stones" or "d_stones",-.21,nil,.21,.86)
        spr(cold and "a_stones" or "d_stones",.20,nil,.14,.67,1,true)
        spr(tuft,.31,nil,cold and .052 or .19,.76)
    else
        spr("a_grasses",.18,nil,.24,.93)
        spr("a_grasses",-.29,nil,.20,.76,1,true)
        spr("a_grasses",-.02,nil,.115,.59)
    end
end

-- Accept the live site only when the caller's row and the authoritative
-- grid agree. This derives artwork, never new geography or a new biome.
function M.habitat_region(world,region)
    local map=world.planet.map
    local id=region and region.id
    if type(id)~="number" or id<1 or id%1~=0 or type(map.regions)~="table" then return end
    local actual=map.regions[id]
    if not actual or actual.id~=id or actual.biome~=region.biome
        or not palette[actual.biome] or actual.biome=="study" then return end
    return actual
end
local function elevation(r)
    local z=r and r.elevation
    if type(z)=="number" and z>=0 and z<=1 then return z end
end
local function meadow_relief(actual,regions)
    local local_z=elevation(actual)
    if not local_z then return end
    local low,high,count=local_z,local_z,0
    for _,id in ipairs(actual.neighbors or {}) do
        local r=regions[id]
        local z=r and r.id==id and id~=actual.id and r.biome~="ocean" and elevation(r)
        if z then low,high,count=math.min(low,z),math.max(high,z),count+1 end
    end
    if count>0 then return high-low end
end

function M.habitat_profile(world,region,local_climate)
    local actual=M.habitat_region(world,region)
    if not actual then return end
    local id,map=actual.id,world.planet.map
    local out={region_id=id,biome=actual.biome}
    if out.biome=="ocean" then
        local coast=require("scripts.ocean_illustration").profile(map,id)
        out.coast=coast and coast.coast~=0 and coast.rock or nil
        -- A confirmed low coast still has a silhouette. Missing coast is a
        -- separate sentinel so no mountains appear in the open ocean.
        if coast and coast.coast~=0 then out.coast=math.max(.14,out.coast) end
        out.ice=require("scripts.planet_map").sea_ice_strength(actual)
        out.warmth=coast and coast.temp or .50
    elseif local_climate and out.biome=="grassland" then
        if type(actual.moisture)=="number" and actual.moisture>=0 and actual.moisture<=1 then
            out.meadow_moisture=actual.moisture
        end
        out.meadow_relief=meadow_relief(actual,map.regions)
        out.meadow_growth=actual.biomass
    end
    return out
end

-- Layered living rainforest; confirmed current site only. The camera and
-- visual canopy grouping are illustrative, not reported vegetation counts.
local forest_art={
    f_fern={1.57142857,0.50303030,0.98333333,0.95757576},
    silverfrond={1.08936170,0.49218750,0.99787234,0.89843750},
    grove={0.99218750,0.43897638,0.99804688,0.73622047},
    archwood={1.31958763,0.29492188,0.99742268,0.58203125},
    umbrella={1.53293413,0.49414062,0.99700599,0.33984375},
    canopy={2.00000000,0.48242188,0.98046875,0.23046875},
    glassfern={1.24271845,0.41210938,0.98300971,0.80859375},
    lacefern={1.19069767,0.58984375,0.99767442,0.53906250},
    fernwood={0.80357143,0.48055556,0.98883929,0.56111111},
    ridgewood={0.78947368,0.42222222,0.98903509,0.76666667},
}
local function forest_profile(world,r)
    local function valid(n) return type(n)=="number" and n==n and n>=0 and n<=1 end
    if not valid(r.elevation) or not valid(r.moisture) or not valid(r.biomass) then return end
    local kind,band=require("scripts.planet_map").landscape_impact(r)
    if band~=0 then return end
    local relief=meadow_relief(r,world.planet.map.regions)
    if not relief then return end
    return {e=r.elevation,wet=r.moisture,life=r.biomass,relief=relief}
end
local function forest_vista(self,r,x,y,w,h,ui)
    local p=forest_profile(self.world,r)
    if not p then return false end
    local key,side=M.land_light(self.world.meta.seed,r.id)
    local random=require("visual_core.random").new((self.world.meta.seed+7919*r.id)%2147483647):fork("eon.rainforest.vista.v1")
    local sun=.5+side*.17
    local plate=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_material(plate,"chronicle_plate")
    gui.set(plate,"plate_view",vmath.vector4((key%179)/23,sun,w/h,-4))
    gui.set(plate,"plate_land",vmath.vector4(p.wet,p.life,p.relief,p.e))
    local clip=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_clipping_mode(clip,gui.CLIPPING_MODE_STENCIL)
    gui.set_clipping_visible(clip,false)
    local function add(px,py,pw,ph,c)
        local n=ui.box(self,px,py,pw,ph,c)
        gui.set_parent(n,clip,true)
        return n
    end
    local a=w/h
    local list={}
    local function plot(name,u,b,size,d)
        list[#list+1]={name=name,u=u*side,base=b,size=size,depth=d,flip=side>0}
    end
    local growth=math.sqrt(p.life)
    local stretch=.80+.30*growth
    local highland=p.e>.75 or p.relief>.35
    local clearing=highland and .32 or -.16
    -- Highland groves frame an ascending flank; lowland sites carry wider
    -- overlapping crowns. Light side is still only the artistic camera.
    if p.life>.08 then
        local n=math.floor(5+11*p.life+.5)
        for i=1,n do
            local u=-1.62+(i-1)*3.24/math.max(1,n-1)+random:float(-.14,.14)
            if math.abs(u-clearing)>(highland and .25 or .12) then
                plot(i%3==0 and "canopy" or "grove",u,.322+random:float(-.034,.024),
                    random:float(.16,.29)*stretch,3,false)
            end
        end
        local flank=random:float(.04,.17)
        if highland then
            plot("grove",-.59+flank,.26,.45*stretch,2,false)
            plot("grove",-1.42+flank,.23,.47*stretch,2,false)
            plot("umbrella",.70+flank,.21,.51*stretch,2,false)
            plot("grove",1.55+flank,.21,.49*stretch,2,false)
            plot("fernwood",1.15+flank,.29,.49*stretch,2,false)
            plot("canopy",-1.25+flank,.28,.40*stretch,2,false)
        else
            plot("grove",-.97+flank,.24,.42*stretch,2,false)
            plot("fernwood",-.46+flank,.22,.52*stretch,2,false)
            plot("grove",.30+flank,.27,.39*stretch,2,false)
            plot("umbrella",1.11+flank,.17,.59*stretch,2,false)
            plot("canopy",1.78+flank,.22,.39*stretch,2,false)
        end
    end
    if p.life>.15 then
        if highland then
            plot(key%2==0 and "archwood" or "glassfern",-.96+random:float(-.11,.07),.085,.76*stretch,1,false)
            plot("ridgewood",1.30+random:float(-.08,.12),.045,.91*stretch,1,false)
            plot("lacefern",-.42+random:float(-.03,.12),.010,.31*stretch,0,false)
            plot("f_fern",-.75,.071,.20*stretch,1,false)
            plot("f_fern",-.96,.125,.12*stretch,1,false)
            plot("silverfrond",-.81,.020,.20*stretch,0,false)
            plot("lacefern",.70+random:float(-.08,.05),.015,.30*stretch,0,false)
            plot("f_fern",.94,.035,.23*stretch,0,false)
            plot("silverfrond",1.18,.054,.21*stretch,1,false)
            plot("f_fern",-1.60,.045,.30*stretch,0,false)
            plot("f_fern",1.46,.01,.245*stretch,0,false)
        else
            -- Broader crown geometry of the wetter lower habitat. Avoid the
            -- same giant tree pair or simply flipping the highland scene.
            plot("umbrella",-.94+random:float(-.12,.06),.035,.85*stretch,1,false)
            plot("glassfern",.67+random:float(-.04,.12),.065,.77*stretch,1,false)
            plot("canopy",1.53,.03,.69*stretch,1,false)
            plot("f_fern",-1.32,.004,.32*stretch,0,false)
            plot("lacefern",-.62,.018,.30*stretch,0,false)
            plot("silverfrond",-.25,.048,.20*stretch,1,false)
            plot("f_fern",.33,.012,.27*stretch,0,false)
            plot("silverfrond",.93,.015,.25*stretch,0,false)
            plot("lacefern",1.38,.043,.31*stretch,0,false)
        end
        plot("f_fern",.35+.10*growth,.17,.106*stretch,2,false)
        plot("f_fern",-.38-.11*growth,.19,.111*stretch,2,false)
    end
    -- Conservative minimum of the shader's entire land crest; every
    -- contact is beneath the continuous ground even at maximum relief.
    local amp=.075+p.relief*.68+math.max(0,p.e-.62)*.40
    local groundLimit=.348-amp*.045-.006
    for _,q in ipairs(list)do q.base=math.min(q.base,groundLimit) end
    table.sort(list,function(a,b)return a.base>b.base or (a.base==b.base and a.u<b.u)end)
    local visible={}
    for _,q in ipairs(list)do
        local meta=forest_art[q.name]
        local sh=q.size*h
        local sw=sh*meta[1]
        local sx=x+q.u*h
        local py=y+(q.base-.5)*h
        local foot=q.flip and 1-meta[2] or meta[2]
        local cx=sx+sw*(.5-foot)
        local cy=py+sh*(meta[3]-.5)
        local shadowWidth=sw*(meta[4]+.27)
        local shadowHeight=h*(.035+.066*(1-q.base))
        if math.abs(cx-x)<w*.5+sw*.5 then
            visible[#visible+1]={q=q,cx=cx,cy=cy,sw=sw,sh=sh,sx=sx,py=py,
                shadowWidth=shadowWidth,shadowHeight=shadowHeight}
        end
    end
    -- All contact shadows belong to the continuous ground. Batch them
    -- before foliage so they never darken a foreground tree as a decal.
    for _,v in ipairs(visible)do
        local shadow=add(v.sx-side*v.shadowWidth*.10,v.py,v.shadowWidth,v.shadowHeight,vmath.vector4(1,1,1,1))
        gui.set_material(shadow,"alpine_backdrop")
        gui.set(shadow,"alpine_view",vmath.vector4(0,sun,1,2))
    end
    for _,v in ipairs(visible)do
        local q=v.q
        local light=(.69+growth*.13)+(3-q.depth)*.073
        local tint=q.depth>=2 and vmath.vector4(light*.78,light*.98,light,1)
            or vmath.vector4(light*.95,light,light*.85,1)
        local n=add(v.cx,v.cy,v.sw,v.sh,tint)
        gui.set_texture(n,"species_bank")
        gui.play_flipbook(n,q.name)
        if q.flip then gui.set_scale(n,vmath.vector3(-1,1,1)) end
    end
    if self.android_probe and self.view=="region" then
        local probe=table.concat({r.id,self.world.meta.year,w,h},":")
        if self.rainforest_panorama_probe~=probe then
            self.rainforest_panorama_probe=probe
            print(("EON ANDROID RAINFOREST PAINTED region=%d year=%d wet=%.6f life=%.6f relief=%.6f elements=%d"):
                format(r.id,self.world.meta.year,p.wet,p.life,p.relief,#visible))
        end
    end
    return true
end

function M.habitat(self,region,x,y,w,h,ui,caption)
    local p=M.habitat_profile(self.world,region,ui.local_climate)
    if not p then
        M.record(self,{},"unconfirmed_habitat",x,y,w,h,ui)
        return false
    end
    if p.biome=="ocean" then
        local key=(self.world.meta.seed%65521*53+p.region_id*7907)%65521
        local n=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
        gui.set_material(n,"chronicle_plate")
        gui.set(n,"plate_view",vmath.vector4((key%179)/23,.30+key%71/220,w/h,ui.civic and 5.25 or 5))
        gui.set(n,"plate_land",vmath.vector4(p.coast or 0,p.ice,p.warmth,key%2))
    elseif p.biome=="rainforest" and ((ui.panorama and self.view=="region")
        or (ui.forest_card and self.view=="map"))
        and forest_vista(self,self.world.planet.map.regions[p.region_id],x,y,w,h,ui) then
        -- The live selected rainforest has its own grounded foliage depth.
    else
        plate(self,p,p.biome,x,y,w,h,ui)
    end
    if caption then
        local label=p.biome=="ocean" and p.ice>=.53 and "ИЛЛЮСТРАЦИЯ  ·  ЛЁД" or "ИЛЛЮСТРАЦИЯ"
        local span=p.biome=="ocean" and p.ice>=.53 and 122 or 85
        ui.box(self,x-w*.5+span*.5+5,y+h*.5-12,span,17,vmath.vector4(.023,.055,.083,.82))
        ui.text(self,x-w*.5+span*.5+5,y+h*.5-12,label,.34,ui.colors.text)
    end
    return true
end

-- Use one rule for any image that lacks a recorded subject. A place name
-- below a symbol is factual metadata, not permission to invent a scene.
function M.record(self,event,source,x,y,w,h,ui,options)
    options=options or {}
    local region=options.live
    if region and M.creator_site(self.world,event)==region and palette[region.biome] then
        plate(self,event,region.biome,x,y,w,h,ui)
        local text=("РЕГИОН %d  ·  %s  ·  ИЛЛЮСТРАЦИЯ СРЕДЫ"):format(region.id,options.biome or "")
        ui.box(self,x,y-h*.5+9,w,18,vmath.vector4(.023,.055,.083,.92))
        ui.text(self,x,y-h*.5+9,text,.43,ui.colors.text)
        return true
    end
    local theme=themes[source] or themes.other
    local n=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_material(n,"chronicle_plate")
    gui.set(n,"plate_view",vmath.vector4(theme[5],.5,w/h,4))
    gui.set(n,"plate_land",vmath.vector4(theme[2],theme[3],theme[4],0))
    ui.text(self,x,y-h*.18,theme[1],math.min(.53,h*.006),ui.colors.text)
    local region_id=options.site and options.site.region_id
    local scope=region_id and ("  ·  РЕГИОН "..region_id)
        or options.creator and "  ·  БЕЗ УКАЗАНИЯ МЕСТА" or ""
    ui.text(self,x,y-h*.33,"УСЛОВНЫЙ ЗНАК"..scope,math.min(.40,h*.005),ui.colors.muted)
    return false
end

function M.draw(self,event,biome,x,y,w,h,earlier,ui)
    local function caption(label)
        ui.box(self,x,y-h*.5+9,w,18,vmath.vector4(.023,.055,.083,.92))
        ui.text(self,x,y-h*.5+9,label,.43,ui.colors.text)
    end
    if event.source=="speciation" then
        local subject=M.subject(self.world,event)
        local spr=plate(self,event,"study",x,y,w,h,ui)
        if not subject then
            caption("Облик не сохранился")
            return true
        end
        local seed=self.world.meta.seed
        local _,scale,_,swims=Fauna.shape(subject,seed)
        local span=math.min(w*.82,h*.72*scale,250)
        local contact=y-h*.5+16+math.min(h*.108,36)
        if not swims then
            spr("slate",-.17,nil,.171,.61)
            spr("slate",.162,nil,.160,.74,1,true)
            spr("slate",-.015,nil,.18,.84)
            ui.shadow(self,x,contact,span*.71,h*.087,.58)
        end
        local node=Fauna.draw(subject,seed,x,swims and y+h*.04 or contact,h*.72,
            {anchored=not swims,max_width=span})
        if node then self.nodes[#self.nodes+1]=node end
        caption(node and ("Реконструкция  ·  "..Names.role(subject)) or "Облик не сохранился")
        return true,node and subject
    end
    if event.source=="biome" and (not palette[biome] or not palette[earlier]) then
        ui.box(self,x,y,w,h,ui.colors.panel_alt)
        caption("Нет данных для сравнения")
        return true
    end
    if not palette[biome] then return false end
    if not earlier then plate(self,event,biome,x,y,w,h,ui); return true end
    plate(self,event,earlier,x-w*.25,y,w*.5,h,ui)
    plate(self,event,biome,x+w*.25,y,w*.5,h,ui)
    ui.box(self,x,y,1,h,ui.colors.season)
    caption("Реконструкция")
    for _,side in ipairs({-1,1}) do
        local cx=x+side*w*.25
        ui.box(self,cx,y+h*.5-10,46,16,vmath.vector4(.023,.055,.083,.76))
        ui.text(self,cx,y+h*.5-10,side<0 and "ДО" or "ПОСЛЕ",.40,side<0 and ui.colors.text or ui.colors.accent)
    end
    return true
end
return M
