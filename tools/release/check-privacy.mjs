#!/usr/bin/env node
// Release readiness (WS06): every "required reason" API the Swift code uses must be declared in the privacy
// manifest, and the manifest must not declare tracking or collected data the game does not have.
// Apple's list: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
// Usage: node tools/release/check-privacy.mjs   (exit 1 on a problem)
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const root = new URL('../../', import.meta.url).pathname;
const manifest = readFileSync(join(root, 'game/App/PrivacyInfo.xcprivacy'), 'utf8');

// Category -> symbols that trigger it (a practical subset of Apple's list for a Swift game).
const categories = {
  NSPrivacyAccessedAPICategoryUserDefaults: [/\bUserDefaults\b/, /\bNSUserDefaults\b/, /@AppStorage\b/],
  NSPrivacyAccessedAPICategorySystemBootTime: [/\bsystemUptime\b/, /\bmach_absolute_time\b/, /\bCACurrentMediaTime\b/],
  NSPrivacyAccessedAPICategoryFileTimestamp: [/\.creationDate\b/, /\.modificationDate\b/, /contentModificationDate/,
    /creationDateKey/, /\bgetattrlist\b/, /(?<![\w.])[lf]?stat\([^)]*&/],
  NSPrivacyAccessedAPICategoryDiskSpace: [/volumeAvailableCapacity/, /systemFreeSize/, /\bstatfs\(/, /\bstatvfs\(/],
  NSPrivacyAccessedAPICategoryActiveKeyboards: [/\bactiveInputModes\b/],
};

function swiftFiles(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (name === '.build' || name === 'Tests' || name.endsWith('Tests')) continue;
    if (statSync(p).isDirectory()) out.push(...swiftFiles(p));
    else if (name.endsWith('.swift')) out.push(p);
  }
  return out;
}
// Shipping code only: the app and the packages it links (tests are not in the binary).
const files = [join(root, 'game/App'), join(root, 'game/SurfCore/Sources'), join(root, 'game/SurfMeta/Sources')]
  .concat(['game/SurfFrontEnd/Sources'].map((d) => join(root, d)).filter((d) => { try { return statSync(d).isDirectory(); } catch { return false; } }))
  .flatMap(swiftFiles);

let problems = 0;
for (const [cat, patterns] of Object.entries(categories)) {
  const hits = [];
  for (const f of files) {
    const lines = readFileSync(f, 'utf8').split('\n');
    lines.forEach((line, i) => {
      const code = line.replace(/\/\/.*$/, '');
      if (patterns.some((re) => re.test(code))) hits.push(`${f.replace(root, '')}:${i + 1}`);
    });
  }
  const declared = manifest.includes(`<string>${cat}</string>`);
  if (hits.length && !declared) {
    problems++;
    console.log(`MISSING  ${cat} is used but not declared in PrivacyInfo.xcprivacy:\n  ${hits.slice(0, 8).join('\n  ')}`);
  } else if (!hits.length && declared) {
    console.log(`note     ${cat} is declared but no use was found (harmless; remove if truly unused)`);
  } else if (hits.length) {
    console.log(`ok       ${cat} (${hits.length} uses, declared)`);
  }
}
if (!/<key>NSPrivacyTracking<\/key>\s*<false\/>/.test(manifest)) { problems++; console.log('MISSING  NSPrivacyTracking must be false'); }
if (!/<key>NSPrivacyCollectedDataTypes<\/key>\s*<array\/>/.test(manifest)) console.log('note     collected data types are declared: check App Store Connect privacy answers match');

// Networking would contradict "Data Not Collected" / offline: flag any URLSession or ad SDK use.
for (const f of files) {
  const src = readFileSync(f, 'utf8');
  if (/\bURLSession\b|\bGADMobileAds\b|\bASIdentifierManager\b|\bATTrackingManager\b/.test(src)) {
    problems++; console.log(`REVIEW   networking/ads/tracking API in ${f.replace(root, '')}: the game is offline with no data collected`);
  }
}
console.log(problems ? `\n${problems} problem(s)` : '\nprivacy manifest matches the code');
process.exit(problems ? 1 : 0);
