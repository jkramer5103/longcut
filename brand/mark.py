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
# Marke im 108er-Raster des Android-Symbols. Der Weg schwingt parallel zum runden Rand um die Raute herum.
L='M31 29H46V44A19 19 0 0 0 65 63H67L78 70.5L67 78H65A34 34 0 0 1 31 44Z'
D='M66 30L76 43L66 56L56 43Z'
def mark(fg,k=1.68,x=50,y=50):
    # Mitte des Zeichens optisch bei (54, 54)
    return f'<g transform="translate({x-54*k:.2f} {y-54*k:.2f}) scale({k})" fill="{fg}" stroke="{fg}" stroke-width="2.4" stroke-linejoin="round"><path d="{L}"/><path d="{D}"/></g>'
def svg(w,h,b,bg=None):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">'+(f'<rect width="{w}" height="{h}" fill="{bg}"/>' if bg else '')+b+'</svg>'
W,x=word('Longcut',92,116,81)
lock=lambda fg:mark(fg)+f'<path d="{W}" fill="{fg}"/>'
if __name__=='__main__':
    out={'mark.svg':svg(100,100,mark(I)),'mark-dark.svg':svg(100,100,mark(Y)),'icon.svg':svg(512,512,mark(I,5.9,256,256),Y),
     'wordmark-light.svg':svg(round(x)+4,100,lock(I)),'wordmark-dark.svg':svg(round(x)+4,100,lock(Y))}
    for k,v in out.items(): open(k,'w').write(v)
