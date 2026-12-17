#!/usr/bin/env node
// Vector path standard parity.
//
// docs/15-vector-standard.md is the single declaration surface for
// `NodeStyle.path`. This script asserts:
//   1. *text anchors* across docs/15 ↔ docs/14 ↔ docs/10 ↔ docs/02 ↔
//      core/agent_api.mbt ↔ root/npm SKILL so the declaration surface cannot
//      drift away from the error-code contract in core/vector.mbt;
//   2. *file:line references* inside docs/15: every `path:N` / `path:A-B`
//      and same-row abbreviation `:N` / `:A-B` must point to an existing
//      file, 1<=a<=b<=line_count, and its anchor symbol (nearest backtick
//      token before the reference) must occur in the file at least once in
//      [a-2, b+2] (definition anchors point at the `fn <symbol>` /
//      `pub fn <symbol>` start line; sub-block anchors are allowed only when
//      the anchor symbol actually appears in the cited range).
//
// Run from the repo root: `node scripts/check-vector-doc-parity.mjs`

import { readFileSync, existsSync } from "node:fs";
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

function reject(file, needle, why) {
  checks += 1;
  let text;
  try {
    text = read(file);
  } catch (err) {
    failures.push(`${file}: cannot read (${err.message})`);
    return;
  }
  if (text.includes(needle)) {
    failures.push(`${file}: stale anchor still present ${JSON.stringify(needle)} (${why})`);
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
  ["invalid_number:<field>", "strict numeric error code"],
  ["place_invalid_arg:<token>", "place arg error code"],
  ["place_unknown_key:<key>", "place unknown-key contract"],
  ["from_json_strict", "R4 strict JSON load (implemented)"],
  ["Document::path_debts", "R1 path debt surface (implemented)"],
  ["path_debt_count", "R1 commit_and_render envelope (implemented)"],
  ["place … path=…", "R4 place transaction row"],
  ["事务化", "place transaction must be declared"],
  ["sketch_duplicate_oid", "R12 duplicate oid lossy key (implemented)"],
  ["sketch_oval_as_shape_path", "R12 oval-as-shapePath lossy key (implemented)"],
  ["path_frame_w", "R6 provenance field (implemented)"],
  ["sketch_oid", "R12 provenance field (implemented)"],
  ["source_class", "R12 provenance field (implemented)"],
  ["path_error", "R4 lenient diagnostic field (implemented)"],
  ["M / L / C / Z", "canonical form"],
  ["4 位小数", "canonical precision"],
  ["nonzero", "fill rule"],
  ["sketch_path_degenerate_frame", "Sketch import lossy key"],
  ["sketch_patch_path_unsupported", "Sketch patch lossy key"],
  ["sketch_patch_radius_unsupported", "Sketch radius lossy key"],
  ["RenderPlanReport", "RenderPlan report boundary (implemented)"],
  ["render_plan_report()", "RenderPlan report entry (implemented)"],
  ["render_plan_unsupported", "RenderPlan unsupported list (implemented)"],
  ["直角 bbox", "path RenderPlan takes a square bbox"],
  ["不补边", "PNG/terminal path degradation must not fake a border (implemented)"],
  ["vec_path_drawable", "shared path drawable predicate (SVG/PNG/terminal)"],
]) {
  expect(std, needle, why);
}
// Stale boundary claims must not come back into docs/15 §0/§11.1.
reject(std, "RenderPlanReport` 与 `render_plan_unsupported` 在 `core/runtime.mbt` 中**不存在**", "R10 report is implemented");
reject(std, "raw `sketch_oid` 持久化、两轮 oid 幂等、`sketch_duplicate_oid`、`sketch_oval_as_shape_path` 未实现", "R12 provenance is implemented");

// --- render docs ---------------------------------------------------------
expect(
  "docs/10-render-pipeline.md",
  "15-vector-standard.md",
  "render pipeline must link the vector standard",
);
expect(
  "docs/10-render-pipeline.md",
  "直角 bbox",
  "PNG/RenderPlan path degradation must be declared as a square bbox",
);
expect(
  "docs/10-render-pipeline.md",
  "不补边",
  "stroke=none must not fake a border on path nodes (declared boundary)",
);
expect(
  "docs/10-render-pipeline.md",
  "RenderPlanReport",
  "RenderPlan report surface must be documented as implemented",
);
expect(
  "docs/10-render-pipeline.md",
  "render_plan_report()",
  "render_plan_report entry must be documented",
);
expect(
  "docs/10-render-pipeline.md",
  "render_plan_unsupported",
  "render_plan_unsupported code must be documented",
);
reject(
  "docs/10-render-pipeline.md",
  "尚未实现，属边界",
  "PNG path degradation is implemented; stale boundary wording must not return",
);
reject(
  "docs/10-render-pipeline.md",
  "R10 目标未实现",
  "old R10 boundary wording must be replaced",
);
reject(
  "docs/10-render-pipeline.md",
  "在本轮**未实现**",
  "render_plan_report is implemented; old wording must not return",
);

