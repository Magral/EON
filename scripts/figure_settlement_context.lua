-- «Дела поселения» is read-only context, not a resident's biography.
local Activities=require "scripts.figure_activities_view"
local Art=require "scripts.chronicle_art"
local Story=require "scripts.figure_settlement_story"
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
    local activities=Activities.read(w,line,true)
    for _,row in ipairs(activities.settlement) do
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
    cache={world=w,line=line,sequence=h.sequence,year=year,season=season,records=records,personal=activities.personal}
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

-- Large live-generated plates by archive coordinates, not photographs of
-- the recorded year. The record's participant ordering drives the arrow.
local function landscapes(self,ui,story,x,y,w,h)
    local C=ui.colors
    local count=#story.places
    if count==0 then
        Art.record(self,{},"unconfirmed_habitat",x,y,w,h,ui)
        return
    end
    local column=count==1 and w or (w-15)*.5
    local art={box=ui.box,text=ui.text,colors=C,panorama=true,civic=true}
    for i,place in ipairs(story.places) do
        local px=count==1 and x or x+(i==1 and -1 or 1)*(column+15)*.5
        ui.box(self,px,y,column,h,C.border)
        ui.box(self,px,y,column-4,h-4,C.panel)
        Art.habitat(self,place.region,px,y+8,column-6,h-72,art,false)
        ui.text(self,px,y+h*.5-17,place.role,.47,C.accent)
        ui.text(self,px,y-h*.5+35,place.label,.61,C.text)
        ui.text(self,px,y-h*.5+15,place.index,.40,C.muted)
    end
    if count==2 and story.direction then
        ui.box(self,x,y+8,29,30,C.panel)
        ui.text(self,x,y+8,"→",.78,C.selected)
    end
end

function M.draw(self,v,g,state,rows,ui)
    local C=ui.colors
    local cx,y=g.width*.5,g.height-78
    local width=math.min(1120,g.width-2*g.margin)
    local row=rows[state.index]
    local site=v.line.founding.region_id
    local story=Story.read(self.world,row,site) or {title=row.title,did="Подробности результата не подтверждены.",places={}}
    local h=math.min(292,y-135)
    local cy=y-60-h*.5
    local left=cx-width*.5
    local image_w=math.floor(width*.545)
    local body_w=width-image_w-18
    local image_x=left+image_w*.5
    local text_x=left+image_w+18+body_w*.5
    ui.text(self,cx,y,"ДЕЛА ПОСЕЛЕНИЯ",.80,C.selected)
    ui.text(self,cx,y-24,labels[row.group].."  ·  "..row.year.."-Й ГОД  ·  ЗАПИСЬ ОБ ОБЩИНЕ",.53,C.accent)
    landscapes(self,ui,story,image_x,cy,image_w,h)
    if #story.places>0 then
        ui.text(self,image_x,cy-h*.5-13,"ИЛЛЮСТРАЦИЯ МЕСТНОСТИ  ·  НЕ ВИД ТОГО ГОДА",.39,C.muted)
    end
    ui.box(self,text_x,cy,body_w,h,C.border)
    ui.box(self,text_x,cy,body_w-3,h-3,C.panel)
    local top=cy+h*.5
    ui.text(self,text_x,top-29,story.title,.81,C.selected)
    ui.box(self,text_x,top-47,body_w-34,1,C.border)
    local gap=h<255 and 55 or 65
    ui.text(self,text_x,top-67,"ЧТО СДЕЛАЛИ",.48,C.accent)
    ui.wrap(self,text_x,top-80,body_w-37,story.did,.58,C.text)
    if story.effect then
        ui.text(self,text_x,top-67-gap,"ЧТО ИЗМЕНИЛОСЬ",.48,C.accent)
        ui.wrap(self,text_x,top-80-gap,body_w-37,story.effect,.58,C.text)
    end
    if story.source then
        ui.box(self,text_x,cy-h*.5+49,body_w-34,1,C.border)
        ui.wrap(self,text_x,cy-h*.5+39,body_w-35,story.source,.46,C.muted)
    end
    ui.text(self,cx,88,state.index.." / "..#rows,.47,C.muted)
    local w=math.min(214,width*.25)
    if rows[state.index-1] then ui.button(self,cx-width*.34,59,w,34,"◀ ПОЗЖЕ","figure_context_newer",false) end
    ui.button(self,cx,59,w,34,"К РОДУ","figure_context_back",true)
    if rows[state.index+1] then ui.button(self,cx+width*.34,59,w,34,"РАНЬШЕ ▶","figure_context_older",false) end
end
return M
