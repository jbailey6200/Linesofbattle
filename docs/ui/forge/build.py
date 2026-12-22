from PIL import Image, ImageDraw, ImageFilter, ImageEnhance, ImageChops
import numpy as np, colorsys
s1=Image.open('sheet-1.png').convert('RGBA'); s2=Image.open('sheet-2.png').convert('RGBA'); old=Image.open('hud_sheet.png').convert('RGBA')
def defringe(im):
    a=np.array(im).astype(int); r,g,b,al=[a[...,i] for i in range(4)]
    m=(g>r+12)&(g>b+12); a[...,3][m]=0
    a[...,3][al<60]=0
    return Image.fromarray(a.astype('uint8'))
s1=defringe(s1); s2=defringe(s2)
def cut(s,box):
    c=s.crop(box); al=c.getchannel('A'); al=al.filter(ImageFilter.MedianFilter(9)).filter(ImageFilter.GaussianBlur(.8)); c.putalpha(ImageChops.darker(c.getchannel('A').filter(ImageFilter.MaxFilter(3)),al)); bb=c.getchannel('A').point(lambda v:255 if v>120 else 0).getbbox(); k=0 if box[1]==576 else 3; return c.crop((bb[0]+k,bb[1]+k,bb[2]-k,bb[3]-k))
def nine(im,w,h,c,k=1.0):
    # c = corner px in source, drawn k times that big
    W,H=im.size; d=round(c*k); o=Image.new('RGBA',(w,h))
    xs=[0,c,W-c,W]; ys=[0,c,H-c,H]; xd=[0,d,w-d,w]; yd=[0,d,h-d,h]
    for i in range(3):
        for j in range(3):
            p=im.crop((xs[i],ys[j],xs[i+1],ys[j+1])).resize((xd[i+1]-xd[i],yd[j+1]-yd[j]),Image.LANCZOS)
            o.paste(p,(xd[i],yd[j]))
    return o
O=Image.new('RGBA',(1024,1024))
# plate
sq=cut(s1,(1300,55,1486,215)); plate=nine(sq,249,222,34,1.35); O.paste(plate,(320,4))
# lit: brighter, gold glow
lit=Image.new('RGBA',(309,282)); m=Image.new('L',(309,282)); m.paste(plate.getchannel('A'),(30,30))
gl=m.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(9)).point(lambda v:min(255,int(v*1.5)))
lit=Image.merge('RGBA',[Image.new('L',(309,282),v) for v in (255,205,70)]+[gl])
b=plate.copy(); al=b.getchannel('A'); b=ImageEnhance.Brightness(b).enhance(1.35); b.putalpha(al); lit.alpha_composite(b,(30,30)); O.paste(lit,(4,4))
# parchment tip
pa=nine(cut(s2,(1198,182,1486,276)),390,171,34,1.0); d=ImageDraw.Draw(pa)
for x in((66,178),(212,324)): d.line([(x[0],71),(x[1],71)],fill=(122,83,40,255),width=2)
d.polygon([(195,64),(203,71),(195,78),(187,71)],fill=(160,112,48,255)); O.paste(pa,(576,4))
O.paste(nine(cut(s2,(1198,295,1486,388)),282,120,34,1.15),(4,292))
rib=cut(s1,(536,770,992,842)); rw,rh=rib.size
def ribbon(im):
    im=im.resize((round(rw*66/rh),66),Image.LANCZOS); o=Image.new('RGBA',(429,104)); 
    left=im.crop((0,0,200,66)); mid=im.crop((200,0,im.width-60,66)).resize((229,66)); o.paste(left,(0,2)); o.paste(mid,(200,2)); return o
O.paste(ribbon(rib),(292,292))
h,s,v=rib.convert('RGB').convert('HSV').split(); H=np.array(h).astype(int);S=np.array(s);V=np.array(v)
red=((H<13)|(H>240))&(S>120)
H[red]=158; V=np.where(red,np.minimum(255,V*1.12),V).astype('uint8'); S=np.where(red,(S*.82),S).astype('uint8')
bl=Image.merge('HSV',[Image.fromarray(H.astype('uint8')),Image.fromarray(S),Image.fromarray(V)]).convert('RGB').convert('RGBA'); bl.putalpha(rib.getchannel('A'))
O.paste(ribbon(bl).transpose(Image.FLIP_LEFT_RIGHT),(4,418))
sl=cut(s2,(172,850,270,952)); O.paste(nine(sl,66,60,14,.95),(728,292)); O.paste(nine(sl,186,144,16,1.2),(800,292))
O.paste(nine(cut(s1,(1030,58,1272,140)),240,60,26,.82),(440,418))
# compass ring
ci=cut(s2,(1204,576,1320,694)).resize((680,680),Image.LANCZOS); yy,xx=np.mgrid[0:680,0:680]; rr=np.hypot(xx-339.5,yy-339.5)
a=np.array(ci); a[...,3]=np.where(rr<282,0,np.where(rr>338,0,a[...,3])); ring=Image.fromarray(a).resize((170,170),Image.LANCZOS)
med=cut(s2,(1204,576,1320,694)); M=Image.new('RGBA',med.size); ma=np.array(med); y2,x2=np.mgrid[0:med.height,0:med.width]; r2=np.hypot(x2-med.width/2,y2-med.height/2)
ma[r2<med.width*.40]=[20,30,48,255]; med=Image.fromarray(ma).resize((25,25),Image.LANCZOS)
for x,y in((85,10),(160,85),(85,160),(10,85)):
    ring.alpha_composite(med,(min(145,max(0,x-12)),min(145,max(0,y-12))))
