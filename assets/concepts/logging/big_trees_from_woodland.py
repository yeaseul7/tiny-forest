import sys; sys.path.insert(0,'/private/tmp/claude-501/s/464029241424/scratchpad/px')
import png
R='/Users/ssaong/Documents/personal_dev/tiny-forest/assets/'
T=(0,0,0,0)
def brown(c): return c[3] and c[0]>c[1]
def stretch_row(row, mid, k):
    W=len(row); half=k//2; out=[T]*W
    for x in range(W):
        c=row[x]
        if not c[3]: continue
        nx = x-half if x<mid else x+(k-half)
        if 0<=nx<W: out[nx]=c
    for j in range(k):
        src=mid-half+j
        # 원본 중앙 열을 그대로 이어 붙여 질감을 유지한다
        out[mid-half+j]=row[min(max(src,0),W-1)] if row[min(max(src,0),W-1)][3] else row[mid]
    return out
def big(cell, crown_mid, crown_k=6, trunk=((0,6),(97,8),(99,10))):
    out=[]
    for y,row in enumerate(cell):
        k=0
        for yy,kk in trunk:
            if y>=yy: k=kk
        if y<72:
            mid=crown_mid
        else:
            xs=[x for x in range(96) if brown(row[x]) and 25<=x<=72]
            mid=(min(xs)+max(xs))//2 if xs else crown_mid
        if not any(c[3] for c in row): out.append(row[:]); continue
        out.append(stretch_row(row, mid, k))
    return out
w,h,p=png.read(R+'structures/woodland_trees.png')
v0=[row[0:96] for row in p]; v1=[row[96:192] for row in p]
a=big(v0,48); b=big(v1,72)
sheet=[a[y]+b[y] for y in range(112)]
png.write('big_trees.png',192,112,sheet)
bg=(200,215,180,255); k=4
imgs=[v0,v1,a,b]
Wc=96*4+48
canvas=[[bg]*Wc for _ in range(112)]
for i,img in enumerate(imgs):
    ox=i*96+(48 if i>=2 else 0)
    for y in range(112):
        for x in range(96):
            if img[y][x][3]: canvas[y][ox+x]=img[y][x]
png.write('cmp3.png',Wc*k,112*k,[[canvas[y//k][x//k] for x in range(Wc*k)] for y in range(112*k)])
