-- Documentary view of the first paid application. No current participant,
-- town, geography, or final effect is used to reconstruct a past record.
local Rules=require "scripts.situation_rule_catalog"
local M={}
local treaties={neutral="Без договора",peace="Мирный договор",trade="Торговый договор",alliance="Союз",war="Война"}
local function near(a,b)return type(a)=="number" and type(b)=="number" and math.abs(a-b)<1e-10 end
local function clamp(n,lo,hi)return math.min(hi,math.max(lo,n)) end
local function number(id)return type(id)=="string" and id:match("^civilization_(%d+)$") end
local function percent(n)
    local value=("%.2f"):format(n*100)
    if n<1 and value=="100.00" then return "<100%" end
    if n>-1 and value=="-100.00" then return ">-100%" end
    if n>0 and value=="0.00" then return "<0,01%" end
    if n<0 and value=="-0.00" then return ">-0,01%" end
    return (value:gsub("%.",",")).."%"
end
local function row(label,a,b,stability_before,stability_after)
    return {label=label,before=percent(a),after=percent(b),
        stability_before=stability_before and percent(stability_before),stability_after=stability_after and percent(stability_after)}
end
local function matching(world,entry)
    if not (type(world)=="table" and world.meta and world.chronicle and world.creator
        and type(entry)=="table" and entry.source=="creator" and entry.kind=="chosen"
        and type(entry.id)=="number" and type(entry.year)=="number" and entry.year<=world.meta.year
        and type(entry.ref)=="string" and entry.region_id==0) then return end
    local retained,chosen
    local terminal={chosen=true,observed=true,expired=true}
    for _,e in ipairs(world.chronicle.entries or {})do
        if type(e)~="table" then return end
        if e.id==entry.id or e.source=="creator" and e.ref==entry.ref and terminal[e.kind] then
            if retained or e~=entry then return end;retained=true
        end
    end
    if not retained then return end
    for _,e in ipairs(world.creator.log or {})do
        if type(e)~="table" then return end
        if tostring(e.event_id)==entry.ref and terminal[e.kind] then
            if chosen or e.kind~="chosen" or e.year~=entry.year or e.detail~=entry.detail then return end
            chosen=e
        end
    end
    return chosen
end
function M.read(world,entry,r)
    if not (type(r)=="table" and r.kind=="war" and r.phase=="initial" and r.rule_id=="society_tension"
        and r.channel=="creator" and (r.action=="shelter" or r.action=="mediate")) then return end
    local log=matching(world,entry)
    local raw=log and log.outcome
    if not (type(raw)=="table" and r.event_id==log.event_id and r.year==log.year and raw.action==r.action
        and type(raw.actors)=="table" and #raw.actors==2 and type(raw.costs)=="table" and #raw.costs==1
        and type(raw.costs[1])=="table" and raw.costs[1].resource=="echo" and raw.costs[1].amount==log.cost and r.costs[1].amount==log.cost) then return end
    local b,z=r.before,r.after
    local a,c=number(r.actors[1].id),number(r.actors[2].id)
    if not (a and c and b.relation.treaty==z.relation.treaty and treaties[b.relation.treaty]
        and b.relation.key==z.relation.key and near(b.echo-z.echo,log.cost)) then return end
    for i=1,2 do
        local actor,first,last=raw.actors[i],b.societies[i],z.societies[i]
        if type(actor)~="table" or actor.kind~="society" or actor.region_id~=nil or actor.id~=r.actors[i].id
            or actor.id~=first.id or actor.id~=last.id then return end
    end
    local choice=Rules.choice("war",r.action)
    if not (choice and choice.label==log.detail and choice.cost==log.cost) then return end
    local report={action=r.action,title=log.detail,year=r.year,paid="Потрачено: "..log.cost.." Эха",
        treaty=treaties[b.relation.treaty],no_treaty=b.relation.treaty=="neutral",actors="Общества "..a.." и "..c}
    -- This is a typed first-application witness of precisely these existing
    -- rule effects. A modified rule/receipt or a missing original is not
    -- permission to infer a new result from today's world.
    if r.action=="shelter" then
        if not (log.cost==10 and b.relation.tension==z.relation.tension and b.relation.attitude==z.relation.attitude) then return end
        report.rows={};local stable=true
        for i=1,2 do
            local first,last=b.societies[i],z.societies[i]
            if not (near(last.stability,clamp(first.stability+.025,0,1))
                and near(last.cooperation,clamp(first.cooperation+.01,0,1))) then return end
            stable=stable and first.stability==last.stability
            report.rows[i]=row("Общество "..number(first.id),first.cooperation,last.cooperation,first.stability,last.stability)
        end
        report.same_stability=stable
        report.same_stability_value=stable and b.societies[1].stability==b.societies[2].stability and percent(b.societies[1].stability) or nil
        report.metric="СОТРУДНИЧЕСТВО · ИНДЕКСЫ"
        report.body=stable and "Устойчивость обоих обществ не изменилась. Сотрудничество измерено у каждого общества." or
            "Измерены сотрудничество и устойчивость каждого общества после первого воздействия."
    else
        if not (log.cost==12 and near(z.relation.tension,clamp(b.relation.tension-.045,0,1))
            and near(z.relation.attitude,clamp(b.relation.attitude+.04,-1,1))) then return end
        for i=1,2 do
            if b.societies[i].stability~=z.societies[i].stability or b.societies[i].cooperation~=z.societies[i].cooperation then return end
        end
        report.rows={row("Напряжение",b.relation.tension,z.relation.tension),row("Отношение",b.relation.attitude,z.relation.attitude)}
        report.metric=report.actors.." · индексы"
        report.body="Записан первый эффект посредничества по обоим индексам отношений."
    end
    report.body=report.body..(b.relation.treaty=="neutral" and " Новый договор не заключён." or " Договор не изменился: «"..report.treaty.."».")
    return report
