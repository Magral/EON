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
    ChronicleArt={habitat=function(self,region,x,y,w,h)
        local p=Art.habitat_profile(self.world,region);assert(p and p.biome==region.biome)
        calls[#calls+1]={kind="habitat",id=region.id,x=x,y=y,w=w,h=h};return true end},
    vmath={vector4=function(...)return {...}end},gui={set_pivot=function()end,set_inner_radius=function()end},
    add_text=text,add_box=box,add_pie=box,life_frame=box,draw_space=function()end,
    compact_species_name=function(v)return v end,draw_world_preview=function(_,entry,index,x,y,d)
        calls[#calls+1]={kind="planet",seed=entry.seed,index=index,d=d,x=x,y=y} end,
    add_button=function(self,x,y,w,h,label,action)
        self.buttons[#self.buttons+1]={node=box(self,x,y,w,h),action=action};return {} end}, {__index=_G})
local paint=setfenv(assert(loadstring(body:sub(i,j-1).."\nreturn draw_worlds")),env)()
local function show(width,focus)
    calls={};local state={world=second,world_slots=b,world_index=2,archive_focus=focus,selected_region=o,nodes={},buttons={}}
    local margin=math.max(14,width*.018);paint(state,{width=width,height=540,margin=margin})
    local hits={};for _,q in ipairs(state.buttons)do assert(not hits[q.action]);hits[q.action]=q.node end
    local target=assert(hits.world_focus_3);assert(target.h<180 and target.h>=140)
    for i=1,2 do
        local pick,replace=assert(hits["world_focus_"..i]),assert(hits["world_replace_"..i])
        assert(math.abs(pick.y-(540*.84+540*.12+50+45)/2)<1e-7)
        assert(pick.y-pick.h*.5>replace.y+replace.h*.5)
        assert(replace.h>=31 and replace.y-replace.h*.5>0)
    end
    assert(not hits.world_replace_3)
    local labels={}
    for _,c in ipairs(calls) do if c.label then labels[c.label]=true end end
    assert(labels["2/3  МИРОВ"] and labels["СЛОТ 3 · СВОБОДЕН"])
    if focus==3 then assert(labels["СЛОТ 3 · СВОБОДЕН"] and labels["ВЫБРАННЫЙ СЛОТ"] and not labels["ПЛАНЕТА 3 · АРХИВ"]) end
    if focus==1 then -- inactive viewed without borrowing the active world's site
        local ocean=0;for _,r in ipairs(a[1].preview.regions) do if r.biome=="ocean" then ocean=ocean+1 end end
        assert(labels["КАРТА МИРА"] and labels[ocean.."/128"] and labels[(128-ocean).."/128"])
    end
    local legacy_y=(540*.84+540*.12+50+45)/2
    assert(math.abs(target.y-legacy_y)<target.h*.5,"empty slot tap centre displaced")
    assert(hits["world_open_"..focus] and not hits.world_open_99)
    local art,life;for _,c in ipairs(calls)do if c.kind=="species" then assert(not life);life=c elseif c.kind=="habitat" then art=c end end
    if focus==2 then
        assert(life and art and life.id==valid.id and life.seed==second.meta.seed and art.id==o)
        assert(art.x+art.w*.5<life.x-life.w*.5,"portrait overlaps habitat")
        assert(life.h>0 and life.w>0 and life.h<=114)
    else assert(not life and not art,"inactive/empty card borrowed the live region") end
end
for _,width in ipairs{960,1200}do for focus=1,3 do show(width,focus) end end
assert(before1==E.Save.boundary_stamp(first) and before2==E.Save.boundary_stamp(second))
print("PASS archive cards: live local life, inactive/empty fail-closed, compact tap target and sole dossier action in both layouts")
