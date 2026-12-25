"""Read an actual EON window on a private Xvfb; no replay, drawing, or substitute PNG."""
import argparse,hashlib,json,math,os,re,statistics,subprocess as sp,time,tempfile
from pathlib import Path
C={3874973:(182,'6a8da41c',960),69651375:(246,'47c75b3a',1200),87867631:(492,'00d8e75c',1200),20841071:(627,'046d14b7',1200),1466206:(150,'6095d7b7',1200)}
def sh(*args):return sp.check_output(args,text=True,timeout=12).strip()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def frame(line):
    a=line.partition("PROOF FRAME ")[2].split("|",15)
    assert len(a)==16,line
    actions={}
    for b in a[15].strip().split(","):
        if b:
            k,x,y=b.rsplit(":",2);actions[k]=(int(x),int(y))
    return dict(seed=int(a[0]),year=int(a[1]),season=int(a[2]),view=a[3],record=int(a[4]),person=a[5],prose=a[6],gallery=a[7],archive=a[8],stamp=a[9],w=int(a[10]),h=int(a[11]),resident=a[12],colony=a[13],extra=a[14],actions=actions)
def ready(r,seed,checkpoint=False):
    year,stamp,width=(150,'35f6f5c8',1200) if checkpoint else C[seed]
    assert (r['seed'],r['year'],r['season'],r['stamp'],r['w'],r['h'])==(seed,year,1,stamp,width,540),r
def mature_pixels(png,marker,width,height,source):
    # Match the user's actual painted facades against the real window, not a
    # substitute composition. Ignore transparent padding and nearer house
    # quads. A/B have several examples; C occurs only on the unique central lot.
    prefix='mature:r29:pastoral:9:';assert marker.startswith(prefix),marker
    rows=[];assets={};raw=sp.check_output(['convert',str(png),'-depth','8','rgb:-'],timeout=12)
    assert len(raw)==width*height*3
    for k,h,signature in [('a',145,'1cda595dfd3f178d2d2aad482cf053799b60749bb05e57041642b71e6c17298c'),('b',137,'3ccc0515d79371e4c777da88fc2aa007cf74dd4b8b9dd048d660ede271e2d5c3'),('c',205,'ff67e3284fca44b3a06f7ae6ccebe2320d113ad2224dc6e6b95b095f89a55b14')]:
        f=source/f'mature_home_{k}.png';assert sha(f)==signature,(k,f)
        pixels=sp.check_output(['convert',str(f),'-depth','8','rgba:-'],timeout=12)
        assert len(pixels)==256*h*4;assets[k]=(pixels,h)
    for spec in marker[len(prefix):].split(';'):
        idx,k,x,y,w,h=spec.split(',');x,y,w,h=map(float,(x,y,w,h))
        rows.append((int(idx),k,x-w/2,height-y-h/2,w,h))
    assert sorted((i,k) for i,k,*_ in rows)==list(enumerate('cbababaaa',1))
    best={}
    for j,(idx,k,x,y,w,h) in enumerate(rows):
        pix,sh=assets[k];pairs=[]
        for iy in range(math.ceil(y+.08*h),math.floor(y+.88*h)):
            for ix in range(math.ceil(x+.06*w),math.floor(x+.94*w)):
                if any(xx<=ix+.5<xx+ww and yy<=iy+.5<yy+hh for _,_,xx,yy,ww,hh in rows[j+1:]):continue
                off=4*(int((iy+.5-y)*sh/h)*256+int((ix+.5-x)*256/w))
                if pix[off+3]<230:continue
                t=(iy*width+ix)*3
                pairs.append((sum(pix[off:off+3])/3,sum(raw[t:t+3])/3))
        if len(pairs)<45:continue
        av,bv=map(statistics.mean,zip(*pairs));aa=sum((u-av)**2 for u,v in pairs);bb=sum((v-bv)**2 for u,v in pairs)
        if min(aa,bb)<25*len(pairs):continue
        corr=sum((u-av)*(v-bv) for u,v in pairs)/math.sqrt(aa*bb)
        if k not in best or corr>best[k]['correlation']:best[k]={'lot':idx,'pixels':len(pairs),'correlation':round(corr,4)}
    assert set(best)==set('abc') and all(v['correlation']>.55 for v in best.values()),best
    return {'atlas':'civic_mature_homes','matched_visible_plates':best,'lot_draw_order':[r[0] for r in rows]}
