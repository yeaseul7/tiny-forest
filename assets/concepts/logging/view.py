import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import png
def show(cells,out,k=5,bg=(200,215,180,255),gap=8):
    W=sum(len(c[0]) for c in cells)+gap*(len(cells)+1); H=max(len(c) for c in cells)+2*gap
    can=[[bg]*W for _ in range(H)]; ox=gap
    for c in cells:
        for y,row in enumerate(c):
            for x,px in enumerate(row):
                if px[3]: can[gap+y][ox+x]=px
        ox+=len(c[0])+gap
    png.write(out,W*k,H*k,[[can[y//k][x//k] for x in range(W*k)] for y in range(H*k)])
