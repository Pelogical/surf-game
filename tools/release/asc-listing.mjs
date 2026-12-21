// App Store Connect listing: reads (inspect) or fills (apply) SURF.EXE's App Store page, up to and never including
// Submit for Review. Node built-ins only (crypto, fetch). Never prints key material.
//   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_FILE  node tools/release/asc-listing.mjs inspect|apply [screenshotDir]
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const ARG = process.argv[2] || 'inspect';
const MODE = ARG === 'apply-noshots' ? 'apply' : ARG;
const SHOTS = ARG === 'apply-noshots' ? '' : (process.argv[3] || '');
const BUNDLE = 'com.pelogical.surfexe';
const API = 'https://api.appstoreconnect.apple.com';
const L = JSON.parse(fs.readFileSync(new URL('./asc-listing.json', import.meta.url)));

function token() {
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const h = b64({ alg: 'ES256', kid: process.env.ASC_KEY_ID, typ: 'JWT' });
  const p = b64({ iss: process.env.ASC_ISSUER_ID, iat: now, exp: now + 1100, aud: 'appstoreconnect-v1' });
  const key = crypto.createPrivateKey(fs.readFileSync(process.env.ASC_KEY_FILE));
  const sig = crypto.sign('sha256', Buffer.from(`${h}.${p}`), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url');
  return `${h}.${p}.${sig}`;
}
let TOK = token(), TOKAT = Date.now();
async function api(method, url, body) {
  if (Date.now() - TOKAT > 15 * 60 * 1000) { TOK = token(); TOKAT = Date.now(); }
  const r = await fetch(url.startsWith('http') ? url : API + url, {
    method, headers: { Authorization: `Bearer ${TOK}`, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  const t = await r.text();
  const j = t ? JSON.parse(t) : {};
  if (!r.ok) { console.log(`!! ${method} ${url} -> ${r.status}: ${JSON.stringify(j.errors?.map(e => e.detail || e.title))}`); return null; }
  return j;
}
const show = (label, o) => console.log(`${label}: ${JSON.stringify(o)}`);

const apps = await api('GET', `/v1/apps?filter[bundleId]=${BUNDLE}`);
const app = apps?.data?.[0];
if (!app) { console.log('No app record for', BUNDLE); process.exit(1); }
show('app', { id: app.id, name: app.attributes.name, sku: app.attributes.sku, primaryLocale: app.attributes.primaryLocale });
const locale = app.attributes.primaryLocale;

// App info (name, subtitle, privacy URL, categories): the one not yet live.
const infos = await api('GET', `/v1/apps/${app.id}/appInfos?include=primaryCategory,primarySubcategoryOne,primarySubcategoryTwo,secondaryCategory`);
for (const i of infos?.data || []) show('appInfo', { id: i.id, state: i.attributes.appStoreState || i.attributes.state, ageRating: i.attributes.appStoreAgeRating, rel: Object.fromEntries(Object.entries(i.relationships || {}).filter(([k]) => /ategory/.test(k)).map(([k, v]) => [k, v.data?.id ?? null])) });
const info = (infos?.data || []).find(i => !/READY_FOR_SALE|READY_FOR_DISTRIBUTION/.test(i.attributes.appStoreState || i.attributes.state || '')) || infos?.data?.[0];
const infoLocs = await api('GET', `/v1/appInfos/${info.id}/appInfoLocalizations`);
for (const l of infoLocs?.data || []) show('appInfoLocalization', { id: l.id, ...l.attributes });

// The version waiting to be submitted.
const vers = await api('GET', `/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&include=build`);
for (const v of vers?.data || []) show('version', { id: v.id, ...v.attributes, build: v.relationships?.build?.data?.id ?? null });
const ver = (vers?.data || []).find(v => /PREPARE_FOR_SUBMISSION|DEVELOPER_REJECTED|REJECTED|METADATA_REJECTED/.test(v.attributes.appStoreState || v.attributes.appVersionState || ''));
if (!ver) { console.log('No editable version'); }
const vlocs = ver ? await api('GET', `/v1/appStoreVersions/${ver.id}/appStoreVersionLocalizations`) : null;
for (const l of vlocs?.data || []) show('versionLocalization', { id: l.id, ...l.attributes, description: (l.attributes.description || '').slice(0, 60) });
const vloc = (vlocs?.data || []).find(l => l.attributes.locale === locale) || vlocs?.data?.[0];
const sets = vloc ? await api('GET', `/v1/appStoreVersionLocalizations/${vloc.id}/appScreenshotSets?include=appScreenshots`) : null;
for (const s of sets?.data || []) show('screenshotSet', { id: s.id, type: s.attributes.screenshotDisplayType, count: s.relationships?.appScreenshots?.data?.length ?? 0 });
const builds = await api('GET', `/v1/builds?filter[app]=${app.id}&sort=-uploadedDate&limit=5`);
for (const b of builds?.data || []) show('build', { id: b.id, version: b.attributes.version, state: b.attributes.processingState, uploaded: b.attributes.uploadedDate, expired: b.attributes.expired });
const age = await api('GET', `/v1/appInfos/${info.id}/ageRatingDeclaration`);
show('ageRatingDeclaration(present)', !!age?.data);

if (MODE === 'categories') {
  const c = await api('GET', '/v1/appCategories?filter[platforms]=IOS&include=subcategories&limit=200');
  for (const x of c?.data || []) console.log('category', x.id, JSON.stringify((x.relationships?.subcategories?.data || []).map(s => s.id)));
  process.exit(0);
}
if (MODE !== 'apply') process.exit(0);
console.log('--- apply ---');

// Name, subtitle, privacy policy URL.
const il = (infoLocs?.data || []).find(l => l.attributes.locale === locale);
if (il) await api('PATCH', `/v1/appInfoLocalizations/${il.id}`, { data: { type: 'appInfoLocalizations', id: il.id, attributes: { name: L.name, subtitle: L.subtitle, privacyPolicyUrl: L.privacyPolicyUrl } } }) && console.log('ok app name, subtitle, privacy URL');
// Categories: Games, with Sports and Casual (Apple has no Arcade game subcategory) as its two game subcategories.
await api('PATCH', `/v1/appInfos/${info.id}`, { data: { type: 'appInfos', id: info.id, relationships: {
  primaryCategory: { data: { type: 'appCategories', id: 'GAMES' } },
  primarySubcategoryOne: { data: { type: 'appCategories', id: 'GAMES_SPORTS' } },
  primarySubcategoryTwo: { data: { type: 'appCategories', id: 'GAMES_CASUAL' } } } } }) && console.log('ok categories');
if (!ver) process.exit(1);
// Copyright and manual release.
await api('PATCH', `/v1/appStoreVersions/${ver.id}`, { data: { type: 'appStoreVersions', id: ver.id, attributes: { copyright: L.copyright, releaseType: 'MANUAL' } } }) && console.log('ok copyright, manual release');
// Description, keywords, promo text, URLs.
if (vloc) await api('PATCH', `/v1/appStoreVersionLocalizations/${vloc.id}`, { data: { type: 'appStoreVersionLocalizations', id: vloc.id, attributes: {
  description: L.description, keywords: L.keywords, promotionalText: L.promotionalText, supportUrl: L.supportUrl, marketingUrl: L.marketingUrl } } }) && console.log('ok description, keywords, promo, URLs');

// Screenshots: replace the 6.9-inch set with the files in SHOTS (sorted by name).
if (vloc && SHOTS) {
  const files = fs.readdirSync(SHOTS).filter(f => f.endsWith('.png')).sort();
  const TYPE = L.screenshotDisplayType;
  let set = (sets?.data || []).find(s => s.attributes.screenshotDisplayType === TYPE);
  if (!set) set = (await api('POST', '/v1/appScreenshotSets', { data: { type: 'appScreenshotSets', attributes: { screenshotDisplayType: TYPE },
    relationships: { appStoreVersionLocalization: { data: { type: 'appStoreVersionLocalizations', id: vloc.id } } } } }))?.data;
  if (!set) process.exit(1);
  const old = await api('GET', `/v1/appScreenshotSets/${set.id}/appScreenshots`);
  for (const s of old?.data || []) await api('DELETE', `/v1/appScreenshots/${s.id}`);
  for (const f of files) {
    const buf = fs.readFileSync(path.join(SHOTS, f));
    const res = await api('POST', '/v1/appScreenshots', { data: { type: 'appScreenshots', attributes: { fileName: f, fileSize: buf.length },
      relationships: { appScreenshotSet: { data: { type: 'appScreenshotSets', id: set.id } } } } });
    if (!res) continue;
    for (const op of res.data.attributes.uploadOperations) {
      const part = buf.subarray(op.offset, op.offset + op.length);
      const headers = Object.fromEntries(op.requestHeaders.map(h => [h.name, h.value]));
      const r = await fetch(op.url, { method: op.method, headers, body: part });
      if (!r.ok) console.log(`!! upload part ${f} -> ${r.status}`);
    }
    const md5 = crypto.createHash('md5').update(buf).digest('hex');
    await api('PATCH', `/v1/appScreenshots/${res.data.id}`, { data: { type: 'appScreenshots', id: res.data.id, attributes: { uploaded: true, sourceFileChecksum: md5 } } }) && console.log('ok screenshot', f);
  }
}

// Build: the newest processed build of this version, if asked for.
if (L.attachNewestBuild) {
  const want = String(L.attachBuild || '');
  const b = (builds?.data || []).find(b => b.attributes.processingState === 'VALID' && !b.attributes.expired && (!want || b.attributes.version === want));
  if (!b) console.log(`!! build ${want || 'newest'} is not processed yet`);
  if (b) await api('PATCH', `/v1/appStoreVersions/${ver.id}/relationships/build`, { data: { type: 'builds', id: b.id } }) !== null && console.log('ok build', b.attributes.version);
}
console.log('Done. Nothing was submitted for review.');
