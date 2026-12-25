"""Instrument only a disposable copy of the exact candidate (never production)."""
import sys,hashlib,struct,subprocess
from pathlib import Path
src=Path(sys.argv[1]).resolve(); here=Path(__file__).resolve().parent
assert src.name=="eon-linux-two-proof-src" and not (src/".git").exists()
assert sys.argv[2:] in ([],["--continuous-ground-proof"])
continuous_ground_proof=sys.argv[2:]==["--continuous-ground-proof"]
# The actual bundled source is a transparent pupil-tested shell, not a
# substitute PNG. Verify its exact bytes and the three projected sample masks.
shell_png=src/"hybrid/civic_art/aquatic_shell_canopy.png"
shell_bytes=shell_png.read_bytes()
assert hashlib.sha256(shell_bytes).hexdigest()=="3be1e09bb750424ab1be482fe9266da6c2fd6ae1b4ba4f70462ff3c13c9c8ae7"
assert struct.unpack(">II",shell_bytes[16:24])==(512,249) and shell_bytes[25]==6
alpha=subprocess.check_output(["convert",str(shell_png),"-alpha","extract","-depth","8","gray:-"],timeout=12)
assert len(alpha)==512*249 and hashlib.sha256(alpha).hexdigest()=="a53c4e664814021c30892013a3b412e6f2118faebbade93b6fdd58f5e4309dc7"
# Sample both opaque feet and the clear central aperture, away from antialiased edges.
def alpha_area(rect):
    x0,y0,x1,y1=rect
    return [alpha[y*512+x] for y in range(round(249*y0),round(249*y1)) for x in range(round(512*x0),round(512*x1))]
assert min(alpha_area((.15,.80,.24,.87)))>245 and min(alpha_area((.76,.80,.84,.87)))>245
assert max(alpha_area((.39,.80,.61,.90)))<8
print("PROOF SHELL SOURCE 512x249 3be1e09b a53c4e66 two opaque feet and open passage")
gui=src/"main/eon.gui_script"
text=gui.read_text()
def repl(s,old,new):
    assert s.count(old)==1, "anchor changed: "+old[:60]
    return s.replace(old,new)
