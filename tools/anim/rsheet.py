exec(open('/tmp/anim/render.py').read())
import ride
from PIL import Image
HB=mat('horse',(.10,.045,.02)); 
def hz(size,loc,m=HB,R=None,**k): box('Horse',size,m,loc,R,**k)
hz((1.5,1.6,5.0),(0,-2.0,-.2),bev=.25); hz((.9,2.6,1.2),(0,-.7,-3.0),R=rot(X,-32),bev=.2); hz((.75,.8,1.9),(0,.45,-4.1),R=rot(X,-28),bev=.15); hz((.2,1.9,.5),(0,-.3,-2.5),BLK,rot(X,-32))
hz((1.62,.2,1.9),(0,-1.18,.1),mat('sad',(.02,.05,.14)))
for x in(-.5,.5):
    for z in(-2.3,1.9): hz((.45,3.0,.5),(x,-4.1,z))
hz((.35,2.2,.35),(0,-2.6,2.6),BLK,rot(X,-18))
box('Sabre',(.10,.16,.55),BLK,(0,0,.1)); box('Sabre',(.12,.5,.06),GOLD,(0,.05,-.2)); box('Sabre',(.05,.17,2.6),STEEL,(0,.03,-1.5),bev=0)
for o in bpy.data.objects:
    if o.name.startswith('Plane'): o.location.z=-5.6
_f=ride.frame
def fr(t):
    W,p,a,b=_f(t); W['Sabre']=W.pop('Musket'); W['Horse']=T(); return W,p,a,b
drill.frame=fr
VIEWS['a']=((-8.5,2.2,-13),(0,-1.2,-.7)); VIEWS['b']=((12.5,2,-7),(0,-1.2,-.7)); cam.lens=44
S=[('ride_sit',0),('ride_charge',0),('ride_cut_right',.30),('ride_cut_right',.46),('ride_cut_left',.32),('ride_cut_left',.5),('ride_hit',.2)]
if __name__=='__main__':
    o=Image.new('RGB',(300*7,350*2))
    for i,(n,t) in enumerate(S):
        ride.cur[0]=n; pose(t)
        for j,v in enumerate('ab'): shot('/tmp/anim/s.jpg',v,300,350,6); o.paste(Image.open('/tmp/anim/s.jpg'),(300*i,350*j))
    o.save('/tmp/anim/r.jpg')
