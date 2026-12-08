import sys,glob
from PIL import Image
fs=sorted(glob.glob('/tmp/bl/p_*.png'),key=lambda f:int(f.split('_')[1][:-4]))[:int(sys.argv[2]) if len(sys.argv)>2 else 40]
im=[Image.open(f) for f in fs]; w,h=im[0].size; s=float(sys.argv[3]) if len(sys.argv)>3 else 0.4; W=int(w*s); H=int(h*s); cols=10
o=Image.new('RGB',(W*cols,H*((len(im)+cols-1)//cols)))
for i,a in enumerate(im): o.paste(a.resize((W,H)),((i%cols)*W,(i//cols)*H))
o.save(sys.argv[1])
