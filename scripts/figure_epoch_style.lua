-- Historical costume is a visual reconstruction, not another stored trait.
-- Society capabilities never establish ownership or a person's occupation.
local Civic=require "scripts.civic_technology_rules"
local Technology=require "scripts.technology"
local Archive=require "scripts.figure_evidence_archive"
local Portrait=require "hybrid.figure_portrait"
local Kin=require "scripts.figure_kin_story"
local M={}
local stages={
    tools={level=1,kit=1,material="local_stock"},
    agriculture={level=2,kit=2,material="worked_stock"},
    managed_filtration={level=2,kit=2,material="worked_stock"},
    seasonal_ranges={level=2,kit=2,material="worked_stock"},
    metallurgy={level=3,kit=3,material="metal_available"},
    urbanism={level=4,kit=3,material="metal_available"},
}
local function natural(n) return type(n)=="number" and n%1==0 and n>=1 and n<math.huge end
local function shape(b)
    if type(b)~="table" or b.v~=1 then return end
    if b.kind=="filter_swimmer" or b.f=="filter_a" or b.f=="filter_b" then return 1 end
    if b.f=="grazer_a" or b.f=="grazer_b" then return 2 end
    -- Flat burrower only. Multipart plans have different bearing surfaces.
    if b.s=="burrower" and b.f=="burrow" and b.kind==nil and b.parts==nil then return 3 end
    -- Flat fronds have a single known load-bearing base. Rosette/canopy
    -- plans need dedicated anchors instead of inheriting this overlay.
    if b.f=="plant" and b.kind==nil and b.parts==nil then return 4 end
end

-- A dated chapter is resolved by its original ID, not by the active
-- world year. Ordinary life views clip to death or the last known trace.
function M.date(w,line,p,event_id)
    if not (w and w.meta and natural(w.meta.year) and line and p and natural(p.first_seen)) then return end
    if event_id~=nil then
        local match
        for e in Archive.reader(w,line.society_id,true,true) do
            if e.id==event_id then
                if match then return end
                match=e
            end
        end
        if not (match and match.society_id==line.society_id and natural(match.year)
            and match.year>=p.first_seen and match.year<=w.meta.year
            and (not p.death_year or match.year<=p.death_year)
            and require("scripts.figure_observation_end").before(p,match.year) and (not line.untraced or match.year<line.untraced)) then return end
        return {year=match.year,id=match.id}
    end
    if natural(p.death_year) then return {year=p.death_year} end
    if p.status=="untraced" or line.untraced then return {year=p.first_seen} end
    if p.status=="resident" then return {year=w.meta.year,live=true} end
end
local function as_of(e,when,first)
    if not (natural(e.id) and natural(e.year) and e.year>=first) then return false end
    return e.year<when.year or e.year==when.year and (when.live or natural(when.id) and e.id<=when.id)
end

-- Find the exact founding society. Names are presentation only.
local function context(w,line,p)
    if not (w and w.meta and natural(w.meta.year) and line and p and natural(p.first_seen)
        and w.chronicle and type(w.chronicle.entries)=="table"
        and w.civilization and type(w.civilization.societies)=="table"
        and line.founding and line.founding.version==1 and natural(line.origin_year)
        and line.founding.year==line.origin_year and line.founding.society_id==line.society_id
        and line.founding.settlement_id==line.settlement_id and line.species_id==p.species_id
        and p.lineage_id==line.id and p.portrait and p.portrait.v==1) then return end
    local form=shape(line.portrait_base)
    if not form or line.portrait_base.s~=line.species_id then return end
    local society
    for _,s in ipairs(w.civilization.societies) do
        if s.id==line.society_id then
            if society then return end
            society=s
        end
    end
    if not (society and society.species_id==line.species_id and society.origin_year==line.origin_year) then return end
    local body=Portrait.reconstructed_body(line,p)
    local hump=body=="grazer_hump"
    if line.portrait_base.body=="fern_branch_walker" and body~="fern_branch_walker" then return end
    if line.portrait_base.body=="burrow_upright" and society.subsistence~="general" then return end
    if line.portrait_base.body=="grazer_hump" and (not hump or society.subsistence~="pastoral") then return end
    local facts={}
    for i,tech in ipairs(Civic.list) do
        local id,name=Civic.native_outcome(society,tech)
        if society.technologies and society.technologies[i]==id then facts[name]=stages[id] end
    end
    return form,society,facts,hump
