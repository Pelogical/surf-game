"""Board artwork for all five classes (shortboard, fish, midlength, longboard, gun) at menu-avatar scale.

Reuses the approved board drawing in tools/art/boards.py (outline, nose/tail, graphics, schemes, shading) and adds
the fish class (wide, short, swallow 'fish' tail; no fin art: fins are dropped). Scale = the hero avatar's: 100 art px of body
height for a 5'10" (70 in) surfer -> 1.43 px per inch, so every board stands beside the avatar at true size.

Outputs per class:
  * boards/<class>_atlas.png: rows = colour schemes, columns = graphics; equal cells (manifest: cell, rows, cols)
  * Xcode imagesets Boards/board_<class>_<scheme>_<graphic> for the defaults the menus show (classic+solid, and
    each class's signature look), plus side profiles Boards/board_<class>_side
"""
import math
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
# ---- style pass 2: same shapes, schemes and graphics as boards.py; calmer rendering in the shared palette.
B.INK = lib.INK
B.SCHEMES.update({   # same hue families, muted to the production palette
    'classic': ('#F4EDE0', '#D9685C', '#2F6E7A'),
    'sunset':  ('#F2CE78', '#DE6A7A', '#4A3560'),
    'mint':    ('#C4E8D6', '#3C8C88', '#EDC46A'),
    'ink':     ('#2E3450', '#73C4B2', '#DE6A7A'),
    'clear':   ('#F2F2EA', '#73C4B2', '#E59A5E'),
    'coral':   ('#D9685C', '#F4EDE0', '#2E4A66'),
})


def _ramp(c):
    """light / base / shadow of one colour: light toward warm paper, shadow toward the shared ink."""
    return B.mix(c, (252, 246, 232), 0.35), c, B.mix(c, lib.INK, 0.30)


def draw_board_v2(cls, nose=None, tail=None, graphic='solid', scheme='classic'):
    """Same outline/graphic geometry as boards.draw_board. Rendering rules: flat fills, one 1px lit rail on the left,
    one solid 2px shadow rail on the right (no dithering), a single small gloss cluster, selective outline
    (ink on the shadow side, the deck's own dark on the lit side), quiet pad."""
    C = B.CLASSES[cls]
    nose = nose or C['nose']
    tail = tail or C['tail']
    H, hw, notch = B.half_widths(cls, nose, tail)
    Wpx = int(max(hw) * 2) + 6
    cx = Wpx // 2
    cols = [_ramp(B.rgb(c)) for c in B.SCHEMES[scheme]]
    oy = 2
    inside = [[False] * Wpx for _ in range(H + 4)]
    for y in range(H):
        for x in range(Wpx):
            dx = x - cx + 0.5
            if abs(dx) <= hw[y] and not (y in notch and abs(dx) < notch[y]):
                inside[y + oy][x] = True
    img = Image.new('RGBA', (Wpx, H + 4), (0, 0, 0, 0))
    px = img.load()

    def ins(xx, yy):
        return 0 <= yy < H + 4 and 0 <= xx < Wpx and inside[yy][xx]

    base_dark = _ramp(B.rgb(B.SCHEMES[scheme][0]))[2]
    for yy in range(H + 4):
        for x in range(Wpx):
            if not inside[yy][x]:
                continue
            y = yy - oy
            dx = x - cx + 0.5
            edge = not (ins(x - 1, yy) and ins(x + 1, yy) and ins(x, yy - 1) and ins(x, yy + 1))
            if edge:
                shadow_side = not ins(x + 1, yy) or not ins(x, yy + 1)
                px[x, yy] = (lib.INK if shadow_side else B.mix(base_dark, lib.INK, 0.35)) + (255,)
                continue
            light, mid, dark = cols[B.slot(graphic, dx, y, hw[y], H, cx)]
            c = mid
            if not ins(x - 2, yy):
                c = light
            if not ins(x + 2, yy) or not ins(x + 3, yy) or not ins(x, yy + 2):
                c = dark
            if abs(dx) < 0.6 and 3 < y < H - 4:
                c = B.mix(c, lib.INK, 0.22)          # stringer, quiet
            px[x, yy] = c + (255,)
    # one gloss cluster on the upper left (3 px), not a streak
    gy = int(H * 0.16) + oy
    for k in range(3):
        xx = int(cx - hw[gy - oy] * 0.5) + (k > 1)
        if ins(xx, gy + k) and ins(xx + 1, gy + k):
            px[xx, gy + k] = B.mix(px[xx, gy + k][:3], (255, 252, 240), 0.55) + (255,)
    if C['pad']:
        pad_top, pad_bot = int(H * 0.80), int(H * 0.945)
        pc = lib.RAMP['navy']
        for y in range(pad_top, pad_bot):
            padw = min(hw[y] - 3.5, hw[pad_top] * 0.74)
            for x in range(Wpx):
                dx = x - cx + 0.5
                if abs(dx) <= padw and inside[y + oy][x] and px[x, y + oy][:3] != lib.INK and not (y in notch and abs(dx) < notch[y] + 2):
                    c = pc[1]
                    if (y - pad_top) % 4 == 3:
                        c = pc[2]
                    if y >= pad_bot - 2:
                        c = pc[0]
                    if y == pad_top or abs(abs(dx) - padw) < 0.9 or abs(dx) < 0.6:
                        c = pc[3]
                    px[x, y + oy] = c + (255,)
    py = int(H * 0.962)
    if py + oy < H + 3 and inside[py + oy][cx] and py not in notch:
        px[cx, py + oy] = lib.RAMP['white'][0] + (255,)
    # maker's mark: a small solid diamond (reads at 1x)
    my = int(H * 0.36)
    mark = B.mix(B.rgb(B.SCHEMES[scheme][2]), lib.INK, 0.1)
    for ddx, ddy in ((0, -1), (-1, 0), (0, 0), (1, 0), (0, 1)):
        xx, yy = cx + 5 + ddx, my + ddy + oy
        if ins(xx, yy) and px[xx, yy][:3] != lib.INK:
            px[xx, yy] = mark + (255,)
    return img


