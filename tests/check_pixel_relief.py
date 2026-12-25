"""PID/serial-bound Android Pixel relief evidence; native PNG crop is required."""
import argparse
import hashlib
import json
import math
import re
import struct
import sys
import zlib
from pathlib import Path

GAME=re.compile(r"^\d\d-\d\d\s+\S+\s+(\d+)\s+\d+\s+[VDIWEF]\s+defold\s*:\s+(.*)$")
PREFIX="DEBUG:SCRIPT: EON ANDROID RELIEF "
SEED=87867631


def verify(lines,pid,after,phase,phase_after=0):
    events=[]
    for no,raw in enumerate(lines,1):
        m=GAME.fullmatch(raw.rstrip())
        if no<=after or not m or int(m[1])!=pid:
            continue
        msg=m[2]
        if ("EON MATERIAL SOURCE FALLBACK" in msg or
            re.search(r"ERROR:(?:SCRIPT|GUI|RESOURCE|RENDER|GRAPHICS|CRASH)",msg)):
            raise ValueError(msg)
        if msg.startswith(PREFIX):
            a=msg[len(PREFIX):].split()
            if not a or a[0]=="FAIL":
                raise ValueError(msg)
            events.append((no,a[0],a[1:]))
    def one(name,size):
        rows=[(no,a) for no,k,a in events if k==name]
        if len(rows)>1:raise ValueError(f"duplicate {name} in paused owner")
        if not rows:return None
        no,a=rows[0]
        if len(a)!=size:raise ValueError(f"bad {name}: {a}")
        return no,a
    def finite(s):
        x=float(s)
        if not math.isfinite(x):raise ValueError(f"nonfinite: {s}")
        return x
    base=one("BASE",4)
    if base is None:return None
    bn,b=base;seed,year,base_serial=map(int,b[:3]);stamp=b[3]
    if seed!=SEED or year<222 or base_serial<=0 or not re.fullmatch(r"[a-f0-9]{8}",stamp):
        raise ValueError(f"bad BASE: {b}")
    def bakes():
        for no,kind,a in events:
            if kind!="BAKE":continue
            if len(a)!=15:raise ValueError(f"bad BAKE: {a}")
            if tuple(map(int,a[:2]))!=(seed,year):raise ValueError("orbit advanced year or changed seed")
            if int(a[2])<base_serial:raise ValueError("stale orbit serial")
            cam=a[4:9]
            for v in cam:finite(v)
            if cam[4]!="0":raise ValueError("non-orbit BAKE")
            yield no,a,cam
    def present(bno,a):
        expected=a[:3]+a[10:12]+[a[14]]
        found=[(no,v) for no,kind,v in events if kind=="PRESENT" and len(v)==6 and v[2]==a[2]]
        if len(found)>1:raise ValueError(f"duplicate PRESENT serial {a[2]}")
        if not found:return False
        pno,value=found[0]
        if pno<=bno or value!=expected:raise ValueError(f"mismatched PRESENT: {value}, {expected}")
        return True
    camera=None
    for no,a,cam in bakes():
        if int(a[2])!=base_serial:continue
        if no<=bn or a[3]!="biome" or a[9:]!=["0","0","0","0","0","0"]:
            raise ValueError("baseline was not a paused mesh-only biome bake")
        if present(no,a):camera=cam
        break
    if camera is None:return None
    report={"pid":pid,"seed":seed,"year":year,"world_stamp":stamp,"base_serial":base_serial,"base_camera":camera}
    arm=one("ARM",3);upload=one("UPLOAD",16)
    if phase=="base":
        if arm or upload:raise ValueError("worker started before mesh screenshot")
        return report
    if arm and (arm[0]<=bn or arm[1]!=[str(seed),str(year),stamp]):
        raise ValueError("ARM changed owner or world")
    if upload is None:return None
    un,u=upload
    if not arm or un<=arm[0] or u[:2]!=[str(seed),str(year)] or u[3]!=stamp:
        raise ValueError("UPLOAD changed owner or world")
    upload_serial=int(u[2]);handles=u[4:6]
    if upload_serial<=base_serial or len(set(handles))!=2 or min(map(finite,handles))<=0:
        raise ValueError("invalid paired handles")
    if u[6:12]!=["1024","512","1","1024","512","1"]:
        raise ValueError("incorrect paired texture dimensions")
    slices=int(u[12]);total,maximum,upload_ms=map(finite,u[13:16])
    if not(slices>0 and total>=maximum>0 and upload_ms>=0):
        raise ValueError("invalid worker wall measurements")
    report.update(upload_serial=upload_serial,material_handle=handles[0],normal_handle=handles[1],
        material_size=[1024,512,1],normal_size=[1024,512,1],worker_slices=slices,
        worker_slice_wall_ms_sum=total,worker_slice_wall_ms_max=maximum,upload_submit_wall_ms=upload_ms)
    want_theme=phase=="theme";want_layer="temperature" if want_theme else "biome";found=None
    for no,a,cam in bakes():
        if no<=un or int(a[2])<upload_serial:continue
        if a[10:12]!=handles:raise ValueError("published texture pair changed")
        expect_flags=["0","0","0"] if a[9]=="1" else ["1","1","1"]
        if a[9] not in ("0","1") or a[12:15]!=expect_flags:raise ValueError(f"texture binding fallback: {a}")
        if no<=phase_after or a[3]!=want_layer or a[9]!=str(int(want_theme)):continue
        if phase!="return" and cam!=camera:raise ValueError("camera changed before matched render")
        if present(no,a):found=(a,cam)
    if not found:return None
    a,cam=found
    report.update(phase=phase,present_serial=int(a[2]),camera=cam,theme=int(a[9]),bindings=list(map(int,a[12:15])))
    return report


