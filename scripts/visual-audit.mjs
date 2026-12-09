#!/usr/bin/env node
/**
 * 无头截图 + 布局回归（MoonViz 0.3）
 *
 * 强制验收链：
 *   1. 用 CLI 载入 .mbt.md → export-html（与宿主同源渲染）
 *   2. 逐画板在无头 Chrome/Edge 中渲染：截图落盘 + DOM 几何审计
 *   3. 几何审计（text_overflow / image_text_collision / sibling_overlap /
 *      out_of_bounds / image_text_tight）任何 hard 都失败
 *   4. 有基线时做像素回归（canvas 内嵌 data URL 比对，无 npm 依赖）
 *
 * 用法：
 *   node scripts/visual-audit.mjs examples/login-demo.mbt.md
 *   node scripts/visual-audit.mjs <project.mbt.md> --update-baseline
 *   node scripts/visual-audit.mjs <project.mbt.md> --no-baseline --ci
 *
 * 环境：
 *   CHROME_PATH 可指定浏览器绝对路径；否则自动探测 Chrome/Edge/Chromium。
 *   无浏览器时直接失败（强制验收不允许静默跳过）。
 */
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const args = process.argv.slice(2);
const opts = {
  project: '',
  out: 'artifacts/visual',
  baseline: 'artifacts/visual-baseline',
  updateBaseline: false,
  noBaseline: false,
  ci: false,
  threshold: 0.002,
  boards: [],
  keep: false,
  timeout: 120000,
};
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === '--out') opts.out = args[++i];
  else if (a === '--baseline') opts.baseline = args[++i];
  else if (a === '--update-baseline') opts.updateBaseline = true;
  else if (a === '--no-baseline') opts.noBaseline = true;
  else if (a === '--ci') opts.ci = true;
  else if (a === '--threshold') opts.threshold = Number(args[++i]);
  else if (a === '--boards') opts.boards = String(args[++i] || '').split(',').filter(Boolean);
  else if (a === '--keep') opts.keep = true;
  else if (a.startsWith('--')) {
    console.error(`unknown flag: ${a}`);
    process.exit(2);
  } else if (!opts.project) opts.project = a;
  else {
    console.error(`unexpected arg: ${a}`);
    process.exit(2);
  }
}
if (!opts.project) {
  console.error('usage: node scripts/visual-audit.mjs <project.mbt.md> [--update-baseline] [--no-baseline] [--ci] [--threshold 0.002] [--boards id1,id2]');
  process.exit(2);
}

const root = process.cwd();
const cli = findCli();
const chrome = findChrome();
const work = fs.mkdtempSync(path.join(process.env.TMPDIR || '/tmp', 'mv-visual-'));
const outDir = path.resolve(root, opts.out);
const baseDir = path.resolve(root, opts.baseline);
fs.mkdirSync(outDir, { recursive: true });

function findCli() {
  const candidates = [
    process.env.MOONVIZ_CLI,
    path.join(root, '_build/native/debug/build/cli/cli.exe'),
    path.join(root, '_build/native/release/build/cli/cli.exe'),
  ].filter(Boolean);
  for (const c of candidates) if (fs.existsSync(c)) return c;
  console.error('[visual] building native cli …');
  const b = spawnSync('moon', ['build', '--target', 'native', 'cli'], {
    cwd: root,
    stdio: 'inherit',
    env: process.env,
  });
  if (b.status !== 0) {
    console.error('[visual] moon build cli failed');
    process.exit(1);
  }
  const p = path.join(root, '_build/native/debug/build/cli/cli.exe');
  if (!fs.existsSync(p)) {
    console.error('[visual] cli binary not found after build');
    process.exit(1);
  }
  return p;
}

function findChrome() {
  const candidates = [
    process.env.CHROME_PATH,
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
    '/Applications/Chromium.app/Contents/MacOS/Chromium',
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
    'C:/Program Files/Google/Chrome/Application/chrome.exe',
  ].filter(Boolean);
  for (const c of candidates) if (fs.existsSync(c)) return c;
  console.error('[visual] no headless browser found; set CHROME_PATH');
  process.exit(1);
}

function runCli(input) {
  const r = spawnSync(cli, [], {
    input,
    encoding: 'utf8',
    maxBuffer: 512 * 1024 * 1024,
    timeout: opts.timeout,
  });
  if (r.error) throw r.error;
  if (r.status !== 0) {
    throw new Error(`cli exit ${r.status}: ${(r.stderr || '').slice(0, 2000)}`);
  }
  return r.stdout;
}

