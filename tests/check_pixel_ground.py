"""Existing Pixel API35 r59 opt-in ground proof. No source/mock substitutes."""
import argparse
import json
import math
import re
import sys
from pathlib import Path
from check_pixel_relief import GAME, png_crop

PREFIX="DEBUG:SCRIPT: EON ANDROID GROUND "
def verify(lines,pid,after,phase_after,phase,owner):
    rows=[]
    for no,raw in enumerate(lines,1):
        m=GAME.fullmatch(raw.rstrip())
        if no<=after or not m or int(m[1])!=pid:continue
        msg=m[2]
        if "EON MATERIAL SOURCE FALLBACK" in msg or re.search(r"ERROR:(?:SCRIPT|GUI|RESOURCE|RENDER|GRAPHICS|CRASH)",msg):
            raise ValueError(msg)
        if msg.startswith(PREFIX):
            a=msg[len(PREFIX):].split()
            if len(a)==10 and a[0]=="RETURN":
                rows.append((no,a[0],a[1:]))
            elif len(a)<2 or a[0] not in ("READY","BAKE","PRESENT") or a[1] not in ("center","pan"):
                raise ValueError(f"bad ground marker: {a}")
            else:rows.append((no,a[0],a[1:]))
    if owner.get("pid")!=pid or owner.get("seed")!=87867631 or owner.get("bindings")!=[1,1,1]:
        raise ValueError("not the already verified dual texture owner")
    def one(name,phase,size):
        matches=[(no,a) for no,k,a in rows if k==name and a[0]==phase]
        if len(matches)>1:raise ValueError(f"duplicate {phase} {name}")
        if not matches:return None
        no,a=matches[0]
        if len(a)!=size:raise ValueError(f"bad {phase} {name}: {a}")
        return no,a
    def actual(which):
        ready=one("READY",which,25)
        if ready is None:return None
        no,a=ready
        seed,year,serial=map(int,a[1:4])
        cx,cz,corners,removed,vertices,land,modules,points,invalid=map(int,a[5:14])
        gap,x,z,lzoom,yaw,pitch,aspect,lift,bed,material,normal=map(float,a[14:])
        if not all(map(math.isfinite,(gap,x,z,lzoom,yaw,pitch,aspect,lift,bed,material,normal))):
            raise ValueError("nonfinite ground data")
        if (seed,year,a[4])!=(87867631,owner["year"],owner["world_stamp"]) or serial<=owner["present_serial"]:
            raise ValueError("ground changed paused owner or stale serial")
        if a[23:]!=[owner["material_handle"],owner["normal_handle"]] or material<=0 or normal<=0 or material==normal:
            raise ValueError("ground lost material pair")
        if not(0<corners<=146*146 and removed>0 and vertices>0 and vertices%3==0 and 0<land<=145*145
               and modules>0 and points==modules*32 and invalid==0 and 0<=gap<=.09):
            raise ValueError("missing actual smooth mesh or rooted dry footing")
        if not(math.isclose(lzoom,1.52,abs_tol=1e-6) and 1<=aspect<=1.46+1e-6
               and abs(yaw-math.pi*5/16)<1e-6 and abs(pitch-math.pi/16)<1e-6 and lift>0 and bed>0):
            raise ValueError("invalid r59 anchored ground pose")
        if which=="center":
            if (cx,cz,x,z)!=(0,0,0,0) or abs(lift-bed)>1e-4:
                raise ValueError("center not supported at selected point")
        elif not(cx==1 and cz==0 and x>50 and abs(z)<5):
            raise ValueError("pan did not cross to the new loaded chunk")
        bake=one("BAKE",which,4);present=one("PRESENT",which,4)
        if bake and (bake[0]<=no or bake[1]!=a[:4]):
            raise ValueError("unmatched ground bake")
        if present and (not bake or present[0]<=bake[0] or present[1]!=a[:4]):
            raise ValueError("unmatched ground presentation")
        if present is None:return None
        return dict(phase=which,seed=seed,year=year,serial=serial,stamp=a[4],cx=cx,cz=cz,
            corners=corners,removed_side_quads=removed,vertices=vertices,land=land,modules=modules,
            footing_points=points,missing_or_invalid_footing=invalid,max_footing_top_overlap=gap,
            camera=dict(x=x,z=z,lzoom=lzoom,yaw=yaw,pitch=pitch,aspect=aspect,surface_y=lift,bed=bed),
            material_handle=a[23],normal_handle=a[24],ready_line=no,present_line=present[0])
    center=actual("center")
    if center is None:return None
    if phase=="center":
        if any(a[0]=="pan" or k=="RETURN" for _,k,a in rows):raise ValueError("pan or return preceded center capture")
        if center["ready_line"]<=phase_after:raise ValueError("stale center")
        return {"pid":pid,"center":center}
    pan=actual("pan")
    if pan is None:return None
    if not(center["present_line"]<=phase_after<pan["ready_line"] and pan["serial"]>center["serial"] and
           pan["modules"]==center["modules"] and pan["camera"]["yaw"]==center["camera"]["yaw"] and
           pan["camera"]["pitch"]==center["camera"]["pitch"] and pan["camera"]["aspect"]==center["camera"]["aspect"]):
        raise ValueError("pan did not preserve anchor and rooted modules")
    report={"pid":pid,"center":center,"pan":pan}
    ret=[(no,a) for no,k,a in rows if k=="RETURN"]
    if len(ret)>1:raise ValueError("duplicate ground return")
    if ret:
        no,a=ret[0]
        if no<=pan["present_line"] or a[:3]!=["87867631",str(owner["year"]),owner["world_stamp"]] or a[7:]!=[owner["material_handle"],owner["normal_handle"]]:
            raise ValueError("ground return changed paused owner or texture pair")
        x,z,yaw,pitch=map(float,a[3:7])
        if not(all(map(math.isfinite,(x,z,yaw,pitch))) and x>50 and abs(z)<5):
            raise ValueError("bad returned ground coordinates")
        report["actual_return"]={"line":no,"x":x,"z":z,"yaw":yaw,"pitch":pitch}
    return report

