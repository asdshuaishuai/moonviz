#!/usr/bin/env node
// Vector path standard parity.
//
// docs/15-vector-standard.md is the single declaration surface for
// `NodeStyle.path`. This script asserts *text anchors* (never line numbers)
// across the docs, agent tool dictionary and both skills so the declaration
// surface cannot drift away from the error-code contract in core/vector.mbt.
//
// Run from the repo root: `node scripts/check-vector-doc-parity.mjs`

import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const read = (rel) => readFileSync(resolve(root, rel), "utf8");

const failures = [];
let checks = 0;

function expect(file, needle, why) {
  checks += 1;
  let text;
  try {
    text = read(file);
  } catch (err) {
    failures.push(`${file}: cannot read (${err.message})`);
    return;
  }
  if (!text.includes(needle)) {
    failures.push(`${file}: missing anchor ${JSON.stringify(needle)} (${why})`);
  }
}

// --- docs/15: the declaration surface itself -----------------------------
const std = "docs/15-vector-standard.md";
for (const [needle, why] of [
  ["## 0. 能力状态", "status table must stay the first read"],
  ["## 2. 语法子集", "grammar section"],
  ["M/m  L/l  H/h  V/v  C/c  S/s  Q/q  T/t  A/a  Z/z", "command set"],
  ["path_numeric_range:<offset>", "write error code"],
  ["path_degenerate:no_drawable_segment", "degenerate error code"],
  ["path_degenerate:zero_length", "degenerate error code"],
  ["path_requires_rect:<kind>", "host restriction"],
  ["path_size_unsupported:hug", "Hug guard"],
  ["M / L / C / Z", "canonical form"],
  ["4 位小数", "canonical precision"],
  ["nonzero", "fill rule"],
  ["sketch_path_degenerate_frame", "Sketch import lossy key"],
  ["sketch_patch_path_unsupported", "Sketch patch lossy key"],
  ["sketch_patch_radius_unsupported", "Sketch radius lossy key"],
  ["RenderPlanReport", "RenderPlan boundary (declared, not implemented)"],
]) {
  expect(std, needle, why);
}

// --- render docs ---------------------------------------------------------
expect(
  "docs/10-render-pipeline.md",
  "15-vector-standard.md",
  "render pipeline must link the vector standard",
);
expect(
  "docs/10-render-pipeline.md",
  "仍沿用节点\n`corner_radius`",
  "PNG corner_radius behavior must match the declared boundary",
);
expect(
  "docs/10-render-pipeline.md",
  "R10 目标未实现",
  "PNG/terminal are a declared degradation",
);
expect(
  "docs/14-sketch-interop.md",
  "sketch_patch_path_unsupported",
  "patch lossy key must stay documented",
);
expect(
  "docs/14-sketch-interop.md",
  "sketch_path_degenerate_frame",
  "zero-dim frame lossy key must stay documented",
);
expect(
  "docs/14-sketch-interop.md",
  "sketch_patch_radius_unsupported",
  "radius lossy key must stay documented",
);

// --- node attribute table -------------------------------------------------
expect(
  "docs/02-mbtmd-format.md",
  "节点属性表（矢量路径相关）",
  "docs/02 must declare the vector node attribute table",
);
expect(
  "docs/02-mbtmd-format.md",
  "path_frame_w",
  "planned provenance fields must be listed (as boundary)",
);

// --- tool dictionary (single source of truth) ----------------------------
for (const needle of [
  "path_requires_rect:<kind>",
  "path_size_unsupported:hug",
  "path_degenerate:no_drawable_segment|zero_length",
  "path_numeric_range:<offset>",
]) {
  expect("core/agent_api.mbt", needle, "agent tool dictionary");
}

// --- skills --------------------------------------------------------------
for (const file of ["SKILL.md", "npm/moonviz-skill/SKILL.md"]) {
  expect(file, "docs/15-vector-standard.md", "skill must link the standard");
  expect(file, "path_size_unsupported:hug", "skill must name the Hug error");
  expect(file, "path_requires_rect", "skill must name the Rect-only rule");
}

// --- README / site -------------------------------------------------------
for (const file of ["README.md", "README.zh-CN.md"]) {
  expect(file, "docs/15-vector-standard.md", "README must link the standard");
}
expect(
  "site/docs.html",
  "vector-standard",
  "site deep-doc table must list docs/15",
);

// --- executable error-code contract --------------------------------------
for (const needle of [
  '"path_invalid:" + off.to_string()',
  '"path_numeric_range:" + off.to_string()',
  '"path_degenerate:no_drawable_segment"',
  '"path_degenerate:zero_length"',
  '"invalid_scale_factor"',
]) {
  expect("core/vector.mbt", needle, "error code emitted by vec_path_validate");
}
expect(
  "core/edit.mbt",
  '"path_requires_rect:" + kind_name',
  "hard write must emit path_requires_rect",
);
expect(
  "core/edit.mbt",
  '"path_size_unsupported:hug"',
  "hard write must emit the Hug guard",
);

if (failures.length > 0) {
  console.error(`vector doc parity: ${failures.length} failure(s)`);
  for (const f of failures) {
    console.error(`  - ${f}`);
  }
  process.exit(1);
}
console.log(`vector doc parity: OK (${checks} anchors)`);
