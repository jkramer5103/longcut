from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
f=instantiateVariableFont(TTFont('NationalPark.ttf'),{'wght':800})
gs,cm=f.getGlyphSet(),f.getBestCmap()
def word(t,size,x,y,track=-.012):
    s=size/f['head'].unitsPerEm;p=SVGPathPen(gs,ntos=lambda v:f'{v:.1f}'.rstrip('0').rstrip('.'))
    for c in t:
        g=gs[cm[ord(c)]];g.draw(TransformPen(p,(s,0,0,-s,x,y)));x+=g.width*s+track*size
    return p.getCommands(),x
Y,I='#FFCB1F','#15181A'
# Marke im 96er-Raster: Pfosten 28 breit, Schild 34 hoch, Spitze 0,28·h … optisch auf 17 verlängert
def mark(fg,hole,r=5):
    d='M14 10H42V54H71L88 71.5L71 89H14Z'
    return f'<path d="{d}" fill="{fg}" stroke="{fg}" stroke-width="{r}" stroke-linejoin="round"/><path d="M28 21L36.5 32L28 43L19.500 32Z" fill="{hole}"/>'
def svg(w,h,b,bg=None):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">'+(f'<rect width="{w}" height="{h}" fill="{bg}"/>' if bg else '')+b+'</svg>'
W,x=word('Longcut',92,116,81)
lock=lambda fg,hole:mark(fg,hole)+f'<path d="{W}" fill="{fg}"/>'
if __name__=='__main__':
    out={'mark.svg':svg(100,100,mark(I,Y),None),'mark-dark.svg':svg(100,100,mark(Y,I)),'icon.svg':svg(512,512,f'<g transform="translate(92 86) scale(3.35)">{mark(I,Y)}</g>',Y),
     'wordmark-light.svg':svg(round(x)+4,100,lock(I,Y)),'wordmark-dark.svg':svg(round(x)+4,100,lock(Y,I))}
    for k,v in out.items(): open(k,'w').write(v)
    t=f'<rect width="1300" height="420" fill="#EDF0EA"/><rect y="210" width="1300" height="210" fill="#111412"/>'
    t+=f'<g transform="translate(40 55)">{lock(I,Y)}</g><g transform="translate(40 265)">{lock(Y,"#111412")}</g>'
    for i,(s) in enumerate([150,96,48,24,16]):
        X=[620,800,920,990,1035][i]
        t+=f'<g transform="translate({X} {105-s/2})"><rect width="{s}" height="{s}" rx="{s*.24}" fill="{Y}"/><g transform="translate({s*.18} {s*.168}) scale({s/153})">{mark(I,Y)}</g></g>'
        t+=f'<g transform="translate({X} {315-s/2})"><circle cx="{s/2}" cy="{s/2}" r="{s/2}" fill="{Y}"/><g transform="translate({s*.235} {s*.21}) scale({s/175})">{mark(I,Y)}</g></g>'
    open('sheet2.svg','w').write(svg(1300,420,t))
