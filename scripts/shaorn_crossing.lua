-- Guided, one-edge movement of a real wild cohort within one cool phase.
-- The arrived moisture belongs to that cohort; it is not a public water stock.
local M={MODEL="shaorn:wild-water-crossing-v1"}
local WATER_FLOOR=.015
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function number(n) return finite(n) and n>=0 end
local function id(n) return number(n) and n>=1 and n%1==0 end
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end

local function enabled(world)
    local p=world.planet
    local o=p.shaorn_origin
    local w=type(o)=="table" and o.precursor_observation
    if type(o)~="table" or o.version~=1 or o.model~="shaorn:pan-water-v1" or o.kind~="salt_pan"
        or o.seed~=world.meta.seed or o.crossing_enabled~=true or not id(o.home_id)
        or not id(o.pan_id) or o.home_id==o.pan_id or type(o.potable)~="table"
        or o.potable.region_id~=o.home_id or o.potable.class~="potable" or not number(o.potable.amount)
        or type(w)~="table" or w.version~=1 or w.model~="shaorn:local-feeding-witness-v1" or not id(w.tick)
        or type(w.home)~="table" or type(w.pan)~="table" or w.home.region_id~=o.home_id or w.pan.region_id~=o.pan_id
        or not number(w.home.paid) or w.home.paid<=0 or not number(w.pan.paid) or w.pan.paid<=0
        or type(w.species_id)~="string" or type(w.lineage_id)~="string" then return end
    return o,w
end

local function anchors(world,o,w)
    local map=world.planet.map.regions
    local a,b=map[o.home_id],map[o.pan_id]
    if not a or not b or a.id~=o.home_id or b.id~=o.pan_id or not number(a.elevation) or not number(b.elevation)
        or a.biome=="ocean" or b.biome=="ocean" then return nil,"edge_closed" end
    local function has(r,i)
        for _,n in ipairs(r.neighbors or {}) do if n==i then return true end end
    end
    local rise=math.abs(a.elevation-b.elevation)
    if rise>.15 or not has(a,b.id) or not has(b,a.id) then return nil,"edge_closed" end
    for _,s in ipairs(world.planet.biosphere.species) do
        if s.id==w.species_id and s.lineage_id==w.lineage_id and s.role=="herbivore" and not s.extinct
            and type(s.habitats)=="table" and number(s.habitats[b.biome]) and s.habitats[b.biome]>=.5 then
            local before,other=s.populations[a.id],s.populations[b.id]
            if not number(before) or before<1 or not number(other) or other<.35 then return nil,"no_wild_group" end
            return {actor=s,rise=rise,from=a,to=b,source=before,dest=other,cohort=math.min(.1,before*.06)}
        end
    end
    return nil,"no_wild_group"
end

local function enough_window(q,season)
    if not season or season.phase~="open_cooling" or not finite(season.cool_load) then return false end
    -- Authored normalized clearances within the cooling phase. Not hours or
    -- kilometres; endpoint heat and rise must leave room for this one edge.
    return .60-season.cool_load>=.020+.08*q.rise
end

local function token(world,o,w,tick)
    return table.concat({"shaorn-wild-crossing",world.meta.seed,o.home_id,o.pan_id,w.species_id,tick},":")
end

function M.offer(world)
    local o,w=enabled(world)
    if not o then return end
    local next_season=world.planet.climate.season_index
    if not id(next_season) or next_season>4 then return end
    local ready=o.last
    local until_tick=world.meta.year*4+next_season
    if type(ready)~="table" or ready.tick~=until_tick-1 or ready.tick<w.tick then return end
    local previous=o.crossing
    if previous and (type(previous)~="table" or previous.phase=="queued" or previous.phase=="arrived"
        or previous.choice_id==token(world,o,w,until_tick)) then return end
    local q=anchors(world,o,w)
    if not q or not enough_window(q,ready) or o.potable.amount-q.cohort*.08<WATER_FLOOR then return end
    local key=token(world,o,w,until_tick)
    return {version=1,model=M.MODEL,choice_id=key,id=key,from=o.home_id,to=o.pan_id,species_id=w.species_id,
        lineage_id=w.lineage_id,tick=until_tick,year=world.meta.year+1,season=next_season,water_quote=q.cohort*.08}
