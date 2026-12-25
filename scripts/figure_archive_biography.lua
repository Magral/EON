-- Compact reading of documented family relations. No named work is inferred
-- from kinship, shared town, generation, or a concurrent public event.
local Kin=require "scripts.figure_kin_story"
local Reader=require "scripts.figures_reader"
local M={}
function M.fit(v,year,home,room,height)
    local p,l=v.person,v.line
    local confirmed,parent_of=Kin.links(l,year)
    local options={}
    if confirmed(v.person_index)==p then
        options[1]=Reader.story(v)
        local parent=parent_of(v.person_index)
        local child=v.child and parent_of(v.child)==v.person_index and confirmed(v.child)
        local q=parent and confirmed(parent)
        local a=q and ("Родитель: "..q.name..".")
        local b=child and ("Ребёнок: "..child.name..", "..child.birth_year.."-й год.")
        if a and b then options[#options+1]=a.." "..b end
        if b then options[#options+1]=b end
        if a then options[#options+1]=a end
        if p.birth_year then
            options[#options+1]="Рождение в роду: "..p.birth_year.."-й год."
        else
            options[#options+1]="Первая запись: "..p.first_seen.."-й год."
        end
    else
        options[1]="Связи этой записи не подтверждены."
    end
    for _,body in ipairs(options) do
        for _,scale in ipairs{.53,.50} do
            local h=height(body,scale)
            if h<=room then
                local result={body=body,height=h,scale=scale}
                if home then
                    local context="ЖИЗНЬ ПОСЕЛЕНИЯ: "..home
                    local ch=height(context,.50)
                    if h+4+ch<=room then
                        result.context,result.context_height=context,ch
                    end
                end
                return result
            end
        end
    end
end
return M
