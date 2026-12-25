-- Link the same exact founding, paid work, and later public result. A
-- relative who equipped a workshop is not the inventor of its technology.
local Projects=require "scripts.chronicle_project_result"
local House=require "scripts.house_duties"
local Reader=require "scripts.figures_reader"
local Kin=require "scripts.figure_kin_story"
local Names=require "scripts.species_names"
local Art=require "hybrid.figure_portrait"
local M={}

local function pos(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function unique(entries,target)
    if type(target)~="table" or not pos(target.id) then return end
    local kept
    for _,x in ipairs(entries) do
        if type(x)=="table" and (x.id==target.id or target.ref and x.ref==target.ref) then
            if kept or x~=target then return end
            kept=true
        end
    end
    return kept
end

function M.read(w,e,result)
    local d=type(e)=="table" and e.data
    local entries=w and w.chronicle and w.chronicle.entries
    if not (type(entries)=="table" and w.meta and type(w.meta.year)=="number"
        and type(d)=="table" and type(d.measure)=="table" and type(d.measure.last)=="table" and d.family=="workshop_practical" and e.source=="strategy"
        and e.kind=="strategic_finished" and pos(e.year) and e.year<=w.meta.year
        and result and result.prepared_by and result.technology_opening and unique(entries,e)) then return end
    local source,native=result.prepared_by,result.technology_opening
    if not (unique(entries,source) and unique(entries,native) and pos(source.year) and source.year<e.year and native.year==e.year
        and source.id<native.id and native.id==e.related_id and native.id<e.id
        and source.region_id==e.region_id and native.region_id==0
        and source.society_id==e.society_id and native.society_id==e.society_id
        and type(source.data)=="table" and source.data.town==d.town) then return end
    local prepare=Projects.read(source,entries)
    local paid=prepare and prepare.paid_entry
    local a=House.evidence(paid)
    local consequence=a and Projects.deed_outcome(paid,entries)
    if not (a and a.family=="craft" and a.town==d.town and a.society==e.society_id
        and consequence and consequence.entry==e) then return end

    local found,target,line
    for _,x in ipairs(entries) do
        if type(x)=="table" and x.source=="civilization" and x.kind=="founding" and x.society_id==e.society_id then
            if found or not (unique(entries,x) and pos(x.year)) or x.region_id~=e.region_id
                or x.year>=source.year or x.id>=paid.id then return end
            found=x
            target=Reader.founding_target(w,x.id)
        end
    end
    if not (target and target.founder and target.family and target.line_id==a.house) then return end
    line=Reader.lines(w)[target.line_index]
    if not (line and line.settlement_id==a.town and line.species_id and
        (not line.untraced or pos(line.untraced) and line.untraced>paid.year)) then return end
    local known,parent_of=Kin.links(line,w.meta.year)
    local founder=known(1)
    if not (founder and founder.name==target.founder) then return end
    local who,depth
    for i=2,#line.people do
        local p=known(i)
        if p and p.id==a.person and p.name==a.name and p.name~=founder.name
            and type(p.adult_year)=="number" and p.first_seen<=p.adult_year and p.adult_year<=paid.year
            and require("scripts.figure_observation_end").paid_by(p,paid.year) and (not p.death_year or p.death_year>=paid.year) then
            local parent,n=parent_of(i),1
            while parent and parent>1 and n<#line.people do parent,n=parent_of(parent),n+1 end
            if parent~=1 then return end
            who,depth=p,n
            break
        end
    end
    local recipe=who and who.portrait
    local artkey=type(recipe)=="table" and recipe.k
    if not (type(line.portrait_base)=="table" and type(artkey)=="number"
        and artkey>=0 and artkey<2147483647 and artkey%1==0 and recipe.v==1) then return end
    local art=Art.describe(line,who)
    if not (art and art.body and not art.plan) then return end
    local tech=d.measure.last.native_technology=="metallurgy" and "освоить металлургию"
        or ("освоить технологию «%s»"):format(native.detail)
    local beginning=("В %d-м среди первых жителей посёлка был %s. "):format(found.year,founder.name)
    local development=("В %d-м за оснастку здешней мастерской отвечал его потомок %s. "):format(paid.year,who.name)
    local result_line="Позже отдельная работа помогла обществу "..tech.."."
    return {entry=e,founding=found,opening=native,paid=paid,line=line,who=who,depth=depth,
        species=Names.display(w.meta.seed,line.species_id),species_role=Names.role(line.species_id),body=beginning..development..result_line}
end

function M.draw(s,x,y,w,h,story,u)
    local c,top=u.colors,y+h*.5
    u.box(s,x,y,w,h,c.panel_alt)
    local portrait=Art.draw(story.line,story.who,x,top-109,161,nil,{w=w-30,h=150})
    if not portrait then return false end
    s.nodes[#s.nodes+1]=portrait
    u.box(s,x,top-4,w-10,2,c.accent_dark)
    u.text(s,x,top-19,"РОД «"..story.line.name.."»",.53,c.accent)
    u.text(s,x,top-196,story.who.name.." · ГОД РАБОТЫ "..story.paid.year,.58,c.text)
    u.text(s,x,top-211,story.species.." · "..story.species_role,.45,c.text)
    u.text(s,x,top-226,"РЕКОНСТРУКЦИЯ ОБЛИКА",.39,c.muted)
    u.button(s,x,top-251,w-29,29,"К ПЕРВЫМ ЖИТЕЛЯМ · ГОД "..story.founding.year,"history_event_"..story.founding.id,false)
    return true
end
return M
