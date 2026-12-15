import sys
pal=[(0,0,0),(0,0,0),(33,200,66),(94,220,120),(84,85,237),(125,118,252),(212,82,77),(66,235,245),(252,85,84),(255,121,120),(212,193,84),(230,206,128),(33,176,59),(201,91,186),(204,204,204),(255,255,255)]
img={}
for l in open(sys.argv[1]):
    r,x,c=map(int,l.split()); img[(r,x)]=c
rows=max(r for r,_ in img)+1
print('rows',rows,'pixels',len(img),'expected',240*256)
with open(sys.argv[2],'wb') as f:
    f.write(b'P6\n256 %d\n255\n'%rows)
    for r in range(rows):
        for x in range(256): f.write(bytes(pal[img.get((r,x),0)]))
