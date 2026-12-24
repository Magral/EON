-- Real ordinary turns. The object illustrates shared technical possibilities, not a local employment record.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local P=require'hybrid.figure_portrait';local S=require'scripts.figure_epoch_style';local G=require'scripts.figure_epoch_gallery'
local function yes()return true end
local function step(w)local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end return w end
local function dup(v)if type(v)~='table' then return v end;local o={};for k,x in pairs(v)do o[k]=dup(x) end;return o end
local saved;sys={save=function(_,x)saved=dup(x);return true end,load=function()return dup(saved)end}
local function vec(x,y,z,w)return{x=x,y=y,z=z,w=w}end
vmath={vector3=vec,vector4=vec};local plates
gui={new_box_node=function(pt,size)return{pt=pt,size=size} end,set_texture=function(n,t)n.tex=t end,
 play_flipbook=function(n,k)n.file=k;plates[k]=n end,set=function(n,k,v)n[k]=v end}
gui.get_screen_position=function(n)return n.pt end;gui.set_position=function(n,p)n.pt=p end
for _,k in ipairs{'set_color','set_scale','set_size_mode','set_size','set_material','set_clipping_mode','set_clipping_visible','set_parent'}do gui[k]=function()end end
local city='citizen_grazer_upright_city';local metal='citizen_grazer_upright_metal'
local function check(w,case)
 local l=w.civilization.figures.lines[case[7]];local y=w.meta.year;local id,year,fi,me=case[3],case[2],case[4],case[5]
 local count,hist,cols,dead,young=0,0,0,0,0;local stamp=E.Save.boundary_stamp(w);local first
 for _,p in ipairs(l.people) do
  local known=S.resolve(w,l,p,{year=year,id=id})
  if p.adult_year and p.adult_year<year and p.first_seen<year and (not p.death_year or p.death_year>year) and (not p.sample_end_year or p.sample_end_year>year) then
   assert(known and known.source==id and known.pasture_source==fi and known.frame_source==me and P.civic_image(l,p,known)==city)
   for _,k in ipairs{'pasture_source','frame_source','material_source'} do local bad=dup(known);bad[k]=nil;assert(not P.civic_image(l,p,bad)) end
   first=first or p;count=count+1
   local r=G.rows({world=w,world_index=1},{line=l,person=p})
   if #r>=2 and P.civic_image(l,p,r[#r].outfit)==city then
    hist=hist+1
    if hist==1 then
     assert(p.portrait.k==case[12] and p.name==case[13] and r[1].year==case[14])
     for _,width in ipairs{960,1200} do
      plates={};local sh={nodes={}};local ui={colors={},text=function()end,box=function()end,wrap=function()end,button=function()end}
      ui.portrait=function(line,a,x,y,d,e,fit) return P.draw(line,a,x,y,d,e,fit,e.year) end
      G.draw(sh,{line=l,person=p},{width=width,height=540,margin=15},r,ui)
      assert(plates[metal] and plates[city] and plates[metal].tex=='figure_grazer_tall_metal' and plates[city].tex=='figure_grazer_tall_metal')
      assert(plates.grazer_upright and plates.grazer_upright.family_ink)
     end
     print('ORIGIN CITY',w.meta.seed,l.name,p.name,p.portrait.k,r[1].year,year,fi,me,id)
    end
   end
  else
   assert(not known or P.civic_image(l,p,known)~=city)
   if p.death_year and p.death_year<=year then dead=dead+1 elseif p.first_seen<=year and p.adult_year and p.adult_year>=year then young=young+1 end
  end
 end
 local e;for _,z in ipairs(w.chronicle.entries)do if z.id==fi then e=z end end
 assert(e);local old=e.detail;e.detail='Чужая практика'
 assert(not S.resolve(w,l,first,{year=year,id=id}));e.detail=old
 for _,c in ipairs((w.civilization.figures.colonies or {}).lines or {})do if c.society_id==l.society_id then
  for i,q in ipairs(c.people)do local r=S.colony_history(w,l,c,q,i)
   for _,v in ipairs(r)do if v.image==city then
    assert(v.portrait_key==q.portrait.k and v.person_id==q.id and v.outfit.frame_source==me and v.outfit.pasture_source==fi
      and q.adult_year<v.year and (not q.death_year or q.death_year>v.year) and (not q.sample_end_year or q.sample_end_year>v.year))
    assert(P.colony_likeness(w,l,c,q,i).body=='grazer_upright');cols=cols+1
    if cols==1 then assert(q.portrait.k==case[15] and q.name==case[16]);print('LOCAL CITY',w.meta.seed,c.name,q.name,q.portrait.k,v.year,v.outfit.source) end
   end end
  end
 end end
 print("COUNTS",w.meta.seed,count,hist,cols,dead,young)
 assert(count==case[6] and hist==case[8] and cols==case[9] and dead==case[10] and young==case[11] and E.Save.boundary_stamp(w)==stamp)
 print('CITY CHECK',w.meta.seed,y,count,hist,cols,dead,young);return cols
end
local cols=0;for _,case in ipairs{{3874973,290,399,249,322,26,3,1,23,69,5,1105378949,"Севир",284,868209249,"Ульош"},{1047290,191,164,103,127,22,1,1,18,40,8,2007352918,"Тарор",189,1723414959,"Севун"}}do
 local w=assert(W.new_standard(case[1],true,true));while w.meta.year<case[2] do w=step(w) end
 cols=cols+check(w,case);assert(E.Save.save(w,'grazer_city'));local again=assert(E.Save.load('grazer_city'))
 assert(E.Save.boundary_stamp(w)==E.Save.boundary_stamp(again));check(again,case)
end
assert(cols>0);print('UPRIGHT GRAZER CITY PASS')
