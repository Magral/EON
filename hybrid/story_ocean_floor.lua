-- An illustrated cross-section of the actual story region, not a second world.
-- All x/y vocabulary is normalized against the scene and shared with its shader.
local Support=require "hybrid.support"
local M={}
local function clamp(x,lo,hi) return math.max(lo,math.min(hi,x)) end
local function unit(x) return clamp(x,0,1) end
local function seed_roll(seed,id)
    local s=math.floor(math.abs(seed or 1))%65521
    return (s*25173+id*7349+271)%65521
end
function M.profile(r,seed,shoal)
    local stable=seed_roll(seed,r.id or 1)
    local threshold=r.ocean_threshold or .45
    local depth=unit((threshold-(r.elevation or .32))*3.5)
    local base=(shoal and .329 or .242)-depth*.039
    local amplitude=shoal and (.022+.034*depth) or (.055+.054*depth)
    local phase=2*math.pi*(stable%1643)/1643
    local crest=(shoal and 1.07 or .895)+.024*((stable%319)/319-.5)
    local function bed(f)
        return base+amplitude*math.cos(f*2*math.pi+phase)+.018*math.cos(f*5*math.pi-1.6*phase)
    end
    return {key=stable,depth=depth,base=base,amplitude=amplitude,phase=phase,crest=crest,bed=bed}
end
function M.mount(r,seed,cx,cy,W,H,shoal,soft_surface)
    local p=M.profile(r,seed,shoal)
    local nodes={}
    local function pos(x,y) return vmath.vector3((x-.5)*W,(y-.5)*H,0) end
    local panel=gui.new_box_node(vmath.vector3(cx,cy,0),vmath.vector3(W,H,0))
    gui.set_clipping_mode(panel,gui.CLIPPING_MODE_STENCIL)
    gui.set_clipping_visible(panel,false)
    nodes[#nodes+1]=panel
    local function box(x,y,w,h)
        local node=gui.new_box_node(pos(x,y),vmath.vector3(w*W,h*H,0))
        gui.set_parent(node,panel,false)
        nodes[#nodes+1]=node
        return node
    end
    local scene=box(.5,.5,1,1)
    gui.set_material(scene,"story_ocean_floor")
    local params=vmath.vector4((p.key%940)/49,0,W/H,p.depth)
    gui.set(scene,"floor_parameters",params)
    gui.set(scene,"floor_shape",vmath.vector4(p.base,p.amplitude,p.phase,p.crest))
    if soft_surface then gui.set(scene,"surface_optics",vmath.vector4(1,0,0,0)) end
    local function sprite(name,x,y,width,h,rgb,alpha,anchor)
        local node=box(x,y,width,h)
        gui.set_texture(node,"ocean_sprites")
        gui.play_flipbook(node,name)
        if anchor then gui.set_pivot(node,gui.PIVOT_S) end
        gui.set_color(node,vmath.vector4(rgb[1],rgb[2],rgb[3],alpha))
        return node
    end
    local function random()
        p.key=(p.key*25173+13849)%65521
        return p.key/65521
    end
    local cold={.30,.51,.51}
    local rock={.52,.62,.56};local reed={.50,.70,.59};local grounded={}
    for i=1,5 do
        local x=(i-.5)/5+(random()-.5)*.11
        local h=(.075+random()*.07)*(1+.40*p.depth)
        local width=h*H/W*(1.9+random()*.72)
        local y=Support.anchor(function(f) return p.bed(f)*.51+.112 end,x,width,h,nil,.15)
        sprite(i%2==0 and "shale" or "slate",x,y,width,h,cold,.55,true)
    end
    if shoal then
        -- Atmospheric perspective uses the existing atlas, not a baked backdrop.
        local bands={{.18,.34,1.08,.72},{.62,.31,.89,.52},{.47,.19,1.32,.81}}
        for i,b in ipairs(bands) do
            local x=b[1]+(random()-.5)*.24
            local h=b[2]+random()*.08
            local y=.16+i*.029
            sprite(i==2 and "slate" or "shale",x,y,b[3],h,{.17+.035*i,.35+.029*i,.38+.017*i},b[4],true)
        end
    end
    -- Leave clear central room for settlement props; frame the seabed laterally.
    for i=1,16 do
        local right=i>8
        local x=(right and .87 or .015)+random()*.115
        local name,aspect
        if i%4==0 then name,aspect="slate",2.45
        elseif i%4==1 then name,aspect="boulder",1.94
        elseif i%4==2 then name,aspect="seagrape",1.63
        else name,aspect="reeds",1.0 end
        local h=.047+random()*.155
        local width=h*H/W*aspect
        grounded[#grounded+1]={name=name,x=x,h=h,width=width,y=Support.anchor(p.bed,x,width,h,nil,.11),
            tint=(name=="reeds" or name=="seagrape") and reed or rock}
    end
    table.sort(grounded,function(a,b) return a.y>b.y end)
    for _,g in ipairs(grounded) do
        sprite("shadow",g.x,g.y+g.h*.011,g.width*1.12,g.h*.13,{.027,.073,.064},.72,false)
        sprite(g.name,g.x,g.y,g.width,g.h,g.tint,.93,true)
    end
    return {nodes=nodes,panel=panel,water=scene,params=params,surface=p.crest,
        support=function(f,width) return Support.anchor(p.bed,f,width,.13,nil,.09) end,
        swim=function(f,lift) return clamp(p.bed(f)+(lift or .22),.32,p.crest-.17) end}
end
function M.update(scene,t)
    if not (scene and scene.water) then return end
    scene.params.y=t or 0
    gui.set(scene.water,"floor_parameters",scene.params)
end
return M
