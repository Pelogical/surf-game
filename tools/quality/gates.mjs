#!/usr/bin/env node
// Evaluates tools/quality/gates.json for one commit or pull request and prints a machine-readable report
// (schema surf.quality-report/1). Read-only: it only reads git history and GitHub run metadata through `gh api`.
//
//   node tools/quality/gates.mjs --pr 61                 # PR head, stage "pr", plus independent-review evidence
//   node tools/quality/gates.mjs --sha origin/integration/rc --stage rc
//   node tools/quality/gates.mjs --sha HEAD --stage testflight --out report.json
//
// Needs: gh (authenticated), git history of the commit (fetch --depth 50 is enough), GITHUB_REPOSITORY or --repo.
// Exit: 0 every gate required for the stage passed; 1 something required is not passing; 2 could not evaluate.
//
// Evidence rules (same as the TestFlight gate, game/ci/native-evidence.sh):
// - A source passes only on a completed run whose latest attempt has the named job concluding "success" and each
//   named step reporting "success". Skipped steps/jobs are not_run. Cancelled runs are ignored (no evidence).
// - Evidence for an ancestor counts only if the gate's paths are byte-identical between it and the commit
//   (*.md ignored). That ties every verdict to the exact commit, run id and attempt it came from.
// - The jobs API reports a failed continue-on-error step as "success"; the job conclusion is therefore always
//   required, and ios-native's final "Fail if any tests failed" step is listed where it matters.
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));
const args = Object.fromEntries(process.argv.slice(2).reduce((acc, a, i, all) => {
  if (a.startsWith('--')) acc.push([a.slice(2), all[i + 1] && !all[i + 1].startsWith('--') ? all[i + 1] : 'true']);
  return acc;
}, []));
const repo = args.repo || process.env.GITHUB_REPOSITORY || 'Pelogical/surf-game';
const registry = JSON.parse(readFileSync(args.gates || path.join(here, 'gates.json'), 'utf8'));
const RC_BRANCHES = new Set(['integration/rc', 'production']);

let apiErrors = 0;
const sh = (cmd, argv, opts = {}) => execFileSync(cmd, argv, { encoding: 'utf8', maxBuffer: 64 << 20, ...opts });
const git = (...a) => sh('git', a).trim();
const gitQuiet = (...a) => { try { execFileSync('git', a, { stdio: 'ignore' }); return true; } catch { return false; } };
const cache = new Map();
function api(route) {
  if (cache.has(route)) return cache.get(route);
  let v = null;
  try { v = JSON.parse(sh('gh', ['api', route], { stdio: ['ignore', 'pipe', 'pipe'] })); } catch { apiErrors++; }
  cache.set(route, v);
  return v;
}
function apiAll(route, key) { // page with per_page=100&page=N (--paginate can stop after page 1)
  const out = [];
  for (let page = 1; page < 20; page++) {
    const r = api(`${route}${route.includes('?') ? '&' : '?'}per_page=100&page=${page}`);
    if (!r) break;
    const items = key ? r[key] : r;
    out.push(...items);
    if (items.length < 100) break;
  }
  return out;
}

let pr = null;
let sha;
if (args.pr) {
  pr = api(`repos/${repo}/pulls/${args.pr}`);
  if (!pr) { console.error(`Cannot read PR ${args.pr}`); process.exit(2); }
  sha = pr.head.sha;
  if (!gitQuiet('cat-file', '-e', `${sha}^{commit}`)) {
    gitQuiet('fetch', '-q', '--depth=50', 'origin', `pull/${args.pr}/head`);
  }
} else {
  sha = git('rev-parse', '--verify', `${args.sha || 'HEAD'}^{commit}`);
}
const stage = args.stage || (pr ? 'pr' : 'rc');
const history = git('rev-list', '--first-parent', '-n', '30', sha).split('\n').filter(Boolean);

const pathspec = (paths) => [...paths, ':(exclude)*.md'];
const hasContent = (paths) => sh('git', ['ls-tree', '-r', '--name-only', sha, '--', ...paths]).trim().length > 0;
const sameTree = (c, paths) => c === sha || gitQuiet('diff', '--quiet', c, sha, '--', ...pathspec(paths));
const runsFor = (c) => apiAll(`repos/${repo}/actions/runs?head_sha=${c}`, 'workflow_runs');