a="    local node = gui.new_text_node(vmath.vector3(x, y, 0), tostring(value or \"\"))"
text=repl(text,a,a+"\n    if self.proof_texts then self.proof_texts[#self.proof_texts+1]=node end")
a="            if gui.pick_node(button.node, action.x, action.y) then"
text=repl(text,a,a+'\n                self.proof_last=nil; print("PROOF HIT "..button.action)')
a="\nfunction init(self)\n"
text=repl(text,a,"\n"+(here/"observe.lua").read_text()+a+'''
    if sys.get_config_int("eon.qa_make_save",0)==1 then
        self.proof_prepare=true
        assert(sys.get_engine_info().is_debug)
        local ok,err=pcall(function()
            require("scripts.two_worlds_local").play(sys.get_config_int("eon.qa_seed",0),true)
        end)
        print(ok and "PROOF SAVE OK" or "PROOF SAVE FAILED "..tostring(err))
        msg.post("@system:","exit",{code=ok and 0 or 2})
        return
    end
''')
a="function update(self, dt)\n"
text=repl(text,a,a+"    if self.proof_prepare then return end\n")
# Confirm the exact sprite assigned to a real Defold GUI node, not merely a recipe.
p=src/"hybrid/figure_portrait.lua"
portrait=p.read_text()
# Record the requested identity frame before paint expands it to the atlas
# crop. The larger tree is proved by the real stencil owner and its child,
# never by loosening the old <=60 condition on the internal paint fit.
a="local function paint(f,l,p,x,y,diameter,epoch,fit,appearance_year,colony)\n    if not f then return end"
portrait=repl(portrait,a,a+"\n    local proof_fit=fit")
a='        gui.set(n,"figure_mark",vmath.vector4(f.mark_x,f.mark_y,body_tone,f.flip))'
portrait=repl(portrait,a,a+"""
        if _G.eon_proof_risen and n==root and f.body=="filter_a_risen" and proof_fit
            and proof_fit.tree_large and proof_fit.swimmer_thumb and not proof_fit.citizen and clip
            and p and p.portrait and l.id=="lineage.civilization_1" then
            table.insert(_G.eon_proof_risen,{node=n,owner=clip,person=p.id,key=p.portrait.k,fit=proof_fit})
        end
""")
a="        gui.play_flipbook(plate,civic)"
portrait=repl(portrait,a,a+'''
        if _G.eon_proof_plates then
            table.insert(_G.eon_proof_plates,{plate=plate,root=root,house=l,person=p and p.id or "-",year=epoch and epoch.year or 0,source=epoch and epoch.source,key=p and p.portrait and p.portrait.k,sprite=civic})
        end
''')
# Keep the original root references for the later gallery proof, adding
# the actual clip owner (nil for an unmasked wardrobe portrait).
a="    local bounds=vmath.vector4(a.x,a.y,pixel_w,pixel_h)"
portrait=repl(portrait,a,a+"""
    if _G.eon_proof_colony and l and l.id=="colony.civilization_1.settlement_2" then
        table.insert(_G.eon_proof_colony.portraits,{node=root,owner=clip,fit=proof_fit,who=p.id,key=p.portrait.k,line=l})
    end
""")
p.write_text(portrait)
tree=src/"scripts/figure_family_tree.lua"
a="        ui.box(self,bx,(mid+b)*.5,size,mid-b,ink)"
tree.write_text(repl(tree.read_text(),a,"        local end_segment="+a.strip()+"""
        if ui.local_look and _G.eon_proof_colony and link[1]==1 and link[2]==2 then
            _G.eon_proof_colony.edge={node=end_segment,line=v.line,selected=view.selected,size=size}
        elseif not ui.local_look and _G.eon_proof_risen_edges and v.line.id=="lineage.civilization_1" and link[2]==view.selected then
            table.insert(_G.eon_proof_risen_edges,{node=end_segment,line=v.line,selected=view.selected,
                parent=link[1],child=link[2],size=size})
        end
"""))
a="function on_input(self, action_id, action)\n"
text=repl(text,a,a+"    if self.proof_prepare then return end\n"+"    if action_id==hash(\"touch\") and action.pressed then print(\"PROOF PRESS \"..tostring(action.screen_x)..\":\"..tostring(action.screen_y)..\" dirty=\"..tostring(self.scene_dirty)) end\n")
a="            CivicIllustration.paint_local_plate(self,recorded,pos,hero_y,h*aspect,h,add_box)"
text=repl(text,a,"            local shown="+a.strip()+"""
            self.proof_resident={node=shown,body=recorded,town=local_city.id,society=local_society.id,species=resident.id}
""")
gui.write_text(text)
(src/"scripts/two_worlds_local.lua").write_text((here/"two_worlds.lua").read_text())
(src/"scripts/outcome_first_local.lua").write_text((here/"outcome_first.lua").read_text())
# Observe the actual native nodes in the new, strictly witnessed recovery
# composition. These are capture-only references; no world or choice is made.
recovery=src/"scripts/creator_recovery_plate.lua"
t=recovery.read_text()
a="    local c=ui.colors\n"
t=repl(t,a,a+"""
    if o.id=="restore" then host.proof_recovery={record=record,world=host.world,icons={}} end
""")
a='        gui.set_material(node,"chronicle_hazard")'
t=repl(t,a,a+"""
        if host.proof_recovery then host.proof_recovery.hazard=node end
""")
a="            if node then host.nodes[#host.nodes+1]=node end"
t=repl(t,a,a+"""
            if host.proof_recovery then host.proof_recovery.specimen=node end
""")
a="        Art.habitat(host,record.region,x,ay,w,ah,\n"
t=repl(t,a,"        local before=#host.nodes\n"+a)
a="            {box=ui.box,text=ui.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)"
t=repl(t,a,a+"""
        if host.proof_recovery then host.proof_recovery.habitat=host.nodes[before+1] end
""")
a="        gui.set_texture(node,icon)"
t=repl(t,a,a+"""
        if host.proof_recovery then host.proof_recovery.icons[o.id]=node end
""")
recovery.write_text(t)

