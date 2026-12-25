-- One local, historical model witness. Never a source of stock, actors, art,
-- species naming, settlement ancestry, or individual animal ages.
local M={KEY="local_nornik_cohort",MODEL="eon:local-nornik-cohort-v1",
    TRAIT="eon:burrower:short-braced-forelimbs-v1"}
local MAX_WINTERS,EPS,ROUND=8,1e-10,1e-8
local ABS,MIN,MAX,FLOOR=math.abs,math.min,math.max,math.floor
local CLOSE={origin_debit=true,outgoing=true,stock=true,predation=true,birth_budget=true,ecology=true,
    migration=true,carryover=true,annual_cull=true,annual_split=true,annual_weather=true,
    annual_society=true,annual_late=true,survival=true,window=true}
local function finite(x)
    return type(x)=="number" and x==x and x>=0 and x<math.huge
end
local function int(x,lo) return finite(x) and x>=lo and x%1==0 end
local function unit(x) return finite(x) and x<=1 end
local function near(a,b) return finite(a) and finite(b) and ABS(a-b)<ROUND end
local function name(x) return type(x)=="string" and #x>0 and #x<=100 end
local FIELDS={
    envelope={model=true,version=true,seed=true,generator=true,status=true,tick=true,proof=true,closed=true},
    proof={parent=true,child=true,split=true,origin=true,site=true,trait=true,parent_lineage=true,child_lineage=true,
        elevation=true,sea=true,geology=true,ground=true,start=true,source_before=true,source_after=true,transferred=true,last=true,winters=true,A=true,B=true},
    row={n=true,a=true,b=true},winter={tick=true,n=true,a=true,b=true},closed={tick=true,kind=true},
    A={id=true,tick=true,trait=true,budget=true,amount=true},
    B={id=true,parent=true,tick=true,trait=true,budget=true,amount=true,live=true,other=true,weight=true,share=true}
}
local function exact(t,fields)
    if type(t)~="table" then return false end
    for k in pairs(t) do if not fields[k] then return false end end
    return true
end
local function tight(a,b)
    return finite(a) and finite(b) and ABS(a-b)<EPS*.1
end
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function clock(w)
    local year=w.meta and w.meta.year
    local season=w.planet and w.planet.climate and w.planet.climate.season_index
    if int(year,0) and int(season,1) and season<=4 then return year*4+season-1 end
end
local function normal(w)
    local h=w.chronicle
    local f=h and h.normal_situations
    return type(f)=="table" and f.version==1 and f.model=="eon:normal-situation-turn-v1"
        and f.expansion==true and not h.book and not h.episode_start
        and not w.planet.kalduzh_origin and not w.planet.shaorn_origin
end
local function envelope(w)
    if type(w)~="table" or type(w.meta)~="table" or type(w.planet)~="table"
        or type(w.chronicle)~="table" then return end
    local h=w.chronicle
    local t=h and h[M.KEY]
    if exact(t,FIELDS.envelope) and t.version==1 and t.model==M.MODEL
        and int(t.seed,1) and t.seed==w.meta.seed and int(t.generator,1) and t.generator==w.meta.generator_version
        and normal(w) then return t end
end
local function empty(t)
    return t.status=="armed" and t.proof==nil and t.closed==nil and int(t.tick,0)
end
function M.arm(w)
    local h=w.chronicle
    if not h or h[M.KEY]~=nil or clock(w)~=0 or w.meta.save_revision~=nil or not normal(w)
        or #w.planet.biosphere.speciation_log>0 then return nil end
    h[M.KEY]={model=M.MODEL,version=1,seed=w.meta.seed,generator=w.meta.generator_version,status="armed",tick=0}
    return true
end
local function geometry(elevation,sea,geology)
    if unit(elevation) and unit(sea) and unit(geology) and elevation>sea then
        return .58*geology+.42*(elevation-sea)/(1-sea)
    end
end
local function suited(load) return load and load>=.30 and load<=.64 end
local function id(w,p) return table.concat({w.meta.seed,p.child,p.split},":") end
local function winters_since(first,last)
    local q=FLOOR(last/4)-FLOOR(first/4)
    return MAX(0,q)
end
local function stock(sp,i)
    return sp and not sp.extinct and sp.populations[i] or 0
