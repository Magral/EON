-- Pure bridge from confirmed deeds/observations to the same Russian narrator
-- as the Book. Never reads a current settlement or uncommitted quote.
local Rules=require "scripts.situation_rule_catalog"
local Narrator=require "scripts.narrator"
local Civic=require "scripts.civic_founding"
local Arrival=require "scripts.civic_arrival"
local M={}
local community_model="eon:normal-situation-turn-v1"
local studied={energy="энергетику",engineering="инженерию",biology="биологию",information="способы передачи знаний"}
local work={energy="энергетикой",engineering="инженерией",biology="биологией",information="способами передачи знаний"}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function ordinal(n) return finite(n) and n>=1 and n%1==0 end
local function id(s) return type(s)=="string" and s~="" end
local function difference(before,after,moved)
    return math.abs(before-after-moved)<=1e-8*math.max(1,moved)
end
local function act(subject,verb,object,weight)
    return {subject=subject,verb=verb,object=object,weight=weight}
end

local function migration(r)
    local e=r.event
    if r.version~=1 or r.status~="acted" or not id(r.id) or not id(r.command)
        or r.command=="decline" or type(e)~="table"
        or e.result~="moved" or (e.action~="resettle" and e.action~="receive")
        or not ordinal(r.year) or e.year~=r.year or not ordinal(r.region) or e.region~=r.region
        or not ordinal(e.other_region) or e.region==e.other_region
        or not id(r.actor) or e.actor~=r.actor or not id(e.other) or e.other==e.actor
        or not ordinal(e.moved) or not finite(e.cost) or e.cost<0 then return end
    local b,z=e.before,e.after
    if type(b)~="table" or type(z)~="table" or b.id~=e.actor or z.id~=e.actor
        or b.region~=e.region or z.region~=e.region
        or not finite(b.population) or not finite(z.population) or z.population<0
        or not difference(b.population,z.population,e.moved)
        or not finite(b.materials) or not finite(z.materials) or z.materials<0
        or not difference(b.materials,z.materials,e.cost) then return end

    local founded=e.action=="resettle"
    -- The receipt proves relocation and the kind of arrival, but no terrain,
    -- travel method or later fate of either settlement.
    local f={id=r.id,year=r.year,where=r.region,subject=e.actor,
        rule="community_movement",family="migration",participants={{id=e.actor},{id=e.other,region=e.other_region}},
        title=founded and "Свой посёлок" or "Пришли в обжитое место",
        conditions={},acts={},effects={}}
    if founded then
        f.acts[1]=act("часть жителей","ушла",nil,7)
        f.acts[2]=act("часть жителей","основала","новый посёлок",8)
    else
        f.acts[1]=act("переселенцев","приняли","в уже обжитом посёлке",8)
    end
    local continuing=z.population>0 and b.hunger==true and z.hunger==true
    if b.hunger==true and not continuing then
        f.conditions[1]=b.food==0 and act("в прежнем посёлке","не было","припасов",7)
            or act("в прежнем посёлке","не хватало","еды",7)
    end
    if z.population>e.moved then
        f.effects[1]=act("большинство","осталось","дома",6)
        if continuing then
            f.scene_beat={source="community_receipt",kind="trace",
                act=act("еды на всех там","по-прежнему не хватало",nil,6)}
        end
    elseif continuing then
        f.effects[1]=act("тем, кто остался","по-прежнему не хватало","еды",6)
    end
    return f
end

local small_years={"один","два","три","четыре","пять","шесть","семь","восемь","девять","десять",
    "одиннадцать","двенадцать","тринадцать","четырнадцать","пятнадцать","шестнадцать","семнадцать",
    "восемнадцать","девятнадцать"}
local function elapsed(years)
    if years==1 then return "год спустя" end
    local last,teen=years%10,years%100
    local unit=teen>=11 and teen<=19 and "лет" or last==1 and "год"
        or last>=2 and last<=4 and "года" or "лет"
    return (small_years[years] or tostring(years)).." "..unit.." спустя"
end

local function archived_migration(entry,history,receipt)
    local f=migration(receipt)
    if not f or type(history)~="table" then return f end
    local before
    local seen_id,seen_token={},{}
    for _,other in ipairs(history) do
        local p=Civic.read(other)
        if p and p.event.action=="resettle" and p.actor==receipt.actor and p.society_id==receipt.society_id
            and p.region==receipt.region then
            if seen_id[p.event.id] or seen_token[p.id] then return f end
            seen_id[p.event.id],seen_token[p.id]=true,true
            if p.event.id<entry.id and p.year<receipt.year and p.event.other~=receipt.event.other
                and p.event.other_region~=receipt.event.other_region
                and (not before or p.year>before.year or p.year==before.year and p.event.id>before.event.id) then
                before=p
            end
        end
    end
    if not before or before.event.moved==receipt.event.moved then return f end
    -- These are different founded towns and cohorts from the same recorded
    -- settlement, not biographies or a causal claim about the prior action.
    f.title="Снова в путь"
    f.conditions={act(elapsed(receipt.year-before.year).." из того же посёлка","снова ушли","переселенцы",7)}
    f.acts={act("их","было",(receipt.event.moved<before.event.moved and "меньше" or "больше")..", чем тогда",8),
        act("новый посёлок они","основали","в другом месте",7)}
    f.effects={}
    f.scene_beat=nil
    if receipt.event.before.hunger==true and receipt.event.after.hunger==true
        and receipt.event.after.population>0 then
        f.effects[1]=act("в прежнем посёлке","по-прежнему не хватало","еды",6)
    end
    return f
end

