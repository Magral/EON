-- No event names, seed, prose, or mutable world references.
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
    end
    return 0
end
function M.build(f,history)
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
            local weight,connection=relation(f,p)
            if weight>0 and weight>=score then
                score,plan.memory,plan.connection=weight,p,connection
            end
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
    if f.decision or plan.setting and plan.second then plan.mode="choice"
    elseif plan.comparison or plan.connection=="reverse" or f.transition then plan.mode="contrast"
    elseif plan.detail then plan.mode="consequence" end
    return plan
end
return M
