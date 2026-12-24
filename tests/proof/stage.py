"""Instrument only a disposable copy of the exact candidate (never production)."""
import sys
from pathlib import Path
src=Path(sys.argv[1]).resolve(); here=Path(__file__).resolve().parent
assert src.name=="eon-linux-two-proof-src" and not (src/".git").exists()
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
a='        gui.set(n,"figure_mark",vmath.vector4(f.mark_x,f.mark_y,body_tone,f.flip))'
portrait=repl(portrait,a,a+"""
        if _G.eon_proof_risen and n==root and f.body=="filter_a_risen" and fit and (fit.w or 999)<=60 and (fit.h or 999)<=60
            and p and p.portrait and l.id=="lineage.civilization_1" then
            table.insert(_G.eon_proof_risen,{node=n,person=p.id,key=p.portrait.k})
        end
""")
a="        gui.play_flipbook(plate,civic)"
portrait=repl(portrait,a,a+'''
        if _G.eon_proof_plates then
            table.insert(_G.eon_proof_plates,{plate=plate,root=root,house=l,person=p and p.id or "-",year=epoch and epoch.year or 0,source=epoch and epoch.source,key=p and p.portrait and p.portrait.k,sprite=civic})
        end
''')
a="        gui.set_texture(root,texture);gui.play_flipbook(root,f.file)"
portrait=repl(portrait,a,a+"""
        if _G.eon_proof_colony and l and l.id=="colony.civilization_1.settlement_2" then
            table.insert(_G.eon_proof_colony.portraits,{node=root,who=p.id,key=p.portrait.k,line=l})
        end
""")
p.write_text(portrait)
tree=src/"scripts/figure_family_tree.lua"
a="        ui.box(self,bx,(mid+b)*.5,size,mid-b,ink)"
tree.write_text(repl(tree.read_text(),a,"        local end_segment="+a.strip()+"""
        if ui.local_look and _G.eon_proof_colony and link[1]==1 and link[2]==2 then
            _G.eon_proof_colony.edge={node=end_segment,line=v.line,selected=view.selected,size=size}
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
scene.write_text(t)
renderer=src/"pixel/eon_map.render_script"
t=renderer.read_text()
a="        self.pixel_constants.material_field=vmath.vector4(field and 1 or 0,0,0,0)"
t=repl(t,a,a+'''
        if sys.get_config_int("eon.qa_material_probe",0)==1 and q.seed==3874973 and alpha<.001 then
            self.proof_material_bake={serial=q.serial,handle=q.material or 0,bound=field and 1 or 0,
                yaw=q.yaw,pitch=q.pitch,zoom=q.zoom,theme=q.theme and 1 or 0}
        else self.proof_material_bake=nil end
''')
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
renderer.write_text(t)
