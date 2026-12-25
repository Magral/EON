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
-- Independently measured crop in the original 896×540 risen-filter
-- plate. The two 476×294 overlay masks are mounted at (420,126): working
-- tools occupy 767..891/340..420 and 768..896/341..420 respectively.
-- Keep the same aperture, body, tint, hand and dates; not a new artwork.
local function grip_recipe(proof)
    local line,person=proof.line,proof.person
    local a,b=proof.rows[1],proof.rows[2]
    local f=Portrait.describe(line,person)
    if not (f and f.body=="filter_a_risen" and f.file==f.body and not f.plan
        and a and b and Portrait.comparison_pair(line,person,a.outfit,b.outfit)
        and Portrait.civic_image(line,person,a.outfit)=="citizen_filter_risen_metal"
        and Portrait.civic_image(line,person,b.outfit)=="citizen_filter_risen_city") then return end
    return {fx=817/896,fy=377/540,span=.26,vertical=.30,ratio=f.ratio,flip=f.flip}
end
local function grip(self,proof,row,recipe,x,y,w,h)
    -- Same technique as the earlier proven engineering-history close-up:
    -- render the original body + dated overlay; rebase paint uniforms and
    -- then put their common root into a stencil. No overlay-only picture.
    local span=math.min(w/recipe.span,h/recipe.vertical*recipe.ratio)
    local n,f=Portrait.draw(proof.line,proof.person,x,y,span*2,row.outfit,{w=span,h=span*2,citizen=true},row.year)
    if not n then return false end
    if not f or f.flip~=recipe.flip or f.body~="filter_a_risen" then gui.delete_node(n);return false end
    local size=gui.get_size(n)
    -- Union of the independently measured alpha tool bounds for these
    -- exact two frames. Reject an inset whose native cap would crop it.
    local lx=(767/896-recipe.fx)*size.x*f.flip
    local rx=(896/896-recipe.fx)*size.x*f.flip
    local ly=(recipe.fy-420/540)*size.y
    local hy=(recipe.fy-340/540)*size.y
    if math.min(lx,rx)<-w*.5+1 or math.max(lx,rx)>w*.5-1 or ly<-h*.5+1 or hy>h*.5-1 then
        gui.delete_node(n);return false
    end
    local pos=vmath.vector3(x-(recipe.fx-.5)*size.x*f.flip,y+(recipe.fy-.5)*size.y,0)
    gui.set_position(n,pos)
    local a=gui.get_screen_position(n)
    gui.set_position(n,vmath.vector3(pos.x+size.x,pos.y+size.y,0))
    local b=gui.get_screen_position(n)
    gui.set_position(n,pos)
    gui.set(n,"figure_frame",vmath.vector4(a.x,a.y,math.max(1,b.x-a.x),math.max(1,b.y-a.y)))
    local clip=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
    gui.set_clipping_mode(clip,gui.CLIPPING_MODE_STENCIL)
    gui.set_clipping_visible(clip,false)
    gui.set_parent(n,clip,true)
    self.nodes[#self.nodes+1]=clip
    return true
end
local function paired_grips(self,proof,x,y,w,h,ui,recipe)
    local start=#self.nodes
    local c,top=ui.colors,y+h*.5
    local bottom=y-h*.5
    local card=(w-18)/2
    -- Keep both complete figures and both sources above the enlarged
    -- actual grip strips. The small panel never overlaps the complete pose.
    local pane_top,pane_bottom=top-46,bottom+15
    local pane_h=pane_top-pane_bottom
    local detail_h=math.min(69,math.max(64,pane_h*.33))
    local detail_w=math.min(card*.62,detail_h*recipe.ratio*recipe.span/recipe.vertical*1.18)
    local detail_y=pane_bottom+detail_h*.5+5
    local body_top=pane_top-37
    local body_bottom=detail_y+detail_h*.5+3
    local body_h=body_top-body_bottom
    if body_h<90 or detail_w<70 then return false end
    local person_label="ОБЛИК  ·  "..proof.person.name
    local glyphs=0
    for _ in person_label:gmatch("[^\128-\191]")do glyphs=glyphs+1 end
    local name_scale=math.min(.45,math.min(w*.28,150)/math.max(1,glyphs*14.10))
    if name_scale<.34 then return false end
    local function rollback()
        for i=#self.nodes,start+1,-1 do gui.delete_node(self.nodes[i]);self.nodes[i]=nil end
        return false
    end
    ui.box(self,x,y,w,h,c.panel)
    ui.text(self,x-54,top-34,"КАК МЕНЯЛАСЬ ОСНАСТКА",.55,c.selected)
    ui.text(self,x+104,top-34,person_label,name_scale,c.accent)
    for i,row in ipairs(proof.rows)do
        local cx=x+(i-1.5)*(card+6)
        local cy=(pane_top+pane_bottom)*.5
        ui.box(self,cx,cy,card,pane_h,c.border)
        ui.box(self,cx,cy,card-2,pane_h-2,c.panel_alt)
        ui.text(self,cx,pane_top-11,"ГОД "..row.year.."  ·  "..(row.kin_id and "РОД" or "ОБЩЕСТВО"),.47,i==2 and c.selected or c.text)
        local label=ui.text(self,cx,pane_top-28,row.outfit.style,.45,c.text)
        gui.set_line_break(label,true)
        gui.set_size(label,vmath.vector3((card-10)/(.45*1.3),35,0))
        local body_y=(body_top+body_bottom)*.5
        local art,f=Portrait.draw(proof.line,proof.person,cx,body_y,body_h,row.outfit,
            {w=card-9,h=body_h,citizen=true},row.year)
        if not art then return rollback() end
        self.nodes[#self.nodes+1]=art
        if not f or f.flip~=recipe.flip then return rollback() end
        -- A quiet matching outline makes the enlargement legible as the
        -- same grip, never a second object or an invented action.
        local full=gui.get_size(art)
        local mx=cx+(recipe.fx-.5)*full.x*f.flip
        local my=body_y+(.5-recipe.fy)*full.y
        local mw,mh=full.x*recipe.span,full.y*recipe.vertical
        local ink=i==2 and c.selected or c.accent
        ui.box(self,mx,my+mh*.5,mw,.8,ink)
        ui.box(self,mx,my-mh*.5,mw,.8,ink)
        ui.box(self,mx-mw*.5,my,.8,mh,ink)
        ui.box(self,mx+mw*.5,my,.8,mh,ink)
        local detail_x=cx-card*.5+7+detail_w*.5
        ui.box(self,cx,detail_y,card-10,detail_h+3,c.panel)
        ui.box(self,detail_x,detail_y,detail_w+1,detail_h+1,ink)
        ui.box(self,detail_x,detail_y,detail_w,detail_h,c.panel_alt)
        if not grip(self,proof,row,recipe,detail_x,detail_y,detail_w,detail_h) then return rollback() end
        local label_x=detail_x+detail_w*.5+(card-detail_w-14)*.5
        ui.text(self,label_x,detail_y+8,"ДЕТАЛЬ",.44,i==2 and c.selected or c.accent)
        ui.text(self,label_x,detail_y-7,"ОСНАСТКИ",.41,c.text)
    end
    ui.text(self,x,bottom+6,"РЕКОНСТРУКЦИЯ ОСНАСТКИ ОБЩЕСТВА  ·  НЕ ЛИЧНЫЕ ДЕЙСТВИЯ",.34,c.muted)
    return true
end
function M.draw(self,proof,x,y,w,h,ui)
    local recipe=grip_recipe(proof)
    if recipe and w>=430 and h>=258 and paired_grips(self,proof,x,y,w,h,ui,recipe) then return end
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
