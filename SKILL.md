# MoonViz: AI-Native Prototype Design Engine

## What This Is

MoonViz is a prototype design engine built entirely in MoonBit. It treats one MoonBit literate source file (`.mbt.md`) as the only project fact source. Human canvas edits and Agent edits both commit back to that same source; every visual preview is rebuilt from it.

`.mbt.md` follows MoonBit's official literate-source rules: `mbt` compiles, `mbt check` runs document tests, while `mbt nocheck` and `moonbit` are display-only. MoonViz adds explicit `moonviz:artboard` visual blocks and parses only supported public `@decl` declarations.

## Execution Policy: genUI Is First-Class, Tools Are the Fallback

MoonViz is a **generative UI engine**: the agent declares intent; the engine
owns page structure, component choice, spacing norms, and visual consistency.

**Two modes, one engine — both fully retained, roles differ:**

- **genUI（第一公民 / primary）** — `generate` / `template` / `batch_apply` /
  `autofill`. One sentence of intent in, a complete norms-healed page out.
  The default path for anything a page recipe can express.
- **tool mode（兜底 / fallback, 以前的不抛弃）** — the full per-node
  vocabulary (`create` / `place` / `update` / `move` / `align` / `group` /
  `flip` / `reorder` …, 62 tools / 27 ops) is retained unchanged and is the
  legitimate channel for everything genUI does not cover: freeform
  artboards, layouts no template matches, surgical single-node edits, and
  exploratory probing.

**The execution ladder (start from the top; fall through whenever a tier
does not fit — falling through is correct behavior, not failure):**

1. `generate` — one sentence of intent (`generate "登录页 dark"` /
   `generate web landing page as landing`). One call returns a complete,
   norms-healed artboard plus a report: `autofix` (what the engine repaired),
   `missing` (what a page of this type usually has but lacks),
   `score` (A–D design quality grade), and deterministic `alternatives`.
   **Composite intents** (`generate "登录+注册"`) expand to multiple
   artboards wired with auto navigation flows ("+"-separated, max 4;
   theme-only segments like `dark` apply globally).
   **Design spec is required (issue #24)**: calling without one returns
   `{ok:false, error:"design_spec_required", design_spec_draft:{…}}` —
   persist the draft (DESIGN.md payload), then retry generate with that
   spec (CLI: `generate <intent> spec=<base64-json>`; MCP/wasm: `spec`
   argument / `session_generate_spec`). The spec's palette (base keys primary/background/surface/text/muted/danger/success + extended secondary/info/warning/surfaceVariant/*Container; container keys absent from the spec are DERIVED from the spec's semantic colors over background — color decisions come from the spec, not engine presets) / typography /
   radius tiers / rules drive generation and norms judgment; the engine
   never silently falls back to its built-in design system. Mock data
   gaps (`mock_missing:[node ids]`) in the report/envelopes are for YOU
   to fill with domain-semantic sample entries — the engine detects but
   never invents sample content.
2. `template` — when you already know the exact page template id
   (`template dashboard home`). Same generative path, explicit selection.
3. `ops-batch-b64` / MCP `batch_apply` — a determined refinement pass in ONE
   call: newline-separated ops, base64-encoded (max 64). Aborts at the first
   error and returns its index for resume-from-breakpoint.
4. **Single tools (the fallback)** — freeform composition beyond the
   template library, surgical edits, micro-adjustments, probes. Nothing here
   is deprecated; the ladder ranks channels by cost, not by permission.

**Read the report before re-generating.** `missing` and `score` are the
engine telling you what a senior designer would add next; fix those with one
batch — or with tools, freely — instead of re-running generate.

**Anti-patterns (scoped to genUI-covered territory — tool mode itself is
never the crime):**

- Placing nodes one-by-one to build a standard page (login/settings/dashboard)
  that `generate`/`template` already covers.
- Hand-computing coordinates for content that `generate` produced — edit via
  ops; the engine settles layout.
- N single calls for a known list of edits where one batch would do.
- Shipping without reading `score`/`missing` — the report is the review loop.

Tie-breaker: does a template/recipe already express this intent? Yes →
genUI. No → build it with tools, freely — that is what the fallback is for.

## Quick Start

