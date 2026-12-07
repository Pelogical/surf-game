import base64
import os; d=os.path.dirname(os.path.abspath(__file__))+'/'
bg=base64.b64encode(open(d+'bg.png','rb').read()).decode()
html=open(d+'head.html').read()+open(d+'body.html').read()
html+='<script>window.BG="data:image/png;base64,'+bg+'";window.MOVES='+open(d+'moves.json').read()+';</script>\n'
for f in ['rig1.js','rig2.js','tricks.js','app.js']:
    html+='<script>\n{\n'+open(d+f).read()+'\n}\n</script>\n' if f in ('tricks.js','app.js') else '<script>\n'+open(d+f).read()+'\n</script>\n'
html+='</body></html>\n'
open(d+'index.html','w').write(html)
