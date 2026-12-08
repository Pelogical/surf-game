import sys,json
from PIL import Image, ImageDraw
L=json.load(open('/tmp/bl/closeup.json')); cols=int(sys.argv[1]); out=sys.argv[2]
R=30; Z=3; tiles=[]
for f,x,y,m in L:
    im=Image.open(f).convert('RGB'); k=im.size[0]/130
    b=(int((x-R)*k),int((y-R*1.2)*k),int((x+R)*k),int((y+R*0.8)*k))
    t=im.crop(b).resize((2*R*Z,2*R*Z),Image.NEAREST); ImageDraw.Draw(t).text((3,2),m,fill=(255,230,120)); tiles.append(t)
W=2*R*Z; rows=(len(tiles)+cols-1)//cols; o=Image.new('RGB',(W*cols,W*rows))
for i,t in enumerate(tiles): o.paste(t,((i%cols)*W,(i//cols)*W))
o.save(out)
