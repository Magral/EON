-- Two or three genuine, dated outfits of the very same portrait.
-- This screen never advances time, changes a figure or opens an old chapter.
local Epoch=require "scripts.figure_epoch_style"
local M={}
local EMPTY={}
local function positive(n) return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function eligible(self,v)
    return v and v.person and v.line and v.person.portrait and not (self.figure_origin or self.figure_actor_event
        or self.figure_tree or self.figure_episode or self.figure_context or self.figure_personal_duties)
end

function M.rows(self,v)
    if not eligible(self,v) or type(Epoch.history)~="function" then return EMPTY end
    local w=self.world
    local y,z=w.meta.year,w.planet.climate.season_index
    local rev=w.chronicle.sequence
    local c=self.figure_epoch_gallery_cache
    if c and c.world==w and c.slot==self.world_index and c.line==v.line and c.person==v.person
        and c.year==y and c.season==z and c.sequence==rev then return c.rows end
    local rows,raw={},Epoch.history(w,v.line,v.person)
    if type(raw)=="table" and #raw<=3 then
        local last,seen=nil,{}
        for _,r in ipairs(raw) do
            local outfit=type(r)=="table" and r.outfit
            local stamp=type(r)=="table" and r.when
            if type(outfit)~="table" or type(stamp)~="table" or not positive(r.year) or r.year>y
                or stamp.year~=r.year or outfit.year~=r.year
                or not positive(outfit.form) or not positive(outfit.kit) or type(outfit.style)~="string" or outfit.style==""
                or not (positive(r.event_id) and stamp.id==r.event_id or r.is_current==true and r.event_id==nil
                    and stamp.live==true and r.year==y) then
                rows={};break
            end
            if last and (r.year<last.year or r.year==last.year
                    and (not positive(last.event_id) or positive(r.event_id) and r.event_id<=last.event_id)) then
                rows={};break
            end
            local visual=outfit.form..":"..outfit.kit
            if seen[visual] then rows={};break end
            seen[visual]=true
            rows[#rows+1],last=r,r
        end
    end
    if #rows<2 then rows=EMPTY end
    self.figure_epoch_gallery_cache={world=w,slot=self.world_index,line=v.line,person=v.person,
        year=y,season=z,sequence=rev,rows=rows}
    return rows
end

function M.active(self,v)
    local s=self.figure_epoch_gallery
    if s and eligible(self,v) and s.world==self.world and s.slot==self.world_index
        and s.line==v.line and s.person==v.person.id then
        local rows=M.rows(self,v)
        if rows[2] then return rows end
    end
end

function M.action(self,v,action)
    if action=="figure_epoch_gallery_back" then
        local active=M.active(self,v)
        self.figure_epoch_gallery=nil
        return not not active
    end
    if action=="figure_epoch_gallery_open" and not self.figure_epoch_gallery and M.rows(self,v)[2] then
        self.figure_epoch_gallery={world=self.world,slot=self.world_index,line=v.line,person=v.person.id}
        return true
    end
    return false
end

function M.draw(self,v,g,rows,ui)
    local c=ui.colors
    local cx,y=g.width*.5,g.height-78
    local width=math.min(1080,g.width-2*g.margin)
    local gap=18
    local card=(width-gap*(#rows-1))/#rows
    local top=y-52
    local h=math.min(300,y-142)
    local low=top-h
    local cy=top-h*.5
    ui.text(self,cx,y,"ОБЛИК ПО ЭПОХАМ",.82,c.selected)
    ui.text(self,cx,y-24,v.person.name.."  ·  РОД «"..v.line.name.."»",.58,c.accent)
    for i,r in ipairs(rows) do
        local x=cx-width*.5+card*.5+(i-1)*(card+gap)
        ui.box(self,x,cy,card,h,c.border)
        ui.box(self,x,cy,card-3,h-3,c.panel)
        ui.text(self,x,top-23,("ГОД %d"):format(r.year),.72,c.selected)
        ui.wrap(self,x,top-47,card-31,r.outfit.style,.58,c.text)
        ui.box(self,x,top-79,card-35,1,c.border)
        local d=math.min(234,card-30,h-86)
        -- Keep the same physical frame on either side of the verified change.
        -- Do not grant the new close-up to a different body or a lone look.
        local b=v.line.portrait_base
        local fit
        local c=require "scripts.civic_technology_rules"
        local paired=b and not b.kind and not b.parts and rows[2] and (
            b.f=="plant" and rows[1].outfit.kit==1 and rows[2].outfit.kit==2 and rows[2].outfit.style==c.list[2].name
            or b.f=="grazer_a" and rows[1].outfit.kit==1 and rows[1].outfit.style==c.list[1].name
                and rows[2].outfit.kit==2 and rows[2].outfit.style==c.subsistence.pastoral.technology
            or b.f=="filter_b" and rows[1].outfit.kit==2 and rows[1].outfit.style==c.subsistence.aquatic.technology
                and rows[2].outfit.kit==3 and rows[2].outfit.style==c.list[3].name)
        if paired and i<=2 and require("hybrid.figure_portrait").civic_frame(v.line,v.person,rows[1].outfit)
            and require("hybrid.figure_portrait").civic_frame(v.line,v.person,rows[2].outfit) then
            fit={w=card-24,h=h-93,citizen=true}
        end
        local portrait=ui.portrait(v.line,v.person,x,low+(h-74)*.5,d,r.outfit,fit)
        if portrait then self.nodes[#self.nodes+1]=portrait end
    end
    ui.text(self,cx,94,"ТОТ ЖЕ ПОРТРЕТ · ОСНАСТКА РЕКОНСТРУИРОВАНА ПО ТЕХНОЛОГИЯМ",.46,c.muted)
    ui.button(self,cx,56,228,37,"К ПЕРСОНАЖУ","figure_epoch_gallery_back",true)
end

return M
