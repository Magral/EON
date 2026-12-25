-- Portraits authenticate the same two members already mentioned in the
-- chapter. Reuse their saved adult likeness; no gown, school, or activity.
local Line=require "scripts.chronicle_school_line"
local Art=require "hybrid.figure_portrait"
local M={}
local function key(p)
    local k=p and p.portrait and p.portrait.k
    if p and p.portrait and p.portrait.v==1 and type(k)=="number"
        and k%1==0 and k>=0 and k<2147483647 then return k end
end
function M.read(w,e)
    local witness=Line.read(w,e)
    if not witness then return end
    local line=w.civilization.figures.lines[witness.line_index]
    local a,b=line.people[witness.ancestor_index],line.people[witness.descendant_index]
    local ka,kb=key(a),key(b)
    if not (a.id==witness.ancestor and b.id==witness.descendant and a~=b and ka and kb and ka~=kb) then return end
    local old,new=Art.describe(line,a),Art.describe(line,b)
    if not (old and new and old.body and new.body and not old.plan and not new.plan) then return end
    -- A different integer can still paint essentially the same face. Use
    -- this pairing only if its visible pigment or pose can distinguish it.
    if old.flip==new.flip and old.ink==new.ink and old.file==new.file
        and math.abs(old.ratio-new.ratio)<.12 then return end
    return {line=line,wide=math.max(old.ratio,new.ratio)>1.65,
        {person=a,body=old.body,year=witness.school.year},{person=b,body=new.body,year=e.year}}
end

function M.draw(s,x,y,w,h,o,u)
    local pair=M.read(s.world,o.school_line_entry)
    if not pair then return false end
    local C=u.colors
    local top,floor=y+h*.5,y-h*.5
    local cell=(w-26)*.5
    local paint=u.portrait or Art.draw
    u.box(s,x,y,w,h,C.panel_alt)
    u.box(s,x,top-5,w-12,2,C.accent)
    u.text(s,x,top-20,"ДВА ЧЛЕНА РОДА",.57,C.accent)
    local heights,span,centres,labels
    if pair.wide then
        heights,span=91,w*.61
        centres={top-82,top-181}
        for i,k in ipairs(pair) do
            local cy=centres[i]
            u.box(s,x,cy,w-16,heights,C.panel)
            local p=paint(pair.line,k.person,x-w*.167,cy,heights,nil,{w=span-12,h=heights-7})
            if p then s.nodes[#s.nodes+1]=p end
            u.text(s,x+w*.30,cy+18,i==1 and "ГОД ШКОЛЫ" or "ГОД УНИВЕРСИТЕТА",.40,C.muted)
            u.text(s,x+w*.30,cy,k.person.name,.61,i==1 and C.text or C.selected)
            u.text(s,x+w*.30,cy-19,tostring(k.year),.50,C.accent)
        end
    else
        local cy=top-126
        for i,k in ipairs(pair) do
            local cx=x+(i==1 and -1 or 1)*(cell+8)*.5
            u.box(s,cx,cy,cell,160,C.panel)
            local p=paint(pair.line,k.person,cx,cy+4,156,nil,{w=cell-8,h=151})
            if p then s.nodes[#s.nodes+1]=p end
            u.text(s,cx,top-38,i==1 and "ГОД ШКОЛЫ" or "ГОД УНИВЕРСИТЕТА",.43,C.muted)
            u.text(s,cx,top-217,("%s · %d"):format(k.person.name,k.year),.56,i==1 and C.text or C.selected)
        end
    end
    u.text(s,x,floor+49,"РЕКОНСТРУКЦИЯ ОБЛИКА · НЕ СЦЕНА ИЗ ШКОЛЫ",.42,C.muted)
    u.text(s,x,floor+29,o.place,.46,C.text)
    if o.note then u.text(s,x,floor+13,o.note,.44,C.muted) end
    return true
end
return M
