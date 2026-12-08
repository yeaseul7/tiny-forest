import sys, math
sys.path.insert(0,'/private/tmp/claude-501/s/464029241424/scratchpad/px')
import png
def hx(s): s=s.lstrip('#'); return (int(s[0:2],16),int(s[2:4],16),int(s[4:6],16),255)
T=(0,0,0,0)
def h(*a):
    v=hash(a) & 0xffffffff
    v=(v*2654435761)&0xffffffff
    return v/0xffffffff
LEAF=[hx(c) for c in ['#19281a','#202f19','#22361b','#263f1e','#304a1f','#365321','#3d5d23','#456122','#4a6924','#527125','#5d7b26','#678327','#6e8b29','#76932a','#819a2a','#8ca12b','#95aa2d','#a0b12e','#b5c233','#dfe03d']]
OUT=LEAF[0]
BARK=[hx(c) for c in ['#351f14','#472718','#60311d','#6a4121','#954c28','#b67537']]

def blank(w,hh): return [[T]*w for _ in range(hh)]

def big_tree(seed, crown_shape=None):
    W,H=96,112
    img=blank(W,H); owner=[[-1]*W for _ in range(H)]
    rnd=lambda *a: h(seed,*a)
    # 줄기: 위는 가늘고 아래로 넓어지며 좌측이 밝다
    def edges(y):
        t=(y-50)/52.0
        half=8.5+t*4.5+(max(0,y-92)**2)*0.10
        lean=1.0*math.sin(y*0.08+seed)
        return 48+lean-half, 48+lean+half
    for y in range(50,103):
        l,r=edges(y)
        for x in range(W):
            if l<=x<=r:
                t=(x-l)/(r-l)
                i=5 if t<0.12 else 4 if t<0.42 else 3 if t<0.7 else 2 if t<0.9 else 1
                g=math.sin((x-48)*1.05+math.sin(y*0.22+x*0.5)*1.6+seed)
                if g>0.78 and 0.1<t<0.92: i=1 if t>0.5 else 2
                elif g<-0.85 and t<0.5: i=5
                img[y][x]=BARK[i]; owner[y][x]=-2
    # 뿌리 발: 줄기에서 바닥으로 갈수록 얇아지는 삼각 뿌리
    for side,reach,top in [(-1,25,90),(1,25,90),(-1,15,94),(1,14,95)]:
        for x in range(0,reach+1):
            t=x/reach
            y0=int(top+(102-top)*t**0.7); y1=102
            for y in range(y0,y1+1):
                xx=48+side*(8+x)
                if 0<=xx<W:
                    u=(y-y0)/max(1,y1-y0)
                    i=5 if (side<0 and u<0.3) else 4 if u<0.45 else 2 if u<0.85 else 1
                    img[y][xx]=BARK[i]; owner[y][xx]=-2
    # 수관 안으로 뻗는 가지
    for k,(sx,ang,ln) in enumerate([(44,-2.2,26),(53,-0.9,26),(48,-1.6,22)]):
        for j in range(ln):
            x=sx+math.cos(ang)*j; y=60+math.sin(ang)*j
            wdt=3.5-j*0.09
            for d in range(-int(wdt),int(wdt)+1):
                xx=int(round(x+d)); yy=int(round(y))
                if 0<=xx<W and 0<=yy<H:
                    img[yy][xx]=BARK[4 if d<0 else 2]; owner[yy][xx]=-2
    # 수관: 큰 덩어리마다 잎 뭉치를 모아 좌상단 광원으로 칠한다. 아래 덩어리가 앞에 온다.
    clumps=crown_shape or [(48,13,17,11),(28,21,15,11),(68,21,15,11),(15,37,13,11),(81,37,13,11),
        (39,32,16,12),(59,33,15,12),(25,52,14,10),(71,52,14,10),(48,48,17,11),(36,63,12,7),(61,63,12,7)]
    # 뒤쪽 어두운 잎층을 먼저 깔아 덩어리 사이 깊이를 만든다.
    for (ccx,ccy,crx,cry) in clumps:
        for y in range(H):
            for x in range(W):
                if ((x-ccx)/(crx+1))**2+((y-ccy)/(cry+1))**2<=1 and owner[y][x]!=-2:
                    img[y][x]=LEAF[3 if h(seed,x//3,y//2)<0.5 else 4]; owner[y][x]=99
    clumps=sorted(clumps,key=lambda c:-c[1])
    for ci,(ccx,ccy,crx,cry) in enumerate(clumps):
        tufts=[]
        for gy in range(int(ccy-cry),int(ccy+cry)+1,4):
            for gx in range(int(ccx-crx),int(ccx+crx)+1,5):
                x=gx+rnd(ci,gx,gy,'a')*2-1; y=gy+rnd(ci,gx,gy,'b')*2-1
                if ((x-ccx)/crx)**2+((y-ccy)/cry)**2<=0.8: tufts.append((x,y))
        tufts.sort(key=lambda t:t[1])
        height=1-ccy/70.0; side=(48-ccx)/60.0
        base=0.52+height*0.34+side*0.10
        for ti,(cx,cy) in enumerate(tufts):
            rad=4.2+rnd(ci,ti,'r')*1.6
            cdx=(cx-ccx)/crx; cdy=(cy-ccy)/cry
            tl=base-(cdx*0.35+cdy*0.9)*0.30
            lobes=3+int(rnd(ci,ti,'l')*3); ph=rnd(ci,ti,'p')*6.28
            for y in range(int(cy-rad-2),int(cy+rad+2)):
                for x in range(int(cx-rad-2),int(cx+rad+2)):
                    if not(0<=x<W and 0<=y<H): continue
                    dx=(x+0.5-cx)/rad; dy=(y+0.5-cy)/(rad*0.8)
                    r=math.hypot(dx,dy); ang=math.atan2(dy,dx)
                    if r>1+0.18*math.sin(ang*lobes+ph): continue
                    lt=tl-(dx*0.5+dy*0.7)*0.22
                    if r>0.72 and dy>0.15: lt-=0.2
                    if cdy>0.5 and dy>0.0: lt-=0.15
                    if r<0.45 and dx<0 and dy<0: lt+=0.08
                    idx=max(2,min(19,int(1+lt*20)))
                    if idx>=18 and not(r<0.55 and dx<0 and dy<0): idx=17
                    img[y][x]=LEAF[idx]; owner[y][x]=100+ci
    out=[row[:] for row in img]
    for y in range(H):
        for x in range(W):
            if img[y][x][3]==0: continue
            for dx,dy in [(1,0),(-1,0),(0,1),(0,-1)]:
                xx,yy=x+dx,y+dy
                if not(0<=xx<W and 0<=yy<H) or img[yy][xx][3]==0:
                    out[y][x]=OUT if owner[y][x]!=-2 else BARK[0]; break
    return W,H,out

def blob(cx,cy,rx,ry,x,y,tip=False):
    dx=(x-cx)/rx; dy=(y-cy)/ry
    if tip and dy<0: dx=dx/(1+dy*0.9) if 1+dy*0.9>0.05 else 99
    return math.hypot(dx,dy)

def resin():
    P={k:hx(v) for k,v in dict(o='#4c1f10',d='#934826',m='#bd6734',a='#f0ab5d',h='#fdcc7d',w='#f0e8d6').items()}
    img=blank(32,32)
    shapes=[(13.5,19.5,9.5,9,True),(24,12,4.2,4.4,True)]
    for (cx,cy,rx,ry,tip) in shapes:
        for y in range(32):
            for x in range(32):
                r=blob(cx,cy,rx,ry*(1.5 if tip else 1),x+0.5,y+0.5,tip)
                if r>1: continue
                dx=(x+0.5-cx)/rx; dy=(y+0.5-cy)/ry
                l=-(dx*0.6+dy*0.8)
                c='d' if l<-0.65 else 'm' if l<-0.25 else 'a' if l<0.35 else 'h'
                if r>0.85 and l<-0.2: c='m'
                img[y][x]=P[c]
    for (x,y) in [(9,14),(10,14),(9,15),(22,9)]: img[y][x]=P['w']
    for (x,y) in [(16,22),(17,22),(16,23)]: img[y][x]=P['h']
    out=[r[:] for r in img]
    for y in range(32):
        for x in range(32):
            if img[y][x][3]==0: continue
            if any(not(0<=x+dx<32 and 0<=y+dy<32) or img[y+dy][x+dx][3]==0 for dx,dy in [(1,0),(-1,0),(0,1),(0,-1)]):
                out[y][x]=P['o']
    return 32,32,out

def hard_wood():
    w,hh,p=png.read('/Users/ssaong/Documents/personal_dev/tiny-forest/assets/items/wood.png')
    swap={'#411a0d':'#24100a','#4c1f10':'#2e140c','#5d2815':'#3b1a10','#803c20':'#4e2216','#934826':'#5e2a1a',
          '#b15c30':'#723622','#bd6734':'#7c3d26','#f0ab5d':'#b0703e','#fdcc7d':'#d39a5e'}
    out=[]
    for row in p:
        r=[]
        for c in row:
            k='#%02x%02x%02x'%c[:3]
            r.append(hx(swap[k]) if c[3] and k in swap else c)
        out.append(r)
    # 단면에 촘촘한 나이테
    ring=hx('#7c3d26')
    for y in range(32):
        for x in range(32):
            if '#%02x%02x%02x'%p[y][x][:3]=='#fdcc7d' and p[y][x][3]:
                if (round(math.hypot(x-8.5,y-23.5)*1.0))%2==0: out[y][x]=ring
    return 32,32,out

if __name__=='__main__':
    D='/private/tmp/claude-501/s/464029241424/scratchpad/px/'
    for name,f in [('big_tree',lambda: big_tree(1)),('resin',resin),('hard_wood',hard_wood)]:
        w,hh,p=f(); png.write(D+name+'.png',w,hh,p)
