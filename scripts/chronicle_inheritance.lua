-- Civic knowledge can survive without a survivor or a continuous dynasty.
-- Use the archived founding, the recorded collapse and the explicit link;
-- neither the current map nor a repeated species/name can stand in for them.
local Origin=require "scripts.society_origin"
local Places=require "scripts.figure_settlement_story"
local Art=require "scripts.chronicle_art"
local M={}
local function ordinal(n) return type(n)=="number" and n>=1 and n<math.huge and n%1==0 end
local function known(n) return type(n)=="number" and n>0 and n<math.huge end
local function id(s) return type(s)=="string" and s~="" end
local function single(t,match)
    local found
    for _,x in ipairs(t) do
        if type(x)=="table" and match(x) then
            if found then return end
            found=x
        end
    end
    return found
end
local function row(w,e)
    return type(e)=="table" and ordinal(e.id) and ordinal(e.year) and e.year<=w.meta.year
        and id(e.society_id) and single(w.chronicle.entries,function(x) return x.id==e.id end)==e
end
local function society(w,k)
    return id(k) and single(w.civilization.societies,function(x) return x.id==k end)
end
local function event(w,kind,source,soc)
    local x=single(w.chronicle.entries,function(e)
        return e.kind==kind and e.source==source and e.society_id==soc
    end)
    if row(w,x) then return x end
end
local function founding(w,a)
    local e=event(w,"founding","civilization",a.id)
    local r=Origin.read(e)
    if r and e.year==a.origin_year and r.species_id==a.species_id then return e,r end
end
local function old_place(w,e,old)
    local h=old and old.heritage
    if not (old and old.extinct==true and type(h)=="table" and e and e.year==h.year
        and e.region_id==0 and known(h.knowledge) and type(h.sites)=="table" and ordinal(e.related_id)
        and e.kind=="collapse_record" and e.source=="lifecycle" and e.society_id==old.id) then return end
    local native=single(w.chronicle.lifecycle_events,function(x)
        return x.kind=="collapse_record" and x.civilization_id==old.id
    end)
    local loss=event(w,"collapse","civilization",old.id)
    local f=founding(w,old)
    if not (native and native.year==e.year and native.detail==e.detail and loss and loss.id==e.related_id
        and loss.year==e.year and loss.id<e.id and loss.region_id==0
        and f and f.id<loss.id and f.year<loss.year) then return end
    local seen={}
    for _,r in ipairs(h.sites) do
        if not ordinal(r) or seen[r] then return end
        seen[r]=true
    end
    if seen[f.region_id] then return f,loss,seen end
end
local function verified(w,e)
    if not (row(w,e) and e.kind=="revival" and e.source=="civilization" and ordinal(e.region_id)
        and id(e.predecessor_id) and e.predecessor_id~=e.society_id and ordinal(e.related_id)) then return end
    local old,new=society(w,e.predecessor_id),society(w,e.society_id)
    if not (old and new and id(old.species_id) and new.species_id==old.species_id
        and old.successor_id==new.id and new.predecessor_id==old.id and new.origin_year==e.year
        and event(w,"revival","civilization",new.id)==e) then return end
    local saved=event(w,"collapse_record","lifecycle",old.id)
    if not (saved and saved.id==e.related_id and e.year>=saved.year+15 and saved.id<e.id) then return end
    local old_home,_,sites=old_place(w,saved,old)
    local start=founding(w,new)
    if not (old_home and start and saved.id<start.id and start.id<e.id
        and start.year==e.year and start.region_id==e.region_id) then return end
    -- Existing founding rule copies a positive part of heritage knowledge.
    -- Do not use the successor's later current stock as the size of that transfer.
    local same=sites[e.region_id]
    local branch=same and "На месте одного из опустевших посёлков основали новый."
        or "Новая община того же вида обосновалась в другом месте."
    local inheritance=same and "Общине того же вида досталась часть прежних знаний."
        or "Она не начала с нуля: ей досталась часть прежних знаний."
    local body=("В %d-м прежнее общество распалось. %s %s"):format(saved.year,branch,inheritance)
    return {entry=e,old=old_home,new=start,link=saved,body=body,
        title="Знания пережили поселение"}
end
function M.read(w,e)
    if not (type(e)=="table" and (e.kind=="revival" or e.kind=="collapse_record")
        and w and w.meta and ordinal(w.meta.year) and w.chronicle and type(w.chronicle.entries)=="table"
        and type(w.chronicle.lifecycle_events)=="table" and w.civilization and type(w.civilization.societies)=="table"
        and row(w,e)) then return end
    if e.kind=="revival" then return verified(w,e) end
    local dead=society(w,e.society_id)
    if event(w,"collapse_record","lifecycle",e.society_id)~=e then return end
    local old,down=old_place(w,e,dead)
    if not old then return end
    local child=dead.successor_id and event(w,"revival","civilization",dead.successor_id)
    child=child and verified(w,child)
    local body=#dead.heritage.sites==1
        and "Посёлок опустел. В летописи остались его следы и сведения о том, что здесь знали."
        or "Поселения общества опустели. В летописи остались их следы и сведения о том, что здесь знали."
    return {entry=e,old=old,loss=down,next=child and child.link==e and child.entry or nil,
        title="Что осталось после распада",body=body}
end
function M.draw(self,d,x,y,w,h,ui)
    local old=Places.place(self.world,d.old.region_id,"МЕСТО ПРЕЖНЕГО ОБЩЕСТВА")
    local new=d.new and Places.place(self.world,d.new.region_id,"МЕСТО НОВОГО ОБЩЕСТВА")
    if not (old and Art.habitat_region(self.world,old.region)
        and (not d.new or new and Art.habitat_region(self.world,new.region))) then return end
    local c=ui.colors
    local frame={box=ui.box,text=ui.text,colors=c,panorama=true,civic=true,local_climate=true}
    ui.box(self,x,y,w,h,c.panel_alt)
    -- Show one full-width view. The old chapter gives the other place
    -- its own scene; near-identical generated panoramas need not compete.
    local different=new and new.region.id~=old.region.id
    local target=new or old
    local label=new and not different and "ОБА ОБЩЕСТВА · ОДНО МЕСТО" or target.role
    ui.text(self,x,y+h*.5-13,label,.54,c.accent)
    Art.habitat(self,target.region,x,y+(different and 9 or 5),w-10,h-(different and 78 or 64),frame,false)
    ui.text(self,x,y-h*.5+(different and 43 or 28),("%s · РЕГИОН %d"):format(target.label,target.region.id),.46,c.text)
    if different then
        ui.text(self,x,y-h*.5+27,"ПРЕЖНЕЕ МЕСТО · РЕГИОН "..old.region.id,.45,c.accent)
    end
    ui.text(self,x,y-h*.5+12,"ТЕКУЩАЯ СРЕДА · НЕ СНИМОК ПРОШЛОГО",.41,c.muted)
    return true
end
return M
