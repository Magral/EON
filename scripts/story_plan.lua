-- Select evidence without consulting a live world or generating prose.
local Material=require "scripts.story_material"
local Craft=require "scripts.story_craft"
local Routes=require "scripts.story_route_evidence"
local Daily=require "scripts.story_daily_life"
local M={}
local function best(pool,exclude)
    local winner
    for _,v in ipairs(pool or {}) do
        if (not exclude or v.verb~=exclude.verb or v.subject~=exclude.subject)
            and (not winner or (v.weight or 1)>(winner.weight or 1)) then winner=v end
    end
    return winner
end
local function relation(f,p)
    local links=f.links or {}
    local x,y=f.path,p.path
    if x and x.goods=="@food" and links.via and p.id==links.via then return 100,"relay" end
    if x and y and (not x.from or not x.to or x.scope~=y.scope) then return 0 end
    if x and y and x.from==y.to and x.to==y.from then
        return links.origin==p.id and 95 or 90,"reverse"
    end
    if x and y and x.from==y.from and x.to==y.to then
        return p.created==x.to and 85 or 65,"repeat"
    end
    if links.origin and links.origin==p.id then return 80,"origin" end
    if p.subject and p.subject==f.subject then
        if links.previous and links.previous==p.id then return 50,"continuation" end
        if p.transfer then return 30,"continuation" end
        if f.axis and p.axis==f.axis then return 58,"parallel" end
        if f.where and f.where==p.where then return 20,"place" end
    end
    return 0
end
local function crossing(f,head)
    if not (f.path and f.nearby and head.season) then return end
    local candidate,kind,score
    for _,edge in ipairs(f.nearby) do
        local k,w
        if edge.from==f.path.to and edge.to==f.path.from then k,w="opposite",8
        elseif edge.from==f.path.from and edge.to==f.path.to then k,w="rhythm",2
        elseif edge.to==f.path.to and edge.origin~=head.origin then k,w="confluence",5
        elseif edge.from==f.path.from and edge.site~=head.site then k,w="branch",6 end
        if k and edge.season then
            w=w+math.abs(head.season-edge.season)/4
            if not score or w>score then candidate,kind,score=edge,k,w end
        end
    end
    return candidate,kind
end
-- Compare two parts of one transfer, not the shipment with the recipient's
-- whole store. A numeric difference alone is not evidence of travel costs.
local function journey_balance(f,detail)
    local t=f.transfer
    if not (detail and detail.subject=="@part" and detail.verb=="@spent"
        and detail.object=="@journey" and f.path and f.path.goods=="@food"
        and f.path.to and f.after and f.after.id==f.path.to and f.after.society
        and t and t.metric=="food" and type(t.sent)=="number"
        and type(t.received)=="number" and t.received>0
        and t.sent>t.received and t.sent<math.huge) then return end
    local ratio=(t.sent-t.received)/t.received
    if math.abs(ratio-1)<1e-8 then return "equal" end
    if ratio>1 then return "greater" end
    -- «Почти столько же» only within a tenth of the delivered quantity.
    if ratio>=.90 then return "near" end
end
-- Follow a confirmed census, not the general history of a region.
local function settlement_growth(f,history,head)
    local z,b=f.after,f.before
    if head.subject~="@community" or head.verb~="@expand" or f.path
        or not (b and z and z.id and z.id==f.subject and b.id==z.id
            and z.society and b.society==z.society and type(b.population)=="number"
            and type(z.population)=="number" and z.population>b.population and b.population>0) then return end
    local founded,decline
    local function more_recent(p,prior)
        return not prior or p.year>prior.year or p.year==prior.year and p.id>prior.id
    end
    for _,p in ipairs(history or {}) do
        local old,now=p.before,p.after
        if p.subject==f.subject and p.where==f.where and type(p.id)=="number"
            and type(f.id)=="number" and p.id<f.id and type(p.year)=="number"
            and type(f.year)=="number" and p.year<f.year
            and now and now.id==z.id and now.society==z.society and old
            and type(now.population)=="number" and now.population>0 then
            local act=best(p.acts)
            if p.created==z.id and old.present==false and act and act.verb=="@found"
                and more_recent(p,founded) then
                founded=p
            elseif old.id==z.id and old.society==z.society and act and act.verb=="@shrink"
                and type(old.population)=="number" and old.population>now.population
                and more_recent(p,decline) then
                decline=p
            end
        end
    end
    if decline and (not founded or decline.id>founded.id) and z.population>decline.before.population then
        return {kind="beyond_decline",prior=decline,founder=founded}
    end
    local ratio=founded and z.population/founded.after.population
    if not decline and ratio and ratio>=1.8 and ratio<2 then
        return {kind="near_double",prior=founded,founder=founded}
    end
