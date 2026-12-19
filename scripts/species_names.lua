-- Player-facing nomenclature only. The save retains the simulator's species
-- id and legacy ecological label; historical and live ids display alike.
local M={}
local families={
    cyanobacteria={ending="он",role="Сине-зелёные маты"},
    spore_fern={ending="ел",role="Споровый папоротник"},
    grazer={ending="ар",role="Пастбищник"},
    burrower={ending="ур",role="Почвенный норник"},
    filter_feeder={ending="ир",role="Планктонный фильтратор"},
    stalker={ending="ан",role="Странник-охотник"},
    scavenger={ending="ас",role="Всеядный падальщик"},
    apex={ending="ор",role="Вершинный хищник"}
}
-- All family endings end in a hard consonant. The coined names have one
-- shared Russian declension; neither a surname nor an ecological claim.
local start={"Али","Аро","Бри","Вау","Вели","Вере","Гели","Гре","Дари","Дело","Ело",
    "Ила","Иро","Кели","Коро","Лави","Ларо","Ливи","Маро","Мире","Нари","Нери","Оро",
    "Рау","Рели","Севи","Сере","Тали","Теро","Уло","Фари","Хели","Эли","Эро","Юри","Яло"}
local link={"в","л","м","н","р","с","т","д","з","бр","вр","рел","лев","мб","нд","нт","рд",
    "рт","св","ст","льд","лд","др","тр","ск","вес","нг"}
local marks={"ар","арх","вар","вил","вир","дар","дел","дин","дор","зар","кар","кир","кор",
    "лар","лен","лер","лир","лон","лур","мер","мир","мор","нар","нер","нир","нор","рал","рен",
    "рил","рон","сар","сел","сир","сол","сор","тар","тер","тир","тор","ур","фар","фер","хор"}
local edges={"и","а","у","е","о","э","ия","ио","ау","ей","уэ","ель","эй","ар","ип","ор","ай",
    "ен","ён","ан","он","ам","им","ис","ик","ист","ир","ин","ов","ид","ед","ав","ат","ут","ал",
    "ол","ум","ул","от","ит","иш","икс","ейл"}
local big=2147483647
local slots=#marks*#edges
local function hash(seed,key)
    local n=tonumber(seed) or 1
    n=(math.floor(math.abs(n))+814723)%big
    for i=1,#key do n=(n*131+key:byte(i)+11)%big end
    return (n*48271+17)%big
end
local function lower_first(value)
    local a,b=value:byte(1,2)
    if a==208 and b>=144 and b<=159 then return string.char(208,b+32)..value:sub(3) end
    if a==208 and b>=160 and b<=175 then return string.char(209,b-32)..value:sub(3) end
    if a==208 and b==129 then return "ё"..value:sub(3) end
    return (value:gsub("^%u",string.lower))
end
local function upper_first(value)
    local a,b=value:byte(1,2)
    if a==208 and b>=176 then return string.char(208,b-32)..value:sub(3) end
    if a==209 and b<=143 then return string.char(208,b+32)..value:sub(3) end
    if a==209 and b==145 then return "Ё"..value:sub(3) end
    return value
end

function M.root(id)
    return type(id)=="string" and (id:match("^(.-)_s%d+") or id:match("^[^/]+")) or nil
end

local diet_labels={
    producer="Создаёт себе пищу",
    herbivore="Травоядный",
    omnivore="Всеядный",
    predator="Хищник",
    detritivore="Питается остатками",
    scavenger="Питается падалью",
    consumer="Ест другие организмы"
}

function M.diet_label(role)
    return diet_labels[role] or "Питание не определено"
end

function M.role(value)
    local is_record=type(value)=="table"
    local group=M.root(is_record and value.id or value)
    local family=families[group]
    return family and family.role or is_record and diet_labels[value.role] or "Вид"
end

function M.form(seed,value)
    local id=type(value)=="table" and value.id or value
    local family_id=M.root(id)
    if not family_id then return end
    if id=="kalduzh_precursor" then
        return {label="Минеральные колонии",genus="Минеральная колония",short="Кальдужи",
            nominative="минеральные колонии",genitive="минеральных колоний",dative="минеральным колониям"}
    end
    local family=families[family_id]
    local stem=hash(seed,family_id)
    local coda=family and family.ending or "ур"
    local root=start[stem%#start+1]..link[math.floor(stem/#start)%#link+1]..coda
    local prefix,spoken
    local branch=family and id~=family_id and id:match("_s(%d+)$")
    if branch or id~=family_id or not family then
        local code=branch and tonumber(branch) or hash(seed,id.."/form")
        -- Sequence numbers identify the branch internally. Translate them
        -- into readable syllables, without showing the number or re-rolling
        -- older branches when a young one appears. Extend beyond one cycle.
        local n=(code*47+hash(seed,family_id.."/branch"))%slots
        prefix=marks[n%#marks+1]..edges[math.floor(n/#marks)+1]
        if branch and code>=slots then
            local extra=math.floor(code/slots)
            while extra>0 do
                prefix=prefix..edges[extra%#edges+1]
                extra=math.floor(extra/#edges)
            end
        end
        spoken=prefix.."-"..lower_first(root)
    else
        spoken=lower_first(root)
    end
    local label=upper_first(spoken)
    return {label=label,genus=root,short=prefix and upper_first(prefix) or root,
        nominative=spoken.."ы",genitive=spoken.."ов",dative=spoken.."ам"}
end

function M.display(seed,value)
    local n=M.form(seed,value)
    return n and n.label or type(value)=="table" and value.name or "Неизвестный вид"
end

function M.forms(seed,value)
    local n=M.form(seed,value)
    return n and {n.nominative,n.genitive,n.dative}
end

-- These wrappers replace only a generated display prefix, never a named
-- family or society. Even a saved Creator prompt keeps its original facts.
function M.find(world,id)
    if not id then return end
    for _,s in ipairs(world.planet.biosphere.species or {}) do
        if id==s.id then return s end
    end
end

function M.society(world,society)
    if not society or not society.name then return end
    local original=society.name
    local taxon=M.find(world,society.species_id)
    if not taxon or type(taxon.name)~="string" then return original end
    local prefix="Общество: "..taxon.name
    local tail=original:sub(#prefix+1)
    if original:sub(1,#prefix)==prefix then
        local remaining=tail
        while remaining~="" do
            local rest=remaining:match("^ · преемник %d+(.*)$")
            if not rest then break end
            remaining=rest
        end
        if remaining=="" then return "Общество: "..M.display(world.meta.seed,taxon)..tail end
    end
    return original
end

function M.context(world,event)
    local text=event.context
    local taxon=M.find(world,event.species_id)
    if taxon and text and taxon.name and text:sub(1,#taxon.name+1)==taxon.name..":" then
        return M.display(world.meta.seed,taxon)..text:sub(#taxon.name+1)
    end
    if not text then return end
    local society,other
    local civ=world.civilization
    local relation=event.relation_key and ((civ.politics or {}).relations or {})[event.relation_key]
    for _,v in ipairs(civ.societies or {}) do
        if v.id==(event.society_id or relation and relation.a_id) then society=v end
        if relation and v.id==relation.b_id then other=v end
    end
    if society and society.name then
        local prefix=society.name
        local label=M.society(world,society)
        if other and other.name then
            prefix=prefix.." / "..other.name
            label=label.." / "..M.society(world,other)
        end
        if text:sub(1,#prefix+1)==prefix..":" then return label..text:sub(#prefix+1) end
    end
    return text
end

return M
