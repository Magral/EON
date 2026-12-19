-- Cold and warm-water descendants share the same illustrated kit. This is
-- visual interpretation of a real niche; it never changes the ecology.
local M={}
function M.plan(o,t,profile,rand)
    local cold=profile=="cold_filter"
    local heat=math.max(0,math.min(1,o.temperature))
    local spread=math.max(0,math.min(1,(t.efficiency or .7)*.7+heat*.3))
    local layers={}
    local function add(sprite,x,y,w,h,ang,shade)
        layers[#layers+1]={sprite="filter_morph_"..sprite,x=x,y=y,w=w,h=h,angle=ang or 0,shade=shade or 1,pivot="center"}
    end
    local flutter=(rand()-.5)*8
    add("ribbon",cold and -.29 or -.315,-.12,cold and .35 or .29,.25,-13+flutter,.75)
    if not cold then
        add("ribbon",-.29,.17,.35,.20,18-flutter,.85)
        add("fin",-.08,.21,.31,.50,-11,.80)
    else
        add("fin",-.10,.17,.27,.39,-14+flutter,.79)
    end
    add("body",cold and -.015 or -.048,.015,cold and .65 or .59,cold and .65 or .51,1+flutter*.4,1)
    if cold then
        add("comb",.279,.009,.37,.73+spread*.14,-3+flutter,.97)
        add("fin",-.055,-.15,.22,.35,17,.92)
    else
        add("fan",.232,.177,.30,.57+spread*.10,13+flutter,1)
        add("fan",.261,-.171,.33,.52+spread*.12,-20-flutter,.94)
        add("fin",-.14,-.17,.23,.39,23,.88)
    end
    add("sense",cold and .174 or .139,.144,.082,.135,3,.99)
    return {ratio=cold and (2.37+heat*.20) or (2.82+heat*.34),kind="filter_swimmer",parts=layers}
end
return M