# Read back only native nodes created by the actual famine card. Capture-only
# references carry no new state, behavior, chosen action, or substitute art.
famine=src/"scripts/creator_famine_plate.lua"
t=famine.read_text()
a='function M.banner(host,record,x,y,w,h,ui)'
t=repl(t,a,a+"""
    host.proof_famine={record=record,world=host.world,boxes={}}
""")
a='        box=function(_,...) return ui.box(host,...) end,\n        text='
t=repl(t,a,"""        box=function(_,...) local n=ui.box(host,...)
            host.proof_famine.boxes[#host.proof_famine.boxes+1]=n;return n end,
        text=""")
a='            gui.set_texture(gift,icon)'
t=repl(t,a,a+"""
            if host.proof_famine then host.proof_famine.gift=gift end
""")
a='        if record.body=="grazer_upright" then Civic.paint_grazer'
t=repl(t,a,'        local before=#host.nodes\n'+a)
a='        if icon then\n            local ix='
t=repl(t,a,"""        if host.proof_famine then host.proof_famine.specimen=host.nodes[before+1] end
"""+a)
a='            gui.set_texture(node,icon)'
t=repl(t,a,a+"""
            if host.proof_famine then host.proof_famine.icon=node end
""")
a='        Art.habitat(host,record.region,x,ay,w,ah,'
t=repl(t,a,'        local before=#host.nodes\n'+a)
a='            {box=ui.box,text=ui.text,colors=c,panorama=true,local_climate=true,meadow_bank=true},false)'
t=repl(t,a,a+"""
        if host.proof_famine then host.proof_famine.habitat=host.nodes[before+1] end
""")
famine.write_text(t)

# Instrument only the disposable proof build: verify the actual uploaded
# present-day globe and the dated archival portrait node, not an image proxy.
a='        if self.android_probe then\n            if job.slot==0 then print("EON ANDROID OUTCOME PORTRAIT seed="..target.seed)'
text=gui.read_text()
text=repl(text,a,'''        if job.slot==0 and target.seed==20841071 and target.world and target.world.meta.year==627 then
            assert(gui.is_enabled(target.node,true) and gui.get_visible(target.node)
                and gui.get_texture(target.node)==hash(target.texture) and self.archive_textures[0]==job.key)
            print("PROOF OUTCOME GLOBE 20841071 627 "..job.key)
        end
'''+a)
gui.write_text(text)
art=src/"scripts/outcome_timeline_art.lua"
a='            self.nodes[#self.nodes+1]=node'
art.write_text(repl(art.read_text(),a,a+'''
            self.proof_outcome_founder={node=node,id=f.person.id,key=f.person.portrait.k,year=m.year,basis=f.basis}
'''))


