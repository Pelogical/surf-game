// SURF.EXE pixel look v2: whole scene rendered at low resolution (130 x 282 art px, 3 pt each) with limited palettes.
const R1 = window.RIG1, MOVES = window.MOVES;
const W = 130, H = 282, PX = 3, S = 44;
const PAL = {
  day: { sky: ['#7EC8F0', '#9ED6F4', '#C2E6F8', '#E4F5FC'], cloud: ['#FFFFFF', '#D8EEF8'], sea: ['#2160A8', '#2C74BC', '#3B8ACB'],
    face: ['#0F2E5C', '#143E78', '#1A5194', '#2366AE', '#2F7EC4', '#4096D4', '#58AEE0'], dash: ['#6CC0EA', '#9AD8F2', '#2A6AB0'],
    flat: ['#3C9AD6', '#58B2E2', '#7CC8EC'], foam: ['#FFFFFF', '#E6FBFF', '#A8E8F8', '#5FB6E6'], ink: '#0B2448', sun: '#FFF6D0', glint: '#E6FBFF' },
  gold: { sky: ['#56688A', '#A8707A', '#E08A5C', '#F4B46A'], cloud: ['#F6C27A', '#D9806A'], sea: ['#2A3F66', '#34587A', '#3F6E86'],
    face: ['#132A44', '#183652', '#1F4762', '#285A72', '#346E80', '#46848C', '#5E9A98'], dash: ['#F4C47A', '#FFE6A8', '#2C4C66'],
    flat: ['#4A7E8C', '#5E9294', '#7AA8A0'], foam: ['#FFF4DC', '#F2E2C8', '#B8C8C8', '#7A98A4'], ink: '#101E34', sun: '#FFF2B0', glint: '#FFE6A8' },
};
let pal = 'day', speed = 0.7, playing = true, moveSel = null;
const hex = h => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const P = {}; for (const k in PAL) { P[k] = {}; for (const [n, v] of Object.entries(PAL[k])) P[k][n] = Array.isArray(v) ? v.map(hex) : hex(v); }
function rnd(s) { return () => { s = (s * 1103515245 + 12345) & 0x7fffffff; return s / 0x7fffffff; }; }
const hsh = (a, b) => { let h = (a * 374761393 + b * 668265263) | 0; h = (h ^ (h >>> 13)) * 1274126177 | 0; return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