function judgeRun(run, src) {
  const base = { commit: run.head_sha, run_id: run.id, run_attempt: run.run_attempt, event: run.event,
    branch: run.head_branch, url: `${run.html_url}/attempts/${run.run_attempt}` };
  if (run.status !== 'completed') return { ...base, status: 'pending', reason: `run ${run.status}` };
  const jobs = api(`repos/${repo}/actions/runs/${run.id}/attempts/${run.run_attempt}/jobs?per_page=100`);
  if (!jobs) return { ...base, status: 'error', reason: 'could not read jobs' };
  const job = jobs.jobs.find((j) => j.name === src.job);
  if (!job) return { ...base, status: 'not_run', reason: `no job ${src.job}` };
  if (job.conclusion === 'skipped') return { ...base, status: 'not_run', reason: `job ${src.job} skipped` };
  if (job.conclusion === 'cancelled') return { ...base, status: 'cancelled', reason: `job ${src.job} cancelled` };
  for (const name of src.steps || []) {
    const st = job.steps.find((s) => s.name === name);
    if (!st) return { ...base, status: 'not_run', reason: `missing step: ${name}` };
    if (st.conclusion === 'skipped') return { ...base, status: 'not_run', reason: `skipped: ${name}` };
    if (st.conclusion !== 'success') return { ...base, status: 'fail', reason: `${st.conclusion}: ${name}` };
  }
  if (job.conclusion !== 'success') return { ...base, status: 'fail', reason: `job ${src.job} ${job.conclusion}` };
  return { ...base, status: 'pass', reason: null };
}

function evalSource(src) {
  if (src.stages && !src.stages.includes(stage)) return { source: src, status: 'not_applicable', reason: `not checked at stage ${stage}` };
  if (src.native_evidence) {
    let status = 'fail', reason = '';
    try { reason = sh(path.join(here, '../../game/ci/native-evidence.sh'), [sha], { stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, GITHUB_REPOSITORY: repo } }).trim(); status = 'pass'; }
    catch (e) { reason = String(e.stdout || '').trim().split('\n').pop().replace(/^::error::/, ''); status = e.status === 2 ? 'error' : 'fail'; }
    return { source: { native_evidence: true }, status, reason };
  }
  if (src.pr_review) return evalReview();
  if (!hasContent(src.paths)) return { source: src, status: 'not_applicable', reason: 'no files in these paths' };
  const strictNative = src.workflow === 'ios-native' && stage !== 'pr';
  for (const c of history) {
    if (!sameTree(c, src.paths)) break; // older commits differ in these paths: their evidence does not cover this tree
    const runs = runsFor(c).filter((r) => r.name === src.workflow)
      .filter((r) => !strictNative || ((r.event === 'push' || r.event === 'workflow_dispatch') && RC_BRANCHES.has(r.head_branch)));
    const judged = runs.map((r) => judgeRun(r, src)).filter((j) => j.status !== 'cancelled');
    if (!judged.length) continue; // no evidence on this commit: try an older identical one
    const pick = judged.find((j) => j.status === 'pass') || judged.find((j) => j.status === 'pending')
      || judged.find((j) => j.status === 'error') || judged[0];
    return { source: src, ...pick, inherited: c !== sha };
  }
  return { source: src, status: 'not_run', reason: strictNative
    ? 'no ios-native push/dispatch on integration/rc or production covers this tree'
    : `no ${src.workflow} run covers this tree (last ${history.length} commits)` };
}

