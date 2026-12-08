cd /tmp/bl/v4 && cat parts_head.js defs.js world.js surfer.js ctl4.js > app.js && python3 - <<'PY'
d='/tmp/bl/'
html=open(d+'v4/head.html').read()
html+='<script>\n'+open(d+'rig1.js').read()+'\n</script>\n<script>\n{\n'+open(d+'v4/app.js').read()+'\n}\n</script>\n</body></html>\n'
open(d+'v4/index.html','w').write(html)
PY
