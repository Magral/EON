-- Matched counterfactuals of ordinary early choices; no fixture edits, no runtime hooks.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local function persist() return true end
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local seed=assert(tonumber(arg[1]))
local long=arg[2]=="--long"
assert(arg[2]==nil or long,"unknown audit argument")
local function out(kind,...)
    local x={seed,kind,...}
    for i,v in ipairs(x) do x[i]=tostring(v) end
    print(table.concat(x,"\t"));io.flush()
end
local function live(v) return not v.extinct and (v.population or 0)>0 end
local function ruler(w,id)
    for _,v in ipairs(w.civilization.societies) do if v.id==id then return v end end
end
local function current_town(w,id)
    for _,v in ipairs(w.civilization.settlements) do if v.id==id then return v end end
end
local function acknowledge(w)
    local r=T.status(w)
    if w.creator.pending then
        local y=w.meta.year
        assert(E.Creator.choose(w,w.creator.pending.id,"observe")); E.Chronicle.collect(w)
        assert(w.meta.year==y)
    elseif r and r.phase=="choice" and r.choice_kind=="community" then
        w=assert(T.resolve_community(w,r.choice_id,"delegate",persist))
    elseif r and r.phase=="choice" and T.community_quote(w) then
        error("unknown live decision "..tostring(r.choice_kind))
    end
    return w
end
local function stop(w,see)
    local r=T.status(w)
    if r and r.phase=="outcome" then return w,r end
    if not r or r.phase~="seeking" then r=assert(T.start(w)) end
    local loops=0
    while r.phase=="seeking" do
        loops=loops+1;assert(loops<256)
        w,r=T.advance_detached(w,persist)
        assert(w,r)
        if see then see(w) end
    end
    return w,r
