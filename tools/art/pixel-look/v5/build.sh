# builds index.html from the parts (the rig is shared with v4)
cd "$(dirname "$0")" && cat parts_head.js defs.js world.js styles.js surfer.js tube.js ctl4.js > /tmp/surf_v5_app.js && python3 - <<'PY'
html=open('head.html').read()
html+='<script>\n'+open('../v4/rig1.js').read()+'\n</script>\n<script>\n{\n'+open('/tmp/surf_v5_app.js').read()+'\n}\n</script>\n</body></html>\n'
open('index.html','w').write(html)
PY
