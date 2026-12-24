-- A personal reader, never a project panel and never a view of communal work.
local Context=require "scripts.figure_settlement_context"
local House=require "scripts.house_duties"
local Scene=require "scripts.figure_duty_scene"
local Geography=require "scripts.figure_settlement_story"
local Epoch=require "scripts.figure_epoch_style"
local M={}
local labels={workshop_retool="МАСТЕРСКАЯ",partnership="ПОДДЕРЖКА ОБМЕНА"}
function M.rows(self,v)
    local out={}
    for _,r in ipairs(Context.snapshot(self,v.line).personal) do
        if r.scope=="person" and r.status=="completed" and r.holder_id==v.person.id
            and labels[r.action] and r.chapter_id and r.receipt_ref then out[#out+1]=r end
    end
    return out
end
function M.active(self,v)
    local s=self.figure_personal_duties
    if s and s.world==self.world and s.slot==self.world_index and s.line==v.line and s.person==v.person.id then
        local rows=M.rows(self,v)
        if rows[s.index] then return s,rows end
    end
end
function M.action(self,v,action)
    if action=="figure_personal_open" then
        if self.figure_context or self.figure_actor_event or self.figure_tree or self.figure_episode
            or self.figure_personal_duties or not M.rows(self,v)[1] then return false end
        self.figure_personal_duties={world=self.world,slot=self.world_index,line=v.line,person=v.person.id,index=1}
        return true
    end
    local s,rows=M.active(self,v)
    if action=="figure_personal_back" then self.figure_personal_duties=nil;return s~=nil end
    if not s then return false end
    local offset=action=="figure_personal_older" and 1 or action=="figure_personal_newer" and -1
    if offset and rows[s.index+offset] then s.index=s.index+offset;return true end
    return false
end
-- Read exact paid-stage facts, not the assignment or the town's final result.
-- For exchange the holder is responsible for support, not for shipping the cargo.
local function amount(v)
    if v<.00005 then return "меньше 0,0001" end
    return (("%.4f"):format(v):gsub("0+$",""):gsub("%.$",""):gsub("%.",","))
end
local received_units={food="пищи",materials="материалов"}

function M.document(w,v,row)
    if row.scope~="person" or row.status~="completed" or row.holder_id~=v.person.id or not labels[row.action] then return end
    local e
    for record in require("scripts.figure_evidence_archive").reader(w,v.line.society_id,false,true) do
        if record.id==row.chapter_id then
            if e then return end
            e=record
        end
    end
    local work=House.evidence(e)
    if not (work and require("scripts.figure_observation_end").paid_by(v.person,e.year) and e.ref==row.receipt_ref and e.year==row.year and e.region_id==row.region_id
        and e.data.family==row.action and work.project==row.action_id
        and work.person==v.person.id and work.name==v.person.name and work.house==v.line.id
        and work.town==v.line.settlement_id and work.society==v.line.society_id) then return end
    local m=e.data.measure
    local document={materials=m.materials,stage=work.stage,paid_fact=e,
        other=e.data.other,partner=e.data.partner,destination=e.data.destination}
    local spent="Расход на этап: "..amount(m.materials).." ед. материалов"
    if work.family=="craft" then
        document.fact=spent
        document.industry=m.industry_added
        document.title="Переоснащение мастерской"
        document.did="Отвечал за переоснащение. На работу ушла часть местных запасов."
        document.effect="Мастерская завершила переоснащение. Производство общества усилилось."
    else
        local route=m.route
        document.route_amount,document.route_goods=route.amount,route.goods
        document.route_from,document.route_to=route.from_region,route.to_region
        local units=received_units[route.goods]
        document.fact=units and ("Поставка: "..amount(route.amount).." ед. "..units.."  ·  "..spent) or spent
        local cargo=route.goods=="food" and "пищу" or route.goods=="materials" and "материалы" or "груз"
        document.title=work.stage==1 and "Первый этап поддержки обмена" or "Второй этап поддержки обмена"
        document.did="Отвечал за поддержку обмена. Из региона "..route.from_region.." в регион "..route.to_region.." доставили "..cargo.."."
        local improved=type(m.attitude_after)=="number" and type(m.attitude_before)=="number" and m.attitude_after>m.attitude_before
        local eased=type(m.tension_after)=="number" and type(m.tension_before)=="number" and m.tension_after<m.tension_before
        document.effect=eased and "После поддержки обмена напряжение между обществами снизилось."
            or improved and "Поддержка обмена улучшила отношения между обществами."
            or "Этап поддержки завершён после подтверждённой поставки."
    end
    local place=Geography.place(w,e.region_id)
    document.place=place
    return document
end

-- Resolve a public chapter by stable house/person and by the paid receipt,
-- not the current head of the house. Re-check the saved row on each open.
function M.chapter(self,project)
    local e=project and project.paid_entry
    local work=House.evidence(e)
    if not work then return end
    local Reader=require "scripts.figures_reader"
    local found
    for i,line in ipairs(Reader.lines(self.world)) do
        if line.id==work.house and line.settlement_id==work.town and line.society_id==work.society then
            for j,person in ipairs(line.people) do
                if person.id==work.person then
                    if found or person.name~=work.name then return end
                    found={i,j}
                end
            end
        end
    end
    if not found then return end
    local v=Reader.select(self.world,found[1],found[2])
    for _,row in ipairs(M.rows(self,v)) do
        if row.chapter_id==e.id and row.receipt_ref==e.ref and M.document(self.world,v,row) then return v,row end
    end
end

-- Scoped to the currently opened house. Cache the exact archive projection
-- across person selection; never scan all houses or rebuild on each redraw.
function M.house_summary(self,v)
    local snapshot=Context.snapshot(self,v.line)
    local memo=self.figure_house_summary_cache
    if memo and memo.snapshot==snapshot then return memo.target end
    local latest={}
    for _,r in ipairs(snapshot.personal) do
        if r.scope=="person" and r.status=="completed" and labels[r.action]
            and r.holder_id and r.receipt_ref and type(r.chapter_id)=="number" then latest[#latest+1]=r end
    end
    table.sort(latest,function(a,b)
        return a.year>b.year or a.year==b.year and a.chapter_id>b.chapter_id
    end)
    local by_id={}
    for i,person in ipairs(v.line.people) do
        local id=person.id
        if id then
            if by_id[id]==nil then by_id[id]=i else by_id[id]=false end
        end
    end
    local Reader=require "scripts.figures_reader"
    local target
    for _,r in ipairs(latest) do
        local index=by_id[r.holder_id]
        if index then
            local actor=Reader.select(self.world,v.line_index,index)
            local d=actor and actor.line==v.line and M.document(self.world,actor,r)
            if d then
                local cargo=d.route_goods=="food" and "пищи" or d.route_goods=="materials" and "материалов" or "груза"
                local effect=d.industry and "Производство усилено"
                    or "Поставка: "..amount(d.route_amount).." ед. "..cargo
                target={actor=actor,row=r,title=labels[r.action]..(d.route_amount and (" · ЭТАП "..d.stage) or ""),
                    label=effect.." · расход: "..amount(d.materials).." ед. мат."}
                break
            end
        end
    end
    self.figure_house_summary_cache={snapshot=snapshot,target=target}
    return target
end

function M.house_active(self,v)
    local s=self.figure_house_receipt
    if s and s.world==self.world and s.slot==self.world_index and s.line==v.line and s.person==v.person.id then
        local t=M.house_summary(self,v)
        if t and t.row.chapter_id==s.chapter and t.row.receipt_ref==s.ref then return t end
    end
end

function M.house_action(self,v,action)
    if action=="figure_house_receipt_back" then
        local active=M.house_active(self,v)
        self.figure_house_receipt=nil
        return active~=nil
    end
    if action=="figure_house_receipt_open" and not (self.figure_origin or self.figure_actor_event or self.figure_tree
        or self.figure_episode or self.figure_context or self.figure_personal_duties or self.figure_epoch_gallery
        or self.figure_house_receipt) then
        local t=M.house_summary(self,v)
        if t and M.document(self.world,t.actor,t.row) then
            self.figure_house_receipt={world=self.world,slot=self.world_index,line=v.line,person=v.person.id,
                chapter=t.row.chapter_id,ref=t.row.receipt_ref}
            return true
        end
    end
    return false
end

local function portrait(self,v,x,y,d,epoch,frame)
    local renderer=require "hybrid.figure_portrait"
    local recipe=renderer.describe(v.line,v.person)
    -- Use the clear width for a broad painted silhouette. The standard
    -- renderer caps physical pixels at the original 2D plate's dimensions;
    -- leave narrower and multi-part likenesses at their existing scale
    -- except for an explicitly verified full-body wardrobe aperture.
    local fit=recipe and not recipe.plan and (recipe.ratio>=1.55 or frame.citizen) and frame or nil
    local node=renderer.draw(v.line,v.person,x,y,d,epoch,fit)
    if node then self.nodes[#self.nodes+1]=node end
    return node
end

-- Only the existing independently authored swimming bodies have a verified
-- full-frame equipment plate here. The receipt is about responsibility,
-- not evidence that the person used the illustrated tool. Resolve a unique
-- chronological technology record at or before the paid work, never today.
local function receipt_outfit(w,v,row,when,epoch)
    if not (when and epoch and when.id==row.chapter_id and when.year==row.year
        and epoch.year==row.year and epoch.source==epoch.material_source) then return end
    local renderer=require "hybrid.figure_portrait"
    local body=renderer.reconstructed_body(v.line,v.person)
    if body~="filter_b_swimming" and body~="filter_branch_upright" then return end
    if not renderer.civic_image(v.line,v.person,epoch) then return end
    local source
    for e in require("scripts.figure_evidence_archive").reader(w,v.line.society_id,true,false) do
        if e.id==epoch.source then
            if source or e.source~="civilization" or e.kind~="technology" or e.region_id~=0
                or e.society_id~=v.line.society_id or e.detail~=epoch.style
                or type(e.year)~="number" or e.year<1 or e.year%1~=0 or e.year>row.year
                or e.year==row.year and e.id>row.chapter_id then return end
            source=e
        end
    end
    return source
end

-- Store navigation on the already selected receipt, not on the world. The
-- owning screen discards that cursor on exit, slot switch or a new selection.
function M.pair_action(self,v,row,anchor,action,prior_stage)
    if not (anchor and anchor.world==self.world and anchor.slot==self.world_index) then return false end
    local prev=prior_stage(self,v,row)
    if not prev then return false end
    if action=="paid_pair_previous" and not anchor.pair_ref then
        anchor.pair_ref=row.receipt_ref;return true
    elseif action=="paid_pair_return" and anchor.pair_ref==row.receipt_ref then
        anchor.pair_ref=nil;return true
    end
    return false
end

-- Only verified transfers get this scene. Ordinary annual work and the
-- recipient's named paid duty are separate, even though both used this stock.
local function handover_scene(w,v,document,previous)
    if not (previous and document.industry
        and require("scripts.chronicle_workshop_story").confirm_local_spend(w,document.paid_fact)) then return end
    local action=v.person.name.." принял поручение: переоснастить мастерскую. Часть местного запаса уже ушла на обычные работы."
    local result="Посёлок выделил часть оставшихся материалов. Теперь общество могло производить больше."
    if previous.status=="dead" and previous.death_year==document.paid_fact.year then
        result="Общество могло производить больше. Того, кто передал дело, не стало в том же году."
    end
    return action,result
end

function M.draw(self,v,g,state,rows,ui)
    local C,row=ui.colors,rows[state.index]
    local anchor=state.anchor or state
    local prev,p,chain,before_first
    if ui.prior_stage and anchor and row.action=="partnership" then
        prev,p,chain,before_first=ui.prior_stage(self,v,row)
    end
    local linked=prev and anchor.pair_ref==row.receipt_ref
    local origin_year,origin_name=row.year,v.person.name
    if linked then v,row=prev,p end
    local cx,y=g.width*.5,g.height-78
    local width=math.min(1080,g.width-2*g.margin)
    local document=M.document(self.world,v,row)
    local h=math.min(303,y-153)
    local top=y-52
    local floor=top-h
    local cy=top-h*.5
    local left=cx-width*.5
    local pw=math.floor(width*.43)
    local dw=width-pw-16
    local px=left+pw*.5
    local dx=left+pw+16+dw*.5
    ui.text(self,cx,y,row.compact_evidence and "АРХИВ РОДА · КРАТКАЯ ЗАПИСЬ" or "ЛИЧНЫЕ ДЕЛА",.82,C.selected)
    ui.text(self,cx,y-25,tostring(v.person.name).."  ·  РОД «"..v.line.name.."»  ·  "..row.year.."-Й ГОД",.59,C.accent)
    ui.box(self,px,cy,pw,h,C.border)
    ui.box(self,px,cy,pw-3,h-3,C.panel)
    local when=document and Epoch.date(self.world,v.line,v.person,row.chapter_id)
    local epoch=Epoch.resolve(self.world,v.line,v.person,when)
    local source=not row.compact_evidence and pw>=300 and h>=280 and receipt_outfit(self.world,v,row,when,epoch)
    ui.text(self,px,top-23,source and "ЛИЧНАЯ ЗАПИСЬ · №"..row.chapter_id or labels[row.action],.49,C.accent)
    ui.box(self,px,top-40,pw-34,1,C.border)
    local has_portrait
    if source then
        local frame={w=pw-16,h=h-84,citizen=true}
        local py=cy+1
        ui.box(self,px,py,frame.w,frame.h,C.background)
        has_portrait=(ui.portrait or portrait)(self,v,px,py,math.min(264,h-67,pw-25),epoch,frame)
        if has_portrait then
            ui.text(self,px,floor+33,"ОСНАСТКА ОБЩЕСТВА · НЕ ЛИЧНЫЕ ДЕЙСТВИЯ",.45,C.text)
            ui.text(self,px,floor+16,"РЕКОНСТРУКЦИЯ · ХРОНИКА №"..source.id.." · "..source.year.." Г.",.47,C.accent)
        end
    else
        has_portrait=(ui.portrait or portrait)(self,v,px,cy,math.min(264,h-67,pw-25),epoch,
            {w=pw-32,h=h-90})
    end
    if not source or not has_portrait then
        ui.text(self,px,floor+21,has_portrait and (epoch and "ОБЛИК ЭПОХИ · РЕКОНСТРУКЦИЯ"
            or "ЛИЧНЫЙ ПОРТРЕТ · ПО ЗАПИСИ РОДА") or "ЛИЧНЫЙ ПОРТРЕТ НЕ СОХРАНИЛСЯ",.43,C.muted)
    end

    ui.box(self,dx,cy,dw,h,C.border)
    ui.box(self,dx,cy,dw-3,h-3,C.panel)
    if document then
        ui.text(self,dx,top-25,document.title,.68,C.selected)
        ui.box(self,dx,top-44,dw-34,1,C.border)
        local from=ui.transfer and ui.transfer(self,v,row)
        local extra=from and 22 or 0
        if from then ui.text(self,dx,top-59,"КТО ПЕРЕДАЛ ДЕЛО: "..from.name,.53,C.accent) end
        local first,last=handover_scene(self.world,v,document,from)
        ui.text(self,dx,top-62-extra,"ЗА ЧТО ОТВЕЧАЛ",.48,C.accent)
        ui.wrap(self,dx,top-77-extra,dw-49,first or document.did,.57,C.text)
        ui.text(self,dx,top-118-extra,"ЧТО ИЗМЕНИЛОСЬ",.48,C.accent)
        ui.wrap(self,dx,top-134-extra,dw-49,last or document.effect,.57,C.text)
        if document.fact then
            ui.text(self,dx,top-172-extra,document.fact,.45,C.accent)
        end
        local scene=not row.compact_evidence and Scene.read(self.world,document)
        if scene then
            local ih=math.min(93,h-198)-extra
            if ih>=60 and dw>=416 and Scene.draw(self,scene,dx,floor+29+ih*.5,dw-32,ih,ui) then
                local caption=scene.kind=="workshop" and ("РЕГИОН "..scene.region.." · СХЕМА РАБОТЫ")
                    or "ПОСТАВКА · СХЕМА ПО ТЕКУЩЕЙ МЕСТНОСТИ"
                ui.text(self,dx,floor+16,caption,.41,C.muted)
            end
        end
    else
        ui.text(self,dx,top-25,"Запись о личной работе",.68,C.selected)
        ui.wrap(self,dx,top-64,dw-49,"Подробности результата больше не подтверждаются.",.57,C.muted)
    end
    if linked then
        local link=before_first and "ДВА ЭТАПА ОДНОГО ПОРУЧЕНИЯ"
            or chain and ("УЧАСТНИКИ ЭТАПОВ: "..v.person.name.." И "..origin_name)
            or ("ПОРУЧЕНИЕ ПЕРЕДАНО: "..v.person.name.." → "..origin_name)
        ui.text(self,cx,88,link,.49,C.accent)
        ui.button(self,cx,59,math.min(275,width*.58),34,"КО ВТОРОМУ ЭТАПУ · "..origin_year,"paid_pair_return",true)
        return
    elseif prev then
        ui.button(self,cx+width*.29,91,math.min(260,width*.40),30,"К ПЕРВОМУ ЭТАПУ · "..p.year,"paid_pair_previous",false)
    end
    local outcome=document and ui.outcome and ui.outcome(self.world,document.paid_fact)
    if outcome and outcome.entry.id~=self.history_event then
        ui.button(self,cx-width*.34,91,math.min(270,width*.31),30,
            outcome.label.." · "..outcome.entry.year,"deed_outcome_open",false)
    end
    if #rows>1 then ui.text(self,cx,88,state.index.." / "..#rows,.47,C.muted) end
    local bw=math.min(214,width*.31)
    if rows[state.index-1] then ui.button(self,cx-width*.34,59,bw,34,"◀ ПОЗЖЕ","figure_personal_newer",false) end
    if state.public and document and (not prev or before_first and state.public_finished) then
        local caption=state.public_finished and "ИТОГ ПОДТВЕРЖДЁН · ПОРУЧЕНИЕ ЗАВЕРШЕНО"
            or state.current_duty and "ЭТАП ЗАВЕРШЁН · ПОРУЧЕНИЕ ЕЩЁ ДЕЙСТВУЕТ" or "ОПЛАЧЕННЫЙ ЭТАП ПОДТВЕРЖДЁН"
        if before_first and width<720 then caption="ПОРУЧЕНИЕ ЗАВЕРШЕНО" end
        ui.text(self,before_first and cx-width*.20 or cx,91,caption,.47,C.accent)
    end
    if state.current_duty then
        ui.button(self,cx+bw*.56,59,bw,34,"К ОСТАВШЕЙСЯ РАБОТЕ","history_paid_duty",true)
    end
    ui.button(self,state.current_duty and cx-bw*.56 or cx,59,bw,34,state.public and "К ГЛАВЕ" or state.house and "К РОДУ" or "К ПЕРСОНАЖУ",
        state.public and "history_paid_back" or state.house and "figure_house_receipt_back" or "figure_personal_back",not state.current_duty)
    if rows[state.index+1] then ui.button(self,cx+width*.34,59,bw,34,"РАНЬШЕ ▶","figure_personal_older",false) end
end
return M