```bash
# Inspect and render one complete MBT source through the engine
moon run --target native cli
render-mbt-b64 <base64-utf8-mbt>
validate-mbt-b64 <base64-utf8-mbt>

# Human and Agent operations both return canonical MBT plus engine-rendered SVG
apply-human-mbt-op-b64 <mbt-base64> <operation-base64>
apply-agent-mbt-op-b64 <mbt-base64> <operation-base64>
```

Prebuilt CLI/MCP binaries (no toolchain needed) are published per platform by
`.github/workflows/binaries.yml` as `moonviz-bin-<platform>` (`bin/moonviz-cli`,
`bin/moonviz-mcp`).

### Operation grammar (mutating ops — Agent and Human share them)

Machine-readable source of truth: `list-ops` (CLI) / `list_ops` (MCP) emit the
complete op surface as JSON (op / usage / category / gates / description) —
`moonviz-ops.json` on Pages is generated from it. Keep this block in lockstep.

Session-level tools (stateful, mirror the CLI session commands):
`history` (init/commit/log/undo/redo/checkout/diff — design version control) ·
`collab_merge` (multi-agent three-way merge with OT conflict detection) ·
`animation_presets` / `animation_css` (6 presets → CSS @keyframes) ·
`protest` (assertion-based prototype test scripts).

Session envelope contract (wasm `session_*`, classic + wasm-gc):
every mutating surface (`session_apply_agent/human`, `session_constrain`,
`session_auto_fix`, `session_generate_responsive`, `session_tap`,
`session_component_compile_b64`, `history undo/redo/checkout`) returns the
canonical `.mbt.md` in its success envelope as `"mbt"`. Hosts that key
sessions by canonical text MUST persist the returned `mbt` and use it for
the next `session_open` — otherwise the mutation is silently lost on reopen.
Read-only surfaces keep the `{ok:true,data:...}` envelope.

Structural:
`create <name> [w] [h]` · `template <id> <name> [w] [h]` ·
`place <ab> <component> <id> [variant|-] [x] [y] [w] [h] [k=v ...]` (final-size place — gate evaluates final bbox) ·
`duplicate <ab> <new_name>` · `delete-artboard <ab>` ·
`move <ab> <node> <x> <y>` · `copy <ab> <node> <new_id> [dx] [dy]` ·
`delete <ab> <node>` · `reorder <ab> <node> front|back|up|down` ·
`flip <ab> <node> h|v|both|none` ·
`group <ab> <group_id> <n1> <n2> ...` · `ungroup <ab> <group_id>` ·
`align <ab> <mode> <n1> <n2> ...` · `resize-canvas <ab> <w> <h>` ·
`responsive <ab>` · `restyle <ab> <component_id> k=v ...`

Images: `place <ab> image <id>` then `update <ab> <id> text=<https://...|data:image/...> radius=<n>` —
a non-empty URL renders a real `<image>` (rounded clip, cover-fit); empty text falls back to the
placeholder glyph. The URL lives in the node's `text` field and round-trips through canonical MBT.

Multi-agent / versioning / animation / testing:
`collab-merge <base_rev> <agent>=<op>[+op...]`（OT 三方合并；op: insert/delete/
move/fill/radius/font/text/pos/size/gap）· `history init|commit|log|undo|redo|
checkout|diff`（设计版本控制）· `anim-css <node> <preset>` / `anim-list`
（press/fade_in/slide_in_right/modal_present/shake/pop）· `protest <ab> <script>`
（tap:x:y>board; back>board; swipe:left>board; set:node:val; noviol; render）

