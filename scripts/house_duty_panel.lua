-- Two established Projects flows. This view never creates an offer, a
-- relationship, a holder or a debit. Only Turn can commit a stamped quote.
local M={}
local allowed={workshop_retool=true,partnership=true}
local PAGE=3
local function key(s) return type(s)=="string" and #s>0 end
local function number(n) return type(n)=="number" and n>=0 and n<math.huge end
local function label(x) return type(x)=="table" and key(x.name) and key(x.house_name) and key(x.id) and key(x.house_id) end
local function snapshot(s,p)
    local w=s.world
    local h=w.chronicle
    local y,z=w.meta.year,w.planet.climate.season_index
    local c=p.duty_cache
    if not c or c.world~=w or c.year~=y or c.season~=z or c.sequence~=h.sequence then
        c={world=w,year=y,season=z,sequence=h.sequence}
        p.duty_cache=c
    end
    return c
end
function M.clear(p)
    p.duty_mode,p.duty_page,p.duty_id,p.duty_pick,p.duty_visible,p.duty_error,p.duty_notice=nil,nil,nil,nil,nil,nil,nil
    p.duty_replacement,p.duty_receipt_drawn,p.duty_receipt_return=nil,nil,nil
end
function M.choices(s,p,q,Turn)
    if not (q and allowed[q.family] and q.available==true and type(Turn.house_duty_candidates)=="function") then return {} end
    local c=snapshot(s,p)
    if c.candidate_quote~=q then
        local list={}
        for _,r in ipairs(Turn.house_duty_candidates(s.world,q) or {}) do if label(r) then list[#list+1]=r end end
        c.candidate_quote,c.candidates=q,list
    end
    return c.candidates
end
function M.rows(s,p,Turn)
    if type(Turn.house_duties)~="function" or type(Turn.act_on_house_duty)~="function" then return {} end
    local c=snapshot(s,p)
    if not c.rows then
        c.rows={}
        for _,row in ipairs(Turn.house_duties(s.world,p.region) or {}) do
            if type(row)=="table" and allowed[row.family] and row.region==p.region and key(row.id)
                and key(row.title) and key(row.house_name) and key(row.person_name) then c.rows[#c.rows+1]=row end
        end
    end
    return c.rows
end
local function active(s,p,T)
    for _,row in ipairs(M.rows(s,p,T)) do if row.id==p.duty_id then return row end end
end
local function action_quote(q,command,row)
    return type(q)=="table" and q.command==command and q.id==row.id and q.region==row.region
        and key(q.key) and q.stamp~=nil and (command=="withdraw" or key(q.target_name))
end
-- A live appointment receipt may lead to exactly its current duty, never to a
-- promised transfer. Require its saved origin and an unambiguous successor menu.
local function appointment_match(a,b)
    local x,y=a.data,b.data
    if type(x)~="table" or type(y)~="table" or a.kind~=b.kind or a.ref~=b.ref or a.year~=b.year
        or a.region_id~=b.region_id or a.civilization_id~=b.civilization_id then return false end
    for _,k in ipairs({"id","family","stage","town","actor","other","destination","partner","field","completed"}) do
        if x[k]~=y[k] then return false end
    end
    local i=x.measure and x.measure.house_duty
    local j=y.measure and y.measure.house_duty
    return type(i)=="table" and type(j)=="table" and i.house==j.house and i.person==j.person
end
function M.receipt_target(s,p,T,refresh)
    local w,e=s.world,p.result
    local d=e and e.data
    local h=d and d.measure and d.measure.house_duty
    if not (p.world==w and p.slot==s.world_index and p.region==s.selected_region and not p.duty_mode
        and e and e.kind=="strategic_supported" and e.region_id==p.region and e.year==w.meta.year
        and d and d.stage==e.kind and d.completed==0 and allowed[d.family] and key(d.id)
        and e.ref==d.id.."/"..e.kind.."/"..e.year and e.civilization_id==d.actor
        and key(d.town) and key(d.actor) and type(h)=="table" and key(h.house) and key(h.person)
        and type(T.strategic_journal)=="function") then return end
    if refresh then p.duty_cache=nil end
    local c=snapshot(s,p)
    if c.receipt_subject==e then return c.receipt_target or nil end
    c.receipt_subject,c.receipt_target=e,false
    local recorded
    for _,r in ipairs(T.strategic_journal(w)) do
        if r.ref==e.ref then
            if recorded or not appointment_match(r,e) then return end
            recorded=r
        end
    end
    if not recorded then return end
    local row
    for _,r in ipairs(M.rows(s,p,T)) do
        if r.id==d.id then
            if row or r.family~=d.family or r.town~=d.town or r.house~=h.house or r.person~=h.person
                or r.status~="active" or not number(r.deadline) or r.deadline<w.meta.year
                or not number(r.completed) or not number(r.work) or r.completed>=r.work
                or not r.terms or r.terms.destination~=d.destination then return end
            row=r
        end
    end
    if not row then return end
    local stamps,people,count={},{},0
    for _,q in ipairs(row.handoffs or {}) do
        if not action_quote(q,"handoff",row) or not key(q.stamp) or not key(q.target)
            or q.target==h.person or stamps[q.key] or people[q.target] then return end
        stamps[q.key],people[q.target],count=q.stamp,true,count+1
    end
    if count==0 then return end
    local target={world=w,slot=p.slot,region=p.region,event=e,id=row.id,deadline=row.deadline,
        holder=row.person,count=count,stamps=stamps,year=c.year,season=c.season,sequence=c.sequence}
    c.receipt_target=target
    return target
end
local function same_receipt(a,b)
    if not (a and b and a.world==b.world and a.slot==b.slot and a.region==b.region
        and a.event==b.event and a.id==b.id and a.holder==b.holder and a.deadline==b.deadline
        and a.year==b.year and a.season==b.season and a.sequence==b.sequence and a.count==b.count) then return false end
    for k,v in pairs(a.stamps) do if b.stamps[k]~=v then return false end end
    return true
end
-- Compare the exact local quotes around a completed withdrawal, never their stamps.
local function settlement_at(w,id,region,actor)
    if not (key(id) and key(actor)) then return end
    local found
    for _,town in ipairs(w.civilization.settlements) do
        if town.id==id then
            if found or town.region_id~=region or town.civilization_id~=actor
                or not number(town.population) or town.population<=0 then return end
            found=town
        end
    end
    if not found then return end
    local active
    for _,society in ipairs(w.civilization.societies) do
        if society.id==actor then
            if active or society.extinct or not number(society.population) or society.population<=0 then return end
            active=true
        end
    end
    return active and found or nil
end
local function alternatives(w,p,T,row)
    local result,seen={},{}
    local regions=w.planet.map.regions
    local biomes=require("scripts.eon").Biomes
    for _,q in ipairs(T.strategic_offers(w,p.region) or {}) do
        if type(q)=="table" and q.family=="partnership" and q.town==row.town and q.region==p.region and key(q.key) then
            local dest=q.destination
            local r=number(dest) and dest%1==0 and dest>0 and regions[dest]
            local biome=r and r.id==dest and biomes[r.biome]
            if seen[q.key] then
                result[q.key]=false
            elseif q.available==true and key(q.stamp) and biome and key(biome.name)
                and dest~=p.region and dest~=row.terms.destination and q.other~=row.town
                and settlement_at(w,row.town,p.region,q.actor)
                and settlement_at(w,q.other,dest,q.partner) then
                result[q.key]={region=dest,biome=biome.name}
            end
            seen[q.key]=true
        end
    end
    return result
end
local function replacement_context(s,p)
    local w=s.world
    if not (w and p.world==w and p.slot==s.world_index and p.region==s.selected_region) then return end
    return {world=w,slot=p.slot,region=p.region,year=w.meta.year,season=w.planet.climate.season_index,
        sequence=w.chronicle.sequence,echo=w.creator.influence}
end
local function capture_alternatives(s,p,T,row)
    if row.family~="partnership" or not row.terms or not number(row.terms.destination)
        or not key(row.town) or type(T.strategic_offers)~="function" then return end
    local before=replacement_context(s,p)
    if before then before.offers=alternatives(before.world,p,T,row);return before end
end
local function find_replacement(s,p,T,row,before)
    local now=before and replacement_context(s,p)
    if not now or before.world==now.world or before.slot~=now.slot or before.region~=now.region
        or before.year~=now.year or before.season~=now.season or before.echo~=now.echo then return end
    local chosen,chosen_key
    for k,item in pairs(alternatives(now.world,p,T,row)) do
        if item and before.offers[k]==nil and (not chosen or item.region<chosen.region
            or item.region==chosen.region and k<chosen_key) then chosen,chosen_key=item,k end
    end
    if not chosen then return end
    now.label=("Можно поддержать обмен: %s · регион %d."):format(chosen.biome,chosen.region)
    return now
end
local function shown_replacement(s,p)
    local note,w=p.duty_replacement,s.world
    if note and not p.duty_error and note.world==w and p.world==w and note.slot==p.slot and p.slot==s.world_index
        and note.region==p.region and p.region==s.selected_region and note.year==w.meta.year
        and note.season==w.planet.climate.season_index and note.sequence==w.chronicle.sequence
        and note.echo==w.creator.influence then return note.label end
end
local function fee(q,num)
    return q.cost>0 and (num(q.cost).." ЭХО") or "БЕЗ ЭХА"
end
local function dates(born,seen)
    if number(born) then return "  ·  р. "..born end
    if number(seen) then return "  ·  запись "..seen end
    return ""
end
local function name(p) return p.name.."  ·  род «"..p.house_name.."»"..dates(p.birth_year,p.first_seen) end

-- Both entry points explain what the requested work buys, without turning
-- a projected effect into a receipt. An active sheet uses real paid debits.
local function terms(q,active,num)
    if not (q and allowed[q.family] and number(q.cost) and number(q.materials)
        and q.materials>0 and number(q.region) and q.region>0) then return end
    local trade=q.family=="partnership"
    if trade and not (number(q.destination) and q.destination>0 and q.destination~=q.region) then return end
    local funds
    if active and number(q.paid) then
        funds="Уже потрачено: "..num(q.cost).." Эхо · "..num(q.paid).." ед. местных материалов."
    elseif not active then
        funds=q.cost>0 and "При назначении спишется "..num(q.cost).." Эхо." or "Назначение не расходует Эхо."
    end
    local material="Регион "..q.region..": "..(trade and "" or "до ")..num(q.materials)
        .." ед. местных материалов за выполненный этап."
    if trade then
        return funds,material,"Этап требует новой поставки между регионами "..q.region.." и "..q.destination..".",
            "Два этапа могут открыть предложение о проходе. Подписание отдельно."
    end
    local t=q.technology_target
    local next_step=type(t)=="table" and key(t.id) and key(t.name) and number(t.years) and t.years>0
        and ("Возможная подготовка: «"..t.name.."». Открытие не гарантировано.") or nil
    return funds,material,"Оснащение усилит производство, если работу удастся выполнить.",next_step
end

-- Opening/choosing/back touches only this modal. Confirm receives the
-- exact selected identifier, not the current index of a changing list.
function M.appointment(s,p,T)
    if p.duty_mode~="appoint" or not p.duty_pick then return end
    for _,r in ipairs(M.choices(s,p,p.quote,T)) do
        if r.id==p.duty_pick.id and r.house_id==p.duty_pick.house_id then
            return {house=r.house_id,person=r.id}
        end
    end
end

function M.draw(s,p,g,u,T,scene,wrap,num,offer)
    local mode=p.duty_mode
    if not mode then return false end
    local c=u.colors
    local tall=mode=="appoint" or mode=="detail"
    local x,top,bottom,w=scene(s,g,u,tall and 414 or 320)
    local function text(y,a,scale,color) wrap(s,u,x,y,w-48,a,scale or .53,color or c.text) end
    local function btn(dx,y,width,a,k,active) return u.button(s,x+dx,y,width,34,a,k,active) end
    local function back(caption)
        btn(-w*.34,bottom+24,math.min(151,w*.24),caption or "НАЗАД","projects_duty_back",false)
    end
    local function readout(q,live,y)
        local funds,materials,purpose,next_step=terms(q,live,num)
        if funds then text(y,funds,.48,c.accent);y=y-23 end
        if materials then text(y,materials,.48,c.muted);y=y-24 end
        if purpose then text(y,purpose,.51,c.text);y=y-24 end
        if next_step then text(y,next_step,.46,c.muted) end
    end
    local function selectable(list,caption,start)
        local pages=math.max(1,math.ceil(#list/PAGE))
        local pg=math.min(p.duty_page or 1,pages)
        local labels={}
        for i=1,PAGE do
            local item=list[(pg-1)*PAGE+i]
            if item then
                local y=top-(start or 113)-(i-1)*39
                local current=p.duty_pick and (p.duty_pick==item or item.id and p.duty_pick.id==item.id
                    and item.house_id and p.duty_pick.house_id==item.house_id)
                btn(0,y,w-61,caption(item),"projects_duty_row_"..i,current)
                labels[i]=item
            end
        end
        p.duty_visible,p.duty_pages,p.duty_visible_mode=labels,pages,mode
        if pages>1 then btn(w*.34,bottom+24,math.min(150,w*.24),"ЕЩЁ  "..pg.."/"..pages,"projects_duty_more",false) end
    end
    p.duty_visible,p.duty_pages,p.duty_visible_mode=nil,nil,nil
    if p.duty_error then text(bottom+60,p.duty_error,.48,c.disaster) end
    if mode=="appoint" then
        local candidates=M.choices(s,p,p.quote,T)
        text(top-24,"НАЗНАЧИТЬ ИЗ РОДА",.61,c.selected)
        text(top-52,offer and offer.title or p.quote.title,.53,c.text)
        if #candidates==0 then
            text(top-127,"Для этого дела сейчас нет подтверждённых кандидатов.",.51,c.muted)
        else
            if offer and offer.site then readout(p.quote,false,top-77) end
            selectable(candidates,name,198)
        end
        local chosen=M.appointment(s,p,T)
        if not p.duty_error then
            local message=chosen and ("Ответственный: "..p.duty_pick.name..". Время стоит.")
                or "Выбери ответственного. Время стоит."
            if #candidates>0 then text(bottom+71,message,.47,c.muted) end
        end
        back()
        if chosen then
            btn(0,bottom+24,math.min(206,w*.34),"НАЗНАЧИТЬ · "..fee(p.quote,num),"projects_confirm",true)
        end
    elseif mode=="list" then
        text(top-27,"ПОРУЧЕНИЯ РОДАМ",.62,c.selected)
        text(top-58,"РЕГИОН "..p.region.." · ВРЕМЯ СТОИТ",.45,c.muted)
        local replacement=p.duty_notice and shown_replacement(s,p)
        if p.duty_notice then text(bottom+65,p.duty_notice,.49,c.accent) end
        -- The third list row ends at bottom+112; one line above the
        -- withdrawal receipt fits below every row, even on a full page.
        if replacement then text(bottom+88,replacement,.47,c.text) end
        local rows=M.rows(s,p,T)
        if #rows==0 then text(top-127,"Здесь больше нет действующих поручений.",.51,c.muted)
        else selectable(rows,function(a)return a.title.."  ·  "..a.person_name end) end
        back(replacement and "К ПРОЕКТАМ" or nil)
        if p.paid_return then btn(0,bottom+24,math.min(198,w*.30),"К ЛИЧНОМУ ДЕЛУ","projects_close",false)
        elseif p.house_return then btn(0,bottom+24,math.min(151,w*.24),"К РОДУ","projects_close",false) end
    else
        local row=active(s,p,T)
        if not row then text(top-57,"Поручение больше не действует.",.58,c.muted);back();return true end
        text(top-24,row.title,.62,c.selected)
        local inherited=mode=="detail" and row.inherited
        local actor=row.status=="missing_actor" and "Последний ответственный: " or ""
        local current=inherited and inherited.from.name==row.person_name
            and dates(inherited.to.birth_year,inherited.to.first_seen) or ""
        text(top-54,actor..row.person_name..current.."  ·  род «"..row.house_name.."»",.53,c.text)
        local deadline=number(row.deadline) and "Срок: до "..row.deadline.." г." or nil
        local steps=number(row.completed) and number(row.work) and "Работы: "..row.completed.." / "..row.work or nil
        if deadline or steps then text(top-79,deadline and steps and deadline.."  ·  "..steps or deadline or steps,.46,c.accent) end
        if inherited then
            local from=inherited.from
            local date=from.name==row.person_name and dates(from.birth_year,from.first_seen) or ""
            text(top-99,"Передал поручение: "..from.name..date.."  ·  "..inherited.year.."-й год",.47,c.accent)
        end
        if mode=="handoff" then
            local quotes={}
            for _,q in ipairs(row.handoffs or {}) do if action_quote(q,"handoff",row) then quotes[#quotes+1]=q end end
            if #quotes==0 then text(top-125,"Передача сейчас недоступна.",.51,c.muted)
            else selectable(quotes,function(q)return q.target_name..dates(q.target_birth_year,q.target_first_seen) end) end
            if not p.duty_error then text(bottom+66,"Передача не меняет срок и уже выполненные работы.",.45,c.muted) end
            back()
            if action_quote(p.duty_pick,"handoff",row) then btn(0,bottom+24,192,"ПЕРЕДАТЬ · БЕЗ ДОПЛАТЫ","projects_duty_apply",true) end
        elseif mode=="withdraw" then
            text(top-127,"Снять только незавершённое: остальные работы по поручению не начнутся.",.54,c.text)
            text(top-166,"Выполненное останется в истории. Уже потраченное не возвращается.",.51,c.muted)
            text(top-207,"За снятие доплаты нет. Время стоит.",.46,c.muted)
            back()
            if action_quote(p.duty_pick,"withdraw",row) then btn(w*.24,bottom+24,218,"СНЯТЬ ОСТАВШЕЕСЯ","projects_duty_apply",true) end
        else
            local handoff=false
            for _,q in ipairs(row.handoffs or {}) do
                if action_quote(q,"handoff",row) then handoff=true;break end
            end
            local withdrawal=action_quote(row.withdraw,"withdraw",row)
            if row.terms then readout(row.terms,true,top-119) end
            local status=row.status=="missing_actor" and "Ответственный больше не может вести поручение."
                or row.completed==0 and "Ни один этап ещё не завершён."
                or steps and "Этапов осталось: "..math.max(0,row.work-row.completed).."." or nil
            if status then text(top-(row.terms and 224 or 126),status,.49,c.text) end
            if not p.duty_error then
                text(top-(row.terms and 267 or 170),handoff and withdrawal and "Передать или снять поручение можно без доплаты."
                    or handoff and "Передать поручение можно без доплаты."
                    or withdrawal and "Передача недоступна. Снять можно без доплаты."
                    or "Передача и снятие сейчас недоступны.",.47,c.muted)
            end
            btn(-w*.29,bottom+24,math.min(179,w*.31),p.paid_return and "К ЛИЧНОМУ ДЕЛУ" or "ОСТАВИТЬ КАК ЕСТЬ",
                p.paid_return and "projects_close" or "projects_duty_back",false)
            if handoff then btn(0,bottom+24,math.min(165,w*.29),"ПЕРЕДАТЬ","projects_duty_handoff",false) end
            if withdrawal then btn(w*.29,bottom+24,math.min(179,w*.31),"СНЯТЬ","projects_duty_withdraw",false) end
        end
    end
    return true
end

function M.action(s,p,a,T,commit)
    local mode=p.duty_mode
    if a=="projects_duty_receipt" then
        local drawn=p.duty_receipt_drawn
        local target=M.receipt_target(s,p,T,true)
        if same_receipt(drawn,target) then
            M.clear(p)
            p.duty_mode,p.duty_id,p.duty_receipt_return="detail",target.id,p.result
        end
    elseif a=="projects_duty_choose" then
        if p.flow=="project" and not p.result and M.choices(s,p,p.quote,T)[1] then
            M.clear(p);p.duty_mode="appoint"
        end
    elseif a=="projects_duty_open" then
        if not (p.quote or p.result or mode) and M.rows(s,p,T)[1] then M.clear(p);p.duty_mode="list" end
    elseif a=="projects_duty_back" then
        if mode=="handoff" or mode=="withdraw" then p.duty_mode="detail"
        elseif mode=="detail" and p.result and p.duty_receipt_return==p.result then M.clear(p)
        elseif mode=="detail" then p.duty_mode,p.duty_id="list",nil
        else M.clear(p) end
        p.duty_pick,p.duty_page,p.duty_error=nil,nil,nil
    elseif a=="projects_duty_more" and mode and p.duty_pages and p.duty_pages>1 then
        p.duty_page=(p.duty_page or 1)%p.duty_pages+1
        p.duty_pick=nil
    elseif a=="projects_duty_handoff" and mode=="detail" then
        local row=active(s,p,T)
        if row and (row.handoffs or {})[1] then p.duty_mode,p.duty_page,p.duty_pick="handoff",1,nil end
    elseif a=="projects_duty_withdraw" and mode=="detail" then
        local row=active(s,p,T)
        if row and action_quote(row.withdraw,"withdraw",row) then p.duty_mode,p.duty_pick="withdraw",row.withdraw end
    elseif a=="projects_duty_apply" and (mode=="handoff" or mode=="withdraw") then
        local q,row=p.duty_pick,active(s,p,T)
        if row and action_quote(q,mode,row) then
            local came_from_receipt=p.result and p.duty_receipt_return==p.result
            local before=mode=="withdraw" and capture_alternatives(s,p,T,row)
            local ok,reason=commit(q)
            if ok then
                local message=mode=="handoff" and ("Поручение передано: "..q.target_name..".") or "Незавершённые работы сняты."
                local replacement=find_replacement(s,p,T,row,before)
                if came_from_receipt then p.result,p.result_title,p.result_note=nil,nil,nil end
                M.clear(p);p.duty_mode,p.duty_notice,p.duty_replacement="list",message,replacement
            else
                p.duty_error=reason=="house_duty_save_failed" and "Сохранить не удалось. Поручение не изменено."
                    or "Условия изменились. Вернись к списку и проверь поручение."
            end
        end
    else
        local i=tonumber(a:match("^projects_duty_row_(%d+)$"))
        local choice=mode and p.duty_visible_mode==mode and p.duty_visible and i and p.duty_visible[i]
        if choice and mode=="list" then p.duty_id,p.duty_mode,p.duty_page,p.duty_pick=choice.id,"detail",1,nil
        elseif choice and (mode=="appoint" or mode=="handoff") then p.duty_pick=choice end
    end
end
return M
