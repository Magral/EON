local SpeciesNames=require "scripts.species_names"
local Voice=require "scripts.story_voice"
local Routes=require "scripts.story_route_evidence"
local Refuge=require "scripts.story_refuge_evidence"
local Daily=require "scripts.story_daily_life"
local Institutions=require "scripts.story_institutions"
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
    temperate_forest={"в умеренном лесу","в умеренный лес","из умеренного леса","умеренный лес","умеренный лес"},
    boreal_forest={"в хвойном лесу","в хвойный лес","из хвойного леса","хвойный лес","хвойный лес"},
    rainforest={"во влажном лесу","во влажный лес","из влажного леса","влажный лес","влажный лес"},
    alpine={"высоко в горах","в горы","с гор","высокогорье","высокогорье"},
    wetland={"на болотах","на болота","с болот","болота","болота"},
    tundra={"в тундре","в тундру","из тундры","тундра","тундру"},
    desert={"в пустыне","в пустыню","из пустыни","пустыня","пустыню"},
    savanna={"в саванне","в саванну","из саванны","саванна","саванну"},
    ocean={"в океане","в океан","из океана","океан","океан"}
}
local past={wetland="были",alpine="было",grassland="была",tundra="была",desert="была",savanna="была"}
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
    local actor=f.participants and f.participants[1]
    if f.name_seed~=nil and actor and actor.species and actor.species.id then
        local generated=SpeciesNames.forms(f.name_seed,actor.species)
        if generated then return generated end
    end
    local known=species[family(f)]
    if known then return known end
    if actor and actor.forms then return actor.forms end
    local name=actor and actor.species and actor.species.name
    if name then
        local label=" «"..name:gsub("%s*·.*$","").."»"
        return {"представители вида"..label,"представителей вида"..label,"представителям вида"..label}
    end
    return {"местные жители","местных жителей","местным жителям"}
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
    if type(x)=="table" then
        local actor=assert(f.participants[x.actor],"unknown participant")
        if actor.forms then return actor.forms[x.case or 1] end
        if actor.species then return names({participants={actor},name_seed=f.name_seed})[x.case or 1] end
        return assert(actor.name,"missing actor name")
    end
    if x:sub(1,1)~="@" then return x end
    if x=="@species" then return names(f)[1] end
    if x=="@community" then return "поселение "..names(f)[2] end
    if x=="@group" then return "часть "..names(f)[2] end
    return assert(words[x:sub(2)],"missing form "..x)
