-- A personal reader, never a project panel and never a view of communal work.
local Context=require "scripts.figure_settlement_context"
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
function M.draw(self,v,g,state,rows,ui)
    local C,row=ui.colors,rows[state.index]
    local cx,y=g.width*.5,g.height-78
    local width=math.min(878,g.width-2*g.margin)
    local h=math.min(219,y-130)
    local top=y-59
    ui.text(self,cx,y,"ЛИЧНЫЕ ДЕЛА",.82,C.selected)
    ui.text(self,cx,y-25,tostring(v.person.name).."  ·  РОД «"..v.line.name.."»",.59,C.accent)
    ui.box(self,cx,top-h*.5,width,h,C.border)
    ui.box(self,cx,top-h*.5,width-3,h-3,C.panel)
    ui.text(self,cx,top-23,labels[row.action].."  ·  "..row.year.."-Й ГОД  ·  РЕГИОН "..row.region_id,.54,C.accent)
    ui.text(self,cx,top-62,row.title,.80,C.selected)
    ui.wrap(self,cx,top-89,width-58,row.body,.61,C.text)
    ui.text(self,cx,88,state.index.." / "..#rows,.47,C.muted)
    local bw=math.min(214,width*.31)
    if rows[state.index-1] then ui.button(self,cx-width*.34,59,bw,34,"◀ ПОЗЖЕ","figure_personal_newer",false) end
    ui.button(self,cx,59,bw,34,"К ПЕРСОНАЖУ","figure_personal_back",true)
    if rows[state.index+1] then ui.button(self,cx+width*.34,59,bw,34,"РАНЬШЕ ▶","figure_personal_older",false) end
end
return M
