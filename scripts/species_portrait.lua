local M = { SIZE = 96, THUMBNAIL_SIZE = 40 }

local function unit(value)
    return math.max(0, math.min(1, tonumber(value) or 0.5))
end

local function byte(value)
    return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5)
end

local function ellipse(x, y, cx, cy, rx, ry, slope)
    x, y = x - cx, y - cy
    y = y - x * slope
    return 1 - (x / rx) ^ 2 - (y / ry) ^ 2
end

local function morphology(species, seed)
    local traits = species.traits or {}
    local state = math.floor(math.abs(tonumber(seed) or 1)) % 65521
    -- Descendants keep the random part of their founder's silhouette.
    local lineage = tostring(species.lineage_id or species.parent_lineage_id or species.id)
    local id = lineage:match("^([^/]+)") or lineage
    for i = 1, #id do state = (state * 127 + id:byte(i)) % 65521 end
    local warmth = unit(traits.thermal_optimum) * 0.7 + state / 65521 * 0.3
    local armor = unit(traits.defense)
    local attack = unit(traits.attack)
    local senses = unit(traits.senses)
    local mobility = unit(traits.mobility)
    local resilience = unit(traits.resilience)
    local keel = state / 65521
    local role = species.role
    local aquatic = ((species.habitats or {}).ocean or 0) >= 0.8
    local colony = {}
    if role == "producer" and aquatic then
        for index = 1, 12 do
            state = (state * 25173 + 13849) % 65521
            colony[index] = {
                x = (state % 85 - 42) / 67,
                y = (math.floor(state / 89) % 60 - 32) / 90,
                size = 0.11 + state % 23 / 143
            }
        end
    end
    return {
        aquatic = aquatic,
        colony = colony,
        producer = role == "producer",
        predator = role == "predator",
        omnivore = role == "omnivore",
        shell = 0.16 + armor * 0.12 + (1-mobility)*.11 + resilience*.05,
        span = aquatic and (.49 + mobility*.17) or (.40 + mobility*.13),
        limb = .14 + mobility*.29,
        fin = .18 + mobility*.21,
        crest = .08 + armor*.10 + attack*.08,
        shoulder = .34 + resilience*.16,
        head_x = .39 + mobility*.13,
        head_y = .11 + mobility*.16,
        keel = keel,
        armor = armor,
        rib_count = 5 + math.floor(armor*3 + state%2),
        pattern_shift = (state%311)/311,
        eye_offset = .40 + mobility*.14 + attack*.04,
        jaw = 0.13 + attack * 0.15,
        eye = 0.018 + senses * 0.027,
        slope = 0.12 + state % 17 / 80,
        warmth = warmth,
        r = aquatic and (0.13 + warmth * 0.14) or
            (role == "producer" and (0.12 + warmth * 0.23) or (0.26 + warmth * 0.60)),
        g = role == "predator" and (0.22 + warmth * 0.24) or (0.63 + warmth * 0.19),
        b = aquatic and (0.75 + warmth * 0.16) or (0.80 - warmth * 0.62)
    }
end

local function producer_shape(x, y, form)
    if form.aquatic then
        local shape = ellipse(x, y, 0, -0.23, 0.70, 0.24, 0.07)
        for _, pad in ipairs(form.colony) do
            shape = math.max(shape, ellipse(x, y, pad.x, pad.y, pad.size, pad.size * 0.78, form.slope))
        end
        return shape
    end
    local stem = ellipse(x, y, 0, -0.24, 0.07, 0.54, 0)
    local crown = ellipse(x, y, 0.02, 0.24, 0.12, 0.40, 0)
    for index = 1, 3 do
        local reach = 0.15 + index * 0.065
        local height = -0.31 + index * 0.16
        crown = math.max(crown,
            ellipse(x, y, -reach, height, reach + 0.10, 0.11, -0.52 - form.slope),
            ellipse(x, y, reach, height - 0.08, reach + 0.10, 0.10, 0.40 + form.slope))
    end
    return math.max(crown, stem)
end