def finalize(report,returned,ground,panned):
    c,p=report["center"],report["pan"]
    if returned["pid"]!=report["pid"] or returned["phase"]!="return" or returned["bindings"]!=[1,1,1] or (
        returned["seed"],returned["year"],returned["world_stamp"],returned["material_handle"],returned["normal_handle"]
        )!=(p["seed"],p["year"],p["stamp"],p["material_handle"],p["normal_handle"]) or returned["present_serial"]<=p["serial"]:
        raise ValueError("return was not the proved paused owner with the same paired handles")
    actual=report["actual_return"]
    yaw,pitch,zoom,aspect,alpha=map(float,returned["camera"])
    if abs(yaw-actual["yaw"])>1e-6 or abs(pitch-actual["pitch"])>1e-6:
        raise ValueError("returned texture presentation did not match the actual orbit")
    if not(abs(yaw-c["camera"]["yaw"])>.017 and abs(pitch-c["camera"]["pitch"])<.02 and zoom==1 and alpha==0):
        raise ValueError("return did not preserve the panned orbit")
    a,pa,ha=png_crop(ground);b,pb,hb=png_crop(panned)
    ae=sum(x!=y for x,y in zip(pa,pb))
    if a!=b or len(pa)!=len(pb) or min(len(set(pa)),len(set(pb)))<64 or ae==0:
        raise ValueError("missing actual distinct center and pan screenshots")
    report.update(return_serial=returned["present_serial"],return_camera=returned["camera"],
                  ground_png_sha256=ha,panned_png_sha256=hb,crop_ae=ae,crop_pixels=len(pa))

