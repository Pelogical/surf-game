import sys
from PIL import Image
n=int(sys.argv[1]); cols=int(sys.argv[2]); out=sys.argv[3]
im=[Image.open(f'/tmp/bl/s{i}.png') for i in range(n)]; w,h=im[0].size
s=0.5; W=int(w*s); H=int(h*s); rows=(n+cols-1)//cols
o=Image.new('RGB',(W*cols,H*rows))
for i,a in enumerate(im): o.paste(a.resize((W,H),Image.NEAREST),((i%cols)*W,(i//cols)*H))
o.save(out)