function evalReview() {
  // Every reviewer's verdict on the exact head commit is collected; then any fail wins, then any pending, then pass.
  // One reviewer's pass never overrides another's requested changes or unresolved findings.
  if (!pr) return { source: { pr_review: true }, status: 'not_run', reason: 'only evaluated with --pr' };
  const marker = registry.gates.find((g) => g.id === 'independent_review').marker;
  const comments = apiAll(`repos/${repo}/issues/${pr.number}/comments`);
  const reviews = apiAll(`repos/${repo}/pulls/${pr.number}/reviews`);
  const verdicts = [];
  // 1. Markers: <!-- surf-independent-review: reviewer=X verdict=approve|changes commit=SHA -->
  const allMarks = [...comments, ...reviews].filter((x) => (x.body || '').includes(marker)).map((x) => {
    const m = Object.fromEntries([...(x.body.split(marker)[1] || '').split('-->')[0].matchAll(/(\w+)=(\S+)/g)].map((y) => [y[1], y[2]]));
    return { ...m, url: x.html_url };
  });
  for (const m of allMarks.filter((m) => m.commit && m.commit.length >= 7 && sha.startsWith(m.commit))) {
    if (m.verdict === 'changes') verdicts.push({ status: 'fail', reviewer: m.reviewer, reason: `${m.reviewer} requested changes`, url: m.url });
    else if (m.verdict === 'approve') verdicts.push({ status: 'pass', reviewer: m.reviewer, reason: `${m.reviewer} approved`, url: m.url });
  }
  // 2. Codex GitHub review: summary comment with <!-- codex-review-state:v1 {...} --> for the reviewed commit.
  for (const c of comments.filter((x) => (x.body || '').includes('codex-review-state:v1'))) {
    let st = null;
    try {
      const raw = c.body.split('codex-review-state:v1')[1].split('-->')[0].replace(/&#123;/g, '{').replace(/&#125;/g, '}');
      st = JSON.parse(raw).code_review;
    } catch { continue; }
    if (!st || st.commit_sha !== sha) continue;
    const v = { reviewer: 'codex (GitHub)', url: c.html_url };
    if (st.status !== 'completed') verdicts.push({ ...v, status: 'pending', reason: `codex review ${st.status}` });
    else if (st.has_unresolved_findings) verdicts.push({ ...v, status: 'fail', reason: 'codex review has unresolved findings' });
    else if (st.has_unresolved_findings === false) verdicts.push({ ...v, status: 'pass', reason: `codex review completed, ${st.has_any_findings ? 'findings resolved' : 'no findings'}` });
  }
  // 3. Bot reviews on the head commit: CHANGES_REQUESTED or a P0/P1 finding (review or inline) fails;
  //    APPROVED, or COMMENTED without P0/P1, passes.
  const bots = reviews.filter((r) => r.user?.type === 'Bot' && r.commit_id === sha);
  if (bots.length) {
    const inline = apiAll(`repos/${repo}/pulls/${pr.number}/comments`);
    const severe = (r) => [r.body || '', ...inline.filter((c) => c.pull_request_review_id === r.id).map((c) => c.body || '')]
      .some((b) => /\bP[01]\b/.test(b));
    for (const r of bots) {
      const v = { reviewer: r.user.login, url: r.html_url };
      if (r.state === 'CHANGES_REQUESTED' || severe(r)) verdicts.push({ ...v, status: 'fail', reason: `${r.user.login} ${r.state} with P0/P1 or changes` });
      else if (r.state === 'APPROVED' || r.state === 'COMMENTED') verdicts.push({ ...v, status: 'pass', reason: `${r.user.login} ${r.state}, no P0/P1` });
    }
  }
  for (const want of ['fail', 'pending', 'pass']) {
    const hit = verdicts.filter((v) => v.status === want);
    if (hit.length) return { source: { pr_review: true }, status: want, reason: hit.map((v) => v.reason).join('; '),
      reviewers: verdicts.map((v) => ({ reviewer: v.reviewer, status: v.status, url: v.url })), url: hit[0].url };
  }
  const stale = allMarks[allMarks.length - 1];
  return { source: { pr_review: true }, status: 'not_run', reason: stale
    ? `no independent review of ${sha.slice(0, 7)}; latest is ${stale.reviewer} ${stale.verdict} on ${stale.commit}` : 'no independent review of this exact commit', url: stale?.url };
}

const order = ['error', 'fail', 'pending', 'not_run', 'pass', 'not_applicable'];
const gates = registry.gates.map((g) => {
  const sources = g.evidence.map(evalSource);
  let status = sources.length ? sources.map((s) => s.status).sort((a, b) => order.indexOf(a) - order.indexOf(b))[0] : 'not_run';
  if (g.automation === 'not_built') status = 'not_run';
  if (status === 'error') status = 'not_run';
  return { id: g.id, title: g.title, required: g.required_for.includes(stage), automation: g.automation, owner: g.owner,
    status, sources: sources.map(({ source, ...rest }) => ({ workflow: source.workflow, job: source.job, steps: source.steps, ...rest })) };
});
const blocking = gates.filter((g) => g.required && !['pass', 'not_applicable'].includes(g.status)).map((g) => `${g.id}: ${g.status}`);
const report = {
  schema: 'surf.quality-report/1', generated_at: new Date().toISOString(), repository: repo, commit: sha,
  pr: pr ? pr.number : null, stage, verdict: apiErrors && blocking.length ? 'unknown' : blocking.length ? 'blocked' : 'pass',
  blocking, api_errors: apiErrors, gates,
};
const json = JSON.stringify(report, null, 2);
if (args.out) writeFileSync(args.out, json + '\n');
if (args.format === 'json' || (!args.format && !process.stdout.isTTY && !args.out)) console.log(json);
else {
  console.log(`Quality gates for ${sha.slice(0, 7)}${pr ? ` (PR ${pr.number})` : ''}, stage ${stage}: ${report.verdict.toUpperCase()}`);
  for (const g of gates) {
    const s = g.sources.find((x) => x.status === g.status) || g.sources[0] || {};
    const where = s.run_id ? ` run ${s.run_id}#${s.run_attempt}${s.inherited ? ` (from ${s.commit.slice(0, 7)})` : ''}` : '';
    console.log(`  ${g.required ? '*' : ' '} ${g.status.padEnd(14)} ${g.id.padEnd(22)}${where}${s.reason ? `  ${s.reason}` : ''}`);
  }
  console.log('  (* = required at this stage)');
}
process.exit(report.verdict === 'pass' ? 0 : report.verdict === 'unknown' ? 2 : 1);
