local E=require "scripts.eon"
local Art=require "scripts.chronicle_art"
local Dossier=require "scripts.archive_dossier_art"
local Slots=require "scripts.world_slots"

local first,second,duplicate=E.WorldGen.generate(1331161550),E.WorldGen.generate(1466206),E.WorldGen.generate(1331161550)
local old_load=Slots.load
Slots.load=function(slot) if slot==1 then return first end if slot==2 then return second end end
local previews={}
local before1,before2=assert(E.Save.boundary_stamp(first)),assert(E.Save.boundary_stamp(second))
local function region_with(world,expected)
    for _,r in ipairs(world.planet.map.regions) do
        if expected[r.biome] then return r.id,r.biome end
    end
    error("generated terrain missing")
end
local f,kind=region_with(first,{boreal_forest=true,temperate_forest=true,rainforest=true})
local o=region_with(second,{ocean=true})
local a,b=Slots.list(1,first,false,previews),Slots.list(2,second,false,previews)
Slots.load=old_load
local forest=assert(Dossier.selected_site(first,a[1],f))
local ocean=assert(Dossier.selected_site(second,b[2],o))
assert(forest==first.planet.map.regions[f] and ocean==second.planet.map.regions[o])
assert(forest.biome==kind and ocean.biome=="ocean")
assert(Art.habitat_profile(first,forest).biome==kind)
assert(Art.habitat_profile(second,ocean).biome=="ocean")
assert(not Dossier.selected_site(first,a[2],f))
assert(not Dossier.selected_site(second,a[1],o))
assert(not Dossier.selected_site(duplicate,a[1],f))
assert(not Dossier.selected_site(first,a[1],nil))
assert(not Dossier.selected_site(first,a[1],0))
assert(not Dossier.selected_site(first,a[1],1.5))
assert(not Dossier.selected_site(first,a[1],9999))
a[1].year=a[1].year+1
assert(not Dossier.selected_site(first,a[1],f))
assert(before1==E.Save.boundary_stamp(first) and before2==E.Save.boundary_stamp(second))
print("PASS archive dossier: active real forest/ocean, duplicate/inactive/stale/unknown rejected, world boundary unchanged")

-- Archive visual hierarchy uses the live region only, and the empty slot
-- remains a read-only focus target at the former tap centre. Render commands
-- are captured here; the true frame is the normal Android smoke artifact.
local Fauna=require "hybrid.story_fauna"
local valid,amount=assert(Dossier.local_life(second,b[2],o,Fauna.supported))
assert(amount==(valid.populations or {})[o] and amount>.5 and not valid.extinct)
assert(not Dossier.local_life(first,b[2],o,Fauna.supported))
assert(not Dossier.local_life(second,b[1],o,Fauna.supported))
assert(not Dossier.local_life(second,b[2],o,function() return false end))
local f=assert(io.open("main/eon.gui_script"));local body=f:read("*a");f:close()
local i=assert(body:find("local ArchivePaint={}",1,true))
local j=assert(body:find("local function wrap_creator_description",i,true))
local calls={}
local function box(_,x,y,w,h,t)
    assert(w>0 and h>0);return {x=x,y=y,w=w,h=h,t=t}
