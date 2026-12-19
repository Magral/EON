-- Presentation of demonstrated niches. It does not roll outcomes or alter population.
local M={}
function M.profile(sp)
    local o=sp and sp.story_origin
    if not o then return end
    local t=sp.founder_traits or sp.traits or {}
    local root=(sp.lineage_id or sp.id):match("^[^/]+")
    if root=="spore_fern" and o.biome=="alpine" and o.temperature<.38 and (t.thermal_optimum or 1)<.53 then
        return "alpine_fern","Горная розетка"
    end
    if root=="spore_fern" and o.biome=="rainforest" and o.temperature>.65 and o.moisture>.65 then
        return "forest_fern","Высокая споровая крона"
    end
    if root=="filter_feeder" and o.biome=="ocean" then
        if o.temperature<.47 and (o.thermal_shift or 0)<-.025 then
            return "cold_filter","Гребенчатый фильтратор"
        elseif o.temperature>.75 and (o.thermal_shift or 0)>.025 then
            return "warm_filter","Двухвеерный фильтратор"
        end
    end
    if root=="burrower" and (o.biome=="grassland" or o.biome=="savanna") and
        o.temperature>.66 and (o.thermal_shift or 0)>0 and (t.thermal_optimum or 0)>.62 then
        return "warm_burrow","Теплолюбивый норник"
    end
    if root=="burrower" and (o.biome=="grassland" or o.biome=="savanna") and
        o.temperature<.60 and o.moisture<.38 and (o.thermal_shift or 0)<0 and (t.thermal_optimum or 1)<.59 then
        return "cool_burrow","Норник сухих равнин"
    end
end
function M.origin_page(profile,chapter)
    local o=chapter.subject.story_origin
    local region=chapter.region.id
    if profile=="alpine_fern" then
        return {("В %d-м секторе на склоне обособилась горная ветвь спорового папоротника. Ей подходит более холодная среда, чем исходной линии."):format(region),
            "Над камнем почти не видно стеблей. В зарисовке листья собраны низко, в розетку: так художник показывает жизнь на открытом, холодном склоне.",
            "Это первая запись о ветви. Дальше книга покажет, удержится ли она на горе."}
    end
    if profile=="forest_fern" then
        local change=(o.thermal_shift>0 and o.moisture_shift>0) and
            "Ей подходит больше тепла и влаги, чем исходной линии." or
            "У новой ветви свой баланс тепла и влаги."
        return {("Во влажном лесу, в %d-м секторе, выделилась новая ветвь спорового папоротника. %s"):format(region,change),
            "Новые листья в зарисовке подняты выше и собираются в вытянутую крону. У основания остаются знакомые свёрнутые споровые побеги.",
            "Здесь начинается её собственная история."}
    end
    if profile=="cold_filter" then
        return {("В холодных водах %d-го сектора обособилась ветвь планктонных фильтраторов. Ей подходит более холодная вода, чем родительской линии."):format(region),
            "На зарисовке её видно по светлому гребню, похожему на раскрытую расчёску. За плотным телом тянется одна длинная лента.",
            "Это первая запись о ветви. Дальше книга покажет, приживётся ли она в этих водах."}
    end
    if profile=="warm_filter" then
        return {("В тёплых водах %d-го сектора выделилась новая ветвь фильтраторов. Её температурный оптимум выше, чем у родительской линии."):format(region),
            "Художник показал её с двумя расходящимися веерами. Между ними виден янтарный отблеск, а позади тела тянутся две лёгкие ленты.",
            "Пока это небольшая популяция. Одна зарисовка ещё ничего не говорит о её судьбе."}
    end
    if profile=="cool_burrow" then
        return {("На сухой равнине в %d-м секторе обособилась новая ветвь норников. Ей подходит более прохладная почва, чем исходной линии."):format(region),
            "На зарисовке её легко узнать по короткому хвосту и высокому, плотно собранному панцирю. Широкие передние лапы выдают в ней родню других землекопов.",
            "Здесь начинается история этой ветви. Удержится ли она на равнине, станет ясно позже."}
    end
    return {("В %d-м секторе среди почвенных норников отделилась ветвь, которой подходит более тёплая почва. В начале она малочисленна."):format(region),
        "Норник остаётся землекопом. В зарисовке у тёплой ветви низкий раздельный панцирь и широкие лапы, которыми удобно отгребать грунт.",
        "Новая ниша даёт шанс, но не гарантирует, что ветвь закрепится."}
end
function M.followup(profile,change,origin_year,region,origin_region)
    if change=="grown" and profile=="cold_filter" then
        local where=region~=origin_region and ("Самая крупная группа теперь в %d-м секторе, а не там, где мы впервые увидели гребни."):format(region)
            or "Самая крупная группа всё ещё в тех водах, где впервые заметили эту ветвь."
        return {"Один светлый гребень было легко потерять из виду. Теперь холодная ветвь достаточно многочисленна, чтобы в зарисовке появилась целая группа.",
            where,("По записи %d-го года можно вернуться к её началу."):format(origin_year)}
    elseif change=="grown" and profile=="warm_filter" then
        local where=region==origin_region and "В том же секторе теперь видно сразу несколько пар раскрытых вееров."
            or ("Теперь больше всего этих существ наблюдается в %d-м секторе."):format(region)
        return {("Когда в книге появилась запись %d-го года, новая ветвь была малочисленной. С тех пор она заметно выросла."):format(origin_year),
            where,"Два веера по-прежнему отличают её от других фильтраторов."}
    end
    if change=="grown" and profile=="alpine_fern" then
        return {"Горная ветвь не исчезла после первых сезонов: теперь она заметно многочисленнее. На склоне, где прежде были редкие розетки, можно увидеть целую россыпь.",
            ("Это продолжение записи %d-го года. Соседние долины могли пойти своей дорогой; здесь важен след именно этой ветви."):format(origin_year)}
    elseif change=="declined" then
        local text=profile=="warm_burrow" and "В тёплой степи эта ветвь так и осталась редкой. Сейчас здесь меньше норников, чем при отделении. Но ветвь не исчезла: за ней ещё можно наблюдать." or
            "Эта ветвь стала малочисленнее, чем при отделении, но не исчезла. У неё ещё есть шанс закрепиться."
        return {text,
            ("На странице %d-го года видно, где и при каких условиях она началась."):format(origin_year)}
    elseif change=="extinct" then
        return {"Эта ветвь исчезла из симуляции. Это не означает, что вымерла вся родственная линия.",
            ("Первую запись о ней можно открыть на странице %d-го года."):format(origin_year)}
    end
    return {"Эта ветвь стала заметно многочисленнее, чем при отделении.",
        ("Первая запись о ней сохранилась на странице %d-го года."):format(origin_year)}
end
return M
