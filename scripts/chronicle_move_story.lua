-- An archive joins decisions and later results only by the two recorded towns.
-- Similar species, an available project and today's inhabitants are not proof.
local Founding=require "scripts.civic_founding"
local Arrival=require "scripts.civic_arrival"
local Project=require "scripts.chronicle_project_result"
local Geography=require "scripts.figure_settlement_story"
local Art=require "scripts.chronicle_art"
local M={}
local function ordinal(n) return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function kept(w,e)
    if type(e)~="table" or not ordinal(e.id) or not ordinal(e.year) or e.year>w.meta.year then return end
    local hit
    for _,x in ipairs(w.chronicle.entries) do
        if type(x)=="table" and (x.id==e.id or e.ref and x.ref==e.ref) then
            if hit or x~=e then return end
            hit=true
        end
    end
    return hit
end
local function movement(row)
    if row.kind=="civic_arrival" then return Arrival.read(row) end
    if row.kind=="settlement" then return Founding.read(row) end
end
local function same(a,b)
    return a.society_id==b.society_id and a.event.actor==b.event.actor and a.event.other==b.event.other
        and a.event.region==b.event.region and a.event.other_region==b.event.other_region
end
local function continuing(w,a,b,r)
    if not (a.id<b.id and a.year<b.year) then return end
    for _,x in ipairs(w.chronicle.entries) do
        if type(x)=="table" and ordinal(x.year) and x.year>=a.year and x.year<=b.year and x.source=="civilization" then
            local endpoint=x.region_id==r.event.region or x.region_id==r.event.other_region
            if x.kind=="abandoned" and endpoint or x.kind=="collapse" and x.society_id==r.society_id
                or x.kind=="fragmentation" and endpoint then return end
        end
    end
    return true
end
local function arrivals(w,e,r)
    local prior,next,ids,refs=nil,nil,{},{}
    for _,x in ipairs(w.chronicle.entries) do
        local p=type(x)=="table" and Arrival.read(x)
        if p and same(r,p) then
            if ids[x.id] or refs[p.id] or x~=e and x.year==e.year then return end
            ids[x.id],refs[p.id]=true,true
            if x.year<e.year then
                if prior and prior.year==x.year then return end
                if not prior or prior.year<x.year then prior=x end
            elseif x.year>e.year then
                if next and next.year==x.year then return end
                if not next or next.year>x.year then next=x end
            end
        end
    end
    prior=prior and kept(w,prior) and continuing(w,prior,e,r) and prior or nil
    next=next and kept(w,next) and continuing(w,e,next,r) and next or nil
    return prior,next
end
local function lesson_pair(w,e,anchor,r,result)
    local d=e.data
    if not (kept(w,e) and result and result.preparation and result.recipient==r.event.other_region
        and d.town==r.event.actor and d.other==r.event.other and d.actor==r.society_id and d.partner==r.society_id
        and e.region_id==r.event.region and e.society_id==r.society_id and d.destination==r.event.other_region
        and kept(w,result.preparation) and anchor.id<result.preparation.id and anchor.year<result.preparation.year
        and continuing(w,anchor,e,r)) then return end
    return e
end
local function later_lesson(w,e,r)
    local hit
    for _,l in ipairs(w.chronicle.entries) do
        if type(l)=="table" and l.kind=="strategic_finished" and type(l.data)=="table"
            and l.data.family=="outreach_lesson" and l.data.other==r.event.other and l.data.town==r.event.actor then
            local summary=Project.read(l,w.chronicle.entries)
            if lesson_pair(w,l,e,r,summary) then
                if hit then return end
                hit=l
            end
        end
    end
    return hit
end
local function earlier_founding(w,e,result)
    local hit
    for _,x in ipairs(w.chronicle.entries) do
        local r=type(x)=="table" and x.kind=="settlement" and Founding.read(x)
        if r and r.event.other==e.data.other and r.event.actor==e.data.town and kept(w,x)
            and lesson_pair(w,e,x,r,result) then
            if hit then return end
            hit=x
        end
    end
    return hit
end

function M.read(w,e,result)
    if not (w and type(w.meta)=="table" and ordinal(w.meta.year) and w.chronicle
        and type(w.chronicle.entries)=="table" and type(e)=="table") then return end
    if e.kind~="civic_arrival" and e.kind~="settlement"
        and (e.kind~="strategic_finished" or not result or type(e.data)~="table" or e.data.family~="outreach_lesson") then return end
    if not kept(w,e) then return end
    if e.kind=="strategic_finished" then
        local anchor=earlier_founding(w,e,result)
        if anchor then
            return {origin=anchor,body="Посёлок основали переселенцы из того же места, откуда теперь пришли знания. На этот урок выделили материалы оба поселения."}
        end
        return
    end
    local r=movement(e)
    if not r then return end
    local x=r.event
    local out={kind=x.action,from=x.region,to=x.other_region,town=x.other}
    if x.action=="receive" then
        local prior,next=arrivals(w,e,r)
        out.prior,out.next=prior,next
        out.title=prior and "Снова приняли переселенцев" or "Пришли в обжитое место"
        out.body=prior
            and "Этот посёлок уже принимал жителей из того же места. Теперь пришла ещё одна группа. Людей стало больше, а запас еды от самого приёма не изменился."
            or "Еды в прежнем посёлке не хватало. Часть жителей ушла не на пустое место: их приняли в уже обжитом посёлке. От самого приёма запас пищи там не вырос."
    elseif x.action=="resettle" then
        out.title="Посёлок с нуля"
        out.body=x.provisions==0 and "В старом посёлке не хватало еды. Те, кто ушёл, основали новый посёлок без запаса пищи. Материалы на переселение выделили из старого запаса."
            or "В старом посёлке не хватало еды. Часть жителей унесла с собой долю припасов и на новом месте основала посёлок."
        out.next=later_lesson(w,e,r)
    elseif x.action=="expand" then
        -- Preserve the existing prose and art for ordinary expansion. This
        -- branch only adds the confirmed later work, if the archive has it.
        out.next=later_lesson(w,e,r)
        if not out.next then return end
    else return end
    return out
end

function M.draw(self,d,x,y,w,h,observation,ui)
    if not (d and (d.kind=="receive" or d.kind=="resettle") and observation) then return end
    local p=Geography.place(self.world,d.to)
    if not (p and Art.habitat_region(self.world,p.region)) then return end
    for _,s in ipairs(self.world.civilization.settlements or {}) do
        if s.id==d.town and s.region_id~=d.to then return end
    end
    local c,top=ui.colors,y+h*.5
    local plate=h-108
    ui.box(self,x,y,w,h,c.panel_alt)
    ui.text(self,x,top-12,d.kind=="receive" and "МЕСТО ПРИЁМА" or "МЕСТО НОВОГО ПОСЁЛКА",.53,c.accent)
    Art.habitat(self,p.region,x,top-24-plate*.5,w-10,plate,
        {box=ui.box,text=ui.text,colors=c,panorama=true,civic=true,local_climate=true},false)
    ui.text(self,x,top-plate-34,("%s · РЕГИОН %d"):format(p.label,p.region.id),.45,c.text)
    ui.text(self,x,top-plate-49,observation.metric.." · ИЗ РЕГИОНА "..d.from,.45,c.accent)
    ui.text(self,x,top-plate-64,observation.note,.42,c.text)
    ui.text(self,x,top-plate-83,"ТЕКУЩАЯ СРЕДА · НЕ СНИМОК ПЕРЕСЕЛЕНИЯ",.40,c.muted)
    return true
end
return M
