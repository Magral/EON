-- Real-world integration. No synthetic road, age or ancestry is inserted.
local E=require "scripts.eon"
local N=require "scripts.narrator"
local V=require "scripts.story_view"
local seeds={3874973}
local found=false
for _,seed in ipairs(seeds) do
    local w=E.WorldGen.generate(seed)
    local s={world=w,rng=E.RNG.for_biosphere(w),season_duration=.65}
    V.connect(s,true)
    while w.meta.year<195 do
        if not V.advance(s) then V.action(s,"story_skip") end
        local book=w.chronicle.book
        for i=math.max(1,#book.chapters-5),#book.chapters do
            local c=book.chapters[i]
            if c and (c.action=="open_passage" or c.action=="close_passage" or c.action=="shortfall" or c.action=="recovery") then
                local scene=N.scene(book,c)
                local m=scene.craft
                if m and m.kind=="return" then
                    local t,b=N.read(book,c)
                    assert(m.prior.motif.id==scene.fact.motif.id and m.prior.motif.site==scene.fact.motif.site)
                    assert(m.prior.year<c.year and m.prior.motif.state~=scene.fact.motif.state)
                    print(seed,c.year,c.region,c.actor,c.other,m.prior.year,m.prior.motif.state,c.action)
                    assert(b:find("Семнадцать лет спустя",1,true))
                    print(t..": "..b)
                    found=true
                    break
                end
            end
        end
        if found then break end
    end
    if found then break end
end
assert(found,"no confirmed change of a recurring detail in real-world fixtures")
