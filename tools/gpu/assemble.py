#!/usr/bin/env python3
"""Builds the WS05 comparison videos and stills from SurfGPUBench frames (CI, Linux, ffmpeg).

    python3 tools/gpu/assemble.py BENCH_OUT_DIR REVIEW_DIR

BENCH_OUT_DIR/frames/<scenario>_<camera>/<renderer>_<W>x<H>/%05d.png (30 fps), renderer cpu | gpu | gpu+.
Every panel is scaled to 846 px tall with nearest-neighbour filtering (130 -> x3, 195 -> x2, 260 -> x1.5, 390 -> x1),
labelled, and stacked side by side. Writes REVIEW_DIR/videos/*.mp4, REVIEW_DIR/stills/*.png and an index.
"""
import os, subprocess, sys, json, glob

src, dst = sys.argv[1], sys.argv[2]
frames = os.path.join(src, "frames")
os.makedirs(os.path.join(dst, "videos"), exist_ok=True)
os.makedirs(os.path.join(dst, "stills"), exist_ok=True)
FONT = next((f for f in ["/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"] if os.path.exists(f)), None)
NAMES = {"cpu": "CPU (current)", "gpu": "Metal (port)", "gpu+": "Metal+ (enhanced)"}

def label(r, res):
    return f"{NAMES.get(r, r)} {res}"

def compose(name, panels, title):
    """panels: list of (dir, label). Writes videos/name.mp4 and three stills."""
    panels = [(d, l) for d, l in panels if os.path.isdir(d) and glob.glob(os.path.join(d, "*.png"))]
    if len(panels) < 2:
        print("skip", name, "(panels missing)"); return None
    n = min(len(glob.glob(os.path.join(d, "*.png"))) for d, _ in panels)
    args = ["ffmpeg", "-loglevel", "error", "-y"]
    for d, _ in panels:
        args += ["-framerate", "30", "-i", os.path.join(d, "%05d.png")]
    fl = []
    for i, (d, l) in enumerate(panels):
        f = f"[{i}:v]scale=-2:846:flags=neighbor,setsar=1,pad=iw+6:846+44:3:44:color=0x0B2448"
        if FONT:
            txt = l.replace(":", "\\:")
            f += f",drawtext=fontfile={FONT}:text='{txt}':x=10:y=12:fontsize=20:fontcolor=white"
        fl.append(f + f"[p{i}]")
    fl.append("".join(f"[p{i}]" for i in range(len(panels))) + f"hstack=inputs={len(panels)}[v]")
    out = os.path.join(dst, "videos", name + ".mp4")
    args += ["-filter_complex", ";".join(fl), "-map", "[v]", "-frames:v", str(n), "-c:v", "libx264", "-pix_fmt", "yuv420p",
             "-crf", "24", "-preset", "medium", "-movflags", "+faststart", out]
    subprocess.run(args, check=True)
    # stills at 25 / 50 / 75 percent
    for k, frac in enumerate([0.25, 0.5, 0.75]):
        t = int(n * frac)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", out, "-vf", f"select=eq(n\\,{t})", "-frames:v", "1",
                        os.path.join(dst, "stills", f"{name}_{k + 1}.png")], check=True)
    print("wrote", out, n, "frames,", os.path.getsize(out) // 1024, "KB")
    return {"video": f"videos/{name}.mp4", "title": title, "frames": n, "panels": [l for _, l in panels]}

index = []
for sc in sorted(os.listdir(frames)) if os.path.isdir(frames) else []:
    d = os.path.join(frames, sc)
    P = lambda r, res: (os.path.join(d, f"{r}_{res}"), label(r, res))
    index.append(compose(f"{sc}_compare", [P("cpu", "130x282"), P("gpu", "130x282"), P("gpu+", "260x564"), P("gpu+", "390x846")],
                         f"{sc}: current CPU renderer vs Metal at 130x282, and Metal+ at 2x and 3x"))
    if sc.endswith("_chase") and os.path.isdir(os.path.join(d, "cpu_390x846")):
        index.append(compose(f"{sc}_cpu_resolutions", [P("cpu", r) for r in ["130x282", "195x423", "260x564", "390x846"]],
                             f"{sc}: the current CPU renderer at the four internal resolutions"))
    if sc.endswith("_chase") and os.path.isdir(os.path.join(d, "gpu+_195x423")):
        index.append(compose(f"{sc}_gpu_resolutions", [P("gpu+", r) for r in ["130x282", "195x423", "260x564", "390x846"]],
                             f"{sc}: Metal+ at the four internal resolutions"))
index = [i for i in index if i]
for f in ["bench.json"]:
    if os.path.exists(os.path.join(src, f)):
        subprocess.run(["cp", os.path.join(src, f), dst])
with open(os.path.join(dst, "index.json"), "w") as fh:
    json.dump(index, fh, indent=1)
print(len(index), "videos")