# Observe actual emitted nornik vertices in the already uploaded towns buffer.
# Disposable instrumentation only, reset whenever the streamed mesh is rebuilt.
towns=src/"pixel/towns.lua"
t=towns.read_text()
t=repl(t," s.town_ground_supported=false"," s.town_ground_supported=false\n s.proof_nornik=nil")
a="    illustrated=illustrated+#shown"
t=repl(t,a,a+"""
    if world.meta.seed==3874973 and world.meta.year==182 and t.region_id==101 and t.id=="settlement_3"
        and token.id=="burrower" and shape=="burrow_upright" and #shown==1 and #vertices-before>=1371 then
      s.proof_nornik={town=t.id,count=#vertices-before,x=shown[1].x,z=shown[1].z,draw_revision=(s.town_draw_revision or 0)+1}
    end
""")
towns.write_text(t)
# Optional geometry proof: never turn on the production ground experiment
# globally. Only the exact existing r101 visit gets the already present
# Patch.context token; r97 and every other frame remain legacy.
if continuous_ground_proof:
    approach=src/"pixel/approach.lua"
    t=approach.read_text()
    a='  local ctx=Patch.context(world.meta.seed,anchor,snapshot or a.job.snapshot)'
    t=repl(t,a,a+"""
  if sys.get_config_int("eon.qa_continuous_ground_r101",0)==1 then
   assert(not ctx.continuous_ground,"global continuous ground is not allowed in this proof")
   ctx.continuous_ground=world.meta.seed==3874973 and world.meta.year==182 and region.id==101
   print(("PROOF CONTINUOUS GROUND CONTEXT %d %d %d %d"):format(
    world.meta.seed,world.meta.year,region.id,ctx.continuous_ground and 1 or 0))
  end
""")
    approach.write_text(t)
    patch=src/"pixel/patch.lua"
    t=patch.read_text()
    a=' -- Interior sides are now degenerate when both shared corner heights'
    t=repl(t,a,' local proof_sides_before=sides\n'+a)
    a=' return data,{bounds=bounds,cover=center[8]'
    t=repl(t,a,'''
 local proof_continuous=nil
 if ctx.continuous_ground then
  local n=0;for _ in pairs(corners)do n=n+1 end
  proof_continuous={corners=n,removed_sides=proof_sides_before-sides,vertices=count,land=land}
 end
 return data,{proof_continuous_ground=proof_continuous,bounds=bounds,cover=center[8]''')
    patch.write_text(t)
# Optional, same-world material A/B: stage-only delay and actual engine
# resource/render readbacks. No production enabling or separate app.
scene=src/"pixel/scene.lua"
t=scene.read_text()
a=" request(self,job.cam,not preview)"
t=repl(t,a,a+'''
 if sys.get_config_int("eon.qa_material_probe",0)==1 and not preview then
  job.proof_material_after=socket.gettime()+8
  print(("PROOF MATERIAL DETAIL %d %d %d"):format(job.seed,job.world.meta.year,serial))
 end
''')
# Optional triple, only in a staged copy that includes the separate dual
# texture candidate. The same ordinary heat view and return arm phase two:
# the earlier base and field-only photographs cannot race the next upload.
relief_stage="s.relief_handle=handle,relief" in t
if relief_stage:
    a=' if not s or not s.done or s.failed or s.legacy or s.material_done'
    t=repl(t,a,''' if s and s.world==self.world and self.paused and not self.scene_dirty
       and self.view=="map" and s.cam and s.cam.mode=="orbit" and s.material_done
       and s.material_handle and not s.proof_relief_started
       and s.seed==3874973 and sys.get_config_int("eon.qa_relief_probe",0)==1 then
  if s.cam.theme then s.proof_relief_seen_theme=true
  elseif s.proof_relief_seen_theme then
   s.proof_relief_started=true;s.material_done=false;s.material_work=nil
   print(("PROOF RELIEF ARM %d %d"):format(s.seed,s.world.meta.year))
  end
 end
'''+a)
    a='if not work then work=Material.new(s,sys.get_config_int("eon.experimental_relief_field",0)==1);s.material_work=work end'
    t=repl(t,a,'''if not work then
  local use=sys.get_config_int("eon.experimental_relief_field",0)==1
  if s.seed==3874973 and sys.get_config_int("eon.qa_relief_probe",0)==1 then
   use=use and s.proof_relief_started==true
  end
  work=Material.new(s,use);s.material_work=work
 end''')
