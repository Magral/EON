-- Integration-only. Not part of game.project or any release bundle.
local M={}
function M.play(seed,native)
    local E,W,T=require("scripts.eon"),require("scripts.world_slots"),require("scripts.civilization_turn")
    if seed==1466206 then
        local w
        if native then
            local old,why=W.load(1);assert(not old and why=="save_not_found",tostring(why))
            local world,committed=W.new_bootstrap(seed,true,1,why);assert(world and committed);w=world
        else w=assert(W.new_standard(seed,true,true)) end
        local save=function() return true end
        local turns,creator,community=0,0,0
        -- Only normal Turns. Earlier choices are explicitly observed;
        -- stop at the tenth sign BEFORE answering it.
        repeat
            local r=assert(T.start(w));turns=turns+1;assert(turns<=16)
            while r.phase=="seeking" do w,r=T.advance_detached(w,save);assert(w,r) end
            if r.choice_kind=="creator" then
                local p=assert(w.creator.pending)
                if p.id==8 then
                    -- Existing natural recovery stage passes the earlier
                    -- insight without an extra world or screenshot.
                    local q=assert(E.Creator.situation(w))
                    local sheet=require("scripts.situation_panel_view")
                    local Read=require("scripts.creator_insight_plate")
                    local options=sheet.options(q,E.Creator.options(w))
                    local before=assert(E.Save.boundary_stamp(w))
                    local art=assert(Read.read(w,p,q,options))
                    assert(w.meta.year==118 and before=="3b23974f" and p.kind=="insight"
                        and p.region_id==nil and art.owner.id=="civilization_1"
                        and art.goal.technology.name=="Металлургия"
                        and art.equipment.event.id==133 and art.equipment.event.year==114
                        and art.equipment.event.detail=="Управляемые фильтрационные угодья"
                        and art.equipment.person.id=="lineage.civilization_1.2"
                        and art.equipment.image=="citizen_filter_swimming_bed"
                        and art.region.id==75 and art.region.biome=="ocean"
                        and art.producer.id=="cyanobacteria" and art.producer.role=="producer"
                        and art.producer.populations[75]>.5)
                    assert(E.Save.boundary_stamp(w)==before)
                end
                if p.id==10 then break end
                assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w);creator=creator+1
            elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",save));community=community+1
            else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet") end
        until false
        assert(turns==16 and creator==9 and community==0)
        local function check(z)
            local p=assert(z.creator.pending);local q=assert(E.Creator.situation(z));local t=assert(T.status(z))
            local sheet=require("scripts.situation_panel_view")
            local options=sheet.options(q,E.Creator.options(z))
            local art=assert(require("scripts.creator_recovery_plate").read(z,p,q,options))
            assert(z.meta.seed==seed and z.meta.year==150 and z.planet.climate.season_index==1
                and E.Save.boundary_stamp(z)=="6095d7b7" and t.phase=="choice" and t.choice_kind=="creator"
                and t.choice_id==10 and p.kind=="recovery" and p.id==10 and p.region_id==110)
            local e=assert(require("scripts.chronicle_view").links(z,186))
            local record=assert(require("scripts.chronicle").disaster_impact(e))
            assert(record.id==4 and record.kind=="storm" and record.year==149 and art.incident.native_id==4
                and art.incident.incident_year==149 and art.incident.hazard_kind=="storm"
                and math.abs(record.intensity-.23073628414491)<1e-8)
            assert(art.subject.id=="spore_fern" and art.subject.role=="producer"
                and math.abs(art.subject.populations[110]-49.933075079485)<1e-7
                and art.region.id==110 and art.region.biome=="temperate_forest"
                and math.abs(art.region.disturbance-.18273628414491)<1e-8
                and math.abs(art.region.fertility-.74821324244637)<1e-8)
            for _,society in ipairs(z.civilization.societies) do
                assert(society.species_id~=art.subject.id,"representative producer must not be a society")
            end
            assert(options[1].id=="restore" and options[1].cost==12 and options[1].duration==5 and options[1].available
                and options[2].id=="adapt" and options[2].cost==8 and options[2].duration==4 and options[2].available
                and options[3].id=="observe" and options[3].cost==0 and options[3].duration==0 and options[3].available)
        end
        check(w);if native then assert(W.save(1,w));check(assert(W.load(1))) end
        print("TWO-WORLDS OK 1466206 150 natural-recovery 16/9/0 6095d7b7")
        return w
    end
    if seed==20841071 then
        return require("scripts.outcome_first_local").play(seed,native)
    end
    -- The existing passage fixture's real exchange: ordinary seeded ecology,
    -- explicit observed signs, one actual support order, durable normal turns.
    -- This is a staged save fixture, not evidence that a player reached it by taps.
    if seed==87867631 then
        local w
        if native then
            local old,why=W.load(1);assert(not old and why=="save_not_found",tostring(why))
            local world,committed=W.new_bootstrap(seed,true,1,why);assert(world and committed);w=world
        else w=assert(W.new_standard(seed,true,true)) end
        local function save(state) if native then return W.save(1,state) end;return true end
        while w.meta.year<488 do
            local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        end
        local offer
        for _,q in ipairs(T.strategic_offers(w,60)) do if q.family=="partnership" then offer=q;break end end
        assert(offer and offer.destination==59)
        w=assert(T.support_project(w,offer,save))
        for _=1,140 do
            local t=T.status(w)
            if w.meta.year>=492 and not w.creator.pending and (not t or t.phase~="seeking") then break end
            if not t or t.phase~="seeking" then
                if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)
                elseif t and t.phase=="choice" and t.choice_kind=="community" then w=assert(T.resolve_community(w,t.choice_id,"delegate",save)) end
                t=assert(T.start(w))
            end
            if t.phase=="seeking" then w=assert(T.advance_detached(w,save)) end
        end
        local function check(z)
            local status=T.status(z)
            assert(z.meta.year==492 and z.planet.climate.season_index==1 and E.Save.boundary_stamp(z)=="00d8e75c"
                and status.phase=="chapter" and status.event_id==372)
            local card=assert(require("scripts.project_choice_card").read(z,60,T.strategic_journal(z),
                T.passage_journal(z),require("scripts.passage_project_view").entries(z,60),T.running_projects(z,60)))
            assert(card.id=="project_1" and #card.rows==2 and #card.nexts==2
                and card.nexts[1].key=="sign/project_1/materials" and card.nexts[2].key=="sign/project_1/schools/energy"
                and card.nexts[1].stamp=="547216ac" and card.nexts[2].stamp=="547216ac")
        end
        check(w);if native then assert(W.save(1,w));check(assert(W.load(1))) end
        print("TWO-WORLDS OK 87867631 492 staged-exchange 00d8e75c")
        return
    end
    local expected=assert(({[3874973]={182,24,"6a8da41c"},[69651375]={246,35,"47c75b3a"}})[seed])
    local w
    if native then
        local old,why=W.load(1);assert(not old and why=="save_not_found",tostring(why))
        local world,committed=W.new_bootstrap(seed,true,1,why);assert(world and committed);w=world
    else w=assert(W.new_standard(seed,true,true)) end
    local function save(state) if native then return W.save(1,state) end;return true end
    local turns=0
    repeat
        local r=assert(T.start(w)); turns=turns+1;assert(turns<=expected[2])
        while r.phase=="seeking" do w,r=T.advance_detached(w,save);assert(w,r) end
        if r.choice_kind=="creator" then
            if seed==69651375 and turns==12 then
                -- This pending sign is already on the path to the exact y246
                -- final fixture. Save its actual bytes, before the existing
                -- observe, under a proof-only name outside the three slots.
                local function famine(z)
                    local p=assert(z.creator.pending);local choice=assert(T.status(z))
                    local q=assert(E.Creator.situation(z));local panel=require "scripts.situation_panel_view"
                    local o=panel.options(q,E.Creator.options(z))
                    local art=assert(require("scripts.creator_famine_plate").read(z,p,q,o))
                    assert(z.meta.year==150 and z.planet.climate.season_index==1 and E.Save.boundary_stamp(z)=="35f6f5c8"
                        and choice.phase=="choice" and choice.choice_kind=="creator" and choice.choice_id==10
                        and p.kind=="famine" and p.id==10 and p.region_id==40
                        and p.society_id=="civilization_1" and p.settlement_id=="settlement_1")
                    assert(art.town.id==p.settlement_id and art.society.id==p.society_id and art.region.id==40
                        and art.region.biome=="grassland" and art.species.id=="grazer" and art.species.role=="herbivore"
                        and art.body=="grazer_hump" and math.abs(art.ratio-.8)<1e-8
                        and math.abs(art.town.population-25.209129019766)<1e-8 and art.town.food==0
                        and math.abs(art.town.food_security-.49354707050316)<1e-8
                        and art.society.technology.era==0 and art.society.subsistence=="pastoral")
                    local profile=assert(require("scripts.civic_illustration").profile(z,art.region,art.town,art.society))
                    assert(#profile.lots==4)
                    assert(o[1].id=="relief" and o[1].cost==10 and o[1].duration==3 and o[1].available
                        and o[2].id=="conserve" and o[2].cost==9 and o[2].duration==6 and o[2].available
                        and o[3].id=="observe" and o[3].cost==0 and o[3].duration==0 and o[3].available)
                end
                famine(w)
                if native then
                    assert(E.Save.can_write_new("eon_proof_famine"))
                    assert(E.Save.save(w,"eon_proof_famine"))
                    famine(assert(E.Save.load("eon_proof_famine")))
                    famine(w)
                end
                print("FAMINE EXISTING STOP 69651375 150 12 10 40 35f6f5c8")
            end
            assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",save))
        else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet",r.phase) end
    until w.meta.year>=expected[1]
    assert(turns==expected[2] and w.meta.year==expected[1] and w.planet.climate.season_index==1)
    local function check(z)
        assert(z.meta.seed==seed and E.Save.boundary_stamp(z)==expected[3],"wrong ordinary boundary")
        if seed==3874973 then
            local C=require "scripts.chronicle_view";local e=assert(C.links(z,228))
            assert(e.source=="politics" and e.kind=="government" and e.year==177 and e.society_id=="civilization_1")
            local f=assert(C.links(z,147));local site=assert(C.recorded_site(z,147))
            assert(f.kind=="founding" and f.year==121 and site.region_id==101 and f.society_id=="civilization_2")
            local town,soc;for _,a in ipairs(z.civilization.settlements) do if a.id=="settlement_3" then town=a end end
            for _,a in ipairs(z.civilization.societies) do if a.id=="civilization_2" then soc=a end end
            assert(town and town.region_id==101 and town.population>0 and soc and soc.species_id=="burrower")
            assert(require("scripts.civic_illustration").nornik_settlement_ratio(z,z.planet.map.regions[101],town,soc))
            local society=require("scripts.technology_provenance").societies(z)[1]
            local eq=assert(require("scripts.epoch_equipment").find(z,society))
            assert(society.id=="civilization_1" and eq.person.id=="lineage.civilization_1.17" and eq.person.portrait.k==873500867)
            assert(eq.rows[1].year==163 and eq.rows[1].outfit.source==178 and eq.rows[2].year==177 and eq.rows[2].outfit.source==227)
            local s=C.detail(e,z);assert(s:find("через 30 лет право на престол стало наследственным",1,true))
            local v=assert(require("scripts.figures_reader").select(z,1,2))
            assert(v.person.id=="lineage.civilization_1.2" and v.person.name=="Шелун" and v.person.portrait.k==1837343459)
            assert(v.person.status=="dead" and v.person.death_year==125)
            local rec,outfit,arch=require("scripts.figure_epoch_style").personal_look(z,v.line,v.person)
            assert(arch and rec.year==119 and outfit.source==142)
            assert(require("hybrid.figure_portrait").civic_image(v.line,v.person,outfit)=="citizen_filter_risen_net")
            -- Same already approved ordinary boundary and adult archive.
            local tech=assert(C.links(z,142))
            local art=assert(require("scripts.chronicle_equipment_art").pick(z,tech))
            assert(tech.source=="civilization" and tech.kind=="technology" and tech.year==119
                and tech.society_id=="civilization_1" and tech.region_id==0
                and tech.detail=="Управляемые фильтрационные угодья")
            assert(art.event==tech and art.line==v.line and art.person==v.person and art.when.id==142
                and art.when.year==119 and art.look.source==142 and art.look.material_source==142
                and art.image=="citizen_filter_risen_net")
            assert(require("scripts.chronicle_subsistence").read(z,tech))
            local page
            for offset=0,32,4 do
                local rows=E.Chronicle.page(z,offset,"civilization",4)
                for _,row in ipairs(rows) do if row==tech then assert(not page);page=offset end end
            end
            assert(page and page<=32)
            print(("TECH EQUIPMENT QA %d %d %s %d %d"):format(tech.id,tech.year,art.person.id,art.person.portrait.k,page))
            local reader=require "scripts.colony_house_reader"
            local ui={view="history",world=z,world_index=1,figure_line=1,figure_person=2}
            assert(reader.action(ui,"colony_open") and reader.action(ui,"colony_tree"))
            assert(reader.action(ui,"figure_tree_node_2"))
            local tree=ui.colony_page.tree;local l=tree.line
            local page=require("scripts.figure_family_tree").page(tree,z.meta.year)
            assert(page.selected==2 and page.parent==1 and l.id=="colony.civilization_1.settlement_2" and l.name=="Нелорир")
            assert(l.people[2].parent_id==l.people[1].id and l.people[1].portrait.k==487659331 and l.people[2].portrait.k==1779054217)
            for i=1,2 do assert(require("hybrid.figure_portrait").colony_likeness(z,v.line,l,l.people[i],i).file=="filter_a_risen") end
            assert(reader.action(ui,"figure_tree_story") and ui.colony_page.p==2 and reader.action(ui,"colony_epoch"))
            local p=l.people[2];local looks=require("scripts.colony_epoch_panel").rows(z,ui.colony_page,l,p)
            assert(p.name=="Наран" and p.adult_year==134 and p.death_year==154 and #looks==2)
            assert(looks[1].basis=="birth" and looks[1].kin_id==5 and looks[1].year==138 and looks[1].outfit.source==142)
            assert(looks[2].event_id==178 and looks[2].year==147 and looks[2].outfit.source==178)
            for i,image in ipairs({"citizen_filter_risen_net","citizen_filter_risen_metal"}) do
                assert(looks[i].person_id==p.id and looks[i].portrait_key==1779054217 and looks[i].image==image)
            end
            assert(reader.action(ui,"colony_epoch_back") and reader.action(ui,"colony_origin") and ui.figure_person==2)
            assert(E.Save.boundary_stamp(z)==expected[3])
        else
            -- Same ordinary world and current aquatic town at its own archived founding.
            local CV=require "scripts.chronicle_view"
            local origin=assert(CV.links(z,159));local recorded=assert(CV.recorded_site(z,159))
            assert(origin.kind=="founding" and origin.year==185 and origin.region_id==80
                and origin.society_id=="civilization_3" and recorded.event_id==159 and recorded.region_id==80 and recorded.year==185)
            local target=z.planet.map.regions[80];local town,soc=E.Civilization.region(z,80)
            assert(town and soc and town.id=="settlement_5" and soc.id=="civilization_3"
                and soc.species_id=="filter_feeder_s12" and soc.technology.era==0 and math.floor(town.population)==105)
            local body=assert(require("scripts.civic_illustration").profile(z,target,town,soc))
            assert(body.local_plate=="filter_branch_upright" and #body.lots==9
                and require("scripts.civic_shell_art").eligible(body,soc,"settlement",1148,340))
            local shell_page
            for offset=0,72,4 do
                for _,row in ipairs(E.Chronicle.page(z,offset,"civilization",4)) do
                    if row==origin then assert(not shell_page);shell_page=offset end
                end
            end
            assert(shell_page);print("SHELL QA",origin.id,origin.year,recorded.region_id,shell_page,town.population,body.local_plate,#body.lots)
            -- Same already approved 20:9 ordinary session; no new turns.
            local e=assert(require("scripts.chronicle_view").links(z,199))
            local d=assert(require("scripts.chronicle_succession_art").pick(z,e))
            assert(e.kind=="revival" and e.year==222 and d.collapse==207 and d.old.place.year==119
                and d.old.place.region_id==40 and d.new.place.year==222 and d.new.place.region_id==56
                and d.old.place.biome=="grassland" and d.new.place.biome=="grassland" and d.new.place.headcount==60)
            assert(d.old.person.name=="Саиай" and d.old.person.id=="lineage.civilization_1.1" and d.old.person.portrait.k==7887605
                and d.old.person.first_seen==119 and d.old.entry.id==92 and not d.new.person)
            local collapse=assert(require("scripts.chronicle_inheritance").read(z,e)).link.id
            assert(collapse==180 and d.new.entry.id==198)
            local page
            for offset=0,48,4 do
                local rows=E.Chronicle.page(z,offset,"civilization",4)
                for _,row in ipairs(rows) do if row==e then assert(not page);page=offset end end
            end
            assert(page==8)
            print(("SUCCESSION QA %d %d %s %d %d %d %d"):format(e.id,e.year,d.old.person.id,d.old.person.portrait.k,
                d.old.entry.id,collapse,page))
            local reader=require "scripts.figures_reader"
            local v
            for li,l in ipairs(reader.lines(z)) do
                for pi,p in ipairs(l.people) do
                    if p.id=="lineage.civilization_3.5" then assert(not v);v=assert(reader.select(z,li,pi)) end
                end
            end
            assert(v and v.line.id=="lineage.civilization_3" and v.person.name=="Реиан")
            assert(v.person.id=="lineage.civilization_3.5" and v.person.portrait.k==1550483218)
            local rows=require("scripts.figure_epoch_gallery").rows({world=z,world_index=1},v)
            local p=require "hybrid.figure_portrait"
            local birth
            for _,e in ipairs(z.civilization.figures.events) do
                if e.id==164 then assert(not birth);birth=e end
            end
            assert(birth and birth.kind=="birth" and birth.year==227 and birth.region_id==80
                and birth.society_id=="civilization_3" and birth.lineage_id==v.line.id
                and birth.parent_id==v.person.id and birth.figure_id=="lineage.civilization_3.9")
            assert(#rows==2 and rows[1].kin_id==164 and rows[1].year==227 and rows[1].outfit.source==188)
            assert(rows[2].event_id==232 and rows[2].year==244)
            assert(p.civic_image(v.line,v.person,rows[1].outfit)=="citizen_filter_branch_bed")
            assert(p.civic_image(v.line,v.person,rows[2].outfit)=="citizen_filter_branch_metal")
        end
    end
    check(w)
    if native then assert(W.save(1,w));check(assert(W.load(1))) end
    print(("TWO-WORLDS OK %d %d %d %s"):format(seed,w.meta.year,turns,expected[3]))
end
return M
