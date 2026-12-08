import zlib, struct
def read(path):
    d=open(path,'rb').read(); assert d[:8]==b'\x89PNG\r\n\x1a\n'
    i=8; idat=b''; plte=None; trns=None
    while i<len(d):
        n,=struct.unpack('>I',d[i:i+4]); t=d[i+4:i+8]; c=d[i+8:i+8+n]; i+=12+n
        if t==b'IHDR': w,h,bd,ct,_,_,il=struct.unpack('>IIBBBBB',c)
        elif t==b'PLTE': plte=[tuple(c[j:j+3]) for j in range(0,len(c),3)]
        elif t==b'tRNS': trns=c
        elif t==b'IDAT': idat+=c
    assert bd==8 and il==0, (bd,il)
    ch={6:4,2:3,3:1,4:2,0:1}[ct]
    raw=zlib.decompress(idat); stride=w*ch; out=[]; prev=bytearray(stride); p=0
    for y in range(h):
        f=raw[p]; line=bytearray(raw[p+1:p+1+stride]); p+=1+stride
        for x in range(stride):
            a=line[x-ch] if x>=ch else 0; b=prev[x]; c=prev[x-ch] if x>=ch else 0
            if f==1: line[x]=(line[x]+a)&255
            elif f==2: line[x]=(line[x]+b)&255
            elif f==3: line[x]=(line[x]+(a+b)//2)&255
            elif f==4:
                pa=abs(b-c); pb=abs(a-c); pc=abs(a+b-2*c)
                pr=a if pa<=pb and pa<=pc else (b if pb<=pc else c)
                line[x]=(line[x]+pr)&255
        prev=line; row=[]
        for x in range(w):
            px=line[x*ch:(x+1)*ch]
            if ct==6: row.append(tuple(px))
            elif ct==2: row.append(tuple(px)+(255,))
            elif ct==3:
                k=px[0]; al=trns[k] if trns and k<len(trns) else 255; row.append(plte[k]+(al,))
            elif ct==4: row.append((px[0],)*3+(px[1],))
            else: row.append((px[0],)*3+(255,))
        out.append(row)
    return w,h,out
def write(path,w,h,px):
    raw=b''.join(b'\x00'+bytes(v for p in row for v in p) for row in px)
    def chunk(t,c): return struct.pack('>I',len(c))+t+c+struct.pack('>I',zlib.crc32(t+c)&0xffffffff)
    open(path,'wb').write(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw,9))+chunk(b'IEND',b''))