a=" local work=s.material_work"
t=repl(t,a,''' if sys.get_config_int("eon.qa_material_probe",0)==1 and (not s.proof_material_after or socket.gettime()<s.proof_material_after) then return end
'''+a)
a=" request(self,s.cam,true)\nend\nfunction M.tick"
t=repl(t,a,''' request(self,s.cam,true)
 if sys.get_config_int("eon.qa_material_probe",0)==1 then
  local info=resource.get_texture_info(self.pixel_material_resource)
  print(("PROOF MATERIAL UPLOAD %d %d %d %.17g %d %d %d %.2f"):format(s.seed,s.world.meta.year,serial,
      info.handle,info.width,info.height,info.mipmaps,(socket.gettime()-t)*1000))
 end
end
function M.tick''')
if relief_stage:
    t=repl(t,'  local info=resource.get_texture_info(self.pixel_material_resource)',
           '  local info=resource.get_texture_info(relief and self.pixel_dual_material_resource or self.pixel_material_resource)')
    t=repl(t,'  print(("PROOF MATERIAL UPLOAD %d %d %d %.17g %d %d %d %.2f"):format(s.seed,s.world.meta.year,serial,\n      info.handle,info.width,info.height,info.mipmaps,(socket.gettime()-t)*1000))','  if relief then\n   local n=resource.get_texture_info(self.pixel_relief_resource)\n   local m_handle=resource.get_texture_info(info.handle)\n   local n_handle=resource.get_texture_info(n.handle)\n   assert(info.handle==s.material_handle and n.handle==s.relief_handle and info.handle~=n.handle)\n   assert(m_handle.handle==info.handle and n_handle.handle==n.handle)\n   print(("PROOF RELIEF UPLOAD %d %d %d %.17g %.17g %d %d %d %d %d %d %.2f"):format(\n      s.seed,s.world.meta.year,serial,info.handle,n.handle,info.width,info.height,info.mipmaps,\n      n.width,n.height,n.mipmaps,(socket.gettime()-t)*1000))\n  else\n  print(("PROOF MATERIAL UPLOAD %d %d %d %.17g %d %d %d %.2f"):format(s.seed,s.world.meta.year,serial,\n      info.handle,info.width,info.height,info.mipmaps,(socket.gettime()-t)*1000))\n  end')
scene.write_text(t)
renderer=src/"pixel/eon_map.render_script"
t=renderer.read_text()
a=("        self.pixel_constants.material_field=vmath.vector4(use and 1 or 0,relief and 1 or 0,0,0)"
   if relief_stage else "        self.pixel_constants.material_field=vmath.vector4(field and 1 or 0,0,0,0)")
t=repl(t,a,a+'''
        if sys.get_config_int("eon.qa_material_probe",0)==1 and q.seed==3874973 and alpha<.001 then
            self.proof_material_bake={serial=q.serial,handle=q.material or 0,bound=field and 1 or 0,
                yaw=q.yaw,pitch=q.pitch,zoom=q.zoom,theme=q.theme and 1 or 0}
        else self.proof_material_bake=nil end
''')
if relief_stage:
    a='yaw=q.yaw,pitch=q.pitch,zoom=q.zoom,theme=q.theme and 1 or 0}'
    t=repl(t,a,'yaw=q.yaw,pitch=q.pitch,zoom=q.zoom,theme=q.theme and 1 or 0,normal=q.relief or 0,normal_bound=relief and 1 or 0,use=use and 1 or 0,aspect=q.aspect or 1,ground=alpha,seed=q.seed,year=q.year}')
a="    self.pixel_baked=q.serial"
t=repl(t,a,a+'''
    local proof=self.proof_material_bake
    if proof and proof.serial==q.serial then
        print(("PROOF MATERIAL BAKE %d %.17g %d %.12f %.12f %.12f %d"):format(
            proof.serial,proof.handle,proof.bound,proof.yaw,proof.pitch,proof.zoom,proof.theme))
    end
''')
a="    render.draw(predicates.gui,camera_gui.options)"
t=repl(t,a,a+'''
    local proof=self.proof_material_bake
    if proof and self.pixel_baked==proof.serial and self.proof_material_presented~=proof.serial then
        self.proof_material_presented=proof.serial
        print(("PROOF MATERIAL PRESENT %d %.17g %d"):format(proof.serial,proof.handle,proof.bound))
    end
''')
if relief_stage:
    a='proof.serial,proof.handle,proof.bound,proof.yaw,proof.pitch,proof.zoom,proof.theme))'
    t=repl(t,a,a+'''
        if sys.get_config_int("eon.qa_relief_probe",0)==1 then
            print(("PROOF RELIEF CAMERA %d %d %d %.17g %.17g %.17g %.17g %.17g %d"):format(
                proof.serial,proof.seed,proof.year,proof.yaw,proof.pitch,proof.zoom,proof.aspect,proof.ground,proof.theme))
        end
        if proof.normal>0 then
            print(("PROOF RELIEF BAKE %d %.17g %.17g %d %d %d %.12f %.12f %.12f %d"):format(
                proof.serial,proof.handle,proof.normal,proof.bound,proof.normal_bound,proof.use,proof.yaw,proof.pitch,proof.zoom,proof.theme))
        end
''')
    a='proof.serial,proof.handle,proof.bound))'
    t=repl(t,a,a+'''
        if proof.normal>0 then
            print(("PROOF RELIEF PRESENT %d %.17g %.17g %d %d %d"):format(
                proof.serial,proof.handle,proof.normal,proof.bound,proof.normal_bound,proof.use))
        end
''')
renderer.write_text(t)