def png_crop(path,ref=(860,270,985,470)):
    """Read only the native RGB/A PNG interior globe rectangle. No new dependency."""
    data=Path(path).read_bytes()
    if data[:8]!=b"\x89PNG\r\n\x1a\n":raise ValueError("not native PNG")
    pos=8;chunks=[];shape=None
    while pos+12<=len(data):
        size=struct.unpack_from(">I",data,pos)[0];tag=data[pos+4:pos+8]
        payload=data[pos+8:pos+8+size];pos+=size+12
        if len(payload)!=size:raise ValueError("truncated PNG")
        if tag==b"IHDR":shape=struct.unpack(">IIBBBBB",payload)
        elif tag==b"IDAT":chunks.append(payload)
        elif tag==b"IEND":break
    if not shape:raise ValueError("missing PNG dimensions")
    w,h,depth,kind,compression,filtering,interlace=shape
    if not(w*9==h*20 and depth==8 and kind in (2,6) and (compression,filtering,interlace)==(0,0,0)):
        raise ValueError(f"unsupported screenshot geometry: {shape}")
    channels=3 if kind==2 else 4
    x0,y0,x1,y1=[round(c*(w/2400 if i%2==0 else h/1080)) for i,c in enumerate(ref)]
    raw=zlib.decompress(b"".join(chunks));stride=w*channels
    if len(raw)!=(stride+1)*h:raise ValueError("invalid PNG byte length")
    prev=bytearray(stride);pixels=[]
    for y in range(y1):
        off=y*(stride+1);f=raw[off];row=bytearray(raw[off+1:off+stride+1])
        if f==1:
            for i in range(channels,stride):row[i]=(row[i]+row[i-channels])&255
        elif f==2:row=bytearray((a+b)&255 for a,b in zip(row,prev))
        elif f==3:
            for i in range(stride):
                a=row[i-channels] if i>=channels else 0
                row[i]=(row[i]+((a+prev[i])//2))&255
        elif f==4:
            for i in range(stride):
                a=row[i-channels] if i>=channels else 0;b=prev[i];c=prev[i-channels] if i>=channels else 0
                p=a+b-c;pa,pb,pc=abs(p-a),abs(p-b),abs(p-c)
                value=a if pa<=pb and pa<=pc else b if pb<=pc else c
                row[i]=(row[i]+value)&255
        elif f!=0:raise ValueError("unsupported PNG row filter")
        if y>=y0:pixels.extend(bytes(row[i:i+3]) for i in range(x0*channels,x1*channels,channels))
        prev=row
    return (w,h,x0,y0,x1,y1),pixels,hashlib.sha256(data).hexdigest()


def compare_crops(base,active):
    ga,pa,ha=png_crop(base);gb,pb,hb=png_crop(active)
    if ga!=gb or len(pa)!=len(pb) or min(len(set(pa)),len(set(pb)))<64:
        raise ValueError("invalid or uniform actual planet crop")
    ae=sum(a!=b for a,b in zip(pa,pb))
    if ae<math.ceil(len(pa)*.10):raise ValueError(f"dual bake did not change actual planet crop ({ae}/{len(pa)})")
    return {"crop":ga[2:],"crop_pixels":len(pa),"crop_ae":ae,"mesh_png_sha256":ha,"dual_png_sha256":hb}


def self_test():
    def line(msg,pid=101):return f"12-24 10:00:00.001 {pid} 111 D defold : DEBUG:SCRIPT: EON ANDROID RELIEF {msg}"
    base=[line("BASE 87867631 224 3 deadbeef"),line("BAKE 87867631 224 3 biome .7 .34 1 1 0 0 0 0 0 0 0"),line("PRESENT 87867631 224 3 0 0 0")]
    rest=[line("ARM 87867631 224 deadbeef"),line("UPLOAD 87867631 224 5 deadbeef 7 9 1024 512 1 1024 512 1 600 1250 9 3"),
          line("BAKE 87867631 224 5 biome .7 .34 1 1 0 0 7 9 1 1 1"),line("PRESENT 87867631 224 5 7 9 1")]
    assert verify(base,101,0,"base")
    assert verify(base+rest[:-1],101,0,"ready") is None
    assert verify(base+rest,101,0,"ready",3)
    theme=[line("BAKE 87867631 224 6 temperature .7 .34 1 1 0 1 7 9 0 0 0"),line("PRESENT 87867631 224 6 7 9 0")]
    returned=[line("BAKE 87867631 224 8 biome .9 .3 1 1 0 0 7 9 1 1 1"),line("PRESENT 87867631 224 8 7 9 1")]
    assert verify(base+rest+theme,101,0,"theme",7)
    assert verify(base+rest+theme+returned,101,0,"return",9)
    assert verify(base+rest,102,0,"ready") is None
    assert verify(base+rest,101,0,"ready",99) is None
    for rows,phase in ((base+rest,"base"),(base+rest+[rest[1]],"ready"),
        (base+rest[:2]+[rest[2].replace(" .7 "," .8 "),rest[3]],"ready"),
        (base+rest+[theme[0].replace("7 9 0 0 0","7 9 1 1 1"),theme[1]],"theme"),
        (base+rest[:1]+[rest[1].replace(" 7 9 "," 7 7 ")]+rest[2:],"ready"),
        (base+rest+[line("FAIL worker")],"ready")):
        try:verify(rows,101,0,phase);raise AssertionError("false positive")
        except ValueError:pass
    print("Pixel relief PID/serial/owner/camera/handle gate self-test passed")


if __name__=="__main__":
    if sys.argv[1:]==["--self-test"]:
        self_test();sys.exit(0)
    p=argparse.ArgumentParser()
    p.add_argument("phase",choices=["base","ready","theme","return"])
    p.add_argument("log",type=Path);p.add_argument("pid",type=int)
    p.add_argument("after",type=int);p.add_argument("phase_after",type=int)
    p.add_argument("--images",nargs=2,type=Path)
    a=p.parse_args()
    try:
        result=verify(a.log.read_text(errors="replace").splitlines(),a.pid,a.after,a.phase,a.phase_after)
        if not result:sys.exit(1)
        if a.images:
            assert a.phase=="ready";result.update(compare_crops(*a.images))
        print(json.dumps(result,ensure_ascii=False,indent=2))
    except (ValueError,OSError) as exc:
        print(f"Android relief proof rejected: {exc}",file=sys.stderr);sys.exit(2)