end
local function text(_,x,y,label,scale)
    calls[#calls+1]={kind="text",label=label,x=x,y=y,scale=scale};return {}
end
local env=setmetatable({COLORS={selected={},border={},text={},accent={},accent_dark={},muted={},panel={},panel_alt={},background={},producer={},disaster={},migration={}},
    EON=E,OutcomeView=require "scripts.outcome_view",integer=tostring,
    Story={names=require "scripts.species_names"},ARCHIVE_DOSSIER_SLOT=4,
    StoryFauna=setmetatable({draw=function(species,seed,x,y,h,opts)
        calls[#calls+1]={kind="species",id=species.id,x=x,y=y,h=h,w=opts.max_width,seed=seed};return {portrait=true}
    end},{__index=Fauna}),
    ChronicleArt=setmetatable({habitat=function(self,region,x,y,w,h)
        local p=Art.habitat_profile(self.world,region);assert(p and p.biome==region.biome)
        calls[#calls+1]={kind="habitat",id=region.id,x=x,y=y,w=w,h=h};return true end},{__index=Art}),
    vmath={vector4=function(...)return {...}end},gui={set_pivot=function()end,set_inner_radius=function()end},
    add_text=text,add_box=box,add_pie=box,life_frame=box,draw_space=function()end,
    compact_species_name=function(v)return v end,draw_world_preview=function(_,entry,index,x,y,d)
        calls[#calls+1]={kind="planet",seed=entry.seed,index=index,d=d,x=x,y=y} end,
    add_button=function(self,x,y,w,h,label,action)
        self.buttons[#self.buttons+1]={node=box(self,x,y,w,h),action=action};return {} end}, {__index=_G})
local paint=setfenv(assert(loadstring(body:sub(i,j-1).."\nreturn draw_worlds")),env)()
local function show(width,focus,slots,active)
    calls={};local state={world=second,world_slots=slots,world_index=active,archive_focus=focus,selected_region=o,nodes={},buttons={}}
    local margin=math.max(14,width*.018);paint(state,{width=width,height=540,margin=margin})
    assert(state.world==second and state.world_slots==slots and state.world_index==active and state.archive_focus==focus)
    local hits={};for _,q in ipairs(state.buttons)do assert(not hits[q.action]);hits[q.action]=q.node end
    local gallery=width-4*margin;local gap=width*.014
    local old_w=(gallery-gallery*.435-gap*3)/3
    local old_left=2*margin
    local legacy_y=(540*.84+540*.12+50+45)/2
    local planets,empty=0,0
    for i,entry in ipairs(slots)do
        local pick=assert(hits["world_focus_"..i]);local replace=hits["world_replace_"..i]
        local legacy_x=old_left+old_w*.5+(i-1)*(old_w+gap)
        assert(math.abs(pick.x-legacy_x)<pick.w*.5-2 and math.abs(pick.y-legacy_y)<pick.h*.5-2,
            "legacy archive tap outside its actual card")
        if entry.preview then
            planets=planets+1
            assert(replace and math.abs(pick.y-legacy_y)<1e-7 and pick.y-pick.h*.5>replace.y+replace.h*.5
                and math.abs(replace.x-legacy_x)<replace.w*.5-2 and replace.h>=31 and replace.y>16)
        else
            empty=empty+1;assert(not replace and pick.h<180 and pick.h>=140)
        end
    end
    local labels={}
    for _,c in ipairs(calls)do if c.label then labels[c.label]=true end end
    assert(labels[planets.."/3  МИРОВ"])
    if not slots[focus].preview then
        assert(labels["СЛОТ "..focus.." · СВОБОДЕН"] and labels["ВЫБРАННЫЙ СЛОТ"] and not labels["ПЛАНЕТА "..focus.." · АРХИВ"])
    elseif not slots[focus].active then
        local ocean=0;for _,r in ipairs(slots[focus].preview.regions)do if r.biome=="ocean" then ocean=ocean+1 end end
        assert(labels["КАРТА МИРА"] and labels[ocean.."/128"] and labels[(128-ocean).."/128"])
    end
    assert(hits["world_open_"..focus] and not hits.world_open_99)
    for i=1,3 do if i~=focus then assert(not hits["world_open_"..i]) end end
    local art,life;local art_count=0;local max_d=0
    for _,c in ipairs(calls)do
        if c.kind=="species" then assert(not life);life=c
        elseif c.kind=="habitat" then art=c
        elseif c.kind=="planet" and c.index~=4 then
            art_count=art_count+1
            assert(slots[c.index].preview and c.seed==slots[c.index].seed)
            if planets<3 then assert(c.d>math.min(old_w-18,152),"occupied thumbnail did not grow") end
        end
    end
    assert(art_count==planets)
    if slots[focus].active then
        assert(life and art and life.id==valid.id and life.seed==second.meta.seed and art.id==o)
        assert(labels["МЕСТНЫЙ ВИД"] and labels["РЕКОНСТРУКЦИЯ"])
        -- The specimen lies in a visually separate opaque study inset on
        -- the wide scene, not an organism placed into the habitat.
        local p=assert(Art.habitat_profile(second,ocean));local key=Art.land_light(second.meta.seed,o)
        local expected=p.coast and key%2==1 and -1 or 1
        assert((life.x-art.x)*expected>0 and life.x-life.w*.5>art.x-art.w*.5
            and life.x+life.w*.5<art.x+art.w*.5 and life.h>0 and life.w>0 and life.h<=95)
    else assert(not life and not art,"inactive/empty card borrowed the live region") end
end
-- All single and double occupancy patterns, the same actual planet records,
-- not generated additional worlds. The normal saved slot order is included.
for _,width in ipairs{960,1200}do
    for active=1,3 do
        local slots={b[3],b[3],b[3]};slots[active]=b[2]
        for focus=1,3 do show(width,focus,slots,active) end
        for other=1,3 do if other~=active then
            slots[other]=b[1]
            for focus=1,3 do show(width,focus,slots,active) end
            slots[other]=b[3]
        end end
    end
end
assert(before1==E.Save.boundary_stamp(first) and before2==E.Save.boundary_stamp(second))
print("PASS archive cards: live local life, inactive/empty fail-closed, compact tap target and sole dossier action in both layouts")