end

local function earlier(a,b) return a.year<b.year or a.year==b.year and a.id<b.id end

-- Only a small fixed number of milestones can affect the art. Read the
-- saved Chronicle once, retaining the earliest real timestamp at each level.
local function evidence(w,society,facts,until_date,check_ids)
    local eras=Technology.eras()
    local t=society.technology
    local mechanical_name=eras[2].name
    local mechanical_years={}
    for _,h in ipairs(t and t.history or {}) do
        if h.era==1 and h.name==mechanical_name and natural(h.year) then mechanical_years[h.year]=true end
    end
    local transition=eras[1].name.." → "..mechanical_name
    local milestones,mechanical,ids={},nil,check_ids and {} or nil
    for e in Archive.reader(w,society.id,true,false) do
        if ids and natural(e.id) then ids[e.id]=ids[e.id] and 2 or 1 end
        if e.source=="civilization" and e.society_id==society.id and e.region_id==0
            and as_of(e,until_date,society.origin_year) then
            local proof=e.kind=="technology" and facts[e.detail]
            if proof then
                local prev=milestones[proof.level]
                if not prev or earlier(e,prev.event) then milestones[proof.level]={event=e,proof=proof} end
            elseif e.kind=="era_transition" and e.detail==transition and mechanical_years[e.year]
                and (not mechanical or earlier(e,mechanical)) then
                mechanical=e
            end
        end
    end
    return milestones,mechanical,mechanical_name,ids
end

local function outfit(form,when,first,milestones,mechanical,mechanical_name,water_plate,split_cassette)
    for i=#Civic.list,1,-1 do
        local row=milestones[i]
        if row and as_of(row.event,when,first) then
            local fact,best=row.event,row.proof
            local use_machines=best.kit==3 and mechanical and as_of(mechanical,when,first)
            -- A water gate is not generic city furniture. Carry the dated
            -- source of this society's earlier wet technological practice.
            local wet=milestones[2] and milestones[2].event
            local filtration=water_plate and form==1 and (i==4 or split_cassette and i==3) and not use_machines and wet
                and wet.detail==Civic.subsistence.aquatic.technology and earlier(wet,fact)
                and as_of(wet,when,first) and wet.id or nil
            return {form=form,tools_source=water_plate=="swimming" and form==1 and i==1 and fact.id or nil,filtration_source=filtration,kit=use_machines and 4 or best.kit,material=best.material,
                source=use_machines and mechanical.id or fact.id,material_source=fact.id,
                year=when.year,style=use_machines and mechanical_name or fact.detail}
        end
    end
end

-- These city objects require the same society's subsistence and metal:
-- cultivation for planting trays, seasonal pastoral routes for the scale.
-- The narrator does not assign a job or record an exchange on that basis.
local function city_sources(look,levels,ids,body)
    local branch=body=="filter_branch_upright"
    local pasture=body=="grazer_upright" or body=="grazer_hump"
    if not branch and body~="plant_mobile_frond" and body~="fern_branch_walker" and not pasture then return end
    local form=branch and 1 or pasture and 2 or 4
    local basis=branch and Civic.subsistence.aquatic.technology or pasture and Civic.subsistence.pastoral.technology or Civic.list[2].name
    if not (look and look.form==form and look.kit==3 and look.style==Civic.list[4].name) then return end
    local field=levels[2] and levels[2].event
    local metal=levels[3] and levels[3].event
    local city=levels[4] and levels[4].event
    if field and metal and city and field.detail==basis and metal.detail==Civic.list[3].name
        and field.year<metal.year and metal.year<city.year and field.id<metal.id and metal.id<city.id
        and city.id==look.source and ids[field.id]==1 and ids[metal.id]==1 and ids[city.id]==1 then
        if branch then look.filtration_source=field.id elseif pasture then look.pasture_source=field.id else look.field_source=field.id end
        look.frame_source=metal.id
    end