end
local function valid_birth(b,first,last,suffix,stem)
    return exact(b,suffix==":A" and FIELDS.A or FIELDS.B) and b.id==stem..suffix and b.trait==M.TRAIT
        and int(b.tick,first+1) and b.tick<=last
        and finite(b.budget) and finite(b.amount) and b.amount>EPS and b.amount<=b.budget
end
local function origin_matches(w,p,by_id)
    local pl=w.planet
    local site=pl.map.regions[p.site]
    if not site or site.id~=p.site then return end
    if not near(site.elevation,p.elevation) or not near(site.ocean_threshold,p.sea)
        or not near(site.geological_activity,p.geology) then return end
    local source,child
    if by_id then source,child=by_id.burrower,by_id[p.child]
    else
        for _,sp in ipairs(pl.biosphere.species) do
            if sp.id=="burrower" then source=sp elseif sp.id==p.child then child=sp end
        end
    end
    if not source or source.trophic_level~=2 or source.role~="herbivore"
        or not child or child.role~="herbivore" or child.trophic_level~=source.trophic_level
        or child.parent_species_id~="burrower" or child.origin_year~=p.origin
        or child.parent_lineage_id~=p.parent_lineage then return end
    local found
    for _,e in ipairs(pl.biosphere.speciation_log) do
        if e.id==p.split or e.child_species_id==p.child then
            if found or e.id~=p.split or e.year~=p.origin or e.child_species_id~=p.child
                or e.parent_species_id~="burrower" or e.parent_lineage_id~=p.parent_lineage
                or e.child_lineage_id~=p.child_lineage or type(e.region_ids)~="table"
                or e.region_ids[1]~=p.site or not near(e.transferred_population,p.transferred) then return end
            found=true
        end
    end
    return found and child or nil
end
local function valid_proof(w,t,now,by)
    local p=t.proof
    if not exact(p,FIELDS.proof) or p.parent~="burrower" or p.trait~=M.TRAIT or not int(p.split,1)
        or p.child~="burrower_s"..p.split or not int(p.site,1) or not int(p.origin,1)
        or not name(p.parent_lineage) or p.child_lineage~=p.parent_lineage.."/S"..p.split
        or not int(t.tick,p.origin*4) or t.tick>now or t.tick>p.origin*4+4*MAX_WINTERS
        or not finite(p.start) or p.start<=EPS or not finite(p.source_before) or not finite(p.source_after)
        or not tight(p.start,p.source_before*.32) or not near(p.source_before,p.start+p.source_after)
        or not finite(p.transferred)
        or p.transferred<.5 or p.start>p.transferred+ROUND
        or not suited(geometry(p.elevation,p.sea,p.geology))
        or not near(p.ground,geometry(p.elevation,p.sea,p.geology)) then return end
    local row=p.last
    if not exact(row,FIELDS.row) or not finite(row.n) or not finite(row.a) or not finite(row.b)
        or row.a+row.b>row.n+ROUND
        or type(p.winters)~="table" then return end
    local first=p.origin*4
    local A,B=p.A,p.B
    local stem=id(w,p)
    if A then
        if not valid_birth(A,first,t.tick,":A",stem) or not tight(A.amount,A.budget*.25)
            or row.a<=EPS then return end
    elseif row.a~=0 then return end
    if B then
        if not A or not valid_birth(B,A.tick,t.tick,":B",stem) or B.parent~=A.id
            or winters_since(A.tick,B.tick-1)<2
            or not finite(B.live) or B.live<=EPS or not finite(B.other)
            or not (B.weight==1.18 or B.weight==.88) or not unit(B.share)
            or not tight(B.share,B.live*B.weight/(B.other+B.live*B.weight))
            or not tight(B.amount,B.budget*B.share) or row.b<=EPS then return end
    elseif row.b~=0 then return end
    if t.tick==first and (A or B or not near(row.n,p.start)) then return end
    local count=0
    local max_winters=FLOOR((t.tick-first)/4)
    for k,r in pairs(p.winters) do
        if not int(k,1) or k>max_winters or not exact(r,FIELDS.winter) or r.tick~=first+4*k
            or not finite(r.a) or not finite(r.b) or not finite(r.n) or r.a+r.b>r.n+ROUND
            or (not A or r.tick<A.tick)~= (r.a==0)
            or (not B or r.tick<B.tick)~= (r.b==0) then return end
        if r.tick==t.tick and not (near(r.n,row.n) and near(r.a,row.a) and near(r.b,row.b)) then return end
        count=count+1
    end
    if count~=max_winters then return end
    local verified=B and winters_since(B.tick,t.tick)>=2
    if t.status=="closed" then
        local c=t.closed
        if not exact(c,FIELDS.closed) or not CLOSE[c.kind] or not int(c.tick,first) or c.tick>now or verified
            or (c.kind=="origin_debit" and (c.tick~=first or t.tick~=first))
            or (c.kind~="origin_debit" and c.tick~=t.tick+1) then return end
    elseif t.closed or (t.status=="verified")~=(not not verified)
        or (t.status~="verified" and (t.status~="active" or t.tick~=now or max_winters>=MAX_WINTERS))
        or verified and FLOOR(B.tick/4)*4+8~=t.tick then return end
    return origin_matches(w,p,by)
