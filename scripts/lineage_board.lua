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
function M.layout(visible,graph,left,width,bottom,top,selected,focused,fit)
    local inside,child,roots={},{},{}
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
    local components,standalone={},{}
    local function component(root)
        local c={root=root.id,nodes={},leaf=0,depth=0,kind="linked"}
        local function collect(s,d)
            c.nodes[#c.nodes+1]=s
            c.depth=math.max(c.depth,d)
            if #child[s.id]==0 then c.leaf=c.leaf+1 end
            for _,q in ipairs(child[s.id])do collect(q,d+1)end
        end
        collect(root,0)
        return c
    end
    for _,s in ipairs(roots) do
        if #child[s.id]>0 then components[#components+1]=component(s)
        else standalone[#standalone+1]=s end
    end
    if #standalone>0 then
        components[#components+1]={nodes=standalone,kind="standalone",leaf=#standalone,depth=0}
    end
    if #components==0 then return {points={},edges={},components={},orient="up",outside=0,unconfirmed=0,standalone=0,linked=0} end
    local function art_score(item,p)
        local aw,ah=math.max(1,p.w-7),math.max(1,p.h-(p.h>78 and 24 or 16)-3)
        local f=fit and fit(item,aw,ah)
        local vw,vh=f and f.visible_w or math.min(aw,ah*1.65),f and f.visible_h or math.min(ah,aw/1.65)
        if p.w<=26 or p.h<=26 or vw<4 or vh<4 then return -100000+math.min(p.w,p.h) end
        -- Geometric rather than arithmetic average penalizes unreadably
        -- small real silhouettes while preserving every visible species.
        return math.log(math.max(1,vw*vh))+.40*math.log(math.max(1,math.min(vw,vh)))
            +.11*math.log(math.max(1,p.w*p.h))
    end
    local function make_layout(c,r,orient,columns)
        local points,edges={},{}
        local pad=5
        local x0,x1,y0,y1=r.x+pad,r.x+r.w-pad,r.y+pad,r.y+r.h-pad-13
        local W,H=x1-x0,y1-y0
        local score=0
        local function put(s,x,y,pw,ph,depth)
            local p={x=x,y=y,w=pw,h=ph,depth=depth,kind=c.kind,component=c.index}
            points[s.id]=p;score=score+art_score(s,p)
        end
        if c.kind=="linked" then
            local horizontal=orient=="right"
            local lane=(horizontal and H or W)/c.leaf
            local level=(horizontal and W or H)/(c.depth+1)
            local next_lane=0
            local function place(s,depth)
                local first=next_lane
                if #child[s.id]==0 then next_lane=next_lane+1
                else for _,q in ipairs(child[s.id])do place(q,depth+1)end end
                local mid=(first+next_lane)*.5
                local pw=horizontal and level-11 or lane-4
                local ph=horizontal and lane-6 or level-11
                pw=math.min(pw,focused and 218 or 192)
                ph=math.min(ph,focused and 146 or 122)
                put(s,horizontal and x0+(depth+.5)*level or x0+mid*lane,
                    horizontal and y0+mid*lane or y0+(depth+.5)*level,pw,ph,depth)
                for _,q in ipairs(child[s.id])do edges[#edges+1]={parent=s.id,child=q.id,orient=orient}end
            end
            place(inside[c.root],0)
        else
            local rows=math.ceil(#c.nodes/columns)
            local cw,ch=W/columns,H/rows
            for i,s in ipairs(c.nodes)do
                local col,row=(i-1)%columns,math.floor((i-1)/columns)
                put(s,x0+(col+.5)*cw,y1-(row+.5)*ch,math.min(cw-4,focused and 218 or 164),
                    math.min(ch-4,focused and 146 or 110),0)
            end
        end
        return {points=points,edges=edges,score=score,orient=orient}
    end
    local function best_component(c,r)
        local best
        if c.kind=="linked" then
            for _,dir in ipairs({"up","right"})do
                local candidate=make_layout(c,r,dir)
                if not best or candidate.score>best.score then best=candidate end
            end
        else
            for columns=1,#c.nodes do
                local candidate=make_layout(c,r,"up",columns)
                if not best or candidate.score>best.score then best=candidate end
            end
        end
        return best
    end
    for i,c in ipairs(components)do c.index=i end
    -- Pack connected components into independently allocated panels. The
    -- shallow family no longer inherits the deepest family's tiny cells.
    -- Evaluate row and column partitions deterministically; all original
    -- selected/visible IDs and all confirmed in-window edges survive.
    local area={x=left+5,y=bottom+3,w=width-10,h=top-bottom-6}
    local best
    local function partition(groups,transpose,weighted)
        local out={points={},edges={},components={},score=0,orient=nil}
        local outer=transpose and area.w or area.h
        local inner=transpose and area.h or area.w
        local weights,sum={},0
        for ri,row in ipairs(groups)do
            local largest=0
            for _,c in ipairs(row)do largest=math.max(largest,#c.nodes)end
            weights[ri]=weighted and math.sqrt(largest) or 1
            sum=sum+weights[ri]
        end
        local outerpos=0
        for ri,row in ipairs(groups)do
            local extent=outer*weights[ri]/sum
            local total=0;local innerweight={}
            for ci,c in ipairs(row)do
                innerweight[ci]=weighted and (#c.nodes)^.72 or 1
                total=total+innerweight[ci]
            end
            local innerpos=0
            for ci,c in ipairs(row)do
                local span=inner*innerweight[ci]/total
                local r=transpose and {x=area.x+outerpos+2,y=area.y+innerpos+2,w=extent-4,h=span-4}
                    or {x=area.x+innerpos+2,y=area.y+area.h-outerpos-extent+2,w=span-4,h=extent-4}
                local q=best_component(c,r)
                out.score=out.score+q.score
                for id,node in pairs(q.points)do out.points[id]=node end
                for _,e in ipairs(q.edges)do out.edges[#out.edges+1]=e end
                r.root,r.kind,r.active=c.root,c.kind,false
                for _,s in ipairs(c.nodes)do if s.id==selected then r.active=true end end
                out.components[#out.components+1]=r
                if #q.edges>0 then
                    if out.orient==nil then out.orient=q.orient elseif out.orient~=q.orient then out.orient="mixed" end
                end
                innerpos=innerpos+span
            end
            outerpos=outerpos+extent
        end
        out.orient=out.orient or "up"
        if not best or out.score>best.score then best=out end
    end
    local n=#components
    for mask=0,2^(n-1)-1 do
        local rows={{}}
        for i,c in ipairs(components)do
            rows[#rows][#rows[#rows]+1]=c
            if i<n and math.floor(mask/2^(i-1))%2==1 then rows[#rows+1]={} end
        end
        if #rows<=3 or n<=4 then
            for _,transpose in ipairs({false,true})do
                partition(rows,transpose,false);partition(rows,transpose,true)
            end
        end
    end
    local outside,unconfirmed=0,0
    for _,s in ipairs(visible)do
        local p=graph.parents[s.id]
        if p and not inside[p] then outside=outside+1;best.points[s.id].outside=true
        elseif s.parent_species_id and not p then unconfirmed=unconfirmed+1;best.points[s.id].unconfirmed=true end
    end
    best.outside,best.unconfirmed=outside,unconfirmed
    best.standalone,best.linked=#standalone,#visible-#standalone
    return best
end
return M