end
local function text(s,u,x,y,w,value,scale,color)
    if resource and gui and resource.get_text_metrics and gui.get_font_resource then
        local planet=s.view=="map"
        local m=resource.get_text_metrics(gui.get_font_resource(planet and "planet" or "default"),value,{width=10000,line_break=false,leading=1})
        if m and m.width and m.width>0 then scale=math.min(scale,(w-8)/(m.width*(planet and 1.20 or 1.30))) end
    end
    u.text(s,x,y,value,scale,color)
end
local function wide(s,x,y,w,h,r,u)
    local c=u.colors;local top=y+h*.5
    u.box(s,x,y,w,h,c.panel_alt)
    u.box(s,x,top-4,w-10,2,c.accent)
    local lw=u.topic and w-108 or w-12;local lx=x-(w-lw)*.5
    text(s,u,lx,top-20,lw,"РЕШЕНИЕ СОЗДАТЕЛЯ",.47,c.accent)
    text(s,u,lx,top-42,lw,r.title,.73,c.selected)
    text(s,u,lx,top-64,lw,"ГОД "..r.year.." · НАЧАЛЬНЫЙ ЭФФЕКТ",.49,c.text)
    if u.topic then
        local cx=x+w*.5-55
        u.topic(s,"society",cx,top-39,100,60,u,true)
        u.box(s,cx,top-70,100,15,c.panel)
        text(s,u,cx,top-70,100,"УСЛОВНЫЙ ОБРАЗ",.33,c.muted)
    end
    text(s,u,x,top-91,w-12,r.metric,.53,c.accent)
    local cw=(w-24)*.5
    for i,v in ipairs(r.rows)do
        local cx=x+(i==1 and -1 or 1)*(cw+8)*.5
        u.box(s,cx,top-151,cw,100,c.panel)
        u.box(s,cx,top-102,cw-8,1,c.accent_dark)
        text(s,u,cx,top-114,cw,v.label,.60,c.text)
        local side=cw*.5
        text(s,u,cx-side*.5,top-134,side,"ДО",.40,c.muted)
        text(s,u,cx+side*.5,top-134,side,"ПОСЛЕ",.40,c.accent)
        text(s,u,cx-side*.5,top-151,side,v.before,.77,c.text)
        text(s,u,cx+side*.5,top-151,side,v.after,.77,c.selected)
        if v.stability_before then
            u.box(s,cx,top-166,cw-12,1,c.accent_dark)
            text(s,u,cx,top-177,cw,"УСТОЙЧИВОСТЬ · ИНДЕКС",.42,c.muted)
            text(s,u,cx,top-191,cw,v.stability_before.." → "..v.stability_after,.53,c.text)
        else
            text(s,u,cx,top-183,cw,"ИЗМЕРЕНО ПОСЛЕ ВЫБОРА",.42,c.muted)
        end
    end
    u.box(s,x,top-224,w-12,36,c.panel)
    text(s,u,x,top-216,w-18,(r.no_treaty and "СТАТУС: " or "ДОГОВОР: ")..r.treaty,.57,c.text)
    text(s,u,x,top-232,w-18,"НЕ ИЗМЕНИЛСЯ",.43,c.muted)
    text(s,u,x,top-256,w-12,r.paid,.72,c.selected)
    text(s,u,x,top-275,w-12,"ТОЛЬКО ПЕРВЫЙ ЗАМЕР",.43,c.muted)
end
local function narrow(s,x,y,w,h,r,u)
    local c=u.colors;local top=y+h*.5
    u.box(s,x,y,w,h,c.panel_alt)
    u.box(s,x,top-2,w-8,1,c.accent)
    text(s,u,x,top-h*.08,w,r.title,.51,c.selected)
    text(s,u,x,top-h*.19,w,r.action=="shelter" and "СОТРУДНИЧЕСТВО · ПЕРВЫЙ ЭФФЕКТ" or r.actors.." · первый эффект",.39,c.accent)
    for i,v in ipairs(r.rows)do
        local cy=top-h*(.32+(i-1)*.15)
        u.box(s,x,cy,w-8,h*.14,c.panel)
        text(s,u,x-w*.25,cy,w*.48,v.label,.45,c.text)
        text(s,u,x+w*.24,cy,w*.50,v.before.." → "..v.after,.47,c.selected)
    end
    if r.action=="shelter" then
        local stable_value=r.same_stability_value and (r.same_stability_value:gsub(",00%%$","%%"))
        if stable_value then
            text(s,u,x,top-h*.62,w,"Устойчивость обоих: "..stable_value,.44,c.text)
            text(s,u,x,top-h*.70,w,"БЕЗ ИЗМЕНЕНИЙ",.37,c.muted)
        elseif r.same_stability then
            text(s,u,x,top-h*.63,w,"Устойчивость обеих сторон без изменений",.37,c.muted)
        else text(s,u,x,top-h*.63,w,"Устойчивость — в подробной записи",.39,c.muted) end
    else text(s,u,x,top-h*.63,w,"НАЧАЛЬНЫЙ ЗАМЕР · НЕ ИТОГ",.38,c.muted) end
    text(s,u,x,top-h*.80,w,"Статус прежний: "..r.treaty,.43,c.text)
    text(s,u,x,top-h*.92,w,r.paid,.52,c.selected)
end
function M.draw(s,x,y,w,h,r,u)
    if w>=360 and h>=280 then wide(s,x,y,w,h,r,u);return true end
    if w>=188 and h>=130 then narrow(s,x,y,w,h,r,u);return true end
end
return M
