-- Historical evidence shown through the normal Chronicle list and detail.
-- No live civilization or region is looked up to fill a missing old fact.
local Catalog=require "scripts.situation_rule_catalog"
local Creator=require "scripts.creator"
local CivicArrival=require "scripts.civic_arrival"
local M={}
local institutions={[0]="Без школы",[1]="Научная школа",[2]="Университет"}
local short_institutions={[0]="Без школы",[1]="Школа",[2]="Университет"}
local relations={neutral="Без договора",peace="Мирный договор",trade="Торговый договор",alliance="Союз"}
local short_relations={neutral="Без договора",peace="Мир",trade="Торговля",alliance="Союз"}
local fields={energy="энергетика",engineering="инженерия",biology="биология",information="передача знаний"}
local function amount(n)
    return (("%.3f"):format(n):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local function percent(n)
    return (("%.2f"):format(n*100):gsub("%.",",")).."%"
end
local function society_number(id)
    return type(id)=="string" and id:match("^civilization_(%d+)$")
end
local function culture_read(label,b,z)
    if b==z then
        return label..(z==1 and ": уже на пределе, без изменения." or ": без изменения.")
    elseif percent(b)==percent(z) then
        return label..": рост менее 0,01 п. п."
    end
    return label..": "..percent(b).." → "..percent(z).."."
end
local function creator_read(world,entry)
    if entry.kind~="chosen" or not world then return end
    local r=Creator.outcome(world,entry.ref,entry.year)
    if not r then return end
    local b,z=r.before,r.after
    local o={origin="creator",rule=r.rule_id,caption="НАЧАЛЬНЫЙ ЭФФЕКТ",
        note="Потрачено: "..amount(r.costs[1].amount).." Эха"}
    local from,to
    if r.kind=="recovery" and r.action=="restore" then
        from,to=b.region.disturbance,z.region.disturbance
        o.family,o.metric,o.region="СРЕДА","РАЗРУШЕНИЕ СРЕДЫ",z.region.id
        o.place="Регион "..z.region.id
        o.body="После восстановления плодородие изменилось: "..percent(b.region.fertility).." → "..percent(z.region.fertility).."."
    elseif r.kind=="war" then
        local a,c=society_number(r.actors[1].id),society_number(r.actors[2].id)
        o.family,o.place="ОТНОШЕНИЯ",a and c and ("Общества "..a.." и "..c) or "Два общества"
        local treaty=b.relation.treaty==z.relation.treaty and relations[z.relation.treaty]
        local context=treaty and (z.relation.treaty=="neutral" and "Новый договор не заключён."
            or "Договор не изменился: «"..treaty.."».") or nil
        if r.action=="mediate" then
            from,to=b.relation.tension,z.relation.tension
            o.metric,o.body="НАПРЯЖЕНИЕ","Зафиксирован первый эффект посредничества."
        elseif r.action=="shelter" then
            local i=b.societies[1].stability==z.societies[1].stability and 2 or 1
            from,to=b.societies[i].stability,z.societies[i].stability
            local actor=society_number(r.actors[i].id)
            o.metric="УСТОЙЧИВОСТЬ"..(actor and " ОБЩЕСТВА "..actor or "")
            o.body="Зафиксирован первый эффект укрытий."
        end
        if o.body and context then o.body=o.body.." "..context end
    elseif r.kind=="famine" then
        local site=z.settlement
        if entry.region_id~=site.region_id then return end
        o.family,o.region,o.place="ПОСЕЛЕНИЕ",site.region_id,"Регион "..site.region_id
        o.short_caption="ПЕРВЫЙ ЭФФЕКТ"
        if r.action=="relief" then
            from,to=b.settlement.food,site.food
            o.metric,o.title="ЗАПАС ПИЩИ","Дар пищи"
            o.before,o.after=amount(from).." ед.",amount(to).." ед."
            local delta=to-from
            local change=amount(math.abs(delta))
            local measured=delta>0 and (change=="0" and "Прибавилось менее 0,001 ед. пищи."
                or "Прибавилось "..change.." ед. пищи.")
                or delta<0 and (change=="0" and "Запас уменьшился менее чем на 0,001 ед. пищи."
                or "Запас уменьшился на "..change.." ед. пищи.")
                or "Запас пищи не изменился."
            o.body=measured.." Рацион этим решением не пересчитан."
        else
            from,to=b.society.conservation,z.society.conservation
            o.metric,o.title="БЕРЕЖЛИВОСТЬ · ШКАЛА","Открыть путь к сохранению"
            o.body=culture_read("Сотрудничество",b.society.cooperation,z.society.cooperation)
                .." Запас пищи не изменился."
        end
    elseif r.kind=="insight" then
        o.short_caption="ПЕРВЫЙ ЭФФЕКТ"
        local id=society_number(r.actors[1].id)
        local short=id and ("Общество "..id) or "Общество"
        o.place,o.short_place=z.society.name or short,short.." · "..amount(r.costs[1].amount).." Эха"
        if r.action=="inspire" then
            from,to=b.society.knowledge,z.society.knowledge
            o.family,o.metric,o.title="ЗНАНИЯ","ЗАПАС ЗНАНИЙ ОБЩЕСТВА","Дар вдохновения"
            local delta=to-from
            local first=delta==0 and "Запас знаний не изменился." or
                ("К общему запасу знаний прибавилось "..amount(delta)..".")
            o.body=first.." "..culture_read("Почитание",b.society.reverence,z.society.reverence)
            o.before,o.after=amount(from),amount(to)
        else
            from,to=b.society.conservation,z.society.conservation
            o.family,o.metric,o.title="КУЛЬТУРА","БЕРЕЖЛИВОСТЬ · ШКАЛА","Выбор бережливости"
            o.body=culture_read("Бережливость",from,to).." "..
                culture_read("Сотрудничество",b.society.cooperation,z.society.cooperation)
        end
    end
    if from==nil or to==nil then return end
    o.before,o.after=o.before or percent(from),o.after or percent(to)
    o.short_before,o.short_after=o.before,o.after
    return o
end

function M.read(entry,world,civic)
    if entry and entry.source=="creator" then return creator_read(world,entry) end
    local arrival=CivicArrival.read(entry)
    if arrival then
        local e=arrival.event
        local from,to="Регион "..e.region,"Регион "..e.other_region
        local paid=(("%.4f"):format(e.cost):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
        local _,body=require("scripts.story_situation_facts").describe(entry)
        return {family="ПОСЕЛЕНИЯ",rule="civic_arrival",region=e.other_region,from_region=e.region,
            caption="ПРИЁМ ПЕРЕСЕЛЕНЦЕВ",short_caption="ПРИЁМ",before=from,after=to,short_before=from,short_after=to,
            before_label="ОТКУДА",after_label="КУДА",metric="ПРИНЯЛИ: "..e.moved,
            place=("До прихода: около %.0f жителей"):format(e.host_before.population),
            note="Списано у отправителей: "..paid.." ед. материалов",
            body=body or "Действующее поселение приняло переселенцев."}
    end
    local caption=civic and (civic.authorization=="delegated" and "РЕШИЛА ОБЩИНА" or "РЕШЕНИЕ ИГРОКА")
    local short_caption=civic and (civic.authorization=="delegated" and "ОБЩИНА" or "ИГРОК")
    if civic and civic.rule_id=="community_shortage_response" then
        local e=civic.event
        local from,to="Регион "..e.region,"Регион "..e.other_region
        return {family="ПОСЕЛЕНИЯ",rule=civic.rule_id,region=e.other_region,from_region=e.region,
            caption=caption,short_caption=short_caption,before=from,after=to,short_before=from,short_after=to,
            before_label="ОТКУДА",after_label="КУДА",metric="ПЕРЕСЕЛИЛИСЬ: "..e.moved,
            place="Пища на старте: "..amount(e.provisions).." ед.",
            note="Израсходовано "..amount(e.cost).." ед. материалов",
            body="Часть жителей основала новый посёлок."}
    end
    local proof=Catalog.observation and Catalog.observation(entry)
    if not proof then return end
    local b,z=proof.before,proof.after
    if proof.rule_id=="education_institution" then
        local first,last=institutions[b.institution_level],institutions[z.institution_level]
        if not (first and last) then return end
        local a=proof.actors[1]
        local debit=proof.costs and proof.costs[1]
        local paid=debit and debit.resource=="materials" and amount(debit.amount)
        local place="Регион "..a.region_id
        local body=z.institution_level==1 and "В этом поселении появилась научная школа."
            or "Научная школа этого поселения стала университетом."
        local field=fields[z.field]
        if field then body=body.." В тот год здесь развивали направление «"..field.."»." end
        return {family="ЗНАНИЯ",rule=proof.rule_id,place=place,region=a.region_id,actor=a.id,
            before=first,after=last,short_before=short_institutions[b.institution_level],
            short_after=short_institutions[z.institution_level],
            note=paid and ("Списано из местных запасов: "..paid.." ед. материалов") or nil, body=body}
    elseif proof.rule_id=="settlement_expansion" then
        local source,founding=proof.actors[1],proof.actors[2]
        local arrived=z.founded
        local from,to="Регион "..source.region_id,"Регион "..founding.region_id
        return {family="ПОСЕЛЕНИЯ",rule=proof.rule_id,region=founding.region_id,
            caption=caption,short_caption=short_caption,from_region=source.region_id,before=from,after=to,short_before=from,short_after=to,
            before_label="ОТКУДА",after_label="КУДА",
            metric="ПЕРЕСЕЛИЛИСЬ: "..arrived.population,
            place="Пища на старте: "..amount(arrived.food).." ед.",
            note=("Материалы: %s списано, %s на новом месте"):format(
                amount(proof.costs[1].amount),amount(arrived.materials)),
            body="Часть жителей основала новый посёлок."}
    elseif proof.rule_id=="diplomatic_alliance" then
        local first,last=relations[b.treaty],relations[z.treaty]
        if not (first and last) then return end
        local a,c=proof.actors[1].id:match("^civilization_(%d+)$"),proof.actors[2].id:match("^civilization_(%d+)$")
        local place=a and c and ("Общества "..a.." и "..c) or "Два общества"
        return {family="ОТНОШЕНИЯ",rule=proof.rule_id,place=place,before=first,after=last,
            short_before=short_relations[b.treaty],short_after=short_relations[z.treaty],
            note=("Счётчик доверия: %d → %d лет"):format(b.trust_years,z.trust_years),
            body=b.treaty=="trade" and "Торговый договор между этими обществами сменился союзом."
                or "Два общества заключили союз."}
    end
end

function M.draw(s,x,y,w,h,o,u)
    local C=u.colors
    local wide=w>310 and h>180
    local step=math.min(w*.255,118)
    u.box(s,x,y,w,h,C.panel_alt)
    u.box(s,x,y+h*.47,w*.94,2,C.accent)
    local label=o.caption and (wide and o.caption or o.short_caption or "ЭФФЕКТ") or "ЗАПИСЬ"
    u.text(s,x,y+h*.33,o.family.."  ·  "..label,wide and .59 or .48,C.accent)
    if o.metric then u.text(s,x,y+h*.21,o.metric,wide and .50 or .37,C.muted) end
    local inner_y=y-h*.02
    local cw=w*.42
    u.box(s,x-step,inner_y,cw,h*.35,C.panel)
    u.box(s,x+step,inner_y,cw,h*.35,C.panel)
    u.text(s,x-step,inner_y+h*.081,o.before_label or "ДО",wide and .50 or .37,C.muted)
    u.text(s,x+step,inner_y+h*.081,o.after_label or "ПОСЛЕ",wide and .50 or .37,C.accent)
    u.text(s,x-step,inner_y-h*.041,wide and o.before or o.short_before,wide and .59 or .41,C.text)
    u.text(s,x+step,inner_y-h*.041,wide and o.after or o.short_after,wide and .59 or .41,C.selected)
    if wide then
        u.text(s,x,y-h*.28,o.place,.48,C.muted)
        if o.note then u.text(s,x,y-h*.40,o.note,.45,C.text) end
    else
        u.text(s,x,y-h*.33,o.short_place or o.place,.42,C.muted)
    end
end
return M