// --- sketch interop ------------------------------------------------------
for (const [needle, why] of [
  ["sketch_patch_path_unsupported", "patch lossy key must stay documented"],
  ["sketch_path_degenerate_frame", "zero-dim frame lossy key must stay documented"],
  ["sketch_patch_radius_unsupported", "radius lossy key must stay documented"],
  ["sketch_duplicate_oid", "duplicate oid lossy key must be documented as implemented"],
  ["sketch_oval_as_shape_path", "oval-as-shapePath lossy key must be documented"],
  ["sketch_oid", "raw oid provenance must be documented as persisted"],
  ["source_class", "source class provenance must be documented"],
  ["provenance", "provenance rules must be documented"],
  ["两轮导出/重导入 oid 多重集相等", "round-trip oid idempotence must be documented"],
]) {
  expect("docs/14-sketch-interop.md", needle, why);
}

// --- node attribute table -------------------------------------------------
for (const [needle, why] of [
  ["节点属性表（矢量路径相关）", "docs/02 must declare the vector node attribute table"],
  ["path_frame_w", "path_frame fields must be listed as implemented"],
  ["sketch_oid", "sketch_oid field must be listed as implemented"],
  ["source_class", "source_class field must be listed as implemented"],
  ["path_error", "path_error field must be listed as implemented"],
]) {
  expect("docs/02-mbtmd-format.md", needle, why);
}

// --- tool dictionary (single source of truth) ----------------------------
for (const needle of [
  "path_requires_rect:<kind>",
  "path_size_unsupported:hug",
  "path_degenerate:no_drawable_segment|zero_length",
  "path_numeric_range:<offset>",
  "place_unknown_key",
  "place_invalid_arg",
  "invalid_number",
  "from_json_strict",
  "path_debt",
  "sketch_duplicate_oid",
  "sketch_oval_as_shape_path",
  "source_class",
  "sketch_oid",
  "path_frame",
  "path_error",
  "RenderPlanReport",
  "render_plan_report",
  "render_plan_unsupported",
  "render_plan_report:v1",
]) {
  expect("core/agent_api.mbt", needle, "agent tool dictionary");
}

