# Pixel look v3: procedural 3D wave

wave3d.js builds the wave from connected cross-sections along X (down the line), Y (up), Z (shoreward).
Each section's lifecycle phase is (Xb - X) / LP: < 0 swell/shoulder/steepening, 0 pocket, 0..1 pitching lip
(overhang, barrel ceiling), 1 impact, > 1 whitewater. Xb advances at PEEL, so the break peels down the line.
Water texture advects toward the lip tip (up the face, over the crest, down the lip) independently of geometry;
whitewater texture surges shoreward; spray and impact foam are world-space particles.
Camera: behind/above the rider looking down +X, wall on the right for a right-hand wave.
Rendered with a small z-buffered triangle rasterizer straight into the 130x282 pixel buffer.

Build: app.js = parts_head.js + defs.js + parts_rider.js + wave4.js + parts_ctl.js (wave3d.js = previous pass);
index.html = head.html + moves.json + rig1.js + app.js (see ../README.md).
