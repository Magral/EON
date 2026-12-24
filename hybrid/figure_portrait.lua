-- Personal Chronicle likeness. No picture in a save: the family keeps the
-- illustrated species cutout/parts as observed, and each member keeps a tiny
-- versioned pigment/morph key. Never sample mutable appearance on the reader.
local Fauna=require "hybrid.story_fauna"
local Morph=require "hybrid.story_morphology"
local M={VERSION=1}
local MOD=2147483647
local function mix(seed,text)
    local k=math.floor(tonumber(seed) or 0)%MOD
    for i=1,#text do k=(k*131+text:byte(i))%MOD end
    for _=1,3 do k=(k*48271+17)%MOD end
    return k
end
local function q(n)return math.floor(n*1000+.5) end
function M.record(w,l,p)
    if not (w.civilization and w.civilization.founding_families_version==1 and p and l and p.lineage_id==l.id
        and l.species_id==p.species_id and type(p.id)=="string") then return end
    if p.portrait then return end
    local b=l.portrait_base
    if not b then
        local sp
        for _,s in ipairs(w.planet.biosphere.species or {}) do if s.id==l.species_id then sp=s;break end end
        local file,ratio,tint,_,plan=Fauna.shape(sp,w.meta.seed)
        if not file then return end
        -- All members pictured from the same observation share this immutable
        -- base; do not duplicate plant fronds or mineral plates per person.
        b={v=1,s=l.species_id,f=file,r=q(ratio),t={q(tint[1]),q(tint[2]),q(tint[3])},
           k=mix(w.meta.seed,l.id..":"..l.species_id)}
        if plan then
            b.kind=plan.kind;b.parts={}
            for _,e in ipairs(plan.parts) do
                b.parts[#b.parts+1]={e.sprite,q(e.x),q(e.y),q(e.w),q(e.h),q(e.angle or 0),
                    q(e.shade or 1),e.pivot=="center" and 1 or 0,e.mirror and 1 or 0}
            end
        end
        l.portrait_base=b
    end
    if b.v==1 and b.s==p.species_id then
        p.portrait={v=1,k=mix(b.k,p.id)}
    end
