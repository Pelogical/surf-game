"""Board artwork for all five classes (shortboard, fish, midlength, longboard, gun) at menu-avatar scale.

Reuses the approved board drawing in tools/art/boards.py (outline, nose/tail, graphics, schemes, shading) and adds
the fish class (wide, short, swallow 'fish' tail; no fin art: fins are dropped). Scale = the hero avatar's: 100 art px of body
height for a 5'10" (70 in) surfer -> 1.43 px per inch, so every board stands beside the avatar at true size.

Outputs per class:
  * boards/<class>_atlas.png: rows = colour schemes, columns = graphics; equal cells (manifest: cell, rows, cols)
  * Xcode imagesets Boards/board_<class>_<scheme>_<graphic> for the defaults the menus show (classic+solid, and
    each class's signature look), plus side profiles Boards/board_<class>_side
"""
import os
import sys

from PIL import Image

import lib

sys.path.insert(0, os.path.join(lib.ROOT, 'tools', 'art'))
import boards as B  # noqa: E402

B.PPI = 100 / 70
for _c in B.CLASSES.values():
    _c['side']['fins'] = 'none'   # fins are dropped (owner decision): no fin art
B.CLASSES['fish'] = dict(L=64, W=21.0, wp=0.56, twk=1.0, nose='semi', tail='fish', pad=True,
                         side=dict(rn=4, rt=2, th=5, fins='none'))
CLASS_ORDER = ['shortboard', 'fish', 'midlength', 'longboard', 'gun']
SIGNATURE = {'shortboard': ('classic', 'rails'), 'fish': ('sunset', 'nose_dip'), 'midlength': ('mint', 'panel'),
             'longboard': ('clear', 'stripes'), 'gun': ('ink', 'slash')}
SCHEME_ORDER = list(B.SCHEMES)
GRAPHIC_ORDER = list(B.GRAPHICS)
# Rarity treatments layered on a board (palette-safe overlays the app can also apply at runtime).
RARITY_SCHEMES = {
    'epic': ('#2B1055', '#9C6BF0', '#5CF2FF'),
    'legendary': ('#FFF6C2', '#FFD95A', '#8A5E1A'),
}


def build():
    B.SCHEMES.update({'epic': RARITY_SCHEMES['epic'], 'legendary': RARITY_SCHEMES['legendary']})
    schemes = SCHEME_ORDER + ['epic', 'legendary']
    lib.group_contents('Boards')
    info = {}
    for cls in CLASS_ORDER:
        cells = [[B.draw_board(cls, graphic=g, scheme=s) for g in GRAPHIC_ORDER] for s in schemes]
        cw = max(c.width for row in cells for c in row)
        ch = max(c.height for row in cells for c in row)
        atlas = Image.new('RGBA', (cw * len(GRAPHIC_ORDER), ch * len(schemes)), (0, 0, 0, 0))
        for r, row in enumerate(cells):
            for c, im in enumerate(row):
                atlas.paste(im, (c * cw + (cw - im.width) // 2, r * ch + (ch - im.height)))
        rel = f'boards/{cls}_atlas.png'
        lib.save_png(atlas, rel)
        lib.register(id=f'boards/{cls}_atlas', kind='atlas', path=rel, cell=[cw, ch], rows=schemes, cols=GRAPHIC_ORDER,
                     use=f'{cls}: every scheme x graphic, top view nose up, bottom-aligned in each cell; '
                         f'{B.PPI:.2f} px/in (stands beside the hero avatar at true size)')
        s, g = SIGNATURE[cls]
        lib.imageset(B.draw_board(cls, graphic=g, scheme=s), 'Boards', f'board_{cls}', f'{cls} default menu/quiver art',
                     extra={'scheme': s, 'graphic': g})
        lib.imageset(B.draw_board(cls, graphic='solid', scheme='classic'), 'Boards', f'board_{cls}_plain',
                     f'{cls} plain (classic/solid) for locked/silhouette states')
        lib.imageset(B.draw_side(cls, scheme=s), 'Boards', f'board_{cls}_side', f'{cls} side profile for board inspection')
        info[cls] = dict(lengthIn=B.CLASSES[cls]['L'], widthIn=B.CLASSES[cls]['W'], nose=B.CLASSES[cls]['nose'],
                         tail=B.CLASSES[cls]['tail'], fins=B.CLASSES[cls]['side']['fins'])
    lib.register(id='boards/classes', kind='data', path='boards/', use='class dimensions used for the art',
                 classes=info)
    # review sheet
    imgs = [B.draw_board(c, graphic=SIGNATURE[c][1], scheme=SIGNATURE[c][0]) for c in CLASS_ORDER]
    return imgs