end

local function water_family(line,p)
    return Portrait.reconstructed_body(line,p)=="filter_b_swimming" and "swimming" or line.portrait_base.f=="filter_a"
end

function M.resolve(w,line,p,when)
    local form,society,facts,hump=context(w,line,p)
    if not (form and when and natural(when.year) and (not when.live or when.year==w.meta.year)
        and when.year>=p.first_seen and when.year<=w.meta.year
        and (not p.death_year or when.year<=p.death_year)
        and require("scripts.figure_observation_end").before(p,when.year) and (not line.untraced or when.year<line.untraced)) then return end
    if line.portrait_base.f=="filter_b" and not Portrait.swimmer_adult_at(p,when.year) then return end
    local body=Portrait.reconstructed_body(line,p)
    local swimmer=body=="filter_b_swimming" or body=="filter_a_risen" or body=="filter_branch_upright"
    local fern=body=="fern_branch_walker"
    local tall=body=="grazer_upright"
    local mobile=body=="plant_mobile_frond"
    local milestones,mechanical,name,ids=evidence(w,society,facts,when,hump or swimmer or fern or tall or mobile
        or body=="burrow_upright")
    local look=outfit(form,when,society.origin_year,milestones,mechanical,name,water_family(line,p),body=="filter_branch_upright")
    if mobile or fern or tall or hump or body=="filter_branch_upright" then city_sources(look,milestones,ids,body) end
    if fern and look and (ids[look.source]~=1 or not Portrait.civic_image(line,p,look)) then return end
    -- Earlier equipment records describe the society, even for an underage person.
    -- The renderer still denies a working outfit; only the new metal plate needs
    -- rendering eligibility here in addition to the unique historical evidence.
    if tall and look and (ids[look.source]~=1 or ids[look.material_source]~=1
        or look.kit==3 and (look.style==Civic.list[3].name or look.style==Civic.list[4].name) and not Portrait.civic_image(line,p,look)) then return end
    -- A new working plate requires an adult at the recorded date.
    -- Raw proof of the older tools remains available no matter who reads it.
    if mobile and look and look.kit==3 and (look.style==Civic.list[3].name or look.style==Civic.list[4].name)
        and (ids[look.source]~=1 or ids[look.material_source]~=1 or not Portrait.civic_image(line,p,look)) then return end
    if body=="burrow_upright" and look and (ids[look.source]~=1 or ids[look.material_source]~=1) then return end
    if hump and (not look or ids[look.source]~=1 or not Portrait.civic_image(line,p,look)) then return end
    if body=="filter_branch_upright" and look and (ids[look.source]~=1 or not Portrait.civic_image(line,p,look)) then return end
    if body=="filter_a_risen" and look and look.kit==2
        and (ids[look.source]~=1 or ids[look.material_source]~=1) then return end
    if body=="filter_b_swimming" and look and look.kit==1
        and (ids[look.source]~=1 or not Portrait.civic_image(line,p,look)) then return end
    if swimmer and look and look.filtration_source and (ids[look.source]~=1 or ids[look.filtration_source]~=1) then return end
    return look
end

