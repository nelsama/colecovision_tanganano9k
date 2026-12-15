import zlib,struct,sys
d=open(sys.argv[1],'rb').read()
hdr=d.split(b'\n',3); w,h=map(int,hdr[1].split()); px=hdr[3]
S=3
raw=b''
for y in range(h):
    row=px[y*w*3:(y+1)*w*3]
    row=b''.join(row[i*3:i*3+3]*S for i in range(w))
    raw+=(b'\0'+row)*S
def ch(t,b): c=struct.pack('>I',len(b))+t+b; return c+struct.pack('>I',zlib.crc32(t+b))
open(sys.argv[2],'wb').write(b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('>IIBBBBB',w*S,h*S,8,2,0,0,0))+ch(b'IDAT',zlib.compress(raw))+ch(b'IEND',b''))
