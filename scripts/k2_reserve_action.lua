-- Presentation and synchronous persistence, not a second resource transaction.
local Civ=require "scripts.civilization"
local Observation=require "pixel.observations"
local M={}

function M.read(world,region)
    local town,society=Civ.region(world,region)
    if not Observation.under_ice(town,society) then return end
    local offer=Civ.k2_reserve_offer(world)
    if not offer or offer.region_id~=region or offer.settlement_id~=town.id then offer=nil end
    local decision=world.creator.k2_reserve_intent
    if type(decision)~="table" or decision.version~=1 or decision.region_id~=region
        or decision.settlement_id~=town.id or (decision.choice~="hold" and decision.choice~="use")
        or (decision.status~="queued" and decision.status~="resolved" and decision.status~="expired") then
        decision=nil
    end
    return offer,decision
end

function M.commit(world,region,expected_id,choice,save)
    local offer=M.read(world,region)
    if not offer or offer.choice_id~=expected_id then return nil,"stale_choice" end
    local c=world.creator
    local previous=c.k2_reserve_intent
    local called,chosen,reason=pcall(Civ.choose_k2_reserve,world,expected_id,choice)
    if not called or not chosen then
        c.k2_reserve_intent=previous
        return nil,called and reason or "choose_failed"
    end
    local completed,saved=pcall(save)
    if not completed or not saved then
        c.k2_reserve_intent=previous
        return nil,"save_failed"
    end
    return true
end
return M
