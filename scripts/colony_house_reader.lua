-- Historical houses in distinct settlements; not candidates for duties of the
-- origin house. This reader changes camera/UI state only, never the world.
local EpochPanel=require "scripts.colony_epoch_panel"
local Kin=require "scripts.figure_kin_story"
local M={}
function M.lines(w)
    local c=w and w.civilization
    local q=c and c.figures and c.figures.colonies
    if c and c.colony_houses_version==1 and q and q.version==1 then return q.lines end
end
function M.available(w,origin)
    for _,l in ipairs(M.lines(w) or {}) do
        if l.society_id==origin.society_id and l.species_id==origin.species_id then return true end
    end
end
local function rows_for(w,origin)
    local result={}
    if origin then
        for _,l in ipairs(M.lines(w) or {}) do
            if l.society_id==origin.society_id and l.species_id==origin.species_id then result[#result+1]=l end
        end
    end
    return result
end
local function origin(self)
    if not (self.world and self.figure_line) then return end
    local lines=require("scripts.figures_reader").lines(self.world)
    return self.figure_line and lines[self.figure_line]
end
function M.action(self,a)
    local line=origin(self)
    if a=="colony_open" and self.view=="history" and not self.creator_modal and not self.figure_origin and not self.figure_actor_event
        and line and M.available(self.world,line) then
        self.colony_page={world=self.world,slot=self.world_index,origin=line,l=1,p=1};return true
    end
    local s=self.colony_page
    if not s then return end
    local rows=rows_for(self.world,line)
    if s.world~=self.world or s.slot~=self.world_index or self.view~="history" or s.origin~=line or not rows[s.l] then
        self.colony_page=nil;return
    end
    local v=rows[s.l];local year=self.world.meta.year
    if s.wardrobe then
        if a=="colony_epoch_back" then s.wardrobe=nil
        elseif a:sub(1,5)=="view_" then self.colony_page=nil;return end
        return true
    elseif a=="colony_epoch" and not s.tree then
        local p=v.people[s.p]
        if p and #EpochPanel.rows(self.world,s,v,p)>0 then s.wardrobe=true end
        return true
    end
    if a=="colony_tree" then
        local known=Kin.links(v,year);if known(s.p) then s.tree={line=v,focus=s.p} end
        return true
    elseif s.tree then
        local tree=require "scripts.figure_family_tree"
        if a=="figure_tree_back" then s.tree=nil
        elseif a=="figure_tree_story" then s.p=s.tree.focus;s.tree=nil
        elseif a=="figure_tree_previous" then tree.previous(s.tree,year)
        elseif a=="figure_focus_first" or a=="figure_focus_live" then
            local page=tree.page(s.tree,year)
            local target=page and page.shortcuts[a=="figure_focus_first" and "first" or "live"]
            if target then tree.choose(s.tree,year,target) end
        elseif a:sub(1,17)=="figure_tree_node_" then
            tree.choose(s.tree,year,tonumber(a:match("^figure_tree_node_(%d+)$")))
        elseif a:sub(1,5)=="view_" then self.colony_page=nil;return
        end
        return true
    end
    if a=="colony_origin" then self.colony_page=nil
    elseif a=="colony_next" then s.l=s.l%#rows+1;s.p=1
    elseif a=="colony_next_person" then s.p=s.p%#rows[s.l].people+1
    elseif a:sub(1,5)=="view_" then self.colony_page=nil;return
    else return end
    return true
end
-- A paid row attests one actor only. Retained Chronicle receipts are
-- authoritative; never invent an occupation for relatives or bystanders.
local function paid(self,line,p,i)
    local w=self.world;local seq=w.chronicle.sequence;local memo=self.colony_page.work
    if memo and memo.line==line and memo.person==p and memo.year==w.meta.year and memo.sequence==seq then return memo.row end
    memo={line=line,person=p,year=w.meta.year,sequence=seq};self.colony_page.work=memo
    local Local=require "scripts.colony_house_identity";local site=Local.site(w,line)
    if not(site and Local.members(line,w.meta.year)(i)==p) then return end
    local House=require "scripts.house_duties"
    for j=#w.chronicle.entries,0,-1 do
        -- A currently retained receipt always takes precedence. The exhausted
        -- live search may use only this very member's certified archived stage.
        local e=j>0 and w.chronicle.entries[j] or require("scripts.figure_evidence_archive").local_personal(self.world,line,p,i)
        local a=e and House.evidence(e)
        if a and a.house==line.id and a.person==p.id and a.name==p.name and a.town==line.settlement_id and a.society==line.society_id
            and e.region_id==site.region_id and p.adult_year and e.year>=p.adult_year and e.year<=w.meta.year
            and require("scripts.figure_observation_end").paid_by(p,e.year) and (not p.death_year or e.year<=p.death_year) and (not line.untraced or e.year<line.untraced) then
            local qty=(("%.2f"):format(e.data.measure.materials):gsub("%.",","))
            memo.row=("%d-й год · %s · %s ед. матер."):format(e.year,
                a.family=="craft" and "Переоснащение мастерской" or ("Поддержка обмена, этап "..a.stage),qty)
            return memo.row
        end
    end
end
function M.draw(self,g,text,button,C,box,render)
    local s=self.colony_page;local rows=s and rows_for(self.world,origin(self))
    if not(s and rows and s.world==self.world and s.slot==self.world_index and s.origin==origin(self) and self.view=="history") then
        self.colony_page=nil;return
    end
    local line=rows[s.l];local p=line and line.people[s.p]
    if not p then self.colony_page=nil;return end
    local era_rows=not s.tree and EpochPanel.rows(self.world,s,line,p) or {}
    if s.wardrobe and box then
        if #era_rows>0 then EpochPanel.draw(self,g,s,line,p,era_rows,text,button,C,box,render);return true end
        s.wardrobe=nil
    end
    local art=require "hybrid.figure_portrait"
    local function look(member,index)
        local f=art.colony_likeness(self.world,s.origin,line,member,index)
        if f then return {body=f.body,eligible=f.body} end
    end
    local function portrait(_line,member,x,y,d,era,fit)
        local index=tonumber(member.id:sub(#line.id+2))
        return (render or art.draw_colony)(self.world,s.origin,line,member,index,x,y,d,fit,not s.tree and era or nil)
    end
    if s.tree and box then
        local tree=require "scripts.figure_family_tree"
        local page=tree.page(s.tree,self.world.meta.year)
        if page then
            tree.draw(self,g,{line=line},page,{box=box,text=text,button=button,colors=C,portrait=portrait,local_look=look})
            return true
        end
        s.tree=nil
    end
    local cx,y=g.width*.5,g.height-82
    local w=math.min(850,g.width-2*g.margin)
    local kin=Kin.trace(line,s.p,self.world.meta.year);local parent=kin.parent and line.people[kin.parent]
    text(self,cx,y,"ДОМА ПОСЕЛЕНИЙ",.82,C.accent)
    text(self,cx,y-50,"Род «"..line.name.."»  ·  регион "..line.colony.region_id,.81,C.selected)
    text(self,cx,y-85,"Первая местная запись: "..line.origin_year.."-й год",.62,C.text)
    -- Cache only on the current reader, never in the save. Reading the
    -- gallery or another member of this household cannot spend a turn.
    local memo=s.work_profile
    if not (memo and memo.line==line and memo.year==self.world.meta.year and memo.sequence==self.world.chronicle.sequence and memo.echo==self.world.creator.influence and memo.season==self.world.planet.climate.season_index) then
        local history=require "scripts.house_interest_profile"
        local v=history.read(self.world,line)
        memo={line=line,year=self.world.meta.year,sequence=self.world.chronicle.sequence,echo=self.world.creator.influence,
            season=self.world.planet.climate.season_index,label=history.work_text(v)}
        if memo.label then memo.access=history.access_text(v,history.next(self.world,line)) end
        s.work_profile=memo
    end
    text(self,cx,y-114,memo.label or "В год основания в новом посёлке зарегистрирован отдельный род.",.54,C.muted)
    text(self,cx,y-137,memo.access or "Первый житель отмечен на месте. Неизвестно, откуда он пришёл.",.54,C.muted)
    local px=cx-w*.31;local tx=cx+w*.15
    local stamp=look(p,s.p)
    if box then
        box(self,px,y-225,w*.32,130,C.border);box(self,px,y-225,w*.32-3,127,C.panel_alt)
        local latest=era_rows[#era_rows]
        local node=stamp and portrait(line,p,px,y-217,w*.28,latest and latest.outfit,{w=w*.3,h=95,
            citizen=latest~=nil,nornik_focus=not latest and stamp.body=="burrow_upright" and "face",
            frond_focus=not latest and (stamp.body=="plant_mobile_frond" or stamp.body=="fern_branch_walker")})
        if node then self.nodes[#self.nodes+1]=node end
        text(self,px,y-275,node and (latest and "Год "..latest.year.." · оснастка общества" or "Облик вида · личная окраска") or "Облик не установлен",.45,C.muted)
    end
    text(self,tx,y-186,p.name,.81,C.selected)
    text(self,tx,y-214,parent and ("Рождение: "..p.birth_year.."-й год  ·  Родитель: "..parent.name)
        or ("Первая запись: "..p.first_seen.."-й год  ·  Родители неизвестны"),.59,C.text)
    text(self,tx,y-239,p.death_year and ("Умер в "..p.death_year.."-м году") or
        p.status=="resident" and "Житель по последней записи" or p.end_reason=="sample_capacity" and type(p.sample_last_confirmed)=="number" and ("Последняя запись: "..p.sample_last_confirmed.." · учёт прерван: "..p.sample_end_year) or "Дальнейшая судьба неизвестна",.49,C.muted)
    text(self,tx,y-265,line.archive and ("Летопись: "..#line.people.." персон. Учёт до 32 живых одновременно.")
        or ("Учтено персон: "..#line.people.." из 32. Это выборочная родословная."),.46,C.muted)
    local deed=paid(self,line,p,s.p)
    if deed then text(self,tx,y-290,deed,.46,C.accent) end
    button(self,cx-w*.22,123,215,29,"ДЕРЕВО РОДА","colony_tree",false)
    if #line.people>1 then button(self,cx+w*.18,123,238,29,"ЧЛЕН РОДА  "..s.p.."/"..#line.people,"colony_next_person",false) end
    if #era_rows>0 then button(self,cx-w*.31,70,w*.29,32,#era_rows>1 and "ОБЛИК ПО ЭПОХАМ" or "ОБЛИК · "..era_rows[1].year,"colony_epoch",true) end
    button(self,cx,70,w*.29,32,"ИСХОДНЫЙ РОД","colony_origin",false)
    if #rows>1 then button(self,cx+w*.31,70,w*.31,32,"ДРУГОЙ ДОМ  "..s.l.."/"..#rows,"colony_next",false) end
    return true
end
return M