end
local function read(w,by)
    local t=envelope(w)
    if not t then return end
    local now=clock(w)
    if now then
        if empty(t) then return t.tick==now and t or nil end
        local who=valid_proof(w,t,now,by)
        if who then return t,who end
    end
end
function M.read(w)
    local t,sp=read(w)
    if t and t.status=="active" then
        local row=t.proof.last
        local live=stock(sp,t.proof.site)
        -- Only historical records may describe a stock no longer present.
        -- Do not let the broad stock tolerance hide a tiny positive tag.
        if not near(row.n,live) or row.a+row.b>live+EPS*.1 then return end
    end
    if t then return copy(t) end
end
-- Civic rules never consume this reserved, local-only namespace. Leaving
-- a damaged/unsupported witness in the stamp would invalidate an unrelated
-- already saved civic choice, although neither its actors nor stocks changed.
-- Use this key ONLY for civic quote projection, never for a save or a reader.
function M.quote_key(w)
    local h=type(w)=="table" and w.chronicle
    if type(h)=="table" and h[M.KEY]~=nil then return M.KEY end
end

-- Called only by the explicit save-before-adopt normal Turn path.
function M.begin(w,by)
    local raw=w.chronicle and w.chronicle[M.KEY]
    -- An archived witness never adds a species or archive scan to future turns.
    if type(raw)~="table" or (raw.status~="armed" and raw.status~="active") then return end
    local t,sp=read(w,by)
    if not t then return end
    local c={w=w,t=t,sp=sp,tick=t.tick+1}
    if sp then
        c.next=copy(t.proof)
        c.n,c.a,c.b=c.next.last.n,c.next.last.a,c.next.last.b
        if not near(c.n,stock(sp,c.next.site)) then c.stop="carryover" end
    end
    return c
end
function M.wants_origin(c,source)
    return c and c.t.status=="armed" and not c.origin and source=="burrower"
end
function M.origin(c,parent,child,event,source)
    -- This callback exists only while the original native writer owns its
    -- numbers, never on a public explicit split or on load/old logs.
    if not M.wants_origin(c,parent.id) or c.tick%4~=0 or event.year*4~=c.tick
        or event.parent_species_id~=parent.id or child.id~=event.child_species_id
        or child.origin_year~=event.year then return end
    local site=event.region_ids[1]
    local row=c.w.planet.map.regions[site]
    local ground=row and row.biome~="ocean" and geometry(row.elevation,row.ocean_threshold,row.geological_activity)
    local moved=stock(child,site)
    if not suited(ground) or moved<=EPS or not near(moved,source*.32)
        or not near(stock(parent,site)+moved,source) or moved>event.transferred_population+ROUND then return end
    c.origin={parent=parent.id,child=child.id,split=event.id,origin=event.year,site=site,
        trait=M.TRAIT,parent_lineage=event.parent_lineage_id,child_lineage=event.child_lineage_id,
        elevation=row.elevation,sea=row.ocean_threshold,geology=row.geological_activity,ground=ground,
        start=moved,source_before=source,source_after=stock(parent,site),transferred=event.transferred_population,
        last={n=moved,a=0,b=0},winters={}}
    c.origin_child=child
end
local function open(c) return c and c.next and not c.stop end
function M.check(c,phase)
    if open(c) and not near(c.n,stock(c.sp,c.next.site)) then c.stop=phase end
