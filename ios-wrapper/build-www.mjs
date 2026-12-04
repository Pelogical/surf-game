// Copies the browser game into ./www so the app runs fully offline. Nothing in ../prototype or ../data is changed.
import { cpSync, rmSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const here = dirname(fileURLToPath(import.meta.url)), root = join(here, '..'), out = join(here, 'www');
rmSync(out, { recursive: true, force: true }); mkdirSync(out);
cpSync(join(root, 'prototype'), join(out, 'prototype'), { recursive: true });
cpSync(join(root, 'data'), join(out, 'data'), { recursive: true });
writeFileSync(join(out, 'index.html'), '<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=prototype/index.html"><script>location.replace("prototype/index.html")</script>\n');
console.log('www built');
