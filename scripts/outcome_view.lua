-- Presentation only: never changes the stored first planetary outcome.
local M = {}

local reasons = {
    sustainable = "Одно общество десять лет сохраняло зрелость, достаток и баланс с природой.",
    fragile = "Общество достигло предкосмической эпохи, но не удержало условия устойчивости.",
    collapse = "После появления цивилизаций планета прожила 25 лет без живых обществ.",
    extinction = "На планете десять лет не оставалось ни живых видов, ни обществ.",
    unrealized = "На момент первого итога прошло не менее 500 лет без обществ. Наблюдение можно продолжить."
}

local art = {
    life = "recovery", sapience = "evolution", cities = "agriculture", alliance = "insight",
    science = "science", clean = "science", heritage = "industry", prespace = "space",
    balance = "recovery"
}

-- Only describe a return when the saved first outcome was a world without
-- societies and the current snapshot truly has living ones.
function M.after_first(kind,first_year,current_year,living)
    if not first_year or not current_year or current_year<=first_year or (living or 0)<=0 then return end
    if kind=="unrealized" then
        return "ОБЩЕСТВА ВОЗНИКЛИ ПОЗЖЕ", "РАЗУМ НЕ ВОЗНИК",
            "Первые общества появились уже после первого итога. История планеты продолжается."
    end
    if kind=="collapse" then
        return "ОБЩЕСТВА ВОССТАНОВИЛИСЬ", "РАСПАД",
            "После распада снова появились живые общества. Первый итог остаётся в истории."
    end
end

function M.present(info, show_current)
    local outcome = not show_current and info.outcome or nil
    local stats = outcome and outcome.stats or info.current
    local reason = outcome and reasons[outcome.kind] or nil
    if show_current and info.outcome then
        local _,_,later=M.after_first(info.outcome.kind,info.outcome.year,stats.year,stats.living_societies)
        reason=later or reason
    end
    local lifeless = stats.living_species == 0 and stats.living_societies == 0
    if not reason then
        if outcome then reason = "Зафиксирован первый итог. Наблюдение доступно и после него."
        elseif lifeless then reason = "Сейчас на планете нет живых видов и обществ."
        elseif not stats.best then reason = "Жизнь меняется. Зрелое общество ещё не сформировалось."
        else reason = "Развитие продолжается. Учитывается путь одного общества, а не суммы их достижений." end
    end
    local milestones = {}
    local achievements = {}
    local saved = outcome and outcome.achievements or {}
    for _, item in ipairs(info.achievements) do
        -- After observation starts, never mix newly earned milestones into the first outcome.
        local year
        if outcome then year = saved[item.id] else year = item.year end
        local entry = { id = item.id, name = item.name, year = year, art = art[item.id] or "recovery" }
        achievements[#achievements + 1] = entry
        if year then milestones[#milestones + 1] = entry end
    end
    table.sort(milestones, function(a, b)
        if a.year ~= b.year then return a.year < b.year end
        return a.id < b.id
    end)
    return {
        title = outcome and outcome.title or "ПЛАНЕТАРНЫЙ ИТОГ · СЕЙЧАС",
        reason = reason, outcome = outcome, stats = stats,
        achievements = achievements, milestones = milestones
    }
end

return M