end
local function debit(c,to,phase)
    if not finite(to) or to>c.n+ROUND or c.a+c.b>c.n+ROUND then c.stop=phase;return end
    local keep=c.n>EPS and MIN(1,to/c.n) or 0
    c.a,c.b,c.n=c.a*keep,c.b*keep,to
    return true
end
function M.debit(c,phase)
    if open(c) then debit(c,stock(c.sp,c.next.site),phase) end
end
function M.budget(p,b,d,k,after)
    if not (finite(p) and p>EPS and finite(b) and finite(d) and d<=p and finite(k)) then return end
    local before=p-d
    local total=before+b
    if not near(MIN(k,total),after) or total<=EPS then return end
    local survive=MIN(1,after/total)
    return survive,MIN(b*survive,MAX(0,after-MIN(before,k)))
end
function M.birth(c,sp,site,p,b,d,k,after,region)
    if not open(c) or c.sp~=sp or c.next.site~=site then return end
    if not near(c.n,p) then c.stop="stock";return end
    local cap,budget=M.budget(p,b,d,k,after)
    if not cap then c.stop="birth_budget";return end
    if not debit(c,p-d,"birth_budget") then return end
    local t=c.next
    local newA,newB=0,0
    if not t.A and budget*.25>EPS then
        newA=budget*.25
        t.A={id=id(c.w,t)..":A",tick=c.tick,trait=M.TRAIT,budget=budget,amount=newA}
    elseif t.A and not t.B and winters_since(t.A.tick,c.tick-1)>=2 and c.a>EPS then
        local load=region.biome~="ocean" and geometry(region.elevation,region.ocean_threshold,region.geological_activity)
        local weight=suited(load) and 1.18 or .88
        local other=MAX(0,c.n-c.a-c.b)
        local share=c.a*weight/(other+c.a*weight)
        newB=budget*share
        if newB>EPS then
            t.B={id=id(c.w,t)..":B",parent=t.A.id,tick=c.tick,trait=t.A.trait,budget=budget,
                amount=newB,live=c.a,other=other,weight=weight,share=share}
        else newB=0 end
    end
    c.a,c.b,c.n=c.a*cap+newA,c.b*cap+newB,after
    if c.a+c.b>after+ROUND then c.stop="birth_budget" end
end
function M.edge(c,sp,src,dst,mass)
    if not open(c) or c.sp~=sp or mass<=0 then return end
    local i=c.next.site
    if src==i then
        if c.t.proof.A or c.a>EPS or c.b>EPS then c.stop="outgoing";return end
        c.out=(c.out or 0)+mass
    end
    if dst==i then c.into=(c.into or 0)+mass end
end
function M.after_migrate(c)
    if not open(c) then return end
    local p=stock(c.sp,c.next.site)
    if not near(p,MAX(0,c.n-(c.out or 0)+(c.into or 0))) then c.stop="migration";return end
    -- No outbound tagged mass ever reaches this line; incoming is unresolved.
    c.n=p
end
function M.finish(c)
    if not c then return end
    if not c.sp then
        if c.origin then
            c.t.proof=c.origin
            if near(stock(c.origin_child,c.origin.site),c.origin.start) then c.t.status="active"
            else
                c.t.status="closed"
                c.t.closed={tick=c.tick,kind="origin_debit"}
            end
        end
        c.t.tick=c.tick
        return
    end
    local p=c.next
    if open(c) and (p.A and c.a<=EPS or p.B and c.b<=EPS) then c.stop="survival" end
    if open(c) and c.tick%4==0 then
        local r={tick=c.tick,a=c.a,b=c.b,n=c.n}
        p.winters[#p.winters+1]=r
        if p.B and winters_since(p.B.tick,c.tick)>=2 then
            c.t.status="verified"
        elseif #p.winters>=MAX_WINTERS then c.stop="window" end
    end
    if c.stop then
        -- Discard the whole provisional season. An outgoing action with equal
        -- incoming mass must not certify this winter or that season's birth.
        c.t.status="closed"
        c.t.closed={tick=c.tick,kind=c.stop}
        return
    end
    p.last={n=c.n,a=c.a,b=c.b}
    c.t.tick,c.t.proof=c.tick,p
end
return M
