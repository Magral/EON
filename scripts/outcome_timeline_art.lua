-- Historical milestone plates read immutable awards and retained records.
-- A dated achievement alone does not identify a place or person.
local Chronicle=require "scripts.chronicle_art"
local Figures=require "scripts.figures_reader"
local Portrait=require "hybrid.figure_portrait"
local Fauna=require "hybrid.story_fauna"
local M={}
function M.highlight(milestones)
    if #milestones<=4 then return milestones end
    local indices,used={},{}
    local function include(i)
        if i and not used[i] and #indices<4 then indices[#indices+1]=i;used[i]=true end
    end
    include(1)
    for i,m in ipairs(milestones) do if m.id=="sapience" then include(i);break end end
    local last=#milestones
    -- Balance and pre-space can arrive in the same year. In overview
    -- choose balance; the full list retains both original records.
    for i=#milestones,1,-1 do
        if milestones[i].year~=milestones[#milestones].year then break end
        if milestones[i].id=="balance" then last=i;break end
    end
    include(last)
    for i=#milestones-1,2,-1 do
        local m=milestones[i]
        if m.year<milestones[last].year and (m.id=="clean" or m.id=="science" or m.id=="cities") then
            include(i);break
        end
    end
    for i=2,#milestones do include(i) end
    table.sort(indices)
    local result={}
    for _,i in ipairs(indices) do result[#result+1]=milestones[i] end
    return result
end
function M.full_list(achievements)
    local out={}
    for i,m in ipairs(achievements) do out[i]=m end
    table.sort(out,function(a,b)
        if a.year~=b.year then
            if not a.year then return false elseif not b.year then return true end
            return a.year<b.year
        end
        return a.id<b.id
    end)
    return out
end
local function positive(n) return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function unique(rows,field,id)
    local found
    for _,r in ipairs(rows or {}) do if r[field]==id then if found then return end;found=r end end
    return found
end
local function first_person(w,year)
    local c=w.civilization
    local society
    for _,s in ipairs(c.societies or {}) do
        if positive(s.origin_year) and s.origin_year<year then return end
        if s.origin_year==year then
            if society or s.predecessor_id then return end
            society=s
        end
    end
    if not society then return end
    local event
    for _,e in ipairs(w.chronicle.entries or {}) do
        if e.source=="civilization" and e.kind=="founding" and e.society_id==society.id then
            if event or e.year~=year then return end
            event=e
        end
    end
    if event then
        local line,person=Figures.founding_portrait(w,event.id)
        if line and person then return {line=line,person=person,chapter=event.id,basis="chapter"} end
        return
    end
    -- A durable family origin may survive evicted Chronicle and kin
    -- records. Missing internal register rows are NOT treated as evicted.
    local entries,seq=w.chronicle.entries,w.chronicle.sequence
    if not (type(entries)=="table" and #entries==384 and positive(seq)
        and entries[1].id==seq-383 and entries[#entries].id==seq and entries[1].year>year) then return end
    for i,e in ipairs(entries) do if e.id~=seq-384+i then return end end
    local h=c.figures
    local line=h and unique(h.lines,"society_id",society.id)
    local f=line and line.founding
    local p=line and line.people and line.people[1]
    if not (f and f.version==1 and positive(f.event_id) and positive(f.cohort)
        and f.year==year and line.origin_year==year and line.species_id==society.species_id
        and f.society_id==society.id and f.settlement_id==line.settlement_id
        and positive(f.region_id) and w.planet.map.regions[f.region_id]
        and p and p.id==line.id..".1" and p.lineage_id==line.id and p.species_id==line.species_id
        and p.id==f.person_id and not p.parent_id and Portrait.founding_likeness(line,p,year)) then return end
    local record
    for _,e in ipairs(h.events or {}) do
        if e.id==f.event_id or e.kind=="observed" and e.figure_id==p.id then
            if record or e.id~=f.event_id or e.kind~="observed" or e.figure_id~=p.id
                or e.year~=year or e.parent_id~=nil or e.lineage_id~=line.id
                or e.society_id~=line.society_id or e.settlement_id~=line.settlement_id
                or e.region_id~=f.region_id then return end
            record=e
        end
    end
    if not record then
        local ring=h.events
        if not (type(ring)=="table" and #ring==144 and positive(h.sequence)
            and ring[1].id==h.sequence-143 and ring[#ring].id==h.sequence and ring[1].id>f.event_id) then return end
        for i,e in ipairs(ring) do if e.id~=h.sequence-144+i then return end end
    end
    return {line=line,person=p,kin=f.event_id,basis=record and "register" or "durable_origin"}
end
function M.read(w,m)
    if not (m and positive(m.year) and m.year<=w.meta.year and w.planetary
        and w.planetary.achievements and w.planetary.achievements[m.id]==m.year) then return end
    if m.id=="sapience" then
        local fact=first_person(w,m.year)
        if fact then return {kind="person",fact=fact} end
    elseif m.id=="life" and m.year==1 then
        -- The award counts living types, not a local event. Illustrate two
        -- initial recorded shapes, never modern descendants at year one.
        local producer,consumer
        for _,s in ipairs(w.planet.biosphere.species or {}) do
            if s.origin_year==0 and not s.parent_species_id and type(s.founder_traits)=="table" then
                local root={id=s.id,lineage_id=s.id,role=s.role,traits=s.founder_traits,founder_traits=s.founder_traits}
                if Fauna.shape(root,w.meta.seed) then
                    if s.role=="producer" and not producer then producer=root
                    elseif s.role~="producer" and not consumer then consumer=root end
                end
            end
        end
        if producer and consumer then return {kind="initial",forms={producer,consumer}} end
    else return require("scripts.outcome_maturity_art").read(w,m)
    end
end
-- Neutral art studies are not historical landscapes. The source forms
-- remain separate, and no depth, climate or settlement is asserted.
local function backdrop(self,x,y,w,h,water,ui)
 if water then
    local n=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
    gui.set_material(n,"story_ocean_floor")
    gui.set(n,"floor_parameters",vmath.vector4(2.4,0,w/h,.5))
    gui.set(n,"floor_shape",vmath.vector4(.20,.04,.65,.92))
    gui.set(n,"surface_optics",vmath.vector4(1,0,0,0))
 else Chronicle.draw(self,{source="archived_equipment",region_id=0},"study",x,y,w,h,nil,ui) end
end
local function water_portrait(line,p)
 local f=Portrait.describe(line,p)
 return f and (f.body=="filter_a_risen" or f.body=="filter_b_swimming" or f.body=="filter_branch_upright")
end
function M.draw(self,m,x,y,w,h,ui)
    local proof=M.read(self.world,m)
    if proof and proof.kind=="initial" then
        ui.box(self,x,y,w,h,ui.colors.panel_alt)
        for i,s in ipairs(proof.forms) do
            if h>=110 then
                local _,_,_,swims=Fauna.shape(s,self.world.meta.seed)
                if w<200 then
                    local hh=(h-25)*.5;local yy=y+9+(1.5-i)*hh
                    backdrop(self,x,yy,w-4,hh-3,swims,ui)
                    ui.portrait(self,s,x,yy,(hh-5)/.92,nil,nil,{portrait=true,max_width=w-14})
                else
                    local xx=x+(i-1.5)*w*.48
                    backdrop(self,xx,y+8,w*.47,h-23,swims,ui)
                    ui.portrait(self,s,xx,y+8,(h-29)/.92,nil,nil,{portrait=true,max_width=w*.44})
                end
            else
                ui.portrait(self,s,x+(i-1.5)*w*.48,y+6,(h-20)/.92,nil,nil,{portrait=true,max_width=w*.44})
            end
        end
        ui.text(self,x,y-h*.5+7,"ИСХОДНЫЕ ФОРМЫ · РЕК.",.35,ui.colors.accent)
        return
    elseif proof and proof.kind=="person" then
        ui.box(self,x,y,w,h,ui.colors.panel_alt)
        local f=proof.fact
        local tall=h>=110
        if tall then backdrop(self,x,y+13,w-4,h-30,water_portrait(f.line,f.person),ui) end
        local node=Portrait.draw(f.line,f.person,x,y+(tall and 10 or 7),h-(tall and 33 or 14),nil,
            {w=w-8,h=h-(tall and 34 or 19)},m.year)
        if node then
            self.nodes[#self.nodes+1]=node
            if tall then ui.text(self,x,y-h*.5+20,f.person.name,.40,ui.colors.text) end
            ui.text(self,x,y-h*.5+7,"РЕКОНСТРУКЦИЯ · РОД",.35,ui.colors.accent)
            return
        end
    elseif proof and proof.kind=="balance_person" and h>=110 and w>=125 then
        local f=proof.fact
        ui.box(self,x,y,w,h,ui.colors.panel_alt)
        backdrop(self,x,y+13,w-4,h-30,water_portrait(f.line,f.person),ui)
        local n=Portrait.draw(f.line,f.person,x,y+10,h-33,nil,{w=w-8,h=h-34},m.year)
        if n then
            self.nodes[#self.nodes+1]=n
            ui.text(self,x,y-h*.5+20,f.person.name.." · РОД",.40,ui.colors.text)
            ui.text(self,x,y-h*.5+7,"СОВРЕМЕННИК · РЕК.",.34,ui.colors.muted)
            return
        end
    elseif proof and proof.kind=="clean_award" and h>=110 and w>=125 then
        ui.box(self,x,y,w,h,ui.colors.panel_alt)
        Chronicle.milestone(self,m.id,x,y+22,w-8,h-48,{box=ui.box})
        ui.text(self,x,y-h*.5+39,"ЧИСТАЯ ДОЛЯ ОТ 80%",.37,ui.colors.accent)
        ui.text(self,x,y-h*.5+23,"ПОКРЫТИЕ ОТ 90%",.37,ui.colors.text)
        ui.text(self,x,y-h*.5+7,"ПОРОГИ, НЕ ЗАМЕР",.34,ui.colors.muted)
        return
    end
    Chronicle.milestone(self,m.id,x,y,w,h,{box=ui.box})
    ui.text(self,x,y-h*.5+7,"УСЛОВНЫЙ ЗНАК",.34,ui.colors.muted)
end
return M
