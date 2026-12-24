-- Only stored, matching split records may connect species. Mutation counts
-- are not ancestry levels. This module owns layout, not species or simulation.
local M={}
local function order(a,b)
    local ay,by=a.origin_year or 0,b.origin_year or 0
    return ay<by or ay==by and a.id<b.id
end
-- Mutations extend a stored lineage by numeric suffixes; they do not
-- create a new species ID. A later numeric suffix must not sever the
-- original split or become a new node in the graph.
local function mutated_from(current,origin)
    if type(current)~="string" or type(origin)~="string" or origin=="" then return false end
    if current==origin then return true end
    if current:sub(1,#origin+1)~=origin.."/" then return false end
    local suffix=current:sub(#origin+1)
    return (suffix:gsub("/%d+",""))==""
end
function M.graph(biosphere)
    local by_id,duplicate,events,ambiguous,event_ids={},{},{},{},{}
    for _,s in ipairs(biosphere.species or {}) do
        if by_id[s.id] then duplicate[s.id]=true end
        by_id[s.id]=s
    end
    for _,e in ipairs(biosphere.speciation_log or {}) do
        if type(e)=="table" and type(e.child_species_id)=="string" then
            if events[e.child_species_id] then ambiguous[e.child_species_id]=true end
            events[e.child_species_id]=e
            if type(e.id)=="number" then event_ids[e.id]=(event_ids[e.id] or 0)+1 end
        end
    end
    local parents,records={},{}
    for _,s in ipairs(biosphere.species or {}) do
        local p=by_id[s.parent_species_id]
        local e=events[s.id]
        local lineage=p and (p.lineage_id or p.id)
        if p and p~=s and not duplicate[s.id] and not duplicate[p.id] and not ambiguous[s.id]
            and e and type(e.id)=="number" and event_ids[e.id]==1 and e.id>=1 and e.id%1==0
            and type(e.year)=="number" and e.year==s.origin_year and e.year>=(p.origin_year or 0)
            and e.parent_species_id==p.id and mutated_from(lineage,e.parent_lineage_id)
            and s.parent_lineage_id==e.parent_lineage_id
            and e.child_lineage_id==e.parent_lineage_id.."/S"..e.id
            and mutated_from(s.lineage_id,e.child_lineage_id) then
            parents[s.id]=p.id
            records[s.id]=e
        end
    end
    local function root(id)
        -- Every admitted edge removes one split component; later mutation suffixes are numeric only.
        while parents[id] do id=parents[id] end
        return id
    end
    return {by_id=by_id,parents=parents,records=records,root=root}
end

-- Fit full silhouettes, not the nominal parent rectangle. Some real
-- multipart morphologies have angled fronds or offset limbs that extend
-- beyond that rectangle; use the same local pivots/rotation as mount().
function M.fit_art(ratio,plan,w,h)
    if type(ratio)~="number" or ratio<=0 then return end
    local x0,y0,x1,y1=-ratio*.5,-.5,ratio*.5,.5
    if plan and type(plan.parts)=="table" and #plan.parts>0 then
        x0,y0,x1,y1=math.huge,math.huge,-math.huge,-math.huge
        local animal=plan.kind=="burrow_compact" or plan.kind=="burrow_broad"
        local swimmer=plan.kind=="filter_swimmer"
        local base=not swimmer and -(animal and .50 or plan.kind=="mineral_colony" and .43 or .30) or 0
        for _,p in ipairs(plan.parts) do
            local pw,ph=p.w*ratio,p.h
            local px,py=p.x*ratio,p.y+base
            local bottom=p.pivot=="center" and -ph*.5 or p.sprite=="morph_crown" and 0 or -ph*.5
            local left=(p.pivot=="center" or p.sprite=="morph_crown") and -pw*.5 or 0
            local angle=math.rad(p.angle or 0)
            local ca,sa=math.cos(angle),math.sin(angle)
            for _,x in ipairs({left,left+pw}) do
                for _,y in ipairs({bottom,bottom+ph}) do
                    local u=p.mirror and -x or x
                    local xx,yy=px+u*ca-y*sa,py+u*sa+y*ca
                    x0,y0,x1,y1=math.min(x0,xx),math.min(y0,yy),math.max(x1,xx),math.max(y1,yy)
                end
            end
        end
    end
    local scale=math.min(w/math.max(.001,x1-x0),h/math.max(.001,y1-y0),w/ratio*1.35,h*1.35)
    return {dx=-(x0+x1)*scale*.5,dy=-(y0+y1)*scale*.5,
        width=ratio*scale,height=scale,visible_w=(x1-x0)*scale,visible_h=(y1-y0)*scale}
end

function M.art_fit(self,item,w,h,ui)
    local _,ratio,_,_,plan=ui.fauna.shape(item,self.world.meta.seed)
    return M.fit_art(ratio,plan,w,h)
end
function M.portrait(self,item,x,y,w,h,extinct,ui,fit)
    fit=fit or M.art_fit(self,item,w,h,ui)
    if fit then
        return ui.portrait(self,item,x+fit.dx,y+fit.dy,fit.height/.92,nil,nil,
            {portrait=true,max_width=fit.width+.00001,alpha=extinct and .55 or 1,shade=extinct and .75 or 1})
    end
    return ui.portrait(self,item,x,y,h/.92,nil,nil,{portrait=true,max_width=w})
end
function M.light(self,x,y,w,h,color,active,ui)
    -- Low, translucent role-coloured halo under the true silhouette. No
    -- opaque coin rim forcing unlike organisms into identical medallions.
    ui.pie(self,x,y,w*.95,h*.67,vmath.vector4(color.x,color.y,color.z,active and .17 or .08))
    ui.pie(self,x,y,w*.73,h*.47,vmath.vector4(color.x,color.y,color.z,active and .12 or .05))
    if active then
        for _,sx in ipairs({-1,1}) do
            for _,sy in ipairs({-1,1}) do
                local u,v=x+sx*w*.5,y+sy*h*.5
                ui.box(self,u-sx*6,v,12,1.7,ui.colors.selected)
                ui.box(self,u,v-sy*5,1.7,10,ui.colors.selected)
            end
        end
    end
end

-- Keep all admitted visible nodes. Separate trees without connecting them
-- to an invented universal ancestor. Detached or unconfirmed links remain
-- selectable, and are explicitly counted as outside/unknown.
function M.layout(visible,graph,left,width,bottom,top,selected,focused)
    local points,edges,inside,child,roots,standalone={},{},{},{},{},{}
    local min_x,max_x=left+8,left+width-8
    for _,s in ipairs(visible) do inside[s.id]=s;child[s.id]={} end
    for _,s in ipairs(visible) do
        local parent=graph.parents[s.id]
        if parent and inside[parent] then child[parent][#child[parent]+1]=s
        else roots[#roots+1]=s end
    end
    local function root_order(a,b)
        local ar,br=graph.root(a.id),graph.root(b.id)
        if ar~=br then return ar<br end
        return order(a,b)
    end
    table.sort(roots,root_order)
    for _,c in pairs(child) do table.sort(c,order) end
    local groups={}
    for _,s in ipairs(roots) do
        if #child[s.id]>0 then groups[#groups+1]=s else standalone[#standalone+1]=s end
    end
    local max_depth,leaf_count=0,0
    local function measure(s,depth)
        max_depth=math.max(max_depth,depth)
        if #child[s.id]==0 then return 1 end
        local n=0
        for _,c in ipairs(child[s.id]) do n=n+measure(c,depth+1) end
        return n
    end
    for _,s in ipairs(groups) do leaf_count=leaf_count+measure(s,0) end
    local isolated_h=0
    if #standalone>0 and #groups>0 then isolated_h=math.min(82,top-bottom) end
    local graph_bottom=bottom+isolated_h+(isolated_h>0 and 5 or 0)
    local graph_h=top-graph_bottom
    local block_y=isolated_h>0 and bottom+isolated_h or nil
    local orient="up"
    local g_w=max_x-min_x
    if #groups>0 then
        local v_w=g_w/math.max(1,leaf_count)
        local v_h=graph_h/math.max(1,max_depth+1)
        local h_w=g_w/math.max(1,max_depth+1)
        local h_h=graph_h/math.max(1,leaf_count)
        local function score(w,h) return math.min(w-8,(h-20)*1.6)*math.min(h-20,(w-8)/1.6) end
        if focused and #visible<=2 or max_depth>=2 and score(h_w,h_h)>score(v_w,v_h)*1.12 then orient="right" end
        local horizontal=orient=="right"
        local lane=(horizontal and graph_h or g_w)/math.max(1,leaf_count)
        local level=(horizontal and g_w or graph_h)/math.max(1,max_depth+1)
        local next_lane=0
        local function place(s,depth)
            local first=next_lane
            if #child[s.id]==0 then next_lane=next_lane+1
            else for _,c in ipairs(child[s.id]) do place(c,depth+1) end end
            local mid=(first+next_lane)*.5
            local active=s.id==selected
            local pw=horizontal and level-16 or lane-7
            local ph=horizontal and lane-8 or level-14
            -- The sparse family applies a visibly generous portrait fit.
            pw=math.min(pw,focused and 218 or 130)
            ph=math.min(ph,focused and 132 or 69)
            local point={x=horizontal and min_x+(depth+.5)*level or min_x+mid*lane,
                y=horizontal and graph_bottom+mid*lane or graph_bottom+(depth+.5)*level,
                w=pw,h=ph,depth=depth,kind="linked"}
            points[s.id]=point
            for _,c in ipairs(child[s.id]) do edges[#edges+1]={parent=s.id,child=c.id} end
        end
        for _,s in ipairs(groups) do place(s,0) end
    end
    if #standalone>0 then
        local isolated_top=block_y or top
        local area_h=isolated_top-bottom-(block_y and 12 or 4)
        local columns
        if block_y then columns=#standalone
        else columns=math.min(#standalone,math.max(1,math.ceil(#standalone/2))) end
        if not block_y and #standalone<=4 then columns=#standalone end
        local rows=math.ceil(#standalone/columns)
        local cell_w,cell_h=g_w/columns,area_h/rows
        for i,s in ipairs(standalone) do
            local col,row=(i-1)%columns,math.floor((i-1)/columns)
            local x=min_x+(col+.5)*cell_w
            local y=bottom+(row+.5)*cell_h
            points[s.id]={x=x,y=y,w=math.min(cell_w-7,focused and 218 or 128),
                h=math.min(cell_h-6,focused and 132 or 94),kind="standalone"}
        end
    end
    local outside,unconfirmed=0,0
    for _,s in ipairs(visible) do
        local p=graph.parents[s.id]
        if p and not inside[p] then outside=outside+1;points[s.id].outside=true
        elseif s.parent_species_id and not p then unconfirmed=unconfirmed+1;points[s.id].unconfirmed=true end
    end
    return {points=points,edges=edges,orient=orient,split_y=block_y,
        outside=outside,unconfirmed=unconfirmed,standalone=#standalone,linked=#visible-#standalone}
end
return M
