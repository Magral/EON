-- Ordinary worlds register the body when the society is founded, not when
-- a technology unlocks. Art reconstructed for the community isn't a deed.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local P=require "hybrid.figure_portrait"
local Q=require "scripts.figure_epoch_style"
local G=require "scripts.figure_epoch_gallery"
local R=require "scripts.figures_reader"
local F=require "hybrid.story_fauna"
local T=require "scripts.figure_family_tree"
local C=require "scripts.civic_illustration"

local function step(w,year)
    while w.meta.year<year do
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
end
local function shape(w)
    for _,s in ipairs(w.planet.biosphere.species) do
        if s.id=="filter_feeder" then return F.shape(s,w.meta.seed) end
    end
end
local choose="filter_b_swimming"
local w=assert(W.new_standard(1466206,true,true))
assert(shape(w)=="filter_b" and #w.civilization.societies==0)
step(w,81)
local f=assert(R.select(w,1,1))
local l=f.line
assert(l.founding.year==81 and f.person.name=="Каор" and l.portrait_base.f=="filter_b" and shape(w)=="filter_b")
assert(not Q.resolve(w,l,f.person,Q.date(w,l,f.person)))
assert(P.reconstructed_body(l,f.person)==choose and l.portrait_base.body==choose)
assert(not P.civic_image(l,f.person,nil))
local face=assert(P.describe(l,f.person))
assert(face.file==choose and face.ratio>2 and shape(w)=="filter_b")
step(w,114)
local v=assert(R.select(w,1,9));local p=v.person
assert(p.id=="lineage.civilization_1.9" and p.portrait.k==1271062809)
local a=assert(P.describe(l,p))
assert(a.body==choose and p.adult_year==118 and p.first_seen==112)
assert(not Q.resolve(w,l,p,Q.date(w,l,p,133)) and not Q.resolve(w,l,p,Q.date(w,l,p)))
local premature={form=1,kit=2,material="worked_stock",style=require("scripts.civic_technology_rules").subsistence.aquatic.technology,
    source=133,material_source=133,year=114}
assert(not P.civic_image(l,p,premature))
assert(#G.rows({world=w,world_index=1},v)==0)
step(w,142)
v=assert(R.select(w,1,9));p=v.person
local stamp=E.Save.boundary_stamp(w)
local rows=G.rows({world=w,world_index=1},v)
assert(#rows==2 and rows[1].kin_id==21 and not rows[1].event_id and rows[1].year==123 and rows[2].event_id==180)
local early=rows[1].outfit
assert(early.year==123 and early.source==133 and P.civic_image(l,p,early)=="citizen_filter_swimming_bed")
local later=assert(Q.resolve(w,l,p,Q.date(w,l,p,180)))
local b=assert(P.describe(l,p))
assert(later.year==142 and later.source==180 and P.civic_image(l,p,later)=="citizen_filter_swimming_metal")
assert(P.comparison_pair(l,p,early,later))
local wrong={};for k,value in pairs(later) do wrong[k]=value end
wrong.material_source=133;assert(not P.civic_image(l,p,wrong))
wrong.material_source=180;wrong.style="Несуществующая технология";assert(not P.civic_image(l,p,wrong))
assert(a.body==b.body and a.flip==b.flip and a.mark_x==b.mark_x and a.mark_y==b.mark_y and a.ratio==b.ratio)
assert(p.parent_id and T.index(l,142).parents[9] and p.portrait.k==1271062809 and shape(w)=="filter_b")
assert(not Q.resolve(w,l,p,Q.date(w,l,p,133)))
assert(E.Save.boundary_stamp(w)==stamp)
local lineage=l.portrait_base
local source=lineage.f;lineage.f="filter_a"
assert(not P.reconstructed_body(l,p))
lineage.f=source;lineage.kind="filter_swimmer"
assert(not P.reconstructed_body(l,p))
lineage.kind=nil
if sys and sys.get_application_path then
    assert(E.Save.save(w,"filter_b_swimming_proof"))
    local loaded=assert(E.Save.load("filter_b_swimming_proof"))
    local v2=assert(R.select(loaded,1,9))
    assert(P.reconstructed_body(v2.line,v2.person)==choose and E.Save.boundary_stamp(loaded)==stamp)
end
assert(E.Save.boundary_stamp(w)==stamp)
-- An older record has no new body key. Neither its base recipe nor its
-- existing paired artwork is replaced by advancing or reopening its UI.
lineage.body=nil
local old_stamp=E.Save.boundary_stamp(w)
assert(not P.reconstructed_body(l,p) and P.describe(l,p).file=="filter_b")
assert(P.civic_image(l,p,early)=="citizen_filter_b_bed" and P.civic_image(l,p,later)=="citizen_filter_b_frame")
local still=G.rows({world=w,world_index=1},v)
assert(#still==2 and P.comparison_pair(l,p,still[1].outfit,still[2].outfit))
assert(still[1].kin_id==21 and not still[1].event_id and still[1].year==123
    and still[1].outfit.source==133 and still[2].event_id==180 and E.Save.boundary_stamp(w)==old_stamp)
assert(not P.civic_image(l,p,premature))
lineage.body=choose
assert(E.Save.boundary_stamp(w)==stamp)
print("AQUATIC BODY AND GEAR",w.meta.seed,l.name,f.person.name,p.name,p.id,p.portrait.k,early.year,later.year,stamp,"old gallery distinct")

-- A naturally observed variant has its own exact species ID but the same
-- recorded flat morphology. It does not get merged into the root family.
local variant=assert(W.new_standard(15050,true,true))
step(variant,241)
local heir=assert(R.select(variant,2,1))
assert(heir.line.founding.year==241 and heir.line.species_id=="filter_feeder_s11")
assert(heir.person.species_id==heir.line.species_id and heir.line.portrait_base.f=="filter_b")
assert(P.describe(heir.line,heir.person).file==choose)
assert(not P.describe(l,heir.person))
print("AQUATIC DISTINCT VARIANT",variant.meta.seed,heir.line.name,heir.line.species_id,heir.person.id)

-- Two genuinely founded ocean settlements use the same presentation body
-- as their exact family. Wild art and foreign/stale records do not qualify.
local function settled(world,r,id,sid,year)
    local region=world.planet.map.regions[r]
    local town,society=E.Civilization.region(world,r)
    local species=require("scripts.species_names").find(world,id)
    local before=assert(E.Save.boundary_stamp(world))
    local ratio,origin=C.filter_settlement_ratio(world,region,town,society,species)
    assert(region.biome=="ocean" and ratio==1024/396 and origin==year and society.id==sid)
    assert(F.shape(species,world.meta.seed)=="filter_b")
    local found
    for _,q in ipairs(world.civilization.figures.lines) do if q.society_id==sid then found=q end end
    local function reject(owner,key,value)
        local old=owner[key];owner[key]=value
        assert(not C.filter_settlement_ratio(world,region,town,society,species))
        owner[key]=old
    end
    reject(town,"population",0)
    reject(society,"extinct",true)
    reject(species,"extinct",true)
    reject(region,"biome","wetland")
    reject(region,"climate_mean_temperature",.1)
    reject(found,"untraced",year)
    reject(found.founding,"year",year+1)
    reject(found.founding,"settlement_id","wrong")
    reject(found.portrait_base,"body",nil)
    assert(not C.filter_settlement_ratio(world,region,town,society,
        require("scripts.species_names").find(world,id=="filter_feeder" and "burrower" or "filter_feeder")))
    assert(E.Save.boundary_stamp(world)==before)
end
settled(w,75,"filter_feeder","civilization_1",81)
settled(variant,113,"filter_feeder_s11","civilization_2",241)
print("AQUATIC RESIDENT CARD",w.meta.seed,variant.meta.seed,"confirmed ocean; wrong site, variant, date and retired proof rejected")

-- The miniature and adjoining full portrait are alternate views of the
-- same registered creature. The node never borrows the adult outfit from
-- the side plate, and anonymous or differently shaped records stay out.
local cameo={swimmer_thumb=true,w=52,h=52}
local sx,sy,expanded,limits=P.swimmer_stamp(b,cameo)
assert(sx>.67 and sx<.74 and sy>.38 and sy<.48)
assert(expanded.w>cameo.w*3 and expanded.h>cameo.h and limits.w<.4)
assert(not P.swimmer_stamp({file="filter_b"},cameo))
assert(not P.swimmer_stamp({body="burrow_upright"},cameo))
assert(not P.swimmer_stamp(b,{swimmer_thumb=true,citizen=true,w=52,h=52}))
assert(not P.swimmer_stamp(b,{swimmer_thumb=true,w=99,h=52}))
assert(not P.swimmer_stamp(b,{swimmer_thumb=true,w=92,h=92}))
assert(not P.swimmer_stamp(b,{swimmer_thumb=true,tree_large=true,w=96,h=96}))
assert(not P.swimmer_stamp(b,{swimmer_thumb=true,tree_large=true,citizen=true,w=92,h=92}))
assert(P.swimmer_stamp(b,{swimmer_thumb=true,tree_large=true,w=92,h=92}))
assert(not P.swimmer_stamp(b,{w=52,h=52}))
local fw,fh=P.fit_frame(b,expanded,2.5,2)
assert(fw*2.5<=1024.001 and fh*2<=396.001 and fw>cameo.w*2)

local next_year=assert(W.new_standard(1466206,true,true))
step(next_year,93)
step(variant,245)
-- Read the actual source-rendered GUI graph; the sparse family frame may be
-- larger than 75px, but only its explicit tree_large flag identifies it.
-- Keep the existing selected full portrait and the old small-crop guard.
local old_gui,old_vmath=gui,vmath
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec}
local allocated={}
local function set(k)return function(n,a)n[k]=a end end
gui=setmetatable({CLIPPING_MODE_STENCIL="stencil",new_box_node=function(pt,size)
    local n={pt=pt,size=size,kids={}};allocated[n]=true;return n end,
    get_screen_position=function(n)return n.pt end,set_position=set("pt"),set_size=set("size"),
    set_texture=set("texture"),play_flipbook=set("file"),set_material=set("material"),set_scale=set("scale"),
    set=function(n,k,a)n[k]=a end,set_clipping_mode=set("clipping"),set_clipping_visible=set("clipping_visible"),
    set_parent=function(ch,root)ch.parent=root;root.kids[#root.kids+1]=ch end,
    delete_node=function(n)assert(allocated[n]);allocated[n]=nil;for _,ch in ipairs(n.kids)do if allocated[ch]then gui.delete_node(ch)end end end
},{__index=function()return function()end end})
local function near(a,b)return math.abs(a-b)<.00001 end
local function stamps(world,line,index,width,key,child,child_key)
    local prior=E.Save.boundary_stamp(world)
    local v=assert(T.view(line,index,world.meta.year))
    local callback,mini,rail={},0,0
    local expected=line.people[index]
    local function noop() end
    local shell={nodes={},buttons={},world=world}
    local fake={colors={},text=noop,box=noop,button=noop}
    fake.portrait=function(house,person,x,y,d,era,fit,year)
        local identity=assert(P.describe(line,person))
        assert(house==line and identity.body==choose and identity.file==choose)
        local node,paint=assert(P.draw(house,person,x,y,d,era,fit,year))
        assert(paint.body==identity.body and paint.file==identity.file and paint.flip==identity.flip
            and paint.mark_x==identity.mark_x and paint.mark_y==identity.mark_y and paint.variation==identity.variation)
        if d>75 and not fit.tree_large then
            rail=rail+1
            assert(person==expected and person.portrait.k==key and not fit.swimmer_thumb)
            assert(fit.citizen==P.civic_frame(line,person,era))
            assert(not node.clipping and node.texture=="figure_swimming" and node.file==choose)
            local gear=fit.citizen and P.civic_image(line,person,era)
            if gear then assert(#node.kids==1 and node.kids[1].file==gear and node.kids[1].parent==node)
            else assert(#node.kids==0) end
        else
            mini=mini+1
            assert(fit.swimmer_thumb and not fit.citizen)
            -- Both existing natural fixtures yield the same exact sparse
            -- requested 92x92 aperture (94px card stamp), not an enlarged
            -- full-body fallback or an arbitrary relaxation of <=56.
            assert(fit.tree_large==true and d==94 and fit.w==92 and fit.h==92)
            local u,vv,zoom,lim=P.swimmer_stamp(identity,fit)
            assert(u and vv and zoom and lim)
            local bw,bh=P.fit_frame(identity,zoom,1,1)
            assert(node.clipping==gui.CLIPPING_MODE_STENCIL and node.clipping_visible==false and #node.kids==1)
            local sprite=node.kids[1]
            assert(sprite.parent==node and sprite.texture=="figure_swimming" and sprite.file==choose
                and sprite.material=="figure_paint" and #sprite.kids==0)
            assert(sprite.figure_ink.w==identity.pose and sprite.family_ink.w==identity.variation
                and sprite.figure_mark.w==identity.flip and sprite.figure_mark.z==0 and sprite.scale.x==identity.flip)
            assert(near(sprite.size.x,bw) and near(sprite.size.y,bh) and sprite.size.x<=1024 and sprite.size.y<=396)
            assert(near(node.size.x,math.min(fit.w,bw*lim.w)) and near(node.size.y,math.min(fit.h,bh*lim.h)))
            assert(near(node.pt.x,x) and near(node.pt.y,y)
                and near(sprite.pt.x+(u-.5)*bw*identity.flip,node.pt.x)
                and near(sprite.pt.y+(.5-vv)*bh,node.pt.y))
            callback[person.id]=person.portrait.k
            if type(person.adult_year)=="number" and person.adult_year>world.meta.year then assert(not era) end
        end
        return node,paint
    end
    T.draw(shell,{width=width,height=540,margin=15},{line=line},v,fake)
    assert(rail==1 and mini>=2 and callback[line.people[child].id]==child_key)
    for _,n in ipairs(shell.nodes)do gui.delete_node(n)end
    assert(not next(allocated),"unowned portrait/stencil child")
    assert(P.describe(line,line.people[child]).body==choose
        and T.index(line,world.meta.year).parents[child] and E.Save.boundary_stamp(world)==prior)
    print("AQUATIC TREE STAMP",world.meta.seed,world.meta.year,line.name,expected.name,key,line.people[child].name,child_key,mini)
end
stamps(next_year,next_year.civilization.figures.lines[1],1,960,1677321956,2,821233195)
stamps(variant,heir.line,1,1200,1477973644,2,621884883)
gui,vmath=old_gui,old_vmath
assert(P.civic_image(l,p,later)=="citizen_filter_swimming_metal" and E.Save.boundary_stamp(w)==stamp)