O.paste(ring,(850,445))
# icons: our glyphs in the sheets' embossed gold
def gold(mask):
    w,h=mask.size; ar=np.array(mask).astype(float)/255; yy=np.linspace(0,1,h)[:,None]
    top,bot=np.array([250,214,128.]),np.array([176,122,44.]); col=top*(1-yy[...,None])+bot*yy[...,None]; col=np.repeat(col,w,1)
    bl=np.array(mask.filter(ImageFilter.GaussianBlur(1.6))).astype(float)/255
    e=(np.roll(bl,-2,0)-np.roll(bl,2,0))+(np.roll(bl,-1,1)-np.roll(bl,1,1))*.6
    col=np.clip(col+e[...,None]*120,0,255); o=np.dstack([col,ar*255]).astype('uint8'); g=Image.fromarray(o)
    sh=Image.new('RGBA',(w,h)); dk=mask.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1)); sh.putalpha(dk.point(lambda v:int(v*.75))); sh.alpha_composite(g); return sh
for x,y in[(4,730),(138,730),(272,730),(406,730),(540,730),(674,730),(808,730),(4,864),(138,864),(272,864),(406,864),(540,864),(674,864)]:
    i=old.crop((x,y,x+128,y+128)); n=np.array(i).astype(int); isred=(n[...,0]>n[...,1]*2)&(n[...,3]>40); dark=(n[...,0]<90)&(n[...,3]>40)
    al=n[...,3].copy(); al[isred|dark]=0; g=gold(Image.fromarray(al.astype('uint8')))
    keep=n.copy(); keep[~(isred|dark)]=0; g.alpha_composite(Image.fromarray(keep.astype('uint8'))); O.paste(g,(x,y))
O.paste(old.crop((0,576,576,728)),(0,576))
# node badges
def glyph(f):
    m=Image.new('L',(384,384)); f(ImageDraw.Draw(m)); return gold(m.resize((96,96),Image.LANCZOS))
def house(d): d.polygon([(192,50),(345,190),(39,190)],fill=255); d.rectangle((84,180,300,330),fill=255); d.rectangle((165,235,219,330),fill=0); d.rectangle((262,70,296,140),fill=255)
def church(d): d.rectangle((182,20,202,110),fill=255); d.rectangle((158,42,226,60),fill=255); d.polygon([(192,95),(255,180),(129,180)],fill=255); d.rectangle((138,176,246,330),fill=255); d.polygon([(246,215),(350,255),(350,330),(246,330)],fill=255); d.polygon([(138,215),(34,255),(34,330),(138,330)],fill=255); d.rounded_rectangle((170,255,214,340),22,fill=0)
def mill(d):
    d.polygon([(150,190),(234,190),(268,345),(116,345)],fill=255); d.pieslice((145,140,239,240),180,360,fill=255); d.rounded_rectangle((172,280,212,350),18,fill=0)
    import math
    for k in range(4):
        t=math.radians(45+90*k); c,s=math.cos(t),math.sin(t); P=lambda u,v:(192+u*c-v*s,165+u*s+v*c)
        d.polygon([P(0,-7),P(160,-7),P(160,7),P(0,7)],fill=255); d.polygon([P(50,7),P(160,7),P(160,44),P(50,44)],fill=255)
def star(d):
    import math; d.polygon([(192+(160 if k%2==0 else 66)*math.sin(k*math.pi/5),205-(160 if k%2==0 else 66)*math.cos(k*math.pi/5)) for k in range(10)],fill=255)
def tent(d): d.polygon([(192,60),(350,325),(34,325)],fill=255); d.polygon([(192,150),(250,325),(134,325)],fill=0); d.line([(175,35),(209,90)],fill=255,width=12); d.line([(209,35),(175,90)],fill=255,width=12)
for f,x,y in((house,584,530),(church,684,530),(mill,584,628),(star,684,628),(tent,808,864)): O.paste(glyph(f),(x,y))
bz=Image.open('sheet-2.png').convert('RGBA'); a=np.array(ci); a[...,3]=np.where(rr<275,0,np.where(rr>338,0,a[...,3])); O.paste(Image.fromarray(a).resize((96,96),Image.LANCZOS),(908,864))
# stretchable parts (9-slice, corner 28 of these pixels)
O.paste(nine(cut(s2,(1198,182,1486,276)),120,104,34,28/34),(576,180))
O.paste(nine(sq,120,104,34,28/34),(702,180))
O.paste(nine(cut(s1,(1030,58,1272,140)),130,50,26,.8),(828,180))
rb=Image.open('/mnt/project-files/war-game/ui/forgegui/parts/f_red.png').convert('RGBA'); O.paste(nine(defringe(rb),130,50,26,.8),(828,236))
O.save('hud_sheet_forge.png')
bg=Image.new('RGBA',O.size,(90,110,70,255)); bg.alpha_composite(O); bg.convert('RGB').save('prev.png')
