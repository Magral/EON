-- Real standard worlds via the same command/choice entry as the globe.
local E=require "scripts.eon"
local S=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local function yes() return true end
local function copy(t) if type(t)~="table" then return t end; local r={};for k,v in pairs(t) do r[k]=copy(v) end;return r end
local function saved(w)
    local old=sys
    if not sys or not sys.get_save_file then
        local files={}
        sys={get_save_file=function(_,n)return "./"..n end,
            save=function(p,x)files[p]=copy(x);return true end,load=function(p)return copy(files[p] or {})end}
    end
    local name="family-regression-"..w.meta.seed
    assert(E.Save.save(w,name));local z=assert(E.Save.load(name));sys=old
    assert(E.Save.boundary_stamp(w)==E.Save.boundary_stamp(z));return z
end
local function run(seed)
    local w=assert(S.new_standard(seed,true,true))
    assert(not w.civilization.figures and not w.civilization.figures_work_enabled)
    local phase=assert(T.start(w));local chapter,founder,across,stops=nil,nil,nil,0
    while not across and w.meta.year<180 do
        if phase.phase=="seeking" then w,phase=T.advance_detached(w,yes);assert(w,phase)
        else
            stops=stops+1
            if phase.phase=="choice" and phase.choice_kind=="creator" then
                assert(E.Creator.choose(w,phase.choice_id,"observe"));E.Chronicle.collect(w)
            elseif phase.phase=="choice" and phase.choice_kind=="community" then
                local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes))
            else assert(phase.phase=="chapter" or phase.phase=="quiet") end
            phase=assert(T.start(w))
        end
        local c=w.civilization
        if #c.societies==0 then assert(not c.figures)
        else
            for _,e in ipairs(w.chronicle.entries) do
                if e.kind=="founding" and e.society_id==c.societies[1].id then chapter=e;break end
            end
            if chapter then
                local t=assert(F.founding_target(w,chapter.id))
                local a=assert(F.select(w,t.line_index,1))
                if not founder then
                    assert(w.meta.year==chapter.year,"family did not appear at the founding boundary")
                    assert(t.founder==a.person.name and t.family==a.line.name)
                    assert(a.line.founding.year==chapter.year and a.line.founding.cohort==chapter.society_origin.headcount)
                    assert(not F.follow_generation(a.line,w.meta.year));founder=t
                else
                    local i,degree=F.follow_generation(a.line,w.meta.year)
                    if i then
                        local v=F.select(w,t.line_index,i)
                        assert(v.person.status=="resident" and v.person.relation=="biological")
                        assert(t.line_id==founder.line_id and a.person.death_year and degree>=1)
                        w=saved(w)
                        assert(F.founding_target(w,chapter.id).founder==founder.founder)
                        assert(F.follow_generation(w.civilization.figures.lines[t.line_index],w.meta.year)==i)
                        -- A true bounded-log eviction is covered by the pinned founding
                        -- record; arbitrary deletion in an unfilled registry is not.
                        local h=w.civilization.figures
                        assert(#h.events<144)
                        local f=h.lines[t.line_index].founding
                        local seq=h.sequence
                        local events=h.events
                        h.events={};h.sequence=seq+144
                        for j=1,144 do h.events[j]={id=seq+j,kind="other"} end
                        assert(F.founding_target(w,chapter.id).founder==founder.founder)
                        local before=f.person_id;f.person_id="unproven";assert(not F.founding_target(w,chapter.id))
                        f.person_id=before;h.sequence=seq;h.events=events
                        local orphan=copy(a.line);orphan.untraced=w.meta.year
                        assert(not F.follow_generation(orphan,w.meta.year))
                        for _,p in ipairs(orphan.people) do p.relation="apprentice" end
                        orphan.untraced=nil;assert(not F.follow_generation(orphan,w.meta.year),"unexpected invented kinship")
                        print(("EON FAMILY NORMAL PASS seed=%d chapter=%d year=%d site=%d family=%s founder=%s/%d end=%d living=%s born=%d degree=%d stops=%d"):
                            format(seed,chapter.id,chapter.year,chapter.region_id,t.family,t.founder,
                            a.line.founding.cohort,a.person.death_year,v.person.name,v.person.birth_year,degree,stops))
                        across=true
                    end
                end
            end
        end
    end
    assert(across,"no generational link by test horizon")
end
run(104729)
run(3874973)
