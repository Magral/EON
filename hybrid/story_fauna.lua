-- Illustrated portrait and scene residents share exactly the same asset selection.
-- Air/water positioning stays in the scene composer; land poses anchor at feet.
local M={}
local Ecotype=require "scripts.story_ecotype"
local Morphology=require "hybrid.story_morphology"
-- Keep the established proportions (including the procedural body factor).
local aspect={alpine_fern=700/260,warm_burrow=700/216,grazer_a=539/470,grazer_b=535/358,filter_a=611/220,filter_b=608/229,
    mats=466/242,plant=501/355,burrow=471/226,stalker=503/359,scavenger=469/299,apex=507/344}
-- Native dimensions of the current packed atlas source files. Several
-- original paintings have since been constrained to 480 pixels wide.
local raster={alpine_fern={480,178},warm_burrow={480,148},grazer_a={480,419},grazer_b={480,321},
    filter_a={480,173},filter_b={480,181},mats={466,242},plant={480,340},burrow={471,226},
    stalker={480,343},scavenger={469,299},apex={480,326}}
local name_by_root={grazer="grazer",filter_feeder="filter",cyanobacteria="mats",spore_fern="plant",
    burrower="burrow",stalker="stalker",scavenger="scavenger",apex="apex"}
local color_profiles={
    {1.0,1.0,1.0},{.95,.96,1.0},{1.0,.95,.87},{.91,.96,.90},
}
local function hash(seed,key)
    local n=math.abs(math.floor(tonumber(seed) or 0))%65521
    for i=1,#key do n=(n*31+key:byte(i))%65521 end
    return n
end
local K2="kalduzh_precursor"
function M.is_mineral_colony(species)
    return type(species)=="table" and (species.id==K2 or species.lineage_id==K2)
end
local function shape(species,seed)
    if type(species)~="table" or type(species.id)~="string" then return end
    local id=species.id
    if M.is_mineral_colony(species) then
        local plan=Morphology.mineral_colony(species,seed)
        return "k2_foot",plan.ratio,{1,1,1},false,plan
    end
    local lineage=type(species.lineage_id)=="string" and species.lineage_id or id
    local root=(lineage:match("^[^/]+") or id):gsub("_s%d.*$","")
    local family=name_by_root[root] or name_by_root[id:gsub("_s%d.*$","")]
    if not family then return end
    local traits=species.traits or {}
    local roll=hash(seed,id)
    local variant=(roll%2==0 and "_a" or "_b")
    local niche=Ecotype.profile(species)
    local file=(aspect[niche] and niche) or (aspect[family] and family or family..variant)
    local tint=color_profiles[1+math.floor(roll/19)%#color_profiles]
    local body=.96+.11*(traits.mobility or .5)
    local plan=Morphology.plan(species,seed)
    return file,plan and plan.ratio or aspect[file]*body,tint,family=="filter",plan
end
M.shape=shape
-- Fit against the occupied scene area and the actual raster, not a
-- square slot. Only the dossier uses this; story residents and tree icons
-- keep their existing scale and poses. Multipart reconstructions retain
-- their original cap because the stamped pieces have different bounds.
function M.dossier_box(species,seed,max_w,max_h,pixels_per_unit)
    local file,ratio,_,_,plan=shape(species,seed)
    if not file then return 0,0 end
    if plan then
        max_h=math.min(max_h,190.44)
        max_w=max_w*.82
    else
        local source=raster[file]
        local scale=math.max(.001,pixels_per_unit or 1)
        max_w=math.min(max_w,source[1]/scale)
        max_h=math.min(max_h,source[2]/scale)
    end
    local h=math.min(max_w/ratio,max_h)
    return h*ratio,h
end
function M.draw(species,seed,x,y,height,opts)
    opts=opts or {}
    local file,ratio,tint,swims,plan=shape(species,seed)
    if not file then return nil end
    height=math.max(1,height)
    local width=height*ratio
    if opts.max_width and width>opts.max_width then
        height=height*opts.max_width/width
        width=opts.max_width
    end
    if plan then
        local shade=opts.shade or 1
        return Morphology.mount(plan,x,y,width,height,{tint[1]*shade,tint[2]*shade,tint[3]*shade,opts.alpha or 1},opts)
    end
    local node=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(width,height,0))
    gui.set_texture(node,"story_fauna")
    gui.play_flipbook(node,file)
    if opts.anchored or not opts.portrait and not swims and opts.anchored~=false then
        gui.set_pivot(node,gui.PIVOT_S)
    end
    if opts.facing and opts.facing<0 then gui.set_scale(node,vmath.vector3(-1,1,1)) end
    local shade=opts.shade or 1
    gui.set_color(node,vmath.vector4(tint[1]*shade,tint[2]*shade,tint[3]*shade,opts.alpha or 1))
    return node
end
-- A quiet study card, not a proxy animal (nor a role atlased as a
-- likeness). Bare symbols share the Chronicle plate and stay legible in
-- portrait rails. In-world residents omit their body if it is unrecorded.
function M.unrecorded(x,y,diameter,opts)
    opts=opts or {}
    local scene=opts.portrait==false and not opts.notice
    local h=math.max(1,diameter*.39)
    local w=math.max(1,math.min(opts.max_width or diameter,diameter*.86))
    local node=gui.new_box_node(vmath.vector3(x,y+(opts.anchored and h*.5 or 0),0),vmath.vector3(w,h,0))
    if scene then
        gui.set_color(node,vmath.vector4(0,0,0,0))
    else
        gui.set_material(node,"chronicle_plate")
        gui.set(node,"plate_view",vmath.vector4(4,.5,w/h,4))
        gui.set(node,"plate_land",vmath.vector4(.29,.50,.53,0))
    end
    return node
end
M.supported=function(species,seed) return shape(species,seed)~=nil end
return M
