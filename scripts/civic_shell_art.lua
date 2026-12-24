-- An illustrated shell, not a record of any actual building or material.
-- The 512x249 RGBA plate is a mechanically downsampled isolated art source.
-- Source alpha masks: two broad feet in bottom 6% and an empty central
-- opening in the lower ~36%; reflection and water remain separate.
local M={WIDTH=512,HEIGHT=249}
-- Match exactly the existing civic ocean placement, in normalized
-- scene coordinates. The new detailed front-facing asset is only suitable
-- for a primary lot with no nearer overlapping foreground silhouette.
function M.depth(q,profile)
 local dx=(q.x-48)/96
 return .208+(q.base-25)*.0113+.102*dx*dx+.027*math.sin(11*dx+profile.key)+.016*math.sin(18*dx+profile.key)-.01
end
function M.clear_front(profile)
 local first
 for _,q in ipairs(profile.lots or {})do if q.id==1 and q.row==2 then first=q;break end end
 if not first then return false end
 local front=M.depth(first,profile)
 -- The actual ocean composition's horizon is above .47. Keep the
 -- lower entry and both supports safely below this illustrated coast.
 if front<.12 or front>.29 then return false end
 for _,q in ipairs(profile.lots)do
  if q.row==2 and q.id~=1 and M.depth(q,profile)<front then return false end
 end
 return true
end
function M.eligible(profile,society,view,w,h)
 return view=="settlement" and profile.marine and profile.ice==0 and
    (profile.local_plate=="filter_a_risen" or profile.local_plate=="filter_branch_upright") and
    profile.swimmer_ratio and society.subsistence=="aquatic" and
    society.technology and society.technology.era==0 and w>=482 and h>=205 and M.clear_front(profile)
end
function M.height(width)
 return width*M.HEIGHT/M.WIDTH
end
local function contact(n,x,y,w,h,mode)
 local a=gui.get_screen_position(n)
 gui.set_position(n,vmath.vector3(x+w,y+h,0))
 local b=gui.get_screen_position(n)
 gui.set_position(n,vmath.vector3(x,y,0))
 gui.set_material(n,"civic_shell_contact")
 gui.set(n,"shell_frame",vmath.vector4(a.x,a.y,b.x-a.x,b.y-a.y))
 gui.set(n,"shell_mode",vmath.vector4(mode,0,0,0))
end
function M.paint(self,x,ground,width,height,profile,ui)
 -- The ocean shader's own painted sun, not the unrelated land-light sign.
 local sun=.30+(profile.key%71)/220
 local mirror=sun>.5 and -1 or 1
 local reflection=height*.24
 local sink=height*.022
 -- Reflect the same transparent silhouette, compressed with a subdued
 -- water tint. The gap stays transparent; no scene or water is in the atlas.
 local reflected=ui.box(self,x,ground-reflection*.5,width,reflection,vmath.vector4(.49,.70,.76,.26))
 gui.set_texture(reflected,"civic_shell_canopy")
 gui.play_flipbook(reflected,"aquatic_shell_canopy")
 contact(reflected,x,ground-reflection*.5,width,reflection,1)
 gui.set_scale(reflected,vmath.vector3(mirror,-1,1))
 -- The broad left and right support feet have measured masks. Their dark
 -- contact ovals leave the actual open water passage between them intact.
 for _,side in ipairs({-1,1})do
  ui.shadow(self,x+side*width*.346,ground+height*.006,width*.29,height*.12,.58)
 end
 local node=ui.box(self,x,ground+height*.5-sink,width,height,vmath.vector4(.87,.94,.96,1))
 gui.set_texture(node,"civic_shell_canopy")
 gui.play_flipbook(node,"aquatic_shell_canopy")
 contact(node,x,ground+height*.5-sink,width,height,0)
 if mirror<0 then gui.set_scale(node,vmath.vector3(-1,1,1)) end
 return node,reflection
end
return M