Navigation / theme / tokens / debt:
`flow <from_ab> <to_ab> <node>` (tap navigation edge) ·
`unflow <from_ab> <to_ab> <node>` (remove one navigation edge) ·
`generate-doc <intent> doc=<base64(设计文档)> [as <name>]
platform_class=<wear|mobile|wide|pc|web[,..]> [standard=auto|2in1|independent]`
— **0.2 enforced spec workflow + unified device standard**: the design spec is
extracted from a DESIGN DOCUMENT (sections 配色/字号/圆角/间距/动效/交互 +
`## 设备适配` with one section per declared device class), never improvised.
Device classes are `wear` / `mobile` / `wide` / `pc` / `web`; mobile+wide+pc
auto-enables the 2in1 adaptive standard. Missing platform_class →
`platform_class_ask`; missing device sections → `design_doc_platform_gaps`;
missing spec keys → `design_doc_spec_gaps` (nothing generated). Success carries
`spec_source:"design_doc"` + `platform_class`/`two_in_one`.
`spec-extract doc=<base64>` previews extraction; `comply <ab>` verifies
UI+interaction obedience (color/type/radius/motion/device/layout) including
recursive layout audit and same-device-class artboard-size consistency ·
`artboard-consistency` reports grouped canvas-size mismatches ·
`platform-variants <ab> platform_class=...` generates same-family variants ·
`sketch-inspect-b64 <b64>` recognizes a .sketch without loading (device classes +
`design_spec` draft + `spec_gaps` + `entry_board` + report-only component/state candidates) ·
`sketch-import-b64 <b64>` imports a .sketch into the session (entry from `isFlowHome`;
vector paths import as `style.path`, `w!=h` ovals become four-cubic Bezier paths,
`w==h` ovals keep `corner_radius=w/2`, clipping-mask groups degrade to a bbox Rect
with `sketch_clipping_mask_unsupported:<group>`, zero-dimension path frames are
rebuilt from curvePoint bbox with `sketch_path_degenerate_frame` (positive-frame
degenerate paths report that single key), original layers keep `sketch_oid` /
`source_class` provenance and path nodes `path_frame_w/h` while symbol-expanded
clones carry none, duplicate `do_objectID` reports `sketch_duplicate_oid:<oid>` once) ·
`sketch-export-b64 [board]` exports the current project as a deterministic .sketch
(single-subpath `style.path` → shapePath, multi-subpath → shapeGroup union,
`w==h` full-radius Rect → `_class=oval`; mixed winding reports
`sketch_path_compound_union`, degenerate paths fall back to rectangle with
`sketch_path_export_unsupported`; vector provenance is persisted — original layers
record raw `sketch_oid` + `source_class` and path nodes record `path_frame_w/h` —
so an oval-sourced `w!=h` node exported as shapePath reports
`sketch_oval_as_shape_path:<name>` while `w==h` ovals stay `_class=oval`; duplicate
`do_objectID` reports `sketch_duplicate_oid:<oid>` once on import; exporting claims
raw oids through a shared ledger so `do_objectID` stays unique per archive and
round-trip oid multisets match) ·
`sketch-patch-b64 <b64> [board]` patches the original archive (unknown fields preserved;
vector points are rewritten only when `style.path` actually changed, point
`cornerRadius` is kept by index when the point count is stable and reported as
`sketch_patch_point_radius_lost` otherwise, `sketch_patch_baseline_unknown` leaves
points untouched, shapeGroup radius writes the unique rectangle child) ·
MCP `import_sketch` / `export_sketch` / `patch_sketch` mirror the CLI (tool count 62) ·
`theme <name>` (`light dark high_contrast sepia nord sunset apple apple_dark harmony harmony_dark vivid editorial playful`;
aliases `ios`/`苹果` → apple, `鸿蒙`/`harmonyos` → harmony, plus a dark word → dark preset) ·
`token <name> <value>` (COLOR tokens ONLY — `primary`, `on_primary`,
`secondary`, `surface`, `background`, `error`, `text_primary`, ...; full set
via `list-tokens`. Spacing/radii/typography names return `unknown_token`.
An override recolors immediately, persists in the document's frontmatter
`tokens:` section, and setting the default value back removes it) ·
`autofill <ab>` (materialize the infer_missing report as real nodes; idempotent). Mock data is rule-detected only: envelopes/reports carry `mock_missing` node ids (empty list/table/card shells + placeholder texts) — **you must fill domain-semantic sample entries yourself** (≥2 per container); the engine never invents sample content.
`fix <ab>` (commits only when violations strictly decrease)

Interaction targets are a data layer, never a styling layer: bind `flow` to
the container the user actually taps (the row, the button, the card), never to
an inner text fragment, and never model interaction state through
fill/stroke/text changes. Host editors draw tap-target hot zones from these
bindings as their own overlay — a node must stay a complete, self-contained
visual whether or not a hot-zone marker is drawn on it.