// --- skills --------------------------------------------------------------
for (const file of ["SKILL.md", "npm/moonviz-skill/SKILL.md"]) {
  for (const [needle, why] of [
    ["docs/15-vector-standard.md", "skill must link the standard"],
    ["path_size_unsupported:hug", "skill must name the Hug error"],
    ["path_requires_rect", "skill must name the Rect-only rule"],
    ["sketch_oval_as_shape_path", "skill must name the oval-as-shapePath lossy key"],
    ["sketch_duplicate_oid", "skill must name the duplicate-oid lossy key"],
    ["source_class", "skill must name source_class provenance"],
    ["sketch_oid", "skill must name raw sketch_oid provenance"],
    ["path_frame", "skill must name path_frame provenance"],
    ["provenance", "skill must document provenance persistence"],
    ["RenderPlanReport", "skill must name the RenderPlan report"],
    ["render_plan_report", "skill must name render_plan_report"],
    ["render_plan_unsupported", "skill must name render_plan_unsupported"],
  ]) {
    expect(file, needle, why);
  }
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

// --- docs/15 file:line references (full + abbreviation) ------------------
// Rule (docs/15 status convention):
//   - full ref: `path:N` / `path:A-B`; abbreviation `:N` / `:A-B` inherits the
//     most recent full path on the same line (same table row / cell);
//   - anchor symbol = nearest backtick code span before the ref on the same
//     line (abbreviations in a sentence inherit that nearest backtick token);
//   - assert: file exists, 1 <= a <= b <= line_count, anchor symbol exists in
//     the file, and its definition line or any occurrence line falls inside
//     [a-2, b+2].
const REF_FULL = /^([A-Za-z0-9_./-]+\.mbt):(\d+)(?:-(\d+))?$/;
const REF_ABBR = /^:(\d+)(?:-(\d+))?$/;

function refMatch(span) {
  let m = span.match(REF_FULL);
  if (m) {
    return { file: m[1], a: Number(m[2]), b: Number(m[3] ?? m[2]) };
  }
  m = span.match(REF_ABBR);
  if (m) {
    return { abbr: true, a: Number(m[1]), b: Number(m[2] ?? m[1]) };
  }
  return null;
}

function escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

// Locate `token` occurrences in `lines` (1-based). Identifier-like tokens use
// word boundaries so `path` does not match `path_frame`; non-identifier tokens
// use plain substring matching.
function locateToken(lines, token) {
  const ident = /^[A-Za-z_][A-Za-z0-9_]*(?:::[A-Za-z_][A-Za-z0-9_]*)*$/.test(token);
  const re = ident
    ? new RegExp(`(?<![A-Za-z0-9_])${escapeRegExp(token)}(?![A-Za-z0-9_])`)
    : null;
  const hits = [];
  for (let i = 0; i < lines.length; i++) {
    if (re ? re.test(lines[i]) : lines[i].includes(token)) {
      hits.push(i + 1);
    }
  }
  return hits;
}

function findDefLine(lines, token) {
  const base = token.includes("::") ? token.split("::").pop() : token;
  const defRe = new RegExp(
    `^\\s*(?:pub\\s+)?fn\\s+(?:[A-Za-z0-9_]+::)?${escapeRegExp(base)}\\b`,
  );
  for (let i = 0; i < lines.length; i++) {
    if (defRe.test(lines[i])) return i + 1;
  }
  return null;
}

function checkStdLineRefs() {
  const text = read(std);
  const docLines = text.split("\n");
  let fullCount = 0;
  let abbrCount = 0;
  for (let li = 0; li < docLines.length; li++) {
    const line = docLines[li];
    const spanRe = /`([^`]+)`/g;
    const spans = [];
    let m;
    while ((m = spanRe.exec(line)) !== null) {
      spans.push({ content: m[1], start: m.index });
    }
    let currentFile = "";
    for (let si = 0; si < spans.length; si++) {
      const span = spans[si];
      const ref = refMatch(span.content);
      if (!ref) continue;
      let file = ref.file ?? "";
      if (ref.abbr) {
        abbrCount += 1;
        if (!currentFile) {
          failures.push(
            `${std}:${li + 1}: abbreviation ${JSON.stringify(span.content)} has no preceding full path on its line`,
          );
          continue;
        }
        file = currentFile;
      } else {
        fullCount += 1;
        currentFile = file;
      }
      checks += 1;
      if (!existsSync(resolve(root, file))) {
        failures.push(`${std}:${li + 1}: ${file} does not exist`);
        continue;
      }
      const fileLines = read(file).split("\n");
      const { a, b } = ref;
      if (!(a >= 1 && a <= b && b <= fileLines.length)) {
        failures.push(
          `${std}:${li + 1}: ${file}:${a}-${b} out of bounds (file has ${fileLines.length} lines)`,
        );
        continue;
      }
      // Anchor symbol: nearest preceding non-ref backtick span on the line.
      // Reduce it to the leading identifier (``foo()`` -> `foo`,
      // `A{b,c}` -> `A`, `A::B` keeps the full path for def lookup).
      let anchorRaw = "";
      for (let pi = si - 1; pi >= 0; pi--) {
        if (refMatch(spans[pi].content)) continue;
        anchorRaw = spans[pi].content.trim();
        break;
      }
      if (!anchorRaw) {
        failures.push(
          `${std}:${li + 1}: ${file}:${a}-${b} has no anchor symbol before it`,
        );
        continue;
      }
      const idm = anchorRaw.match(/^[A-Za-z_][A-Za-z0-9_]*(?:::[A-Za-z_][A-Za-z0-9_]*)?/);
      const anchor = idm ? idm[0] : anchorRaw;
      const hits = locateToken(fileLines, anchor);
      const defLine = findDefLine(fileLines, anchor);
      if (hits.length === 0) {
        failures.push(
          `${std}:${li + 1}: ${file}:${a}-${b} anchor symbol ${JSON.stringify(anchor)} not found in ${file}`,
        );
        continue;
      }
      const lo = a - 2;
      const hi = b + 2;
      const inRange = hits.some((ln) => ln >= lo && ln <= hi);
      if (!inRange) {
        const defNote = defLine ? ` (def at :${defLine})` : "";
        failures.push(
          `${std}:${li + 1}: ${file}:${a}-${b} anchor symbol ${JSON.stringify(anchor)} not in range [${lo},${hi}]${defNote}; occurrences: ${hits.slice(0, 8).join(",")}${hits.length > 8 ? "…" : ""}`,
        );
      }
    }
  }
  return { fullCount, abbrCount };
}

const refStats = checkStdLineRefs();

if (failures.length > 0) {
  console.error(`vector doc parity: ${failures.length} failure(s)`);
  for (const f of failures) {
    console.error(`  - ${f}`);
  }
  process.exit(1);
}
console.log(
  `vector doc parity: OK (${checks} anchors; ${refStats.fullCount} full + ${refStats.abbrCount} abbrev line refs verified)`,
);
