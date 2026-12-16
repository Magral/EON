local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local Rules=require "scripts.situation_rule_catalog"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function near(a,b) return math.abs(a-b)<1e-10 end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function make_situation(seed,target,event_id,kind)
    local w=E.WorldGen.generate(seed)
    local turn=assert(T.start(w))
    while w.meta.year<=target do
        if turn.phase=="seeking" then turn=assert(T.advance(w,8))
        elseif turn.phase=="choice" then
            local q=assert(w.creator.pending)
            if w.meta.year==target and q.id==event_id and q.kind==kind then return w,q end
            assert(E.Creator.choose(w,q.id,"observe"));E.Chronicle.collect(w);turn=assert(T.start(w))
        elseif turn.phase=="outcome" then break
        else turn=assert(T.start(w)) end
    end
    error("missing natural ordinary choice "..seed.."/"..target)
end
local function find_society(w,id)
    for _,v in ipairs(w.civilization.societies) do if v.id==id then return v end end
end
local function choose(w,q,action)
    local out=copy(w)
    local old_seq=out.creator.sequence
    assert(E.Creator.choose(out,q.id,action) and not out.creator.pending)
    assert(out.creator.sequence==old_seq and out.meta.year==w.meta.year
        and out.planet.climate.season_index==w.planet.climate.season_index)
    return out,E.Creator.outcome(out,q.id,w.meta.year)
end

-- Real ordinary diplomatic prompts. The alliance case is a guard against
-- claiming warfare from a tension value or claiming an automatic new treaty.
for _,p in ipairs({
    {87867631,582,37,"neutral",.75544188829394,.36183902841188,"civilization_2","civilization_3"},
    {69651375,550,35,"neutral",.80369162405927,.093881709269936,"civilization_2","civilization_8"},
    {15050,614,39,"alliance",.77778357901488,.99993706237248,"civilization_1","civilization_3"}
}) do
    local w,q=make_situation(p[1],p[2],p[3],"war")
    assert(not E.Creator.outcome(w,q.id,w.meta.year))
    local bound=w.civilization.politics.relations[q.relation_key]
    assert(bound.treaty==p[4] and near(bound.tension,p[5]) and near(bound.attitude,p[6]))
    local out,a=choose(w,q,"mediate")
    assert(a and a.phase=="initial" and a.channel=="creator" and a.family=="relations" and a.event_id==p[3])
    assert(a.actors[1].id==p[7] and a.actors[2].id==p[8])
    assert(a.costs[1].resource=="echo" and a.costs[1].amount==12 and a.before.echo-a.after.echo==12)
    assert(a.before.relation.key==q.relation_key and a.after.relation.key==q.relation_key)
    assert(a.before.relation.treaty==p[4] and a.after.relation.treaty==p[4])
    assert(near(a.after.relation.tension,p[5]-.045) and near(a.after.relation.attitude,math.min(1,p[6]+.04)))
    assert(equal(a.before.societies,a.after.societies))
    assert(out.creator.effects[#out.creator.effects].remaining==4)
    local shel,s=choose(w,q,"shelter")
    assert(s.costs[1].amount==10 and equal(s.before.relation,s.after.relation))
    for i=1,2 do
        local v=find_society(shel,s.actors[i].id)
        assert(v and near(s.after.societies[i].stability,v.stability)
            and near(s.after.societies[i].stability,math.min(1,s.before.societies[i].stability+.025))
            and near(s.after.societies[i].cooperation,math.min(1,s.before.societies[i].cooperation+.01)))
    end
    local plain,nothing=choose(w,q,"observe")
    assert(not nothing and plain.creator.accounting.spent==0 and equal(plain.civilization.politics.relations[q.relation_key],bound))
    assert(E.Save.save(out,"creator-outcome"))
    local loaded=assert(E.Save.load("creator-outcome"))
    assert(equal(a,E.Creator.outcome(loaded,tostring(q.id),tostring(p[2]))))
    local got=E.Creator.outcome(loaded,q.id,p[2]);got.after.relation.treaty="fake"
    loaded.civilization.politics.relations[q.relation_key].tension=0 -- later state must not rewrite this historical snapshot
    assert(equal(a,E.Creator.outcome(loaded,q.id,p[2])))
    assert(not E.Creator.outcome(loaded,q.id,p[2]+1) and not E.Creator.outcome(loaded,q.id+1,p[2]))
    local last=loaded.creator.log[#loaded.creator.log]
    local changed=copy(last);changed.outcome.year=changed.outcome.year+1
    assert(not Rules.read_creator_outcome(changed))
    last.outcome=nil
    assert(not E.Creator.outcome(loaded,q.id,p[2])) -- old logs don't gain reconstructed facts
end

for _,p in ipairs({{1466206,150,10,110,"temperate_forest"},{87867631,182,12,52,"ocean"}}) do
    local w,q=make_situation(p[1],p[2],p[3],"recovery")
    local out,restore=choose(w,q,"restore")
    local b,z=restore.before.region,restore.after.region
    assert(restore.family=="environment" and restore.rule_id=="terrain_recovery" and restore.costs[1].amount==12)
    assert(b.id==p[4] and z.id==p[4] and b.biome==p[5] and z.biome==p[5])
    assert(near(z.disturbance,b.disturbance-.045) and near(z.fertility,b.fertility+.018))
    assert(near(z.capacity,out.planet.map.regions[p[4]].capacity))
    local changed,unrecorded=choose(w,q,"adapt")
    assert(not unrecorded and changed.creator.accounting.spent==8)
    assert(changed.planet.map.regions[p[4]].disturbance==b.disturbance)
end

print("EON CREATOR OUTCOMES PASS: three genuine diplomacy choices, two restoration worlds, native costs and measured initial effects, no invented peace or legacy facts")
return true