Back navigation is built in: a tap on a back-like node (id containing
back/prev/return as a word; text 返回/后退/上一步/back/←/‹/«) with no flow or
marker returns to the previous artboard on the navigation stack — every host
gets this for free, no client-side heuristic needed. Back-like nodes are also
included in the interactions listing (v1 `"builtin":"back"` / v2
`"source":"builtin"` + `action.kind:"back"`). Validation:
in multi-artboard documents every non-entry artboard must have an exit — an
outbound `flow` or a back-like node; a page with neither strands the user and
is flagged under the norms dimension.

Node properties (`update <ab> <node> k=v ...`):
`w h text fill text_color stroke stroke_width radius opacity font_size weight
shadow rotate blur blend line tracking constraint align italic dash visible
layout gap justify padding width_mode height_mode x_mode y_mode name`

`fill` is a canonical paint-list: `paint (';' paint)*` (bottom→top), where each
paint is `none | #hex['*'alpha]['~'blend] | linear:stop(:stop)+['@'angle]['~'blend]['*'alpha] | radial:stop(:stop)+['@'cx':'cy':'radius] | image:tile|fill|fit|stretch:<url>`;
`!` disables a paint; stop is `#hex['*'alpha]['^'offset]`. Image URLs are
percent-encoded (`; + , * ~ @ ^` etc.) and only `http(s)`/`data:image/` are
accepted. Invalid new syntax returns `paint_invalid`; state `fill`/`text_color`
only accepts one solid (`none` or `#hex`/token) and rejects multi/gradient/image
with `state_paint_unsupported`/`state_paint_multi_unsupported`.

- `align` `left|center|right`; `italic true|false`; `dash solid|dashed|dotted`
- `visible false` hides the subtree without deleting it — it also stops
  rendering *and* hit-testing, so hidden nodes cannot be tapped
- `layout vertical|horizontal|none` enables/clears a container stack layout;
  `gap`, `justify start|center|end`, `padding` shape it
- `width_mode`/`height_mode` `hug|fill`; `w`/`h` also accept `fill`/`hug`
- `x_mode`/`y_mode` `center|start`; `x=@decl.center`, `x=@decl.end(24)`
- `name` renames a node (its carrier for interaction markers)

