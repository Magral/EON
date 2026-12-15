-- stdout is the review artifact. No sample chapter strings.
local E=require "scripts.eon"
local N=require "scripts.narrator"
local V=require "scripts.story_view"
local function fields(row)
    local list={}
    for k,v in pairs(row) do
        if type(v)~="table" then
            list[#list+1]=k.."="..(type(v)=="number" and string.format("%.6g",v) or tostring(v))
        end
    end
    table.sort(list)
    return table.concat(list," ")
end
local function raw(c)
    if c.raw then
        local f=c.observation
        local entries={fields(c.raw)}
        if c.raw.region_ids then entries[#entries+1]="regions="..table.concat(c.raw.region_ids,",") end
        for _,actor in ipairs(f.participants or {}) do
            local profile=actor.species
            if profile then
                entries[#entries+1]="profile={"..fields(profile).." "..fields(profile.habitats).."}"
            end
        end
        if f.before then entries[#entries+1]="before={"..fields(f.before).."}" end
        if f.snapshot then
            entries[#entries+1]="from="..f.where.." biome="..f.biome.." "..fields(f.acts[1])
            for _,e in ipairs(f.nearby or {}) do entries[#entries+1]="{"..fields(e).."}" end
        end
        return table.concat(entries," ")
    end
    return fields(c).." biome="..c.land.biome.." species="..(c.species and c.species.id or "-")..
        " before={"..fields(c.before).."} after={"..fields(c.after).."}"
end
local shapes={}
local function replay(seed,year,target,first,last,unpictured)
    local w=E.WorldGen.generate(seed)
    local s={world=w,story_raw=true,rng=E.RNG.for_biosphere(w),season_duration=.65}
    V.connect(s,true)
    while w.meta.year<year do
        if not V.advance(s) then V.action(s,"story_skip") end
        w.rng_states.biosphere=s.rng:get_state()
    end
    local rng=s.rng:get_state()
    V.action(s,"story_open")
    local book=w.chronicle.book
    for _,chapter in ipairs(book.chapters) do
        local title,body=N.read(book,chapter)
        assert(#title>0 and #body>0 and type(N.card(chapter))=="string",chapter.action)
    end
    for i,line in ipairs(s.story_lines) do
        if not line.species and (line.source or line.region)==target then
            print(("## %s · год %s · ветка %s\n"):format(seed,year,i))
            print("Исходные записи EON | Текст и кадр Defold\n---|---")
            for j=first,last do
                local c=assert(line.pages[j])
                local plan
                local title,body,tail=N.read(book,c,function(_,_,p) plan=p end)
                assert(title and body and plan and plan.trace)
                local prose=body..(tail and " "..tail or "")
                assert(not (title..prose):find("[%d%%]") and not prose:find("сектор"))
                local data="`"..raw(c).."`"
                data=data.."<br>План `"..fields(plan.trace).."`"
                if c.portrait then
                    assert(V.species(w,c.portrait)==prose)
                    local masked=prose
                    for _,noun in ipairs{"сине-зелёные маты","вершинных хищников","странники-охотники","всеядные падальщики"} do
                        masked=masked:gsub(noun:gsub("%-","%%-"),"…")
                    end
                    local shape=plan.pattern or plan.mode
                    assert(not shapes[shape] and not shapes[masked])
                    shapes[shape],shapes[masked]=true,true
                end
                local used={}
                for _,key in ipairs{"memory","previous","via","repeated","counterpart","craft_prior"} do
                    local p=key=="craft_prior" and plan.craft and plan.craft.prior or plan[key]
                    if p and p.id and not used[p.id] then
                        used[p.id]=true
                        for _,q in ipairs(book.chapters) do
                            if q.id==p.id then data=data.."<br>"..key.." `"..raw(q).."`" end
                        end
                    end
                end
                -- Never link a frame from another page after editorial reordering.
                local frame=unpictured and unpictured[j] and "Новый кадр ещё не снят" or
                    ("![Кадр]("..seed.."-"..j..".png)")
                print(data.." | **"..c.year.." · "..title.."**<br>"..body..(tail and "<br><br>"..tail or "").."<br>"..
                    frame.."<br>"..plan.mode.." · "..(plan.connection or "—"))
            end
            assert(w.meta.year==year and s.rng:get_state()==rng)
            if target~="origin" then print() end
            return
        end
    end
    error("missing branch "..target)
end
print("# Проверка глав по записям EON\n\nАвтоматическая выгрузка tests/narrator_evidence.lua. Числа округлены до шести значащих цифр.\n")
replay(3874973,194,101,1,4,{true,true,true})
replay(87867631,255,59,1,3)
replay(213751889,5,"diet",2,2)
replay(213856618,3,"biome",1,1)
replay(210086374,143,40,1,2,{true})
replay(213961347,8,"trait",1,1)
replay(7600193,7,"field",1,1)
replay(7600193,7,"field",8,8)
replay(32800187,7,"field",6,7)
replay(7600199,19,"origin",1,1)