# Only in the disposable native QA copy: record the actual two shader nodes
# and the attested founding likeness. No scene selection or state write.
succession=src/"scripts/chronicle_succession_art.lua"
text=succession.read_text()
a=""" return Art.draw(s,{source="archived_civic_biome",region_id=p.place.region_id},
    p.place.biome,x,y,w,h,nil,ui)"""
text=repl(text,a,""" local box,plate=ui.box,nil
 ui.box=function(...)
  local n=box(...)
  if not plate then plate=n end
  return n
 end
 local ok=Art.draw(s,{source="archived_civic_biome",region_id=p.place.region_id},
    p.place.biome,x,y,w,h,nil,ui)
 ui.box=box
 if ok and _G.eon_proof_succession then
  table.insert(_G.eon_proof_succession.places,{node=plate,entry=p.entry,place=p.place,w=w,h=h})
 end
 return ok""")
a=""" if not n then return false end
 s.nodes[#s.nodes+1]=n"""
text=repl(text,a,a+"""
 if _G.eon_proof_succession then
  table.insert(_G.eon_proof_succession.portraits,{node=n,entry=side.entry,line=side.line,
    person=side.person,key=side.person.portrait.k,year=side.place.year})
 end
""")
succession.write_text(text)

# Read back the static atlas, contact material, actual lot and representative
# nodes. Stage-only instrumentation never changes layout or world.
shell=src/"scripts/civic_shell_art.lua"
t=shell.read_text()
a=" return node,reflection"
t=repl(t,a,'''
 if _G.eon_proof_shell_homes then
  self.proof_shell={node=node,reflected=reflected,profile=profile,ground=ground,width=width,height=height}
 end
'''+a)
shell.write_text(t)
civic=src/"scripts/civic_illustration.lua"
t=civic.read_text()
a='    if q.mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end'
t=repl(t,a,a+'''
    if _G.eon_proof_shell_homes then self.proof_civic_swimmer={node=n,body=body} end
''')
a='                    soil and soil[2] or form and form.a or 0,soil and soil[3] or form and form.b or 0))'
t=repl(t,a,a+'''
                if _G.eon_proof_shell_homes and shell_view then
                    table.insert(_G.eon_proof_shell_homes,{node=n,lot=q.id})
                end
''')
a="    if self.android_probe then"
t=repl(t,a,'''
    if _G.eon_proof_shell_homes and shell_view then
        self.proof_civic={profile=p,town=town,society=society,hulls=hulls,drawn=drawn,sprite=sprite}
    end
'''+a)
civic.write_text(t)

# Observe only actual new house nodes in the existing outcome-world visit.
# The capture is after both old outcome PNGs. No control is injected.
mature=src/"scripts/civic_mature_homes.lua"
a=' gui.play_flipbook(node,f.id)'
mature.write_text(repl(mature.read_text(),a,a+'''
 if self.proof_mature then self.proof_mature[#self.proof_mature+1]={n=node,lot=place.q.id} end
'''))
# Keep margin nodes on the same real settlement route; never generate a
# substitute image for the actual window or inject another action.
a='  gui.set_texture(n,"species_bank");gui.play_flipbook(n,asset)'
mature.write_text(repl(mature.read_text(),a,a+'''
  if self.proof_meadow then self.proof_meadow[#self.proof_meadow+1]={n=n,asset=asset} end
'''))