end
-- A distinct founding-population likeness, not a civic technology overlay.
-- The ecology keeps its cutout and the society keeps its existing taxon ID.
-- Keys are the flipbook IDs. The source cutout and the confirmed taxon
-- must both match: another ecotype never inherits a shape just by name.
local bodies={
    plant_mobile_frond={source="plant",species="spore_fern",flat_branches=true,pixels={720,760}},
    fern_branch_walker={source="plant",species="spore_fern",nested_split=true,pixels={720,768}},
    burrow_upright={source="burrow",species="burrower",pixels={640,720}},
    grazer_upright={source="grazer_a",species="grazer",pixels={620,840}},
    grazer_hump={source="grazer_b",species="grazer",pixels={704,880}},
    filter_a_risen={source="filter_a",species="filter_feeder",pixels={896,540}},
    filter_branch_upright={source="filter_a",species="filter_feeder",split_only=true,pixels={768,640}},
    filter_b_swimming={source="filter_b",species="filter_feeder",flat_branches=true,pixels={1024,396}},
}
local ordinary_bodies={filter_a="filter_a_risen",burrow="burrow_upright",filter_b="filter_b_swimming",plant="plant_mobile_frond",grazer_a="grazer_upright",grazer_b="grazer_hump"}
-- Keep the matched split with this family's own flat plate at founding.
-- A taxon-name suffix alone never establishes a history or a body.
local function founding_flat_split(w,l,root,first_source,second_source)
    local bio=w and w.planet and w.planet.biosphere
    local b=l and l.portrait_base
    if not (bio and w.meta and type(w.meta.seed)=="number" and b and type(l.origin_year)=="number"
        and b.s==l.species_id and type(b.s)=="string" and b.s:match("^"..root.."_s%d+$")
        and (b.f==first_source or b.f==second_source) and not b.kind and not b.parts) then return end
    local child
    for _,s in ipairs(bio.species or {}) do
        if s.id==b.s then if child then return end;child=s end
    end
    if not (child and child.parent_species_id==root and child.role=="herbivore"
        and type(child.parent_lineage_id)=="string" and type(child.origin_year)=="number"
        and child.origin_year>=0 and child.origin_year<=l.origin_year) then return end
    local file,_,_,_,plan=Fauna.shape(child,w.meta.seed)
    if file~=b.f or plan then return end
    local id
    for _,e in ipairs(bio.speciation_log or {}) do
        if e.child_species_id==child.id then
            if id or type(e.id)~="number" or e.id%1~=0 or e.id<1
                or b.s~=root.."_s"..e.id or e.parent_species_id~=child.parent_species_id
                or e.parent_lineage_id~=child.parent_lineage_id or e.year~=child.origin_year
                or e.child_lineage_id~=child.parent_lineage_id.."/S"..e.id then return end
            -- Later ordinary mutations append /N to this same species;
            -- never let those become additional founder generations.
            local ancestry=child.lineage_id
            if type(ancestry)~="string" or ancestry:sub(1,#e.child_lineage_id)~=e.child_lineage_id
                or ancestry:sub(#e.child_lineage_id+1):gsub("/%d+","")~="" then return end
            id=e.id
        end
    end
    return id
end
local function positive_integer(n)
    return type(n)=="number" and n>=1 and n<math.huge and n%1==0
end
local function continuing(branch,ancestor)
    return type(branch)=="string" and type(ancestor)=="string" and branch:sub(1,#ancestor)==ancestor
        and branch:sub(#ancestor+1):gsub("/%d+","")==""
end
-- Both actual ecological edges must exist at the moment of this founding.
-- Names only cross-check the records; a guessed compound suffix is not evidence.
local function founding_nested_fern(w,l)
    local bio=w and w.planet and w.planet.biosphere
    local b=l and l.portrait_base
    if not (bio and w.meta and type(w.meta.seed)=="number" and b and b.f=="plant" and not b.kind and not b.parts
        and b.s==l.species_id and type(b.s)=="string" and positive_integer(l.origin_year)) then return end
    local root="spore_fern"
    local a,n=b.s:match("^"..root.."_s(%d+)_s(%d+)$")
    a,n=tonumber(a),tonumber(n)
    if not (positive_integer(a) and positive_integer(n) and a<n and b.s==root.."_s"..a.."_s"..n) then return end
    local parent=root.."_s"..a
    local selected,older,original
    for _,sp in ipairs(bio.species or {}) do
        if sp.id==b.s then if selected then return end;selected=sp
        elseif sp.id==parent then if older then return end;older=sp
        elseif sp.id==root then if original then return end;original=sp end
    end
    if not (selected and older and original and selected.role=="producer" and older.role=="producer" and original.role=="producer"
        and selected.parent_species_id==parent and older.parent_species_id==root and not original.parent_species_id
        and positive_integer(selected.origin_year) and positive_integer(older.origin_year)
        and older.origin_year<selected.origin_year and selected.origin_year<=l.origin_year) then return end
    local file,_,_,_,plan=Fauna.shape(selected,w.meta.seed)
    if file~=b.f or plan then return end
    local first,second
    for _,r in ipairs(bio.speciation_log or {}) do
        if r.child_species_id==parent or r.id==a then
            if first or r.child_species_id~=parent or r.id~=a or r.parent_species_id~=root
                or r.year~=older.origin_year or r.parent_lineage_id~=older.parent_lineage_id
                or not continuing(r.parent_lineage_id,root)
                or r.child_lineage_id~=r.parent_lineage_id.."/S"..a
                or not continuing(older.lineage_id,r.child_lineage_id)
                or not continuing(original.lineage_id,r.parent_lineage_id) then return end
            first=r
        elseif r.child_species_id==b.s or r.id==n then
            if second or r.child_species_id~=b.s or r.id~=n or r.parent_species_id~=parent
                or r.year~=selected.origin_year or r.parent_lineage_id~=selected.parent_lineage_id
                or type(r.parent_lineage_id)~="string" or r.child_lineage_id~=r.parent_lineage_id.."/S"..n
                or not continuing(selected.lineage_id,r.child_lineage_id)
                or not continuing(older.lineage_id,r.parent_lineage_id) then return end
            second=r
        end
    end
    if not (first and second and continuing(second.parent_lineage_id,first.child_lineage_id)) then return end
    return a,n
end
local function body_origin(l,kind)
    local recipe=bodies[kind]
    local b,o=l and l.portrait_base,l and l.founding
    local founder=l and l.people and l.people[1]
    local taxon=recipe and b and type(b.s)=="string" and (
        not recipe.split_only and not recipe.nested_split and b.s==recipe.species
        or recipe.nested_split and positive_integer(b.parent_split) and positive_integer(b.split)
            and b.parent_split<b.split and b.s==recipe.species.."_s"..b.parent_split.."_s"..b.split
        or (recipe.split_only or recipe.species=="grazer") and type(b.split)=="number" and b.split>=1
            and b.split%1==0 and b.s==recipe.species.."_s"..b.split
        or recipe.flat_branches and b.s:match("^"..recipe.species.."_s%d+$")~=nil)
    return taxon and b.v==1 and b.f==recipe.source and l.species_id==b.s
        and b.kind==nil and b.parts==nil
        and o and o.version==1 and o.society_id==l.society_id and o.settlement_id==l.settlement_id
        and o.year==l.origin_year and type(o.year)=="number"
        and founder and founder.id==o.person_id and founder.first_seen==o.year
        and founder.species_id==b.s and founder.lineage_id==l.id
end
function M.record_founding_body(line,w)
    local body=line.portrait_base and ordinary_bodies[line.portrait_base.f]
    local b=line.portrait_base
    if not b or b.body then return end
    b.split=founding_flat_split(w,line,"grazer","grazer_a","grazer_b")
    if b.f=="filter_a" then
        local split=founding_flat_split(w,line,"filter_feeder","filter_a")
        if split then b.split,body=split,"filter_branch_upright" end
    end
    if b.f=="plant" then
        local parent,split=founding_nested_fern(w,line)
        if split then b.parent_split,b.split,body=parent,split,"fern_branch_walker" end
    end
    if body_origin(line,body) then b.body=body else b.split,b.parent_split=nil,nil end
end
function M.reconstructed_body(l,p)
    local body=l and l.portrait_base and l.portrait_base.body
    if not (l and p and p.portrait and p.portrait.v==1 and p.lineage_id==l.id
        and p.species_id==l.species_id and body_origin(l,body)
        and type(p.id)=="string" and type(p.first_seen)=="number" and p.first_seen>=l.origin_year) then return end
    local n=tonumber(p.id:sub(#l.id+2))
    if n and p.id==l.id.."."..n and l.people[n]==p then
        if body=="fern_branch_walker" then
            local k=l.portrait_base.k
            if type(k)~="number" or k<0 or k>=MOD or k%1~=0
                or p.portrait.k~=mix(k,p.id) then return end
        end
        return body
    end
end

-- Restrict the founding chapter to the saved adult individual's illustrated
-- society body. The ecological silhouette is not a fallback for this use.
function M.founding_likeness(l,p,year)
    if not (l and p and require("scripts.figure_observation_end").before(p,year) and p==l.people[1] and p.first_seen==year and p.adult_year==year
        and (p.status=="resident" or p.status=="dead" or p.status=="untraced")
        and (not p.death_year or type(p.death_year)=="number" and p.death_year>year)
        and (not l.untraced or type(l.untraced)=="number" and l.untraced>year)) then return end
    local body=M.reconstructed_body(l,p)
    if not body then return end
    local b,r=l.portrait_base,p.portrait
    local function bounded(n,lo,hi) return type(n)=="number" and n%1==0 and n>=lo and n<=hi end
    if not (bounded(b.k,0,MOD-1) and bounded(r.k,0,MOD-1) and r.k==mix(b.k,p.id)
        and bounded(b.r,1,10000) and type(b.t)=="table") then return end
    for i=1,3 do if not bounded(b.t[i],0,1000) then return end end
    return body
end

-- Only a person with a dated birth and a matching parent in the same
-- recorded species can show the young fern reconstruction. This does not
-- write a body key, infer a growth event, or override the stored identity.
local function natural(n)
    return type(n)=="number" and n%1==0 and n>=1 and n<math.huge
end
function M.frond_youth(l,p,year)
    if not require("scripts.figure_observation_end").before(p,year) or M.reconstructed_body(l,p)~="plant_mobile_frond" or not natural(year)
        or not natural(p.birth_year) or p.birth_year~=p.first_seen or year<p.birth_year
        or not natural(p.adult_year) or year>=p.adult_year
        or p.relation~="biological" or type(p.parent_id)~="string"
        or p.portrait.k~=mix(l.portrait_base.k,p.id) then return false end
    if p.death_year and (not natural(p.death_year) or year>p.death_year)
        or l.untraced and (not natural(l.untraced) or year>=l.untraced) then return false end
    local i=tonumber(p.parent_id:sub(#l.id+2))
    local parent=natural(i) and l.people[i]
    return not not (parent and parent~=p and parent.id==p.parent_id and parent.lineage_id==l.id
        and parent.species_id==l.species_id and natural(parent.adult_year)
        and parent.adult_year<=p.birth_year and (not parent.death_year or natural(parent.death_year)
            and p.birth_year<=parent.death_year))
end

-- Shared anatomical proportions, not the founder's pose or personal pigment.
function M.founding_population_body(line)
    local founder=line and line.people and line.people[1]
    local body=M.reconstructed_body(line,founder)
    if body then
        local pixels=bodies[body].pixels
        return body,pixels[1]/pixels[2]
    end
end

local pigments={
    {.96,.63,.24},{.35,.76,.69},{.80,.36,.22},{.72,.59,.79},
    {.90,.78,.48},{.43,.68,.45},{.56,.69,.83},{.71,.41,.42}
}
local function random(k)
    return function()k=(k*48271+17)%MOD; return k/MOD end
end
function M.describe(l,p)
    if not (p and l and p.lineage_id==l.id and l.species_id==p.species_id) then return end
    local b,r=l.portrait_base,p.portrait
    if not (b and b.v==1 and b.s==l.species_id and type(b.k)=="number"
        and type(b.f)=="string" and type(b.r)=="number" and type(b.t)=="table"
        and r and r.v==1 and type(r.k)=="number") then return end
    local roll=random(r.k)
    local family=pigments[1+b.k%#pigments]
    local individual=pigments[1+math.floor(roll()*#pigments)]
    local f={file=b.f,ratio=b.r*.001*(.87+.28*roll()),tint={b.t[1]*.001,b.t[2]*.001,b.t[3]*.001},
        family=family,ink=individual,pose=(roll()-.5)*2,mark_x=roll(),mark_y=roll(),variation=roll(),
        flip=roll()<.5 and -1 or 1}
    local body=M.reconstructed_body(l,p)
    if body then
        f.body=body
        f.file=body
        local pixels=bodies[body].pixels
        f.ratio=(pixels[1]/pixels[2])*(.94+.12*f.variation)
        for i=1,3 do f.tint[i]=.55+f.tint[i]*.45 end
    end
    if b.parts and b.kind then
        local plan={ratio=f.ratio,kind=b.kind,parts={}}
        for i,e in ipairs(b.parts) do
            -- Shift anchored painted parts gently; preserve overlaps, joints
            -- and the count and type of organs recorded for this species.
            local shape=.96+.09*roll()
            local lean=(roll()-.5)*(e[8]==1 and 5 or 13)
            plan.parts[i]={sprite=e[1],x=e[2]*.001,y=e[3]*.001,
                w=e[4]*.001*shape,h=e[5]*.001*(.94+.14*roll()),
                angle=e[6]*.001+lean,shade=e[7]*.001,pivot=e[8]==1 and "center" or nil,mirror=e[9]==1}
        end
        f.plan=plan
    end
    return f
end
-- Match named observations to their own register; missing rows inside a
-- live event ring are not equivalent to proved chronological eviction.
local observation=require("scripts.colony_house_identity").observation
local function only(rows,field,id)
    local result
    for _,e in ipairs(rows or {}) do if e[field]==id then if result then return end;result=e end end
    return result
end
function M.colony_likeness(w,source,l,p,index)
    local c=w and w.civilization;local h=c and c.figures;local q=h and h.colonies;local o=l and l.colony
    local sf=source and source.founding;local b=l and l.portrait_base
    if not (c and c.colony_houses_version==1 and h and q and q.version==1 and type(o)=="table" and type(sf)=="table" and source~=l
        and w.meta and positive_integer(w.meta.year) and type(w.meta.seed)=="number"
        and type(l.id)=="string" and type(l.settlement_id)=="string" and type(l.species_id)=="string" and type(l.people)=="table"
        and type(source.id)=="string" and type(source.people)=="table" and type(source.people[1])=="table"
        and positive_integer(sf.year) and positive_integer(o.year) and l.origin_year==o.year and positive_integer(o.region_id) and positive_integer(o.cohort)
        and sf.year<=o.year and source.society_id==l.society_id and source.species_id==l.species_id and source.settlement_id~=l.settlement_id
        and only(h.lines,"society_id",l.society_id)==source and only(q.lines,"id",l.id)==l and only(q.lines,"settlement_id",l.settlement_id)==l
        and p and positive_integer(index) and l.people[index]==p and p.id==l.id.."."..index
        and not l.founding and type(o.source_settlement)=="string" and o.source_settlement~=l.settlement_id
        and positive_integer(o.source_region_id) and o.source_region_id~=o.region_id
        and b and b.v==1 and b.s==l.species_id and b.k==mix(w.meta.seed,l.id..":"..l.species_id)
        and p.portrait and p.portrait.v==1 and p.portrait.k==mix(b.k,p.id) and positive_integer(p.adult_year)
        and positive_integer(p.first_seen) and p.first_seen<=p.adult_year and p.adult_year<=w.meta.year and (not p.death_year or positive_integer(p.death_year) and p.death_year>p.adult_year)
        and require("scripts.figure_observation_end").before(p,p.adult_year) and (not l.untraced or p.adult_year<l.untraced)) then return end
    local society=only(c.societies,"id",l.society_id);local sp=only(w.planet.biosphere.species,"id",l.species_id)
    if not (society and society.species_id==l.species_id and sp and sf.society_id==society.id
        and sf.settlement_id==source.settlement_id and positive_integer(sf.region_id) and positive_integer(sf.cohort)
        and source.portrait_base and source.portrait_base.f==b.f and source.portrait_base.s==b.s
        and source.portrait_base.k==mix(w.meta.seed,source.id..":"..source.species_id) and source.people[1].portrait
        and source.people[1].portrait.k==mix(source.portrait_base.k,source.people[1].id)
        and not b.kind and not b.parts and type(b.t)=="table" and type(b.t[1])=="number" and type(b.t[2])=="number" and type(b.t[3])=="number"
        and observation(h,source,source.people[1],sf,sf.region_id)
        and observation(q,l,l.people[1],o.observer,o.region_id)) then return end
    local known,parent_of=require("scripts.figure_kin_story").links(l,w.meta.year)
    local i=index
    while i>1 do if not known(i) then return end;local j=parent_of(i);if not j or j>=i then return end;i=j end
    if not known(1) then return end
    local body=M.founding_population_body(source)
    if not body then return end
    -- Species body geometry only. All pose, colours, markings and variability
    -- below come from the colony member's own recipe, never the society founder.
    local f=M.describe(l,p);if not f or f.plan then return end
    local size=bodies[body].pixels
    f.file,f.body=body,body;f.ratio=size[1]/size[2]*(.94+.12*f.variation)
    for k=1,3 do f.tint[k]=.55+f.tint[k]*.45 end
    return f
end

-- Native sizes of the flat painted plates used by the ordinary reader.
-- Large frames are opt-in: history, trees and unknown multipart pivots
-- retain the old scale. Do not trade a larger box for a magnified atlas.
local flat_pixels={
    filter_a={480,173}, filter_b={480,181},
    grazer_a={480,419}, grazer_b={480,321},
    plant={480,340}, burrow={471,226},
}
local young_frond_pixels={640,676}
function M.fit_frame(f,fit,sx,sy)
    local pixels=not f.plan and (f.young and young_frond_pixels or f.body and bodies[f.body].pixels or flat_pixels[f.file])
    if not (pixels and fit and fit.w>0 and fit.h>0 and sx>0 and sy>0 and f.ratio>0) then return end
    local h=math.min(fit.h,fit.w/f.ratio,pixels[2]/sy,pixels[1]/(sx*f.ratio))
    return h*f.ratio,h
end
-- Catalogue of registered overlay anchors. A mature culture may be real but
-- lack an appropriate illustrated recipe; in that case preserve its old view.
local civic_plates={
    -- native artwork extent, focus in body UV, and framing multipliers
    filter_a_risen={form=1,sw=140,sh=100,left=756,top=326},
    filter_branch_upright={form=1,sw=132,sh=246,left=630,top=173},
    filter_a={form=1,sw=600,sh=265,fx=.84,fy=.60,mw=1.64,mh=1.35},
    filter_b={form=1,sw=584,sh=242,fx=.77,fy=.606,mw=1.28,mh=1.51},
    filter_b_swimming={form=1,sw=1024,sh=396},
    plant={form=4,sw=540,sh=365,fx=.43,fy=.67,mw=1.30,mh=1.75},
    plant_mobile_frond={form=4,sw=720,sh=760},
    fern_branch_walker={form=4,sw=132,sh=116,left=0,top=501},
    burrow_upright={form=3,sw=368,sh=307,top=100,texture="figure_burrow_era"},
    grazer_upright={form=2,sw=620,sh=840},
    grazer_hump={form=2,sw=704,sh=880},
    grazer_a={form=2,sw=636,sh=419,fx=.93,fy=.18,mw=1.76,mh=2.42},
}
local function wet_city_evidence(era)
    return type(era.filtration_source)=="number"
        and era.filtration_source>0 and era.filtration_source<era.source
end
local function late_filter_image(era)
    if era.kit~=3 or era.material~="metal_available" then return end
    local c=require "scripts.civic_technology_rules"
    if era.style==c.list[3].name then return "citizen_filter_a_metal" end
    if era.style==c.list[4].name and wet_city_evidence(era) then return "citizen_filter_a_city" end
end
-- A flat or upright swimmer keeps its own face before reaching working age.
-- Early societal knowledge never grants an adult plate to a juvenile.
function M.swimmer_adult_at(person,year)
    return person and positive_integer(person.first_seen) and positive_integer(person.adult_year)
        and positive_integer(year) and person.first_seen<=person.adult_year and person.adult_year<=year
        and require("scripts.figure_observation_end").before(person,year) and (not person.death_year or positive_integer(person.death_year) and person.death_year>person.adult_year)
end
local function civic_frame(l,p,era,resolved)
    if not (type(era)=="table"
        and type(era.source)=="number" and era.source>0 and era.material_source==era.source
        and type(era.year)=="number" and p and p.first_seen and require("scripts.figure_observation_end").before(p,era.year) and era.year>=p.first_seen
        and (not p.death_year or era.year<=p.death_year)) then return false end
    local f=resolved or M.describe(l,p)
    local spec=f and not f.plan and civic_plates[f.file]
    if not spec or era.form~=spec.form then return false end
    if l.portrait_base.body=="fern_branch_walker" and f.body~="fern_branch_walker" then return false end
    -- A society can already have working gear when a child is born. Apply
    -- the dated adult gate in the renderer as well as in the family tree:
    -- opening the same child in the reader must not dress them as a worker.
    if f.body=="fern_branch_walker" then
        local c=require "scripts.civic_technology_rules"
        return positive_integer(p.adult_year) and p.adult_year>=p.first_seen and era.year>=p.adult_year
            and (not p.death_year or p.death_year>p.adult_year)
            and ((era.kit==1 and era.material=="local_stock" and era.style==c.list[1].name)
              or (era.kit==2 and era.material=="worked_stock" and era.style==c.list[2].name)
              or (era.kit==3 and era.material=="metal_available" and (era.style==c.list[3].name
                or era.style==c.list[4].name and era.year>p.adult_year
                    and (not p.death_year or era.year<p.death_year)
                    and (not l.untraced or positive_integer(l.untraced) and era.year<l.untraced)
                    and positive_integer(era.field_source) and positive_integer(era.frame_source)
                    and era.field_source<era.frame_source and era.frame_source<era.source)))
    end
    if (f.body=="burrow_upright" or f.body=="plant_mobile_frond" or f.body=="grazer_upright")
        and not (type(p.adult_year)=="number" and p.adult_year%1==0
            and p.adult_year>=p.first_seen and p.adult_year<=era.year
            and (not p.death_year or p.death_year>p.adult_year)) then return false end
    if l.portrait_base.body=="grazer_upright" and f.file~="grazer_upright" then return false end
    -- These plates fit only this confirmed broad-bodied adult.
    -- In particular, metal spacing will not fit the flat atlas quad.
    if l.portrait_base.body=="grazer_hump" or f.body=="grazer_hump" then
        local c=require "scripts.civic_technology_rules"
        return f.file=="grazer_hump" and type(p.adult_year)=="number"
            and p.adult_year%1==0 and p.adult_year>=p.first_seen and era.year>=p.adult_year
            and (not p.death_year or p.death_year>p.adult_year)
            and ((era.kit==1 and era.material=="local_stock" and era.style==c.list[1].name)
              or (era.kit==2 and era.material=="worked_stock" and era.style==c.subsistence.pastoral.technology)
              or (era.kit==3 and era.material=="metal_available" and era.style==c.list[3].name)
              or (era.kit==3 and era.material=="metal_available" and era.style==c.list[4].name
                and era.year>p.adult_year and (not p.death_year or era.year<p.death_year)
                and (not l.untraced or positive_integer(l.untraced) and era.year<l.untraced)
                and type(l.portrait_base.k)=="number" and p.portrait.k==mix(l.portrait_base.k,p.id)
                and positive_integer(era.pasture_source) and positive_integer(era.frame_source)
                and era.pasture_source<era.frame_source and era.frame_source<era.source))
    end
    if (f.file=="grazer_a" or f.file=="grazer_upright") and era.kit==2 then
        local c=require "scripts.civic_technology_rules"
        return type(p.adult_year)=="number" and era.year>=p.adult_year
            and era.material=="worked_stock" and era.style==c.subsistence.pastoral.technology
    end
    if f.file=="filter_branch_upright" then
        local c=require "scripts.civic_technology_rules"
        return type(p.adult_year)=="number" and p.adult_year%1==0
            and p.adult_year>=p.first_seen and era.year>=p.adult_year
            and (not p.death_year or p.death_year>p.adult_year)
            and ((era.kit==1 and era.material=="local_stock" and era.style==c.list[1].name)
              or (era.kit==2 and era.material=="worked_stock" and era.style==c.subsistence.aquatic.technology)
              or (era.kit==3 and era.material=="metal_available" and era.style==c.list[3].name
                and era.year>p.adult_year and wet_city_evidence(era))
              or (era.kit==3 and era.material=="metal_available" and era.style==c.list[4].name
                and era.year>p.adult_year and (not p.death_year or era.year<p.death_year)
                and (not l.untraced or positive_integer(l.untraced) and era.year<l.untraced)
                and type(l.portrait_base.k)=="number" and p.portrait.k==mix(l.portrait_base.k,p.id)
                and wet_city_evidence(era) and positive_integer(era.frame_source)
                and era.filtration_source<era.frame_source and era.frame_source<era.source))
    end
    if l.portrait_base.body=="filter_a_risen" and f.file~="filter_a_risen" then return false end
    if f.file=="filter_a_risen" then
        local c=require "scripts.civic_technology_rules"
        return type(p.adult_year)=="number" and p.adult_year%1==0
            and p.adult_year>=p.first_seen and era.year>=p.adult_year
            and (not p.death_year or p.death_year>p.adult_year)
            and ((era.kit==1 and era.material=="local_stock" and era.style==c.list[1].name)
              or (era.kit==2 and era.material=="worked_stock" and era.style==c.subsistence.aquatic.technology
                    and era.year>p.adult_year and (not p.death_year or era.year<p.death_year)
                    and (not l.untraced or type(l.untraced)=="number" and era.year<l.untraced)
                    and p.portrait.k==mix(l.portrait_base.k,p.id))
              or late_filter_image(era)~=nil)
    end
    if f.file=="filter_a" and era.kit==3 then
        return type(p.adult_year)=="number" and era.year>=p.adult_year
            and l.portrait_base.kind==nil and l.portrait_base.parts==nil
            and late_filter_image(era)~=nil
    end
    if f.file=="filter_b" or f.file=="filter_b_swimming" then
        if not M.swimmer_adult_at(p,era.year) then return false end
        local c=require "scripts.civic_technology_rules"
        if f.file=="filter_b_swimming" and era.kit==1 then
            return era.material=="local_stock" and era.style==c.list[1].name and era.tools_source==era.source
                and type(l.portrait_base.k)=="number" and p.portrait.k==mix(l.portrait_base.k,p.id)
                and era.year>p.adult_year and (not p.death_year or era.year<p.death_year)
                and (not l.untraced or positive_integer(l.untraced) and era.year<l.untraced)
        end
        if f.file=="filter_b_swimming" and era.style==c.list[4].name then
            return era.kit==3 and era.material=="metal_available" and wet_city_evidence(era) and type(p.adult_year)=="number"
                and era.year>p.adult_year
        end
        -- The wet filtration bed and the metal frame are dated cultural
        -- reconstructions, not a profession or a personal fabrication event.
        return (era.kit==2 and era.material=="worked_stock" and era.style==c.subsistence.aquatic.technology)
            or (era.kit==3 and era.material=="metal_available" and era.style==c.list[3].name)
    end
    if f.file=="burrow_upright" then
        local c=require "scripts.civic_technology_rules"
        return (era.kit==1 and era.material=="local_stock" and era.style==c.list[1].name)
            or (era.kit==2 and era.material=="worked_stock" and era.style==c.list[2].name)
    end
    if f.file=="plant_mobile_frond" then
        local c=require "scripts.civic_technology_rules"
        return (era.kit==1 and era.material=="local_stock" and era.style==c.list[1].name)
            or (era.kit==2 and era.material=="worked_stock" and era.style==c.list[2].name)
            or (era.kit==3 and era.material=="metal_available" and era.year>p.adult_year
                and (era.style==c.list[3].name or era.style==c.list[4].name
                    and positive_integer(era.field_source) and positive_integer(era.frame_source)
                    and era.field_source<era.frame_source and era.frame_source<era.source
                    and (not p.death_year or era.year<p.death_year)
                    and (not l.untraced or type(l.untraced)=="number" and era.year<l.untraced)))
    end
    if f.file=="grazer_upright" then
        local c=require "scripts.civic_technology_rules"
        return (era.kit==1 and era.material=="local_stock" and era.style==c.list[1].name)
            or (era.kit==3 and era.material=="metal_available" and (era.style==c.list[3].name or era.style==c.list[4].name
                and era.year>p.adult_year and (not p.death_year or era.year<p.death_year)
                and (not l.untraced or type(l.untraced)=="number" and era.year<l.untraced)
                and positive_integer(era.pasture_source) and positive_integer(era.frame_source)
                and era.pasture_source<era.frame_source and era.frame_source<era.source))
    end
    if era.kit==1 then return era.material=="local_stock" end
    -- Worked stock is shared by farming, grazing and filtration. Match the
    -- precise registered society milestone, not just its ordinal or material.
    return f.file=="plant" and era.kit==2 and era.material=="worked_stock"
        and era.style==require("scripts.civic_technology_rules").list[2].name
end
function M.civic_frame(l,p,era) return civic_frame(l,p,era) end
-- Renderer-authoritative key: a style name alone never adds an appearance.
local function civic_image(l,p,era,resolved)
    if not civic_frame(l,p,era,resolved) then return end
    local f=l.portrait_base.f
    local body=resolved and resolved.body or M.reconstructed_body(l,p)
    if body=="filter_branch_upright" then
        return era.kit==1 and "citizen_filter_branch_tools" or era.kit==2 and "citizen_filter_branch_bed"
            or (era.style==require("scripts.civic_technology_rules").list[4].name and "citizen_filter_branch_divider" or "citizen_filter_branch_metal")
    end
    if body=="fern_branch_walker" then
        return era.kit==1 and "citizen_fern_branch_tools" or era.kit==2 and "citizen_fern_branch_field"
            or (era.style==require("scripts.civic_technology_rules").list[4].name and "citizen_fern_branch_city" or "citizen_fern_branch_metal")
    end
    if body=="filter_a_risen" then
        if era.kit==1 then return "citizen_filter_risen_tools" end
        if era.kit==2 then return "citizen_filter_risen_net" end
        local c=require "scripts.civic_technology_rules"
        return era.style==c.list[3].name and "citizen_filter_risen_metal" or "citizen_filter_risen_city"
    end
    if f=="filter_a" and era.kit==3 then return late_filter_image(era) end
    if body=="burrow_upright" then
        return era.kit==1 and "citizen_burrow_upright_tools" or "citizen_burrow_upright_agriculture"
    end
    if body=="plant_mobile_frond" then
        if era.kit==3 then return era.style==require("scripts.civic_technology_rules").list[4].name
            and "citizen_mobile_frond_city" or "citizen_mobile_frond_metal" end
        return era.kit==1 and "citizen_mobile_frond_tools" or "citizen_mobile_frond_cultivation"
    end
    if f=="plant" and era.kit==2 then return "citizen_plant_cultivation" end
    if body=="grazer_upright" then
        if era.kit==3 then return era.style==require("scripts.civic_technology_rules").list[4].name
            and "citizen_grazer_upright_city" or "citizen_grazer_upright_metal" end
        return era.kit==1 and "citizen_grazer_upright_tools" or "citizen_grazer_upright_ranges"
    end
    if body=="grazer_hump" then
        if era.kit==3 then return era.style==require("scripts.civic_technology_rules").list[4].name
            and "citizen_grazer_hump_city" or "citizen_grazer_hump_metal" end
        return era.kit==1 and "citizen_grazer_hump_tools" or "citizen_grazer_hump_ranges"
    end
    if f=="grazer_a" and era.kit==2 then return "citizen_grazer_ranges" end
    if body=="filter_b_swimming" then
        if era.kit==1 then return "citizen_filter_swimming_tools" end
        if era.kit==3 and era.style==require("scripts.civic_technology_rules").list[4].name then
            return "citizen_filter_swimming_sluice"
        end
        return era.kit==2 and "citizen_filter_swimming_bed" or "citizen_filter_swimming_metal"
    end
    if f=="filter_b" then return era.kit==2 and "citizen_filter_b_bed" or "citizen_filter_b_frame" end
    return "citizen_"..f
end
local pairs_for_gallery={
    citizen_burrow_upright_tools="citizen_burrow_upright_agriculture",
    citizen_plant="citizen_plant_cultivation",
    citizen_mobile_frond_tools="citizen_mobile_frond_cultivation",
    citizen_mobile_frond_cultivation="citizen_mobile_frond_metal",
    citizen_mobile_frond_metal="citizen_mobile_frond_city",
    citizen_fern_branch_tools="citizen_fern_branch_field",
    citizen_fern_branch_metal="citizen_fern_branch_city",
    citizen_filter_swimming_tools="citizen_filter_swimming_bed",
    citizen_fern_branch_field="citizen_fern_branch_metal",
    citizen_grazer_a="citizen_grazer_ranges",
    citizen_grazer_upright_tools="citizen_grazer_upright_ranges",
    citizen_grazer_upright_ranges="citizen_grazer_upright_metal",
    citizen_grazer_upright_metal="citizen_grazer_upright_city",
    citizen_grazer_hump_tools="citizen_grazer_hump_ranges",
    citizen_grazer_hump_metal="citizen_grazer_hump_city",
    citizen_grazer_hump_ranges="citizen_grazer_hump_metal",
    citizen_filter_b_bed="citizen_filter_b_frame",
    citizen_filter_swimming_bed="citizen_filter_swimming_metal",
    citizen_filter_swimming_metal="citizen_filter_swimming_sluice",
    citizen_filter_a_metal="citizen_filter_a_city",
    citizen_filter_risen_tools="citizen_filter_risen_net",
    citizen_filter_risen_net="citizen_filter_risen_metal",
    citizen_filter_risen_metal="citizen_filter_risen_city",
    citizen_filter_branch_tools="citizen_filter_branch_bed",
    citizen_filter_branch_metal="citizen_filter_branch_divider",
    citizen_filter_branch_bed="citizen_filter_branch_metal",
}
function M.civic_image(l,p,era) return civic_image(l,p,era) end
-- This input may never supply another person's body or colour palette.
function M.colony_wardrobe(w,source,l,p,index)
    local f=M.colony_likeness(w,source,l,p,index)
    if f then return f,function(era) return civic_image(l,p,era,f) end end
end
function M.comparison_pair(l,p,first,second)
    local a,b=M.civic_image(l,p,first),M.civic_image(l,p,second)
    return a~=nil and b~=nil and pairs_for_gallery[a]==b
end
function M.comparison_key(l,p,era,paired)
    return paired and M.civic_image(l,p,era) or era.form..":"..era.kit
end

-- Bounds of the *same* painted nornik, measured on the source plate.
-- The biography includes the lifted claw, the working claw, muzzle and
-- shield edge. The much smaller family-tree frames prioritise the eyes.
-- No separate asset, clothing assumption or artificial move in age.
function M.nornik_detail(person,when)
    return type(person.adult_year)=="number" and when and type(when.year)=="number"
        and when.year>=person.adult_year and "grasp" or "face"
end
function M.nornik_focus(f,fit)
    if not (fit and f and f.body=="burrow_upright") then return end
    local mode=fit.nornik_focus
    local left,top,right,bottom
    if mode=="grasp" then left,top,right,bottom=.012,.005,.609,.562
    elseif mode=="face" then left,top,right,bottom=.158,.004,.483,.231
    else return end
    -- A very wide rail would otherwise include an isolated claw tip at
    -- the edge of a miniature meant to show the face.
    local aperture=mode=="face" and math.min(fit.w,fit.h*.95) or fit.w
    return (left+right)*.5,(top+bottom)*.5,{w=aperture/(right-left),h=fit.h/(bottom-top)},aperture,
        mode=="face" and {w=right-left,h=bottom-top}
end

-- Small kin stamps only. The original filter_b_swimming plate is more
-- than twice as wide as it is high; at 54px the full tail makes both eyes
-- almost disappear. Keep the existing eyes, front shield and sensory fan
-- together in the stamp, without changing the saved likeness or enlarging
-- its pixels past native size.
-- Native face/gill framing from each signed intelligent plate; no ecology
-- cutout has a key here. These are small identity stamps, never a costume.
local water_stamps={
    filter_b_swimming={.704,.435,.302,.534},
    filter_a_risen={.733,.276,.344,.492},
    filter_branch_upright={.701,.283,.347,.505},
}
function M.swimmer_stamp(f,fit)
    local recipe=f and water_stamps[f.body]
    local max_size=fit and fit.tree_large==true and 94 or 56
    if not (recipe and f.file==f.body and fit and fit.swimmer_thumb and not fit.citizen
        and fit.w>=24 and fit.w<=max_size and fit.h>=24 and fit.h<=max_size) then return end
    local limits={w=recipe[3],h=recipe[4]}
    return recipe[1],recipe[2],{w=fit.w/limits.w,h=fit.h/limits.h},limits
end

-- Same body, not a second portrait. Full-height grazing bodies have
-- tiny eyes at 38–54 logical pixels. Frame their crest, muzzle and neck,
-- only in the family-tree identity stamps; the side plate retains the era.
local grazer_stamps={
    grazer_upright={309/620,132/840,258/620,258/840},
    grazer_hump={495/704,190/880,350/704,350/880},
}
function M.grazer_stamp(f,fit)
    local recipe=f and grazer_stamps[f.body]
    local max_size=fit and fit.tree_large==true and 94 or 56
    if not (recipe and f.file==f.body and fit and fit.grazer_thumb and not fit.citizen
        and fit.w>=24 and fit.w<=max_size and fit.h>=24 and fit.h<=max_size) then return end
    local limits={w=recipe[3],h=recipe[4]}
    return recipe[1],recipe[2],{w=fit.w/limits.w,h=fit.h/limits.h},limits
end

local function paint(f,l,p,x,y,diameter,epoch,fit,appearance_year,colony)
    if not f then return end
    if f.body=="plant_mobile_frond" and M.frond_youth(l,p,appearance_year) then
        f.young=true
        f.file="plant_mobile_frond_young"
    end
    -- Deliberate bust composition of the original individual, keeping pose,
    -- pigment and family shape; crop toward the working organ instead of
    -- shrinking the whole body into a natural-history silhouette.
    local civic=not f.young and fit and fit.citizen and civic_image(l,p,epoch,colony and f or nil)
    local crop
    -- The grasp framing is granted only for the confirmed adult's
    -- ordinary card. Pick a stable rest pose from its own likeness key:
    -- never a work action or a costume tied to a technology.
    local folded_claw=f.body=="burrow_upright" and fit and fit.nornik_focus=="grasp"
        and p.portrait.k%2==1 and not civic
    local fx,fy,zoom,aperture,limits=M.nornik_focus(f,fit)
    if zoom then
        crop={x=x,y=y,w=aperture,h=fit.h,fx=fx,fy=fy}
        fit=zoom
    elseif water_stamps[f.body] and fit and fit.swimmer_thumb then
        local sx,sy,expanded,stamp_limits=M.swimmer_stamp(f,fit)
        if expanded then
            crop={x=x,y=y,w=fit.w,h=fit.h,fx=sx,fy=sy}
            fit,limits=expanded,stamp_limits
        end
    elseif grazer_stamps[f.body] and fit and fit.grazer_thumb then
        local gx,gy,expanded,stamp_limits=M.grazer_stamp(f,fit)
        if expanded then
            crop={x=x,y=y,w=fit.w,h=fit.h,fx=gx,fy=gy}
            fit,limits=expanded,stamp_limits
        end
    elseif (f.body=="plant_mobile_frond" or f.body=="fern_branch_walker") and fit and fit.frond_focus then
        -- A tree rail is short. Use the same portrait at the growth bud,
        -- not a second face or a shrunken full silhouette.
        crop={x=x,y=y,w=fit.w,h=fit.h,fx=f.body=="fern_branch_walker" and .527 or .50,
            fy=f.young and .517 or .492}
        fit={w=fit.w*2.8,h=fit.h*2.65}
    elseif civic and not f.body then
        local spec=civic_plates[f.file]
        if f.file=="filter_a" and epoch.kit==3 then
            -- Keep the face, two working palps, shaped shoulder and grounded
            -- workpiece together; the early-tool close-up would crop them out.
            spec={fx=.68,fy=.66,mw=1.13,mh=1.18}
        end
        crop={x=x,y=y,w=fit.w,h=fit.h,fx=spec.fx,fy=spec.fy}
        fit={w=fit.w*spec.mw,h=fit.h*spec.mh}
    end
    local h=diameter*.92
    local w=h*f.ratio
    if w>diameter*.99 then h=h*(diameter*.99/w);w=diameter*.99 end
    local root
    local texture=f.body=="filter_b_swimming" and "figure_swimming"
        or (f.body=="filter_a_risen" or f.body=="filter_branch_upright") and "figure_filter_risen"
        or f.body=="plant_mobile_frond" and "figure_mobile_frond"
        or f.body=="fern_branch_walker" and "figure_fern_branch"
        or f.body=="grazer_upright" and "figure_grazer_upright"
        or f.body=="grazer_hump" and "figure_grazer_hump" or "story_fauna"
    if f.plan then
        f.plan.portrait_nodes={}
        root=Morph.mount(f.plan,x,y,w,h,{f.tint[1],f.tint[2],f.tint[3],1},{portrait=true})
    else
        root=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
        gui.set_texture(root,texture);gui.play_flipbook(root,f.file)
        gui.set_color(root,vmath.vector4(f.tint[1],f.tint[2],f.tint[3],1))
    end
    -- Screen-space bounds are measured via the GUI transform, not assumed
    -- from a particular phone resolution or logical design reference.
    local a=gui.get_screen_position(root)
    gui.set_position(root,vmath.vector3(x+w,y+h,0))
    local nextpos=gui.get_screen_position(root)
    gui.set_position(root,vmath.vector3(x,y,0))
    local pixel_w,pixel_h=math.max(1,nextpos.x-a.x),math.max(1,nextpos.y-a.y)
    if fit then
        local sx,sy=pixel_w/w,pixel_h/h
        local fitted_w,fitted_h=M.fit_frame(f,fit,sx,sy)
        if fitted_w then
            w,h=fitted_w,fitted_h
            gui.set_size_mode(root,gui.SIZE_MODE_MANUAL)
            gui.set_size(root,vmath.vector3(w,h,0))
            pixel_w,pixel_h=w*sx,h*sy
        end
    end
    local clip
    if crop then
        -- UV picture y=0 is top; Defold screen y=0 is bottom.
        x=crop.x-(crop.fx-.5)*w*f.flip; y=crop.y+(crop.fy-.5)*h
        gui.set_position(root,vmath.vector3(x,y,0));a=gui.get_screen_position(root)
        local cw,ch=crop.w,crop.h
        if limits then cw,ch=math.min(cw,w*limits.w),math.min(ch,h*limits.h) end
        clip=gui.new_box_node(vmath.vector3(crop.x,crop.y,0),vmath.vector3(cw,ch,0))
        gui.set_clipping_mode(clip,gui.CLIPPING_MODE_STENCIL)
        gui.set_clipping_visible(clip,false)
        gui.set_parent(root,clip,true)
    end
    local bounds=vmath.vector4(a.x,a.y,pixel_w,pixel_h)
    gui.set_scale(root,vmath.vector3(f.flip,1,1))
    local function dye(n)
        gui.set_material(n,"figure_paint")
        gui.set(n,"figure_frame",bounds)
        gui.set(n,"figure_ink",vmath.vector4(f.ink[1],f.ink[2],f.ink[3],f.pose))
        gui.set(n,"family_ink",vmath.vector4(f.family[1],f.family[2],f.family[3],f.variation))
        -- Both swimming tools are fitted to the same contact points. Vary
        -- pigment, but don't warp an open grip out from under its handle.
        local warp=(f.plan or f.body=="filter_a_risen" or f.body=="filter_branch_upright" or f.body=="filter_b_swimming" or f.body=="plant_mobile_frond"
            or f.body=="fern_branch_walker" or f.body=="grazer_upright" or f.body=="grazer_hump" or zoom) and 0 or f.flip
        -- Mark this exact portrait plate (not its atlas precursor or
        -- the settlement sprite). Its unwarped eye/claws are known UVs.
        -- An unwarped risen swimmer already has individually seeded colour
        -- and coat fields, but its face lies above that field. Reserve a
        -- non-warp paint mode for the same key's shield pattern.
        local body_tone=f.body=="filter_a_risen" and .12 or f.body=="grazer_hump" and .25 or folded_claw and .42 or warp
        gui.set(n,"figure_mark",vmath.vector4(f.mark_x,f.mark_y,body_tone,f.flip))
    end
    if f.plan then
        -- Morphology uses independent GUI children for the individual pigment.
        for _,n in ipairs(f.plan.portrait_nodes or {}) do dye(n) end
    else dye(root) end
    local kit_material
    if epoch and not f.body and diameter>=75
        and (f.file~="filter_b" or M.swimmer_adult_at(p,epoch.year)) then
        if epoch.form==1 or epoch.form==2 then kit_material="figure_epoch_kit"
        elseif epoch.form==4 and f.file=="plant" and not f.plan then kit_material="figure_epoch_plant" end
    end
    -- A reconstruction, not an actual deed: a species-housed handling fixture and
    -- hand-fashioned mantle. Never mount on a multipart or unrecorded form.
    if civic then
        local spec=civic_plates[f.file]
        local pixels=f.body and bodies[f.body].pixels or flat_pixels[f.file]
        local bw,bh=pixels[1],pixels[2]
        local sw,sh,left,top=spec.sw,spec.sh,spec.left or 0,spec.top or 0
        -- The source has no material left of x=384. Pack only the used span,
        -- retaining the same anatomical anchors as the full swimmer frame.
        if civic=="citizen_filter_branch_divider" then sw,sh,left,top=510,330,258,101 end
        if civic=="citizen_filter_branch_metal" then sw,sh,left,top=136,286,632,178 end
        if civic=="citizen_filter_risen_net" then sw,sh,left,top=448,286,448,108 end
        if civic=="citizen_filter_swimming_sluice" then sw,left=640,384 end
        if civic=="citizen_filter_swimming_tools" then sw,sh,left,top=152,88,624,302 end
        if civic=="citizen_fern_branch_city" then sw,sh,left,top=146,190,574,296 end
        if civic=="citizen_fern_branch_field" then sw,sh,left,top=160,182,560,270 end
        if civic=="citizen_fern_branch_metal" then sw,sh,left,top=147,170,0,456 end
        local overlay_texture=spec.texture or texture
        if civic=="citizen_mobile_frond_metal" or civic=="citizen_mobile_frond_city" then
            sw,sh,left,top=630,330,25,275
        end
        if civic=="citizen_grazer_upright_metal" then
            sw,sh,left,top=484,418,108,203
            overlay_texture="figure_grazer_tall_metal"
        end
        if civic=="citizen_grazer_upright_city" then
            sw,sh,left,top=500,398,108,203
            overlay_texture="figure_grazer_tall_metal"
        end
        if civic=="citizen_grazer_hump_city" then
            sw,sh,left,top=236,244,333,271
            overlay_texture="figure_hump_city"
        end
        if civic=="citizen_grazer_hump_metal" then
            sw,sh,left,top=506,420,177,198
            overlay_texture="figure_grazer_hump_metal"
        end
        if civic=="citizen_filter_risen_metal" or civic=="citizen_filter_risen_city" then
            sw,sh,left,top=476,294,420,126
        end
        local plate=gui.new_box_node(vmath.vector3((sw-bw+2*left)*w/(2*bw),(bh-sh-2*top)*h/(2*bh),0),
            vmath.vector3(w*sw/bw,h*sh/bh,0))
        gui.set_texture(plate,overlay_texture)
        gui.play_flipbook(plate,civic)
        gui.set_parent(plate,root,false)
        local contact=f.body=="plant_mobile_frond" and (
            civic=="citizen_mobile_frond_tools" and 3 or civic=="citizen_mobile_frond_cultivation" and 4)
        if contact and sw==bw and sh==bh then
            -- One defined span of the shaft/handle passes behind the
            -- folded frond. The original sprite's alpha supplies the
            -- occlusion instead of modifying fingers or inventing a tool.
            local group=clip
            if not group then
                group=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3())
                gui.set_parent(root,group,true)
            end
            local back=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
            gui.set_texture(back,texture)
            gui.play_flipbook(back,civic)
            gui.set_scale(back,vmath.vector3(f.flip,1,1))
            gui.set_parent(back,group,true)
            gui.move_below(back,root)
            local function contact_plane(node,plane)
                gui.set_material(node,"figure_paint")
                gui.set(node,"figure_frame",bounds)
                gui.set(node,"figure_mark",vmath.vector4(plane,0,-contact,f.flip))
            end
            contact_plane(back,1)
            contact_plane(plate,0)
            return group,f
        end
        return clip or root,f
    end
    if kit_material then
        local kit=gui.new_box_node(vmath.vector3(0,0,0),vmath.vector3(w,h,0))
        gui.set_parent(kit,root,false)
        gui.set_material(kit,kit_material)
        local anchor=(f.file=="grazer_b" or f.file=="filter_a") and 1 or 0
        -- Flat swimmer plate has a known shoulder edge; use no inferred
        -- attachment point on the moving, multipart morphologies.
        if epoch.form==1 and epoch.kit>=3 and f.file=="filter_b" and not f.plan then anchor=2 end
        gui.set(kit,"epoch_kit",vmath.vector4(epoch.form,epoch.kit,f.variation,anchor))
    end
    -- Callers retain this node for cleanup. The stencil owns the face, not
    -- the reverse; returning its child would strand an empty mask per redraw.
    return clip or root,f
end
function M.draw(l,p,x,y,diameter,epoch,fit,appearance_year)
    return paint(M.describe(l,p),l,p,x,y,diameter,epoch,fit,appearance_year)
end
function M.draw_colony(w,source,l,p,index,x,y,diameter,fit,era)
    local f=M.colony_likeness(w,source,l,p,index)
    if not f then return end
    if era and (not positive_integer(era.year) or era.year>w.meta.year or era.year<p.adult_year
        or p.death_year and era.year>=p.death_year or l.untraced and era.year>=l.untraced or not civic_image(l,p,era,f)) then return end
    return paint(f,l,p,x,y,diameter,era,fit,nil,true)
end
return M
