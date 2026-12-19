local UI=require "scripts.figure_epoch_gallery"
local Epoch=require "scripts.figure_epoch_style"
local history=Epoch.history
local w={meta={year=147},planet={climate={season_index=1}},chronicle={sequence=100}}
local other={id="p2",name="То же имя",portrait={k=4}}
local person={id="p1",name="То же имя",portrait={k=1}}
local l={id="lineage.c1",name="Нелель"}
local v={person=person,line=l}
local s={world=w,world_index=1,figure_person=1}
local function row(year,id,kit,label)
    return {year=year,event_id=id,when={year=year,id=id},
        outfit={year=year,form=4,kit=kit,style=label}}
end
local earliest=row(128,82,1,"Ранние орудия")
local later=row(147,100,2,"Земледелие и разведение")
local third=row(147,101,3,"Металлургия")
local ordered={earliest}
local calls=0
Epoch.history=function(world,line,p)
    assert(world==w and line==l)
    calls=calls+1
    return p==person and ordered or {}
end
local function reset_rows(rows) ordered=rows;w.chronicle.sequence=w.chronicle.sequence+1 end
assert(#UI.rows(s,v)==0 and not UI.action(s,v,"figure_epoch_gallery_open"))
assert(calls==1,"read/cache repeats dataset")
reset_rows({later,earliest})
assert(not UI.action(s,v,"figure_epoch_gallery_open"))
reset_rows({earliest,row(139,94,1,"Поздняя запись того же облика")})
assert(not UI.action(s,v,"figure_epoch_gallery_open"))
reset_rows({earliest,later})
s.figure_origin={id=5};assert(not UI.action(s,v,"figure_epoch_gallery_open"));s.figure_origin=nil
assert(UI.action(s,v,"figure_epoch_gallery_open"))
assert(not UI.active(s,{person=other,line=l}) and not UI.action(s,v,"figure_member_2"))
s.world_index=2;assert(not UI.active(s,v));s.world_index=1
local function draw(g,rows)
    local pictures,years,buttons={}, {},0
    local h={world=w,nodes={}}
    local ui={colors={},box=function(_,x,y,width,height)
        assert(x-width*.5>0 and x+width*.5<g.width and y-height*.5>93 and y+height*.5<g.height)
    end,text=function(_,x,y,label)
        if label:find("ГОД ",1,true)==1 then years[#years+1]={x,label} end
        assert(x>0 and x<g.width and y>90)
    end,wrap=function(_,x,y,width)
        assert(x-width*.5>0 and x+width*.5<g.width and y>90)
    end,button=function(_,x,y,width,height,label,action)
        assert(action=="figure_epoch_gallery_back" and label=="К ПЕРСОНАЖУ" and height>=34)
        buttons=buttons+1
    end,portrait=function(line,p,x,y,d,outfit)
        assert(line==l and p==person and d>180)
        assert(not pictures[#pictures] or x-pictures[#pictures].x>=d+15)
        pictures[#pictures+1]={x=x,outfit=outfit}
        return {}
    end}
    UI.draw(h,v,g,rows,ui)
    assert(#pictures==#rows and #years==#rows and #h.nodes==#rows and buttons==1)
    for i,r in ipairs(rows) do assert(pictures[i].outfit==r.outfit and years[i][2]=="ГОД "..r.year) end
end
draw({width=960,height=540,margin=30},UI.active(s,v))
draw({width=1200,height=540,margin=30},UI.active(s,v))
reset_rows({earliest,later,third})
draw({width=960,height=540,margin=30},UI.active(s,v))
draw({width=1200,height=540,margin=30},UI.active(s,v))
assert(UI.action(s,v,"figure_epoch_gallery_back") and s.figure_person==1 and w.meta.year==147
    and w.planet.climate.season_index==1)
assert(not UI.active(s,v) and s.figure_epoch_gallery==nil)
Epoch.history=history
print("EON FIGURE EPOCH GALLERY PASS 16:9 / 20:9, two & three rows, true order, stale identity and return")