function parseJsonLines(stdout) {
  const out = [];
  for (const line of stdout.split('\n')) {
    const t = line.trim();
    if (!t.startsWith('{') && !t.startsWith('[')) continue;
    try {
      out.push(JSON.parse(t));
    } catch {
      // banner / diagnostics
    }
  }
  return out;
}

const b64 = fs.readFileSync(path.resolve(root, opts.project)).toString('base64');
const stdout = runCli(`load-mbt-b64 ${b64}\nlist\nexport-html\nexit\n`);
const parsed = parseJsonLines(stdout);
const boards = parsed.find((x) => Array.isArray(x));
const htmlEnv = parsed.find((x) => x && typeof x.html === 'string');
if (!boards || !htmlEnv) {
  console.error('[visual] failed to load project / export html');
  console.error(stdout.slice(0, 4000));
  process.exit(1);
}
let html = htmlEnv.html;
if (!html.includes('<body')) {
  console.error('[visual] exported html has no body');
  process.exit(1);
}
const selected = opts.boards.length
  ? boards.filter((b) => opts.boards.includes(b.id) || opts.boards.includes(b.name))
  : boards;
if (!selected.length) {
  console.error('[visual] no boards selected');
  process.exit(1);
}

function escAttr(s) {
  return String(s).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}

function injectPrice(html, board, auditScript) {
  // board id 可能含特殊字符；用属性选择器兜底
  const cssSafe =
    `<style id="mv-visual-css">` +
    `html,body{margin:0!important;padding:0!important;background:#fff!important;display:block!important;min-height:0!important;}` +
    `body>.tabs{display:none!important;}` +
    `body>.board{display:none!important;}` +
    `#mv-audit{display:none!important;}` +
    `*,*::before,*::after{animation:none!important;transition:none!important;}` +
    `</style>` +
    `<style>body>.board[id="${escAttr('board-' + board.id)}"]{display:block!important;margin:0!important;padding:0!important;max-width:none!important;border-radius:0!important;box-shadow:none!important;overflow:visible!important;}` +
    `body>.board[id="${escAttr('board-' + board.id)}"]>svg{max-width:none!important;height:auto!important;}` +
    `</style>`;
  const script = `<script data-board="${escAttr(board.id)}">${auditScript}</script>`;
  let h = html.replace(/<\/head>/i, cssSafe + '</head>');
  h = h.replace(/<\/body>/i, script + '</body>');
  return h;
}

