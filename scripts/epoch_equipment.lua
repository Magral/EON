-- A society's known equipment can illustrate its attained civic technology,
-- not the discovery itself and not an assumed personal occupation.
local Gallery=require "scripts.figure_epoch_gallery"
local Portrait=require "hybrid.figure_portrait"
local Readout=require "scripts.era_panel_readout"
local M={}
function M.find(w,society)
    local _,label=Readout.mastered(society)
    local registry=w.civilization.figures
    if not (label and registry) then return end
    local line
    for _,l in ipairs(registry.lines or {}) do
        if l.society_id==society.id then
            if line then return end
            line=l
        end
    end
    if not (line and line.species_id==society.species_id) then return end
    -- Bounded search, oldest records first; never scan all archived lives
    -- per redraw or pick a member of a different society to fill a card.
    for i=1,math.min(24,#line.people) do
        local p=line.people[i]
        local rows=Gallery.rows({world=w,world_index=1},{person=p,line=line})
        for j=2,#rows do
            local a,b=rows[j-1],rows[j]
            if b.outfit.style==label and type(p.adult_year)=="number"
                and p.adult_year<=a.year and a.year<b.year
                and Portrait.comparison_pair(line,p,a.outfit,b.outfit) then
                return {line=line,person=p,rows={a,b}}
            end
        end
    end
end
function M.cached(self,society)
    local w=self.world
    local registry=w.civilization.figures
    local _,label=Readout.mastered(society)
    local c=self.epoch_equipment
    if c and c.world==w and c.society==society and c.year==w.meta.year
        and c.sequence==w.chronicle.sequence and c.kin_sequence==(registry and registry.sequence)
        and c.label==label and c.season==w.planet.climate.season_index then return c.result end
    local result=M.find(w,society)
    self.epoch_equipment={world=w,society=society,year=w.meta.year,sequence=w.chronicle.sequence,
        kin_sequence=registry and registry.sequence,season=w.planet.climate.season_index,label=label,result=result}
    return result
end
function M.draw(self,proof,x,y,w,h,ui)
    local c,top=ui.colors,y+h*.5
    local card=(w-18)/2
    local compact=h<280
    ui.box(self,x,y,w,h,c.panel)
    ui.text(self,x,top-(compact and 34 or 39),"КАК МЕНЯЛАСЬ ОСНАСТКА",.57,c.selected)
    ui.text(self,x,top-(compact and 51 or 59),"ОБЛИК  ·  "..proof.person.name,.46,c.accent)
    for i,row in ipairs(proof.rows) do
        local cx=x+(i-1.5)*(card+6)
        local cy=top-(compact and 163 or 172)
        local pane_h=compact and 184 or 201
        ui.box(self,cx,cy,card,pane_h,c.border)
        ui.box(self,cx,cy,card-2,pane_h-2,c.panel_alt)
        ui.text(self,cx,top-(compact and 81 or 84),"ГОД "..row.year.."  ·  "..(row.kin_id and "РОД" or "ОБЩЕСТВО"),.47,i==2 and c.selected or c.text)
        local title=ui.text(self,cx,top-(compact and 100 or 109),row.outfit.style,.45,c.text)
        gui.set_line_break(title,true)
        gui.set_size(title,vmath.vector3((card-10)/(.45*1.3),35,0))
        local body=Portrait.reconstructed_body(proof.line,proof.person)
        local art=Portrait.draw(proof.line,proof.person,cx,top-(compact and 182 or 195),142,row.outfit,
            {w=card-9,h=142,citizen=true,nornik_focus=body=="burrow_upright" and "grasp"})
        if art then self.nodes[#self.nodes+1]=art end
    end
    ui.text(self,x,top-(compact and 262 or 286),"РЕКОНСТРУКЦИЯ ОСНАСТКИ ОБЩЕСТВА  ·  НЕ ЛИЧНЫЕ ДЕЙСТВИЯ",.34,c.muted)
end
return M
