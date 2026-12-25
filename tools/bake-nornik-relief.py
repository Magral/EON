#!/usr/bin/env python3
"""Offline authoring tool for the signed nornik's terrain mesh, not a game dependency.

Run from any directory with Python 3, numpy, scipy, Pillow and contourpy.
Converts only the existing founding plate. Will refuse a changed source.
The two meshes share an alpha contour; material locations are in source pixels.
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.spatial import Delaunay
from scipy.ndimage import distance_transform_edt, gaussian_filter
import contourpy, hashlib
repo=Path(__file__).resolve().parents[1]
asset=repo/'hybrid/story_fauna/burrow_upright.png'
assert hashlib.sha256(asset.read_bytes()).hexdigest()=='4907c251f4cdaf85cc55498f508620a7a2758543aafb1a3de9abfba8290dd105','Inspect and re-register landmarks if the original changes.'
im=Image.open(asset).convert('RGBA')
rgba=np.asarray(im).astype(float)/255
mask=rgba[:,:,3]>.49
d=distance_transform_edt(mask)-distance_transform_edt(~mask)
H,W=mask.shape
edge=contourpy.contour_generator(z=gaussian_filter(d,3.)).lines(0.)
def simp(p,e):
 a,b=p[0],p[-1];delta=b-a
 dist=np.linalg.norm(p-(a+np.clip((p-a)@delta/(delta@delta+1e-8),0,1)[:,None]*delta),axis=1);i=dist.argmax()
 if dist[i]>e:return np.vstack((simp(p[:i+1],e)[:-1],simp(p[i:],e)))
 return p[[0,-1]]
def sample(x,y):return d[np.clip(np.rint(y).astype(int),0,H-1),np.clip(np.rint(x).astype(int),0,W-1)]
points=[]
for path in edge:
 if len(path)<22:continue
 a=np.argmax(path[:,0]);path=np.vstack((path[a:-1],path[:a+1]))
 points.extend(simp(path,6.8)[:-1])
for y in range(26,H,53):
 for x in range(12+int(y//53%2)*23,W,52):
  if sample(x,y)>12:points.append([x,y])
# Source landmarks: eye/brow, two palms, copper shell and tapered nose.
for x,y in [(175,77),(185,83),(193,88),(177,93),(217,95),(124,123),(112,131),(136,143),(159,119),(228,52),(258,30),(300,90),(311,139),(321,176),(340,212),(249,173),(270,215),(337,253),(282,328),(284,347),(255,356),(310,303),(202,329),(201,274),(213,293),(87,206),(72,235),(50,225),(56,170),(59,268),(128,417),(256,394),(281,472),(247,518),(265,596),(438,554),(518,560)]:
 if sample(x,y)>1 and min(np.linalg.norm(np.array(points)-[x,y],axis=1))>4.5:points.append([x,y])
rgb=rgba[:,:,:3]
alpha=rgba[:,:,3]
G=lambda sigma:np.stack([gaussian_filter(rgb[:,:,i]*alpha,sigma)/np.maximum(gaussian_filter(alpha,sigma),.00001) for i in range(3)],axis=-1)
weights=np.max(abs(G(3.5)-G(16)),axis=-1)*np.minimum(1,np.maximum(0,(d-3)/10))
yy,xx=np.meshgrid(np.arange(H),np.arange(W),indexing='ij')
for px,py in points:weights[(xx-px)**2+(yy-py)**2<12**2]=0
for n in range(34):
 py,px=np.unravel_index(np.argmax(weights),weights.shape);points.append([px,py]);weights[(xx-px)**2+(yy-py)**2<16**2]=0
xy=np.array(points);p=xy[:,0];q=xy[:,1];rx=np.rint(p).astype(int);ry=np.rint(q).astype(int)
def triangles(inds):
 faces=[]
 for f in Delaunay(xy[inds]).simplices:
  ids=np.array(inds)[f];v=xy[ids];a,b,c=v
  check=np.concatenate([np.linspace(e,g,7)[1:-1] for e,g in [(a,b),(b,c),(c,a)]]+[v.mean(axis=0)[None,:]])
  if sample(check[:,0],check[:,1]).min() < -6.5:continue
  faces.append(ids)
 return faces
front=triangles(np.arange(len(xy)))
# Start with a shared outline; simplify only internal back vertices below.
edges={}
for f in front:
 for a,b in zip(f,np.roll(f,1)):t=tuple(sorted((a,b)));edges[t]=edges.get(t,0)+1
boundary=set(v for k,n in edges.items() if n==1 for v in k)
inner=np.array([i not in boundary for i in range(len(xy))])
depth=np.minimum(.33,.041*np.maximum(0,d[ry,rx])**.54)*inner
# The long tail and extended near palm are thinner than the vault of the rib cage.
depth*=np.where(p>373,.6,1.)
center=np.zeros_like(p)
center-=.16*np.exp(-((p-136)/62)**2-((q-589)/140)**2)
center+=.17*np.exp(-((p-268)/64)**2-((q-590)/150)**2)
center+=.17*np.exp(-((p-204)/83)**2-((q-319)/52)**2)
center-=.13*np.exp(-((p-70)/48)**2-((q-235)/70)**2)
# Original image is 3/4: separate its two supports in depth and seat both feet on the bed.
left=(p<197)&(q>610)
foot=np.where(left, np.clip((q-610)/65,0,1)*18, 0)
Y=np.maximum(.02,(706-q-foot)/322.)
x=(222-p)/339
coords=np.rint(np.c_[x,Y,center,depth]*1000).astype(int)
rgb=rgba[:,:,:3]
# Paired vertex tints give smooth color interpolation across the relief instead
# of flat triangles. A small registered amber-and-dark eye stays legible at map scale.
appear=[]
alpha=rgba[:,:,3]
weight=gaussian_filter(alpha,4)
colors=np.stack([gaussian_filter(rgb[:,:,i]*alpha,4)/np.maximum(weight,.00001) for i in range(3)],axis=-1)
for i,(px,py) in enumerate(xy):
 v=colors[ry[i],rx[i]]
 v=np.clip((v-.36)*1.35+.40,0,1)
 if ((px-184)/19)**2+((py-86)/13)**2<1:v=np.array([.16,.11,.08])
 if 175<=px<180 and 76<=py<80:v=np.array([.98,.70,.38])
 appear.append(tuple(np.rint(v*255).astype(int)))
# Reduce the back, which has no eye, markings or paw detail: collapse
# interior vertices in the projected mesh while retaining every outline edge.
# Re-triangulate each simple hole by winding-preserving ear clipping.
back=[tuple(f) for f in front]
def cross(a,b):return a[0]*b[1]-a[1]*b[0]
def ears(poly):
 out=[];poly=list(poly)
 while len(poly)>3:
  valid=[]
  for j,b in enumerate(poly):
   a=poly[j-1];c=poly[(j+1)%len(poly)];A,B,C=xy[[a,b,c]]
   area=cross(B-A,C-B)
   if area<=.01:continue
   if any(min(cross(B-A,xy[t]-A),cross(C-B,xy[t]-B),cross(A-C,xy[t]-C))>=-.005 for t in poly if t not in (a,b,c)):continue
   valid.append((area/(np.linalg.norm(C-A)**2+.1),j,(a,b,c)))
  if not valid:return None
  _,j,tri=max(valid);out.append(tri);poly.pop(j)
 return out+[tuple(poly)]
for i in sorted(set(range(len(xy)))-boundary,key=lambda i:depth[i]):
 if len(back)<120:break
 inc=[f for f in back if i in f]
 if len(inc)<3:continue
 # Keep handful of deep structural centers; remainder is a coarser, sealed reverse.
 if depth[i]>.25 and i%7==0:continue
 nex={}
 for f in inc:
  j=f.index(i);nex[f[(j+1)%3]]=f[(j+2)%3]
 poly=[next(iter(nex))]
 while nex.get(poly[-1]) not in (None,poly[0]) and len(poly)<len(inc):poly.append(nex[poly[-1]])
 if len(poly)!=len(inc):continue
 replacement=ears(poly)
 if replacement is not None:back=[f for f in back if i not in f]+replacement
def outside(faces):
 edges={}
 for f in faces:
  for a,b in zip(f,np.roll(f,1)):t=tuple(sorted((a,b)));edges[t]=edges.get(t,0)+1
 assert max(edges.values())==2
 return {k for k,v in edges.items() if v==1}
assert outside(front)==outside(back)
print("front/back",len(front),len(back))
print('mesh',len(coords),len(front),'shell depth',depth.max(),'y',Y.min(),Y.max(),'bounds',np.min(x),np.max(x),'edge',len(boundary))
out=repo/'pixel/resident_nornik.lua'
with out.open('w') as f:
 f.write('-- Terrain miniature derived from the accepted burrow_upright plate.\n-- Baked by tools/bake-nornik-relief.py; both reliefs share the same rim.\n-- No texture, billboard, equipment, person or era is inferred at runtime.\n')
 def rows(name,data,chunk):
  f.write('local '+name+'={\n')
  for i in range(0,len(data),chunk):f.write(' '+','.join(','.join(str(int(v)) for v in q) for q in data[i:i+chunk])+',\n')
  f.write('}\n')
 # Bake paint landmarks onto the actual near shell; rings never cross an authored opening.
 from scipy.interpolate import LinearNDInterpolator
 height=LinearNDInterpolator(xy,center+depth,fill_value=0)
 def mark(px,py,col,layer,lift=0):
  z=height(px,py).item()+.004*layer+lift
  x=(222-px)/339-z*.0582
  y=(706-py)/322+z*.4921
  return [round(1000*x),round(1000*y),round(1000*z),*col]
 markrows=[]
 def motif(points,col,layer):
  def piece(a,b,c,depth):
   vertices=np.array([a,b,c],float)
   w=np.array([[1/3,1/3,1/3],[.5,.5,0],[.5,0,.5],[0,.5,.5]])
   middle=w@vertices
   raised=height(middle)-w@height(vertices)
   # Keep pigment on the shell instead of allowing an interpolated convex
   # crest to hide half an eye or a scale. No floating decoration.
   if abs(raised).max()>.045 and depth<1:
    ab,ac,bc=middle[1:]
    for v in [(a,ab,ac),(ab,b,bc),(ac,bc,c),(ab,bc,ac)]:piece(*v,depth+1)
   else:
    lift=max(0,raised.max())+.0015
    for xy0 in vertices:markrows.append(mark(*xy0,col,layer,lift))
  for j in range(1,len(points)-1):piece(points[0],points[j],points[j+1],0)
 # Eye and brow from the 3/4 source; no new whites or human features.
 motif([(158,91),(172,73),(199,70),(207,77),(197,94),(179,102),(158,99)],(102,58,32),1)
 motif([(158,92),(173,78),(194,74),(200,78),(191,91),(176,97)],(50,32,28),2)
 motif([(175,80),(186,77),(191,82),(185,90),(176,89)],(198,131,69),3)
 motif([(180,81),(186,79),(187,85),(181,88)],(45,28,21),4)
 motif([(157,88),(177,67),(201,65),(185,72)],(202,132,72),3)
 motif([(110,132),(119,124),(129,126),(122,134)],(62,41,38),2)
 # Enamel ridges of the pictured shoulder cap; no clothes, profession or era inferred.
 for pts,dark,bright in [
  ([(252,167),(280,153),(314,157),(300,176),(271,185),(246,179)],(123,71,45),(202,130,68)),
  ([(277,213),(305,200),(337,211),(326,226),(302,230),(274,224)],(111,65,41),(186,113,65)),
  ([(307,232),(334,225),(351,241),(333,256),(311,249)],(109,62,43),(179,102,61))]:
  motif(pts,dark,2);motif([pts[0],pts[1],pts[2],(pts[2][0]-7,pts[2][1]+5),(pts[1][0],pts[1][1]+6)],bright,3)
 rows('details',markrows,3)
 print("material tris",len(markrows)//3)
 rows('xyzr',coords,6);rows('rgb',appear,8);rows('front_faces',[f+1 for f in front],8);rows('back_faces',[np.array(f)+1 for f in back],8)
 f.write('''local M={}
function M.draw(p,emit,ink)
 local front,back,light,dark={},{},{},{}
 local shade=.99+(ink[1]-.63)*.48 -- same stable settlement tint
 for i=1,#xyzr,4 do
  local k=(i+3)/4
  local x,y,z,r=xyzr[i]*.001,xyzr[i+1]*.001,xyzr[i+2]*.001,xyzr[i+3]*.001
  -- The camera is oblique. Compensate for parallax on the high relief,
  -- so the far jaw cannot hide its own eye. Both feet still meet the bed.
  local high=math.min(1,math.max(0,(y-.12)*3))
  local function at(w) return p(x-w*.0582,y+w*.4921*high,w) end
  front[k]=at(z+r);back[k]=r==0 and front[k] or at(z-r)
  local j=k*3-2
  local red,green,blue=rgb[j]*shade/255,rgb[j+1]*shade/255,rgb[j+2]*shade/255
  light[k]={red,green,blue};dark[k]={red*.79,green*.79,blue*.79}
 end
 for i=1,#front_faces do local k=front_faces[i];emit(front[k],light[k]) end
 for i=#back_faces,1,-1 do local k=back_faces[i];emit(back[k],dark[k]) end
 for i=1,#details,6 do
  emit(p(details[i]*.001,details[i+1]*.001,details[i+2]*.001),
       {details[i+3]*shade/255,details[i+4]*shade/255,details[i+5]*shade/255})
 end
end
return M
''')
