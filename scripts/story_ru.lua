-- Russian realization. Slots can hold a noun/verb in the required form, or a
-- token from the shared lexicon. No lookup by event type, actor ID or seed.
local species={
    spore_fern={"споровые папоротники","споровых папоротников","споровым папоротникам"},
    burrower={"почвенные норники","почвенных норников","почвенным норникам"},
    grazer={"пастбищники","пастбищников","пастбищникам"},
    filter_feeder={"планктонные фильтраторы","планктонных фильтраторов","планктонным фильтраторам"},
    stalker={"странники-охотники","странников-охотников","странникам-охотникам"},
    scavenger={"всеядные падальщики","всеядных падальщиков","всеядным падальщикам"},
    apex={"вершинные хищники","вершинных хищников","вершинным хищникам"},
    cyanobacteria={"сине-зелёные маты","сине-зелёных матов","сине-зелёным матам"}
}
local terrain={
    grassland={"в степи","в степь","из степи","степь","степь"},
    temperate_forest={"в лесу","в лес","из леса","умеренный лес","умеренный лес"},
    boreal_forest={"в хвойном лесу","в хвойный лес","из хвойного леса","хвойный лес","хвойный лес"},
    rainforest={"во влажном лесу","во влажный лес","из влажного леса","влажный лес","влажный лес"},
    alpine={"высоко в горах","в горы","из гор","высокогорье","высокогорье"},
    wetland={"на болотах","на болота","с болот","болота","болота"},
    tundra={"в тундре","в тундру","из тундры","тундра","тундру"},
    desert={"в пустыне","в пустыню","из пустыни","пустыня","пустыню"},
    savanna={"в саванне","в саванну","из саванны","саванна","саванну"},
    ocean={"в океане","в океан","из океана","океан","океан"}
}
local function land(f)
    return terrain[f.biome] or {"здесь","сюда","отсюда","местный ландшафт","прежний ландшафт"}
end
local function family(f)
    local p=f.participants and f.participants[1]
    local s=p and p.species
    local id=s and (s.lineage_id or s.id)
    return type(id)=="string" and id:match("^[^/]+")
end
local function names(f)
    return species[family(f)] or {"местные жители","местных жителей","местным жителям"}
end
local function cap(s)
    local a,b=s:byte(1,2)
    if a==208 and b>=176 then return string.char(208,b-32)..s:sub(3) end
    if a==209 and b<=143 then return string.char(208,b+32)..s:sub(3) end
    if a==209 and b==145 then return "Ё"..s:sub(3) end
    return s:gsub("^%l",string.upper)
end
local words={
    terrain="ландшафт",change="изменился",exhaust="иссякли",empty="опустело",establish="основала",
    locals="жители",some="часть жителей",majority="большинство",home="поселение",
    secondHome="новое",society="общество",way="дорога к соседям",
    people="переселенцы",neighbors="соседи",migrants="переселенцев",part="часть припасов",
    stores="запасы",stock="запас еды",meal="еды на всех",enough="еды на всех",
    support="помощи соседей",food="еду",journey="на дорогу",materials="часть материалов",
    passage="о проходе",nearby="на соседний участок",producers="биомасса продуцентов",
    expand="разрослось",shrink="поредело",vanish="распалось",split="разделилось",
    found="основали",open="открылась",close="закрылась",agree="договорились",
    lack="не хватило",have="хватило",send="отправили",give="отдали взамен",
    leave="покинула",welcome="приняли",stay="осталось",move="перебралась",
    spent="ушла",small="был совсем невелик",increase="увеличился",decrease="сократился",peace="заключили мир",fight="вступили в войну",
    trade="начали торговать",unite="заключили союз",renegotiate="изменили условия договора"
}
local function word(x,f)
    if not x then return "" end
    if x:sub(1,1)~="@" then return x end
    if x=="@species" then return names(f)[1] end
    if x=="@community" then return "поселение "..names(f)[2] end
    if x=="@group" then return "часть "..names(f)[2] end
    return assert(words[x:sub(2)],"missing form "..x)
end
local function clause(f,v)
    if not v then return "" end
    local s=word(v.subject,f)
    local location=({["in"]=land(f)[1],to=land(f)[2],near="неподалёку"})[v.place] or ""
    if v.verb=="@lack" or v.verb=="@have" then
        return (location~="" and location.." " or "")..names(f)[3].." "..word(v.verb,f).." "..word(v.object,f)
    end
    local verb=word(v.verb,f)

    if v.verb=="@increase" and v.subject=="@producers" then verb="выросла" end
    if v.verb=="@decrease" and v.subject=="@producers" then verb="сократилась" end
    if v.verb=="@decrease" and v.subject=="@group" then return "на прежнем месте их стало меньше" end
    return ((s.." "..verb.." "..word(v.object,f).." "..location):gsub("%s+"," "):gsub("%s+$",""))
end
local function sentence(s)
    if s=="" then return "" end
    return cap(s)..(s:match("[.!?]$") and "" or ".")