Vector paths (`update <ab> <node> path=<d>`): `path` is SVG path data
(`M L H V C S Q T A Z`, absolute or relative, implicit repeats) in node-local
pixels; only `kind=Rect` accepts it (`path_requires_rect:<kind>` otherwise).
Numbers are strict decimal (optional sign, fraction, exponent |e|<=308, finite;
coordinate |v|<=1e6); `A` flags accept only 0/1 (compact `0110` is allowed),
negative radii are rejected (not abs'd), rx/ry=0 degrades to a line. Empty or
`none` clears (and resets `path_frame_w/h` + `path_error`). Validation is atomic:
`path_invalid:<offset>`, `path_numeric_range:<offset>`,
`path_degenerate:no_drawable_segment|zero_length`, `path_size_unsupported:hug`,
`invalid_number:<field>` (strict numeric keys; zero Fixed `w`/`h` on a path node);
a failed batch leaves the document unchanged.
Canonical form is `M/L/C/Z` with 4-decimal numbers; closing straight segments are
omitted. Filling is always nonzero; SVG/HTML/React render the same `d` through
solid/gradient/image/tile paints (consuming the resolved path), while
PNG/terminal/RenderPlan fall back to the node bbox (no vector geometry; path nodes use a square bbox, no corner_radius, stroke=none draws no border). `place
... path=...` is transactional: `validate_edit_kvs` checks every k=v on the staged
node (unknown key -> `place_unknown_key:<key>`; position slots strict ->
`place_invalid_arg:<token>`) before a single insert, so a failed path inserts
nothing.
Provenance & resolution: a path write records `path_frame_w/h` = final Fixed
size; later `w/h` changes (update or resize-canvas) never rewrite authored
`style.path` — they only validate strict scaling against the authored frame
(overflow -> `path_numeric_range:0`, resize fails atomically) and reads/renders
use the resolved path (`vec_node_resolved_path`; legacy `path_frame=0` returns
authored unchanged). `.mbt.md`/JSON keep `path_frame_w/h`, `sketch_oid`,
`source_class` (non-path nodes keep provenance too) and Rect-only `path_error`
(written by lenient load; strict `from_json_strict` rejects invalid/non-Rect path;
`Document::path_debts()` surfaces debts, `commit_and_render` envelopes carry
`path_debt` + `path_debt_count` with `debt` = base debt + path_debt_count).
Full standard: `docs/15-vector-standard.md`.

Interaction and state (mutating):
`interact <ab> <node> <trigger> <action_spec>` ·
`uninteract <ab> <node>` ·
`state <ab> <node> <state_name> k=v ...` ·
`set-state <node> <state_name> [toggle] [artboard]` — define the state via `state`
BEFORE `set-state` can target it (otherwise `no_states`); pass `artboard` when
the node id repeats across boards (otherwise `ambiguous_state_node`)

- triggers: `tap long_press swipe_left swipe_right swipe_up swipe_down
  scroll_end key_enter focus blur`
- actions: `back` · `haptic` · `navigate_to:<board>` · `show_toast:<msg>` ·
  `set_text:<node>:<text>` · `set_state:<node>:<state>` ·
  `toggle_state:<node>` · `play_sound:<name>` ·
  `submit_form:<field>,<field>`（运行时产出带键值 FormSubmitted）
- interactions persist as name markers and are executed by the runtime:
  tap resolution is flow → marker → `NodeUpdated`
- gestures are first-class: `long_press[:seconds]` (duration preserved),
  `focus[:node]`, `blur[:node]`, `scroll_end`, `keyboard_enter` and
  `swipe_left|right|up|down` all dispatch markers/flows; a tap marker does
  NOT fire on long_press
- flow triggers share the same grammar: bare node id = `tap:<node>`;
  `flow <from> <to> <trigger|node>` rejects unknown triggers
- wasm hosts send gestures via `session_event(handle, artboard,
  "long_press:20:20:800")` (classic: `session_event_in`, main slot = spec,
  arg slot = artboard); invalid spec → `unknown_event`
- component states persist as `[state:name:k=v,...]` markers and apply as a
  render-time transform when activated

### Read-only ops (inspection — NOT accepted by the apply-op gates)

Both `apply-human-mbt-op-b64` and `apply-agent-mbt-op-b64` reject every op
below with `mbt_operation_unsupported`. Run them after `load-mbt-b64`:

`list` · `flows` · `list-templates` · `list-components` · `list-tools` ·
`list-tokens` · `list-themes` · `benchmark` ·
`lint <ab>` · `critique <ab>` · `query <ab>` · `infer <ab>` · `spec <ab>` ·
`missing <ab>` · `doc-json <ab>` · `states <ab>` · `interactions <ab>` ·
`export-svg <ab>` · `export-html <ab>` (self-contained interactive HTML
prototype: node-level tap bindings + component states as CSS variants) ·
`tap <ab> <x> <y>` (simulate a tap, returns state changes)

### CLI-pipeline-only (NOT reachable through either apply gate)

`constrain <ab> <intent_text>` — LAYOUT INTENT ONLY (居中 | 垂直居中 |
垂直排列 | 水平排列 | 等宽 | 等高 | 等间距 | 网格 N | 顶部 | 底部 |
放大 N | 缩小 N | 边距 N | 间距 N) — it does NOT do layering/z-order.
Both apply gates return `mbt_operation_unsupported`; it only runs on the
load/session pipeline. Layering: a fully-contained sibling (fullscreen
background + content) passes both gates since 0.1.5-fix (containment
exemption); z-order via `reorder <ab> <node> front|back|up|down`.
To rename a node through the gates, use `update <ab> <node> name=<id>`
(there is no standalone `name` op on the gated surface).

## MCP Server

Add to your MCP config:

```json
{
  "mcpServers": {
    "moonviz": {
      "command": "moon",
      "args": ["run", "--target", "native", "mcp"],
      "cwd": "/path/to/moonviz"
    }
  }
}
```

The tool registry lives in `core/agent_api.mbt` (single source of truth)
and is emitted by the CLI's `list-tools` as valid JSON in MCP `tools/list`
form: `name` / `description` / `inputSchema{properties,required}`. Both the
MCP server and the CLI consume it directly. Enumerate the surface from
`list-tools` (the docs site CI also deploys it as `moonviz-tools.json`);
do not cite a hardcoded tool count:

- **Project/template**: `list_templates`, `list_components`, `list_tokens`,
  `list_themes`, `list_artboards`, `apply_template`, `place_component`
- **Node editing**: `update_node` (full property key set above), `move_node`
- **Structure**: `group_nodes`, `ungroup_node`, `align_nodes`,
  `resize_canvas`, `restyle_component`, `generate_responsive`
- **Interaction**: `interact`, `uninteract`, `interactions`
- **Component states**: `define_state`, `set_state`, `list_states`
- **Inspection**: `query_nodes`, `lint_design`, `critique`, `auto_fix`,
  `read_mbt`, `render_mbt`, `export_svg`, `generate_spec`,
  `infer_page_type`, `infer_missing`, `suggest_alignment`,
  `extract_design_system`, `benchmark`, `export_artifact`
- **Theme/tokens/export**: `apply_theme`, `set_token`, `export_html`
- **User components**: `component_compile`, `component_describe`,
  `component_export`, `component_import`, `component_delete`,
  `library_snapshot`, `library_restore`

`ddp_view` is read-only metadata for integrations; it exposes no mutation path.

`list-tools` is the machine-readable tool registry (resolved: it
previously dumped a subset with unescaped nested JSON — fixed in the
`core/agent_api.mbt` registry rebuild).

Argument passing mirrors the CLI: list-ish arguments are comma-separated
(`nodes="a,b"`), property arguments are space-separated `k=v`
(`args="fill=#fff radius=8"`). Parsing tolerates both `"key":"v"` and
`"key": "v"` JSON spacing.

## Components

The component catalog is owned by `core/`, not by the Studio shell. `builtin_components()` currently provides **65 unique engine presets** across actions, inputs, selection, display, layout, navigation, feedback, and overlay categories, with variants and default geometry. The shell discovers this catalog through the engine and only renders previews/materializes operations.

### Component norms (read before placing — the engine checks these)

Three failure modes make a prototype "usable but sloppy"; the engine now guards all
three on every route: `list_components` carries a per-component `norm` hint,
`critique` reports deviations as its 9th principle (`norms`), and `auto_fix` repairs
them in one call.

- **Buttons never hug their label.** width ≥ text width + 24 (12 px breathing room each
  side), height 36–48, radius 8 (方正圆润). A box that exactly fits the text gets
  flagged and auto-widened.
- **Radius system:** buttons/chips/selects/search bars 8 (or height/2 for pills);
  avatars 999 (circle); full-width bars and rows (`app_bar`/`tab_bar`/`list_item`/
  `divider` spanning the artboard) radius 0 — rounded corners on full-bleed edges
  read as sloppiness.
- **Lists are never naked stacks.** Three or more flush-stacked `list_item` rows
  (menu pages, settings pages) need hairline separation: a 1 px `divider` at each
  row's bottom edge (inset ~16 px), or functional grouping into card `Frame`s.
  `critique` flags naked runs as the norms principle and `auto_fix` inserts the
  row-bottom dividers for you.
- **Text is always readable — color pairing is a hard rule, not a taste call.**
  Every text node is checked against its effective background (nearest painted
  fill up the tree). WCAG contrast below 2.0 is a collision (同色系: black-on-black,
  white-on-white) — strictly forbidden; `critique` flags it and `auto_fix` flips
  the text to black or white by background luminance. Aim for ≥ 4.5 on body text;
  never emit a node whose `text_color` is near its `fill`.
- **Buttons carry short labels** (2–4 CJK chars). Sentence-length labels belong in a
  different component; the norms dimension will call them out.
- **Components sit on the grid.** Rotation is limited to 90° steps (anything else
  is flagged and reset); radius tiers and full-bleed rules above complete the
  geometry standard.

## Rendering

The render path is:

```text
.ddp authenticated bytes
  → DDP codec
  → one complete `.mbt.md` source
  → official fence scanner
  → explicit MoonViz visual blocks
  → `@decl` parser
  → Prototype / Document / Scene Graph
  → layout solve + predicates
  → SVG / RenderPlan
  → Studio or read-only ddpView
```

Markdown is available as a source-reading view. It is never converted to HTML as the visual source of truth. SVG and RenderPlan are derived display outputs only.

Vector `style.path` is rendered faithfully only by SVG/HTML/React. `RenderPlan` has no path command and its `RenderPlan`/`RenderCommand` structures are unchanged: path nodes appear as a square bbox `CmdRect` (radius=0.0, `corner_radius` not applied; other nodes keep their radius); PNG/terminal draw the same square bbox for path nodes with no corner_radius and no fake border when `stroke=none` (other nodes keep radius and default stroke). `render_plan_report()` is implemented and returns `RenderPlanReport{plan,unsupported,protocol}` (protocol `render_plan_report:v1`), with `unsupported` listing `render_plan_unsupported:<node_id>` for path nodes (empty `[]` when none) and `RenderPlanReport::to_json` emitting canonical JSON; `plan` is the same command stream as `render_plan()`. Invalid or degenerate paths fall back to the node rectangle in SVG-like backends and are reported by the separate `vector_issues` diagnostics, not by `render_svg`.

## DDP

A `.ddp` file is the authenticated encrypted representation of one complete `.mbt.md` source. It is not a ZIP, archive, manifest, or collection of files. It contains no `pm-design.md`, OpenUI, HTML, or `.mvz.json` source.

The Tauri shell and browser server transport opaque DDP bytes through the authenticated codec. The engine then decrypts, validates, and renders the MBT source. Import is atomic: a bad password, damaged bytes, invalid MBT, unknown visual entry, invalid flow, or predicate failure leaves the current project unchanged.

## Read-only ddpView (removed)

`ddpView.html` was a read-only browser viewer (select a `.ddp`, decrypt via
the server's DDP codec, render via MoonViz, show diagnostics; no edit/save
controls). It lived in the demo repo, since renamed `deepdesign-studio`, and
was removed there along with the browser-mode server during a dead-code
purge. The design intent is preserved here for reference in case a viewer
returns.

## Architecture

- **Engine (`core/`, `decl/`)**: MBT scanning, visual declaration parsing, 65 component presets, project reconstruction, layout, predicates, Human/Agent gates, canonical MBT serialization, SVG and RenderPlan.
- **CLI/MCP**: Source-based engine protocols over stdin/stdout.
- **Tauri/browser shell**: file dialogs, opaque DDP transport, and visual presentation only.
- **DDP**: one encrypted `.mbt.md` source.
- **Release baseline (agent 元规则)**: whenever build artifacts are synced, docs, website, all
  artifacts, and the playground move to the same baseline together. Two authoritative values must
  agree (CI smoke asserts it, mismatch fails the job): `core/version.mbt` `ENGINE_VERSION` and
  `binaries.yml` `MOONVIZ_VERSION` in the engine repo. Full procedure:
  root [`AGENTS.md`](AGENTS.md) — checklist, sync targets, red lines.


## User Components (custom component registry)

The engine treats custom components exactly like builtins — the registry is
source-agnostic. Whether the declaration comes from an Agent (natural-language
translation) or a human (Studio canvas), the artifact is the same: a
single-artboard `.mbt.md` declaration with a `component:` front-matter section.

Workflow:

```
# 1. Agent drafts the declaration (params as ${name} slots in node attrs)
# 2. Compile & register (full pipeline: syntax → single-artboard → param
#    closure → instantiation probe → registry)
component-compile-b64 <b64>

# 3. Discover & use exactly like builtins
list-components        # merged view, source: user
component-describe <id>  # params/variants/usage template
place <artboard> <id> <inst> [variant|-] [x] [y] [w] [h] key=value...

# 4. Share — the ONLY outbound form is the proprietary MCF container
component-export <id>   # → mcf_b64 (byte source never leaves the engine)
component-import <b64>  # strict validation (magic/version/CRC×2/fingerprint)
                        # then FULL re-compilation before registration

# 5. Host-side persistence (engine is IO-free by design)
library-snapshot        # dump for the host to persist
library-restore-b64 ... # rehydrate at session start
```

Rules: `.mbt.md` component source exists only inside the engine/local library;
outbound distribution is always MCF. MCF is a pure data container — imports are
re-validated through the same compile pipeline, no code execution surface.
