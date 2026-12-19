-- An illustrative under-ice vignette built from the existing painted atlas.
-- Does not present this isolated colony as a species entry or map population.
local Morphology=require "hybrid.story_morphology"
local M={}

-- A magnified texture sample, not the number of branches or occupied area.
-- Reuse the painted shields in overlapping rows to distinguish the shape.
local function mount_microshield(seed,x,y,w,h,parent)
    local k=math.floor(tonumber(seed) or 0)%65521
    local parts={{sprite="k2_foot",x=0,y=.104,w=1,h=.26,angle=0,shade=.91,pivot="center"}}
    for row=1,2 do
        for n=1,(row==1 and 6 or 7) do
            k=(k*25173+13849)%65521
            local u=k/65521
            parts[#parts+1]={sprite="k2_sail",x=(n-(row==1 and 3.5 or 4))*.113,
                y=.31-(row-1)*.116,h=.24+u*.14,w=.139+u*.022,
                angle=(n-4)*9+(u-.5)*8,shade=row==1 and .71 or .94,pivot="center"}
        end
    end
    local shape={kind="mineral_colony",parts=parts}
    local node=Morphology.mount(shape,x,y,w,h,{.67,.96,.93,1},{anchored=true})
    gui.set_parent(node,parent,false)
end

-- A magnified anatomical detail, not a reconstruction of past abundance.
function M.detail(seed,x,y,w,h)
    local panel=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
    gui.set_color(panel,vmath.vector4(.025,.092,.127,1))
    mount_microshield(seed,0,-h*.20,w*.87,h*.95,panel)
    return panel
end

function M.mount(colony,seed,x,y,w,h)
    local panel=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
    gui.set_clipping_mode(panel,gui.CLIPPING_MODE_STENCIL)
    gui.set_clipping_visible(panel,false)
    local function box(u,v,ww,hh,r,g,b,a)
        local node=gui.new_box_node(vmath.vector3(u*w,v*h,0),vmath.vector3(ww*w,hh*h,0))
        gui.set_color(node,vmath.vector4(r,g,b,a or 1))
        gui.set_parent(node,panel,false)
        return node
    end
    local function rock(id,u,v,ww,hh,r,g,b,a,roof)
        local node=box(u,v,ww,hh,r,g,b,a)
        gui.set_texture(node,"ocean_sprites")
        gui.play_flipbook(node,id)
        if roof then gui.set_scale(node,vmath.vector3(1,-1,1)) end
    end
    for i=1,16 do
        local f=(i-.5)/16
        local glow=math.sin(math.pi*f)
        box(0,f-.5,1.01,1/16+.004,.026+.034*glow,.073+.080*glow,.104+.106*glow)
    end
    rock("shale",-.29,.46,.60,.37,.45,.67,.78,.85,true)
    rock("slate",.18,.48,.72,.24,.49,.70,.80,.83,true)
    rock("boulder",-.37,-.31,.45,.27,.39,.51,.51,.80)
    rock("slate",.29,-.37,.57,.27,.30,.48,.46,.92)
    rock("shale",-.05,-.435,1.13,.25,.40,.54,.51,1)
    local morph=colony.microshield
    if colony.alive and colony.ordinary_biomass>0 then
        local plan=Morphology.mineral_colony(colony,seed)
        -- Shorter, overlapping shields differentiate the sheltered form
        -- without suggesting mobile anatomy, new branches, or new counts.
        for i,p in ipairs(plan.parts) do
            p.y,p.h=p.y*.78,p.h*.78
            if i>1 then p.angle=p.angle*1.16 end
        end
        local mineral=Morphology.mount(plan,morph and -w*.17 or 0,-h*.35,w*.59,h*.88,{.83,.96,1,1},{anchored=true})
        gui.set_parent(mineral,panel,false)
    end
    if morph then
        if colony.ordinary_biomass==0 then
            mount_microshield(seed,0,-h*.35,w*.68,h,panel)
        else
            box(.271,.182,.414,.52,.25,.58,.59,.9)
            box(.271,.182,.401,.489,.022,.075,.092,.98)
            mount_microshield(seed,w*.271,h*.052,w*.356,h*.55,panel)
            local caption=gui.new_text_node(vmath.vector3(w*.271,-h*.023,0),"УВЕЛИЧЕНО")
            gui.set_font(caption,"default")
            gui.set_scale(caption,vmath.vector3(.32,.32,1))
            gui.set_color(caption,vmath.vector4(.49,.74,.72,1))
            gui.set_parent(caption,panel,false)
        end
    end
    return panel