end

function M.choose(world,choice_id,choice,save)
    if (choice~="carry" and choice~="observe") or type(save)~="function" then return nil,"invalid_choice" end
    local q=M.offer(world)
    if not q or q.choice_id~=choice_id then return nil,"stale_or_unavailable" end
    local o=world.planet.shaorn_origin
    local original=o.crossing
    q.phase=choice=="carry" and "queued" or "observed"
    o.crossing=q
    local ok,saved=pcall(save,world)
    if not ok or saved~=true then o.crossing=original;return nil,"save_failed" end
    return true
end

function M.status(world)
    local o=enabled(world)
    local r=o and o.crossing
    if type(r)=="table" and r.version==1 and r.model==M.MODEL
        and r.from==o.home_id and r.to==o.pan_id then return copy(r) end
end

function M.season(world,season,capacity_for)
    local o,w=enabled(world)
    local r=o and o.crossing
    if type(r)~="table" or r.version~=1 or r.model~=M.MODEL or r.phase~="queued" then return end
    local p=world.planet
    if not id(season) or season>4 or p.climate.season_index~=season or p.climate.current_season_index~=season
        or p.biosphere.current_season_index~=season then return end
    local year=world.meta.year+1
    local tick=(year-1)*4+season
    local last=o.last
    local function hold(why)
        r.phase,r.reason="held",why
        r.checked={year=year,season=season}
    end
    if tick~=r.tick or r.year~=year or r.season~=season or r.from~=o.home_id or r.to~=o.pan_id
        or r.species_id~=w.species_id or r.lineage_id~=w.lineage_id or r.choice_id~=token(world,o,w,tick)
        or type(last)~="table" or last.tick~=tick then return hold("missed_season") end
    local q,why=anchors(world,o,w)
    if not q then return hold(why) end
    if not enough_window(q,last) then return hold("window_too_short") end
    if q.dest+q.cohort>capacity_for(q.actor,q.to) then return hold("destination_full") end
    local carried=q.cohort*.08
    local before=o.potable.amount
    if before-carried<WATER_FLOOR then return hold("insufficient_water") end
    local used=q.cohort*(.018+.12*q.rise+.015*math.max(0,last.cool_load))
    if used>=carried then return hold("insufficient_water") end
    -- Direct one-edge transfer is atomic within this simulated cooling phase.
    -- No humans, tools, stock granted at the destination, nor historical journey
    -- inferred from two populations. Generic migration happened before this.
    o.potable.amount=before-carried
    local population=q.actor.populations
    population[r.from],population[r.to]=q.source-q.cohort,q.dest+q.cohort
    r.depart={year=year,season=season,water_taken=carried,fresh_before=before,fresh_after=o.potable.amount,
        biomass=q.cohort,source_before=q.source,source_after=population[r.from]}
    local delivered=carried-used
    r.arrival={year=year,season=season,carried=carried,used=used,delivered=delivered,
        biomass=q.cohort,destination_before=q.dest,destination_after=population[r.to]}
    r.cohort_water={region_id=r.to,kind="carried_in_group",remaining=delivered,valid_through_tick=tick}
    r.phase="arrived"
    return true
end

function M.age(world,season)
    local o=enabled(world)
    local r=o and o.crossing
    local lot=type(r)=="table" and r.phase=="arrived" and r.cohort_water
    if type(lot)~="table" or not id(lot.valid_through_tick) or not number(lot.remaining) or lot.remaining==0 then return end
    local tick=world.meta.year*4+season
    if tick>lot.valid_through_tick then
        -- Subsequent retention is not simulated; expire the local availability,
        -- retaining what actually arrived in the immutable arrival receipt.
        lot.remaining,lot.retention_ended=0,true
    end
end
return M
