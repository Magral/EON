-- Only a live, bound terrain-recovery sign can attach a real local habitat
-- and inhabitants. The scenes depict present conditions, not projected years.
local Art=require "scripts.chronicle_art"
local Fauna=require "hybrid.story_fauna"
local Names=require "scripts.species_names"
local M={}
local function present(world,r,producer)
    local best,amount
    for _,sp in ipairs(world.planet.biosphere.species or {}) do
        local n=(sp.populations or {})[r.id]
        if not sp.extinct and (sp.role=="producer")==producer and type(n)=="number"
            and n>.5 and n<math.huge and Fauna.supported(sp,world.meta.seed)
            and (not best or n>amount or n==amount and sp.id<best.id) then
            best,amount=sp,n
        end
    end
    return best
end
-- A separate archival illustration may be shown only when the latest
-- recorded local incident agrees in the raw climate log and Chronicle.
-- It is context, never a claim that the sign was caused by that incident.
local function local_hazard(world,event,r)
    local newest
    local function within(ids)
        if type(ids)~="table" then return false end
        for _,id in ipairs(ids) do if id==r.id then return true end end
        return false
    end
    for _,v in ipairs(world.planet.climate.disaster_log or {}) do
        if type(v.id)=="number" and type(v.year)=="number" and v.year<=event.year and within(v.region_ids) then
            if newest and newest.id==v.id then return end
            if not newest or v.year>newest.year or v.year==newest.year and v.id>newest.id then newest=v end
        end
    end
    if not newest or newest.kind~=r.disaster_type or event.year-newest.year>5 then return end
    local Chronicle=require "scripts.chronicle"
    local View=require "scripts.chronicle_view"
    local Hazard=require "hybrid.chronicle_hazard"
    local found
    for _,e in ipairs(world.chronicle.entries or {}) do
        local row=Chronicle.disaster_impact(e)
        if row and row.id==newest.id then
            if found or row.kind~=newest.kind or row.year~=newest.year
                or type(newest.severity)~="number" or math.abs(row.intensity-newest.severity)>1e-8
                or #row.region_ids~=#newest.region_ids then return end
            local ids={}
            for _,id in ipairs(newest.region_ids) do if ids[id] then return end;ids[id]=true end
            for _,id in ipairs(row.region_ids) do if not ids[id] then return end;ids[id]=nil end
            if next(ids) then return end
            found=View.disaster(world,e)
        end
    end
    if found and Hazard.recipe(found,2) then return found end
end
function M.read(world,event,situation,options)
    if not (event and world.creator.pending==event and event.kind=="recovery" and situation
        and situation.kind==event.kind and situation.id==event.id and situation.year==event.year
        and situation.rule_id=="terrain_recovery" and #options==3
        and options[1].id=="restore" and options[2].id=="adapt" and options[3].id=="observe") then return end
    local actor=situation.actors and situation.actors[1]
    local r=Art.creator_site(world,event)
    local f=situation.facts
    if not (r and actor and actor.kind=="region" and actor.region_id==r.id
        and actor.id==r.id and f and f.disturbance==r.disturbance and f.fertility==r.fertility
        and Art.habitat_region(world,r)==r) then return end
    -- The rule affects all surviving local species, including producers.
    -- Do not magnify a tiny animal remnant into a representative population.
    local subject=present(world,r,false) or present(world,r,true)
    local incident=local_hazard(world,event,r)
    -- Avoid repeating the panorama if archival context has not survived.
    if not subject or not incident then return end
    return {region=r,subject=subject,incident=incident}
end
function M.draw(host,record,o,x,y,w,h,ui,icon,available)
    local c=ui.colors
    local footer=ui.roomy and 18 or 14
    local ah=h-footer
    local ay=y+footer*.5
    local icon_w=math.min(w*.36,ui.roomy and 132 or 115)
    local ix=x+w*.5-icon_w*.5-5
    local icon_h=math.min(ui.roomy and 48 or 42,ah-22)
    if o.id=="adapt" then
        -- A specimen plate, not an imaginary improved species or encounter.
        ui.box(host,x,ay,w,ah,vmath.vector4(.039,.081,.112,1))
        local cw=w-icon_w-12
        local cx=x-(icon_w-4)*.5
        Art.topic(host,"biosphere",cx,ay,cw,ah,ui,true)
        local dw,dh=Fauna.dossier_box(record.subject,host.world.meta.seed,cw-12,ah-9,1)
        if dw>0 and dh>0 then
            local node=Fauna.draw(record.subject,host.world.meta.seed,cx,ay,dh,{portrait=true,max_width=dw})
            if node then host.nodes[#host.nodes+1]=node end
        end
    elseif o.id=="restore" then
        local params=require("hybrid.chronicle_hazard").recipe(record.incident,w/ah)
        local node=ui.box(host,x,ay,w,ah,vmath.vector4(1,1,1,1))
        gui.set_material(node,"chronicle_hazard")
        gui.set(node,"hazard_view",vmath.vector4(params[1],params[2],params[3],params[4]))
    else
        Art.habitat(host,record.region,x,ay,w,ah,
            {box=ui.box,text=ui.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)
    end
    if o.id~="observe" and icon then
        -- Separated emblem: the effect is conditional and not depicted as a
        -- physical result. No changes are made to the reconstructed specimen.
        ui.box(host,ix,ay,icon_w+2,icon_h+18,vmath.vector4(.025,.055,.075,.94))
        local node=ui.box(host,ix,ay+6,icon_w,icon_h,vmath.vector4(1,1,1,1))
        gui.set_texture(node,icon)
        ui.text(host,ix,ay-icon_h*.5-1,"УСЛОВНЫЙ ОБРАЗ",ui.roomy and .37 or .30,c.text)
    end
    ui.box(host,x,y-h*.5+footer*.5,w,footer,vmath.vector4(.025,.055,.075,.94))
    local value=o.id=="adapt" and (Names.display(host.world.meta.seed,record.subject)..
        (record.subject.role=="producer" and " · ПРОИЗВОДИТЕЛЬ" or " · МЕСТНЫЙ ВИД").." · РЕКОНСТРУКЦИЯ")
        or o.id=="restore" and ("АРХИВ: "..record.incident.title.." · "..record.incident.incident_year.." Г. · ИЛЛЮСТРАЦИЯ")
        or "СРЕДА СЕЙЧАС · ИЛЛЮСТРАЦИЯ"
    local font=gui.get_font_resource(host.view=="map" and "planet" or "default")
    local px=host.view=="map" and 1.20 or 1.30
    local m=resource.get_text_metrics(font,value)
    ui.text(host,x,y-h*.5+footer*.5,value,math.min(ui.roomy and .47 or .41,(w-12)/(math.max(1,m.width)*px)),c.text)
    if not available then ui.box(host,x,ay,w,ah,vmath.vector4(.012,.026,.046,.34)) end
end
return M