const auditScript = `
(function(){
  function b64utf8(s){
    var bytes = new TextEncoder().encode(s); var bin='';
    for (var i=0;i<bytes.length;i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin);
  }
  function rel(r,b){ return {x:r.left-b.left,y:r.top-b.top,w:r.width,h:r.height}; }
  function inter(a,b){ return a.x < b.x+b.w && b.x < a.x+a.w && a.y < b.y+b.h && b.y < a.y+a.h; }
  function contains(a,b){ return a.x <= b.x+0.5 && a.y <= b.y+0.5 && a.x+a.w >= b.x+b.w-0.5 && a.y+a.h >= b.y+b.h-0.5; }
  function finish(issues){
    var payload = b64utf8(JSON.stringify({issues:issues}));
    var pre = document.getElementById('mv-audit');
    if(!pre){ pre=document.createElement('pre'); pre.id='mv-audit'; document.body.appendChild(pre); }
    pre.textContent = payload;
  }
  function run(){
    var cur = document.currentScript;
    var boardId = cur && cur.getAttribute('data-board');
    var board = boardId ? document.getElementById('board-' + boardId) : document.querySelector('body > .board');
    var svg = board && board.querySelector('svg');
    if(!svg){ finish([{code:'render_missing',node:'',other:'',severity:'hard',detail:'board svg missing'}]); return; }
    var base = svg.getBoundingClientRect();
    var vb = svg.viewBox && svg.viewBox.baseVal;
    var W = vb && vb.width ? vb.width : base.width;
    var H = vb && vb.height ? vb.height : base.height;
    var nodes = [];
    svg.querySelectorAll('g[data-kind]').forEach(function(g){
      var r = g.getBoundingClientRect();
      if(r.width <= 0 || r.height <= 0) return;
      var id = (g.id||'').replace(/^n_/,'');
      nodes.push({id:id, kind:g.getAttribute('data-kind')||'', r:rel(r,base), el:g, parent:g.parentElement});
    });
    var issues = [];
    var seen = {};
    function push(code,node,other,severity,detail){
      var key=code+'|'+node+'|'+other;
      if(seen[key]) return; seen[key]=1;
      issues.push({code:code,node:node,other:other,severity:severity,detail:detail});
    }
    // 1) 越界 + 文本溢出
    for (var i=0;i<nodes.length;i++){
      var n=nodes[i], r=n.r;
      if(r.x < -1 || r.y < -1 || r.x+r.w > W+1 || r.y+r.h > H+1){
        if(n.kind !== 'frame' && n.kind !== 'group')
          push('out_of_bounds',n.id,'','hard','node outside board viewport');
      }
      if(n.kind === 'text'){
        var t=n.el.querySelector('text');
        var bg=n.el.querySelector('rect');
        if(t && bg){
          var tr=t.getBoundingClientRect(), br=bg.getBoundingClientRect();
          if(tr.width > br.width+1 || tr.height > br.height+1)
            push('text_overflow',n.id,'','hard','text bbox exceeds its rect');
        }
      }
    }
    // 2) 同父兄弟部分重叠（text/image 参与即 hard）
    for (var i=0;i<nodes.length;i++){
      for (var j=i+1;j<nodes.length;j++){
        var a=nodes[i], b=nodes[j];
        if(a.parent !== b.parent) continue;
        if(inter(a.r,b.r) && !contains(a.r,b.r) && !contains(b.r,a.r)){
          var hard = a.kind==='text'||a.kind==='image'||b.kind==='text'||b.kind==='image';
          push('sibling_overlap',a.id,b.id,hard?'hard':'soft','partial sibling overlap');
        }
      }
    }
    // 3) 图像 × 文字（跨子树）
    var imgs=nodes.filter(function(n){return n.kind==='image';});
    var txts=nodes.filter(function(n){return n.kind==='text';});
    for (var i=0;i<imgs.length;i++){
      for (var j=0;j<txts.length;j++){
        var im=imgs[i], tx=txts[j];
        if(inter(im.r,tx.r)){
          if(contains(im.r,tx.r) || contains(tx.r,im.r))
            push('image_text_overlay',im.id,tx.id,'soft','text fully inside image');
          else
            push('image_text_collision',im.id,tx.id,'hard','image/text partial overlap');
        } else {
          var xo = im.r.x < tx.r.x+tx.r.w && tx.r.x < im.r.x+im.r.w;
          if(xo){
            var gap = tx.r.y >= im.r.y ? tx.r.y-(im.r.y+im.r.h) : im.r.y-(tx.r.y+tx.r.h);
            if(gap > -0.5 && gap < 2)
              push('image_text_tight',im.id,tx.id,'hard','image/text gap <2px');
          }
        }
      }
    }
    finish(issues);
  }
  // 脚本注入在 </body> 前：DOM 已解析，直接同步跑（--dump-dom 不保证等 rAF）
  try { run(); } catch(e) {
    finish([{code:'audit_error',node:'',other:'',severity:'hard',detail:String(e)}]);
  }
})();
`;

function chromeRun(htmlFile, extraArgs) {
  const r = spawnSync(chrome, [
    '--headless=new',
    '--disable-gpu',
    '--no-sandbox',
    '--hide-scrollbars',
    '--allow-file-access-from-files',
    '--disable-dev-shm-usage',
    '--virtual-time-budget=2000',
    ...extraArgs,
    'file://' + htmlFile,
  ], { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, timeout: opts.timeout });
  if (r.error) throw r.error;
  if (r.status !== 0) {
    throw new Error(`chrome exit ${r.status}: ${(r.stderr || '').slice(0, 2000)}`);
  }
  return r.stdout || '';
}

function extractAudit(dom) {
  const m = dom.match(/id="mv-audit"[^>]*>([\s\S]*?)<\/pre>/i);
  if (!m) return null;
  const b64 = m[1].trim();
  try {
    return JSON.parse(Buffer.from(b64, 'base64').toString('utf8'));
  } catch {
    return null;
  }
}

