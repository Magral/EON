local E=require "scripts.eon"
local O=require "scripts.observatory"
local Art=require "scripts.chronicle_art"
local W=E.WorldGen.generate(1331161550)
local r1=assert(O.region_summary(W,1))
local info=assert(Art.habitat_profile(W,r1))
assert(info.region_id==1 and info.biome=="ocean")
local land,patch,uncertain
for _,r in ipairs(W.planet.map.regions) do
    if r.biome=="temperate_forest" or r.biome=="rainforest" then land=r;break end
end
assert(land)
patch=assert(Art.habitat_profile(W,O.region_summary(W,land.id)))
assert(patch.region_id==land.id and patch.biome==land.biome and patch.coast==nil)
assert(not Art.habitat_profile(W,{id=1,biome=land.biome}))
assert(not Art.habitat_profile(W,{id=999,biome="ocean"}))
assert(not Art.habitat_profile(W,nil))
-- Changing presentation inputs on a local copy varies the ocean, instead of
-- silently borrowing a coast or an ocean texture from another region.
local r=W.planet.map.regions[1]
r.neighbors={}
r.climate_mean_temperature=.22
info=assert(Art.habitat_profile(W,O.region_summary(W,1)))
assert(info.ice==1 and info.coast==nil)
r.climate_mean_temperature=.60
info=assert(Art.habitat_profile(W,O.region_summary(W,1)))
assert(info.ice==0 and info.coast==nil)
r.neighbors={land.id}
info=assert(Art.habitat_profile(W,O.region_summary(W,1)))
assert(info.coast and info.coast>0 and info.ice==0)
-- The neutral renderer has no atlas.
local labels={}
_G.vmath={vector4=function(...)return {...}end,vector3=function(...)return {...}end}
_G.gui={set_material=function(n,v)n.material=v end,set=function(n,k,v)n[k]=v end}
local ui={box=function()return {}end,text=function(_,_,_,s)labels[#labels+1]=s end,colors={}}
assert(Art.habitat({world=W},nil,0,0,300,177,ui,true)==false)
assert(labels[1]=="СРЕДА НЕ ПОДТВЕРЖДЕНА")
print(("EON HABITAT PROOF PASS: site %d/ocean, site %d/%s, real coast and ice, unknown biomes never borrowed"):format(r.id,land.id,land.biome))

-- Selected-region rainforest painter: actual ordinary profiles and real
-- ChronicleArt GUI calls, with render transport replaced by a node recorder.
-- Alpha contact constants below are independently measured on the source
-- PNGs (bottom 10% of alpha>=80 support), not inferred from the GUI recipe.
local feet={grove={254/256,111.5/254,255.5/256},archwood={256/194,75.5/256,193.5/194},
    umbrella={256/167,126.5/256,166.5/167},canopy={2,123.5/256,125.5/128},
    glassfern={256/206,105.5/256,202.5/206},lacefern={256/215,151/256,214.5/215},
    fernwood={180/224,86.5/180,221.5/224},ridgewood={180/228,76/180,225.5/228},
    f_fern={330/210,166/330,206.5/210},silverfrond={256/235,126/256,234.5/235}}
local function equal(a,b) return math.abs(a-b)<1e-5 end
local fixtures={
    {8,54,.84513639170643,.39719691879863,.40482122148827,.84890958059429},
    {1466206,65,.92915309351185,.42533849870072,.27866522223954,.58771316794773},
    {87867631,91,.86770077304537,.38864430218777,.17356307992321,.58954693664686},
}
local function setter(k) return function(n,v)n[k]=v end end
_G.gui={set_material=setter("material"),set_texture=setter("texture"),play_flipbook=setter("asset"),
    set_scale=setter("scale"),set_clipping_mode=setter("clip"),set_clipping_visible=setter("clip_visible"),
    CLIPPING_MODE_STENCIL="stencil",set_parent=function(n,p,keep) assert(keep);n.parent=p.id end,
    set=function(n,k,v)n[k]=v end}
local function trace(world,region,width,view,panorama,expect,height,forest_card)
    local nodes,labels={},{}
    height=height or 298
    local function box(_,x,y,w,h,c)
        local n={id=#nodes+1,x=x,y=y,w=w,h=h,color=c};nodes[#nodes+1]=n;return n
    end
    local function text(_,_,_,s) labels[#labels+1]=s end
    local before=assert(E.Save.boundary_stamp(world))
    assert(Art.habitat({world=world,view=view},region,0,0,width,height,
        {box=box,text=text,colors={},panorama=panorama,forest_card=forest_card},true)==expect)
    assert(before==E.Save.boundary_stamp(world))
    assert(labels[1]==(expect and "ИЛЛЮСТРАЦИЯ" or "СРЕДА НЕ ПОДТВЕРЖДЕНА"))
    local rows={}
    for i,n in ipairs(nodes)do
        local fields={}
        for _,k in ipairs({"x","y","w","h","material","texture","asset","parent","clip","clip_visible",
            "plate_view","plate_land","alpine_view","scale","color"})do
            local v=n[k];fields[#fields+1]=type(v)=="table" and table.concat(v,",") or tostring(v)
        end
        rows[i]=table.concat(fields,"/")
    end
    return nodes,table.concat(rows,"\n")
end
local contacts,compositions=0,{}
local function verify(world,id,width,f)
    local r=assert(O.region_summary(world,id))
    local nodes,stamp=trace(world,r,width,"region",true,true)
    local _,again=trace(world,r,width,"region",true,true)
    assert(stamp==again,"same selected facts and viewport must repaint deterministically")
    local plate,clip=nodes[1],nodes[2]
    local v,p=plate.plate_view,plate.plate_land
    assert(plate.material=="chronicle_plate" and v[4]==-4 and v[3]==width/298)
    for j=1,4 do assert(equal(p[j],f[j+2]),"actual selected climate/biomass/relief/elevation") end
    assert(clip.clip=="stencil" and clip.clip_visible==false and clip.x==0 and clip.y==0 and clip.w==width and clip.h==298)
    local shadow,art={},{}
    for i=3,#nodes-1 do
        local n=nodes[i];assert(n.parent==clip.id and n.w>0 and n.h>0)
        if n.material=="alpine_backdrop" then assert(#art==0 and n.alpine_view[4]==2);shadow[#shadow+1]=n
        else assert(n.texture=="species_bank" and feet[n.asset]);art[#art+1]=n end
    end
    assert(#art==#shadow and #art>=20 and #art<=32,"bounded visual elements")
    local visible={};local names={};local side=v[2]>.5 and 1 or -1
    local groundLimit=.348-(.075+p[3]*.68+math.max(0,p[4]-.62)*.40)*.045-.006
    for i,n in ipairs(art)do
        local s=shadow[i];local m=feet[n.asset]
        local u=n.scale and n.scale[1]<0 and 1-m[2] or m[2]
        assert(equal(n.w/n.h,m[1]) and math.abs(n.x)<width*.5+n.w*.5)
        assert(equal(n.x+n.w*(u-.5),s.x+side*s.w*.1))
        assert(equal(n.y+n.h*(.5-m[3]),s.y))
        assert((s.y/298+.5)>=0 and (s.y/298+.5)<=groundLimit+1e-6)
        if i>1 then assert(shadow[i-1].y>=s.y) end
        contacts=contacts+1
        visible[string.format("%s/%.5f/%.5f/%.5f/%.5f",n.asset,n.x,n.y,n.w,n.h)]=true
        names[n.asset]=(names[n.asset] or 0)+1
    end
    -- The caption is outside the clip hierarchy, never part of its image.
    assert(nodes[#nodes].parent==nil and nodes[#nodes].w==85)
    return visible,names
end
local function normalized(nodes,h)
    local out={}
    for i=3,#nodes-1 do
        local n=nodes[i];local key=string.format("%s/%.6f/%.6f/%.6f/%.6f/%s",n.asset or n.material,
            n.x/h,n.y/h,n.w/h,n.h/h,n.scale and n.scale[1] or 1)
        out[key]=true
    end
    return out
end
local function verify_card(world,region,card_w,panorama_w)
    local p=trace(world,region,panorama_w,"region",true,true)
    local c,first=trace(world,region,card_w,"map",false,true,173,true)
    local _,again=trace(world,region,card_w,"map",false,true,173,true)
    assert(first==again and c[1].plate_view[4]==-4 and p[1].plate_view[4]==-4)
    for _,i in ipairs({1,2,4})do assert(c[1].plate_view[i]==p[1].plate_view[i]) end
    for i=1,4 do assert(c[1].plate_land[i]==p[1].plate_land[i]) end
    assert(c[1].plate_view[3]==card_w/173 and c[2].clip=="stencil" and c[2].w==card_w and c[2].h==173)
    local wide=normalized(p,298);local narrow=normalized(c,173);local count=0
    for k in pairs(narrow)do assert(wide[k],"card shifted/scaled a scene element relative to the panorama");count=count+1 end
    assert(count>=6 and count<60)
    local other=trace(world,region,card_w,"tree",false,true,173,true)
    assert(other[1].plate_view[4]==0,"species dossier keeps its original route")
end
for _,f in ipairs(fixtures)do
    local w=E.WorldGen.generate(f[1]);local id=f[2];local region=w.planet.map.regions[id]
    assert(region.biome=="rainforest")
    local narrow,names=verify(w,id,926,f);local wide=verify(w,id,1166,f)
    for k in pairs(narrow)do assert(wide[k],"width changed the actual scene-coordinate crop") end
    verify_card(w,region,260,926);verify_card(w,region,331,1166)
    compositions[#compositions+1]=names
    -- Fail closed on views/inputs insufficient for the current panorama.
    local c=trace(w,region,926,"map",true,true);assert(c[1].plate_view[4]==0)
    c=trace(w,region,926,"region",false,true);assert(c[1].plate_view[4]==0)
    local old_type,old_disturbance=region.disaster_type,region.disturbance
    region.disaster_type,region.disturbance="wildfire",.24
    c=trace(w,region,926,"region",true,true);assert(c[1].plate_view[4]==0)
    c=trace(w,region,260,"map",false,true,173,true);assert(c[1].plate_view[4]==0)
    region.disaster_type,region.disturbance=old_type,old_disturbance
    local wet=region.moisture;region.moisture=nil
    c=trace(w,region,926,"region",true,true);assert(c[1].plate_view[4]==0)
    region.moisture=wet
    c=trace(w,{id=id,biome="ocean"},926,"region",true,false);assert(c[1].plate_view[4]==4)
end
assert(compositions[1].ridgewood and not compositions[2].ridgewood and compositions[2].glassfern,
    "different actual relief must select more than a mirrored composition")
for _,f in ipairs({{1466206,49,"savanna"},{8,14,"alpine"}})do
    local w=E.WorldGen.generate(f[1]);local r=w.planet.map.regions[f[2]];assert(r.biome==f[3])
    for _,width in ipairs({926,1166})do
        -- Non-rainforest ordinary controls must exactly retain all GUI calls.
        local a,stamp=trace(w,r,width,"region",true,true)
        local b,legacy=trace(w,r,width,"map",true,true)
        assert(a[1].plate_view[4]==0 and stamp==legacy)
        local c,ordinary=trace(w,r,260,"map",false,true,173)
        local d,requested=trace(w,r,260,"map",false,true,173,true)
        assert(c[1].plate_view[4]==0 and ordinary==requested)
    end
end
-- Debug-only native marker follows the actual forest draw; repeating the
-- viewport does not inflate the marker count. This is not a native frame.
local markerWorld=E.WorldGen.generate(1466206)
local markerRegion=markerWorld.planet.map.regions[74]
assert(markerRegion.biome=="rainforest")
local markerHost={world=markerWorld,view="region",android_probe=true}
local markerNodes,markerCount=0,0
local markerUI={box=function()markerNodes=markerNodes+1;return {id=markerNodes}end,panorama=true}
local oldPrint=print
print=function(line)
    assert(line:find("EON ANDROID RAINFOREST PAINTED region=74 year=0 ",1,true))
    assert(markerNodes>=42,"paint marker must follow the actual stencil and foliage nodes")
    markerCount=markerCount+1
end
assert(Art.habitat(markerHost,markerRegion,0,0,926,298,markerUI,false))
assert(Art.habitat(markerHost,markerRegion,0,0,926,298,markerUI,false))
assert(markerCount==1)
markerHost.view="map";markerHost.rainforest_panorama_probe=nil
markerUI.forest_card=true;markerUI.panorama=false
assert(Art.habitat(markerHost,markerRegion,0,0,260,173,markerUI,false));assert(markerCount==1)
markerHost.view="region";markerHost.android_probe=false;markerUI.panorama=true;markerUI.forest_card=false
assert(Art.habitat(markerHost,markerRegion,0,0,926,298,markerUI,false));assert(markerCount==1)
print=oldPrint
print(("PASS rainforest panorama: three real sites/two widths, %d alpha-foot contacts, four legacy source controls, deterministic and read-only"):format(contacts))
