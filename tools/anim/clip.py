import sys
exec(open('/tmp/anim/render.py').read())
k,n=int(sys.argv[1]),int(sys.argv[2]); FPS=12
VIEWS['clip']=((-3.0,1.5,-11.8),(-.35,.35,-.5)); cam.lens=42; sc.render.threads_mode='FIXED'; sc.render.threads=1
N=int(drill.END*FPS)
for i in range(k,N,n):
    pose(i/FPS); shot('/tmp/anim/c/%04d.jpg'%i,'clip',460,520,6)