-- A native expansion can start in a town that was itself founded by an
-- earlier group. The shared settlement ID proves continuity of the place,
-- not kinship or the identity of travelers. No time-travel from later pages.
local function settlement_origin(entry,p,history)
    if type(history)~="table" or not ordinal(entry.year) then return end
    local source,target=p.actors[1],p.actors[2]
    local prior,prior_food,retained
    for _,other in ipairs(history) do
        if type(other)=="table" then
            if other.id==entry.id then
                if retained or other~=entry then return end
                retained=true
            elseif other.kind=="settlement" and other.society_id==entry.society_id
                and other.region_id==source.region_id and ordinal(other.id) and other.id<entry.id
                and ordinal(other.year) and other.year<entry.year then
                local earlier=Rules.observation(other)
                if earlier and earlier.rule_id=="settlement_expansion" and earlier.actors[2].id==source.id then
                    if prior or earlier.actors[1].region_id==target.region_id
                        or earlier.after.founded.food<=0 then return end
                    prior,prior_food=other,earlier.after.founded.food
                end
            end
        end
    end
    if not retained or not prior then return end
    for _,other in ipairs(history) do
        if type(other)=="table" and other.id==prior.id and other~=prior then return end
    end
    return prior,prior_food
end

local function expansion(entry,p,history)
    local source,founding=p.actors[1],p.actors[2]
    local f={id=entry.id,year=p.year,where=founding.region_id,subject=source.id,
        rule=p.rule_id,family=p.family,participants={{id=source.id,region=source.region_id},
            {id=founding.id,region=founding.region_id}},
        title="Новый посёлок",
        conditions={},acts={
            act("часть жителей","покинула","прежний посёлок",7),
            act("часть жителей","основала","новый",8)},
        effects={}}
    if p.after.founded.food>0 then
        f.effects[1]=act("с собой они","взяли","часть запасов пищи",6)
        local origin,prior_food=settlement_origin(entry,p,history)
        if origin then
            f.title="Теперь уходили отсюда"
            f.conditions[1]=act(("в %d-м году сюда"):format(origin.year),"пришли","переселенцы с запасом еды",7)
            f.acts={act("теперь часть жителей","ушла","отсюда и основала другой посёлок",8)}
            -- Do not turn tiny differences into a richer/poorer expedition.
            local ratio=p.after.founded.food/prior_food
            if ratio>=1.25 or ratio<=.80 then
                local scale=ratio>=1.25 and "больше" or "меньше"
                f.effects[1]=act("в этот раз в дорогу","взяли","заметно "..scale.." еды, чем тогда",6)
            end
        end
    end
    return f
end

local function institution(entry,history,p)
    if not p or p.rule_id~="education_institution" or not ordinal(entry.id) then return end
    local town,society=p.actors[1],p.actors[2]
    local f={id=entry.id,year=p.year,where=town.region_id,subject=town.id,
        rule=p.rule_id,family=p.family,participants={{id=town.id}},
        conditions={},acts={},effects={}}
    local field=p.after.field
    if p.kind=="school" then
        f.title="Научная школа"
        f.acts[1]=act("в посёлке","открылась","научная школа",8)
        f.effects[1]=act("на открытие","пошла","часть местного запаса материалов",6)
        if work[field] then
            f.scene_beat={source="institution_receipt",kind="trace",
                act=act("в год открытия здесь","занимались",work[field],6)}
        end
    else
        f.title="От школы к университету"
        -- The caller supplies only the active world's retained Chronicle.
        -- A nearby settlement, an untyped old event, or a later school is not a predecessor.
        local prior,latest
        for _,previous in ipairs(type(history)=="table" and history or {}) do
            if type(previous)=="table" and previous.kind=="school" and ordinal(previous.id)
                and previous.id<entry.id and ordinal(previous.year) and previous.year<p.year
                and (not prior or previous.year>prior.year
                    or previous.year==prior.year and previous.id>latest) then
                local q=Rules.observation(previous)
                if q and q.rule_id==p.rule_id and q.actors[1].id==town.id and q.actors[1].region_id==town.region_id
                    and q.actors[2].id==society.id then
                    prior,latest={year=q.year,field=q.after.field},previous.id
                end
            end
        end
        local when="в этом посёлке"
        if prior then
            local elapsed=p.year-prior.year
            when=elapsed==1 and "год спустя" or elapsed==100 and "век спустя"
                or elapsed>100 and "больше века спустя" or "годы спустя"
            local lesson=studied[prior.field]
            f.conditions[1]=lesson and act("в год открытия школы здесь","изучали",lesson,7)
                or act("здесь","уже была","научная школа",7)
        end
        f.acts[1]=act(when.." школа","стала","университетом",8)
        if work[field] then
            f.effects[1]=act("в год перехода здесь","занимались",work[field],6)
        end
    end
    return f
end

function M.facts(record,history)
    if type(record)~="table" then return end
    if record.model==community_model then return migration(record) end
    local deed=Civic.read(record)
    if deed and deed.event.action=="resettle" then return archived_migration(record,history,deed) end
    local arrival=Arrival.read(record)
    if arrival then return migration(arrival) end
    local confirmed=Rules.observation(record)
    if confirmed and confirmed.rule_id=="settlement_expansion" and ordinal(record.id) then
        return expansion(record,confirmed,history)
    end
    return institution(record,history,confirmed)
end

function M.describe(record,history,world)
    if world and record and record.kind=="university" then
        local school=require("scripts.chronicle_school_line").read(world,record)
        if school then return school.title,school.body end
    end
    local f=M.facts(record,history)
    if not f then return end
    local title,body,closing=Narrator.describe(f)
    return title,closing and (body.." "..closing) or body
end

return M
