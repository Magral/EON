-- Real event receipts and the production compact/detail drawer; GUI primitives
-- below are recorders, not native screenshots or performance measurements.
local E=require "scripts.eon"
local V=require "scripts.chronicle_view"
local Slots=require "scripts.world_slots"
local Hazard=require "hybrid.chronicle_hazard"
local code=assert(io.open("main/eon.gui_script")):read("*a")
local body=assert(code:match("(local function draw_disaster_impact.-)local function current_chronicle_focus"))
local material,uniform,text,counts
local function reset() material=nil;uniform=nil;text={};counts=0 end
local function box(...) counts=counts+1;return {} end
local function label(s,x,y,t)text[#text+1]=t end
local env={add_box=box,add_text=label,history_wrap=function()end,COLORS={}}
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
                    end
                    reset();draw({},0,0,470,287,d);assert(not material and counts>2 and #text>=3)
                    local corrupt={};for k,v in pairs(e)do corrupt[k]=v end;corrupt.ref="bad"
                    reset();draw({},0,0,208,152,assert(V.disaster(w,corrupt)));assert(not material and not uniform)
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
print("PASS: seven natural hazards, narrow/wide compact illustrations; detail grid and no-proof records unchanged")
