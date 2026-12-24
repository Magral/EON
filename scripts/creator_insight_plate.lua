-- Only a live, unlocated knowledge sign with a validated civic goal and
-- attained equipment record gets the expanded editorial comparison.
local Art=require "scripts.chronicle_art"
local Fauna=require "hybrid.story_fauna"
local Portrait=require "hybrid.figure_portrait"
local Goal=require "scripts.creator_civic_goal"
local Equipment=require "scripts.epoch_equipment"
local Archived=require "scripts.chronicle_equipment_art"
local Names=require "scripts.species_names"
local M={}
function M.read(w,event,q,options)
    if not (event and w.creator.pending==event and event.kind=="insight" and event.region_id==nil
        and q and q.kind=="insight" and q.id==event.id and q.year==event.year and q.rule_id=="society_knowledge"
        and #options==3 and options[1].id=="inspire" and options[2].id=="conserve" and options[3].id=="observe") then return end
    local actor=q.actors and q.actors[1]
    local goal=Goal.read(w,q)
    if not (goal and goal.technology and goal.current and goal.society_id==event.society_id
        and actor and actor.kind=="society" and not actor.region_id and actor.id==goal.society_id) then return end
    local owner
    for _,v in ipairs(w.civilization.societies) do if v.id==goal.society_id then if owner then return end;owner=v end end
    if not owner then return end
    -- Do not use the still unresolved intelligent-producer art as a
    -- representative equipment scene.
    local species
    for _,v in ipairs(w.planet.biosphere.species or {}) do if v.id==owner.species_id then species=v end end
    if not species or species.role=="producer" then return end
    local eq=Equipment.find(w,owner)
    local mastered=eq and eq.rows[2]
    local e=mastered and require("scripts.chronicle_view").links(w,mastered.outfit.source)
    local past=e and Archived.pick(w,e)
    if not (past and e.society_id==owner.id and e.year<=w.meta.year and past.event==e
        and past.line==eq.line and past.person==eq.person and past.look.style==mastered.outfit.style
        and past.look.source==e.id and past.look.material_source==e.id
        and past.image==Portrait.civic_image(eq.line,eq.person,mastered.outfit)) then return end
    local place,town=Art.science_site(w,owner)
    if not (place and town and town.civilization_id==owner.id and town.region_id==place.id
        and Art.habitat_region(w,place)==place) then return end
    local producer,amount
    for _,sp in ipairs(w.planet.biosphere.species or {}) do
        local n=(sp.populations or {})[place.id]
        if sp.role=="producer" and not sp.extinct and type(n)=="number" and n>.5 and n<math.huge
            and Fauna.supported(sp,w.meta.seed) and (not producer or n>amount or n==amount and sp.id<producer.id) then
            producer,amount=sp,n
        end
    end
    if not producer then return end
    return {owner=owner,goal=goal,equipment=past,region=place,town=town,producer=producer}
end
function M.cached(host,event,q,options)
    local w=host.world;local c=host.creator_insight_art
    if c and c.world==w and c.event==event and c.year==w.meta.year
        and c.sequence==w.chronicle.sequence and c.season==w.planet.climate.season_index then return c.record end
    local result=M.read(w,event,q,options)
    host.creator_insight_art={world=w,event=event,year=w.meta.year,sequence=w.chronicle.sequence,
        season=w.planet.climate.season_index,record=result}
    return result
end
local function caption(host,ui,x,y,w,value,scale,color)
    local f=gui.get_font_resource(host.view=="map" and "planet" or "default")
    local px=host.view=="map" and 1.20 or 1.30
    local m=resource.get_text_metrics(f,value)
    ui.text(host,x,y,value,math.min(scale,(w-10)/(math.max(1,m.width)*px)),color)
end
function M.draw(host,record,o,x,y,w,h,ui,icon,available)
    local c=ui.colors
    local foot=ui.roomy and 18 or 14
    local ah=h-foot
    local ay=y+foot*.5
    local iw=math.min(w*.36,ui.roomy and 132 or 115)
    local ix=x+w*.5-iw*.5-5
    local ih=math.min(ui.roomy and 48 or 42,ah-22)
    if o.id=="observe" then
        Art.habitat(host,record.region,x,ay,w,ah,
            {box=ui.box,text=ui.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)
    else
        local cw=w-iw-12;local cx=x-(iw-4)*.5
        ui.box(host,x,ay,w,ah,vmath.vector4(.039,.081,.112,1))
        if o.id=="inspire" then
            local a=record.equipment
            Art.draw(host,{source="archived_equipment",region_id=0},"study",cx,ay-6,cw,ah-12,nil,ui)
            local ph=ah-20
            local node=Portrait.draw(a.line,a.person,cx,ay-6,ph,a.look,{w=cw-12,h=ph,citizen=true},a.event.year)
            if node then host.nodes[#host.nodes+1]=node end
            local strip=ui.roomy and 16 or 12
            ui.box(host,x,ay+ah*.5-strip*.5,w,strip,vmath.vector4(.025,.055,.075,.94))
            caption(host,ui,x,ay+ah*.5-strip*.5,w,a.event.detail,ui.roomy and .46 or .40,c.text)
        elseif o.id=="conserve" then
            Art.topic(host,"biosphere",cx,ay,cw,ah,ui,true)
            local dw,dh=Fauna.dossier_box(record.producer,host.world.meta.seed,cw-12,ah-9,1)
            if dw>0 and dh>0 then
                local node=Fauna.draw(record.producer,host.world.meta.seed,cx,ay,dh,{portrait=true,max_width=dw})
                if node then host.nodes[#host.nodes+1]=node end
            end
        end
        if icon then
            ui.box(host,ix,ay-3,iw+2,ih+18,vmath.vector4(.025,.055,.075,.94))
            local node=ui.box(host,ix,ay+3,iw,ih,vmath.vector4(1,1,1,1));gui.set_texture(node,icon)
            ui.text(host,ix,ay-ih*.5-4,"УСЛОВНЫЙ ОБРАЗ",ui.roomy and .37 or .30,c.text)
        end
    end
    ui.box(host,x,y-h*.5+foot*.5,w,foot,vmath.vector4(.025,.055,.075,.94))
    local value=o.id=="inspire" and ("ОСНАСТКА ОБЩЕСТВА · "..record.equipment.event.year.." Г. · РЕК.")
        or o.id=="conserve" and (Names.display(host.world.meta.seed,record.producer).." · МЕСТНЫЙ ПРОИЗВОДИТЕЛЬ · РЕК.")
        or ("СРЕДА ОБЩЕСТВА · РЕГИОН "..record.region.id.." · ИЛЛ.")
    caption(host,ui,x,y-h*.5+foot*.5,w,value,ui.roomy and .47 or .41,c.text)
    if not available then ui.box(host,x,ay,w,ah,vmath.vector4(.012,.026,.046,.34)) end
end
return M