end
function M.build(f,history,daily_history)
    f=Material.enrich(f)
    local head=best(f.acts)
    assert(head and head.verb,"a confirmed predicate is required")
    local plan={fact=f,focus=head.subject,head=head,setting=best(f.conditions,head),
        detail=best(f.effects,head),second=best(f.acts,head),mode="observation"}
    local score=0
    for _,p in ipairs(history or {}) do
        if p~=f and (not p.id or p.id~=f.id) and (not p.year or not f.year or p.year<=f.year) then
            if f.links and f.links.previous and f.links.previous==p.id and p.subject==f.subject then plan.previous=p end
            if f.path and p.path and f.path.from and f.path.from==p.path.from and f.path.to==p.path.to
                and f.path.goods==p.path.goods and f.path.scope==p.path.scope then plan.repeated=p end
            if p.subject and p.subject==f.subject then
                plan.last=p
                if f.axis and f.axis==p.axis then plan.echo=p end
            end
            if f.path and p.path and f.path.from and f.path.to and f.path.scope==p.path.scope
                and f.path.from==p.path.to and f.path.to==p.path.from then plan.counterpart=p end
            local weight,connection=relation(f,p)
            if weight>0 and weight>=score then
                score,plan.memory,plan.connection=weight,p,connection
            end
        end
    end
    -- A delivery can follow recovery without causing it. Require the exact
    -- linked recipient snapshot; another settlement or a gap is not proof.
    local previous=plan.previous
    local before,after=f.before,f.after
    local transfer=f.transfer
    if previous and previous.where==f.where and previous.year==f.year
        and previous.before and previous.before.hunger==true and previous.after
        and previous.after.hunger==false and before and after
        and previous.after.id and previous.after.id==before.id and before.id==after.id
        and previous.after.food==before.food and previous.after.security==before.security
        and before.hunger==false and after.hunger==false and before.low and after.low
        and transfer and transfer.metric=="food" and type(transfer.received)=="number"
        and type(before.food)=="number" and type(after.food)=="number"
        and transfer.received>before.food and before.food>0 and after.food>before.food then
        plan.recovery_delivery=previous.id
    end
    -- Compare the recipient's condition before recorded arrivals, not
    -- shipment totals or the effect of intervening years. Repeated entries
    -- retain the first shipment's snapshots even when the log folds later ones.
    local previous_delivery=plan.repeated
    if previous_delivery and f.path.goods=="@food" and f.path.via==previous_delivery.path.via
        and previous_delivery.subject==f.subject and previous_delivery.where==f.where
        and before and after and before.hunger==true and after.hunger==true
        and type(before.food)=="number" and type(after.food)=="number" and after.food>before.food
        and before.id and before.id==after.id and previous_delivery.before
        and previous_delivery.before.id==before.id
        and type(before.security)=="number" and type(previous_delivery.before.security)=="number" then
        local earlier=previous_delivery.before
        local delta=before.security-earlier.security
        if earlier.hunger==false and before.food==0 then
            plan.shortage_repeat="new"
        elseif earlier.hunger==true and delta<=-.04 then
            plan.shortage_repeat="deeper"
        elseif earlier.hunger==true and delta>=.04 then
            plan.shortage_repeat="easing"
        elseif earlier.hunger==true and delta>=.01 and earlier.security>=.90 then
            plan.shortage_repeat="slight"
        elseif earlier.hunger==true and math.abs(delta)<.01 and f.year and previous_delivery.year
            and f.year-previous_delivery.year>=5 then
            plan.shortage_repeat="lasting"
        end
    end
    local past=plan.memory
    if plan.setting and plan.previous and plan.previous.acts then
        for _,act in ipairs(plan.previous.acts) do
            if act.verb==plan.setting.verb and act.subject==plan.setting.subject and act.object==plan.setting.object then
                plan.recurring=true
            end
        end
    end
    if past then
        plan.elapsed=f.year and past.year and f.year-past.year
        if plan.connection=="relay" and past.created and past.created==past.subject then
            plan.focus=past.subject
        elseif past.transfer and f.after and past.subject==f.subject and not f.path then
            local key=past.transfer.metric
            local now=f.after[key]
            if key=="food" and now and now>past.transfer.received*2 and past.after and past.after.population
                and f.after.population and f.after.population>past.after.population and not f.after.hunger and not f.after.low then
                plan.comparison=key
                for _,p in ipairs(history) do
                    if past.links and past.links.via and p.id==past.links.via then plan.via=p break end
                end
            end
        end
    end
    if f.transfer and f.before then
        local before=f.before[f.transfer.metric]
        plan.equal=f.transfer.metric=="food" and before and before>0 and math.abs(f.transfer.received-before)<1e-8
    end
    -- Each lens selects different evidence, not a random wording.
    if plan.echo and not plan.setting and plan.echo.acts and best(plan.echo.acts) then
        plan.recall=best(plan.echo.acts)
        plan.mode="echo"
    elseif f.decision and f.decision~="observe" then plan.mode="choice"
    elseif plan.connection=="relay" or plan.connection=="reverse" then plan.mode="meeting"
    elseif f.outline and (f.lens or f.axis or not f.id) and not plan.setting
            and (not plan.last or plan.last.lens~=f.lens) then
        plan.portrait=f.outline
        plan.mode="portrait"
    elseif f.created and f.path then plan.mode="fork"
    elseif plan.comparison or plan.connection=="reverse" or f.transition then plan.mode="contrast"
    elseif plan.detail then plan.mode="consequence" end
    if plan.last and plan.last.acts then
        local last=best(plan.last.acts)
        plan.sameOpening=last and last.subject==head.subject
    end
    plan.edge,plan.pattern=crossing(f,head)
    if plan.edge then
        local times={[head.season]=true}
        plan.visits=1
        for _,e in ipairs(f.nearby) do
            if e.from==f.path.from and e.to==f.path.to and e.season and not times[e.season] then
                times[e.season]=true
                plan.visits=plan.visits+1
            end
        end
        plan.mode=plan.pattern=="rhythm" and "habit" or "meeting"
        plan.early,plan.late=head,plan.edge
        if head.season>plan.edge.season then plan.early,plan.late=plan.edge,head end
        if plan.pattern~="rhythm" or plan.detail and plan.detail.position=="destination" then plan.portrait=nil end
    end
    if not plan.comparison then plan.growth=settlement_growth(f,history,head) end
    plan.craft=Craft.select(f,history,head)
    plan.daily=Daily.select(f,daily_history or history)
    plan.route=Routes.select(f,history)
    -- On a repeated journey the comparison with the previous delivery wins.
    if not plan.repeated and not plan.equal then
        plan.journey=journey_balance(f,plan.detail)
    end
    plan.trace={route=plan.route and plan.route.kind,growth=plan.growth and plan.growth.kind,
        growth_prior=plan.growth and plan.growth.prior.id,craft=plan.craft and plan.craft.kind,journey=plan.journey,
        craft_prior=plan.craft and plan.craft.prior and plan.craft.prior.id,visits=plan.visits,counterpart=plan.counterpart and plan.counterpart.id,reason=f.reason,
        shortage_repeat=plan.shortage_repeat,recovery_delivery=plan.recovery_delivery,condition=plan.setting and plan.setting.verb,previous=plan.previous and plan.previous.id,
        via=plan.via and plan.via.id,repeated=plan.repeated and plan.repeated.id,
        pattern=plan.pattern,edge=plan.edge and plan.edge.id,mode=plan.mode,subject=f.subject,where=f.where,year=f.year,
        head=head.source or head.verb,detail=plan.detail and (plan.detail.source or plan.detail.verb),
        outline=plan.portrait and plan.portrait.source,prior=plan.memory and plan.memory.id,
        relation=plan.connection,choice=f.decision}
    return plan
end
return M
