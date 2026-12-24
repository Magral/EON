-- Real event receipts and the production compact/detail drawer; GUI primitives
-- below are recorders, not native screenshots or performance measurements.
local E=require "scripts.eon"
local V=require "scripts.chronicle_view"
local Slots=require "scripts.world_slots"
local Hazard=require "hybrid.chronicle_hazard"
local code=assert(io.open("main/eon.gui_script")):read("*a")
local body=assert(code:match("(local function draw_disaster_impact.-)local function current_chronicle_focus"))
local material,uniform,text,counts,boxes
local function reset() material=nil;uniform=nil;text={};counts=0;boxes={} end
local function box(_,x,y,w,h,color)
    counts=counts+1
    local n={x=x,y=y,w=w,h=h,color=color};boxes[counts]=n;return n
end
local function label(s,x,y,t)text[#text+1]=t end
local env={add_box=box,add_text=label,history_wrap=function(_,_,_,_,t)text[#text+1]=t end,
    COLORS={season="point",background="map",border="border",panel_alt="panel",muted="muted",accent="accent",selected="selected"}}
setmetatable(env,{__index=_G})
local draw=setfenv(assert(loadstring(body.."\nreturn draw_disaster_impact")),env)()
local oldg,oldv=gui,vmath
vmath={vector4=function(...)return {...}end}
gui={set_material=function(_,m)assert(not material);material=m end,
     set=function(_,name,u)assert(name=="hazard_view" and not uniform);uniform=u end}
local seen,exact={},false
for _,target in ipairs{{3874973,77},{1466206,90},{87867631,57},{1047290,66},{1865790641,115},{227,88}} do
    local seed=target[1]
    local w=assert(Slots.new_standard(seed,true,true))
    local rng=E.RNG.for_biosphere(w);local cursor=0
    while w.meta.year<target[2] do
        E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        local entries=w.chronicle.entries
        for i=cursor+1,#entries do local e=entries[i]
            if e.source=="disaster" then
                local d=V.disaster(w,e);local p=E.Chronicle.disaster_impact(e)
                if p and (not seen[p.kind] or seed==3874973 and e.year==77) then
                    local stamp=assert(E.Save.boundary_stamp(w))
                    for _,width in ipairs{960,1200} do
                        local sz={(width-2*math.max(14,width*.018)-42)/4-12,323*.47}
                        reset();draw({},0,0,sz[1],sz[2],d)
                        assert(counts==2 and #text==1 and text[1]=="ИЛЛЮСТРАЦИЯ ЯВЛЕНИЯ" and material=="chronicle_hazard")
                        assert(uniform and uniform[4]==p.intensity and uniform[3]==sz[1]/(sz[2]-18))
                        if width==960 then print(("PLATE %d %d %d %s %d %d %.9f %.9f %.9f %.9f"):format(
                          seed,e.year,e.id,p.kind,#p.region_ids,p.region_ids[1],unpack(uniform))) end
                        -- Expanded chapter uses the same signed weather recipe,
                        -- with a distinct scene caption and a complete map.
                        local ww=math.min(width-2*math.max(14,width*.018),1060)*.43
                        reset();draw({},0,0,ww,287,d)
                        assert(material=="chronicle_hazard" and uniform[1]==Hazard.recipe(d,1)[1]
                            and uniform[2]==Hazard.recipe(d,1)[2] and uniform[4]==p.intensity
                            and uniform[3]==ww/(287-119-3-18))
                        assert(text[1]=="РЕКОНСТРУКЦИЯ ЯВЛЕНИЯ · МЕСТНОСТЬ УСЛОВНА")
                        local labels={};for _,t in ipairs(text) do labels[t]=true end
                        assert(labels["ПОСЛЕДСТВИЯ БЕДСТВИЯ"] and labels["ГЕОГРАФИЯ ЗАПИСИ"]
                            and labels["ОТМЕЧЕННЫЕ РЕГИОНЫ"] and labels[tostring(#p.region_ids)]
                            and labels["ИНТЕНСИВНОСТЬ (0–1)"] and labels[d.intensity])
                        local map,points=nil,{}
                        for _,b in ipairs(boxes) do
                            assert(b.w>0 and b.h>0 and math.abs(b.x)+b.w*.5<=ww*.5+.6
                                and math.abs(b.y)+b.h*.5<=287*.5+.6)
                            if b.color=="map" then assert(not map);map=b end
                            if b.color=="point" then points[#points+1]=b end
                        end
                        assert(map and #points==#p.region_ids and boxes[1].h>=140)
                        local cell=map.w/d.grid.width
                        local origin_x,origin_y=map.x-map.w*.5,map.y+map.h*.5
                        local expected={}
                        for _,id in ipairs(p.region_ids) do
                            local r=w.planet.map.regions[id];expected[r.x..":"..r.y]=true
                        end
                        for _,b in ipairs(points) do
                            local xx=(b.x-origin_x)/cell+.5;local yy=(origin_y-b.y)/cell+.5
                            local i,j=math.floor(xx+.5),math.floor(yy+.5)
                            assert(math.abs(i-xx)<1e-8 and math.abs(j-yy)<1e-8 and b.w==cell-1 and b.h==b.w)
                            local k=i..":"..j;assert(expected[k]);expected[k]=nil
                        end
                        assert(not next(expected))
                        if width==960 then print("DETAIL",seed,e.year,e.id,p.kind,#points,ww,boxes[1].h,stamp) end
                        -- Missing geometry preserves the recorded count and never invents a footprint.
                        local grid=d.grid;d.grid=nil;reset();draw({},0,0,ww,287,d)
                        labels={};for _,t in ipairs(text) do labels[t]=true end
                        assert(labels["КООРДИНАТЫ"] and labels["НЕ СОХРАНИЛИСЬ"] and labels[tostring(#p.region_ids)])
                        for _,b in ipairs(boxes) do assert(b.color~="point" and b.color~="map") end
                        d.grid=grid
                    end
                    reset();draw({},0,0,300,287,d);assert(not material and counts>2 and #text>=3)
                    local corrupt={};for k,v in pairs(e)do corrupt[k]=v end;corrupt.ref="bad"
                    reset();draw({},0,0,208,152,assert(V.disaster(w,corrupt)));assert(not material and not uniform)
                    reset();draw({},0,0,400,287,assert(V.disaster(w,corrupt)));assert(not material and not uniform)
                    assert(stamp==E.Save.boundary_stamp(w));seen[p.kind]=true
                    if seed==3874973 and e.year==77 then assert(p.kind=="heatwave" and #p.region_ids==1);exact=true end
                end
            end
        end
        cursor=#entries
    end
    local n=0 for _ in pairs(seen)do n=n+1 end;if n==7 and exact then break end
end
assert(exact,"target heatwave absent");local n=0 for _ in pairs(seen)do n=n+1 end
assert(n==7,"missing actual weather family: "..n)
assert(not Hazard.recipe({confirmed=true,hazard_kind="unknown"},1.5))
gui,vmath=oldg,oldv
print("PASS: seven natural hazards, narrow/wide compact illustrations; full chapter illustration with exact footprint, count/intensity and no-proof fallback")
