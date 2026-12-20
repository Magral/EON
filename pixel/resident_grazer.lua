-- Static true-depth terrain reconstruction; the only caller owns provenance,
-- dry footing and the screen budget. Coordinates are relative to that bed.
local M={}
function M.draw(p,quad,tri,ink,paint)
    local umber=paint(ink,.55)
    local copper=paint(ink,1.08)
    local gold={.94,.61,.32}
    local down={.93,.77,.53}
    local toes={.35,.27,.25}
    local ink_eye={.19,.12,.08}
    local function cell(a0,a1,w0,w1,y0,y1,b0,b1,k0,k1,c)
        local A,B,C,D=p(a0,y0,w0),p(a1,y0,w0),p(a1,y0,w1),p(a0,y0,w1)
        local E,F,G,H=p(b0,y1,k0),p(b1,y1,k0),p(b1,y1,k1),p(b0,y1,k1)
        quad(E,F,G,H,paint(c,1.12));quad(A,B,F,E,paint(c,.61))
        quad(B,C,G,F,paint(c,.77));quad(C,D,H,G,c);quad(D,A,E,H,paint(c,.85))
    end
    -- Staggered digitigrade hind supports; each of the dark toe pads
    -- contacts the same loaded bed, instead of using a hovering silhouette.
    for i,w in ipairs({-.24,.26}) do
        local x=i==1 and -.14 or .24
        local c=i==1 and umber or ink
        cell(x-.11,x+.17,w-.105,w+.105,.015,.42,x-.22,x-.026,w-.08,w+.09,c)
        cell(x-.22,x-.024,w-.08,w+.09,.42,.71,x-.085,x+.18,w-.13,w+.13,c)
        cell(x-.085,x+.18,w-.13,w+.13,.71,1.13,-.39,.12,w-.16,w+.15,paint(c,1.10))
        for j=-1,1 do
            local s=w+j*.086
            local l=.23+(j==0 and .044 or 0)
            cell(x+.05,x+l,s-.04,s+.04,.018,.105,x+.03,x+l-.026,s-.038,s+.038,toes)
        end
    end
    -- Low back fans and flared hips anchor a tall body; the cream throat is
    -- a grazer-specific natural plane, not a garment or a human chest.
    cell(-.54,.21,-.31,.31,.83,1.30,-.45,.24,-.26,.26,ink)
    cell(-.45,.25,-.26,.26,1.29,1.80,-.31,.34,-.33,.33,copper)
    for _,w in ipairs({-.26,.30}) do
        tri(p(-.52,1.35,w),p(-.20,1.46,w+.024),p(-.71,.89,w),paint(ink,.76))
        tri(p(-.43,1.21,w),p(-.15,1.36,w+.033),p(-.51,.85,w+.024),gold)
    end
    cell(-.31,.34,-.32,.32,1.76,2.11,-.16,.27,-.17,.17,ink)
    cell(-.16,.27,-.17,.17,2.08,2.43,-.048,.34,-.18,.18,copper)
    quad(p(.19,1.28,-.183),p(.19,1.28,.201),p(.308,1.90,.210),p(.308,1.90,-.193),down)
    quad(p(.308,1.90,-.193),p(.308,1.90,.210),p(.34,2.38,.150),p(.34,2.38,-.150),down)

    -- Elbows bend forward into two native grasping palms. Three separate
    -- capped pads on the near palm make the hand outline rather than a hoof.
    cell(.10,.34,-.47,-.28,1.14,1.67,-.23,-.032,-.39,-.23,umber)
    cell(.20,.58,-.50,-.33,1.15,1.32,.11,.44,-.46,-.31,copper)
    cell(-.034,.23,.33,.51,1.23,1.67,-.28,.040,.29,.45,copper)
    cell(.099,.67,.40,.55,1.25,1.46,.12,.58,.35,.51,gold)
    cell(.53,.73,.407,.54,1.36,1.50,.52,.71,.402,.53,ink)
    for i,q in ipairs({{1.20,.78,.96},{1.37,.81,.99},{1.53,.73,.91}}) do
        local y,x,a=q[1],q[2],q[3]
        local w=.468+(i-2)*.048
        quad(p(.60,1.40,w-.023),p(x,y+.045,w-.03),p(a,y+.057,w-.021),p(a-.009,y-.028,w-.01),copper)
        -- Upper finger ridge and two closed faces give the little pads depth.
        cell(a-.13,a,w-.052,w+.034,y-.042,y+.056,a-.13,a-.04,w-.046,w+.024,paint(toes,1.20))
    end
    -- Flat muzzle, shallow reared crown, and native side-set eye. The three
    -- stepped facets are small scale plates, not an item worn by a settler.
    cell(.031,.60,-.218,.218,2.34,2.62,-.016,.45,-.188,.188,copper)
    cell(.47,.80,-.154,.154,2.33,2.52,.40,.69,-.172,.172,gold)
    quad(p(.774,2.38,-.135),p(.774,2.38,.135),p(.795,2.40,.13),p(.795,2.40,-.13),paint(toes,.84))
    for _,q in ipairs({{-.15,.077,2.67},{.025,.22,2.74},{.17,.37,2.70}}) do
        cell(q[1],q[2],-.174,.174,2.57,q[3],q[1]-.073,q[2]-.03,-.082,.092,gold)
    end
    for _,w in ipairs({-.222,.222}) do
        tri(p(.37,2.535,w),p(.53,2.500,w),p(.436,2.433,w),ink_eye)
        tri(p(.401,2.51,w*1.03),p(.460,2.499,w*1.03),p(.433,2.474,w*1.03),{1.0,.73,.39})
    end
end
return M
