#!/usr/bin/env node
/**
 * 平台档案一致性门（docs ↔ code）
 *
 * docs/platform-profiles.json 是声明面，core/platform.mbt 是执行面。
 * 本脚本用 CLI `platform-standards`（单一来源 platform_profiles_json()）
 * 逐平台核对 touch / text_floor / safe_area / 家族 / 设备类，防止文档与
 * 引擎档案漂移。
 */
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const docPath = path.join(root, 'docs/platform-profiles.json');
if (!fs.existsSync(docPath)) {
  console.error('[platform] docs/platform-profiles.json missing');
  process.exit(1);
}
const doc = JSON.parse(fs.readFileSync(docPath, 'utf8'));

let cli = process.env.MOONVIZ_CLI || path.join(root, '_build/native/debug/build/cli/cli.exe');
if (!fs.existsSync(cli)) {
  console.error('[platform] cli missing; run: moon build --target native cli');
  process.exit(1);
}
const r = spawnSync(cli, { input: 'platform-standards\nexit\n', encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
if (r.status !== 0) {
  console.error('[platform] cli failed:', (r.stderr || '').slice(0, 1000));
  process.exit(1);
}
const lines = r.stdout.split('\n').map((x) => x.trim()).filter((x) => x.startsWith('{'));
const code = lines.map((x) => {
  try { return JSON.parse(x); } catch { return null; }
}).find((x) => x && Array.isArray(x.platforms));
if (!code) {
  console.error('[platform] platform-standards output missing');
  process.exit(1);
}

const codeMap = new Map(code.platforms.map((p) => [p.key, p]));
const errors = [];
const eq = (name, a, b) => {
  if (a !== b) errors.push(`${name}: doc=${JSON.stringify(a)} code=${JSON.stringify(b)}`);
};

const docKeys = Object.keys(doc.platforms);
for (const key of docKeys) {
  const d = doc.platforms[key];
  const c = codeMap.get(key);
  if (!c) {
    errors.push(`${key}: missing in code`);
    continue;
  }
  eq(`${key}.label`, d.label, c.label);
  eq(`${key}.device_class`, d.device_class, c.device_class ?? c.family);
  if (d.touch && typeof d.touch.default === 'number') eq(`${key}.touch`, d.touch.default, c.touch_min);
  if (typeof d.text_floor === 'number') eq(`${key}.text_floor`, d.text_floor, c.text_floor);
  const safeTop = Array.isArray(d.safe_area?.top) ? Math.max(...d.safe_area.top) : d.safe_area?.top ?? d.safe_area?.titlebar;
  const safeBottom = Array.isArray(d.safe_area?.bottom) ? Math.max(...d.safe_area.bottom) : d.safe_area?.bottom;
  if (typeof safeTop === 'number') eq(`${key}.safe_top`, safeTop, c.safe_top);
  if (typeof safeBottom === 'number') eq(`${key}.safe_bottom`, safeBottom, c.safe_bottom);
  if (d.breakpoints) {
    for (const field of ['small_max', 'medium_max', 'large_min', 'lg_min', 'md_max', 'compact_max', 'unfolded_min']) {
      if (typeof d.breakpoints[field] === 'number' && !c.breakpoints.includes(String(d.breakpoints[field]))) {
        errors.push(`${key}.breakpoints.${field}: ${d.breakpoints[field]} not in "${c.breakpoints}"`);
      }
    }
  }
}
for (const key of codeMap.keys()) {
  if (!doc.platforms[key]) errors.push(`${key}: missing in docs`);
}
eq('device_classes', JSON.stringify(doc.device_classes.all.includes), JSON.stringify(['mobile', 'pc', 'wear']));
if (!doc.device_classes.all.excludes.includes('web')) {
  errors.push('device_classes.all.excludes must include web');
}

if (errors.length) {
  console.error(`[platform] FAILED (${errors.length})`);
  for (const e of errors) console.error('  - ' + e);
  process.exit(1);
}
console.log(`[platform] PASS: ${docKeys.length} platforms match docs/platform-profiles.json`);
