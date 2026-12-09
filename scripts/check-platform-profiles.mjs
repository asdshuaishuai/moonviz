#!/usr/bin/env node
// 统一设备类档案一致性门：docs/platform-profiles.json（声明面）
// ↔ CLI `platform-standards`（执行面，源自 core/platform.mbt）。
//
// 只比较设备能力字段；主题/风格与引擎内部缓存不参与。任一处漂移即 fail。

import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";

const cli = "_build/native/debug/build/cli/cli.exe";
const docsPath = "docs/platform-profiles.json";

let docs;
try {
  docs = JSON.parse(readFileSync(docsPath, "utf8"));
} catch (e) {
  console.error(`[device] FAIL: cannot read ${docsPath}: ${e.message}`);
  process.exit(1);
}

const run = spawnSync(cli, [], {
  input: "platform-standards\nexit\n",
  encoding: "utf8",
  maxBuffer: 8 * 1024 * 1024,
});
if (run.status !== 0) {
  console.error(`[device] FAIL: CLI exited ${run.status}: ${run.stderr}`);
  process.exit(1);
}
const line = run.stdout
  .split("\n")
  .find((l) => l.startsWith("{\"schema\":\"moonviz-device-profiles\""));
if (!line) {
  console.error("[device] FAIL: CLI did not emit device profiles JSON");
  process.exit(1);
}
let engine;
try {
  engine = JSON.parse(line);
} catch (e) {
  console.error(`[device] FAIL: invalid CLI JSON: ${e.message}`);
  process.exit(1);
}

const errors = [];
const eq = (path, a, b) => {
  if (typeof a === "number" && typeof b === "number") {
    if (Math.abs(a - b) > 0.51) errors.push(`${path}: docs=${a} engine=${b}`);
    return;
  }
  if (String(a) !== String(b)) errors.push(`${path}: docs=${a} engine=${b}`);
};
const nums = (s) =>
  String(s)
    .split(/[^0-9.]+/)
    .filter(Boolean)
    .map(Number);

const dclasses = docs.device_classes || {};
const eclasses = engine.device_classes || {};
for (const key of ["wear", "mobile", "wide", "pc", "web"]) {
  const d = dclasses[key];
  const e = eclasses[key];
  if (!d || !e) {
    errors.push(`${key}: missing on ${!d ? "docs" : "engine"}`);
    continue;
  }
  eq(`${key}.label`, d.label, e.label);
  eq(`${key}.canvas.width`, d.canvas.width, e.canvas.width);
  eq(`${key}.canvas.height`, d.canvas.height, e.canvas.height);
  eq(`${key}.input.touch_min`, d.input.touch_min, e.input.touch_min);
  eq(`${key}.input.touch_comfortable`, d.input.touch_comfortable, e.input.touch_comfortable);
  eq(`${key}.input.pointer_min`, d.input.pointer_min, e.input.pointer_min);
  eq(`${key}.type.body`, d.type.body, e.type.body);
  eq(`${key}.type.min`, d.type.min, e.type.min);
  eq(`${key}.safe.top`, d.safe.top, e.safe.top);
  eq(`${key}.safe.bottom`, d.safe.bottom, e.safe.bottom);
  eq(`${key}.margin`, d.margin, e.margin);
  eq(`${key}.grid.base`, d.grid.base, e.grid.base);
  eq(`${key}.grid.columns`, d.grid.columns, e.grid.columns);
  eq(`${key}.nav`, d.nav, e.nav);
  eq(`${key}.panes`, d.panes, e.panes);
  eq(`${key}.breakpoints`, nums(d.breakpoints || []).join(","), nums(e.breakpoints).join(","));
  eq(`${key}.radius`, nums(d.radius || []).join(","), nums(e.radius).join(","));
  if (d.canvas.round !== undefined) {
    eq(`${key}.canvas.round`, d.canvas.round, 384);
  }
}

const d2 = docs.two_in_one || {};
const e2 = engine.two_in_one || {};
eq("two_in_one.requires", (d2.requires || []).join(","), (e2.requires || []).join(","));
eq("two_in_one.default", d2.default, e2.default);
eq("two_in_one.opt_out", d2.opt_out, e2.opt_out);

// §1.11 画板一致性规则也必须双侧存在
eq(
  "rules.artboard_consistency.violation",
  docs.rules?.artboard_consistency?.violation,
  engine.rules?.artboard_consistency?.violation,
);
eq(
  "rules.artboard_consistency.severity",
  docs.rules?.artboard_consistency?.severity,
  engine.rules?.artboard_consistency?.severity,
);

if (errors.length) {
  console.error(`[device] FAIL: ${errors.length} drift(s)`);
  for (const e of errors) console.error("  - " + e);
  process.exit(1);
}

console.log(
  `[device] PASS: ${Object.keys(eclasses).length} device classes + 2in1 + artboard consistency match ${docsPath}`,
);
