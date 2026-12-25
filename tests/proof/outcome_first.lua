-- Staged native proof only: bootstrap an ordinary standard world using
-- the same explicit decisions and Turn API as the game. No injected outcome.
local E,W,T=require("scripts.eon"),require("scripts.world_slots"),require("scripts.civilization_turn")
local View=require "scripts.outcome_view"
local M={}
local expected={
 [4817534]={year=145,turns=12,creator=9,community=0,kind="collapse",chapter=146,stamp="6194d72d",
    next_year=150,next_stamp="1e39f71d",milestones={{"life",1},{"sapience",93}}},
 [20841071]={year=627,turns=75,creator=39,community=22,kind="sustainable",chapter=599,stamp="046d14b7",
    next_year=630,next_stamp="5f10bfc7",milestones={{"life",1},{"sapience",97},{"cities",143},{"science",176},
      {"clean",243},{"balance",618},{"prespace",618}}}
}
local function native_save(state) return W.save(1,state) end
local function no_disk() return true end
local function decide(w,r,save)
    if r.choice_kind=="creator" then
        assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        assert(save(w));return w,"creator"
    elseif r.choice_kind=="community" then
        return assert(T.resolve_community(w,r.choice_id,"delegate",save)),"community"
    end
    assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet" or r.phase=="outcome",r.phase)
    return w
end
function M.check(w,seed)
    local q=assert(expected[seed])
    local summary=E.Planetary.summary(w)
    local out=View.present(summary,false)
    local p=assert(out.outcome)
    assert(w.meta.seed==seed and w.meta.year==q.year and w.planet.climate.season_index==1)
    assert(not summary.observing and p.kind==q.kind and p.year==q.year and out.stats.year==q.year)
    assert(T.status(w).phase=="outcome" and E.Save.boundary_stamp(w)==q.stamp)
    assert(#out.milestones==#q.milestones)
    for i,m in ipairs(out.milestones) do assert(m.id==q.milestones[i][1] and m.year==q.milestones[i][2]) end
    local e=assert(require("scripts.chronicle_view").links(w,q.chapter))
    assert(e.kind=="planetary_outcome" and e.year==q.year and e.detail==p.title)
    if q.kind=="collapse" then
        assert(w.planetary.no_society_years==25 and w.planetary.had_civilization
            and out.stats.living_societies==0 and out.stats.living_species==10
            and out.stats.population==0)
    else
        local b=assert(out.stats.best)
        assert(b.id=="civilization_1" and e.society_id==b.id and b.era==4 and b.ready and b.passed==6
            and w.planetary.streaks[b.id].ready==10 and out.stats.living_societies==1
            and out.stats.living_species==19 and b.towns==2 and b.power>=.90 and b.clean>=.50
            and b.food>=.85 and b.biomass>=.30)
        for _,check in ipairs(b.checks) do assert(check.ok) end
    end
    return out,q
end
function M.play(seed,native)
    local q=assert(expected[seed])
    local w
    if native then
        local old,why=W.load(1);assert(not old and why=="save_not_found",tostring(why))
        local world,committed=W.new_bootstrap(seed,true,1,why);assert(world and committed);w=world
    else w=assert(W.new_standard(seed,true,true)) end
    -- During staging all seasonal transactions use the real detached Turn
    -- API in memory. Persist every completed stop through WorldSlots; this
    -- is not a claim that someone clicked or saved every simulated season.
    local save=no_disk
    local turns,creator,community=0,0,0
    repeat
        local r=assert(T.start(w)); turns=turns+1;assert(turns<=q.turns)
        while r.phase=="seeking" do w,r=T.advance_detached(w,save);assert(w,r) end
        local kind
        w,kind=decide(w,r,save)
        if kind=="creator" then creator=creator+1 elseif kind=="community" then community=community+1 end
        if native then assert(native_save(w)) end
    until w.planetary.outcome
    assert(turns==q.turns and creator==q.creator and community==q.community)
    M.check(w,seed)
    if native then assert(W.save(1,w));local loaded=assert(W.load(1));M.check(loaded,seed);w=loaded end
    print(("OUTCOME NORMAL FIRST %d %d %s %d %d %d %s"):format(seed,q.year,q.kind,turns,creator,community,q.stamp))
    return w
end
function M.continue(w,seed)
    local first,q=M.check(w,seed)
    assert(E.Planetary.observe(w))
    local start=w.meta.year
    repeat
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,no_disk);assert(w,r) end
        w=decide(w,r,no_disk)
    until w.meta.year>start
    assert(w.meta.year==q.next_year and w.planet.climate.season_index==1 and E.Save.boundary_stamp(w)==q.next_stamp)
    local info=E.Planetary.summary(w)
    local past,now=View.present(info,false),View.present(info,true)
    assert(info.observing and past.outcome.year==first.outcome.year and past.outcome.kind==first.outcome.kind
        and past.stats.year==first.stats.year and not now.outcome and now.stats.year==q.next_year)
    assert(#past.milestones==#first.milestones)
    for i,m in ipairs(past.milestones) do assert(m.id==first.milestones[i].id and m.year==first.milestones[i].year) end
    print(("OUTCOME NORMAL OBSERVING %d %d %s FIRST %d"):format(seed,w.meta.year,q.next_stamp,first.outcome.year))
    return w
end
return M
