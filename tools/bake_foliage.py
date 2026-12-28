# Hand-rolled pixel foliage atlas: 8 cells of 64 px. usage: bake_foliage.py <out.png>
import sys,numpy as np
from PIL import Image
R=np.random.default_rng(7); A=np.zeros((64,512,4),'f4')
def px(c,x,y,col):
    x=int(x);y=int(y)
    if 0<=x<64 and 0<=y<64: A[y,c*64+x]=[*col,1]
def leafy(c,n,rad,sz,g,holes=.2):
    P=[(R.normal(32,rad),R.normal(32,rad*.8)) for _ in range(n)]
    P.sort(key=lambda p:-p[1])
    for i,(x,y) in enumerate(P):
        if (x-32)**2+((y-32)*1.15)**2>30**2: continue
        t=i/len(P); k=.55+.55*t+R.uniform(-.12,.12)
        for dx in range(sz):
            for dy in range(sz-(1 if dx in(0,sz-1) else 0)): px(c,x+dx,y+dy,np.array(g)*k*(1.12 if dy==0 else .92))
leafy(0,620,12,3,(.40,.47,.20)); leafy(1,420,12,2,(.50,.55,.24)); leafy(3,760,11,2,(.36,.42,.19))
for s in range(-1,2): # conifer bough: spine with drooping needles, root on the left
    y0=32+s*9
    for x in range(1,62):
        yy=y0+(x/62)**2*7*(1 if s>=0 else .2)+s*x*.12; px(2,x,yy,(.20,.14,.09))
        L=int((1-x/64)*9+3)
        for d in range(-L,L+1):
            if R.random()<.62: px(2,x+abs(d)*.55,yy+d*.8,np.array((.17,.27,.15))*(1.25 if d<0 else .8)*R.uniform(.75,1.25))
def blades(c,n,h0,h1,col,lean=16,tip=None):
    for i in range(n):
        x=R.uniform(18,46); h=R.uniform(h0,h1); l=R.normal(0,lean); k=R.uniform(.6,1.2)
        for q in range(int(h)):
            t=q/h; cc=np.array(col)*k*(.55+.7*t)
            px(c,x+l*t*t,63-q,cc)
            if t<.45: px(c,x+l*t*t+1,63-q,cc*.85)
        if tip is not None and R.random()<.5:
            for a in range(3):
                for b in range(3): px(c,x+l+a-1,63-h+b,np.array(tip)*R.uniform(.8,1.2))
blades(4,46,14,34,(.46,.50,.24)); blades(5,40,26,54,(.60,.52,.31),20); blades(6,26,16,38,(.40,.46,.22),18,(.72,.66,.40))
for a in np.linspace(-1.25,1.25,9): # fern
    for q in range(34):
        x=32+np.sin(a)*q; y=62-np.cos(a)*q*1.1+(q/34)**2*14
        for d in range(-int(6*(1-q/34)+1),int(6*(1-q/34)+2)): 
            if (q+d)%2==0: px(7,x+d*np.cos(a),y+d*np.sin(a)*.6,np.array((.30,.40,.20))*R.uniform(.7,1.2))
Image.fromarray((np.clip(A,0,1)*255).astype('u1')).save(sys.argv[1])