end

-- A wide, procedurally composed habitat plate. The qualitative layers show
-- what belongs in this habitat, not the cave's measured shape or dwelling plan.
function M.community(seed,site,has_mats,x,y,w,h)
    local plate=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
    gui.set_clipping_mode(plate,gui.CLIPPING_MODE_STENCIL)
    gui.set_clipping_visible(plate,false)
    local k=(seed+site*4057)%65521
    local function rand()
        k=(k*25173+13849)%65521
        return k/65521
    end
    local function box(u,v,ww,hh,r,g,b,a)
        local node=gui.new_box_node(vmath.vector3(u*w,v*h,0),vmath.vector3(ww*w,hh*h,0))
        gui.set_color(node,vmath.vector4(r,g,b,a or 1))
        gui.set_parent(node,plate,false)
        return node
    end
    local function asset(id,u,v,ww,hh,r,g,b,a,angle,mirror)
        local node=box(u,v,ww,hh,r,g,b,a)
        gui.set_texture(node,"ocean_sprites")
        gui.play_flipbook(node,id)
        if angle then gui.set_rotation(node,vmath.vector3(0,0,angle)) end
        if mirror then gui.set_scale(node,vmath.vector3(1,-1,1)) end
        return node
    end
    local function fleck(u,v,size,r,g,b,a)
        local node=box(u,v,size/w,size/h,r,g,b,a)
        gui.set_rotation(node,vmath.vector3(0,0,45))
    end

    for i=1,28 do
        local f=(i-.5)/28
        local dusk=f^1.8
        box(0,f-.5,1.005,1/28+.003,.027+.11*dusk,.050+.28*dusk,.099+.30*dusk)
    end
    asset("slate",-.30,-.18,.72,.44,.22,.44,.50,.70,-13)
    asset("shale", .36,-.17,.71,.50,.20,.40,.48,.69, 13)
    asset("slate",-.33,.48,.75,.30,.29,.70,1,.88,-8,true)
    asset("shale", .28,.51,.69,.38,.36,.83,1,.94, 9,true)
    asset("slate",-.34,.48,.60,.21,.46,.91,1,.85,-4,true)
    for i=1,16 do
        local u,v,a=(rand()-.5)*.88,rand()*.55-.28,.13+rand()*.18
        fleck(u,v,.7+rand()*1.7,.67,.92,.89,a)
    end
    asset("shale",-.33,-.43,.68,.34,.21,.43,.58,1,-9)
    asset("slate", .33,-.45,.78,.39,.25,.48,.62,1,7)
    asset("boulder",-.13,-.39,.53,.26,.35,.53,.57,1,-5)

    if has_mats then
        -- Small bands indicate the documented substrate, not its extent/biomass.
        for _,patch in ipairs({{-.40,-.335,.16},{.21,-.293,.20},{.38,-.359,.20}}) do
            for i=1,7 do
                local f=rand()
                local u=patch[1]+(rand()-.5)*patch[3]
                local v=patch[2]+(rand()-.5)*.032
                asset("slate",u,v,.052+f*.037,.022+f*.019,.49+.27*f,.46+.19*f,.22+.10*f,
                    .72+f*.23,(rand()-.5)*28)
            end
        end
    end
    -- The established K2 design has two unequal shields flanking a visible
    -- soft body. This representative is not the separately tracked keeper.
    local roll=(rand()-.5)*8
    local shape={kind="mineral_colony",parts={
        {sprite="k2_foot",x=0,y=.15,w=1,h=.33,angle=0,shade=1,pivot="center"},
        {sprite="k2_sail",x=-.26,y=.27,w=.29,h=.29,angle=33+roll,shade=.78,pivot="center"},
        {sprite="k2_sail",x=.16,y=.36,w=.38,h=.48,angle=-38+roll,shade=1,pivot="center"}
    }}
    local organism=Morphology.mount(shape,-w*.12,-h*.35,math.min(w*.63,h*1.41),h*.91,
        {.86,.99,.96,1},{anchored=true})
    gui.set_parent(organism,plate,false)
    return plate
end

return M