B.draw_board = draw_board_v2
CLASS_ORDER = ['shortboard', 'fish', 'midlength', 'longboard', 'gun']
SIGNATURE = {'shortboard': ('classic', 'rails'), 'fish': ('sunset', 'nose_dip'), 'midlength': ('mint', 'panel'),
             'longboard': ('clear', 'stripes'), 'gun': ('ink', 'slash')}
SCHEME_ORDER = list(B.SCHEMES)
GRAPHIC_ORDER = list(B.GRAPHICS)
# Rarity treatments layered on a board (palette-safe overlays the app can also apply at runtime).
RARITY_SCHEMES = {
    'epic': ('#3C2E5E', '#8E72C8', '#7CC8D8'),
    'legendary': ('#F6E7B4', '#E8BE5A', '#8A5E2E'),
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


# ----------------------------------------------------------------------------- board accessories (leash, pad)

def _outline(cls):
    C = B.CLASSES[cls]
    H, hw, notch = B.half_widths(cls, C['nose'], C['tail'])
    Wpx = int(max(hw) * 2) + 6
    return H, hw, notch, Wpx, Wpx // 2


def pad_overlay(cls, kind, col, pat=None):
    """Traction pad drawn over the tail of the class's default outline (same canvas as draw_board)."""
    H, hw, notch, Wpx, cx = _outline(cls)
    r = lib.RAMP[col]
    img = Image.new('RGBA', (Wpx, H + 4), (0, 0, 0, 0))
    px = img.load()
    top, bot = int(H * 0.80), int(H * 0.95)
    arch_y = int(H * 0.86)
    for y in range(top, bot):
        w = min(hw[y] - 2.5, hw[top] * 0.78)
        for x in range(Wpx):
            dx = x - cx + 0.5
            if abs(dx) > w or (y in notch and abs(dx) < notch[y] + 1.5):
                continue
            c = r[1]
            if (y - top) % 4 == 3:
                c = r[2]
            if abs(dx) < 0.6:
                c = r[3]
            if y >= bot - 2:
                c = r[0]                                   # kick
            if kind == 'arch' and abs(y - arch_y) <= 1:
                c = r[0] if y < arch_y else r[2]           # arch bar ridge
            if pat == 'grid' and (x % 3 == 0 or (y - top) % 3 == 0):
                c = r[2]
            if pat == 'lava':
                t = (y - top) / max(1, bot - top)
                lv = lib.RAMP['lava']
                c = lv[min(3, int(t * 4 + 0.5 * math.sin(x * 0.9)) % 4)] if (x + y) % 3 else c
            if y == top or abs(abs(dx) - w) < 0.9:
                c = lib.INK
            px[x, y + 2] = c + (255,)
    return img


def leash_overlay(cls, kind, col):
    """Leash from the tail plug trailing off the tail (top view), on a canvas 24 px taller than the board."""
    H, hw, notch, Wpx, cx = _outline(cls)
    r = lib.RAMP[col]
    img = Image.new('RGBA', (Wpx + 16, H + 4 + 24), (0, 0, 0, 0))
    px = img.load()
    y0 = int(H * 0.962) + 2
    width = {'std': 1, 'coil': 1, 'thick': 2}[kind]
    for k in range(60):
        t = k / 59
        y = y0 + t * 24
        x = cx + 8 + math.sin(t * 2.6) * 6 * t
        if kind == 'coil':
            x += 2.2 * math.sin(t * 40)
        for w in range(width):
            xi, yi = int(x) + w, int(y)
            if 0 <= xi < img.width and 0 <= yi < img.height:
                px[xi, yi] = (r[1] if (k // 3) % 2 == 0 or kind != 'coil' else r[2]) + (255,)
    # cuff at the end
    ex, ey = int(cx + 8 + math.sin(2.6) * 6), int(y0 + 24) - 2
    for dx in range(-2, 3):
        for dy in range(-1, 2):
            if 0 <= ex + dx < img.width and 0 <= ey + dy < img.height:
                px[ex + dx, ey + dy] = (lib.INK if abs(dx) == 2 or abs(dy) == 1 else r[0]) + (255,)
    return img


def build_accessories(items):
    """items: collection entries with look.leash / look.pad."""
    out = []
    for it in items:
        lk = it['look']
        for cls in CLASS_ORDER:
            if 'pad' in lk:
                im = pad_overlay(cls, lk['pad'], lk.get('padCol', 'black') if lk.get('padCol') in lib.RAMP else 'grey', lk.get('padPat'))
            elif 'leash' in lk:
                im = leash_overlay(cls, lk['leash'], lk.get('leashCol', 'black'))
            else:
                continue
            rel = f'boards/accessories/{cls}/{it["id"]}.png'
            lib.save_png(im, rel)
            out.append(im)
        if 'pad' in lk or 'leash' in lk:
            lib.register(id=f'boards/accessories/{it["id"]}', kind='overlay', path=f'boards/accessories/<class>/{it["id"]}.png',
                         use=('traction pad' if 'pad' in lk else 'leash') + ' overlay drawn on the class default outline; '
                             'top-left aligned with the board image (leash canvas is 16 px wider, 24 px taller)',
                         classes=CLASS_ORDER, status='menu/quiver art; ride sprite pending')
    return out
