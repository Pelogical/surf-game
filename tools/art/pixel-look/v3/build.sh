cd /tmp/bl/v3 && cat parts_head.js defs.js parts_rider.js wave4.js parts_ctl.js > app.js && python3 - <<'PY'
d='/tmp/bl/'
html=open(d+'v3/head.html').read()
html+='<script>window.MOVES='+open(d+'moves.json').read()+';</script>\n<script>\n'+open(d+'rig1.js').read()+'\n</script>\n<script>\n{\n'+open(d+'v3/app.js').read()+'\n}\n</script>\n</body></html>\n'
open(d+'v3/index.html','w').write(html)
PY
