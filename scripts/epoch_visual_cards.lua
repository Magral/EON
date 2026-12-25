-- Read-only era cards. A saved stage name is not evidence of its buildings,
-- equipment or discoveries. Only a documented founding can lend the first
-- card its existing representative body; all other illustrations are signs.
local Art=require "scripts.chronicle_art"
local Figures=require "scripts.figures_reader"
local Portrait=require "hybrid.figure_portrait"
local Origin=require "scripts.society_origin"
local M={}
local atlases={burrow_upright="story_fauna",filter_a_risen="figure_filter_risen",
    filter_branch_upright="figure_filter_risen",filter_b_swimming="figure_swimming",
    grazer_upright="figure_grazer_upright",grazer_hump="figure_grazer_hump"}
local function positive(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function once(rows,match)
    local found
    for _,q in ipairs(rows or {})do if type(q)=="table" and match(q) then
        if found then return end;found=q
    end end
    return found
end
function M.founding(w,v)
    if not (v and positive(v.origin_year) and v.origin_year<=w.meta.year) then return end
    local e=once(w.chronicle.entries,function(q)return q.source=="civilization" and q.kind=="founding"
        and q.society_id==v.id and q.year==v.origin_year and not q.predecessor_id end)
    local origin=e and Origin.read(e)
    if not (origin and origin.species_id==v.species_id and origin.society_id==v.id) then return end
    local line,person,body=Figures.founding_portrait(w,e.id)
    if not (line and person and body and line.society_id==v.id and line.species_id==v.species_id and atlases[body]) then return end
    local image,ratio=Portrait.founding_population_body(line)
    if image~=body or type(ratio)~="number" or ratio<=0 then return end
    return {event=e,origin=origin,body=body,atlas=atlases[body],ratio=ratio}
end
local function founding_cached(self,v)
    local w=self.world
    local registry=w.civilization.figures
    local c=self.epoch_visual_founding
    if c and c.world==w and c.society==v and c.year==w.meta.year and c.sequence==w.chronicle.sequence
        and c.kin_sequence==(registry and registry.sequence) then return c.body end
    local body=M.founding(w,v)
    self.epoch_visual_founding={world=w,society=v,year=w.meta.year,sequence=w.chronicle.sequence,
        kin_sequence=registry and registry.sequence,body=body}
    return body
end
function M.year(t,era,index,w)
    if index==1 or index>t.era+1 then return end
    local r=once(t.history,function(q)return q.era==index-1 end)
    if r and r.name==era.name and positive(r.year) and r.year<=w.meta.year then return r.year end
end
local function glyphs(s)local n=0;for _ in s:gmatch("[^\128-\191]")do n=n+1 end;return n end
local function fit(ui,s,x,y,w,text,scale,tint)
    return ui.text(s,x,y,text,math.min(scale,(w-5)/math.max(1,glyphs(text)*14.10)),tint)
end
function M.rail(self,v,t,eras,g,ui)
    local c=ui.colors
    local body=founding_cached(self,v)
    local gap=7
    local width=(g.width-2*g.margin-gap*(#eras-1))/#eras
    for index,era in ipairs(eras)do
        local x=g.margin+(index-.5)*width+(index-1)*gap
        local past=index<t.era+1;local current=index==t.era+1;local next_stage=index==t.era+2
        local tint=current and c.selected or (past and c.accent or (next_stage and c.migration or c.muted))
        ui.box(self,x,85,width,118,current and c.selected or c.border)
        ui.box(self,x,85,width-2,116,current and c.accent_dark or c.panel_alt)
        local actual=index==1 and body
        local art_y,art_h=105,74
        local label
        if actual then
            -- The exact recorded founding biome, not a reconstruction of a
            -- later epoch. Reuse its saved species body, not a new portrait.
            Art.draw(self,actual.event,actual.origin.biome,x,art_y,width-4,art_h,nil,ui)
            local hh=art_h-14;local ww=math.min(width-20,hh*actual.ratio);hh=ww/actual.ratio
            local n=ui.box(self,x,art_y+3,ww,hh,vmath.vector4(.94,.97,.98,1))
            gui.set_texture(n,actual.atlas);gui.play_flipbook(n,actual.body)
            label="ОБЛИК · "..actual.origin.year.." Г. · ИЛЛ."
        else
            Art.epoch_topic(self,era.id,x,art_y,width-4,art_h,ui,past or current)
            local year=M.year(t,era,index,self.world)
            label=year and ("ЗНАК · "..year.." Г.") or "УСЛОВНЫЙ ЗНАК"
        end
        ui.box(self,x-width*.5+14,134,20,16,c.panel)
        ui.text(self,x-width*.5+14,134,tostring(index),.43,tint)
        ui.box(self,x,75,width-6,14,vmath.vector4(.025,.055,.085,.91))
        fit(ui,self,x,75,width-12,label,.34,c.text)
        fit(ui,self,x,53,width-10,era.name,.48,current and c.text or c.muted)
        ui.text(self,x,36,current and "СЕЙЧАС" or (past and "РАНЬШЕ" or (next_stage and "СЛЕДУЮЩАЯ" or "ВПЕРЕДИ")),.39,tint)
    end
end

local field_marks={energy="scientific",engineering="industrial",biology="biosphere",information="information"}
-- An artistic symbol of an actual current research topic, not a local
-- invention, historical scene or evidence of particular equipment.
local Readiness=require "scripts.research_readiness"
function M.energy_research(world,society,info,focus)
    local science=society and society.science
    if not (world and society and not society.extinct and type(society.population)=="number" and society.population>0
        and science and science.focus=="energy" and info and info.focus=="energy"
        and focus and focus.id=="energy" and not focus.year
        and science.discoveries and not science.discoveries.energy
        and Readiness.measured_grid(society)) then return false end
    for _,town in ipairs(world.civilization.settlements or {}) do
        local q=town.science
        local region=world.planet.map.regions[town.region_id]
        if town.civilization_id==society.id and town.population>0
            and region and region.id==town.region_id and q and q.institute==2
            and q.focus=="energy" and Readiness.institution("energy",q,true) then
            return true
        end
    end
    return false
end

local function energy_card(self,field,cx,cy,width,height,ui)
    local c=ui.colors
    local left=cx-width*.5
    local upper=cy+height*.5-8
    local lower=cy-height*.5+8
    ui.box(self,cx,upper,width-6,14,vmath.vector4(.025,.055,.085,.88))
    fit(ui,self,cx,upper,width-12,"ПРИОРИТЕТ ОБЩЕСТВА",.36,c.selected)
    local art_w=width*.56-9
    local art_h=math.min(height-35,art_w/1.5165876777251184)
    art_w=art_h*1.5165876777251184
    local art=ui.box(self,left+width*.28,cy,art_w,art_h,vmath.vector4(1,1,1,1))
    gui.set_texture(art,"neutral_science_bench")
    gui.play_flipbook(art,"neutral_measurement_bench")
    local text_w=width*.44-10
    local tx=left+width*.78
    fit(ui,self,tx,cy+11,text_w,field.name,.54,c.text)
    fit(ui,self,tx,cy-11,text_w,"Готовность · "..string.format("%.0f",field.progress*100).."%",.44,c.muted)
    ui.box(self,cx,lower,width-6,14,vmath.vector4(.025,.055,.085,.88))
    fit(ui,self,cx,lower,width-12,"УСЛОВНЫЙ ОБРАЗ ИССЛЕДОВАНИЯ",.34,c.muted)
end

function M.science(self,info,focus,x,w,top,bottom,ui,society)
    local c=ui.colors
    local gap=7
    local width=(w-20-gap)/2
    local height=(top-39-(bottom+87)-gap)/2
    local left=x-(width+gap)*.5
    local ordered={}
    if focus then ordered[1]=focus end
    for _,field in ipairs(info.fields)do if field~=focus then ordered[#ordered+1]=field end end
    local energy=M.energy_research(self.world,society,info,focus)
    for i,field in ipairs(ordered)do
        local col=(i-1)%2; local row=math.floor((i-1)/2)
        local cx=left+col*(width+gap);local cy=top-39-height*.5-row*(height+gap)
        local lead=focus and field==focus
        ui.box(self,cx,cy,width,height,lead and c.selected or c.border)
        ui.box(self,cx,cy,width-2,height-2,c.panel_alt)
        if energy and lead and width>=180 and height>=96 then
            energy_card(self,field,cx,cy,width,height,ui)
        else
            local art_h=height*.53;local art_top=cy+height*.5-2
            Art.epoch_topic(self,field_marks[field.id] or "science_unlocated",cx,art_top-art_h*.5,width-4,art_h,ui,field.year~=nil or lead,true)
            ui.box(self,cx,art_top-7,width-6,14,vmath.vector4(.025,.055,.085,.88))
            fit(ui,self,cx,art_top-7,width-12,lead and "ПРИОРИТЕТ ОБЩЕСТВА" or "УСЛОВНЫЙ ЗНАК",.36,lead and c.selected or c.muted)
            fit(ui,self,cx,cy-12,width-9,field.name,.54,c.text)
            if field.year then
                fit(ui,self,cx,cy-29,width-9,field.discovery,.39,c.selected)
                ui.text(self,cx,cy-43,"ГОД "..field.year,.35,c.text)
            else
                fit(ui,self,cx,cy-32,width-9,"Готовность · "..string.format("%.0f",field.progress*100).."%",.44,c.muted)
            end
        end
    end
end
return M
