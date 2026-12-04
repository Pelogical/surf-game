// Usage: node tools/wavegen/generate.mjs <breakId> <seed> [count] [--out dir]
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, loadContent } from '../load-content.mjs';
import { generateWave, certifyWave } from './wavegen.mjs';

const [breakId = 'newport', seedArg = '1', countArg = '1'] = process.argv.slice(2).filter(a => !a.startsWith('--'));
const outIdx = process.argv.indexOf('--out');
const content = loadContent();
for (let i = 0; i < +countArg; i++) {
  const wave = certifyWave(content, generateWave(content, breakId, +seedArg + i));
  if (outIdx > 0) {
    const dir = join(ROOT, process.argv[outIdx + 1]); mkdirSync(dir, { recursive: true });
    writeFileSync(join(dir, wave.id + '.json'), JSON.stringify(wave, null, 1) + '\n');
    console.log('wrote', wave.id, 'playable', wave.reference.playable, 'ref', wave.reference.perfectBotMilli);
  } else console.log(JSON.stringify(wave, null, 1));
}
