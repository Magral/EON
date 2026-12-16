-- An illustrative under-ice vignette built from the existing painted atlas.
-- Does not present this isolated colony as a species entry or map population.
local Morphology=require "hybrid.story_morphology"
local M={}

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
    if colony.alive then
        local plan=Morphology.mineral_colony(colony,seed)
        -- Shorter, overlapping shields differentiate the sheltered form
        -- without suggesting mobile anatomy, new branches, or new counts.
        for i,p in ipairs(plan.parts) do
            p.y,p.h=p.y*.78,p.h*.78
            if i>1 then p.angle=p.angle*1.16 end
        end
        local mineral=Morphology.mount(plan,0,-h*.35,w*.59,h*.88,{.83,.96,1,1},{anchored=true})
        gui.set_parent(mineral,panel,false)
    end
    return panel
end

return M
