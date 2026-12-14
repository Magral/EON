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
    if c.raw then return fields(c.raw) end
    return fields(c).." biome="..c.land.biome.." species="..(c.species and c.species.id or "-")..
        " before={"..fields(c.before).."} after={"..fields(c.after).."}"
end
local function replay(seed,year,target,first,last)
    local w=E.WorldGen.generate(seed)
    local s={world=w,rng=E.RNG.for_biosphere(w),season_duration=.65}
    V.connect(s,true)
    while w.meta.year<year do
        if not V.advance(s) then V.action(s,"story_skip") end
        w.rng_states.biosphere=s.rng:get_state()
    end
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
                local plan=N.scene(book,c)
                local title,body,tail=N.read(book,c)
                local prose=body..(tail and " "..tail or "")
                assert(not (title..prose):find("[%d%%]") and not prose:find("сектор"))
                local data="`"..raw(c).."`"
                local used={}
                for _,key in ipairs{"memory","previous","via","repeated"} do
                    local p=plan[key]
                    if p and p.id and not used[p.id] then
                        used[p.id]=true
                        for _,q in ipairs(book.chapters) do
                            if q.id==p.id then data=data.."<br>"..key.." `"..raw(q).."`" end
                        end
                    end
                end
                print(data.." | **"..c.year.." · "..title.."**<br>"..prose.."<br>!"..
                    "[Кадр]("..seed.."-"..j..".png)<br>"..plan.mode.." · "..(plan.connection or "—"))
            end
            if target~="trait" then print() end
            return
        end
    end
    error("missing branch "..target)
end
print("# Проверка глав по записям EON\n\nАвтоматическая выгрузка tests/narrator_evidence.lua. Числа округлены до шести значащих цифр.\n")
replay(3874973,194,101,1,4)
replay(87867631,255,59,1,3)
replay(213751889,5,"diet",2,2)
replay(213856618,3,"biome",1,1)
replay(210086374,143,40,1,2)
replay(213961347,8,"trait",1,1)