local function registered(w,line,p)
    local k=p.portrait.k
    if type(line.id)~="string" or type(p.id)~="string" or not (k==0 or natural(k))
        or type(line.people)~="table" or p.first_seen<line.origin_year then return false end
    local ordinal=tonumber(p.id:sub(#line.id+2))
    if not natural(ordinal) or p.id~=line.id.."."..ordinal or line.people[ordinal]~=p then return false end
    local match
    local registry=w.civilization.figures
    for _,row in ipairs(registry and registry.lines or {}) do
        if row.id==line.id or row.society_id==line.society_id then
            if match or row~=line then return false end
            match=row
        end
    end
    return match==line
end

-- A child's recorded birth can attest that this exact parent was already
-- an adult in this society. It does NOT attest to any action or clothing.
-- Registry IDs and Chronicle IDs are deliberately kept in separate fields.
local function recorded_parent(w,line,p,early_year,late_year)
    local records,seen,by_child={},{},{}
    for _,e in ipairs(w.civilization.figures.events or {}) do
        if natural(e.id) then seen[e.id]=(seen[e.id] or 0)+1 end
        if e.kind=="birth" and type(e.figure_id)=="string" then
            by_child[e.figure_id]=(by_child[e.figure_id] or 0)+1
            if e.lineage_id==line.id and e.society_id==line.society_id and e.settlement_id==line.settlement_id
                and e.parent_id==p.id and natural(e.id) and natural(e.year) and e.year>early_year
                and e.year<late_year and e.year>p.first_seen and natural(p.adult_year) and p.adult_year<e.year
                and e.region_id==line.founding.region_id then
                records[#records+1]=e
            end
        end
    end
    if #records==0 then return end
    local known,parent_of=Kin.links(line,w.meta.year)
    local children={}
    for i,c in ipairs(line.people) do
        if c.parent_id==p.id and known(i)==c then children[c.id]=i end
    end
    local first
    for _,e in ipairs(records) do
        local i=children[e.figure_id]; local parent=i and parent_of(i)
        if seen[e.id]==1 and by_child[e.figure_id]==1 and parent and line.people[parent]==p
            and line.people[i].birth_year==e.year and (not first or earlier(e,first)) then first=e end
    end
    return first
end

-- Ordinary biographies can retain a dated previous likeness. The terminal
-- year alone cannot order a technology or a family event against death.
-- An explicitly opened chapter always keeps its own date and capabilities.
function M.personal_look(w,line,p,event_id,adult_only)
    local when=M.date(w,line,p,event_id)
    if adult_only and not (when and natural(p.adult_year) and p.adult_year<=when.year) then return when end
    local look=M.resolve(w,line,p,when)
    if event_id~=nil or not when or not look or look.kit~=2 or p.status~="dead"
        or not natural(p.death_year) or when.year~=p.death_year
        or Portrait.reconstructed_body(line,p)~="filter_a_risen" or not registered(w,line,p)
        or look.style~=Civic.subsistence.aquatic.technology then return when,look end
    local source=M.date(w,line,p,look.source)
    if not source or source.year>=p.death_year then return when,look end
    local function proven(at)
        local past=M.resolve(w,line,p,at)
        if past and past.source==look.source and past.material_source==look.material_source
            and Portrait.civic_image(line,p,past)=="citizen_filter_risen_net" then return at,past end
    end
    local at,past=proven(source)
    if at then return at,past,true end
    -- The discovery may predate adulthood. Only an independently confirmed
    -- adult family observation can then anchor the reconstruction.
    local kin=recorded_parent(w,line,p,source.year,p.death_year)
    if kin then
        at,past=proven({year=kin.year,kin_id=kin.id})
        if at then return at,past,true end
    end
    return when,look
end

local function water_comparison(w,line,p,form,first,milestones,mechanical,name,ids)
    local metal=milestones[3] and milestones[3].event
    local city=milestones[4] and milestones[4].event
    if not (water_family(line,p) and metal and city and metal.year<city.year
        and p.first_seen<city.year and natural(p.adult_year) and p.adult_year<city.year and ids[metal.id]==1 and ids[city.id]==1) then return end
    local wc={year=city.year,id=city.id}
    local branch=Portrait.reconstructed_body(line,p)=="filter_branch_upright"
    local urban=outfit(form,wc,first,milestones,mechanical,name,true,branch)
    if branch then city_sources(urban,milestones,ids,"filter_branch_upright") end
    if not (urban and urban.filtration_source and ids[urban.filtration_source]==1) then return end
    if line.portrait_base.f~="filter_a" and not (metal.year>p.first_seen and metal.year>p.adult_year) then return end
    local wm=metal.year>p.first_seen and metal.year>p.adult_year and {year=metal.year,id=metal.id}
    local worked=wm and outfit(form,wm,first,milestones,mechanical,name,true,branch)
    if not Portrait.comparison_pair(line,p,worked,urban) then
        -- A swimming reconstruction uses two dated civic milestones during
        -- this adult's life; do not silently substitute a child's registry row.
        if line.portrait_base.f~="filter_a" then return end
        local trace=recorded_parent(w,line,p,metal.year,city.year)
        if not trace then return end
        wm={year=trace.year,kin_id=trace.id} -- only facts strictly before trace.year
        worked=outfit(form,wm,first,milestones,mechanical,name,true,branch)
        if not Portrait.comparison_pair(line,p,worked,urban) then return end
    end
    return {year=wm.year,event_id=wm.id,kin_id=wm.kin_id,when=wm,outfit=worked,is_current=false},
        {year=city.year,event_id=city.id,when=wc,outfit=urban,is_current=false}
end

-- A clan record between two civic milestones can date the same adult's
-- earlier appearance. It certifies identity and age, not that they used a rack.
local function city_pair(w,line,p,form,first,milestones,mechanical,name,ids,body)
    local metal=milestones[3] and milestones[3].event
    local city=milestones[4] and milestones[4].event
    if not (metal and city and natural(p.adult_year) and p.adult_year<city.year) then return end
    local wc={year=city.year,id=city.id}
    local urban=outfit(form,wc,first,milestones,mechanical,name)
    city_sources(urban,milestones,ids,body)
    local urban_image=body=="grazer_hump" and "citizen_grazer_hump_city" or body=="grazer_upright" and "citizen_grazer_upright_city" or body=="fern_branch_walker" and "citizen_fern_branch_city" or "citizen_mobile_frond_city"
    if not (urban and urban.frame_source==metal.id and Portrait.civic_image(line,p,urban)==urban_image) then return end
    local wm
    if metal.year>p.first_seen and metal.year>p.adult_year then wm={year=metal.year,id=metal.id}
    else
        local record=recorded_parent(w,line,p,metal.year,city.year)
        if record then wm={year=record.year,kin_id=record.id} end
    end
    local opened=wm and outfit(form,wm,first,milestones,mechanical,name)
    if opened and opened.source==metal.id and Portrait.comparison_pair(line,p,opened,urban) then
        return {year=wm.year,event_id=wm.id,kin_id=wm.kin_id,when=wm,outfit=opened,is_current=false},
            {year=city.year,event_id=city.id,when=wc,outfit=urban,is_current=false}
    end
end

-- Only when an adult literally spans both documented looks. If early
-- tools were discovered before their active life, a later confirmed
-- parenthood date can anchor that era; the two ID namespaces stay disjoint.
local function burrow_comparison(w,line,p,form,first,milestones,mechanical,name,ids)
    local early=milestones[1] and milestones[1].event
    local field=milestones[2] and milestones[2].event
    if not (form==3 and early and field and early.year<field.year
        and ids[early.id]==1 and ids[field.id]==1 and natural(p.adult_year) and p.adult_year<field.year) then return end
    local late_date={year=field.year,id=field.id}
    local late=outfit(form,late_date,first,milestones,mechanical,name)
    local early_date=early.year>p.first_seen and early.year>p.adult_year and {year=early.year,id=early.id}
    if not early_date then
        local record=recorded_parent(w,line,p,early.year,field.year)
        if not record then return end
        early_date={year=record.year,kin_id=record.id}
    end
    local initial=outfit(form,early_date,first,milestones,mechanical,name)
    if not Portrait.comparison_pair(line,p,initial,late) then return end
    return {year=early_date.year,event_id=early_date.id,kin_id=early_date.kin_id,when=early_date,outfit=initial,is_current=false},
        {year=field.year,event_id=field.id,when=late_date,outfit=late,is_current=false}
end

-- This branch may have been born after its early workshop or fields opened.
-- Use a real later registry record of this adult, before the next invention;
-- never depict an underage person on the earlier discovery's date.
local function cultural_life_anchor(w,line,p,form,first,milestones,mechanical,name,ids,start)
    if not natural(p.adult_year) then return end
    for i=start,2 do
        local early=milestones[i] and milestones[i].event
        local late=milestones[i+1] and milestones[i+1].event
        if early and early.year>p.first_seen and early.year>p.adult_year then return end
        if early and late and early.year<late.year and late.year>p.adult_year
            and ids[early.id]==1 and ids[late.id]==1 then
            local record=recorded_parent(w,line,p,early.year,late.year)
            if record then
                local when={year=record.year,kin_id=record.id}
                local split=Portrait.reconstructed_body(line,p)=="filter_branch_upright"
                local before=outfit(form,when,first,milestones,mechanical,name,split,split)
                local after=outfit(form,{year=late.year,id=late.id},first,milestones,mechanical,name,split,split)
                if before and before.source==early.id and Portrait.comparison_pair(line,p,before,after) then
                    return {year=when.year,kin_id=when.kin_id,when=when,outfit=before,is_current=false}
                end
            end
        end
    end
end

-- Dated, attested looks of the same portrait. No synthetic first day or
-- retrospective filling of missing source events. An old milestone before
-- first observation can determine the existing kit but cannot be a picture.
function M.history(w,line,p)
    local form,society,facts,hump=context(w,line,p)
    if not form or not registered(w,line,p) then return {} end
    local state,death,lost=p.status,p.death_year,require("scripts.figure_observation_end").last(line,p)
    if (state~="resident" and state~="dead" and state~="untraced")
        or (state=="dead" and not natural(death)) or (state=="untraced" and not natural(lost))
        or (death and (not natural(death) or death<p.first_seen or state~="dead"))
        or (lost and not natural(lost)) then return {} end
    -- A life uses yearly stamps, not the Chronicle ID stream. Do not
    -- infer ordering relative to a person's first or terminal year.
    local last=math.min(w.meta.year,death and death-1 or math.huge,lost and lost-1 or math.huge)
    if last<p.first_seen then return {} end
    local milestones,mechanical,name,ids=evidence(w,society,facts,{year=last,live=true},true)
    local body=Portrait.reconstructed_body(line,p)
    local swimmer_b=line.portrait_base.f=="filter_b"
    if swimmer_b and not Portrait.swimmer_adult_at(p,last) then return {} end
    if body=="burrow_upright" then
        local early,field=burrow_comparison(w,line,p,form,society.origin_year,milestones,mechanical,name,ids)
        return early and {early,field} or {}
    end
    if body=="filter_a_risen" then
        local prior
        for i=1,#Civic.list do
            local row=milestones[i]
            if row then
                if prior and row.event.year<=prior.year then return {} end
                prior=row.event
            end
        end
    end
    if hump or body=="plant_mobile_frond" or body=="fern_branch_walker" or body=="grazer_upright" then
        local metal,city=city_pair(w,line,p,form,society.origin_year,milestones,mechanical,name,ids,body)
        if metal then return {metal,city} end
    end
    local working,urban=water_comparison(w,line,p,form,society.origin_year,milestones,mechanical,name,ids)
    if working then return {working,urban} end
    local anchors={}
    for _,row in pairs(milestones) do anchors[#anchors+1]=row.event end
    if mechanical then anchors[#anchors+1]=mechanical end
    table.sort(anchors,earlier) -- at most one per civic level plus one real era
    local rows,prev={},nil
    local tall=body=="grazer_upright"
    local mobile=body=="plant_mobile_frond"
    local split=body=="filter_branch_upright"
    -- A real parenthood record can date the period *between* learning to
    -- use tools and founding managed waters. It never credits a personal job.
    local rising=body=="filter_a_risen"
    local anchored_family=split or rising or body=="fern_branch_walker" or swimmer_b or tall or mobile
    if anchored_family then
        -- A proven earlier family date may anchor the existing local craft
        -- before metal. The original discovery and date are kept separate.
        local start=(swimmer_b or tall or mobile or split) and 2 or 1
        local anchor=cultural_life_anchor(w,line,p,form,society.origin_year,milestones,mechanical,name,ids,start)
        if anchor then rows[1],prev=anchor,Portrait.civic_image(line,p,anchor.outfit) end
    end
    for _,e in ipairs(anchors) do
        local when={year=e.year,id=e.id}
        local look=outfit(form,when,society.origin_year,milestones,mechanical,name,water_family(line,p),body=="filter_branch_upright")
        if mobile or body=="fern_branch_walker" or tall or hump or split then city_sources(look,milestones,ids,body) end
        local key
        if look then
            -- Do not let an unsupported later stage displace the two
            -- fitted historic pages for this body.
            if hump or body=="filter_branch_upright" or anchored_family then key=Portrait.civic_image(line,p,look)
            else key=Portrait.comparison_key(line,p,look,false) end
        end
        if split and look and look.filtration_source and ids[look.filtration_source]~=1 then key=nil end
        if key and key~=prev then
            -- A family date has no relative ordering inside its year. Two
            -- dated chapters of this body still have exact Chronicle order.
            local initial=rows[1]
            local is_later=not anchored_family or not initial or e.year>initial.year
                or mobile and initial.event_id and earlier(initial.when,e)
            if e.year>p.first_seen and is_later and (not swimmer_b or e.year>p.adult_year)
                and ids[e.id]==1 and ids[look.source]==1 and ids[look.material_source]==1 then
                rows[#rows+1]={year=e.year,event_id=e.id,when=when,outfit=look,is_current=false}
            end
            prev=key
        end
    end
    if #rows<2 then return {} end
    if #rows>3 then return {rows[1],rows[#rows-1],rows[#rows]} end
    return rows
end
-- Local houses do not acquire an origin-house identity or a copy of its
-- founding history. The society owns technology; the local register owns
-- the person and the dates at which that individual's appearance is shown.
-- A tool in this reconstruction is not an adoption by a colony or a job.
function M.colony_history(w,source,line,p,index)
    local lost=require("scripts.figure_observation_end").last(line,p)
    local f,clothing=Portrait.colony_wardrobe(w,source,line,p,index)
    if not f or not (p.status=="dead" and natural(p.death_year) or p.status=="resident" and not p.death_year
        or p.status=="untraced" and natural(lost))
        or not (w.chronicle and type(w.chronicle.entries)=="table") then return {} end
    local form,society,facts=context(w,source,source.people[1])
    if not form or (line.untraced and not natural(line.untraced)) then return {} end
    local last=math.min(w.meta.year,p.death_year and p.death_year-1 or math.huge,
        lost and lost-1 or math.huge)
    local first=math.max(p.first_seen,p.adult_year,line.origin_year)
    if last<first then return {} end
    local levels,mech,mech_name,ids=evidence(w,society,facts,{year=last,live=true},true)
    local q=w.civilization.figures.colonies;local here=line.colony.region_id
    local dates={};local changed={}
    for _,pair in pairs(levels) do
        local e=pair.event;changed[e.year]=true
        if ids[e.id]==1 and e.year>first then dates[#dates+1]={year=e.year,id=e.id} end
    end
    if mech then changed[mech.year]=true end
    local counts,births={},{}
    for _,e in ipairs(q.events or {}) do
        if natural(e.id) then counts[e.id]=(counts[e.id] or 0)+1 end
        if e.kind=="birth" and type(e.figure_id)=="string" then births[e.figure_id]=(births[e.figure_id] or 0)+1 end
    end
    local known,parentOf=Kin.links(line,w.meta.year)
    for _,e in ipairs(q.events or {}) do
        if natural(e.year) and natural(e.id) and counts[e.id]==1 and e.year>=first and e.year<=last
            and not changed[e.year] and e.lineage_id==line.id and e.society_id==line.society_id
            and e.settlement_id==line.settlement_id and e.region_id==here then
            local ok=e.kind=="observed" and index==1 and e.figure_id==p.id and e.year==line.origin_year
                and line.colony.observer and e.id==line.colony.observer.event_id
            if e.kind=="birth" and e.parent_id==p.id and type(e.figure_id)=="string" and births[e.figure_id]==1 then
                local n=tonumber(e.figure_id:match("%.(%d+)$"));local child=n and line.people[n]
                ok=child and child.id==e.figure_id and child.birth_year==e.year and parentOf(n)==index
            end
            if ok then dates[#dates+1]={year=e.year,kin_id=e.id,basis=e.kind} end
        end
    end
    -- The durable kin register survives actual eviction. The child key here
    -- is a genealogy row, NOT an invented number in the Chronicle.
    local ring=q.events or {}
    if line.archive and line.archive.version==1 and #ring==144 and natural(q.sequence) and natural(ring[1].year)
        and ring[1].id==q.sequence-143 and ring[#ring].id==q.sequence then
        local first_live=ring[1].year
        if index==1 and line.colony.observer and line.colony.observer.person_id==p.id and line.origin_year<first_live
            and first==line.origin_year and not changed[first] then
            dates[#dates+1]={year=first,kin_id=line.colony.observer.event_id,basis="observed"}
        end
        for n,ch in ipairs(line.people) do
            if ch.parent_id==p.id and natural(ch.birth_year) and ch.birth_year>=first and ch.birth_year<=last
                and not births[ch.id] and ch.birth_year<first_live and not changed[ch.birth_year] and ch.id==line.id.."."..n
                and known(n)==ch and parentOf(n)==index then
                dates[#dates+1]={year=ch.birth_year,child_index=n,basis="birth"}
            end
        end
    end
    table.sort(dates,function(a,b)return a.year<b.year or a.year==b.year and
        (a.id or a.kin_id or a.child_index)<(b.id or b.kin_id or b.child_index) end)
    local rows,seen={},{}
    local wet=form==1 and (f.body=="filter_a_risen" or f.body=="filter_b_swimming" or f.body=="filter_branch_upright")
    for _,when in ipairs(dates) do
        local e=outfit(form,when,society.origin_year,levels,mech,mech_name,f.body=="filter_b_swimming" and "swimming" or wet,f.body=="filter_branch_upright")
        city_sources(e,levels,ids,f.body)
        if e and ids[e.source]==1 and ids[e.material_source]==1 and (not e.filtration_source or ids[e.filtration_source]==1) then
            local file=clothing(e)
            if file and not seen[file] and (not rows[#rows] or rows[#rows].year<when.year) then
                seen[file]=true;rows[#rows+1]={year=when.year,event_id=when.id,kin_id=when.kin_id,child_index=when.child_index,basis=when.basis,
                    outfit=e,image=file,person_id=p.id,portrait_key=p.portrait.k}
            end
        end
    end
    if #rows>2 then return {rows[1],rows[#rows]} end
    return rows
end

return M