local function consumer_shape(x, y, form)
    if form.aquatic then
        local upper_fin = .29 + form.crest*.49
        return math.max(
            ellipse(x, y, 0.04, 0.06, form.span, form.shell, form.slope),
            ellipse(x, y, -.34-form.fin*.21, upper_fin, form.fin*.86, .059+form.armor*.045, -.42-form.keel*.44),
            ellipse(x, y, -.40-form.fin*.31, -.09-form.fin*.29, form.fin*.82, .075+form.armor*.06, .33+form.keel*.24),
            ellipse(x, y, .06, -.15-form.fin*.35, form.fin, .056+form.armor*.063, .48+form.keel*.36))
    end
    local shell = ellipse(x, y, -.12, .06, form.span, form.shell, form.slope)
    if not form.predator then
        shell = math.max(shell, ellipse(x, y, -.16, .17, form.shoulder, form.shell*.80, -form.slope))
    end
    local head = ellipse(x, y, form.head_x, form.head_y, form.jaw, .10+form.shoulder*.14, -.18)
    local neck = ellipse(x, y, form.head_x-.14, form.head_y-.061, .19, .105, .27)
    local tail = ellipse(x, y, -.48-form.fin*.27, .034, .13+form.fin*.32, .073, -.48-form.keel*.31)
    local parts = math.max(shell, head, neck, tail)
    for index = 1, 4 do
        local shoulder = -.14 + (index-2.5)*form.span*.40
        local lean = index<3 and .12+form.keel*.27 or -.16-form.keel*.15
        local foot_y = -.10-form.limb
        parts = math.max(parts,
            ellipse(x, y, shoulder, -.11-form.limb*.42, .067+form.armor*.035, form.limb*.66, lean),
            ellipse(x, y, shoulder-.025, foot_y, .100+form.armor*.051, .059, lean*.52))
        if form.predator then
            local reach=form.crest*(.85+(index%2)*.24)
            parts=math.max(parts,ellipse(x,y,shoulder,.19+form.shell*.42,.056,reach,.43))
        end
    end
    if form.omnivore then
        parts = math.max(parts,
            ellipse(x,y,form.head_x+.055,form.head_y+.16,.17,.028,.72),
            ellipse(x,y,form.head_x-.035,form.head_y+.16,.08,.034,-1.1))
    end
    return parts
end

-- Large portraits separate shell, joint and membrane materials. The small
-- lineage badges keep their established silhouettes and sampling cost.
local function anatomy_light(x,y,form,r,g,b)
    local ax,cy,slope = form.aquatic and .04 or -.12, .06, form.slope
    local body = ellipse(x,y,ax,cy,form.span,form.shell,slope)
    local ux=(x-ax)*.84
    local uy=(y-cy-ux*slope)/form.shell
    if body>0 then
        local phase = (ux+.56)*form.rib_count + uy*uy*.35 + uy*.19 + form.pattern_shift
        local seam = math.max(0,1-math.abs(phase%1-.1)*8)
        local upper = unit(.37+uy*.68-ux*.32)
        local rotation=math.sin(phase*6.283-.96)*.5+.5
        local shell_weight = form.aquatic and .54 + form.armor*.34 or .40 + form.armor*.55
        local shade = 1 - seam*(.35+shell_weight*.33)
        local enamel = rotation*upper*(.10+shell_weight*.23)
        local belly = unit((-uy-.29)*2.1)*.45
        r = (r*shade+enamel*(form.aquatic and .29 or .76))*(1-belly*.29)
        g = (g*shade+enamel*.83)*(1-belly*.20)
        b = b*shade+enamel*.64+belly*.085
        if form.aquatic then
            local pore = unit(1-math.abs(uy+.15+.14*rotation)*7)*seam*unit(1-math.abs(ux)*1.6)
            r,g,b = r+pore*.10, g+pore*.24, b+pore*.31
        else
            local pores=math.max(0,math.sin(x*92+uy*17)*math.sin(uy*41-x*31)-.57)
            r,g,b = r+pores*.11*upper, g+pores*.075*upper, b+pores*.048*upper
        end
    elseif form.aquatic then
        -- Thin fin rays are lit differently from the carapace.
        local ray=unit(.5+math.sin(x*34+y*111+form.pattern_shift*5)*.49)
        r,g,b = r*(.55+ray*.43),g*(.58+ray*.50),b*(.76+ray*.27)+.05*ray
    elseif y<-.10 then
        local joint=unit(.28+math.sin((y+x*.08)*41)*.37)
        r,g,b=r*(.69+joint*.36),g*(.57+joint*.34),b*(.68+joint*.27)
    end
    local ex = form.aquatic and form.eye_offset or form.head_x+.017
    local ey = form.aquatic and .06+form.slope*(ex-.04)+.02 or form.head_y+.038
    local socket=ellipse(x,y,ex,ey,form.eye*1.65,form.eye*1.31,-.15)
    if socket>0 then
        r,g,b=r*.43,g*.40,b*.37
        if ellipse(x,y,ex,ey,form.eye,form.eye*.77,-.15)>0 then
            r,g,b=1,.89,.53
            if ellipse(x,y,ex+.008,ey-.003,form.eye*.38,form.eye*.60,.05)>0 then r,g,b=.09,.11,.14 end
        end
    end
    return r,g,b