end
local function choose_pair(w)
    local regions={}
    for id in pairs(T.available_plan_regions(w)) do regions[#regions+1]=id end
    table.sort(regions)
    for _,id in ipairs(regions) do
        local a,b
        for _,q in ipairs(T.strategic_offers(w,id)) do if q.available then
            if q.family=="workshop_program" then a=q end
            if q.family=="outreach_program" then b=b or q end
        end end
        if a and b then return a,b end
    end
end
local w=assert(W.new_standard(seed,true,true))
local first,stops=0,0
local a,b
for i=0,200 do
    local r=T.status(w)
    if r and r.phase=="outcome" or w.meta.year>560 then break end
    if first==0 then
        for _,v in ipairs(w.civilization.societies) do if live(v) then first=w.meta.year;break end end
    else stops=stops+1 end
    w=acknowledge(w)
    if first>0 then
        a,b=choose_pair(w)
        if a or stops>=15 then break end
    end
    w=stop(w)
end
if not a then out("NO_PAIR",first,stops,w.meta.year);return end
local y0=w.meta.year
local proof=assert(E.Save.boundary_stamp(w))
assert(a.stamp==proof and b.stamp==proof and a.town==b.town and a.cost==b.cost)
out("PAIR",first,stops,y0,a.region,b.destination,a.actor,a.cost,proof)
local function state(w,actor,dest)
    local v=ruler(w,actor)
    local t=current_town(w,dest)
    if not v then return "-" end
    local entries,allies,towns={},0,0
    for _,f in ipairs({"energy","engineering","biology","information"}) do
        local day=v.science.discoveries[f]
        entries[#entries+1]=day and f..":"..day or nil
    end
    local site={}
    for _,town in ipairs(w.civilization.settlements) do
        if town.civilization_id==actor and town.population>0 then towns=towns+1;site[#site+1]=town.region_id end
    end
    table.sort(site)
    for _,r in pairs((w.civilization.politics or {}).relations or {}) do
        if r.treaty=="alliance" and (r.a_id==actor or r.b_id==actor) then
            allies=allies+1
        end
    end
    return w.planet.climate.season_index,v.tech_level,v.technology.industry,
        t and t.science and t.science.knowledge or -1,t and t.science and t.science.institute or -1,
        table.concat(entries,",")~="" and table.concat(entries,",") or "-",
        towns,table.concat(site,","),allies,#T.passage_rights(w),w.creator.influence
end
local function marks(w,actor,dest)
    local v,t=ruler(w,actor),current_town(w,dest)
    if not v then return "-" end
    local dates={}
    for _,id in ipairs(v.technologies or {}) do dates[#dates+1]=id end
    table.sort(dates)
    return table.concat(dates,",")
end
-- A consequence is more than a different stock total: record the identities
-- of future actions the player can actually take, not just displayed cards.
local function action_keys(w,actor)
    local result={}
    for _,town in ipairs(w.civilization.settlements) do
        if town.civilization_id==actor and town.population>0 then
            local r=town.region_id
            for _,q in ipairs(T.strategic_offers(w,r)) do
                if q.actor==actor and q.available==true and q.cost<=w.creator.influence then
                    result[#result+1]=table.concat({q.family,r,q.destination or 0,q.field or "-"},"/")
                end
            end
            for _,q in ipairs(T.passage_offers(w,r)) do
                if q.actor==actor and not q.consent then
                    result[#result+1]=table.concat({"sign_"..q.kind,r,q.destination,q.field or "-"},"/")
                end
            end
            for _,q in ipairs(T.passage_actions(w,r)) do
                if q.actor==actor and q.command=="use" and q.available==true then
                    result[#result+1]=table.concat({"use_"..q.kind,r,q.destination,q.field or "-"},"/")
                end
            end
        end
    end
    table.sort(result)
    return #result>0 and table.concat(result,",") or "-"
end
local function run(name,quote,follow)
    local lane=copy(w)
    local taken,seen,at={},{},{}
    if quote then
        local next,why=T.support_project(lane,quote,persist)
        assert(next,why);assert(next.meta.year==y0 and lane.creator.influence-next.creator.influence==quote.cost)
        lane=next
    end
    local function inspect(s)
        local y=s.meta.year-y0
        if (y==5 or y==10 or y==20 or y==30 or long and (y==45 or y==60)) and s.planet.climate.season_index==1 and not at[y] then
            at[y]=true;out("SAMPLE",name,s.meta.year,state(s,a.actor,b.other))
        end
        for _,r in ipairs(T.strategic_journal(s)) do
            local d=r.data
            if r.year>=y0 and d.actor==a.actor and not seen[r.ref] then
                seen[r.ref]=true;local x=d.measure or {}
                out("RECEIPT",name,r.year,r.kind,d.family,x.reason or "-",x.industry_added or 0,
                    x.knowledge or 0,x.technology_target and (type(x.technology_target)=="table" and x.technology_target.id or x.technology_target) or "-", x.technology_prepared and x.technology_prepared.id or "-")
            end
        end
        for _,r in ipairs(s.chronicle.entries or {}) do
            if r.year>=y0 and r.society_id==a.actor and not seen[r.id] then
                seen[r.id]=true
                if r.kind=="technology" or r.kind=="scientific_discovery" or r.kind=="alliance" then
                    out("HISTORY",name,r.year,r.source,r.kind,r.detail or "-",r.ref or "-")
                end
            end
        end
    end
    local function eligible(f,region)
        if not f or taken[f] then return end
        for _,q in ipairs(T.strategic_offers(lane,region)) do
            if q.family==f and q.available and q.actor==a.actor and (f~="outreach_lesson" or q.other==b.other)
                and (f~="joint_research" or q.other==b.town and q.town==b.other) then
                return q
            end
        end
    end
    for i=1,(long and 40 or 12) do
        inspect(lane)
        if long then
            local r=T.status(lane)
            assert(not (r and r.phase=="seeking") and not lane.creator.pending)
            out("AVAILABLE",name,lane.meta.year,lane.planet.climate.season_index,action_keys(lane,a.actor))
        end
        local q=eligible(follow,a.region)
        if not q and name=="outreach" and taken.outreach_lesson then
            q=eligible("joint_research",b.destination)
        end
        if q then
            taken[q.family]=lane.meta.year
            out("ACTION",name,lane.meta.year,i,q.family,q.region,q.destination or 0,q.cost)
            lane=assert(T.support_project(lane,q,persist))
        end
        local r
        lane,r=stop(lane,inspect)
        if r.phase=="outcome" or long and at[60] then break end
        lane=acknowledge(lane)
    end
    inspect(lane)
    out("END",name,lane.meta.year,marks(lane,a.actor,b.other))
end
run("control")
run("workshop",a,"workshop_retool")
run("outreach",b,"outreach_lesson")
if long then run("lesson_only",b,"outreach_lesson") end
assert(E.Save.boundary_stamp(w)==proof)
