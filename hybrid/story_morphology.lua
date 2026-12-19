-- Repeatable decomposition of an illustrated organism into posed parts.
local M={}
local Ecotype=require "scripts.story_ecotype"
local Burrow=require "hybrid.story_burrow_shape"
local Filter=require "hybrid.story_filter_shape"
local function clip(n,low,high)
    return math.max(low,math.min(high,n))
end
local function number(n,d) return tonumber(n) or d end
local function key(seed,id)
    local n=math.abs(math.floor(number(seed,0)))%65521
    for i=1,#id do n=(n*31+id:byte(i))%65521 end
    return n
end
-- Tidal K2 has no mobile anatomy. Seed poses the mineral plates, while
-- founder traits hold its silhouette steady as the population changes.
function M.mineral_colony(sp,seed)
    local k=key(seed,sp.id)
    local t=sp.founder_traits or sp.traits or {}
    local function rand()
        k=(k*25173+13849)%65521
        return k/65521
    end
    local ratio=1.48+rand()*.19
    local plates=clip(number(t.defense,.70),0,1)
    local parts={}
    local function add(sprite,x,y,w,h,ang,shade)
        parts[#parts+1]={sprite=sprite,x=x,y=y,w=w,h=h,angle=ang,shade=shade,pivot="center"}
    end
    add("k2_foot",0,.155,.98,.31,0,1)
    -- Low, asymmetric crest: all plates visibly emerge from the same foot.
    add("k2_sail",-.25,.358,.25,.49,20+rand()*9,.84)
    add("k2_sail", .24,.380+rand()*.028,.235,.51,-21-rand()*11,.91)
    add("k2_sail",-.052,.487,.311,.66+plates*.054,7+rand()*9,1)
    add("k2_sail", .139,.339,.195,.38,-9-rand()*12,.97)
    return {ratio=ratio,kind="mineral_colony",parts=parts}
end

function M.plan(sp,seed)
    if not sp or not sp.story_origin then return nil end
    local root=(sp.lineage_id or sp.id):match("^[^/]+")
    if root~="spore_fern" and root~="burrower" and root~="filter_feeder" then return nil end
    local origin=sp.story_origin
    local t=sp.founder_traits or sp.traits or {}
    local k=key(seed,sp.id)
    local function rand()
        k=(k*25173+13849)%65521
        return k/65521
    end
    local profile=Ecotype.profile(sp)
    if root=="filter_feeder" then
        if not profile then return nil end
        return Filter.plan(origin,t,profile,rand)
    end
    if root=="burrower" then
        if not profile then return nil end
        return Burrow.plan(origin,t,profile,rand)
    end
    local climate=clip(number(origin.temperature,.50),0,1)
    local moisture=clip(number(origin.moisture,.5),0,1)
    local cold=profile=="alpine_fern"
    if not cold and profile~="forest_fern" then return nil end
    local silhouette=clip(climate*.47+moisture*.53,0,1)
    local ratio=cold and (2.50+(1-silhouette)*.34) or (1.38+(.94-silhouette)*.42)
    local layers={}
    local function part(sprite,x,y,w,h,angle,mirror,shade)
        layers[#layers+1]={sprite=sprite,x=x,y=y,w=w,h=h,angle=angle or 0,mirror=not not mirror,shade=shade or 1}
    end
    local density=cold and 3 or (4+math.floor(clip(number(t.moisture_optimum,moisture),0,.99)*2))
    local spread=clip(.94+.11*(number(t.tolerance,.5)-.5),.85,1.08)
    for i=1,density do
        local frac=i/density
        local length=(cold and (.29+frac*.18) or (.33+frac*.13))*spread
        local angle=cold and 29-frac*28 or 67-frac*48
        local y=cold and (.06+(1-frac)*.13) or (.06+(1-frac)*.20)
        local aspect_factor=(cold and 2.67 or 3.25) + silhouette*.35
        for direction=-1,1,2 do
            local trim=.92+rand()*.16
            local frond_h=length*trim*ratio/aspect_factor
            local anchor=math.max(y,frond_h*.51+.018)
            part("morph_frond",direction*.024,anchor,length*trim,frond_h,
                direction*(angle+(rand()-.5)*11),direction<0,.76+frac*.19+rand()*.05)
        end
    end
    part("morph_crown",0,-.018,cold and .179 or .245,cold and .62 or .67,0,false,1)
    return {ratio=ratio,kind=cold and "rosette" or "canopy",parts=layers}
end
function M.mount(plan,x,y,w,h,color,opts)
    local root=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
    gui.set_texture(root,"story_fauna")
    gui.play_flipbook(root,"morph_blank")
    gui.set_color(root,vmath.vector4(1,1,1,color[4]))
    local animal=plan.kind=="burrow_compact" or plan.kind=="burrow_broad"
    local swimmer=plan.kind=="filter_swimmer"
    local base=opts.portrait and not swimmer and -h*(animal and .50 or plan.kind=="mineral_colony" and .43 or .30) or 0
    if (animal or swimmer) and opts.facing and opts.facing<0 then gui.set_scale(root,vmath.vector3(-1,1,1)) end
    for _,p in ipairs(plan.parts) do
        local node=gui.new_box_node(vmath.vector3(p.x*w,p.y*h+base,0),vmath.vector3(p.w*w,p.h*h,0))
        gui.set_texture(node,"story_fauna")
        gui.play_flipbook(node,p.sprite)
        gui.set_pivot(node,p.pivot=="center" and gui.PIVOT_CENTER or (p.sprite=="morph_crown" and gui.PIVOT_S or gui.PIVOT_W))
        gui.set_parent(node,root,false)
        if plan.portrait_nodes then plan.portrait_nodes[#plan.portrait_nodes+1]=node end
        gui.set_inherit_alpha(node,true)
        local lush=plan.kind=="canopy" and p.sprite=="morph_frond"
        gui.set_color(node,vmath.vector4(color[1]*p.shade*(lush and .93 or 1),color[2]*p.shade,
            color[3]*p.shade*(lush and .82 or 1),1))
        if p.angle~=0 then gui.set_rotation(node,vmath.vector3(0,0,p.angle)) end
        if p.mirror then gui.set_scale(node,vmath.vector3(-1,1,1)) end
    end
    return root
end
return M
