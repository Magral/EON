local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local C=require "scripts.civilization_turn_situations"
local Slots=require "scripts.world_slots"
local UI=require "scripts.civilization_turn_ui"
local Catalog=require "scripts.situation_rule_catalog"
local Map=require "pixel.observations"
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function near(a,b) return math.abs(a-b)<1e-10 end
local cli=not (sys and sys.get_save_file)
if cli then
    local tmp=assert(os.getenv("EON_NEW_SLOT_TEST_DIR"))
    local files={}
    sys={get_save_file=function(_,n) return tmp.."/"..n end,
         save=function(path,w) files[path]=copy(w);return true end,
         load=function(path) return copy(files[path] or {}) end}
end
local function save(slot) return function(w) return Slots.save(slot,w) end end
local function no_write() error("unexpected write") end
local function refuse() return false,"controlled_save_failure" end
local function ok() return true end -- for retained in-memory counterfactual only
local function peeled(w)
    local p=copy(w)
    p.chronicle.world_turn,p.chronicle.normal_situations,p.chronicle.normal_situation_pending=nil,nil,nil
    return p
end
local function plain_step(w)
    local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng)
    w.rng_states.biosphere=rng:get_state()
end
local function normal_history(seed,year)
    local w=E.WorldGen.generate(seed)
    assert(not C.enabled(w) and C.enable(w))
    -- Fixture history uses the real ordinary world to the chosen annual
    -- boundary, with no age, offer or resource injection. The controlled
    -- transaction is exercised via the actual normal Turn API below.
    while w.meta.year<year or w.planet.climate.season_index~=4 do
        plain_step(w)
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
    assert(not w.chronicle.book and not E.Situations.session(w))
    return w
end
local function by_kind(q,kind)
    for _,a in ipairs(q.actions) do if a.kind==kind then return a end end
end
-- Exercise the real footer expression in LuaJIT without creating a Defold
-- surface. The contexts below reuse actually resolved and stored turn states.
local footer
if cli then
    local file=assert(io.open("main/eon.gui_script","r"))
    local source=file:read("*a");file:close()
    local first=assert(source:find("    local declined=TurnUI.inline_decline(self)",1,true))
    local last=assert(source:find("    gui.set_pivot(footer,",first,true))
    footer=assert(loadstring("return function(self,g,TurnUI,add_text,COLORS)\n"
        ..source:sub(first,last-1).."return footer end"))()
end
local function footer_text(s)
    return footer(s,{margin=0},UI,function(_,_,_,text) return text end,{})
end
local function decline_presentation(w,held,acted)
    local s={world=w,view="map",turn_clock=true}
    local stamp=E.Save.boundary_stamp(w)
    local acknowledgement=assert(UI.inline_decline(s))
    if footer then
        local unavailable="СОХРАНЕНИЕ НЕДОСТУПНО"
        local recovered="МИР ВОССТАНОВЛЕН ИЗ РЕЗЕРВНОЙ КОПИИ"
        assert(footer_text(s)==acknowledgement)
        s.world=copy(w);s.world.meta.recovered_from_backup=true
        assert(footer_text(s)==acknowledgement.."  ·  "..recovered)
        s.save_blocked=true
        assert(not UI.inline_decline(s) and footer_text(s):find(unavailable.."  ·  "..recovered,1,true))
        s.world.meta.recovered_from_backup=nil
        assert(footer_text(s):find(unavailable,1,true) and not footer_text(s):find(recovered,1,true))
        s.save_blocked=nil;s.world=held
        assert(not UI.inline_decline(s) and not footer_text(s):find(acknowledgement,1,true))
        s.world=acted
        assert(not UI.inline_decline(s) and not footer_text(s):find(acknowledgement,1,true))
    end
    s.world=copy(w);s.world.chronicle.normal_situations.last.year=w.meta.year+1
    assert(not UI.inline_decline(s))
    s.world=w;s.view="history";assert(not UI.inline_decline(s))
    s.view="map";s.turn_unsaved=true;assert(not UI.inline_decline(s));s.turn_unsaved=nil
    assert(E.Save.boundary_stamp(w)==stamp and UI.label(s)=="СЛЕДУЮЩЕЕ СОБЫТИЕ")