def shell_pixels(png,info,width,height):
    # A real screenshot must contain both coloured feet and the water
    # visible in the measured transparent passage. Sample well inside the
    # corresponding source-alpha rectangles, not the antialiased outline.
    cx,cy,w,h,mirror=info
    assert 130<w<210 and 60<h<105 and mirror in (-1,1),info
    raw=sp.check_output(["convert",str(png),"-colorspace","sRGB","-depth","8","rgb:-"],timeout=12)
    assert len(raw)==width*height*3
    def sample(rect):
        x0,y0,x1,y1=rect
        if mirror<0:x0,x1=1-x1,1-x0
        left,right=round(cx-w*.5+x0*w),round(cx-w*.5+x1*w)
        top,bottom=round(height-cy-h*.5+y0*h),round(height-cy-h*.5+y1*h)
        assert 0<=left<right<=width and 0<=top<bottom<=height and (right-left)*(bottom-top)>=25
        pix=[raw[(y*width+x)*3:(y*width+x)*3+3] for y in range(top,bottom) for x in range(left,right)]
        return dict(crop=[left,top,right,bottom],pixels=len(pix),
                    median_rgb=[statistics.median([p[k] for p in pix]) for k in range(3)],
                    median_red_blue=statistics.median([p[0]-p[2] for p in pix]),
                    median_red_green=statistics.median([p[0]-p[1] for p in pix]))
    left=sample((.15,.80,.24,.87));right=sample((.76,.80,.84,.87));gap=sample((.39,.80,.61,.90))
    assert gap["median_red_blue"]<-8 and all(p["median_red_blue"]>25 and p["median_red_green"]>4 and
        p["median_red_blue"]-gap["median_red_blue"]>25 for p in (left,right)),(left,right,gap)
    return dict(atlas="civic_shell_canopy",flipbook="aquatic_shell_canopy",material="civic_shell_contact",
                source_sha256="3be1e09bb750424ab1be482fe9266da6c2fd6ae1b4ba4f70462ff3c13c9c8ae7",
                alpha_raw_sha256="a53c4e664814021c30892013a3b412e6f2118faebbade93b6fdd58f5e4309dc7",
                source_resolution=[512,249],settlement="settlement_5",species="filter_feeder_s12",
                body="filter_branch_upright",lots=9,primary_frame=list(info),feet=[left,right],open_water=gap)

def ground_contexts(lines):
    return [tuple(map(int,line.split("PROOF CONTINUOUS GROUND CONTEXT ",1)[1].split()))
            for line in lines if "PROOF CONTINUOUS GROUND CONTEXT " in line]

def ground_ready(lines):
    ready=[line.split("PROOF CONTINUOUS GROUND READY ",1)[1].split()
           for line in lines if "PROOF CONTINUOUS GROUND READY " in line]
    if not ready:return None
    assert len(ready)==1 and len(ready[0])==18,ready
    a=ready[0]
    assert list(map(int,a[:4]))==[3874973,182,101,147] and a[4]=='6a8da41c',a
    corners,removed,vertices,land,resident=map(int,a[5:10])
    assert (corners,removed,vertices,land)==(8131,5227,201462,18874) and resident>=1371,a
    x,z,lzoom,yaw,pitch,aspect,surface,bed=map(float,a[10:])
    assert all(map(math.isfinite,(x,z,lzoom,yaw,pitch,aspect,surface,bed))) and abs(x)<1e-8 and abs(z)<1e-8 and abs(lzoom-2.45)<1e-8,a
    assert abs(pitch-math.radians(-56.25))<2e-6 and abs(math.sin(yaw-math.radians(-78.75)))<2e-6 and math.cos(yaw-math.radians(-78.75))>.999999,a
    assert 1.0<=aspect<=1.460001 and bed>0 and abs(surface-bed)<1e-5,a
    assert ground_contexts(lines)==[(3874973,182,97,0),(3874973,182,101,1)],ground_contexts(lines)
    return dict(config="eon.qa_continuous_ground_r101=1",scope="disposable proof context r101 only",
                seed=3874973,year=182,region=101,history=147,stamp=a[4],ctx_flag=1,r97_ctx_flag=0,
                corners=corners,removed_sides=removed,vertices=vertices,land=land,resident_vertices=resident,
                camera=dict(x=x,z=z,lzoom=lzoom,yaw=yaw,pitch=pitch,aspect=aspect,surface_y=surface,bed=bed))

