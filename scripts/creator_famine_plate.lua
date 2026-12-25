-- Only a live, bound shortage at an inhabited ordinary settlement with a
-- recorded civic resident can use the illustrated comparison. Nothing here
-- changes the inventory, local population, or annual ration.
local Art=require "scripts.chronicle_art"
local Civic=require "scripts.civic_illustration"
local Names=require "scripts.species_names"
local M={}
local function exact(rows,id)
    local found
    for _,v in ipairs(rows or {}) do if v.id==id then if found then return end;found=v end end
    return found
end
local function finite(n)return type(n)=="number" and n>=0 and n<math.huge end
local function effect(v,metric,unit,operation,amount)
    return v and v.metric==metric and v.unit==unit and v.operation==operation and v.amount==amount
end
function M.read(w,event,q,options)
    if not (event and w.creator.pending==event and event.kind=="famine" and q and q.kind=="famine"
        and q.id==event.id and q.year==event.year and q.rule_id=="settlement_shortage"
        and #options==3 and options[1].id=="relief" and options[2].id=="conserve" and options[3].id=="observe") then return end
    local ae,ce=options[1].effects,options[2].effects
    -- The special labels below are valid only for this rule's actual
    -- recorded cap, amount and additive annual effects. If conservation's
    -- effects change, do not claim that it cannot create food.
    if not (ae and #ae==2 and effect(ae[1],"food","game_food","scale_population_capped",.65)
        and effect(ae[2],"reverence","index","add_per_application",.025)
        and ce and #ce==2 and effect(ce[1],"conservation","index","add_per_application",.018)
        and effect(ce[2],"cooperation","index","add_per_application",.009)) then return end
    local t=exact(w.civilization.settlements,event.settlement_id)
    local s=exact(w.civilization.societies,event.society_id)
    local r=Art.creator_site(w,event);local a,b=q.actors and q.actors[1],q.actors and q.actors[2]
    local f=q.facts
    if not (t and s and r and a and b and a.kind=="settlement" and a.id==t.id
        and a.region_id==r.id and b.kind=="society" and b.id==s.id and t.region_id==r.id
        and t.civilization_id==s.id and not t.k2_local and not s.extinct
        and finite(t.population) and t.population>0 and finite(t.food) and finite(t.food_security)
        and t.food_security<.75 and f and f.food==t.food and f.ration_coverage==t.food_security
        and Art.habitat_region(w,r)==r) then return end
    local p=exact(w.planet.biosphere.species,s.species_id)
    -- Only the already approved confirmed grazer bodies; no wild
    -- approximation of an intelligent resident, and no intelligent fern.
    if not (p and p.role=="herbivore" and p.sapient and not p.extinct) then return end
    local profile=Civic.profile(w,r,t,s)
    local ratio,body=profile and profile.grazer_body_ratio,"grazer_upright"
    if not ratio then ratio,body=profile and profile.grazer_hump_ratio,"grazer_hump" end
    if not (ratio and ratio>0 and #profile.lots>0) then return end
    local stock=require("scripts.situation_rule_catalog").relief_stock_now(t.population,t.food,ae[1].amount)
    if not finite(stock) then return end
    return {town=t,society=s,region=r,species=p,ratio=ratio,body=body,first_stock=stock}
end
function M.context(host,r)
    local function num(v,d)return (("%."..d.."f"):format(v)):gsub("%.",",") end
    local name=Names.society(host.world,r.society):gsub("^Общество: ","")
    return ("%s · регион %d · запас пищи %s ед. · обеспеченность рациона %s%%"):format(
        name,r.region.id,num(r.town.food,2),num(r.town.food_security*100,1))
end
local function caption(host,ui,x,y,w,text,scale,color)
    local f=gui.get_font_resource(host.view=="map" and "planet" or "default")
    local px=host.view=="map" and 1.20 or 1.30
    local m=resource.get_text_metrics(f,text)
    ui.text(host,x,y,text,math.min(scale,(w-10)/(math.max(1,m.width)*px)),color)
end
-- These values describe stock, not rations or objects in the settlement.
local function decimal(n,d)
    local q=(("%."..d.."f"):format(n)):gsub("%.",",")
    if n>0 and tonumber((q:gsub(",",".")))==0 then return "<0,"..string.rep("0",d-1).."1" end
    return q
end

function M.stock_quote(r)
    local delta=r.first_stock-r.town.food
    if delta==0 then return "0,000 ед." end
    return (delta>0 and "+" or "−")..decimal(math.abs(delta),3).." ед."
end

function M.banner(host,record,x,y,w,h,ui)
    local c=ui.colors
    local scene=math.floor(w*.55)
    local left=x-w*.5
    local cx=left+scene*.5
    local foot=18
    local viewport={world=host.world,view="settlement",nodes=host.nodes}
    local scene_ui={colors=c,compact_preview=true,local_climate=true,
        box=function(_,...) return ui.box(host,...) end,
        text=function(_,...) return ui.text(host,...) end,
        shadow=function(_,...) return ui.shadow(host,...) end}
    Civic.draw(viewport,record.region,record.town,record.society,cx,y+foot*.5,scene,h-foot,scene_ui)
    ui.box(host,cx,y-h*.5+foot*.5,scene,foot,vmath.vector4(.025,.055,.075,.94))
    caption(host,ui,cx,y-h*.5+foot*.5,scene,"ПОСЕЛЕНИЕ СЕЙЧАС · ИЛЛЮСТРАЦИЯ",.47,c.text)
    local nw=w-scene-4
    local right=left+scene+4+nw*.5
    ui.box(host,right,y,nw,h,vmath.vector4(.039,.081,.112,1))
    caption(host,ui,right,y+h*.34,nw,"НЕХВАТКА ПИЩИ · РЕГИОН "..record.region.id,.57,c.selected)
    local half=nw*.5
    local a,b=right-half*.5,right+half*.5
    ui.box(host,right,y-h*.01,1,h*.43,vmath.vector4(.14,.25,.32,1))
    caption(host,ui,a,y+h*.10,half,"ЗАПАС ПОСЕЛЕНИЯ",.47,c.muted)
    caption(host,ui,a,y-h*.10,half,decimal(record.town.food,2).." ед.",.91,c.text)
    caption(host,ui,b,y+h*.10,half,"ОБЕСПЕЧЕННОСТЬ РАЦИОНА",.44,c.muted)
    caption(host,ui,b,y-h*.10,half,decimal(record.town.food_security*100,1).."%",.91,c.selected)
    caption(host,ui,right,y-h*.36,nw,"Решение о запасе не пересчитывает рацион.",.53,c.text)
    return true
end
function M.draw(host,record,o,x,y,w,h,ui,icon,available)
    local c=ui.colors
    local foot=ui.roomy and 18 or 14
    local ah=h-foot
    local ay=y+foot*.5
    if o.id=="relief" and ui.roomy then
        -- Shared actual settlement scene is already at the top. The food
        -- emblem is editorial, with an explicit first-application quote.
        ui.box(host,x,ay,w,ah,vmath.vector4(.039,.081,.112,1))
        local ih=math.min(ah*.40,54)
        local aspect=math.max(280/88,math.floor(w/h*8+.5)/8)
        local iw=math.min(w*.90,ih*aspect)
        if icon then
            local gift=ui.box(host,x,ay+ah*.27,iw,ih,vmath.vector4(1,1,1,1))
            gui.set_texture(gift,icon)
        end
        caption(host,ui,x,ay-ah*.03,w,"ПРИ ВЫБОРЕ СЕЙЧАС",.43,c.muted)
        caption(host,ui,x,ay-ah*.23,w,M.stock_quote(record),.88,c.selected)
        caption(host,ui,x,ay-ah*.40,w,"ИЗМЕНЕНИЕ ЗАПАСА · ОКРУГЛЕНО",.37,c.text)
    elseif o.id=="relief" then
        -- The approved settlement composer uses its true site, era and
        -- population. A presentation-only view supplies the established
        -- grounded resident rather than a wild-fauna proxy.
        local viewport={world=host.world,view="settlement",nodes=host.nodes}
        local scene_ui={colors=c,compact_preview=true,local_climate=true,
            box=function(_,...) return ui.box(host,...) end,
            text=function(_,...) return ui.text(host,...) end,
            shadow=function(_,...) return ui.shadow(host,...) end}
        Civic.draw(viewport,record.region,record.town,record.society,x,ay,w,ah,scene_ui)
    elseif o.id=="conserve" then
        local iw=math.min(w*.36,ui.roomy and 132 or 115)
        local cw=w-iw-12;local cx=x-(iw-4)*.5
        ui.box(host,x,ay,w,ah,vmath.vector4(.039,.081,.112,1))
        Art.topic(host,"society",cx,ay,cw,ah,ui,true)
        local dh=math.min(ah-9,(cw-12)/record.ratio)
        if record.body=="grazer_upright" then Civic.paint_grazer(host,cx,ay,dh*record.ratio,dh,ui.box,false)
        else Civic.paint_grazer_hump(host,cx,ay,dh*record.ratio,dh,ui.box,false) end
        if icon then
            local ix=x+w*.5-iw*.5-5;local ih=math.min(ui.roomy and 48 or 42,ah-22)
            ui.box(host,ix,ay,iw+2,ih+18,vmath.vector4(.025,.055,.075,.94))
            local node=ui.box(host,ix,ay+6,iw,ih,vmath.vector4(1,1,1,1))
            gui.set_texture(node,icon)
            ui.text(host,ix,ay-ih*.5-1,"УСЛОВНЫЙ ОБРАЗ",ui.roomy and .37 or .30,c.text)
        end
    else
        Art.habitat(host,record.region,x,ay,w,ah,
            {box=ui.box,text=ui.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)
    end
    ui.box(host,x,y-h*.5+foot*.5,w,foot,vmath.vector4(.025,.055,.075,.94))
    local value=o.id=="relief" and (ui.roomy and "ДАР · УСЛОВНЫЙ ОБРАЗ" or "ПОСЕЛЕНИЕ СЕЙЧАС · ИЛЛЮСТРАЦИЯ")
        or o.id=="conserve" and (Names.display(host.world.meta.seed,record.species).." · МЕСТНЫЙ ВИД · РЕКОНСТРУКЦИЯ")
        or ("РЕГИОН "..record.region.id.." · СРЕДА СЕЙЧАС · ИЛЛЮСТРАЦИЯ")
    caption(host,ui,x,y-h*.5+foot*.5,w,value,ui.roomy and .47 or .41,c.text)
    if not available then ui.box(host,x,ay,w,ah,vmath.vector4(.012,.026,.046,.34)) end
end
function M.relief_terms(host,ui,x,bottom,w,color)
    -- The existing scale-population-capped rule, NOT a projected stock or
    -- recalculated consumption. The actual annual application can be capped.
    caption(host,ui,x,bottom+(ui.roomy and 64 or 58),w,"ЗАПАС, НЕ ПЕРЕСЧЁТ РАЦИОНА",ui.roomy and .42 or .34,ui.colors.muted)
    caption(host,ui,x,bottom+(ui.roomy and 49 or 43),w,"Пища: 0,65 ед./100 жит. за год (лимит)",ui.roomy and .55 or .47,color)
    caption(host,ui,x,bottom+(ui.roomy and 32 or 28),w,"Почитание до +2,5 п. п. за год",ui.roomy and .55 or .47,color)
end
return M
