-- Two ordinary worlds, real line registers, no commissioned jobs.
-- Source-only layout constraints: conservative 18px GUI-font metrics;
-- no claim that this is a rendered Defold frame.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local R=require "scripts.figures_reader"
local B=require "scripts.figure_biography"
local P=require "scripts.figure_archive_biography"
local Art=require "hybrid.figure_portrait"
local function yes()return true end
local function readworld(seed,year)
    local w=assert(W.new_standard(seed,true,true))
    while w.meta.year<year do
        local r=assert(T.start(w))
        while r.phase=="seeking" do w,r=T.advance_detached(w,yes);assert(w,r) end
        if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
        elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",yes)) end
    end
    return w
end
-- Overestimate wrap cost at 18px; actual Defold screen queries
-- resource.get_text_metrics with the selected font before drawing.
local function metrics(width)
    return function(s,scale)
        local limit=math.floor(width/(scale*1.3));local count,line=1,0
        for word in s:gmatch("%S+") do
            local glyph=0
            for _ in word:gmatch("[^\128-\191]")do glyph=glyph+1 end
            local n=glyph*12
            if n>limit then return math.huge end
            if line+n+6>limit then count,line=count+1,0 end
            line=line+n+(line==0 and 0 or 6)
        end
        return math.ceil(count*23*scale*1.3)
    end
end
for _,seed in ipairs{3874973,1047290}do
    local w=readworld(seed,182);local stamp=E.Save.boundary_stamp(w)
    local count=0;local self={world=w,world_index=1}
    for li,l in ipairs(R.lines(w))do
        for i,p in ipairs(l.people)do
            local v=R.select(w,li,i)
            local note,place,context,missing=B.read(self,v,true)
            assert(missing and not place and note and #R.life_labels(v,w.meta.year)>0)
            for _,width in ipairs{960,1200}do
                local detail=math.min(1100,width-2*math.max(14,.018*width))*.5
                local body=Art.reconstructed_body(l,p)
                local frond=body=="plant_mobile_frond" or body=="fern_branch_walker"
                local split=(frond or body=="burrow_upright" or body=="grazer_upright" or body=="grazer_hump") and detail>=438
                local info=split and detail*(frond and .448 or .51)-18 or detail-35
                local top=split and 143+math.max(#R.life_labels(v,w.meta.year),1)*15 or 250
                local height=metrics(info)
                local room=312-top-height("ЛИЧНЫЕ ДЕЛА НЕ ЗАПИСАНЫ",.43)-8
                local q=assert(P.fit(v,w.meta.year,context and note or nil,room,height),"family card missing at "..seed.."/"..li.."/"..i.."/"..width)
                assert(q.height<=room and not q.body:find("делах этого жителя",1,true))
                if q.context then assert(q.height+4+q.context_height<=room and q.context:find("ЖИЗНЬ ПОСЕЛЕНИЯ:",1,true)==1) end
                count=count+1
            end
        end
    end
    assert(E.Save.boundary_stamp(w)==stamp and count>0)
    print("FAMILY ARCHIVE SOURCE",seed,w.meta.year,count,stamp)
end