def one(exe,out,tmp,seed,head,tree,relief_proof=False,checkpoint=None,continuous_ground_proof=False,hazard_detail_proof=False):
    year,stamp,width=(150,'35f6f5c8',1200) if checkpoint else C[seed]
    label=f"{seed}-famine" if checkpoint else str(seed)
    d=tmp/label;d.mkdir();log=out/f"{label}-ui.log";prep=out/f"{label}-prepare.log"
    # Defold 1.14.1 GetApplicationSupportPath creates only the app child.
    # An explicit XDG_DATA_HOME must already exist, including for crash init.
    for folder in (d/'data',d/'cache'):
        folder.mkdir(mode=0o700)
    env=dict(os.environ,DM_SAVE_HOME=str(d),HOME=str(d),XDG_DATA_HOME=str(d/'data'),XDG_CACHE_HOME=str(d/'cache'),LIBGL_ALWAYS_SOFTWARE='1')
    argv=[str(exe),f'--config=display.width={width}','--config=display.height=540','--config=display.high_dpi=0']
    if checkpoint:
        # Same actual bytes saved by this already-existing normal path. Only
        # the disposable proof home differs; no world generation/step/choice.
        original=tmp/str(seed)
        assert seed==69651375 and checkpoint.name=='eon_proof_famine' and checkpoint.is_file()
        assert checkpoint==next(original.rglob('eon_proof_famine'))
        canonical=d/checkpoint.relative_to(original).with_name('eon_world')
        canonical.parent.mkdir(parents=True,exist_ok=True)
        canonical.write_bytes(checkpoint.read_bytes())
        assert sha(canonical)==sha(checkpoint)
    else:
        try:
            with prep.open('w') as f: sp.run(argv+['--config=eon.qa_make_save=1',f'--config=eon.qa_seed={seed}'],env=env,cwd=exe.parent,stdout=f,stderr=sp.STDOUT,timeout=420 if seed==20841071 else 270,check=True)
        except (sp.CalledProcessError,sp.TimeoutExpired):
            print(prep.read_text(errors='replace')[-6000:],flush=True)
            raise
        s=prep.read_text(errors='replace'); expected=f'OUTCOME NORMAL FIRST {seed} {year} sustainable 75 39 22 046d14b7' if seed==20841071 else f'TWO-WORLDS OK {seed} {year} '
        assert expected in s and 'PROOF SAVE OK' in s and 'ERROR:SCRIPT' not in s,s[-2500:]
        if seed==69651375:
            assert s.count('FAMINE EXISTING STOP 69651375 150 12 10 40 35f6f5c8')==1
    saves=list(d.rglob('eon_world'));assert len(saves)==1,saves
    before=sha(saves[0])
    rows=lambda:log.read_text(errors='replace').splitlines()
    order=[]; seen_pixels=set()
    with log.open('w') as output:
        # Enable only within this disposable native verification, not the game default.
        ui_argv=argv+(['--config=eon.experimental_material_field=1','--config=eon.qa_material_probe=1'] if seed==3874973 else [])
        if relief_proof and seed==3874973:
            ui_argv+=['--config=eon.experimental_relief_field=1','--config=eon.qa_relief_probe=1']
        if continuous_ground_proof and seed==3874973:
            ui_argv+=['--config=eon.qa_continuous_ground_r101=1']

        p=sp.Popen(ui_argv,env=env,cwd=exe.parent,stdout=output,stderr=sp.STDOUT)
        def until(fn,desc,seconds=40):
            limit=time.monotonic()+seconds
            while time.monotonic()<limit:
                lines=rows()
                assert p.poll() is None and not any('ERROR:SCRIPT' in x or 'ERROR:GUI' in x for x in lines),lines[-15:]
                result=fn(lines)
                if result:return result
                time.sleep(.15)
            raise AssertionError((desc,rows()[-20:]))
        def current(lines):
            hit=next((x for x in reversed(lines) if 'PROOF FRAME ' in x),None)
            if hit:
                r=frame(hit);ready(r,seed,checkpoint is not None);return r
        try:
            r=until(current,'no verified initial frame',100)
            ids=sh('xdotool','search','--onlyvisible','--all','--pid',str(p.pid),'--name','^EON$').split()
            # Cross-check both the PID and the actual window title, fail closed.
            ids=[i for i in ids if sh('xdotool','getwindowpid',i)==str(p.pid) and sh('xdotool','getwindowname',i)=='EON']
            assert len(ids)==1,ids
            wid=ids[0];geom=sh('xdotool','getwindowgeometry','--shell',wid)
            assert f'WIDTH={width}\n' in geom+'\n' and 'HEIGHT=540\n' in geom+'\n',geom
            sh('xdotool','windowfocus','--sync',wid)
            def tap(action):
                nonlocal r
                assert sh('xdotool','getwindowfocus')==wid,(action,'lost focus')
                x,y=r['actions'][action]; assert 0<=x<width and 0<y<=540
                # A press/release in one slow software-rendered frame can
                # disappear before Defold sees the pressed action. Hold a
                # genuine X11 mouse button across frames, release even on failure.
                # Two successive filter buttons can share the same centre;
                # xdotool --sync waits for motion that will never occur.
                sh('xdotool','mousemove','--window',wid,str(x),str(540-y))
                time.sleep(.25)
                start=len(rows())
                sh('xdotool','mousedown','1')
                try:
                    time.sleep(.30)
                finally:
                    sh('xdotool','mouseup','1')
                def changed(lines):
                    tail=lines[start:];hits=[i for i,t in enumerate(tail) if 'PROOF HIT ' in t]
                    if not hits:return None
                    assert len(hits)==1 and tail[hits[0]].endswith('PROOF HIT '+action),tail
                    return current(tail[hits[0]+1:])
                r=until(changed,action);order.append(action)
            def snapshot(scene,expected_duplicate=False,evidence=None,shell=None,ground=None):
                time.sleep(.65); assert current(rows())==r and sh('xdotool','getwindowfocus')==wid
                # A zero exit without a new PNG must not reuse a preceding scene.
                png=tmp/f"{seed}-{scene}-screen.png"
                assert not png.exists(),png
                sp.run(['import','-window',wid,str(png)],check=True,timeout=12)
                assert png.is_file() and png.stat().st_size>0,('missing fresh frame',scene)
                assert sh('identify','-format','%wx%h',str(png))==f'{width}x540'
                assert sh('identify','-format','%k',str(png)).isdigit() and int(sh('identify','-format','%k',str(png)))>64,'uniform or empty game capture'
                pixels=sh('identify','-format','%#',str(png))
                assert re.fullmatch('[a-fA-F0-9]{64}',pixels) and (expected_duplicate or pixels not in seen_pixels),'same pixels as preceding distinct UI scene'
                seen_pixels.add(pixels)
                assert current(rows())==r and sha(saves[0])==before,'read changed UI or serialized world'
                meta=dict(candidate_commit=head,candidate_tree=tree,seed=seed,year=year,season=1,
                          world_stamp=stamp,save_before=before,save_after=sha(saves[0]),actions=list(order),scene=scene,
                          view=r['view'],current_chapter=r['record'],person=r['person'],png_sha256=sha(png),scene_flags={k:r[k] for k in ("prose","gallery","archive","resident","colony","extra")},
                          proof=('Defold Linux Xvfb; 16 ordinary Turn API stops, 9 explicit earlier observe choices, cold restored pending natural recovery; no decision or clock action during capture' if seed==1466206 else 'Defold Linux Xvfb; ordinary Turn API staged simulation with explicit decisions, 75 saved stops, cold restored first outcome and real read-only UI actions' if seed==20841071 else 'Defold Linux Xvfb; normal Turn API bootstrap, fresh process and real UI clicks from saved stop' if seed!=87867631 else 'Defold Linux Xvfb; seeded ecological/paid-project fixture, normal project turn, cold restored and real read-only UI clicks'))
                if checkpoint:
                    meta['proof']='Defold Linux Xvfb; existing y246 fixture pass, natural Turn 12, pending event 10 saved before original observe; cold restored identical bytes into isolated proof home; no choice or clock action during capture'
                    meta['checkpoint_source']={'seed':69651375,'turn':12,'event':10,'region':40,'save_sha256':sha(checkpoint),
                            'final_fixture_year':246,'final_fixture_stamp':'47c75b3a'}
                    assert meta['checkpoint_source']['save_sha256']==before
                if scene=='mature-r29-dwellings':
                    meta['housing_native']=mature_pixels(png,r['extra'],width,540,out.parent/'eon-linux-two-proof-src/hybrid/civic_art')
                if evidence is not None:meta['material_native']=evidence
                if shell is not None:meta['shell_native']=shell_pixels(png,shell,width,540)
                if ground is not None:meta['ground_native']=ground
                assert before==meta['save_after']
                export=out/f"{seed}-{scene}.png";export.write_bytes(png.read_bytes())
                (out/f"{seed}-{scene}-manifest.json").write_text(json.dumps(meta,ensure_ascii=False,indent=2))

            if checkpoint:
                # The ordinary loader opens a pending sign. No forced modal,
                # clicks, no read changing the exact serialized world.
                def rich_famine(lines):
                    k=current(lines)
                    return k if k and k['view']=='map' and k['extra']=='creator-famine:10:r40:settlement_1:grazer_hump:4:0:49.4' else None
                r=until(rich_famine,'no witnessed natural famine composition',120)
                assert all('creator_choice_10_'+v in r['actions'] for v in ('relief','conserve','observe'))
                assert not order and before==sha(checkpoint)==sha(saves[0])
                snapshot('creator-natural-famine')
                assert not order and before==sha(checkpoint)==sha(saves[0])
                return

            if seed==1466206:
                # Restore the actual pending tenth sign. The observer checks
                # native storm/plant/habitat nodes and all three action prices.
                def rich(lines):
                    k=current(lines)
                    return k if k and k['view']=='map' and k['extra']=='creator-recovery:10:r110:storm4/149:spore_fern:producer' else None
                r=until(rich,'no witnessed natural recovery composition',120)
                assert all('creator_choice_10_'+v in r['actions'] for v in ('restore','adapt','observe'))
                assert not order and sha(saves[0])==before
                snapshot('creator-natural-recovery')
                assert not order and sha(saves[0])==before
                return

            if seed==20841071:
                # The staged ordinary world is already stopped at a genuine
                # first outcome. No clock/action injection in the observer.
                assert r['view']=='outcome' and r['extra']=='outcome:first:627:sustainable:overview:4',r
                until(lambda lines:any('PROOF OUTCOME GLOBE 20841071 627 ' in t for t in lines),
                      'native outcome globe never reached ready state',120)
                r=until(current,'no verified outcome frame',40)
                snapshot('first-outcome')
                tap('outcome_achievements')
                assert r['view']=='outcome' and r['extra']=='outcome:first:627:sustainable:details:7',r
                snapshot('first-outcome-details')
                tap('outcome_achievements')
                assert r['extra']=='outcome:first:627:sustainable:overview:4' and sha(saves[0])==before,r
                tap('view_civilization')
                assert r['view']=='civilization' and 'settlement_region_29' in r['actions'],r
                tap('settlement_region_29')
                try:
                    assert r['view']=='settlement' and r['extra'].startswith('mature:r29:pastoral:9:'),r
                    snapshot('mature-r29-dwellings')
                except AssertionError:
                    # A diagnostic PNG is never a successful native proof.
                    # Keep it outside the accepted root PNG/manifest glob.
                    if r['view']=='settlement' and sh('xdotool','getwindowfocus')==wid and sha(saves[0])==before:
                        rejected=out/'rejected'/f'{seed}-mature-r29-rejected.png'
                        rejected.parent.mkdir(exist_ok=True)
                        assert not rejected.exists()
                        sp.run(['import','-window',wid,str(rejected)],check=True,timeout=12)
                        assert sh('identify','-format','%wx%h',str(rejected))==f'{width}x540'
                        print('PROOF MATURE REJECTED PNG',sha(rejected),'save',before,flush=True)
                    raise
                tap('settlement_back')
                assert r['view']=='civilization' and 'settlement_region_29' in r['actions'],r
                tap('view_outcome')
                assert r['view']=='outcome' and r['extra']=='outcome:first:627:sustainable:overview:4' and sha(saves[0])==before,r
                return

            # All captures are still real clicks from a cold restored native save.
            # A saved chapter may legitimately restore directly into history;
            # only wait for the pixel bake while on the map. The exchange
            # fixture must restore its exact paid chapter, not a generic map.
            if seed==87867631 and r['view']=='history':
                assert r['record']==372,r
            else:
                assert r['view']=='map',r
                until(lambda lines: any('EON PIXEL MAP BAKED' in t for t in lines),
                      'cold map never reached ready state',100)
                r=until(current,'no verified map after bake',100)
                if seed==3874973:
                    assert r['view']=='map'
                    def proof(lines,kind,serial=None):
                        matches=[t.split('PROOF MATERIAL '+kind+' ',1)[1].split() for t in lines if 'PROOF MATERIAL '+kind+' ' in t]
                        if serial is not None:matches=[m for m in matches if m[0]==str(serial)]
                        return matches[-1] if matches else None
                    detail=until(lambda l:proof(l,'DETAIL'),'no detailed orbit material baseline',120)
                    assert detail[:2]==[str(seed),str(year)],detail
                    base_serial=int(detail[2])
                    baseline=until(lambda l:proof(l,'BAKE',base_serial),'no completed base orbit bake',20)
                    presented=until(lambda l:proof(l,'PRESENT',base_serial),'base orbit not presented',20)
                    assert baseline[1:3]==['0','0'] and baseline[-1]=='0' and presented[1:]==['0','0'],(baseline,presented)
                    assert not proof(rows(),'UPLOAD'),'experimental texture arrived before base snapshot'
                    snapshot('orbit-material-base')
                    assert not proof(rows(),'UPLOAD'),'base snapshot raced experimental material'
                    upload=until(lambda l:proof(l,'UPLOAD'),'no native geographic texture upload',150)
                    assert upload[:2]==[str(seed),str(year)] and upload[4:7]==['1024','512','1'] and float(upload[3])>0,upload
                    active_serial=int(upload[2]);handle=upload[3]
                    active=until(lambda l:proof(l,'BAKE',active_serial),'no completed field orbit bake',30)
                    shown=until(lambda l:proof(l,'PRESENT',active_serial),'field orbit not presented',30)
                    assert active[1:3]==[handle,'1'] and shown[1:]==[handle,'1'] and active[3:]==baseline[3:],(active,baseline,shown)
                    # Defold probes Vulkan at launch even when it successfully selects OpenGL.
                    # Exclude only the two observed unsupported Vulkan extension messages
                    # emitted BEFORE confirmation of the native OpenGL adapter.
                    logs=rows()
                    gl=next(i for i,t in enumerate(logs) if "Installed graphics device 'ADAPTER_FAMILY_OPENGL'" in t)
                    expected_startup={"ERROR:GRAPHICS: Vulkan instance extension 'VK_KHR_surface' is not supported",
                                      "ERROR:GRAPHICS: Vulkan instance extension 'VK_KHR_xcb_surface' is not supported"}
                    unexpected=[t for i,t in enumerate(logs)
                                if ('EON MATERIAL SOURCE FALLBACK' in t or 'ERROR:GRAPHICS' in t or 'ERROR:RENDER' in t)
                                and not (i<gl and t in expected_startup)]
                    assert not unexpected,unexpected
                    snapshot('orbit-material-field')
                    # Confirm actual changed planet pixels, not just a successful API call.
                    crops=[]
                    for scene in ('orbit-material-base','orbit-material-field'):
                        crop=tmp/f'{scene}-crop.png';sp.run(['convert',str(out/f'{seed}-{scene}.png'),'-crop','380x360+115+75','+repage',str(crop)],check=True,timeout=12);crops.append(crop)
                    diff=sp.run(['compare','-metric','AE',str(crops[0]),str(crops[1]),'null:'],text=True,stdout=sp.PIPE,stderr=sp.PIPE,timeout=12)
                    metric=re.match(r'\s*([0-9]+(?:\.[0-9]+)?)',diff.stderr)
                    assert diff.returncode in (0,1) and metric and float(metric.group(1))>3000,('material did not materially change orbit pixels',diff.stderr)
                    if relief_proof:
                        # Keep the existing native base/field pair intact and
                        # require the same exact paused orbit camera throughout.
                        def relief_log(lines,kind,serial=None):
                            marker='PROOF RELIEF '+kind+' '
                            found=[t.split(marker,1)[1].split() for t in lines if marker in t]
                            if serial is not None:found=[m for m in found if m[0]==str(serial)]
                            return found[-1] if found else None
                        def exact_camera(serial,theme):
                            q=until(lambda l:relief_log(l,'CAMERA',serial),'no exact orbit camera evidence',30)
                            assert len(q)==9 and q[1:3]==[str(seed),str(year)] and q[7]=='0' and q[8]==str(theme),q
                            # %.17g yaw, pitch, zoom, aspect, ground; lossless
                            # enough to compare the original Lua doubles.
                            return q[3:8]
                        cam=exact_camera(base_serial,0)
                        assert exact_camera(active_serial,0)==cam
                        assert not any('PROOF RELIEF UPLOAD ' in t for t in rows())
                        tail=len(rows())
                        tap('layer_temperature')
                        themed_before=until(lambda lines:proof(lines[tail:],'BAKE'),'no field-only themed bake',30)
                        assert themed_before[1:3]==[handle,'0'] and themed_before[3:6]==baseline[3:6] and themed_before[-1]=='1',themed_before
                        theme_before_serial=int(themed_before[0])
                        shown_theme=until(lambda l:proof(l,'PRESENT',theme_before_serial),'first themed bake not presented',30)
                        assert shown_theme[1:]==[handle,'0'],shown_theme
                        assert exact_camera(theme_before_serial,1)==cam
                        snapshot('orbit-temperature-field',evidence=dict(serial=theme_before_serial,material_handle=handle,normal_handle=None,theme=1,camera=cam))
                        assert not any('PROOF RELIEF ARM ' in t or 'PROOF RELIEF UPLOAD ' in t for t in rows())
                        tap('layer_biome')
                        arm=until(lambda l:relief_log(l,'ARM'),'no same-owner relief arm',30)
                        assert arm==[str(seed),str(year)],arm
                        dual=until(lambda l:relief_log(l,'UPLOAD'),'no native paired geographic texture upload',150)
                        assert len(dual)==12 and dual[:2]==[str(seed),str(year)] and len({handle,dual[3],dual[4]})==3 and min(float(dual[3]),float(dual[4]))>0,dual
                        assert dual[5:11]==['1024','512','1','1024','512','1'],dual
                        dual_serial=int(dual[2]);dual_handle=dual[3];normal_handle=dual[4]
                        baked=until(lambda l:relief_log(l,'BAKE',dual_serial),'no completed dual bake',30)
                        assert baked[1:6]==[dual_handle,normal_handle,'1','1','1'] and baked[6:]==baseline[3:],(baked,baseline)
                        shown=until(lambda l:relief_log(l,'PRESENT',dual_serial),'dual bake not presented',30)
                        assert shown[1:]==[dual_handle,normal_handle,'1','1','1'],shown
                        assert exact_camera(dual_serial,0)==cam
                        snapshot('orbit-material-relief',evidence=dict(serial=dual_serial,material_handle=dual_handle,field_only_handle=handle,normal_handle=normal_handle,theme=0,camera=cam,upload_ms=float(dual[-1]),texture_size=[1024,512,1]))
                        def crop_ae(scene_a,scene_b):
                            # Exact same interior of the planet, no side
                            # panel, header, lower buttons, or UI metrics.
                            pair=[]
                            for name in (scene_a,scene_b):
                                dst=tmp/f'{name}-relief-crop.png';sp.run(['convert',str(out/f'{seed}-{name}.png'),'-crop','380x360+115+75','+repage',str(dst)],check=True,timeout=12);pair.append(dst)
                                assert sh('identify','-format','%wx%h',str(dst))=='380x360'
                            result=sp.run(['compare','-metric','AE',str(pair[0]),str(pair[1]),'null:'],text=True,stdout=sp.PIPE,stderr=sp.PIPE,timeout=12)
                            val=re.match(r'\s*([0-9]+(?:\.[0-9]+)?)',result.stderr)
                            assert result.returncode in (0,1) and val,(result.returncode,result.stderr)
                            return int(float(val.group(1)))
                        relief_ae=crop_ae('orbit-material-field','orbit-material-relief')
                        assert relief_ae>3000,'dual normal did not change actual planet pixels'
                        tail=len(rows())
                        tap('layer_temperature')
                        themed_after=until(lambda lines:relief_log(lines[tail:],'BAKE'),'no dual themed bake',30)
                        assert themed_after[1:6]==[dual_handle,normal_handle,'0','0','0'] and themed_after[6:9]==baseline[3:6] and themed_after[-1]=='1',themed_after
                        theme_after_serial=int(themed_after[0])
                        themed_shown=until(lambda l:relief_log(l,'PRESENT',theme_after_serial),'dual themed bake not presented',30)
                        assert themed_shown[1:]==[dual_handle,normal_handle,'0','0','0'],themed_shown
                        assert exact_camera(theme_after_serial,1)==cam
                        snapshot('orbit-temperature-relief',expected_duplicate=True,evidence=dict(serial=theme_after_serial,material_handle=dual_handle,field_only_handle=handle,normal_handle=normal_handle,theme=1,camera=cam,bindings=[0,0]))
                        theme_ae=crop_ae('orbit-temperature-field','orbit-temperature-relief')
                        assert theme_ae==0,'native themed crop differs'
                        tap('layer_biome')
                        logs=rows()
                        gl=next(i for i,t in enumerate(logs) if "Installed graphics device 'ADAPTER_FAMILY_OPENGL'" in t)
                        unexpected=[t for i,t in enumerate(logs)
                                    if ('EON MATERIAL SOURCE FALLBACK' in t or 'ERROR:GRAPHICS' in t or 'ERROR:RENDER' in t)
                                    and not (i<gl and t in expected_startup)]
                        assert not unexpected and sha(saves[0])==before,unexpected
                        # Only after the strict checks, add the comparative
                        # evidence to the already freshly captured manifest.
                        manifest=out/f"{seed}-orbit-material-relief-manifest.json"
                        verified=json.loads(manifest.read_text())
                        verified['material_native'].update(crop='380x360+115+75',relief_ae=relief_ae,temperature_ae=theme_ae,
                            base_serial=base_serial,field_serial=active_serial,theme_before_serial=theme_before_serial,
                            theme_after_serial=theme_after_serial,save_invariant=True,graphics_fallback=False)
                        manifest.write_text(json.dumps(verified,ensure_ascii=False,indent=2))

                tap('view_history')
            if seed==87867631:
                if r['record']!=372:
                    if r['record']:tap('history_list')
                    tap('history_event_372')
                assert (r['view'],r['record'])==('history',372),r
                tap('history_contract_choices')
                tap('projects_close')
                assert (r['view'],r['record'])==('history',372),r
                # Scoped contract list is not the ordinary regional projects list.
                tap('view_map')
                until(lambda lines: any('EON PIXEL MAP BAKED' in t for t in lines),
                      'exchange map never reached ready state',100)
                r=until(current,'no verified map after bake',100)
                tap('projects_open')
                tap('projects_choice_card')
                assert (r['view'],r['extra'])==('map','choice:project_1:r60:372'),r
                snapshot('r60-my-choice')
                tap('projects_list')
                tap('projects_close')
                assert sha(saves[0])==before
                return
            if r['record']:tap('history_list')
            if seed==3874973:
                tap('history_filter_prologue')
                assert r['extra']=='prologue:19+55+98+118',r
                snapshot('prologue')
                if hazard_detail_proof:
                    # No seed, event, or turn change. Read the actual #98
                    # already present in the just-confirmed prologue and return.
                    tap('history_event_98')
                    assert (r['view'],r['record'],r['extra'])==('history',98,
                        'hazard-detail:98:77:3:heatwave:r56:16x8'),r
                    assert 'history_list' in r['actions'] and 'history_site' in r['actions'],r
                    snapshot('history-heatwave-detail')
                    assert sha(saves[0])==before
                    tap('history_list')
                    assert r['extra']=='prologue:19+55+98+118' and sha(saves[0])==before,r
                # Actual attained equipment of one adult; no future-era card.
                tap('view_technology')
                assert r['extra']=='equipment:lineage.civilization_1.17:163+177:r97:9',r
                snapshot('attained-epoch-equipment')
                tap('view_history')
                tap('history_filter_all')
                tap('history_filter_politics')
                for _ in range(10):
                    if 'history_event_228' in r['actions']:break
                    tap('history_older')
                tap('history_event_228')
                assert (r['view'],r['record'],r['prose'])==('history',228,'1'),r
            else:
                tap('figure_open')
                for _ in range(6):
                    if r['person'].startswith('lineage.civilization_3.'):break
                    tap('figure_next_line')
                assert r['person'].startswith('lineage.civilization_3.')
                tap('figure_member_5')
                assert r['person']=='lineage.civilization_3.5'
                tap('figure_epoch_gallery_open')
                assert (r['view'],r['person'],r['gallery'])==('history','lineage.civilization_3.5','1')
            if seed==3874973:
                snapshot('government')
                tap('history_list')
                tap('figure_open')
                for _ in range(6):
                    if r['person'].startswith('lineage.civilization_1.'):break
                    tap('figure_next_line')
                assert r['person'].startswith('lineage.civilization_1.')
                tap('figure_member_2')
                assert (r['view'],r['person'],r['archive'])==('history','lineage.civilization_1.2','1'),r
                snapshot('shelun-archive')
                tap('colony_open');tap('colony_tree');tap('figure_tree_node_2')
                assert (r['view'],r['person'],r['colony'])==('history','colony.civilization_1.settlement_2.2','r81:1>2'),r
                snapshot('nelorir-local-tree')
                tap('figure_tree_story');tap('colony_epoch')
                assert (r['view'],r['person'],r['colony'])==('history','colony.civilization_1.settlement_2.2','r81:138+147'),r
                snapshot('naran-local-gallery')
                tap('colony_epoch_back');tap('colony_origin')
                assert r['person']=='lineage.civilization_1.2' and r['archive']=='1' and r['colony']=='-',r
                # Each actual miniature is tied to a visible node, recorded
                # person/key and active shader mode. No atlas-image substitute.
                for page in (6,11,16,21,26,31):
                    tap(f'figure_member_{page}')
                tap('figure_member_35');tap('figure_tree_open')
                assert r['extra']=='thumb:lineage.civilization_1.35:1628722295',r
                snapshot('taret-tree-miniature')
                tap('figure_tree_back')
                tap('figure_member_36');tap('figure_member_41');tap('figure_member_43');tap('figure_tree_open')
                assert r['extra']=='thumb:lineage.civilization_1.43:714938123',r
                snapshot('veiun-tree-miniature')
                tap('figure_tree_back')
                tap('figure_close')
                tap('history_filter_civilization')
                # One of the existing society chapters en route to the
                # founding. No alternate world, new project, or extra turn.
                for _ in range(8):
                    if 'history_event_142' in r['actions']:break
                    tap('history_older')
                tap('history_event_142')
                assert (r['view'],r['record'],r['extra'])==('history',142,
                    'history-equipment:142:119:lineage.civilization_1.2:1837343459'),r
                assert 'history_list' in r['actions'],r
                snapshot('history-filtration-equipment')
                tap('history_list')
                for _ in range(8):
                    if 'history_event_118' in r['actions']:break
                    tap('history_older')
                tap('history_event_118');assert r['record']==118
                tap('history_site');assert r['view']=='map'
                tap('planet_framing')
                def local_plate(lines):
                    k=current(lines)
                    return k if k and k['view']=='map' and k['resident']=='r97:filter_a_risen' and 'settlement_local' in k['actions'] else None
                r=until(local_plate,'no confirmed resident on true ground at r97',150)
                snapshot('r97-surface-resident')
                if continuous_ground_proof:
                    assert ground_contexts(rows())==[(3874973,182,97,0)] and ground_ready(rows()) is None

                # Same ordinary world and saved stop, a second actual confirmed
                # local species. No separately generated miniature or new seed.
                tap('history_return');assert r['record']==118
                tap('history_list');tap('history_filter_civilization')
                for _ in range(8):
                    if 'history_event_147' in r['actions']:break
                    tap('history_older')
                tap('history_event_147');assert r['record']==147
                tap('history_site');assert r['view']=='map'
                tap('planet_framing')
                def local_nornik(lines):
                    k=current(lines)
                    return k if k and k['view']=='map' and k['resident']=='r101:burrow_upright' and 'settlement_local' in k['actions'] else None
                r=until(local_nornik,'no confirmed nornik buffer on true ground at r101',150)
                ground=until(ground_ready,'no actual uploaded continuous r101 ground') if continuous_ground_proof else None
                snapshot('r101-nornik-resident',ground=ground)
            else:
                # Preserve the accepted Reian route and frame first.
                snapshot('reian-gallery')
                tap('figure_epoch_gallery_back');tap('figure_close')
                tap('history_filter_civilization')
                for _ in range(4):
                    if 'history_event_199' in r['actions']:break
                    tap('history_older')
                tap('history_event_199')
                assert (r['view'],r['record'],r['extra'])==('history',199,
                    'succession:199:92/119/r40:180/207:198/222/r56:7887605'),r
                assert 'history_list' in r['actions'] and 'history_event_180' in r['actions'],r
                snapshot('history-succession')
                # Existing history route, no extra simulation turns. The
                # gallery and succession captures above are still first.
                tap('history_list')
                for _ in range(12):
                    if 'history_event_159' in r['actions']:break
                    tap('history_older')
                tap('history_event_159')
                assert (r['view'],r['record'])==('history',159),r
                tap('history_site');assert r['view']=='map'
                tap('planet_framing')
                def local_shell_resident(lines):
                    k=current(lines)
                    return k if k and k['view']=='map' and k['resident']=='r80:filter_branch_upright' and 'settlement_local' in k['actions'] else None
                r=until(local_shell_resident,'no confirmed ground at archived r80',150)
                tap('settlement_local')
                def shell_frame(lines):
                    k=current(lines)
                    return k if k and k['view']=='settlement' and k['extra'].startswith('aquatic-shell:r80:filter_branch_upright:9:3be1e09b:') else None
                r=until(shell_frame,'no real civic shell/static atlas readback',60)
                xyz=r['extra'].rsplit(':',1)[1].split(',')
                assert len(xyz)==5
                shell=tuple(map(float,xyz[:4]))+(int(xyz[4]),)
                snapshot('r80-aquatic-shell',shell=shell)
                assert sha(saves[0])==before

        finally:
            p.terminate()
            try:p.wait(7)
            except sp.TimeoutExpired:p.kill();p.wait()
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument("game",type=Path);a.add_argument("out",type=Path)
    a.add_argument("--continuous-ground-proof",action="store_true")
    a.add_argument("--hazard-detail-proof",action="store_true")
    a.add_argument("head");a.add_argument("tree");a.add_argument("--relief-proof",action="store_true");o=a.parse_args()
    assert re.fullmatch('[a-f0-9]{40}',o.head) and o.tree=='1102cbcd76aef0135dd65095ac62149120de3f4f'
    out=o.out.resolve();out.mkdir(parents=True,exist_ok=False)
    with tempfile.TemporaryDirectory() as t:
        for seed in C:
            one(o.game.resolve(),out,Path(t),seed,o.head,o.tree,o.relief_proof,continuous_ground_proof=o.continuous_ground_proof,hazard_detail_proof=o.hazard_detail_proof)
            if seed==69651375:
                original=Path(t)/str(seed)
                checks=list(original.rglob('eon_proof_famine')); finals=list(original.rglob('eon_world'))
                assert len(checks)==len(finals)==1 and checks[0].parent==finals[0].parent
                final_sha=sha(finals[0]); checkpoint_sha=sha(checks[0]);assert final_sha!=checkpoint_sha
                one(o.game.resolve(),out,Path(t),seed,o.head,o.tree,checkpoint=checks[0])
                assert final_sha==sha(finals[0]) and checkpoint_sha==sha(checks[0])