def self_test():
    owner=dict(pid=101,seed=87867631,year=224,world_stamp="deadbeef",material_handle="7",normal_handle="9",bindings=[1,1,1],present_serial=8)
    def line(msg,pid=101):return f"12-24 10:00:00.001 {pid} 111 D defold : {PREFIX}{msg}"
    c=[line("READY center 87867631 224 20 deadbeef 0 0 21316 16989 256062 21025 5 160 0 0 0 0 1.52 .9817477 .19634954 1.46 24.01 24.01 7 9"),
       line("BAKE center 87867631 224 20"),line("PRESENT center 87867631 224 20")]
    p=[line("READY pan 87867631 224 50 deadbeef 1 0 21291 18420 254118 21025 5 160 0 0 77.7 0 1.52 .9817477 .19634954 1.46 20.82 20.81 7 9"),
       line("BAKE pan 87867631 224 50"),line("PRESENT pan 87867631 224 50")]
    assert verify(c,101,0,0,"center",owner)
    assert verify(c+p,101,0,3,"pan",owner)
    assert verify(c+p[:-1],101,0,3,"pan",owner) is None
    for rows,pid,after,phase,entry in (
        (c+p,102,3,"pan",owner),(c+p,101,0,"pan",owner),(c+p+[p[-1]],101,3,"pan",owner),
        ([c[0].replace(" deadbeef "," badbeef "),*c[1:],*p],101,3,"pan",owner),
        ([c[0].replace(" 21316 16989 "," 21316 0 "),*c[1:]],101,0,"center",owner),
        ([c[0].replace(" 160 0 "," 160 1 "),*c[1:]],101,0,"center",owner),
        ([c[0].replace(" 24.01 24.01 "," 24.01 23.01 "),*c[1:]],101,0,"center",owner),
        ([c[0].replace(" 7 9"," 7 8"),*c[1:]],101,0,"center",owner),
        (c+[p[0],p[2],p[1]],101,3,"pan",owner)):
        try:verify(rows,pid,0,after,phase,entry)
        except ValueError:pass
        else:raise AssertionError("contradictory ground evidence accepted")
    r=line("RETURN 87867631 224 deadbeef 77.7 0 1.07652953 .19549056 7 9")
    report=verify(c+p+[r],101,0,3,"pan",owner)
    returned=dict(owner,phase="return",present_serial=99,camera=["1.07652953",".19549056","1","1","0"])
    actual_crop=globals()["png_crop"]
    try:
        # Only a parser unit test: real captures are mandatory in the CI route.
        globals()["png_crop"]=lambda path: ((2400,1080,0,0,100,100),list(range(100)) if path=="a" else list(range(1,101)),path)
        finalize(report,returned,"a","b")
        assert report["crop_ae"]==100 and report["return_serial"]==99
        for bad in (dict(returned,world_stamp="deadbeef1"),dict(returned,camera=["1.05",".19549056","1","1","0"]),
                    dict(returned,material_handle="77"),dict(returned,present_serial=49)):
            try:finalize(report,bad,"a","b")
            except ValueError:pass
            else:raise AssertionError("bad returned owner or camera accepted")
    finally:globals()["png_crop"]=actual_crop
    for bad in (r.replace(" deadbeef "," badbeef "),r.replace(" 7 9"," 7 8"),r.replace(" 77.7 "," 0 ")):
        try:verify(c+p+[bad],101,0,3,"pan",owner)
        except ValueError:pass
        else:raise AssertionError("bad actual return marker accepted")
    print("Pixel ground gate self-test passed")

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--self-test",action="store_true")
    parser.add_argument("phase",nargs="?",choices=("center","pan"))
    parser.add_argument("log",nargs="?")
    parser.add_argument("pid",nargs="?",type=int)
    parser.add_argument("after",nargs="?",type=int)
    parser.add_argument("phase_after",nargs="?",type=int)
    parser.add_argument("owner",nargs="?")
    parser.add_argument("--return-and-images",nargs=3)
    args=parser.parse_args()
    if args.self_test:self_test();return 0
    try:
        owner=json.loads(Path(args.owner).read_text())
        report=verify(Path(args.log).read_text(errors="replace").splitlines(),args.pid,args.after,args.phase_after,args.phase,owner)
        if report is None:return 1
        if args.return_and_images:
            returned,g,p=args.return_and_images
            finalize(report,json.loads(Path(returned).read_text()),g,p)
        print(json.dumps(report,indent=2));return 0
    except (ValueError,KeyError,OSError) as exc:
        print(f"Invalid native ground evidence: {exc}",file=sys.stderr);return 2

if __name__=="__main__":sys.exit(main())
