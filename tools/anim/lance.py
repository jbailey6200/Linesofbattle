"""A rider with a lance (the arms' lance_ meshes: held at the sling, point along -Z, pennon below the shaft).
He carries it low, his fist on it beside his thigh: held high, the hand hung in the air like a board (Dec 24).
Same names, lengths and moment of contact as his sabre clips, so the brawl picks them the same way."""
UP=(0,0,-1)   # upright, the pennon blows back
def poses(s,st,rein):
    fwd=(-.22,-.45,-1.25)
    return {
     'lcarry': (s(waist=(-2,0,0)),(1.72,-.42,-.98),(.03,1,.05),UP,rein),
     'lbob':   (s(root=(0,-.10,0),waist=(-5,0,0),head=(3,0)),(1.72,-.48,-.98),(.03,1,.02),UP,rein),
     'lcouch': (s(root=(0,.06,-.10),waist=(-22,10,0),head=(17,-6)),(1.22,-.20,-1.00),(-.02,-.02,-1),(0,1,0),fwd),
     'lcouchb':(s(root=(0,-.04,-.08),waist=(-26,10,0),head=(20,-6)),(1.22,-.30,-1.02),(-.02,.01,-1),(0,1,0),fwd),
     'lset':   (s(waist=(-8,-16,-3),head=(0,10)),(1.45,.30,-.25),(.02,-.14,-1),(0,1,0),rein),
     'lsetb':  (s(root=(0,-.07,0),waist=(-10,-15,-3),head=(1,10)),(1.45,.24,-.22),(.02,-.12,-1),(0,1,0),rein),
     'drawR':  (s(waist=(-4,-34,-6),head=(-4,22)),(1.62,.42,.30),(.10,-.24,-1),(0,1,0),rein),
     'jabR':   (s(root=(.10,-.04,-.14),waist=(-32,12,-20),head=(6,-4)),(1.60,-.20,-1.95),(.20,-.42,-.90),(0,1,0),fwd),
     'drawL':  (s(waist=(-2,6,2),head=(-4,14)),(.95,1.50,-.60),(-.62,-.14,-.77),(0,1,0),rein),
     'jabL':   (s(root=(-.06,-.02,-.12),waist=(-24,44,12),head=(-4,10)),(-.20,1.10,-1.60),(-.68,-.38,-.63),(0,1,0),(-.50,-.60,-.85)),
     'overL':  (s(waist=(-2,-6,0),head=(0,8)),(1.25,1.45,-.50),(-.16,.42,-.90),(0,1,.4),rein),   # up over the horse's head
     'lhit':   (s(root=(.05,-.05,.10),waist=(14,-14,-10),head=(20,10)),(1.62,.30,-.20),(.30,.80,-.45),(0,.5,-.9),(-.30,-.30,-.90)),
    }
def jab(side,end):
    over=side=='L'
    return [(0,'lset')]+[(.15,'overL')]*over+[(.30,'draw'+side),(.36,'draw'+side),(.48,'jab'+side),(.60,'jab'+side)]+[(.74,'drawL'),(.88,'overL')]*over+[(end,'lset')]
CL={
 'lance_sit':[(0,'lcarry'),(1.2,'lbob'),(2.4,'lcarry')],
 'lance_trot':[(0,'lcarry'),(.25,'lbob'),(.5,'lcarry')],
 'lance_charge':[(0,'lcouch'),(.3,'lcouchb'),(.6,'lcouch')],
 'lance_raise':[(0,'lset'),(.3,'lsetb'),(.6,'lset')],
 'lance_hack_right':jab('R',1.10),'lance_hack_left':jab('L',1.10),
 'lance_cut_right':jab('R',1.0),'lance_cut_left':jab('L',1.05),
 'lance_hit':[(0,'lset'),(.12,'lhit'),(.32,'lhit'),(.75,'lset')],
}
