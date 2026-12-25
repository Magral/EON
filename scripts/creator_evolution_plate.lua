-- Current natural lineage, its actual site, and dimensionless model indices.
-- The conditional signs never depict a new ancestor, organ, body or niche.
local Art=require "scripts.chronicle_art"
local Fauna=require "hybrid.story_fauna"
local Names=require "scripts.species_names"
local M={}
local function unit(v)return type(v)=="number" and v>=0 and v<=1 end
local function effect(v,metric,amount)
    return v and v.metric==metric and v.unit=="index" and v.operation=="add_per_application" and v.amount==amount
end
local function recipe(o,metric)
    local a=o.effects
    return a and #a==2 and effect(a[1],metric,.025) and effect(a[2],"efficiency",-.008)
end
local natural={grazer_a=true,grazer_b=true,filter_a=true,filter_b=true,burrow=true,warm_burrow=true,
    stalker=true,scavenger=true,apex=true}
function M.read(w,event,q,options)
    if not (event and w.creator.pending==event and event.kind=="evolution" and q and q.kind==event.kind
        and q.id==event.id and q.year==event.year and q.rule_id=="species_adaptation" and q.family=="adaptation"
        and #options==3 and options[1].id=="adapt" and options[2].id=="diversify" and options[3].id=="observe"
        and recipe(options[1],"resilience") and recipe(options[2],"tolerance")
        and options[3].effects and #options[3].effects==0) then return end
    local r=Art.creator_site(w,event)
    local a=q.actors and q.actors[1]
    local f=q.facts
    if not (r and a and a.kind=="species" and a.id==event.species_id and a.region_id==r.id
        and Art.habitat_region(w,r)==r and f) then return end
    local subject
    for _,s in ipairs(w.planet.biosphere.species or {}) do
        if s.id==a.id then if subject then return end;subject=s end
    end
    local n=subject and subject.populations and subject.populations[r.id]
    if not (subject and not subject.extinct and not subject.sapient
        and (subject.role=="herbivore" or subject.role=="predator" or subject.role=="omnivore")
        and type(n)=="number" and n>0 and n<math.huge and subject.traits
        and unit(f.fitness) and unit(f.resilience) and unit(f.efficiency) and unit(f.tolerance)
        and f.fitness==subject.mean_fitness and f.resilience==subject.traits.resilience
        and f.efficiency==subject.traits.efficiency and f.tolerance==subject.traits.tolerance) then return end
    -- Even an old or disconnected intelligent lineage is not a wild animal.
    for _,society in ipairs(w.civilization.societies or {}) do
        if society.species_id==subject.id then return end
    end
    local file,ratio,_,_,plan=Fauna.shape(subject,w.meta.seed)
    if not (natural[file] and not plan and type(ratio)=="number" and ratio>0 and ratio<math.huge) then return end
    return {region=r,subject=subject,file=file,population=n,fitness=f.fitness,resilience=f.resilience,
        tolerance=f.tolerance,efficiency=f.efficiency}
end
local function num(v,d)return (("%."..d.."f"):format(v)):gsub("%.",",") end
local function pct(v)return num(v*100,1).."%" end
function M.context(host,r)
    return ("%s · регион %d · средняя приспособленность (индекс) %s"):format(
        Names.display(host.world.meta.seed,r.subject),r.region.id,pct(r.fitness))
end
local function caption(host,ui,x,y,w,text,scale,color)
    local f=gui.get_font_resource(host.view=="map" and "planet" or "default")
    local px=host.view=="map" and 1.20 or 1.30
    local m=resource.get_text_metrics(f,text)
    ui.text(host,x,y,text,math.min(scale,(w-8)/(math.max(1,m.width)*px)),color)
end
local function emblem(host,ui,x,y,w,h,icon,available)
    local c=ui.colors
    local ih=math.min(ui.roomy and 48 or 43,h-22)
    ui.box(host,x,y,w,h,vmath.vector4(.025,.055,.075,1))
    if icon then
        local node=ui.box(host,x,y+6,w-4,ih,vmath.vector4(1,1,1,1))
        gui.set_texture(node,icon)
        if not available then ui.box(host,x,y+6,w-4,ih,vmath.vector4(.012,.026,.046,.54)) end
    end
    caption(host,ui,x,y-ih*.5,w,"УСЛОВНЫЙ ОБРАЗ",ui.roomy and .39 or .33,c.muted)
end
function M.draw(host,record,o,x,y,w,h,ui,icon,available)
    local c=ui.colors
    local foot=ui.roomy and 18 or 14
    local ah=h-foot
    local ay=y+foot*.5
    local iw=math.min(w*.38,ui.roomy and 138 or 124)
    local cw=w-iw-6
    local left=x-w*.5+cw*.5
    local right=x+w*.5-iw*.5
    local footer
    ui.box(host,x,ay,w,ah,vmath.vector4(.025,.055,.075,1))
    if o.id=="adapt" then
        -- Existing natural body, at its existing proportions; the emblem
        -- denotes a possible rule, not newly grown armour or adaptation.
        Art.topic(host,"biosphere",left,ay,cw,ah,ui,true)
        local dw,dh=Fauna.dossier_box(record.subject,host.world.meta.seed,cw-14,ah-(ui.roomy and 25 or 18),1)
        if dw>0 and dh>0 then
            local node=Fauna.draw(record.subject,host.world.meta.seed,left,ay-5,dh,{portrait=true,max_width=dw})
            if node then host.nodes[#host.nodes+1]=node end
        end
        local strip=ui.roomy and 18 or 14
        ui.box(host,left,ay+ah*.5-strip*.5,cw,strip,vmath.vector4(.025,.055,.075,.94))
        caption(host,ui,left,ay+ah*.5-strip*.5,cw,"ОБЛИК СЕЙЧАС · РЕКОНСТР.",ui.roomy and .42 or .34,c.text)
        emblem(host,ui,right,ay,iw,ah,icon,available)
        footer="СЕЙЧАС: УСТОЙЧИВОСТЬ (ИНДЕКС) · "..pct(record.resilience)
    elseif o.id=="diversify" then
        -- Only this site's current illustrated conditions. A new niche is
        -- not a second map location or a future phenotype.
        Art.habitat(host,record.region,left,ay,cw,ah,
            {box=ui.box,text=ui.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)
        local strip=ui.roomy and 18 or 14
        ui.box(host,left,ay+ah*.5-strip*.5,cw,strip,vmath.vector4(.025,.055,.075,.94))
        caption(host,ui,left,ay+ah*.5-strip*.5,cw,"СРЕДА СЕЙЧАС · ИЛЛЮСТР.",ui.roomy and .42 or .36,c.text)
        emblem(host,ui,right,ay,iw,ah,icon,available)
        footer="СЕЙЧАС: ТОЛЕРАНТНОСТЬ (ИНДЕКС) · "..pct(record.tolerance)
    else
        -- Observation adds no intervention and no amount of growth. Show
        -- the local population of the model, not a counted real individual.
        local ix=x-w*.5+iw*.5
        local fx=x+w*.5-cw*.5
        emblem(host,ui,ix,ay,iw,ah,icon,available)
        Art.topic(host,"biosphere",fx,ay,cw,ah,ui,true)
        ui.box(host,fx,ay,cw-4,ah-4,vmath.vector4(.025,.055,.075,.80))
        caption(host,ui,fx,ay+(ui.roomy and 31 or 21),cw,"ПОПУЛЯЦИЯ В РЕГИОНЕ",ui.roomy and .46 or .38,c.muted)
        caption(host,ui,fx,ay,cw,num(record.population,2),ui.roomy and 1.15 or .90,c.text)
        caption(host,ui,fx,ay-(ui.roomy and 31 or 23),cw,"ЕД. МОДЕЛИ · СЕЙЧАС",ui.roomy and .43 or .35,c.muted)
        footer="СЕЙЧАС: ЭФФЕКТИВНОСТЬ (ИНДЕКС) · "..pct(record.efficiency)
    end
    ui.box(host,x,y-h*.5+foot*.5,w,foot,vmath.vector4(.025,.055,.075,.96))
    caption(host,ui,x,y-h*.5+foot*.5,w,footer,ui.roomy and .48 or .42,c.text)
end
return M
