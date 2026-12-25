-- The list is an index, not a second portrait or a family graph. The original
-- full-width targets and their archive indices remain the source of navigation.
local Reader=require "scripts.figures_reader"
local M={}
function M.draw(self,line,index,first,last,year,x,heading,w,compact,linked,ui)
    local c=ui.colors
    local stride=compact and 35 or 49
    local h=compact and 32 or 42
    local left=x-w*.46
    for i=first,last do
        local p=line.people[i]
        local cy=heading-83-(i-first)*stride
        local active=i==index
        if active then
            ui.box(self,x,cy,w,h,c.panel_alt)
            ui.box(self,x-w*.5+1.5,cy,3,h,c.selected)
        end
        local who=ui.text(self,left,cy+(compact and 6 or 8),p.name,compact and .65 or .73,active and c.selected or c.text)
        gui.set_pivot(who,gui.PIVOT_W)
        -- A founder first recorded in adulthood has no inferred birth year.
        -- End of observation is not the person's death. Fuller details (e.g.
        -- maturity and last confirmed sighting) still belong in the biography.
        local facts=Reader.life_labels({line=line,person=p},year,true)
        if #facts>0 then
            local dates=ui.text(self,left,cy-(compact and 8 or 10),table.concat(facts,"   ·   "),compact and .50 or .54,c.muted)
            gui.set_pivot(dates,gui.PIVOT_W)
        end
        if not linked then
            local hit=ui.box(self,x,cy,w,h,vmath.vector4(0,0,0,0))
            self.buttons[#self.buttons+1]={node=hit,action="figure_member_"..i}
        end
    end
end
return M
