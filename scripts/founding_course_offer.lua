-- Only the original settlement can teach on this shortcut. Find that pair
-- from the civic receipt, then ask the live Turn facade for an actual offer.
local Civic=require "scripts.civic_founding"
local Turn=require "scripts.civilization_turn"
local M={}
local function living(w,id,region,actor)
    for _,town in ipairs(w.civilization.settlements) do
        if town.id==id and town.region_id==region and town.civilization_id==actor and town.population>0 then return true end
    end
end
local function read(w,region)
    local f
    for _,entry in ipairs(w.chronicle.entries) do
        if entry.kind=="settlement" and entry.region_id==region and entry.detail=="expansion"
            and entry.year<=w.meta.year then
            local proof=Civic.read(entry)
            local e=proof and proof.event
            if e and living(w,e.other,region,proof.society_id) then
                if f then return end -- no silent choice between contradictory records
                f=proof
            end
        end
    end
    if not f or not living(w,f.actor,f.region,f.society_id) then return end
    local ready
    for _,q in ipairs(Turn.strategic_offers(w,f.region)) do
        if q.family=="outreach_program" and q.available==true and q.cost<=w.creator.influence and q.stamp
            and q.region==f.region and q.town==f.actor and q.actor==f.society_id
            and q.destination==region and q.other==f.event.other and q.partner==f.society_id then
            if ready then return end
            ready=q
        end
    end
    return ready
end

function M.at(s,refresh)
    local w,region=s.world,s.selected_region
    local y,z,e,seq=w.meta.year,w.planet.climate.season_index,w.creator.influence,w.chronicle.sequence
    local c=s.founding_course_cache
    if not (c and not refresh and c.world==w and c.slot==s.world_index and c.region==region
        and c.year==y and c.season==z and c.echo==e and c.sequence==seq) then
        c={world=w,slot=s.world_index,region=region,year=y,season=z,echo=e,sequence=seq,quote=read(w,region)}
        s.founding_course_cache=c
    end
    return c.quote
end
return M