end
local function quote_presentation(w,q,expected)
    local g={width=1200,height=600}
    local prior_vmath=vmath
    if not vmath then vmath={vector4=function() return {} end} end
    local function draw(world,slot,page,quoted,width)
        quoted=quoted or q
        local out,preview={},0
        local state={world=world,world_index=1,buttons={},legacy_first=page}
        state.legacy_modal={world=world,slot=slot,mode="community",quote=quoted}
        local function line(_,_,_,value) out[#out+1]=value end
        local ui={colors={},box=function() return {} end,text=line,wrap=function(_,_,_,_,value)
            out[#out+1]=value
        end,button=function(s,_,_,_,_,_,action)
            s.buttons[#s.buttons+1]={action=action}
        end,place_preview=function(host,quoted)
            assert(host==state and quoted==state.legacy_modal.quote)
            preview=preview+1
            return true
        end}
        require("scripts.legacy_turn_panel").draw(state,width and {width=width,height=480} or g,quoted,ui)
        local actions={}
        for _,button in ipairs(state.buttons) do actions[button.action]=true end
        return preview,table.concat(out,"\n"),actions
    end
    local stamp=assert(E.Save.boundary_stamp(w))
    local p1,first,buttons1=draw(w,1,1)
    local p2,second,buttons2=draw(w,1,4)
    assert(p1==1 and p2==1 and buttons1.legacy_pick_1 and not buttons1.legacy_pick_4
        and buttons2.legacy_pick_4 and buttons2.legacy_pick_5 and not buttons2.legacy_pick_1)
    local cost=expected.kind=="aid" and "Сосед отдаст 0,1548 ед. пищи" or "Цена: 0,77 ед. материалов"
    assert((first..second):find(cost,1,true))
    local hint=assert(expected.default_hint)
    assert(first:find(hint,1,true) and second:find(hint,1,true))
    assert(first:find("ВАРИАНТ ОБЩИНЫ",1,true) and not second:find("ВАРИАНТ ОБЩИНЫ",1,true))
    local _,small=draw(w,1,4,q,640)
    assert(small:find(hint,1,true))
    local stale=copy(q);stale.id=q.id.."/stale"
    local _,stale_view=draw(w,1,4,stale)
    assert(not stale_view:find("Вариант общины:",1,true))
    local changed=copy(q);changed.actions[1],changed.actions[2]=changed.actions[2],changed.actions[1]
    local _,changed_view=draw(w,1,4,changed)
    assert(not changed_view:find("Вариант общины:",1,true))
    local mismatch=copy(w);mismatch.planet.map.regions[q.region].id=q.region+1
    assert(draw(mismatch,1,1)==0 and draw(w,2,1)==0)
    vmath=prior_vmath
    assert(E.Save.boundary_stamp(w)==stamp)
end
local function outcomes(w,slot,expected)
    assert(T.start(w).phase=="seeking" and select(2,T.advance(w,1))=="detached_turn_requires_save")
    local unchanged=copy(w)
    assert(select(2,T.advance_detached(w,refuse))=="normal_situation_save_failed" and equal(w,unchanged))
    local candidate,status=T.advance_detached(w,save(slot))
    assert(candidate and equal(w,unchanged) and equal(peeled(candidate),peeled(w)))
    assert(status.phase=="choice" and status.choice_kind=="community" and status.steps==0)
    local q=assert(T.community_quote(candidate))
    assert(q.year==expected.year and q.region==expected.region and q.actor==expected.actor and #q.actions==5)
    assert(q.can_decline and q.can_delegate and q.model==C.MODEL and status.choice_id==q.id)
    assert(not candidate.chronicle.book and not E.Situations.session(candidate))
    local restored=assert(Slots.load(slot))
    assert(equal(restored,candidate) and equal(q,T.community_quote(restored)))
    assert(T.advance_detached(restored,no_write)==restored)
    quote_presentation(restored,q,expected)
    local offered=copy(restored)
    local read=T.community_quote(restored);read.actions[1].cost=-1000
    assert(equal(T.community_quote(restored),q))
    assert(select(2,T.resolve_community(restored,q.id,"fake",no_write))=="invalid_normal_situation_action")
    local stale=copy(restored);stale.planet.map.regions[1].pollution=stale.planet.map.regions[1].pollution+.01
    assert(select(2,T.resolve_community(stale,q.id,"delegate",no_write))=="stale_normal_situation")
    assert(select(2,T.resolve_community(restored,q.id,"delegate",refuse))=="normal_situation_save_failed")
    assert(equal(restored,offered) and equal(restored,assert(Slots.load(slot))))

    local decline,d=T.resolve_community(copy(restored),q.id,"decline",ok)
    assert(decline and d.phase=="community_result" and d.steps==1 and d.receipt.command=="decline")
    assert(d.receipt.status=="declined" and not d.receipt.event and decline.meta.year==expected.year)
    local ordinary=peeled(w)
    plain_step(ordinary)
    assert(equal(ordinary,peeled(decline))) -- resources, journals, clocks and RNG all identical

    local delegate,acted=T.resolve_community(copy(restored),q.id,"delegate",ok)
    assert(delegate and acted.phase=="community_result" and acted.receipt.command=="delegate")
    assert(acted.receipt.status=="acted" and acted.receipt.event.action==expected.default_kind
        and acted.receipt.event.action==q.actions[1].kind and acted.receipt.event.other_region==q.actions[1].region)
    assert(near(acted.receipt.event.cost,q.actions[1].cost))
    if q.actions[1].count then
        assert(acted.receipt.event.moved==q.actions[1].count and not acted.receipt.event.delivered)
    else
        assert(near(acted.receipt.event.delivered,q.actions[1].benefit) and not acted.receipt.event.moved)
    end
    -- Delegation is a genuine explicit selection, even when it happens to
    -- produce the same aid the ordinary economy would have delivered.
    assert(acted.receipt.event and d.receipt.event==nil)
    local distinct=assert(by_kind(q,"resettle"))
    local relocated,rel=T.resolve_community(copy(restored),q.id,distinct.key,ok)
    assert(relocated and rel.receipt.event.action=="resettle" and rel.receipt.event.other_region==distinct.region)
    assert(not equal(peeled(relocated).civilization,ordinary.civilization))

    local selected=assert(by_kind(q,expected.kind))
    local applied,result=T.resolve_community(restored,q.id,selected.key,save(slot))
    assert(applied and result.phase=="community_result" and result.steps==1 and result.receipt.command==selected.key)
    local receipt=result.receipt.event
    assert(receipt.action==expected.kind and receipt.region==q.region and receipt.other_region==expected.to)
    assert(near(receipt.cost,expected.cost) and receipt.year==expected.year)
    assert(receipt.before.hunger and receipt.after.hunger) -- no miraculous recovery
    assert(receipt.moved==expected.moved)
    if expected.food then
        assert(near(receipt.delivered,expected.food) and near(receipt.after.food-receipt.before.food,receipt.delivered))
        local count=0
        for _,r in ipairs(applied.civilization.politics.trade_routes) do
            if r.year==expected.year and r.from==receipt.other and r.to==receipt.actor and r.food>0 then
                assert(near(r.food,receipt.delivered));count=count+1
                local actual=Catalog.trade_postings(r)
                assert(#actual==1 and actual[1].resource=="food"
                    and actual[1].actors[1].id==receipt.other and actual[1].actors[2].id==receipt.actor
                    and near(actual[1].amount,receipt.delivered))
            end
        end
        assert(count==1)
    end
    assert(not T.community_quote(applied) and not applied.chronicle.book and not E.Situations.session(applied))
    assert(select(2,T.resolve_community(applied,q.id,selected.key,no_write))=="normal_situation_turn_not_waiting")
    decline_presentation(decline,restored,applied)
    local reloaded=assert(Slots.load(slot))
    assert(equal(applied,reloaded) and equal(T.status(reloaded).receipt,result.receipt))
    return q,receipt
end

-- No choice and no candidate side effects outside the fresh opt-in.
local fresh=E.WorldGen.generate(99257)
assert(C.enable(fresh) and T.start(fresh).phase=="seeking")
local vanilla=peeled(fresh)
for i=1,4 do
    local next_world,phase=T.advance_detached(fresh,ok)
    assert(next_world and phase.steps==1 and phase.phase=="seeking")
    plain_step(vanilla)
    assert(equal(vanilla,peeled(next_world)))
    fresh=next_world
end
local old=E.WorldGen.generate(1);old.chronicle.book={active=true,chapters={},choices={},sequence=0}
assert(not C.enabled(old) and select(2,C.enable(old))=="normal_situation_fresh_required")
assert(select(2,T.advance(old,1))=="legacy_story_active")
assert(select(2,C.enable(vanilla))=="normal_situation_fresh_required")
local unsupported=copy(fresh);unsupported.chronicle.normal_situations.version=99
local untouched=copy(unsupported)
assert(select(2,T.start(unsupported))=="normal_situation_unsupported_model")
assert(select(2,T.advance(unsupported,1))=="normal_situation_unsupported_model" and equal(unsupported,untouched))

-- Fresh seed through the actual marked Turn callback, not just a state
-- imported at the interesting year. Earlier Creator prompts use the same
-- explicit observation choice used by the ordinary UI.
local full=E.WorldGen.generate(1047290);assert(C.enable(full))
local status=assert(T.start(full))
while full.meta.year<126 or full.planet.climate.season_index~=4 do
    if status.phase=="seeking" then full,status=T.advance_detached(full,ok);assert(full,status)
    elseif status.phase=="choice" then
        assert(status.choice_kind=="creator")
        assert(E.Creator.choose(full,status.choice_id,"observe"));E.Chronicle.collect(full)
        status=assert(T.start(full))
    else
        assert(status.phase=="chapter" or status.phase=="quiet")
        status=assert(T.start(full))
    end
end
assert(equal(peeled(full),peeled(normal_history(1047290,126))))
local a,moved=outcomes(full,2,{year=127,region=93,actor="settlement_1",kind="resettle",
    to=77,cost=.77,moved=21,default_kind="receive",default_hint="Вариант общины: Перейти к соседям · СЕКТОР 109"})
local b,delivered=outcomes(normal_history(16619,230),3,{year=231,region=35,actor="settlement_2",kind="aid",
    to=19,cost=.1548413261668,food=.1548413261668,default_kind="aid",
    default_hint="Вариант общины: Принять помощь · СЕКТОР 19"})
assert(a.id~=b.id and moved.action~=delivered.action)

-- A third genuine normal world proves exact route isolation, not a blanket
-- freeze of society trade. Its same-year ordinary separate shipment remains.
local fork=normal_history(3874973,283)
local ready,offer=C.step(fork,ok)
assert(ready and offer.phase=="choice" and offer.year==284 and offer.region==97)
local route=assert(by_kind(offer,"aid"))
local native=assert(C.resolve(copy(ready),offer.id,"decline",ok))
local with_aid,decision=C.resolve(ready,offer.id,route.key,ok)
assert(with_aid and decision.receipt.event.action=="aid" and near(decision.receipt.event.delivered,.35))
local function supply(w,from,to)
    local count,food=0,0
    for _,e in ipairs(w.civilization.politics.trade_routes) do
        if e.year==284 and e.from==from and e.to==to and e.food>0 then count,food=count+1,food+e.food end
    end
    return count,food
end
local same_count,same_food=supply(native,"settlement_8","settlement_6")
local current_count,current_food=supply(with_aid,"settlement_8","settlement_6")
assert(same_count==1 and current_count==1 and same_food==current_food and near(same_food,.32078735881063))
local selected_count,selected_food=supply(with_aid,route.from,route.target)
assert(selected_count==1 and near(selected_food,.35))
print(("EON NORMAL SITUATION TRANSACTION PASS: y%d r%d %s %d; y%d r%d %s %.9f; explicit decline = vanilla, quote presentation and inline footer guards, rollback, persistence, no Book"):
    format(a.year,a.region,moved.action,moved.moved,b.year,b.region,delivered.action,delivered.delivered))

-- In a normal generated world an explicit exchange is the sole new
-- contact on this border. A later support quote needs that exact posting.
local direct=assert(Slots.new_standard(69651375,true,true))
local stopped
for _=1,170 do
    local r=assert(T.start(direct))
    while r.phase=="seeking" do direct,r=T.advance_detached(direct,ok);assert(direct,r) end
    if r.phase=="choice" and r.choice_kind=="creator" then
        assert(E.Creator.choose(direct,r.choice_id,"observe"));E.Chronicle.collect(direct)
    elseif r.phase=="choice" and r.choice_kind=="community" then
        local v=assert(T.community_quote(direct))
        if v.year==514 and v.region==51 then stopped=v;break end
        direct=assert(T.resolve_community(direct,v.id,v.can_decline and "decline" or "delegate",ok))
    end
    assert(direct.meta.year<=514)
end
assert(stopped)
local swap=assert(by_kind(stopped,"exchange"))
assert(swap.region==52 and swap.from=="settlement_19" and stopped.actor=="settlement_4")
local function side(w)
    for _,q in ipairs(T.strategic_offers(w,51)) do
        if q.family=="partnership" and q.destination==52 then return q end
    end
end
local declined=assert(T.resolve_community(copy(direct),stopped.id,"decline",ok))
assert(not side(declined))
local selected,report=T.resolve_community(direct,stopped.id,swap.key,save(3))
assert(selected and report.receipt.event.delivered==swap.benefit)
selected=assert(Slots.load(3))
local matched,source
for _,route in ipairs(selected.civilization.politics.trade_routes) do
    if route.year==514 and route.from==swap.from and route.to==stopped.actor and route.food>0 then
        assert(not matched);matched,source=Catalog.trade_postings(route),route
    end
end
assert(matched and #matched==2 and near(matched[1].amount,.27054859573397)
    and matched[1].resource=="food" and matched[1].actors[1].region_id==52 and matched[1].actors[2].region_id==51
    and near(matched[2].amount,.10) and matched[2].resource=="materials"
    and matched[2].actors[1].region_id==51 and matched[2].actors[2].region_id==52)
assert(near(matched[1].before.source,1.52054859573397) and near(matched[1].after.source,1.25)
    and near(matched[1].before.recipient,0) and near(matched[1].after.recipient,swap.benefit)
    and near(matched[2].before.source-matched[2].after.source,swap.payment)
    and near(matched[2].after.recipient-matched[2].before.recipient,swap.payment))
local _,tracks=Map.live(selected)
local food,materials=0,0
for _,t in ipairs(tracks) do
    if t.source==swap.from and t.recipient==stopped.actor and t.resource=="food" then food=food+1 end
    if t.source==stopped.actor and t.recipient==swap.from and t.resource=="materials" then materials=materials+1 end
end
assert(food==1 and materials==1)
local support=assert(side(selected))
assert(support.available and support.route.year==514 and near(support.route.amount,swap.benefit))
assert(#T.passage_offers(selected,51)==0)
local old=copy(source);old.postings=nil
assert(#Catalog.trade_postings(old)==0) -- never infer an old payment from summary totals
local via=assert(by_kind(stopped,"detour"))
local alternative=assert(T.resolve_community(direct,stopped.id,via.key,ok))
local confirmed_detour
for _,route in ipairs(alternative.civilization.politics.trade_routes) do
    if route.year==514 and route.from==via.from and route.to==stopped.actor and near(route.food,via.benefit) then
        assert(not route.postings)
        confirmed_detour=true
    end
end
assert(confirmed_detour and not side(alternative))
print("EON DIRECT CHOICE POSTINGS",69651375,514,52,51,matched[1].amount,matched[2].amount,
    "actual opposing deliveries, exact follow-up quote, no rerun, no detour or legacy promotion")
return true
