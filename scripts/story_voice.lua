-- EON's own prose: choose the order and rhythm of verified material.
-- Inputs are already realized Russian clauses, not snippets from source books.
local M={}
local small={"один","два","три","четыре","пять","шесть","семь","восемь","девять",
    "десять","одиннадцать","двенадцать","тринадцать","четырнадцать","пятнадцать",
    "шестнадцать","семнадцать","восемнадцать","девятнадцать"}
local tens={[2]="двадцать",[3]="тридцать",[4]="сорок",[5]="пятьдесят",
    [6]="шестьдесят",[7]="семьдесят",[8]="восемьдесят",[9]="девяносто"}
local function elapsed(years)
    if not years or years<1 or years%1~=0 then return "позже" end
    if years==1 then return "на следующий год" end
    if years==100 then return "век спустя" end
    if years>100 then return "больше века спустя" end
    local last=years%10
    local words=small[years] or (tens[math.floor(years/10)]..(last>0 and " "..small[last] or ""))
    local unit=years>=11 and years<=19 and "лет"
        or last==1 and "год" or last>=2 and last<=4 and "года" or "лет"
    return words.." "..unit.." спустя"
end

-- Don't duplicate a short action just because it is available in two slots.
local function add(first,second,sentence)
    if second=="" or first==second or sentence(first)==sentence(second) then return first end
    if first=="" then return second end
    return sentence(first).." "..sentence(second)
end

function M.shape(plan,parts,clause,sentence)
    local f,c=plan.fact,plan.craft
    -- When the recorder supplies a witnessed gesture or a surviving trace,
    -- let the action carry the meaning. Never infer fear, hope or motive.
    local beat=f.scene_beat
    if beat and beat.source and beat.act and beat.act.subject and beat.act.verb then
        local seen=clause(f,beat.act)
        if seen~=parts.lead then
            if beat.kind=="gesture" then
                parts.opening=add(seen,parts.opening,sentence)
            elseif beat.kind=="trace" then
                parts.tail=add(parts.tail,seen,sentence)
            end
        end
    end
    if not c then return parts end
    if c.kind=="return" and not plan.edge and plan.mode~="choice" then
        parts.title=f.motif.label or "На прежнем месте"
        if c.prior.motif.state=="shortfall" and f.motif.state=="recovery"
            and c.prior.after and c.prior.after.food==0 then
            -- Anchor the contrast in a tangible, confirmed change.
            parts.opening="в тот голодный год в поселении иссякли запасы"
            parts.lead=elapsed(c.years).." в том же поселении снова хватило еды на всех"
        else
            parts.opening=add("прежде "..clause(c.prior,c.recall),parts.opening,sentence)
            parts.lead=elapsed(c.years).." "..parts.lead
        end
    elseif c.kind=="custom" and not plan.edge then
        if c.detail then
            parts.opening=add(clause(f,c.detail),parts.opening,sentence)
        elseif not plan.memory and c.prior then
            parts.opening=add("так уже делали прежде",parts.opening,sentence)
        end
    elseif c.kind=="legacy" then
        parts.title=f.continuity.name or parts.title
        parts.opening=add("когда-то "..clause(c.prior,c.recall),parts.opening,sentence)
        -- End on a confirmed use of the inherited thing, not an explanation
        -- of what the reader is meant to feel about it.
        parts.tail=add(parts.tail,clause(f,c.detail),sentence)
    elseif c.kind=="succession" then
        parts.title=f.continuity.name
        parts.opening=add("когда-то "..clause(c.prior,c.recall),parts.opening,sentence)
        parts.lead=elapsed(c.years).." "..parts.lead
    elseif c.kind=="identity" and not f.title then
        parts.title=c.name
    end
    return parts
end
return M

