-- «Дела поселения» is read-only context, not a resident's biography.
local Activities=require "scripts.figure_activities_view"
local M={}
local labels={craft="МАСТЕРСКАЯ",supplies="ПОСТАВКИ",treaties="ДОГОВОРЫ",community_aid="ПОМОЩЬ ОБЩИНЕ"}

function M.snapshot(self,line)
    local w=self.world
    local h=w.chronicle
    local year,season=w.meta.year,w.planet.climate.season_index
    local cache=self.figure_context_cache
    if cache and cache.world==w and cache.line==line and cache.sequence==h.sequence
        and cache.year==year and cache.season==season then return cache end
    local records={}
    for _,row in ipairs(Activities.read(w,line,true).settlement) do
        if row.scope=="settlement" and row.status=="completed" and labels[row.group] and not row.holder_id then
            records[#records+1]=row
        end
    end
    table.sort(records,function(a,b)
        if a.year~=b.year then return a.year>b.year end
        local x,y=a.chapter_id or 0,b.chapter_id or 0
        if x~=y then return x>y end
        return a.id<b.id
    end)
    cache={world=w,line=line,sequence=h.sequence,year=year,season=season,records=records}
    self.figure_context_cache=cache
    return cache
end

function M.active(self,v)
    local state=self.figure_context
    if state and state.world==self.world and state.slot==self.world_index
        and state.line==v.line and state.person==v.person.id then
        local records=M.snapshot(self,v.line).records
        return records[state.index] and state,records
    end
end

function M.action(self,v,action)
    if action=="figure_context_open" then
        if self.figure_context or self.figure_actor_event or self.figure_tree or self.figure_episode
            or not M.snapshot(self,v.line).records[1] then return false end
        self.figure_context={world=self.world,slot=self.world_index,line=v.line,person=v.person.id,index=1}
        return true
    end
    local state,records=M.active(self,v)
    if action=="figure_context_back" then self.figure_context=nil;return not not state end
    if not state then return false end
    local offset=action=="figure_context_older" and 1 or action=="figure_context_newer" and -1
    if offset and records[state.index+offset] then state.index=state.index+offset;return true end
    return false
end

function M.draw(self,v,g,state,rows,ui)
    local C=ui.colors
    local cx,y=g.width*.5,g.height-78
    local width=math.min(850,g.width-2*g.margin)
    local row=rows[state.index]
    local site=v.line.founding.region_id
    ui.text(self,cx,y,"ДЕЛА ПОСЕЛЕНИЯ",.79,C.selected)
    ui.text(self,cx,y-30,"РЕГИОН "..site.."  ·  ЗАПИСИ ОБ ОБЩИНЕ, НЕ О РОДЕ",.52,C.accent)
    ui.box(self,cx,y-182,width,238,C.border)
    ui.box(self,cx,y-182,width-3,235,C.panel)
    ui.text(self,cx,y-86,labels[row.group].."  ·  "..row.year.."-Й ГОД",.54,C.accent)
    if row.region_id~=site then
        ui.text(self,cx,y-109,"В ЗАПИСИ УЧАСТВУЮТ ДВА ПОСЕЛЕНИЯ",.48,C.muted)
    end
    ui.wrap(self,cx,y-136,width-54,row.title,.75,C.selected)
    ui.wrap(self,cx,y-181,width-72,row.body,.61,C.text)
    ui.text(self,cx,131,state.index.." / "..#rows,.52,C.muted)
    local w=math.min(210,width*.27)
    if rows[state.index-1] then ui.button(self,cx-width*.34,59,w,34,"◀ ПОЗЖЕ","figure_context_newer",false) end
    ui.button(self,cx,59,w,34,"К РОДУ","figure_context_back",true)
    if rows[state.index+1] then ui.button(self,cx+width*.34,59,w,34,"РАНЬШЕ ▶","figure_context_older",false) end
end
return M
