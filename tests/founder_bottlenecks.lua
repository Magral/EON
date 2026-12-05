-- Targeted G16 diagnosis; no part of the default check or release workflow.
-- Usage: luajit tests/founder_bottlenecks.lua YEARS SEED [SEED...]
local E = require "scripts.eon"
local C = E.Civilization
local years, count = tonumber(arg[1]), #arg - 1
assert(years and years%1==0 and years>=25 and years<=1000, "use a horizon of 25–1000 years")
assert(count>=1 and count<=16, "provide 1–16 distinct seeds")
local reasons={"cognition","population","habitat","site","capacity","time","qualified","founded","extinct"}
local rank={}; for index,why in ipairs(reasons) do rank[why]=index end
rank.extinct=0
local columns={"seed","lineage","role","first_founding","eligible_years","viable_site_years",
    "joint_years","longest_joint_streak","peak_progress_fraction"}
for _,reason in ipairs(reasons) do columns[#columns+1]="years_"..reason end
-- For eligible but site-limited years, assign the farthest reached gate of
-- one eligible descendant. An available site for any eligible descendant
-- means that year isn't reported as site-limited for the lineage.
local gates={"density","habitat","food","disturbance","occupied"}
for _,gate in ipairs(gates) do columns[#columns+1]="site_block_"..gate end
local function site_block(funnel)
    if funnel.free>0 then return 6 end
    if funnel.viable>0 then return 5 end
    if funnel.food>0 then return 4 end
    if funnel.habitat>0 then return 3 end
    if funnel.density>0 then return 2 end
    return 1
end
print(table.concat(columns,"\t"))
local used={}
for i=2,#arg do
    local seed=tonumber(arg[i])
    assert(seed and seed%1==0 and seed>=1 and seed<=2147483646 and not used[seed],"invalid or repeated seed")
    used[seed]=true
    local w=E.WorldGen.generate(seed)
    local rng=E.RNG.for_biosphere(w)
    local data,order={},{}
    for t=1,years do
        E.Biosphere.step(w,rng)
        if w.planetary.outcome and not w.planetary.observing then E.Planetary.observe(w) end
        if t>=25 then
            for _,s in ipairs(w.planet.biosphere.species) do
                if s.role~="producer" then
                    local root=(s.lineage_id or s.id):match("^([^/]+)")
                    if not data[root] then
                        data[root]={role=s.role, counts={}, site_block={}, eligible=0, site=0, joint=0, run=0, longest=0, peak=0}
                        order[#order+1]=root
                    end
                end
            end
            -- Count a lineage once per year: pick the most advanced descendant
            -- on the same path, never combine eligibility and site across two species.
            local year={}
            for _,s in ipairs(w.planet.biosphere.species) do
                if s.role~="producer" then
                    local root=(s.lineage_id or s.id):match("^([^/]+)")
                    local profile,site,why,p,need,funnel=C.founding_diagnostic(w,s.id,true)
                    local a=data[root]
                    a.peak=math.max(a.peak,p/need)
                    local y=year[root] or {why=why}
                    if rank[why]>rank[y.why] then y.why=why end
                    if why~="extinct" and why~="founded" then
                        y.eligible=y.eligible or profile.eligible
                        y.site=y.site or site~=nil
                        y.joint=y.joint or (profile.eligible and site~=nil)
                        if profile.eligible then
                            assert((funnel.free>0)==(site~=nil),"site diagnostics mismatch")
                            y.site_block=math.max(y.site_block or 0,site_block(funnel))
                        end
                    end
                    if why=="founded" and not a.found then a.found=t end
                    year[root]=y
                end
            end
            for root,y in pairs(year) do
                local a=data[root]
                a.counts[y.why]=(a.counts[y.why] or 0)+1
                a.eligible=a.eligible+(y.eligible and 1 or 0)
                a.site=a.site+(y.site and 1 or 0)
                a.joint=a.joint+(y.joint and 1 or 0)
                if y.site_block and y.site_block<=#gates then
                    a.site_block[y.site_block]=(a.site_block[y.site_block] or 0)+1
                end
                a.run=y.joint and a.run+1 or 0
                a.longest=math.max(a.longest,a.run)
            end
        end
    end
    table.sort(order)
    for _,root in ipairs(order) do
        local a=data[root]
        local row={seed,root,a.role,a.found or "",a.eligible,a.site,a.joint,a.longest,string.format("%.3f",a.peak)}
        local total=0
        for _,why in ipairs(reasons) do
            local n=a.counts[why] or 0
            row[#row+1]=n; total=total+n
        end
        assert(total==years-24,"incomplete lineage series: "..root)
        local limited=0
        for i=1,#gates do
            local n=a.site_block[i] or 0
            row[#row+1]=n; limited=limited+n
        end
        assert(limited==a.eligible-a.joint,"incomplete founder-site series: "..root)
        print(table.concat(row,"\t"))
    end
end