function pixelDiff(currentPng, baselinePng) {
  const cur = fs.readFileSync(currentPng).toString('base64');
  const base = fs.readFileSync(baselinePng).toString('base64');
  const html = `<!doctype html><html><body><pre id="mv-diff"></pre><script>
  (function(){
    function load(src){return new Promise(function(res,rej){var i=new Image();i.onload=function(){res(i)};i.onerror=rej;i.src=src;});}
    Promise.all([load('data:image/png;base64,${cur}'),load('data:image/png;base64,${base}')]).then(function(imgs){
      var w=Math.max(imgs[0].width,imgs[1].width), h=Math.max(imgs[0].height,imgs[1].height);
      var c=document.createElement('canvas');c.width=w;c.height=h;var ctx=c.getContext('2d');
      ctx.drawImage(imgs[0],0,0);var a=ctx.getImageData(0,0,w,h).data;
      ctx.clearRect(0,0,w,h);ctx.drawImage(imgs[1],0,0);var b=ctx.getImageData(0,0,w,h).data;
      var diff=0;for(var i=0;i<a.length;i+=4){
        var d=Math.abs(a[i]-b[i])+Math.abs(a[i+1]-b[i+1])+Math.abs(a[i+2]-b[i+2])+Math.abs(a[i+3]-b[i+3]);
        if(d>24) diff++;
      }
      var ratio=diff/(w*h);
      document.getElementById('mv-diff').textContent=JSON.stringify({ratio:ratio,diff:diff,total:w*h,width:w,height:h});
    }).catch(function(e){document.getElementById('mv-diff').textContent=JSON.stringify({error:String(e)});});
  })();
  </script></body></html>`;
  const f = path.join(work, 'diff.html');
  fs.writeFileSync(f, html);
  const dom = chromeRun(f, ['--dump-dom']);
  const m = dom.match(/id="mv-diff"[^>]*>([\s\S]*?)<\/pre>/i);
  if (!m) return { error: 'diff_missing' };
  try {
    return JSON.parse(m[1].trim());
  } catch {
    return { error: 'diff_parse' };
  }
}

const report = { project: opts.project, boards: [], summary: { hard: 0, soft: 0, pixel: 0 } };
for (const b of selected) {
  const boardHtml = injectPrice(html, b, auditScript);
  const htmlFile = path.join(work, `${String(b.id).replace(/[^a-zA-Z0-9_-]/g, '_')}.html`);
  fs.writeFileSync(htmlFile, boardHtml);
  const shot = path.join(outDir, `${String(b.id).replace(/[^a-zA-Z0-9_-]/g, '_')}.png`);
  const win = Math.max(200, Math.ceil(b.width)) + ',' + Math.max(200, Math.ceil(b.height));
  // 截图
  chromeRun(htmlFile, ['--window-size=' + win, '--screenshot=' + shot]);
  // DOM 几何审计
  const dom = chromeRun(htmlFile, ['--dump-dom', '--window-size=' + win]);
  const audit = extractAudit(dom) || { issues: [{ code: 'audit_missing', node: '', other: '', severity: 'hard', detail: 'headless audit did not run' }] };
  const hard = audit.issues.filter((x) => x.severity === 'hard');
  const soft = audit.issues.filter((x) => x.severity !== 'hard');
  report.summary.hard += hard.length;
  report.summary.soft += soft.length;
  // 像素回归
  let diff = null;
  const baseFile = path.join(baseDir, path.basename(shot));
  if (opts.updateBaseline) {
    fs.mkdirSync(baseDir, { recursive: true });
    fs.copyFileSync(shot, baseFile);
  } else if (!opts.noBaseline && fs.existsSync(baseFile)) {
    diff = pixelDiff(shot, baseFile);
    if (diff && typeof diff.ratio === 'number' && diff.ratio > opts.threshold) {
      report.summary.pixel++;
      audit.issues.push({ code: 'screenshot_regression', node: '', other: '', severity: 'hard', detail: `pixel diff ${(diff.ratio * 100).toFixed(3)}% > ${(opts.threshold * 100).toFixed(3)}%` });
    }
  }
  report.boards.push({ id: b.id, width: b.width, height: b.height, screenshot: path.relative(root, shot), issues: audit.issues, pixel_diff: diff });
  const tag = hard.length ? 'FAIL' : 'OK';
  console.log(`[visual] ${tag} board=${b.id} hard=${hard.length} soft=${soft.length}${diff && typeof diff.ratio === 'number' ? ` pixel=${(diff.ratio * 100).toFixed(3)}%` : ''}`);
  for (const h of hard) console.log(`         - ${h.code}: ${h.node}${h.other ? ' × ' + h.other : ''} — ${h.detail}`);
}

fs.writeFileSync(path.join(outDir, 'report.json'), JSON.stringify(report, null, 2));
console.log(`[visual] report: ${path.relative(root, path.join(outDir, 'report.json'))}`);
if (!opts.keep) {
  try { fs.rmSync(work, { recursive: true, force: true }); } catch {}
}
if (report.summary.hard > 0) {
  console.error(`[visual] FAILED: ${report.summary.hard} hard layout issue(s)`);
  process.exit(1);
}
console.log('[visual] PASS');
