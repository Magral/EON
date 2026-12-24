-- A diplomatic sign has no assigned place. The two current sites are
-- separate context for actual participants, never a scene of an encounter.
local Art=require "scripts.chronicle_art"
local Civic=require "scripts.civic_illustration"
local Names=require "scripts.species_names"
local M={}
local treaties={neutral="БЕЗ ДОГОВОРА",peace="МИРНЫЙ ДОГОВОР",trade="ТОРГОВЫЙ ДОГОВОР",alliance="СОЮЗ",war="ВОЙНА"}
local function exact(rows,id)
    local found
    for _,v in ipairs(rows or {})do if v.id==id then if found then return end;found=v end end
    return found
end
local function index(n,low)return type(n)=="number" and n>=(low or 0) and n<=1 end
local function effect(v,metric,amount)
    return v and v.metric==metric and v.unit=="index" and v.operation=="add_per_application" and v.amount==amount
end
-- Ecology stores wild regional populations, while society and town records
-- have separate populations. Never collapse these into one body claim.
-- An extinct wild lineage is usable only with exact zero in every region,
-- and only as a separately disclosed current society/site without people.
local function wild_state(w,sp)
    local pop=sp.populations
    local regions=w.planet.map.regions
    if not (type(sp.extinct)=="boolean" and type(pop)=="table" and #regions==128 and #pop==128) then return end
    local total,count=0,0
    for id,n in pairs(pop)do
        if not (type(id)=="number" and id%1==0 and id>=1 and id<=128 and type(n)=="number" and n>=0 and n<math.huge) then return end
        total,count=total+n,count+1
    end
    if count~=128 or total>=math.huge then return end
    if sp.extinct then if total==0 then return "gone" end
    elseif total>0 then return "present" end
end
local function participant(w,id)
    local s=exact(w.civilization.societies,id)
    if not (s and not s.extinct and type(s.population)=="number" and s.population>0 and s.population<math.huge
        and index(s.stability) and s.culture and index(s.culture.cooperation)) then return end
    local species=exact(w.planet.biosphere.species,s.species_id)
    if not (species and species.sapient==true and (species.role=="herbivore" or species.role=="predator" or species.role=="omnivore")) then return end
    local wild=wild_state(w,species)
    if not wild then return end
    local r,t=Art.science_site(w,s)
    if not (r and t and exact(w.civilization.settlements,t.id)==t and t.region_id==r.id
        and t.civilization_id==s.id and not t.k2_local and Art.habitat_region(w,r)==r) then return end
    local p=Civic.profile(w,r,t,s)
    if not (p and #p.lots>0) then return end
    local name=Names.society(w,s)
    if not name or name=="" then return end
    return {society=s,region=r,town=t,name=name:gsub("^Общество: ",""),lots=#p.lots,wild=wild}
end
function M.read(w,event,q,options)
    if not (event and w.creator.pending==event and event.kind=="war" and event.region_id==nil
        and q and q.kind==event.kind and q.family=="relations" and q.rule_id=="society_tension"
        and q.id==event.id and q.year==event.year and q.expires_year==event.expires_year
        and type(event.expires_year)=="number" and event.expires_year%1==0 and event.expires_year>w.meta.year
        and #options==3 and options[1].id=="mediate" and options[2].id=="shelter" and options[3].id=="observe") then return end
    local m,s=options[1].effects,options[2].effects
    if not (m and #m==2 and effect(m[1],"tension",-.045) and effect(m[2],"attitude",.04)
        and s and #s==2 and effect(s[1],"stability",.025) and effect(s[2],"cooperation",.01)
        and options[3].effects and #options[3].effects==0) then return end
    local relations=w.civilization.politics and w.civilization.politics.relations
    local r=relations and relations[event.relation_key]
    local a,b=q.actors and q.actors[1],q.actors and q.actors[2]
    local f=q.facts
    if not (r and a and b and #q.actors==2 and a.kind=="society" and b.kind=="society"
        and not a.region_id and not b.region_id and a.id==r.a_id and b.id==r.b_id and a.id~=b.id
        and r.a_id.."|"..r.b_id==event.relation_key and f and treaties[r.treaty]
        and f.treaty==r.treaty and f.tension==r.tension and f.attitude==r.attitude
        and index(r.tension) and index(r.attitude,-1) and (r.treaty=="war" or r.tension>.75)) then return end
    local first,second=participant(w,a.id),participant(w,b.id)
    if not (first and second and first.town~=second.town and first.region~=second.region) then return end
    return {first=first,second=second,treaty=treaties[r.treaty],tension=r.tension,attitude=r.attitude,deadline=event.expires_year}
end
local function caption(host,ui,x,y,w,text,scale,color)
    local f=gui.get_font_resource(host.view=="map" and "planet" or "default")
    local px=host.view=="map" and 1.20 or 1.30
    local m=resource.get_text_metrics(f,text)
    ui.text(host,x,y,text,math.min(scale,(w-8)/(math.max(1,m.width)*px)),color)
end
local function pct(n)
    -- Do not round a near-cap index to an attained maximum.
    if n<1 and n>.9995 then
        local v=("%.2f"):format(n*100)
        return v=="100.00" and "<100%" or (v:gsub("%.",",")).."%"
    elseif n>-1 and n<-.9995 then
        local v=("%.2f"):format(n*100)
        return v=="-100.00" and ">-100%" or (v:gsub("%.",",")).."%"
    end
    return (("%.1f"):format(n*100):gsub("%.",",")).."%"
end
function M.context(_,r)
    return "ЗНАК БЕЗ УКАЗАНИЯ МЕСТА · СЕЙЧАС: "..r.treaty.." · СРОК ДО ГОДА "..r.deadline
end
function M.banner(host,r,x,y,w,h,ui)
    local c=ui.colors
    local half=(w-4)*.5
    local disclose=r.first.wild=="gone" or r.second.wild=="gone"
    -- Large, separate present-day architectural views. The sign still
    -- has no location; nothing depicts the two towns meeting or fighting.
    local viewport={world=host.world,view="settlement",nodes=host.nodes}
    local scene_ui={colors=c,compact_preview=true,sites_only=true,local_climate=true,
        box=function(_,...)return ui.box(host,...)end,
        text=function(_,...)return ui.text(host,...)end,
        shadow=function(_,...)return ui.shadow(host,...)end}
    for i,p in ipairs{r.first,r.second}do
        local cx=x+(i==1 and -1 or 1)*(half+4)*.5
        local foot=disclose and (ui.roomy and 38 or 34) or (ui.roomy and 20 or 18)
        if ui.roomy then
            Civic.draw(viewport,p.region,p.town,p.society,cx,y+foot*.5,half,h-foot,scene_ui)
        else
            Art.habitat(host,p.region,cx,y,half,h,
                {box=ui.box,text=ui.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)
        end
        ui.box(host,cx,y-h*.5+foot*.5,half,foot,vmath.vector4(.025,.055,.075,.94))
        local place=ui.roomy and " · ПОСЕЛЕНИЕ СЕЙЧАС · ИЛЛ. · РЕГИОН " or " · СРЕДА ПОСЕЛЕНИЯ СЕЙЧАС · РЕГИОН "
        caption(host,ui,cx,y-h*.5+foot-9,half,p.name..place..p.region.id,ui.roomy and .51 or .41,c.text)
        if disclose then
            caption(host,ui,cx,y-h*.5+9,half,p.wild=="gone" and "ДИКАЯ ПОПУЛЯЦИЯ ИСЧЕЗЛА · ОБЩЕСТВО СУЩЕСТВУЕТ"
                or "ДИКАЯ ПОПУЛЯЦИЯ ЕСТЬ · ОБЩЕСТВО СУЩЕСТВУЕТ",ui.roomy and .45 or .39,p.wild=="gone" and c.selected or c.muted)
        end
    end
end
local function emblem(host,ui,x,y,w,h,icon,available)
    local ih=math.min(ui.roomy and 48 or 43,h-22)
    ui.box(host,x,y,w,h,vmath.vector4(.025,.055,.075,1))
    if icon then
        local n=ui.box(host,x,y+6,w-4,ih,vmath.vector4(1,1,1,1));gui.set_texture(n,icon)
        if not available then ui.box(host,x,y+6,w-4,ih,vmath.vector4(.012,.026,.046,.54)) end
    end
    caption(host,ui,x,y-ih*.5,w,"УСЛОВНЫЙ ОБРАЗ",ui.roomy and .39 or .33,ui.colors.muted)
end
function M.draw(host,r,o,x,y,w,h,ui,icon,available)
    local c=ui.colors
    local foot=ui.roomy and 18 or 14;local ah=h-foot;local ay=y+foot*.5
    ui.box(host,x,ay,w,ah,vmath.vector4(.025,.055,.075,1))
    local footer
    if ui.roomy then
        -- Shared architectural context above; these are editorial emblems
        -- surrounded by independent present facts, not scenes of the outcome.
        local iw=math.min(w*.44,156);local side=(w-iw-6)*.5
        local left=x-w*.5+side*.5;local right=x+w*.5-side*.5
        local upper=ay+ah*.39
        local function badge(cx,label,value,scale)
            ui.box(host,cx,ay-3,side-3,ah-30,vmath.vector4(.039,.081,.112,.95))
            caption(host,ui,cx,ay+11,side,label,.43,c.muted)
            local first,last=value:match("^([^ ]+) (.+)$")
            if last then
                caption(host,ui,cx,ay-5,side,first,scale or .78,c.text)
                caption(host,ui,cx,ay-19,side,last,scale or .78,c.text)
            else caption(host,ui,cx,ay-12,side,value,scale or .78,c.text) end
        end
        emblem(host,ui,x,ay-5,iw,ah-18,icon,available)
        if o.id=="mediate" then
            caption(host,ui,x,upper,w,"СЕЙЧАС · ИНДЕКСЫ",.48,c.muted)
            badge(left,"НАПРЯЖЕНИЕ",pct(r.tension))
            badge(right,"ОТНОШЕНИЕ",pct(r.attitude))
            footer="МИР НЕ ГАРАНТИРОВАН"
        elseif o.id=="shelter" then
            -- Both capped stability indices are a real decision condition.
            -- In that case show the other affected index, not a useless pair
            -- of identical maximums or an insinuation that the option is inert.
            local capped=r.first.society.stability==1 and r.second.society.stability==1
            caption(host,ui,x,upper,w,capped and "СОТРУДНИЧЕСТВО СЕЙЧАС · ИНДЕКС" or "УСТОЙЧИВОСТЬ СЕЙЧАС · ИНДЕКС",.46,c.muted)
            badge(left,"СЛЕВА",pct(capped and r.first.society.culture.cooperation or r.first.society.stability))
            badge(right,"СПРАВА",pct(capped and r.second.society.culture.cooperation or r.second.society.stability))
            footer=capped and "УСТОЙЧИВОСТЬ ОБОИХ УЖЕ НА ПРЕДЕЛЕ" or "ОБА ОБЩЕСТВА · НЕ ПРОГНОЗ"
        else
            caption(host,ui,x,upper,w,"ТЕКУЩИЕ УСЛОВИЯ",.48,c.muted)
            badge(left,"ДОГОВОР",r.treaty,.60)
            badge(right,"ДО ГОДА",tostring(r.deadline))
            footer="ТЕКУЩИЕ ОТНОШЕНИЯ · НЕ ПРОГНОЗ"
        end
    elseif o.id=="shelter" then
        -- Render only the existing current settlement forms, their site,
        -- era and lots. Never add a new shelter, resident, army or clash.
        local half=(w-4)*.5
        local viewport={world=host.world,view="settlement",nodes=host.nodes}
        local scene_ui={colors=c,compact_preview=true,sites_only=true,
            box=function(_,...)return ui.box(host,...)end,
            text=function(_,...)return ui.text(host,...)end,
            shadow=function(_,...)return ui.shadow(host,...)end}
        for i,p in ipairs{r.first,r.second}do
            local cx=x+(i==1 and -1 or 1)*(half+4)*.5
            Civic.draw(viewport,p.region,p.town,p.society,cx,ay,half,ah,scene_ui)
            local strip=ui.roomy and 18 or 14
            ui.box(host,cx,ay+ah*.5-strip*.5,half,strip,vmath.vector4(.025,.055,.075,.95))
            caption(host,ui,cx,ay+ah*.5-strip*.5,half,p.name.." · Р"..p.region.id,ui.roomy and .46 or .38,c.text)
        end
        footer="ТЕКУЩИЕ ПОСЕЛЕНИЯ · ИЛЛЮСТРАЦИЯ"
    else
        local iw=math.min(w*.38,ui.roomy and 138 or 124);local cw=w-iw-6
        local left=x-w*.5+cw*.5;local right=x+w*.5-iw*.5
        if o.id=="mediate" then
            Art.topic(host,"society",left,ay,cw,ah,ui,true)
            ui.box(host,left,ay,cw-4,ah-4,vmath.vector4(.025,.055,.075,.82))
            caption(host,ui,left,ay+(ui.roomy and 40 or 24),cw,"НАПРЯЖЕНИЕ СЕЙЧАС (ИНДЕКС)",ui.roomy and .41 or .34,c.muted)
            caption(host,ui,left,ay+(ui.roomy and 17 or 9),cw,pct(r.tension),ui.roomy and .90 or .70,c.text)
            caption(host,ui,left,ay-(ui.roomy and 15 or 11),cw,"ОТНОШЕНИЕ СЕЙЧАС (ИНДЕКС)",ui.roomy and .41 or .34,c.muted)
            caption(host,ui,left,ay-(ui.roomy and 37 or 27),cw,pct(r.attitude),ui.roomy and .82 or .62,c.text)
            emblem(host,ui,right,ay,iw,ah,icon,available)
            footer="МИР НЕ ГАРАНТИРОВАН"
        else
            local ix=x-w*.5+iw*.5;local fx=x+w*.5-cw*.5
            emblem(host,ui,ix,ay,iw,ah,icon,available)
            Art.topic(host,"society",fx,ay,cw,ah,ui,true)
            ui.box(host,fx,ay,cw-4,ah-4,vmath.vector4(.025,.055,.075,.82))
            caption(host,ui,fx,ay+(ui.roomy and 39 or 22),cw,"ДОГОВОР СЕЙЧАС",ui.roomy and .46 or .38,c.muted)
            caption(host,ui,fx,ay+(ui.roomy and 14 or 5),cw,r.treaty,ui.roomy and .72 or .60,c.text)
            caption(host,ui,fx,ay-(ui.roomy and 15 or 16),cw,"СРОК ЗНАКА · ДО ГОДА",ui.roomy and .43 or .35,c.muted)
            caption(host,ui,fx,ay-(ui.roomy and 37 or 29),cw,tostring(r.deadline),ui.roomy and .76 or .56,c.text)
            footer="ТЕКУЩИЕ ОТНОШЕНИЯ · НЕ ПРОГНОЗ"
        end
    end
    ui.box(host,x,y-h*.5+foot*.5,w,foot,vmath.vector4(.025,.055,.075,.96))
    caption(host,ui,x,y-h*.5+foot*.5,w,footer,ui.roomy and .48 or .42,c.text)
end
return M
