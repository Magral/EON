-- Distant true-depth reading of the second, broad-backed registered
-- grazer portrait. Resting posture only: none of these features is gear,
-- a gesture at work, or an identity assigned to a named individual.
local M={}
function M.draw(p,quad,tri,ink,paint)
    local ochre=paint(ink,1.08)
    local flax={.96,.79,.51}
    local cream={.98,.85,.59}
    local dark={.34,.19,.12}
    local stone={.36,.27,.25}
    local bone={.95,.70,.38}
    local pupil={.138,.102,.087}

    -- Each ring carries real horizontal depth. Facet colors put the upper
    -- sunward surfaces against the same shadows as the rest of the town.
    local shape={{1,0},{.64,1},{-.66,1},{-1,0},{-.66,-1},{.64,-1}}
    local shade={1.04,1.12,.91,.71,.67,.85}
    local function cage(rings,col)
        local before
        for _,q in ipairs(rings) do
            local loop={}
            for i,a in ipairs(shape) do loop[i]=p(q[1]+q[4]*a[1],q[2],q[3]+q[5]*a[2]) end
            if before then
                for i=1,6 do
                    local j=i%6+1
                    quad(before[i],before[j],loop[j],loop[i],paint(col,shade[i]))
                end
            end
            before=loop
        end
        tri(before[1],before[2],before[3],col)
        quad(before[1],before[3],before[4],before[5],col)
        tri(before[1],before[5],before[6],col)
    end
    -- Rounded thighs over two staggered three-toed rear supports.
    for i,b in ipairs({{-.15,-.285},{.215,.281}}) do
        local x,z=b[1],b[2]
        local col=i==1 and paint(ink,.78) or ochre
        cage({{x+.10,.019,z,.245,.144},
              {x-.09,.485,z-.01,.124,.103},{x+.075,.72,z,.203,.151},
              {x-.071,1.28,z*.78,.267,.175}},col)
        for j=-1,1 do
            local w=z+j*.097
            local u=x+.267+(j==0 and .031 or 0)
            tri(p(u-.03,.091,w-.043),p(u+.064,.019,w+.014),p(u-.09,.020,w+.049),stone)
        end
    end
    -- Bulging back rises farther and higher than the head in this form;
    -- its narrow near-horizontal wedge muzzle is not grazer_a's tall neck.
    cage({{-.22,.92,0,.373,.287},{-.33,1.88,-.011,.62,.474},
          {-.35,2.25,-.027,.60,.426},{-.32,2.52,-.035,.49,.263},
          {-.26,2.68,-.042,.206,.167}},ochre)
    cage({{.02,1.05,.109,.195,.21},{.18,1.58,.116,.229,.264},
          {.26,2.19,.047,.259,.303},{.30,2.40,.037,.27,.246}},flax)
    -- Clear ivory lock edges on the near throat, not cloth. Stop before
    -- the wrist so the anatomical gap at each open pad stays visible.
    for j=0,3 do
        local y=1.48+j*.177
        local x=.275+j*.047
        tri(p(x-.20,y+.31,.392),p(x+.14,y+.23,.373),p(x+.053,y,.385),
            paint(cream,.88+(j%2)*.08))
    end

    local A,B,C,D=p(.222,2.03,-.198),p(.837,2.05,-.135),p(.837,2.05,.166),p(.222,2.03,.256)
    local E,F,G,H=p(.163,2.43,-.217),p(.76,2.25,-.157),p(.76,2.25,.182),p(.163,2.43,.272)
    quad(A,B,F,E,paint(ink,.66));quad(B,C,G,F,dark)
    quad(C,D,H,G,ochre);quad(D,A,E,H,paint(ink,.80));quad(E,F,G,H,paint(ink,1.14))
    tri(p(.349,2.412,.285),p(.593,2.349,.237),p(.433,2.213,.259),dark)
    tri(p(.425,2.355,.277),p(.552,2.333,.258),p(.459,2.250,.278),bone)
    tri(p(.448,2.342,.282),p(.518,2.318,.275),p(.460,2.282,.283),pupil)
    tri(p(.465,2.329,.288),p(.502,2.318,.284),p(.470,2.310,.288),cream)
    tri(p(.758,2.136,.174),p(.808,2.159,.176),p(.794,2.114,.176),pupil)
    tri(p(.685,2.022,.177),p(.832,2.029,.168),p(.765,2.048,.173),dark)
    -- Pebble brow, asymmetrically lit ridge and low ear in front of hump.
    cage({{.364,2.34,.051,.23,.217},{.327,2.465,.018,.22,.187},
          {.279,2.515,.025,.146,.114}},bone)
    tri(p(-.11,2.383,.280),p(.321,2.305,.296),p(.247,2.393,.357),ochre)

    -- Both arms end short of the ground, unlike the guide's quadruped.
    -- Near and far elbows bend at different heights, leaving a gap under
    -- the jaw and between each pair of curved opposed tips. No item held.
    for i,q in ipairs({{.33,1.28,-.374,.199},{.22,1.14,.443,.243}}) do
        local x,y,z,d=q[1],q[2],q[3],q[4]
        local col=i==1 and paint(ink,.78) or ochre
        cage({{x+.43,y,z,.155,.14},
              {x-.174,y+.167,z,.183,.131},{x-.36,y+.49,z*.88,.212,.172},
              {x-.314,y+.798,z*.67,.15,.13}},col)
        for j,up in ipairs({-.11,.103}) do
            local h=y+up+(j==2 and .061 or .042)
            local w=z+j*.027
            local r=x+d+.52+(j==1 and .041 or 0)
            local curl=j==2 and -.073 or .049
            tri(p(x+.398,h,w-.10),p(r,h+curl,w-.091),p(r+.023,h+curl*.53,w+.05),stone)
            quad(p(x+.399,h,w-.10),p(r+.023,h+curl*.53,w+.05),p(r-.041,h-.06+curl*.50,w+.073),
                p(x+.38,h-.044,w+.046),paint(stone,1.12))
        end
    end
end
return M