end

function M.rasterize(species, seed, cutout, thumbnail, habitat_light)
    local size = thumbnail and M.THUMBNAIL_SIZE or M.SIZE
    local form = morphology(species, seed)
    local pixels = {}
    for row = 0, size - 1 do
        local y = (row + 0.5) * 2 / size - 1
        for column = 0, size - 1 do
            local x = (column + 0.5) * 2 / size - 1
            local radius = x * x + y * y
            local alpha = byte((1 - radius) * 26)
            local r, g, b = 0, 0, 0
            if alpha > 0 then
                local glow = math.max(0, 1 - radius) * (0.60 + y * 0.24)
                r, g, b = 0.024 + glow * 0.09, 0.055 + glow * 0.22, 0.092 + glow * 0.29
                local shape = form.producer and producer_shape(x, y, form) or consumer_shape(x, y, form)
                if cutout then alpha = byte(shape * 42) end
                if shape > 0 then
                    local bands = math.sin(x * (24 + form.warmth * 14) + y * 13)
                    local flecks = math.sin(x * 83 + y * 42) * math.sin(y * 66 - x * 35)
                    local pattern = bands * (form.aquatic and 0.14 or 0.075) +
                        math.max(0, flecks - 0.42) * 0.16
                    local light = math.min(1.18, 0.33 + shape * 0.74 + y * 0.26 - x * 0.13 + pattern)
                    local edge = math.max(0, 0.12 - shape) * 2.9
                    r = form.r * light + edge * 0.27
                    g = form.g * light + edge * 0.58
                    b = form.b * light + edge * 0.66
                    if not form.producer and not thumbnail then
                        r,g,b = anatomy_light(x,y,form,r,g,b)
                    elseif not form.producer then
                        local ex = form.aquatic and form.eye_offset or form.head_x+.017
                        local ey = form.aquatic and .08+form.slope*(ex-.04) or form.head_y+.038
                        if ellipse(x, y, ex, ey, form.eye, form.eye, 0) > 0 then r,g,b=1,.88,.49 end
                    end
                    if habitat_light and not thumbnail then
                        -- Continue the panorama's direction and colour of light
                        -- through the cutout, without editing its morphology.
                        local facing=unit(.53 + (habitat_light.x-.5)*x*1.72 + y*.45)
                        local luma=1-habitat_light.dim*.43+(facing-.52)*.36
                        local bounce=unit(.30-y*.65)*.20
                        local rim=unit(1-shape*6)*facing*.16
                        r=r*luma+habitat_light.r*bounce+rim*(1-habitat_light.dim*.7)
                        g=g*luma+habitat_light.g*bounce+rim*.78
                        b=b*luma+habitat_light.b*bounce+rim*(.50+habitat_light.dim*.55)
                    end
                end
            end
            local opacity = alpha / 255
            pixels[#pixels + 1] = string.char(byte(r * opacity), byte(g * opacity), byte(b * opacity), alpha)
        end
    end
    return table.concat(pixels)
end

return M
