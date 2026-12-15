-- Repeat reads of the same episode, with no simulation step between them.
local E=require "scripts.eon"
local V=require "scripts.story_view"
local N=require "scripts.narrator"
local w=E.WorldGen.generate(7600199)
local s={world=w,story_raw=true,rng=E.RNG.for_biosphere(w),season_duration=.65}
V.connect(s,true)
while w.meta.year<19 do
    if not V.advance(s) then V.action(s,"story_skip") end
end
local book=w.chronicle.book
local state,sequence=s.rng:get_state(),book.sequence
local function read()
    V.action(s,"story_open")
    local lines={}
    for _,l in ipairs(s.story_lines) do
        for _,c in ipairs(l.pages) do
            local title,body,tail=N.read(book,c)
            assert(title and body and tail~=body)
            lines[#lines+1]=title.."/"..body.."/"..(tail or "")
            if l.source=="origin" then
                local p=N.scene(book,c)
                assert(p.detail.source=="thermal_optimum" and p.detail.from>p.detail.to)
            end
        end
    end
    V.action(s,"story_list")
    return table.concat(lines,"\n")
end
local baseline=read()
collectgarbage()
local initial=collectgarbage("count")
local start=os.clock()
for i=1,500 do assert(read()==baseline) end
collectgarbage()
assert(state==s.rng:get_state() and w.meta.year==19 and sequence==book.sequence)
print(string.format("500 reads, %.3f CPU s, %.1f KiB after GC, %.1f KiB delta",
    os.clock()-start,collectgarbage("count"),collectgarbage("count")-initial))
