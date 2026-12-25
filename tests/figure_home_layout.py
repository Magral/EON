"""Font-metric layout audit, not a simulator screenshot.
    luajit tests/figure_home_year.lua | python tests/figure_home_layout.py
"""
from math import ceil
from pathlib import Path
import sys
from PIL import ImageFont

font=ImageFont.truetype(str(Path(__file__).resolve().parents[1]/'assets/fonts/eon_ui.ttf'),18)
scale=.53*1.3
metrics=font.getmetrics()
# Round every glyph up, add 1px per glyph (no kerning bonus); add 2px per
# line. This bounds the wrapped height conservatively relative to this font.
def measured(text):
    return sum(ceil(font.getlength(c))+1 for c in text)*scale
def lines(text,w,measure=measured):
    out=[]
    for word in text.split():
        if not out or measure(out[-1]+' '+word)>w:out.append(word)
        else:out[-1]+=' '+word
    assert all(measure(l)<=w for l in out)
    return out
stories=[];layout=None
for line in sys.stdin:
    if line.startswith("LAYOUT\t"):
        _,body,n=line.strip().split("\t");layout=(body,int(n))
    if line.startswith("HOME\t"):
        assert layout
        stories.append((*layout,line.strip().split("\t",6)[6]));layout=None
assert len(stories)==3
print('TTF',font.getname(),'ascent/descent',metrics,'scaled',scale)
for w in (960,1200):
    detail=min(1100,w-2*max(14,w*.018))*.5
    for i,(body,labels,story) in enumerate(stories,1):
        split={'grazer_upright':'grazer','grazer_hump':'grazer','burrow_upright':'grazer',
               'plant_mobile_frond':'frond','fern_branch_walker':'frond'}.get(body,'unsplit')
        if detail<438:split='unsplit'
        for mode,wrap in [('unsplit',detail-35),('grazer',detail*.51-18),('frond',detail*.448-18)]:
            # Also stress all three possible life labels (birth/adult/death)
            # and each column so a new body isn't assumed to match today's.
            for tags in sorted({labels,3}):
                top=250 if mode=='unsplit' else 143+max(tags,1)*15
                rows=lines(story,wrap)
                height=ceil(len(rows)*(sum(metrics)+2)*scale)
                clearance=327-15-top-height
                print(w,i,mode,'current' if (split,labels)==(mode,tags) else 'stress',
                      'labels',tags,'lines',len(rows),'height',height,'clearance',clearance)
                assert clearance>=4,(w,i,mode,tags,clearance)
                if (split,labels)==(mode,tags):
                    real=lines(story,wrap,lambda t:font.getlength(t)*scale)
                    h=ceil(len(real)*sum(metrics)*scale)
                    print('FreeType',w,i,'lines',len(real),'height',h,'clearance',327-15-top-h)