end
local seasons={"весной","летом","осенью","зимой"}
local function clause(f,v)
    if not v then return "" end
    if v.subject=="@diet" then
        local food=names({participants={v.object},name_seed=f.name_seed})[1]
        return "в рационе "..names(f)[2].." появились "..food
    end
    if v.subject=="@centre" then
        local where=land({biome=v.site})[1]
        if v.position=="source" then return "сейчас больше всего их "..where end
        if v.position=="destination" then return "сейчас именно там их больше всего" end
        return "больше всего "..names(f)[2].." встречается "..where
    end
    if v.origin and v.site and v.verb=="@move" then
        local when=seasons[v.season] or ""
        local route=land({biome=v.origin})[3].." "..land({biome=v.site})[2]
        if v.site==v.origin then route="на соседний участок" end
        local group=word(v.subject,f)
        if f.participants[1].species.role=="producer" then
            return when.." "..names(f)[1].." расселились "..route
        end
        return when.." "..group.." перебралась "..route
    end
    local s=word(v.subject or (f.participants and f.participants[1] and {actor=1}),f)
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
local titles={portrait="Приметы",habit="Привычный путь",meeting="На пересечении путей",echo="След прошлого",fork="Два пути",choice="Разные пути",contrast="Перемены",consequence="Что изменилось",observation="Наблюдение"}
local function render(plan)
    local f,p=plan.fact,plan.memory
    if f.institution then return Institutions.render(f.institution) end
    local title=f.title or titles[plan.mode]
    local lead=clause(f,plan.head)
    local opening=clause(f,plan.setting)
    local tail=clause(f,plan.detail)
    if plan.journey=="greater" then
        tail="на дорогу ушло больше припасов, чем дошло до посёлка"
    elseif plan.journey then
        local qualifier=plan.journey=="near" and "почти столько же" or "столько же"
        tail="на дорогу ушло "..qualifier.." припасов, сколько дошло до посёлка"
    end
    local extra=clause(f,plan.second)
    local span=plan.elapsed or 0
    local here=land(f)
    if plan.edge then
        local a,b=plan.early,plan.late
        local when,thenAt=seasons[a.season],seasons[b.season]
        local same=a.season==b.season
        local start,finish=land({biome=a.origin}),land({biome=a.site})
        local group=names(f)
        local plant=f.participants[1].species.role=="producer"
        local moved=plant and "расселились" or "перебрались"
        local route=a.origin==a.site and "между соседними участками" or start[3].." "..finish[2]
        if plan.pattern=="rhythm" then
            title="Один и тот же путь"
            opening=clause(f,plan.portrait)
            if plan.detail and plan.detail.position=="destination" then
                opening="больше всего "..group[2].." сейчас "..finish[1]
                lead="сюда они перебирались "..start[3].." и "..when..", и "..thenAt
                if plant then lead="сюда они расселялись "..start[3].." и "..when..", и "..thenAt end
                tail=""
            elseif plan.visits==4 then
                if plant then
                    lead="весной "..group[1].." расселялись "..route
                    tail="летом путь повторился. И осенью, и зимой — всё туда же"
                else
                    lead="сезон за сезоном, с весны до зимы, "..group[1].." перебирались "..route
                end
            elseif plant then
                lead=when.." "..group[1].." расселялись "..route
                tail=thenAt.." они снова распространялись в том же направлении"
            elseif a.origin==a.site then
                lead=when.." часть "..group[2].." перебралась на соседний участок"
                tail=thenAt.." движение между этими участками повторилось"
            else
                lead="и "..when..", и "..thenAt.." часть "..group[2].." перебиралась "..route
            end
        elseif plan.pattern=="confluence" then
            title="Место встречи"
            opening=finish[2].." "..group[1].." "..moved.." с разных сторон"
            lead=when.." — "..start[3]..", "..(same and "тогда же" or thenAt).." — "..land({biome=b.origin})[3]
        else
            title=plan.pattern=="opposite" and "В обе стороны" or "Разные пути"
            opening=when.." "..group[1].." "..moved.." "..(a.origin==a.site and "на соседний участок" or route)
            lead=(same and "в тот же сезон" or thenAt).." "..(plan.pattern=="opposite" and
                "движение шло и в обратную сторону" or
                "оттуда же — "..land({biome=b.site})[2])
        end
        if plan.pattern~="rhythm" and plan.detail and plan.detail.position=="destination" then
            tail="больше всего "..group[2].." сейчас "..land({biome=plan.head.site})[1]
        end
    elseif plan.mode=="portrait" then
        local outline=clause(f,plan.portrait)
        if f.lens=="field" then
            title=cap(here[1])
            opening=outline
        else
            opening=sentence(outline)
        end
    end
    if f.diet_swap then
        local swap=f.diet_swap
        local former=names({participants={swap.from},name_seed=f.name_seed})
        local present=names({participants={swap.to},name_seed=f.name_seed})
        title="Смена рациона"
        if swap.same_family then
            if f.name_seed~=nil and former[1]~=present[1] then
                opening="в рационе "..names(f)[2].." одна разновидность сменила другую"
                lead="раньше в него входили "..former[1]..", теперь — "..present[1]
            else
                opening="в рационе "..names(f)[2].." по-прежнему "..present[1]
                lead="но одна разновидность сменила другую"
            end
        else
            opening="прежде в рацион "..names(f)[2].." входили "..former[1]
            lead="теперь их место в рационе заняли "..present[1]
        end
        tail=""
    elseif plan.mode=="echo" and plan.head.subject=="@diet" and plan.recall.subject=="@diet" then
        opening="когда-то в рационе "..names(f)[2].." появились "..names({participants={plan.recall.object},name_seed=f.name_seed})[1]
        lead="теперь в нём "..(plan.recall.object.id==plan.head.object.id and "снова " or "ещё и ")..names({participants={plan.head.object},name_seed=f.name_seed})[1]
    elseif plan.mode=="echo" and not f.transition then
        local earlier=clause(plan.echo,plan.recall)
        if plan.echo.year and f.year and plan.echo.year<f.year then
            opening="прежде "..earlier
            lead="теперь "..lead
        elseif plan.recall.verb~=plan.head.verb then
            opening=earlier
        end
    end
    if f.created==f.subject and f.created then title="Новосёлы" end

    if f.transition then
        local from,to=terrain[f.transition.from],terrain[f.transition.to]
        if from and to then
            title="Смена ландшафта"
            lead="прежде здесь "..(past[f.transition.from] or "был").." "..from[4]
            tail="теперь здесь "..to[4]
            local prior=plan.echo and plan.echo.transition
            if prior and prior.to==f.transition.from and terrain[prior.from] then
                opening="когда-то здесь "..(past[prior.from] or "был").." "..terrain[prior.from][4]
                lead="потом на этом месте "..(past[prior.to] or "был").." "..from[4]
                if prior.from==f.transition.to then tail="теперь здесь снова "..to[4] end
            end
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
        local prior=plan.repeated
        local arrives=f.transfer and f.transfer.received
        local already_recovered=plan.previous and plan.previous.after and plan.previous.before
            and plan.previous.before.hunger and not plan.previous.after.hunger and f.before and not f.before.hunger
        if prior and prior.path.via==f.path.via and prior.transfer and arrives and f.before and f.after then
            local delta=arrives-prior.transfer.received
            title="Снова тем же путём"
            opening="из нового поселения снова пришла еда"
            lead="прислали "..(math.abs(delta)<1e-8 and "столько же, сколько" or delta>0 and "больше, чем" or "меньше, чем").." в прошлый раз"
            if f.before.hunger and f.after.hunger then
                title="Припасы, но не передышка"
                if f.before.food==0 then opening="к приходу нового груза старые запасы иссякли" end
                tail="запас пополнился, но еды на всех по-прежнему не хватало"
            elseif already_recovered then
                title="После голода"
                opening="в старом поселении уже хватало еды на всех, когда пришла новая поставка"
                if f.after.low then tail="даже с этой поставкой в запасе ещё было немного еды" end
            elseif f.before.low and not f.after.low and not f.after.hunger then
                title="Больше не впритык"
                if f.before.food and f.before.food>arrives then
                    opening="в этот раз в старом поселении уже было больше припасов, чем привезли соседи"
                end
                tail="после поставки запас уже не был скудным"
            end
        else
            title="Обратный путь"
            opening="когда-то часть "..names(f)[2].." ушла "..here[3].." и основала поселение по соседству"
            if plan.counterpart and plan.counterpart~=p and plan.counterpart.path.goods=="@people" and plan.counterpart.year and p.year and plan.counterpart.year>p.year+1 then
                opening="по этому пути "..here[3].." ушли сначала основатели нового поселения, а годы спустя — их земляки"
            end
            lead="теперь из нового поселения в старое отправили еду"
            if already_recovered and plan.detail and plan.detail.verb=="@small" then
                tail="к тому времени "..here[1].." уже не голодали"
                if arrives and arrives>f.before.food then
                    tail=tail..". Прислали больше, чем у "..names(f)[2].." было в запасе. И всё же еды осталось в обрез"
                end
            end
        end
    elseif plan.connection=="repeat" and f.path.goods=="@people" and p.path.goods=="@people" and p.created==f.path.to then
        title="К своим"
    elseif plan.shortage_repeat and plan.mode~="choice" and not plan.edge and not plan.second then
        local beat=plan.shortage_repeat
        local earlier=plan.repeated.year and "в "..plan.repeated.year.." году" or "в прежней записи"
        if beat=="new" then
            title="Когда кончились запасы"
            opening="при прежней поставке "..names(f)[3].." хватало еды на всех. К новой поставке запасы уже иссякли"
            lead="припасы снова пришли от тех же соседей"
        elseif beat=="deeper" then
            title="Нехватка усилилась"
            opening="к новой поставке нехватка еды стала острее, чем "..earlier
            local known=plan.repeated.before
            if known.population and f.before.population and f.before.population<known.population*.95 then
                opening="в поселении стало меньше жителей. И всё же нехватка еды стала острее, чем "..earlier
            end
            lead="соседи снова прислали припасы"
        elseif beat=="slight" then
            title="Ещё немного ближе"
            opening="к новой поставке еды недоставало чуть меньше, чем "..earlier
            lead="припасы снова пришли от тех же соседей"
        elseif beat=="lasting" then
            title="Всё ещё впритык"
            opening="прошли годы, а к приходу нового груза нехватка еды была почти такой же, как "..earlier
            lead="соседи по-прежнему присылали припасы"
        else
            title="Уже не так голодно"
            opening="к приходу припасов нехватка уже была меньше, чем "..earlier
            lead="еда снова пришла от тех же соседей"
        end
        tail="запас пополнился, но еды на всех по-прежнему не хватало"
    elseif plan.recovery_delivery and plan.mode~="choice" and not plan.edge and not plan.second then
        title="Еда на сегодня"
        opening=here[1].." "..names(f)[3].." уже хватало еды на всех"
        lead="когда пришла поставка от соседей, в ней оказалось больше, чем было в запасе у самого поселения"
        tail="и всё же запас оставался скудным"
        local prior=plan.repeated
        if prior and prior.where==f.where and prior.year and prior.year<f.year
            and terrain[prior.biome] and terrain[f.biome] and prior.biome~=f.biome
            and prior.after and prior.after.hunger then
            title="На том же месте"
            opening="когда соседи прежде присылали еду "..land(prior)[2]..", её всё равно не хватало на всех"
            lead="теперь на том же месте "..here[4]..", и от тех же соседей снова пришла еда"
            tail=names(f)[3].." уже хватало еды на всех к приходу припасов. Но запас всё ещё был скудным"
        end
    elseif plan.comparison then
        title=span>=10 and "Много лет спустя" or title
        local path=p.path and p.path.via and plan.via
        local via=path and path.biome=="alpine" and "через горы" or "от соседей"
        lead="с тех пор как "..via.." доставили припасы, "..lead
        tail="теперь еды хватило на всех, да ещё осталось куда больше, чем тогда прислали соседи"
    elseif plan.growth then
        local arc=plan.growth
        title=arc.kind=="beyond_decline" and "Больше, чем прежде" or "Со дня основания"
        opening=""
        if arc.founder and arc.founder.after.low==true and arc.founder.after.hunger==false then
            opening="когда "..names(arc.founder)[1].." основали здесь поселение, своих припасов у них было в обрез"
        end
        if arc.kind=="beyond_decline" then
            lead="однажды поселение поредело"
            tail="теперь здесь больше жителей, чем было до той убыли"
        else
            lead="теперь в поселении почти вдвое больше жителей, чем при основании"
            tail=""
        end
    elseif plan.second and plan.head.subject and plan.head.subject==plan.second.subject then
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
        tail="своих припасов у новосёлов было в обрез"
    end
    if plan.equal and not plan.repeated then
        tail=join(sentence(tail),"С этой поставкой запас еды удвоился.")
    end
    if plan.mode=="fork" and f.after and plan.detail and plan.detail.subject=="@majority" then
        title="Два дома"
        opening="у "..names(f)[2].." появился ещё один дом"
        lead="покинув прежний дом, переселенцы основали новое поселение неподалёку"
        if f.after.food==0 and f.after.hunger then
            opening="когда у "..names(f)[2].." иссякли запасы, часть жителей ушла "..here[3]
            lead="неподалёку они основали новое поселение"
        end
        tail="а в прежнем доме осталось большинство жителей"
        if f.after.hunger then tail=tail..", и еды на всех по-прежнему не хватало" end
        if f.biome=="ocean" then
            -- Leaving a settlement is not necessarily leaving the ocean.
            local empty=f.before and f.before.food==0 and f.after.food==0 and f.after.hunger
            local prior=plan.previous
            local same_shortage=empty and prior and prior.where==f.where and prior.year==f.year
                and prior.after and prior.after.id==f.before.id and prior.after.food==0
                and prior.before and prior.before.hunger==false and prior.after.hunger==true
            opening=same_shortage and "в тот же год, когда кончились запасы, часть "..names(f)[2].." покинула поселение"
                or empty and "когда кончились запасы, часть "..names(f)[2].." покинула поселение"
                or "часть "..names(f)[2].." покинула прежнее поселение"
            lead=f.arrival and f.arrival.biome=="ocean" and "новое поселение они основали неподалёку, в тех же водах"
                or "неподалёку они основали новое поселение"
            if f.arrival and f.arrival.food==0 and empty then
                opening=same_shortage and "в тот год у "..names(f)[2].." иссякли запасы"
                    or "в поселении уже не осталось припасов"
                lead=f.arrival.biome=="ocean" and "часть жителей ушла и основала свой посёлок в тех же водах"
                    or "часть жителей ушла и основала свой посёлок неподалёку"
                tail="большинство осталось дома. Посёлков теперь два, а припасов нет ни в одном"
            end
        end
    end
    if plan.connection=="repeat" and p.created==f.path.to and f.path.goods=="@people" and p.path.goods=="@people" then
        opening="там, где обосновались первые переселенцы, приняли "..(f.path.count==2 and "ещё двоих" or "новых переселенцев")
        lead="они пришли "..here[3]..", с родины первых поселенцев"
        tail="новых соседей и тех, кто их принял, связывает прежний дом"
        if plan.setting and plan.setting.verb=="@lack" then
            tail="а что осталось дома? У "..names(f)[2].." опять не хватало еды на всех"
            if f.after.food==0 then tail="в прежнем доме у "..names(f)[2].." опять нечем было накормить всех. Запасы кончились" end
        end
    end
    if plan.head.subject=="@producers" then
        title=cap(here[1])
        lead=here[1].." общая масса организмов, на которых держится пищевая цепь, "..(plan.head.verb=="@increase" and "выросла" or "уменьшилась")
    end
    if plan.detail and plan.detail.source=="population" and plan.detail.to and plan.detail.from and plan.detail.to>0 and plan.detail.to<plan.detail.from then
        tail="к концу года в поселении стало меньше жителей"
    end
    if plan.mode=="observation" and plan.sameOpening and opening=="" and plan.last.year
        and f.year and plan.last.year<f.year and not f.path then
        lead="позже "..lead
    end
    if plan.mode=="choice" then
        opening=join("На этот раз в выбор вмешался Создатель.",sentence(opening))
    end
    if opening==tail or lead==tail then tail="" end
    if f.cause then lead=lead:gsub("%.$","")..", потому что "..clause(f,f.cause) end
    if f.motive then opening=join(sentence(opening),sentence(clause(f,f.motive))) end
    if plan.craft or f.scene_beat then
        local parts=Voice.shape(plan,{title=title,opening=opening,lead=lead,tail=tail},clause,sentence)
        title,opening,lead,tail=parts.title,parts.opening,parts.lead,parts.tail
    end
    local route=plan.route
    if route and route.kind=="new_stop" then
        title="Теперь через новых соседей"
        opening="прежде дальние соседи отправляли сюда припасы через другой посёлок"
        lead="часть жителей ушла отсюда и основала свой посёлок"
        tail="когда еду прислали снова, её передали через поселение тех самых переселенцев"
    elseif route and route.kind=="from_the_stop" then
        title="Из нового дома в старый"
        opening="прежде припасы от дальних соседей прошли через посёлок переселенцев"
        lead="на этот раз еду отправили сами новосёлы"
        tail="груз пошёл туда, откуда они когда-то ушли"
    elseif route and route.kind=="mountain_stop" then
        local waypoint=Routes.render(route)
        if waypoint then tail=join(sentence(tail),waypoint) end
    end
    local alternative=Refuge.render(plan.refuge_alternative,plan.site_specific)
    if alternative then opening=join(sentence(opening),alternative) end
    local everyday=Daily.render(plan.daily,f.name_seed)
    if everyday then
        if plan.daily.position=="before_action" then
            opening=join(everyday,sentence(opening))
        elseif plan.daily.action=="shortfall" and plan.daily.problem and plan.daily.method and not plan.craft then
            -- The concrete food shortage carries the beat already.
            if (f.after or {}).food==0 then title="Когда опустели запасы" end
            lead=everyday
        else
            lead=join(sentence(lead),everyday)
        end
    end
    return title,join(sentence(opening),sentence(lead)),tail~="" and sentence(tail) or nil
end
return {render=render}
