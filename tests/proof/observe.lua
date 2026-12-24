-- Copied into the native GUI's local scope only inside a disposable archive.
-- Observe the widgets the engine actually created. Never dispatch any actions.
do (function()
    local original=render
    render=function(s)
        s.proof_texts={}
        _G.eon_proof_plates={}
        _G.eon_proof_risen={}
        _G.eon_proof_risen_edges={}
        _G.eon_proof_colony={portraits={}}
        _G.eon_proof_succession={places={},portraits={}}
        s.proof_resident=nil
        s.proof_shell=nil;s.proof_civic=nil;s.proof_civic_swimmer=nil
        _G.eon_proof_shell_homes={}

        s.proof_outcome_founder=nil
        s.proof_recovery=nil;s.proof_famine=nil
        original(s)
        local ww,hh=window.get_size()
        if not s.world or not ww or ww<1 or hh<1 then return end
        local buttons,found,words,columns={}, {}, {}, {}
        for i=#s.buttons,1,-1 do
            local b=s.buttons[i]
            if not found[b.action] then
                local p=gui.get_screen_position(b.node)
                if p.x>=0 and p.x<ww and p.y>=0 and p.y<hh then
                    buttons[#buttons+1]=("%s:%d:%d"):format(b.action,math.floor(p.x+.5),math.floor(p.y+.5))
                    found[b.action]=true
                end
            end
        end
        -- Take only texts positioned inside the visible native window.
        for _,n in ipairs(s.proof_texts) do
            if gui.is_enabled(n,true) and gui.get_visible(n) then
                local pt=gui.get_screen_position(n)
                if pt.x>=0 and pt.x<ww and pt.y>=0 and pt.y<hh then
                    local t=gui.get_text(n);words[#words+1]=t
                    local side=pt.x<ww*.5 and "L" or "R";columns[#columns+1]=side..":"..t
                end
            end
        end
        table.sort(buttons)
        local word=table.concat(words," "):gsub("%s+"," ")
        local v=s.figure_line and FiguresReader.select(s.world,s.figure_line,s.figure_person or 1)
        local who=v and v.person.id or "-"
        local s1=word:find("право на престол стало наследственным",1,true) and 1 or 0
        local plates={}
        for _,k in ipairs(_G.eon_proof_plates) do
            local pt=gui.get_screen_position(k.plate)
            if gui.is_enabled(k.plate,true) and gui.get_visible(k.plate) and
                pt.x>=0 and pt.x<ww and pt.y>=0 and pt.y<hh then
                plates[#plates+1]={side=pt.x<ww*.5 and "L" or "R", who=k.person,
                    sprite=k.sprite,atlas=gui.get_texture(k.plate),flip=gui.get_flipbook(k.plate),year=k.year,source=k.source,key=k.key}
            end
        end
        local function count(t,key)
            local n=0; for _,v in ipairs(t) do if v==key then n=n+1 end end;return n
        end
        local function exact(side,sprite,year,source)
            local n=0; for _,p in ipairs(plates) do if p.side==side and p.who==who
                and p.sprite==sprite and p.flip==hash(sprite) and p.atlas==hash("figure_filter_risen")
                and p.key==1550483218 and p.year==year and p.source==source then n=n+1 end end;return n==1
        end
        local s2=(who=="lineage.civilization_3.5" and s.figure_epoch_gallery and #plates==2 and
            exact("L","citizen_filter_branch_bed",227,188) and exact("R","citizen_filter_branch_metal",244,232) and
            count(columns,"L:ГОД 227")==1 and count(columns,"R:ГОД 244")==1 and
            count(columns,"L:ЗАПИСЬ РОДА")==1 and count(columns,"R:ЗАПИСЬ ОБЩЕСТВА")==1) and 1 or 0
        local death=0
        if v and v.person.id=="lineage.civilization_1.2" and v.person.death_year==125 then
            local life=table.concat(FiguresReader.life_labels(v,s.world.meta.year),"  ·  ")
            if life:match("Смерть: 125$") then death=count(columns,"R:"..life) end
        end
        local only=plates[1]
        local s3=(who=="lineage.civilization_1.2" and #plates==1 and only.side=="R"
            and only.who==who and only.sprite=="citizen_filter_risen_net" and only.flip==hash(only.sprite)
            and only.key==1837343459 and only.year==119 and only.source==142 and death==1
            and not s.figure_epoch_gallery and not s.figure_tree and count(columns,"R:Шелун")==1
            and count(columns,"R:РЕКОНСТРУКЦИЯ · 119 Г.")==1) and 1 or 0
        local local_plates=_G.eon_proof_plates;_G.eon_proof_plates=nil
        if s.creator_modal or s.legacy_modal or s.outcome_modal then s1,s2,s3=0,0,0 end
        local resident="-"
        local k=s.proof_resident
        if s.world.meta.seed==3874973 and s.selected_region==97 and s.history_visit==118
            and s.view=="map" and require("pixel.scene").ground(s)
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal)
            and k and k.node and k.town=="settlement_1" and k.society=="civilization_1" and k.species=="filter_feeder"
            and k.body=="filter_a_risen" and found.settlement_local and count(words,"РЕКОНСТРУКЦИЯ")==1
            and gui.is_enabled(k.node,true) and gui.get_visible(k.node)
            and gui.get_texture(k.node)==hash("figure_filter_risen") and gui.get_flipbook(k.node)==hash("filter_a_risen") then
            local pt=gui.get_screen_position(k.node)
            if pt.x>=0 and pt.x<ww and pt.y>=0 and pt.y<hh then resident="r97:filter_a_risen" end
        end
        if s.world.meta.seed==3874973 and s.selected_region==101 and s.history_visit==147 and s.view=="map"
            and require("pixel.scene").ground(s) and found.settlement_local
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal) then
            local cam=s.pixel_paint and s.pixel_paint.cam
            local stream=cam and cam.stream
            local n=stream and stream.proof_nornik
            if n and n.town=="settlement_3" and n.draw_revision==stream.town_draw_revision and stream.town_revision==stream.revision
                and stream.town_world==s.world and stream.town_year==s.world.meta.year
                and stream.town_resident_vertices>=n.count and n.count>=1371
                and (cam.x-n.x)^2+(cam.z-n.z)^2<28^2 then
                resident="r101:burrow_upright"
                if sys.get_config_int("eon.qa_continuous_ground_r101",0)==1 then
                    local tile=assert(stream.grid["0:0"])
                    local g=assert(tile.facts.proof_continuous_ground)
                    local actual=assert(require("pixel.stream").height(stream,cam.x,cam.z))
                    assert(stream.ctx.continuous_ground and stream.ready and cam.mode=="ground"
                        and math.abs(cam.x)<1e-8 and math.abs(cam.z)<1e-8 and math.abs(cam.lzoom-2.45)<1e-8
                        and math.abs(cam.tilt-1)<1e-8 and math.abs(cam.surface_y-actual)<1e-5
                        and g.corners>0 and g.removed_sides>0 and g.vertices==tile.facts.vertices)
                    local mark=("PROOF CONTINUOUS GROUND READY %d %d %d %d %s %d %d %d %d %d %.17g %.17g %.17g %.17g %.17g %.17g %.17g %.17g"):format(
                        s.world.meta.seed,s.world.meta.year,s.selected_region,s.history_visit,
                        require("scripts.eon").Save.boundary_stamp(s.world),g.corners,g.removed_sides,g.vertices,g.land,n.count,
                        cam.x,cam.z,cam.lzoom,cam.yaw,cam.pitch,cam.aspect,cam.surface_y,actual)
                    if not s.proof_continuous_ground_last then print(mark);s.proof_continuous_ground_last=true end
                end
            end
        end
        if s.world.meta.seed==69651375 and s.world.meta.year==246 and s.selected_region==80 and s.history_visit==159
            and s.view=="map" and require("pixel.scene").ground(s)
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal)
            and k and k.node and k.town=="settlement_5" and k.society=="civilization_3" and k.species=="filter_feeder_s12"
            and k.body=="filter_branch_upright" and found.settlement_local and count(words,"РЕКОНСТРУКЦИЯ")==1
            and gui.is_enabled(k.node,true) and gui.get_visible(k.node)
            and gui.get_texture(k.node)==hash("figure_filter_risen") and gui.get_flipbook(k.node)==hash("filter_branch_upright") then
            local pt=gui.get_screen_position(k.node)
            if pt.x>=0 and pt.x<ww and pt.y>=0 and pt.y<hh then resident="r80:filter_branch_upright" end
        end
        -- Both routes use the 960x540 native surface. Verify the actual
        -- retained stencil node, its own textured child, and the known face
        -- landmarks in that stencil. No full-size side portrait can pass.
        local function tree_face(q,action,width,height)
            if not(q and q.node and q.owner and q.fit and q.fit.tree_large and q.fit.swimmer_thumb
                and not q.fit.citizen and q.fit.w==width and q.fit.h==width) then return false end
            local n,owner=q.node,q.owner
            if not(gui.is_enabled(n,true) and gui.get_visible(n) and gui.is_enabled(owner,true)
                and gui.get_parent(n)==owner and gui.get_texture(n)==hash("figure_filter_risen")
                and gui.get_flipbook(n)==hash("filter_a_risen") and gui.get_material(n)==hash("figure_paint")
                and math.abs(gui.get(n,"figure_mark").z-.12)<.0001
                and gui.get_clipping_mode(owner)==gui.CLIPPING_MODE_STENCIL
                and not gui.get_clipping_visible(owner) and not gui.get_clipping_inverted(owner)) then return false end
            local keep=0
            for _,p in ipairs(s.nodes) do if p==owner then keep=keep+1 elseif p==n then return false end end
            if keep~=1 then return false end
            local hit
            for _,b in ipairs(s.buttons) do if b.action==action then if hit then return false end;hit=b.node end end
            if not hit then return false end
            local at,sz=gui.get_screen_position(owner),gui.get_size(owner)
            local pt,body=gui.get_screen_position(n),gui.get_size(n)
            local hx,hs=gui.get_screen_position(hit),gui.get_size(hit)
            local flip=gui.get_scale(n).x
            if not(math.abs(sz.x-width)<.2 and math.abs(sz.y-height)<.2
                and at.x-sz.x*.5>=0 and at.x+sz.x*.5<ww and at.y-sz.y*.5>=0 and at.y+sz.y*.5<hh
                and math.abs(at.x-hx.x)+sz.x*.5<=hs.x*.5+.5 and math.abs(at.y-hx.y)+sz.y*.5<=hs.y*.5+.5
                and pt.x>=0 and pt.x<ww and pt.y>=0 and pt.y<hh
                and body.x>sz.x*1.5 and body.y>sz.y*1.5 and math.abs(math.abs(flip)-1)<.01) then return false end
            for _,uv in ipairs({{.696,.201},{.792,.172},{.835,.225},{.751,.346}}) do
                local x=pt.x+(uv[1]-.5)*body.x*flip
                local y=pt.y+(.5-uv[2])*body.y
                if math.abs(x-at.x)>sz.x*.5+.5 or math.abs(y-at.y)>sz.y*.5+.5 then return false end
            end
            return true
        end
        local colony="-"
        local proof=_G.eon_proof_colony;_G.eon_proof_colony=nil
        local state=s.colony_page;local ct=state and state.tree
        if s.world.meta.seed==3874973 and s.view=="history" and not s.figure_tree and state and ct
            and state.world==s.world and state.slot==s.world_index and who=="lineage.civilization_1.2"
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal)
            and ct.focus==2 and ct.line.id=="colony.civilization_1.settlement_2" and ct.line.colony.region_id==81
            and ct.line.name=="Нелорир" and proof.edge and proof.edge.line==ct.line
            and proof.edge.selected==2 and proof.edge.size==4
            and found.figure_tree_node_1 and found.figure_tree_node_2 and found.figure_tree_back
            and count(words,"ДЕРЕВО РОДА «Нелорир»")==1
            and count(columns,"L:ПОДТВЕРЖДЁННЫЙ РОДИТЕЛЬ")==1
            and count(columns,"R:ВЫБРАННЫЙ ПЕРСОНАЖ")==1
            and count(columns,"L:Реиош  ·  первая запись: 119 г.")==1
            and count(columns,"R:Наран  ·  первая запись: 123 г.")==1 then
            local function visible(n)
                local at=gui.get_screen_position(n);local size=gui.get_size(n)
                return gui.is_enabled(n,true) and gui.get_visible(n) and at.x>=0 and at.x<ww
                    and at.y>=0 and at.y<hh and size.x>0 and size.y>0
            end
            local seen={}
            local expected={ [ct.line.id..".1"]={487659331,56.836235393497,1},
                [ct.line.id..".2"]={1779054217,55.099558235319,2} }
            for _,p in ipairs(proof.portraits) do
                local e=expected[p.who]
                if e and p.line==ct.line and p.key==e[1]
                    and tree_face(p,"figure_tree_node_"..e[3],66,e[2]) then seen[p.who]=(seen[p.who] or 0)+1 end
            end
            local parent,child=ct.line.people[1],ct.line.people[2]
            local _,parent_of=require("scripts.figure_kin_story").links(ct.line,s.world.meta.year)
            if visible(proof.edge.node) and math.abs(gui.get_size(proof.edge.node).x-4)<.01 and parent.id==ct.line.id..".1" and child.id==ct.line.id..".2"
                and child.parent_id==parent.id and parent_of(2)==1 and seen[parent.id]==1 and seen[child.id]==1 then
                colony="r81:1>2";who=child.id
            end
        end
        -- Both *visible* local bodies and their mounted clothes must belong to
        -- this repaint, this exact person and each side of the reconstruction.
        local function local_wardrobe()
            if s.world.meta.seed~=3874973 or s.view~="history" or s.figure_tree or not state or ct or not state.wardrobe
                or state.world~=s.world or state.slot~=s.world_index or state.l~=1 or state.p~=2 or state.origin~=v.line
                or who~="lineage.civilization_1.2" or s.creator_modal or s.legacy_modal or s.outcome_modal
                or not found.colony_epoch_back or found.colony_tree or #proof.portraits~=2 or #local_plates~=2 then return end
            local q=s.world.civilization.figures.colonies;local l=q and q.lines[1];local p=l and l.people[2]
            if not (l and l.id=="colony.civilization_1.settlement_2" and l.colony.region_id==81 and l.name=="Нелорир"
                and p and p.id==l.id..".2" and p.name=="Наран" and p.adult_year==134 and p.death_year==154
                and p.portrait.k==1779054217 and count(words,"ОБЛИК ПО ЭПОХАМ")==1
                and count(words,"Наран  ·  местный род «Нелорир»")==1
                and count(columns,"L:ГОД 138")==1 and count(columns,"R:ГОД 147")==1
                and count(columns,"L:В роду родился ребёнок")==1 and count(columns,"R:Открытие общества")==1
                and count(columns,"L:Управляемые фильтрационные угодья")==1 and count(columns,"R:Металлургия")==1
                and count(words,"Это реконструкция, а не свидетельство местного применения или личной работы.")==1) then return end
            local function side(n)
                local a=gui.get_screen_position(n);local size=gui.get_size(n)
                if gui.is_enabled(n,true) and gui.get_visible(n) and a.x>=0 and a.x<ww and a.y>=0 and a.y<hh
                    and size.x>0 and size.y>0 then return a.x<ww*.5 and "L" or "R" end
            end
            local expected={L={"citizen_filter_risen_net",138,142},R={"citizen_filter_risen_metal",147,178}}
            local matched={}
            for _,k in ipairs(local_plates) do
                local at=side(k.plate);local e=expected[at];local root=k.root
                if not(e and not matched[at] and side(root)==at and k.house==l and k.person==p.id and k.key==1779054217
                    and gui.get_parent(k.plate)==root and k.sprite==e[1] and k.year==e[2] and k.source==e[3]
                    and gui.get_texture(k.plate)==hash("figure_filter_risen") and gui.get_flipbook(k.plate)==hash(e[1])
                    and gui.get_texture(root)==hash("figure_filter_risen") and gui.get_flipbook(root)==hash("filter_a_risen")) then return end
                local roots=0
                for _,b in ipairs(proof.portraits) do
                    if b.node==root and b.line==l and b.who==p.id and b.key==1779054217 then roots=roots+1 end
                end
                if roots~=1 then return end
                matched[at]=true
            end
            if matched.L and matched.R then return p.id end
        end
        local local_person=v and local_wardrobe()
        if local_person then colony="r81:138+147";who=local_person end
        local extra="-"
        if s.world.meta.seed==20841071 and s.view=="outcome" and not s.outcome_live
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal) then
            local info=EON.Planetary.summary(s.world)
            local p=info.outcome
            local expected={life=1,sapience=97,cities=143,science=176,clean=243,balance=618,prespace=618}
            if p and p.kind=="sustainable" and p.year==627 and p.stats.year==627
                and s.world.meta.year==627 and s.world.planet.climate.season_index==1 and not info.observing
                and p.stats.best and p.stats.best.id=="civilization_1" and p.stats.best.passed==6
                and p.stats.best.ready and s.world.planetary.streaks.civilization_1.ready==10
                and count(words,p.title)==1 and count(words,"ПЕРВЫЙ ИТОГ  ·  627 г.")==1
                and count(words,"ПЛАНЕТА СЕЙЧАС  ·  ГОД 627")==1 and found.outcome_achievements
                and found.outcome_continue and found.outcome_live then
                local valid,n=true,0
                for id,year in pairs(p.achievements) do n=n+1;if expected[id]~=year then valid=false end end
                if valid and n==7 then
                    if s.outcome_achievements then
                        if count(words,"УСЛОВИЯ ЗРЕЛОСТИ")==1 and count(words,"6 / 6 УСЛОВИЙ")==1 then
                            local met=0
                            for _,a in ipairs(info.achievements) do
                                local y=expected[a.id]
                                if y and count(words,y.." · "..a.name)==1 then met=met+1 end
                            end
                            if met==7 then extra="outcome:first:627:sustainable:details:7" end
                        end
                    else
                        local f=s.proof_outcome_founder
                        local person=s.world.civilization.figures.lines[1].people[1]
                        if f and f.id=="lineage.civilization_1.1" and f.key==person.portrait.k and f.year==97
                            and f.basis=="durable_origin" and gui.is_enabled(f.node,true) and gui.get_visible(f.node)
                            and gui.get_texture(f.node)==hash("figure_grazer_upright")
                            and gui.get_flipbook(f.node)==hash("grazer_upright")
                            and count(words,"ИТОГОВАЯ ХРОНОЛОГИЯ  ·  4 ИЗ 7  ·  ВСЕ В ПОДРОБНОСТЯХ")==1
                            and count(words,"ИСХОДНЫЕ ФОРМЫ · РЕК.")==1 and count(words,"РЕКОНСТРУКЦИЯ · РОД")==1
                            and count(words,"ГОД 1")==1 and count(words,"ГОД 97")==1
                            and count(words,"ГОД 243")==1 and count(words,"ГОД 618")==1 then
                            extra="outcome:first:627:sustainable:overview:4"
                        end
                    end
                end
            end
        end

        if s.world.meta.seed==3874973 and s.view=="technology" and s.epoch_equipment
            and s.epoch_equipment.world==s.world and s.epoch_equipment.society.id=="civilization_1"
            and count(words,"КАК МЕНЯЛАСЬ ОСНАСТКА")==1 and count(words,"ОБЛИК  ·  Кает")==1
            and count(words,"ГОД 163  ·  РОД")==1 and count(words,"ГОД 177  ·  ОБЩЕСТВО")==1 then
            local m,c=0,0
            for _,p in ipairs(plates) do
                if p.who=="lineage.civilization_1.17" and p.key==873500867 and p.atlas==hash("figure_filter_risen") then
                    if p.year==163 and p.source==178 and p.sprite=="citizen_filter_risen_metal" and p.flip==hash(p.sprite) then m=m+1 end
                    if p.year==177 and p.source==227 and p.sprite=="citizen_filter_risen_city" and p.flip==hash(p.sprite) then c=c+1 end
                end
            end
            if m==1 and c==1 then extra="equipment:lineage.civilization_1.17:163+177" end
        end
        -- Technology detail must display the actual registered adult's
        -- overlay, not just a generic label or a recomputed model recipe.
        if s.world.meta.seed==3874973 and s.view=="history" and s.history_event==142 and not s.figure_line
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal)
            and found.history_list and #local_plates==1
            and count(columns,"L:ОСНАСТКА ОБЩЕСТВА")==1
            and count(columns,"L:РЕКОНСТР. · АВТОР НЕИЗВЕСТЕН")==1
            and count(columns,"R:Управляемые фильтрационные угодья")==1 then
            local event=ChronicleView.links(s.world,142)
            local p=local_plates[1]
            local art=event and require("scripts.chronicle_equipment_art").pick(s.world,event)
            local where=get_geometry(s)
            local w=math.min(where.width-2*where.margin,1060)
            local tw=w-w*.43-46
            local original=event and require("scripts.chronicle_subsistence").read(s.world,event)
            local prose=original and (require("scripts.chronicle_literary").fit(s.world,event,nil,tw,.59,76,
                function(text,width)
                    return resource.get_text_metrics(gui.get_font_resource("default"),text,
                        {width=width,line_break=true,leading=1}).height
                end) or original)
            local function visible(n)
                local at=gui.get_screen_position(n);local size=gui.get_size(n)
                return gui.is_enabled(n,true) and gui.get_visible(n) and at.x>=0 and at.x<ww*.5
                    and at.y>=0 and at.y<hh and size.x>0 and size.y>0
            end
            if art and art.event==event and art.when.id==142 and art.when.year==119
                and art.look.source==142 and art.look.material_source==142 and art.image=="citizen_filter_risen_net"
                and prose and count(columns,"R:"..prose)==1 and p.house==art.line
                and p.person==art.person.id and p.person=="lineage.civilization_1.2"
                and p.key==art.person.portrait.k and p.key==1837343459
                and p.year==119 and p.source==142 and p.sprite==art.image
                and visible(p.root) and visible(p.plate) and gui.get_parent(p.plate)==p.root
                and gui.get_texture(p.root)==hash("figure_filter_risen") and gui.get_flipbook(p.root)==hash("filter_a_risen")
                and gui.get_texture(p.plate)==hash("figure_filter_risen") and gui.get_flipbook(p.plate)==hash(p.sprite)
                and math.abs(gui.get(p.root,"figure_mark").z-.12)<.0001 then
                extra="history-equipment:142:119:lineage.civilization_1.2:1837343459"
            end
        end
        -- Same ordinary prologue route, opened to the exact recorded
        -- heatwave. Verify the actual painted material/uniform and retained
        -- 16x8 map geometry, not only a recomputed art recipe or title.
        if s.world.meta.seed==3874973 and s.world.meta.year==182 and ww==960 and hh==540
            and s.view=="history" and s.history_filter=="prologue" and s.history_event==98
            and not (s.figure_line or s.creator_modal or s.legacy_modal or s.outcome_modal)
            and found.history_list and found.history_site then
            local event=ChronicleView.links(s.world,98)
            local d=event and ChronicleView.disaster(s.world,event)
            local site=event and ChronicleView.recorded_site(s.world,98)
            if d and d.confirmed and d.native_id==3 and d.incident_year==77 and d.hazard_kind=="heatwave"
                and math.abs(d.strength-.22887128772109)<1e-8 and d.region_count==1 and d.region_labels=="56"
                and d.wild_loss=="4,01" and d.intensity=="0,229" and #d.extinctions==0
                and site and site.region_id==56 and site.year==77
                and d.grid and d.grid.width==16 and d.grid.height==8 and #d.grid.points==1
                and d.grid.points[1].x==8 and d.grid.points[1].y==4
                and count(columns,"L:РЕКОНСТРУКЦИЯ ЯВЛЕНИЯ · МЕСТНОСТЬ УСЛОВНА")==1
                and count(columns,"L:ГЕОГРАФИЯ ЗАПИСИ")==1 and count(columns,"L:1")==1
                and count(columns,"L:0,229")==1 and count(columns,"R:Волна жары")==1
                and count(columns,"R:"..d.body)==1 and count(columns,"R:Регионы: 56")==1
                and count(columns,"R:ДИКИЕ ПОПУЛЯЦИИ  ·  СОКРАЩЕНИЕ: 4,01 УСЛ. ЕД.")==1
                and count(columns,"R:Ни одного вымирания в записи.")==1 then
                local g=get_geometry(s)
                local w=math.min(g.width-2*g.margin,1060)*.43
                local x=(g.width-math.min(g.width-2*g.margin,1060))*.5+w*.5+12
                local h=287;local bottom=g.height-78-192-h*.5;local band=119
                local ah=147;local ay=bottom+band+3+18+ah*.5
                local gx=x-w*.255;local cell=math.min(w*.45/16,(band-35)/8)
                local rw,rh=cell*16,cell*8;local gy=bottom+16+rh*.5
                local left,top=gx-rw*.5,gy+rh*.5
                local function near(a,b)return math.abs(a-b)<.08 end
                local function color(a,b)
                    return math.abs(a.x-b.x)<.001 and math.abs(a.y-b.y)<.001
                        and math.abs(a.z-b.z)<.001 and math.abs(a.w-b.w)<.001
                end
                local function shape(p,z,cx,cy,sw,sh)return near(p.x,cx) and near(p.y,cy) and near(z.x,sw) and near(z.y,sh) end
                local painted,mapped,marked,wrong=0,0,0,0
                local vertical,horizontal={},{}
                local recipe=require("hybrid.chronicle_hazard").recipe(d,w/ah)
                for _,n in ipairs(s.nodes) do
                    if gui.is_enabled(n,true) and gui.get_visible(n) then
                        local p,z=gui.get_screen_position(n),gui.get_size(n)
                        if shape(p,z,x,ay,w,ah) and gui.get_material(n)==hash("chronicle_hazard") then
                            local u=gui.get(n,"hazard_view")
                            if math.abs(u.x-recipe[1])<1e-5 and math.abs(u.y-recipe[2])<1e-5
                                and math.abs(u.z-recipe[3])<1e-5 and math.abs(u.w-recipe[4])<1e-5 then painted=painted+1 end
                        elseif shape(p,z,gx,gy,rw,rh) and color(gui.get_color(n),COLORS.background) then mapped=mapped+1
                        elseif p.x>=left-.08 and p.x<=left+rw+.08 and p.y>=top-rh-.08 and p.y<=top+.08 then
                            local ink=gui.get_color(n)
                            if color(ink,COLORS.season) then
                                if shape(p,z,left+7.5*cell,top-3.5*cell,cell-1,cell-1) then marked=marked+1 else wrong=wrong+1 end
                            elseif color(ink,COLORS.border) then
                                local i=math.floor((p.x-left)/cell+.5)
                                local j=math.floor((top-p.y)/cell+.5)
                                if i>=0 and i<=16 and shape(p,z,left+i*cell,gy,1,rh) then vertical[i]=(vertical[i] or 0)+1
                                elseif j>=0 and j<=8 and shape(p,z,gx,top-j*cell,rw,1) then horizontal[j]=(horizontal[j] or 0)+1 end
                            end
                        end
                    end
                end
                local lines=true
                for i=0,16 do if vertical[i]~=1 then lines=false end end
                for i=0,8 do if horizontal[i]~=1 then lines=false end end
                if painted==1 and mapped==1 and marked==1 and wrong==0 and lines then
                    extra="hazard-detail:98:77:3:heatwave:r56:16x8"
                end
            end
        end
        if s.world.meta.seed==3874973 and s.view=="history" and s.history_filter=="prologue" and not s.history_event
            and found.history_event_19 and found.history_event_55 and found.history_event_98 and found.history_event_118
            and found.history_filter_all and count(words,"ПРОЛОГ · ИЗБРАННОЕ")==1 then
            extra="prologue:19+55+98+118"
        end
        if s.world.meta.seed==3874973 and s.view=="history" and s.figure_tree then
            local t=s.figure_tree
            local p=t.line.people[t.focus]
            local e=({[35]={1628722295,20,76.648473615623},[43]={714938123,19,77.412607645978}})[t.focus]
            if e and p and t.line.id=="lineage.civilization_1" and p.id==t.line.id.."."..t.focus and p.portrait.k==e[1]
                and found["figure_tree_node_"..t.focus] and found["figure_tree_node_"..e[2]] then
                local _,parent_of=require("scripts.figure_kin_story").links(t.line,s.world.meta.year)
                local ties=0
                for _,a in ipairs(_G.eon_proof_risen_edges) do
                    local pt=gui.get_screen_position(a.node);local size=gui.get_size(a.node)
                    if a.line==t.line and a.selected==t.focus and a.parent==e[2] and a.child==t.focus and a.size==4
                        and parent_of(t.focus)==e[2] and gui.is_enabled(a.node,true) and gui.get_visible(a.node)
                        and pt.x>=0 and pt.x<ww and pt.y>=0 and pt.y<hh and math.abs(size.x-4)<.01 and size.y>0 then ties=ties+1 end
                end
                local matches=0
                for _,q in ipairs(_G.eon_proof_risen) do
                    if q.person==p.id and q.key==e[1] and tree_face(q,"figure_tree_node_"..t.focus,92,e[3]) then matches=matches+1 end
                end
                if ties==1 and matches==1 then extra=("thumb:%s:%d"):format(p.id,e[1]) end
            end
        elseif s.world.meta.seed==87867631 and s.view=="map" and s.selected_region==60 and s.projects_sheet then
            local p=s.projects_sheet
            local cards=s.projects_preview and s.projects_preview.choice_cards
            local c=cards and cards[p.choice_card_index or 1]
            if p.choice_card_open and c and c.id=="project_1" and #c.rows==2 and #c.nexts==2
                and found.projects_choice_next_1 and found.projects_choice_next_2 and found.projects_list
                and count(words,"ПОСЛЕДСТВИЯ МОЕГО ВЫБОРА   /   РЕГИОН 60")==1
                and count(words,"ВЫБОР • 488 ГОД")==1 and count(words,"ИСПОЛНЕНО • 492 ГОД")==1
                and count(words,"Поддержан обмен с регионом 59; списано 8 Эхо.")==1
                and count(words,"Этапы: 2 из 2. Местные материалы: 0,08 ед.")==1 then
                extra="choice:project_1:r60:372"
            end
        end
        -- Exact 20:9 successor chapter after the previously accepted gallery.
        -- Require the two actual paint uniforms and the actual founder sprite,
        -- not just model data or text.
        local succession=_G.eon_proof_succession;_G.eon_proof_succession=nil
        if s.world.meta.seed==69651375 and s.view=="history" and s.history_event==199 and not s.figure_line
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal)
            and found.history_list and found.history_event_180 and #succession.places==2 and #succession.portraits==1
            and count(columns,"L:СРЕДА ДВУХ ОСНОВАНИЙ · ИЛЛЮСТРАЦИЯ")==1
            and count(columns,"L:ОСНОВАНИЕ · 119")==1 and count(columns,"L:РЕГИОН 40 · СТЕПЬ")==1
            and count(columns,"L:ОСНОВАНИЕ · 222")==1 and count(columns,"L:РЕГИОН 56 · СТЕПЬ")==1
            and count(columns,"L:РАСПАД · 207  ·  ЧАСТЬ ЗНАНИЙ УНАСЛЕДОВАНА")==1
            and count(columns,"L:Саиай · 119")==1 and count(columns,"L:ПЕРВЫЙ ЧЛЕН РОДА · РЕКОНСТР.")==1
            and count(columns,"L:ЖИТЕЛЕЙ: 60")==1 and count(columns,"L:ПОРТРЕТ НЕ ПОДТВЕРЖДЁН")==1
            and count(columns,"R:Знания пережили поселение")==1 then
            local event=ChronicleView.links(s.world,199)
            local d=event and require("scripts.chronicle_succession_art").pick(s.world,event)
            local story=event and require("scripts.chronicle_inheritance").read(s.world,event)
            local where=get_geometry(s)
            local w=math.min(where.width-2*where.margin,1060)
            local tw=w-w*.43-46
            local prose=story and (require("scripts.chronicle_literary").fit(s.world,event,nil,tw,.59,68,
                function(text,width)
                    return resource.get_text_metrics(gui.get_font_resource("default"),text,
                        {width=width,line_break=true,leading=1}).height
                end) or story.body)
            local function visible(n)
                local at=gui.get_screen_position(n);local size=gui.get_size(n)
                if gui.is_enabled(n,true) and gui.get_visible(n) and at.x>=0 and at.x<ww*.5
                    and at.y>=0 and at.y<hh and size.x>0 and size.y>0 then return at end
            end
            local function near(a,b)return math.abs(a-b)<.0001 end
            local function plate(record,side)
                if not record or record.entry~=side.entry or record.place.region_id~=side.place.region_id
                    or record.place.year~=side.place.year or record.place.biome~="grassland" then return end
                local at=visible(record.node)
                if not at then return end
                local v=gui.get(record.node,"plate_view");local land=gui.get(record.node,"plate_land")
                local key,_,sun=require("scripts.chronicle_art").land_light(s.world.meta.seed,side.place.region_id)
                if near(v.x,(key%179)/23) and near(v.y,sun) and near(v.z,record.w/record.h) and near(v.w,0)
                    and near(land.x,.92) and near(land.y,.66) and near(land.z,.2) and near(land.w,.02) then return at end
            end
            local p=succession.portraits[1]
            if d and story and story.link.id==180 and d.old.entry.id==92 and d.new.entry.id==198
                and d.old.place.year==119 and d.old.place.region_id==40 and d.new.place.year==222
                and d.new.place.region_id==56 and d.new.place.headcount==60 and d.collapse==207 and not d.new.person
                and p.entry==d.old.entry and p.line==d.old.line and p.person==d.old.person
                and p.person.id=="lineage.civilization_1.1" and p.key==7887605 and p.year==119
                and prose and count(columns,"R:"..prose)==1 then
                local a,b=plate(succession.places[1],d.old),plate(succession.places[2],d.new)
                local at=visible(p.node)
                if a and b and at and a.x<b.x and near(a.y,b.y) and math.abs(at.x-a.x)<1 and at.y<a.y
                    and gui.get_texture(p.node)==hash("figure_grazer_hump") and gui.get_flipbook(p.node)==hash("grazer_hump")
                    and near(gui.get(p.node,"figure_mark").z,.25) then
                    extra="succession:199:92/119/r40:180/207:198/222/r56:7887605"
                end
            end
        end
        do
            local r=s.proof_recovery;local p=s.world.creator.pending
            local function visible(n)
                if not n or not gui.is_enabled(n,true) or not gui.get_visible(n) then return end
                local at,size=gui.get_screen_position(n),gui.get_size(n)
                if at.x>=0 and at.x<ww and at.y>=0 and at.y<hh and size.x>0 and size.y>0 then return at end
            end
            local function near(a,b)return math.abs(a-b)<.0001 end
            if s.world.meta.seed==1466206 and s.world.meta.year==150 and s.creator_modal and s.paused
                and p and p.id==10 and p.kind=="recovery" and p.region_id==110 and r and r.world==s.world
                and r.record.region==s.world.planet.map.regions[110] and r.record.incident.native_id==4
                and r.record.incident.incident_year==149 and r.record.subject.id=="spore_fern"
                and r.record.subject.role=="producer" and found.creator_choice_10_restore
                and found.creator_choice_10_adapt and found.creator_choice_10_observe
                and count(words,"АРХИВ: Буря · 149 Г. · ИЛЛЮСТРАЦИЯ")==1
                and count(words,"Аролевел · ПРОИЗВОДИТЕЛЬ · РЕКОНСТРУКЦИЯ")==1
                and count(words,"СРЕДА СЕЙЧАС · ИЛЛЮСТРАЦИЯ")==1
                and count(words,"УСЛОВНЫЙ ОБРАЗ")==2
                and count(words,"12 ЭХО СРАЗУ · 5 ЛЕТ")==1
                and count(words,"8 ЭХО СРАЗУ · 4 ГОДА")==1
                and count(words,"БЕЗ ЗАТРАТ")==1 then
                local a,b,c=visible(r.hazard),visible(r.specimen),visible(r.habitat)
                local i,j=visible(r.icons.restore),visible(r.icons.adapt)
                if a and b and c and i and j and a.x<b.x and b.x<c.x
                    and i.x>a.x and j.x>b.x
                    and gui.get_texture(r.specimen)==hash("story_fauna")
                    and gui.get_flipbook(r.specimen)==hash("plant")
                    and gui.get_texture(r.icons.restore)==hash("eon_creator_choice_1")
                    and gui.get_texture(r.icons.adapt)==hash("eon_creator_choice_2") then
                    local hazard=gui.get(r.hazard,"hazard_view")
                    local size=gui.get_size(r.hazard)
                    local expected=require("hybrid.chronicle_hazard").recipe(r.record.incident,size.x/size.y)
                    local view=gui.get(r.habitat,"plate_view")
                    local land=gui.get(r.habitat,"plate_land")
                    local key,_,sun=require("scripts.chronicle_art").land_light(s.world.meta.seed,110)
                    if near(hazard.x,expected[1]) and near(hazard.y,expected[2])
                        and near(hazard.z,expected[3]) and near(hazard.w,expected[4])
                        and near(view.x,(key%179)/23) and near(view.y,sun) and near(view.w,0)
                        and near(land.x,.52) and near(land.y,.73) and near(land.z,.27) and near(land.w,.87) then
                        extra="creator-recovery:10:r110:storm4/149:spore_fern:producer"
                    end
                end
            end
        end
        do
            local r=s.proof_famine;local p=s.world.creator.pending
            local function visible(n)
                if not n or not gui.is_enabled(n,true) or not gui.get_visible(n) then return end
                local at,size=gui.get_screen_position(n),gui.get_size(n)
                if at.x>=0 and at.x<ww and at.y>=0 and at.y<hh and size.x>0 and size.y>0 then return at,size end
            end
            local function near(a,b)return math.abs(a-b)<.0001 end
            if s.world.meta.seed==69651375 and s.world.meta.year==150 and s.creator_modal and s.paused
                and p and p.id==10 and p.kind=="famine" and p.region_id==40 and r and r.world==s.world
                and r.record.region==s.world.planet.map.regions[40] and r.record.town.id=="settlement_1"
                and r.record.society.id=="civilization_1" and r.record.species.id=="grazer"
                and r.record.species.role=="herbivore" and r.record.body=="grazer_hump" and near(r.record.ratio,.8)
                and r.record.town.food==0 and near(r.record.town.food_security,.49354707050316)
                and found.creator_choice_10_relief and found.creator_choice_10_conserve and found.creator_choice_10_observe
                and count(words,"ХОД ОСТАНОВЛЕН")==1
                and count(words,"Аролдар · регион 40 · запас пищи 0,00 ед. · обеспеченность рациона 49,4%")==1
                and count(words,"ПОСЕЛЕНИЕ СЕЙЧАС · ИЛЛЮСТРАЦИЯ")==1
                and count(words,"Аролдар · МЕСТНЫЙ ВИД · РЕКОНСТРУКЦИЯ")==1
                and count(words,"РЕГИОН 40 · СРЕДА СЕЙЧАС · ИЛЛЮСТРАЦИЯ")==1
                and count(words,"УСЛОВНЫЙ ОБРАЗ")==1 and count(words,"ЗАПАС, НЕ ПЕРЕСЧЁТ РАЦИОНА")==1
                and count(words,"Пища: 0,65 ед./100 жит. за год (лимит)")==1
                and count(words,"Почитание до +2,5 п. п. за год")==1
                and count(words,"ЗА ГОД · ПИЩА НЕ СОЗДАЁТСЯ")==1
                and count(words,"Охрана природы до +1,8 п. п.")==1 and count(words,"Сотрудничество до +0,9 п. п.")==1
                and count(words,"10 ЭХО СРАЗУ · 3 ГОДА")==1 and count(words,"9 ЭХО СРАЗУ · 6 ЛЕТ")==1
                and count(words,"БЕЗ ЗАТРАТ")==1 then
                local b,size=visible(r.specimen);local c=visible(r.habitat);local i=visible(r.icon)
                if b and c and i and b.x<i.x and i.x<c.x and math.abs(size.x/size.y-.8)<.001
                    and gui.get_texture(r.specimen)==hash("figure_grazer_hump") and gui.get_flipbook(r.specimen)==hash("grazer_hump")
                    and gui.get_texture(r.icon)==hash("eon_creator_choice_2") and gui.get_material(r.habitat)==hash("chronicle_plate") then
                    local count_homes=0
                    for _,n in ipairs(r.boxes) do
                        local a=visible(n)
                        if a and a.x<b.x and gui.get_material(n)==hash("civic_home")
                            and near(gui.get(n,"building").z,0) then count_homes=count_homes+1 end
                    end
                    local view=gui.get(r.habitat,"plate_view");local land=gui.get(r.habitat,"plate_land")
                    local key,_,sun=require("scripts.chronicle_art").land_light(s.world.meta.seed,40)
                    if count_homes==4 and near(view.x,(key%179)/23) and near(view.y,sun)
                        and near(view.w,-2.857760621447) and near(land.x,.5951339545277)
                        and near(land.y,.74631457641138) and near(land.z,.27644661025712) and near(land.w,.0084120796991468) then
                        extra="creator-famine:10:r40:settlement_1:grazer_hump:4:0:49.4"
                    end
                end
            end
        end
        local homes=_G.eon_proof_shell_homes;_G.eon_proof_shell_homes=nil
        if s.world.meta.seed==69651375 and s.world.meta.year==246 and s.view=="settlement"
            and s.settlement_region==80 and s.selected_region==80 and s.settlement_return_view=="map"
            and s.history_visit==159 and found.settlement_back
            and not (s.creator_modal or s.legacy_modal or s.outcome_modal) then
            local p,c,sw=s.proof_shell,s.proof_civic,s.proof_civic_swimmer
            local t,soc=EON.Civilization.region(s.world,80)
            local function visible(n)
                if not n or not gui.is_enabled(n,true) or not gui.get_visible(n) then return end
                local at,size=gui.get_screen_position(n),gui.get_size(n)
                if at.x>=0 and at.x<ww and at.y>=0 and at.y<hh and size.x>0 and size.y>0 then return at end
            end
            local function near(a,b)return math.abs(a-b)<.05 end
            local function shell(n,mode)
                local at=visible(n)
                if not at or gui.get_texture(n)~=hash("civic_shell_canopy") or gui.get_flipbook(n)~=hash("aquatic_shell_canopy")
                    or gui.get_material(n)~=hash("civic_shell_contact") then return end
                local frame=gui.get(n,"shell_frame");local kind=gui.get(n,"shell_mode");local scale=gui.get_scale(n)
                if near(kind.x,mode) and near(frame.x,at.x) and near(frame.y,at.y)
                    and frame.z>0 and frame.w>0 and scale.y*(mode==0 and 1 or -1)>.9 then return frame,scale end
            end
            if p and c and sw and t and soc and t.id=="settlement_5" and soc.id=="civilization_3"
                and soc.species_id=="filter_feeder_s12" and soc.technology.era==0 and math.floor(t.population)==105
                and c.town==t and c.society==soc and p.profile==c.profile and c.profile.local_plate=="filter_branch_upright"
                and #c.profile.lots==9 and #c.hulls==9 and #homes==8 and c.drawn==1 and c.sprite=="filter_branch_upright"
                and sw.body==c.sprite and visible(sw.node) and gui.get_texture(sw.node)==hash("figure_filter_risen")
                and gui.get_flipbook(sw.node)==hash("filter_branch_upright") and gui.get_material(sw.node)==hash("civic_swimmer")
                and count(words,"ЖИТЕЛИ  ·  РЕКОНСТРУКЦИЯ")==1 then
                local unique={}
                for _,h in ipairs(homes) do
                    if visible(h.node) and h.lot>=2 and h.lot<=9 and not unique[h.lot]
                        and gui.get_material(h.node)==hash("civic_home") and near(gui.get(h.node,"site_light").y,3) then unique[h.lot]=true end
                end
                local n=0;for _ in pairs(unique) do n=n+1 end
                local f,scale=shell(p.node,0);local reflection,mirror=shell(p.reflected,1)
                if n==8 and f and reflection and near(f.x,reflection.x)
                    and near(f.z,reflection.z) and near(reflection.w,f.w*.24)
                    and near(f.y-f.w*.5+f.w*.022,reflection.y+reflection.w*.5)
                    and math.abs(f.z/f.w-512/249)<.025 and math.abs(scale.x)> .9 and near(scale.x,mirror.x)
                    and math.abs(p.height/p.width-249/512)<.0001 then
                    extra=("aquatic-shell:r80:filter_branch_upright:9:3be1e09b:%.3f,%.3f,%.3f,%.3f,%d"):format(
                        f.x,f.y,f.z,f.w,scale.x<0 and -1 or 1)
                end
            end
        end
        _G.eon_proof_risen=nil
        _G.eon_proof_risen_edges=nil
        local stamp=EON.Save.boundary_stamp(s.world) or "-"
        assert(s.turn_clock and not s.turn_driving,"proof unexpectedly advanced clock")
        local line=("%d|%d|%d|%s|%s|%s|%d|%d|%d|%s|%d|%d|%s|%s|%s|%s"):format(s.world.meta.seed,s.world.meta.year,
            s.world.planet.climate.season_index,s.view,tostring(s.history_event or 0),who,s1,s2,s3,stamp,ww,hh,resident,colony,extra,table.concat(buttons,","))
        if line~=s.proof_last then print("PROOF FRAME "..line);s.proof_last=line end
    end
end)() end
