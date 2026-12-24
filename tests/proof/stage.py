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