end
local function join(a,b)
    return a..(a~="" and b~="" and " " or "")..b
end
local titles={choice="Разные пути",contrast="Перемены",consequence="Что изменилось",observation="Наблюдение"}
local function render(plan)
    local f,p=plan.fact,plan.memory
    local title=f.title or titles[plan.mode]
    local lead=clause(f,plan.head)
    local opening=clause(f,plan.setting)
    local tail=clause(f,plan.detail)
    local extra=clause(f,plan.second)
    local span=plan.elapsed or 0
    local here=land(f)
    if f.created==f.subject and f.created then title="Новосёлы" end

    if f.transition then
        local from,to=terrain[f.transition.from],terrain[f.transition.to]
        if from and to then
            title="Смена ландшафта"
            lead="прежде здесь "..(f.transition.from=="wetland" and "были " or
                f.transition.from=="alpine" and "было " or
                (from[4]:match("а$") and "была " or "был "))..from[4]
            tail="теперь здесь "..to[4]
        end
    end
    if plan.connection=="relay" and plan.focus==p.subject then
        local kin=family(f) and family(f)==family(p)
        title="Через соседей"
        local new=plan.previous and plan.previous.created==f.subject and plan.previous.year==f.year
        opening=land(p)[1]..(kin and (new and " уже жили сородичи новосёлов" or " обосновались "..names(p)[1]) or " уже было поселение")
        lead="дальние соседи отправили "..word(plan.head.object,f).." "..here[2]..(kin and " через их поселение" or " через это поселение")
        if plan.repeated and plan.repeated.path.via==f.path.via then
            title="Знакомая дорога"
            opening="припасы для "..names(f)[2].." уже шли этим путём"
            lead="теперь те же соседи снова отправили еду "..here[2]
            if plan.repeated.transfer and f.transfer then
                local delta=f.transfer.received-plan.repeated.transfer.received
                tail="до жителей дошло "..(math.abs(delta)<1e-8 and "столько же припасов, сколько" or
                    delta>0 and "больше припасов, чем" or "меньше припасов, чем").." в прошлый раз"
            end
        end
    elseif plan.connection=="reverse" and f.path.goods=="@food" and p.path.goods=="@people" and p.created==f.path.from then
        title="Обратный путь"
        opening="когда-то часть "..names(f)[2].." ушла "..here[3].." и основала поселение по соседству"
        lead="теперь оттуда "..word(plan.head.verb,f).." "..word(plan.head.object,f).." тем, кто остался"
        if plan.previous and plan.previous.after and plan.previous.before and plan.previous.before.hunger
            and not plan.previous.after.hunger and f.before and not f.before.hunger and plan.detail and plan.detail.verb=="@small" then
            tail="К тому времени "..here[1].." уже не голодали. Но даже теперь припасов было в обрез."
        end
    elseif plan.connection=="repeat" and f.path.goods=="@people" and p.path.goods=="@people" and p.created==f.path.to then
        title="К своим"
        if plan.setting and plan.setting.verb=="@lack" then
            opening=here[1].." снова не хватало еды"
        end
        if span>1 then opening=join("Прошли годы.",sentence(opening)) end
        lead=f.path.count==2 and "из старого поселения ушли ещё двое" or "из старого поселения снова ушла часть жителей"
        tail="на этот раз им было к кому идти. Их приняли в поселении, которое когда-то основали их земляки"
    elseif plan.comparison then
        title=span>=10 and "Много лет спустя" or title
        local path=p.path and p.path.via and plan.via
        local via=path and path.biome=="alpine" and "через горы" or "от соседей"
        lead="с тех пор как "..via.." доставили припасы, "..lead
        tail="теперь еды хватило на всех, да ещё осталось куда больше, чем тогда прислали соседи"
    elseif plan.second and plan.head.subject==plan.second.subject then
        lead=extra.." и "..word(plan.head.verb,f).." "..word(plan.head.object,f)
        if plan.head.place=="near" then lead=lead.." по соседству" end
        if f.created then title="Два дома" end
        if plan.recurring and f.created and f.before and f.before.food==0 then
            opening,lead="","когда у "..names(f)[2].." кончилась еда, "..lead
        end
    elseif extra~="" then
        lead=join(sentence(lead),sentence(extra))
    elseif plan.connection=="continuation" and span>1 and opening~="" then
        opening=join("Прошли годы.",sentence(opening))
    end
    if f.created and f.created==f.subject and plan.detail and plan.detail.subject=="@stock" then
        tail="на всех новосёлов было совсем немного припасов. Кто из соседей мог бы с ними поделиться?"
    end
    if plan.equal then
        tail=join(sentence(tail),"До жителей дошло столько же еды, сколько у них было про запас.")
    end
    if f.cause then opening=join(sentence(opening),sentence(clause(f,f.cause))) end
    if f.motive then opening=join(sentence(opening),sentence(clause(f,f.motive))) end
    return title,join(sentence(opening),sentence(lead)),tail~="" and sentence(tail) or nil
end
return {render=render}
