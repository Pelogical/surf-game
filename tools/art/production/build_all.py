"""Build every SURF.EXE production asset (workstream 05) into art/production/.

    python3 tools/art/production/build_all.py            # everything
    python3 tools/art/production/build_all.py art        # images only
Needs Python 3 with numpy + Pillow, and ffmpeg for audio. Deterministic: same code, same files.
"""
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(__file__))
import lib  # noqa: E402


def main(what):
    if 'art' in what:
        if os.path.isdir(lib.XC):
            shutil.rmtree(lib.XC)
        for d in ('hero', 'boards', 'fx', 'packs', 'font', 'env'):
            shutil.rmtree(os.path.join(lib.OUT, d), ignore_errors=True)
        import avatar
        hero, frames = avatar.build()
        avatar.previews(hero, frames)
        import boards_hero
        boards_hero.build()
        coll, _ = avatar.load_collection()
        boards_hero.build_accessories([i for i in coll if 'leash' in i['look'] or 'pad' in i['look']])
        import ui
        ui.build()
        import env
        env.build()
    import barrel_poses
    barrel_poses.build()
    if 'audio' in what:
        import audio
        audio.build()
    if 'haptics' in what:
        import haptics
        haptics.build()
    lib.write_manifest()


if __name__ == '__main__':
    main(sys.argv[1:] or ['art', 'audio', 'haptics'])
