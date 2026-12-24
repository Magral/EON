-- Two or three genuine, dated outfits of the very same portrait.
-- This screen never advances time, changes a figure or opens an old chapter.
local Epoch=require "scripts.figure_epoch_style"
local Portrait=require "hybrid.figure_portrait"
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
    local genealogy=w.civilization and w.civilization.figures
    local kin_rev=genealogy and genealogy.sequence
    local c=self.figure_epoch_gallery_cache
    if c and c.world==w and c.slot==self.world_index and c.line==v.line and c.person==v.person
        and c.year==y and c.season==z and c.sequence==rev and c.kin_sequence==kin_rev then return c.rows end
    local rows,raw={},Epoch.history(w,v.line,v.person)
    local body=Portrait.reconstructed_body(v.line,v.person)
    if (body=="filter_a_risen" or body=="filter_branch_upright" or body=="filter_b_swimming" or body=="plant_mobile_frond" or body=="fern_branch_walker" or body=="grazer_upright" or body=="grazer_hump") and type(raw)=="table" and #raw<=3 then
        -- A proven technology is not evidence that its gear fits this body.
        -- Retain this body's two authored pages without adding an empty
        -- comparison for no-longer-fitted older clothing.
        local dressed={}
        for _,r in ipairs(raw) do
            if type(r)=="table" and Portrait.civic_image(v.line,v.person,r.outfit) then
                dressed[#dressed+1]=r
            end
        end
        raw=dressed
    end
    if type(raw)=="table" and #raw<=3 then
        local last,seen=nil,{}
        local first,second=raw[1],raw[2]
        local paired=type(first)=="table" and type(second)=="table"
            and Portrait.comparison_pair(v.line,v.person,first.outfit,second.outfit)
        for _,r in ipairs(raw) do
            local outfit=type(r)=="table" and r.outfit
            local stamp=type(r)=="table" and r.when
            if type(outfit)~="table" or type(stamp)~="table" or not positive(r.year) or r.year>y
                or stamp.year~=r.year or outfit.year~=r.year
                or not positive(outfit.form) or not positive(outfit.kit) or type(outfit.style)~="string" or outfit.style==""
                or not (positive(r.event_id) and stamp.id==r.event_id and r.kin_id==nil
                    or paired and r==first and positive(r.kin_id) and stamp.kin_id==r.kin_id
                        and r.event_id==nil and stamp.id==nil and r.is_current==false and stamp.live==nil
                    or r.is_current==true and r.event_id==nil and r.kin_id==nil
                        and stamp.live==true and r.year==y) then
                rows={};break
            end
            if last and (r.year<last.year or r.year==last.year
                    and (not positive(last.event_id) or positive(r.event_id) and r.event_id<=last.event_id)) then
                rows={};break
            end
            local visual=Portrait.comparison_key(v.line,v.person,outfit,paired and #rows<2)
            if seen[visual] then rows={};break end
            seen[visual]=true
            rows[#rows+1],last=r,r
        end
    end
    if #rows<2 then rows=EMPTY end
    self.figure_epoch_gallery_cache={world=w,slot=self.world_index,line=v.line,person=v.person,
        year=y,season=z,sequence=rev,kin_sequence=kin_rev,rows=rows}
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
    local body=Portrait.reconstructed_body(v.line,v.person)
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
        local fit
        if (i<=2 and rows[2] and Portrait.comparison_pair(v.line,v.person,rows[1].outfit,rows[2].outfit))
            or body=="grazer_hump" and Portrait.civic_image(v.line,v.person,r.outfit)=="citizen_grazer_hump_metal"
            or body=="grazer_upright" and Portrait.civic_image(v.line,v.person,r.outfit)=="citizen_grazer_upright_city"
            or body=="plant_mobile_frond" and (Portrait.civic_image(v.line,v.person,r.outfit)=="citizen_mobile_frond_metal"
                or Portrait.civic_image(v.line,v.person,r.outfit)=="citizen_mobile_frond_city") then
            fit={w=card-24,h=h-93,citizen=true,nornik_focus=body=="burrow_upright" and "grasp"}
        end
        if rows[1].kin_id then
            ui.text(self,x,top-66,r.kin_id and "ЗАПИСЬ РОДА" or "ЗАПИСЬ ОБЩЕСТВА",.43,c.accent)
        end
        local portrait=ui.portrait(v.line,v.person,x,low+(h-74)*.5,d,r.outfit,fit)
        if portrait then self.nodes[#self.nodes+1]=portrait end
    end
    ui.text(self,cx,94,(body=="burrow_upright" or body=="filter_a_risen" or body=="filter_branch_upright" or body=="filter_b_swimming" or body=="plant_mobile_frond" or body=="fern_branch_walker" or body=="grazer_upright" or body=="grazer_hump") and "ОСНАСТКА ОБЩЕСТВА · РЕКОНСТРУКЦИЯ, НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"
        or "ТОТ ЖЕ ПОРТРЕТ · ОСНАСТКА РЕКОНСТРУИРОВАНА ПО ТЕХНОЛОГИЯМ",.46,c.muted)
    ui.button(self,cx,56,228,37,"К ПЕРСОНАЖУ","figure_epoch_gallery_back",true)
end

return M
