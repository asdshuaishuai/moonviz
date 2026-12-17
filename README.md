# MoonViz — The Agent-Driven Prototype Design Engine for the AI Era

## What's New in the Next Release

**dev (0.2.1-dev, unreleased) — Sketch interoperability v1 and unified device
classes, plus the follow-up fixes from the 0.2.0 review.**

- **Unified device classes (v3.2)** — standards are unified by device capability,
  not per-platform: `wear` / `mobile` / `wide` (pad / foldable) / `pc` / `web`,
  with touch 44/48, pointer 24/32, per-class type floors and unified radius /
  breakpoint / motion tokens. Declaring `mobile+wide+pc` auto-enables the 2in1
  adaptive standard (window size classes 600/840/1200/1600 + panes + input
  switching). `design_compliance` runs six checks (color/type/radius/motion/
  device/layout), including recursive layout audit and the §1.11 artboard-size
  consistency hard gate (`artboard_size_inconsistent`): independent page
  artboards in the same device class / form factor must share the exact same
  canvas size.
- **Sketch interoperability (v1)** — `sketch-import-b64` opens a `.sketch`
  archive (v123 baseline) into the session; `sketch-inspect-b64` recognizes it
  without loading; `sketch-export-b64` regenerates a deterministic ZIP (stable
  UUIDs / entry order); `sketch-patch-b64` patches the original archive in
  place (unknown JSON fields preserved; mapped layers updated/added/removed).
  v1 maps artboards, groups, text, rectangles/ovals, bitmaps (data URL), vector
  free paths (`shapePath` curvePoint / `shapeGroup` union → `NodeStyle.path`)
  and tap flows; `artboard.isFlowHome` becomes `entry_board` (and can be written back on
  export); import also derives a `design_spec` draft (`source:"sketch"`), a
  `spec_gaps` array (missing keys are never invented) and report-only component
  candidates. Smart Layout / Flex `groupLayout` is statically mapped to
  `Frame` + `StackLayout` (and written back as Smart Layout when the stack is
  fully representable); symbol instances expand against a cross-page master
  index (instance `scale`, path-aware overrideValues for text/image/visibility/
  color/text style/layer style/nested symbol swap, background, cycle / depth /
  node-budget guards) and definition subtrees keep nested instances static;
  vector paths render through SVG/HTML/React and write back as `shapePath`
  points; boolean difference/intersection, clipping masks and constraints
  remain `lossy`; fills[]/gradients/images round-trip through the paint stack
  (N-stop, per-paint alpha/blend, disabled).
  Also available as MCP `import_sketch` /
  `export_sketch` / `patch_sketch` and SDK `@sdk.import_sketch` /
  `export_sketch` / `patch_sketch`.
- **Vector path standard (v1)** — `NodeStyle.path` is now spelled out in
  [`docs/15-vector-standard.md`](docs/15-vector-standard.md): the SVG subset
  (`M/L/H/V/C/S/Q/T/A/Z`), strict decimal numbers with `|v|<=1e6`, canonical
  `M/L/C/Z` at 4 decimals (trailing-zero trimming preserves magnitude:
  `0.34` stays `0.34`), atomic hard-write errors (`path_invalid`,
  `path_numeric_range`, `path_degenerate`, `path_requires_rect`,
  `path_size_unsupported:hug` with order-independent final-state checks),
  nonzero-only fill, and Sketch oval/compound-path mapping. v1 guarantees
  vector geometry on SVG/HTML/React only; PNG/terminal/`RenderPlan` fall back
  to the node bbox (PNG still applies `corner_radius` and the `#C8CDD6`
  stroke-none edge — declared, not a promise).
- **0.2.0 review fixes** —
  - Sketch patch write-back: truly empty pages no longer consume an imported
    artboard index (following pages keep their `sk_board_<n>` pairing and are
    not misread as deleted); bitmaps added inside new groups or new artboards
    now write their bytes into the archive under collision-free `images/`
    names.
  - Responsive breakpoints align with the unified device baselines: tablet is
    834×1194 (`[wide]`) and desktop 1440×900 (`[pc]`), with explicit device tags
    on variant display names so §1.11 groups by declared class (834 < 840 would
    otherwise be classified as mobile).
  - `generate_from_doc` now lands the declared `platform_class` canvas size and
    device tag on the generated artboard; `generate` / `generate_multi` accept
    optional `width` / `height` / `device_tag` and resize via `resize_canvas`.
- Test matrix: default target 706 / `--target native` 736, all green.

## What's New in 0.2.0

**0.2 is a broad upgrade: design spec as the first authority, refined aesthetics
and breathing room, and a complete animation + interaction system.**

- **Visual language (Apple HIG / HarmonyOS / style profiles as first-class)** —
  13 presets: apple/apple_dark/harmony/harmony_dark are WCAG-calibrated
  translations of the official palettes; vivid/editorial/playful style profiles
  carry equal weight; three-tier elevation, centered buttons, inverse chrome
  derived from the spec's hues.
- **Design spec is the first authority (enforced)** — base 7 palette keys plus
  extended keys (secondary/info/warning/surfaceVariant/*Container); container
  tints derived from the spec's semantic colors; spec tokens applied before
  template instantiation; off-palette literals surface in `spec_violations`;
  all 17 templates locked at zero violations under a vivid spec.
- **Animation system** — single source: `motion` tokens live in spec/theme
  (fast/base/slow/tick/stagger/stagger_max) and the export no longer hard-codes
  durations or beziers; entrance cascade saturates at step 8, press/hover/focus
  states, `Spring(k)` overshoot scales with stiffness (k=1 keeps legacy
  output), keyframe transform merging and SVG `fill` semantics fixed; per-board
  transitions (7 types) declared via `FlowEdge.transition` and exported.
- **Interaction system** — Action vocabulary closed (SubmitForm round-trips and
  executes in exports), long-press/swipe/focus/keyboard events into runtime and
  wasm `session_event`, gesture trigger normalization, builtin back fallback and
  ghost-navigation guard, export CSS.escape / unique DOM ids / a11y (tablist,
  focus ring, live region, aria-label, full reduced-motion) plus a syntax-gate
  regression test for the exported script.
- **Refinement & breathing room** — 17 templates × 5 panels audited with six
  fix rounds: text roles, theme round-trips and structural-template tokenization
  to zero; 8pt grid / content lines / trailing controls / bottom action bars /
  two-tier type scale / grouped spacing systematized; catalog 65x118.
- **Playground** — five requirement-spec presets plus side-by-side comparison of
  one intent under two specs (independent sessions).
- **Enforced spec workflow (0.2 close-out)** — the design spec moves from
  "advisory" to "process": CLI `generate-doc <intent> doc=<b64(design doc)>
  [as <name>]` has the engine DETERMINISTICALLY extract a spec from a design
  document (palette / typography / radius / spacing / motion / touch sections);
  missing key items refuse generation with `design_doc_spec_gaps` (no silent
  fallback to built-in specs), and the envelope carries
  `spec_source:"design_doc"`. `spec-extract doc=<b64>` previews the extraction;
  `comply <ab>` (`design_compliance`) runs four mechanical checks on the
  generated UI (color/type/radius/motion) — interaction timing must equal the
  spec's motion tokens, so both design and interaction fully obey the spec.
- Test matrix: default target 407 / `--target native` 426, all green; dual wasm
  ABI assertions (classic 87 exports incl. memory / gc 86) and the component
  table consistency self-check pass.

## What's New in 0.1.11

- **Spec-driven generation (issue #24)** — `generate` now requires a design
  spec (JSON: palette / typography / radius tiers / rules). A missing spec
  returns `design_spec_required` plus an editable `design_spec_draft`; the
  spec palette drives recoloring, typography and radius tiers are remapped,
  and norms tiers judge against the spec (button radius base = `radius.sm`).
  New export `session_generate_spec`; CLI `generate <intent> spec=<base64>`.
  **The spec is the first authority on color** (requirements → Agent extracts
  the spec → the engine follows): palette takes the 7 base keys plus extended
  keys (`secondary/info/warning/surfaceVariant/*Container`); container keys
  absent from the spec are DERIVED from the spec's semantic colors over
  background; spec tokens take effect BEFORE template instantiation (no
  theme→template ordering hazard); literal colors outside the palette are
  reported in `spec_violations`.
- **Interaction & content QA + hard gates (issues #25/#26)** — unbound
  interactive components, placeholder residue, empty shells and non-registry
  components are reported into the norms dimension; same-node multi-flow and
  clickable-hotzone overlap are AgentGate hard errors with locations.
- **Readability hard standards (issue #23)** — text contrast ≥ 4.5 (≥24px →
  3.0), pure-black/near-gray background ban, invisible-leaf detection,
  selected-state distinguishability + pure-black selected-color ban.
- **Atomic snapshot contract (issue #28)** — new `session_snapshot` returns
  `{revision, seq, canonical, render, animations, delta}`; `seq` strictly
  increases along mutation paths; delta/render are per-board incremental via
  `content_seq` invalidation (unchanged boards are O(1)).
- **Nine open issues closed** — empty document/artboard as a legal initial
  state (#27), SVG radius clamp rx=ry=min(r, min(w,h)/2) (#22),
  `session_constrain` envelope carries canonical mbt (#19), unknown
  frontmatter keys pass through canonical (#20), mock data is rule-detected
  only — `mock_missing` gap report, content authored by the agent (#25).
- **Toolchain migration** — adapted to moonc 20261023: `try?` removed (×4)
  and `Result::is_ok` reworked (×3).
- Test matrix: 314 (default target) / 330 (`--target native`), all green.

## What's New in 0.1.10

- **Full-domain audit & repair wave** — 83 confirmed findings fixed across the
  engine: data fidelity (save/open escape round-trip, Document JSON now carries
  all node style fields), envelope JSON legality (`json_escape` sweeps across
  wasm/CLI/MCP exports), wasm slot contract aligned with `docs/wasm-abi.md`,
  robustness (nested snap-to-grid, responsive variant tree validity, SVG
  transform/filter merging, `export_react` JSX), export surfaces (CLI `unflow`
  arm, CLI set-state off-by-one, MCP JSON-RPC id/notification semantics,
  missing-param validation), norms v2 touch rule reconciled with v1 tiers, and
  SDK repairs (Project methods, `sessionGenerate`, DDP decrypt mode, npm
  platform-package version alignment).
- **Docs & site full sync** — every count re-anchored to live engine output
  (62 tools / 27 ops / 86 wasm exports / 10-dimension critique / 52 core
  modules), version examples moved to `<ver>` placeholders.
- Test matrix grows to 298 (default target) / 314 (`--target native`), all green.

## What's New in 0.1.9-fix

- **Hardening patch** — component norms + built-in back navigation (merged from dev),
  device Git operating rules documented (gh-first, SSH fallback). Full test suite
  green on the default target and `--target native`.

  （Correction note — this fix-2 exists to correct the packaged README; an earlier version of this section wrongly listed Smart UX
  consumption-surface items — those live on the release/1.0 branch and are NOT
  part of 0.1.9-fix. The shipped binaries/packages are unaffected.）



- **Component norms — buttons never hug their label.** Weak models produce
  "works but not polished" documents from three root causes; norms detects and
  repairs all of them with one shared criteria set (`core/norms.mbt`):
  - **Label padding** — action components (button/chip/tag/fab): width ≥ text
    width + 24 (12 per side), height ≥ font size + 20 (band-aware: chip 28,
    tag 22, fab 56; multi-line labels counted by line).
  - **Radius bands** — rounded family (button/chip/tag/select/search_bar/fab)
    snaps to the 8px band, over-tall radii collapse to height/2 (pill); avatars
    stay circular (radius 999).
  - **Full-bleed goes square** — app_bar/tab_bar/list_item/divider spanning the
    artboard drop their corner radius (rounded corners poke past screen edges).
- **critique dimension 9 `norms`** — deviations scored with ready-to-use
  suggested sizes; **auto_fix** performs the norm pre-repair (it only rewrites
  dimensions it actually changes, so `fill`/`hug` size strategies survive
  radius-only/height-only fixes); **`list_components`** now carries a `norm`
  field per entry, so the agent sees the band at component-selection time —
  the review-and-repair loop shares one criteria set.
- Advisory by design: no gate semantics change, existing documents incur no
  new visual debt. Hardening: norm issue strings and fix details are
  JSON-escaped (raw backslashes/quotes in labels used to break the critique
  response envelope).

## What's New in 0.1.8

- **Manifest migration to `moon.mod`** — `moon fmt` across the repo (deprecated
  `moon.mod.json` removed). Root cause fix for mooncakes.io docs generation:
  `moon doc` rejects the deprecated manifest, so 0.1.7 shipped with
  "Documentation failed to generate" on the registry while installs worked.
  All package configs migrated; full three-target regression + ABI assertion green.
- Code formatting pass (`moon fmt`) — behavior-neutral, 210 tests green.

## What's New in 0.1.7

- **Official MoonBit native package — LIVE on [mooncakes.io](https://mooncakes.io)**:
  [`moon add asdshuaishuai/moonviz`](https://mooncakes.io/asdshuaishuai/moonviz) installs 0.1.7,
  then embed the engine via the `sdk/` facade:

  ```moonbit
  import {
    "asdshuaishuai/moonviz/sdk" @sdk
  }

  fn main {
    let p = @sdk.new()
    let r = @sdk.apply(p, "create home 390 844")
    let svg = @sdk.render_svg(p, artboard="home")   // → SVG string
  }
  ```

  Package metadata is complete (license=MIT, keywords, repository, homepage) and the
  install → compile → render loop is verified against the published artifact.
  Publishing bypasses the moon CLI's HTTP/2 upload bug via direct multipart POST —
  see AGENTS.md.
- Built with moonc ≥ 0.10.14 (version-gated in CI).

## What's New in 0.1.6-moon

- **One-step final-size placement** — `place <ab> <comp> <id> [variant|-] [x] [y] [w] [h]`:
  the gate evaluates the final bbox, eliminating the intermediate-state rejections
  (place at default size → get blocked → update to fix) that caused 111 rejections in a real LLM run.
- **In-product undo / time travel** — `session_history` on the wasm surface
  (init/commit/log/undo/redo/checkout/diff), responses carry canonical MBT for host persistence.
- **`unflow` op** — remove a single navigation edge instead of rebuilding the artboard.
- **Self-describing `constrain` errors** — cannot_parse now returns the full intent vocabulary.
- **Toolchain** — built with moonc ≥ 0.10.14; CI now runs check + full tests + example repro
  with a moonc version gate.


> 🇨🇳 简体中文: [README.zh-CN.md](./README.zh-CN.md)

**`.mbt.md` is the single source of truth, MoonBit is the unified compute kernel. Agents discover components, place elements, check quality, and fix violations through a tool API — all over a structured text protocol. This repository is 100% MoonBit with zero hand-written JS/Node.**

```
┌─────────────────────────────────────────────────────────────┐
│  Agent (any LLM)                                             │
│  discover components → create artboard → place → lint →      │
│  fix → export                                                │
└──────────────┬────────▲─────────────────────────────────────┘
               │ Agent Tools API (62 tools, JSON in/out)
┌──────────────▼────────┴─────────────────────────────────────┐
│  Engine core/ + decl/ (pure MoonBit libraries)               │
│  ┌────────────┐ ┌────────────┐ ┌───────────┐ ┌───────────┐ │
│  │ DesignTokens│ │ Components │ │ Project   │ │ Agent API │ │
│  │ 17 colors/  │ │ 65 comps × │ │ multi-    │ │ lint/diff │ │
│  │ 7 spacing/  │ │118 variants│ │ boards/   │ │ /suggest  │ │
│  │ 6 radii/    │ │            │ │ flows/    │ │           │ │
│  │ 8 font sizes│ │            │ │ tokens    │ │           │ │
│  └────────────┘ └────────────┘ └───────────┘ └───────────┘ │
│  ┌────────────┐ ┌────────────┐ ┌───────────┐ ┌───────────┐ │
│  │ Scene Graph │ │ Layout     │ │ Non-crash │ │ Decl      │ │
│  │ node tree   │ │ solver     │ │ preds     │ │ round-trip│ │
│  │             │ │ Fixed/Fill │ │ P0–P4     │ │ .mbt.md   │ │
│  └────────────┘ └────────────┘ └───────────┘ └───────────┘ │
│  ┌────────────┐ ┌────────────┐ ┌───────────┐               │
│  │ SVG output  │ │ PNG pixels │ │ Terminal  │               │
│  │             │ │ DEFLATE+AA │ │ canvas    │               │
│  └────────────┘ └────────────┘ └───────────┘               │
└──────────────┬────────▲─────────────────────────────────────┘
               │ .mbt.md fact source
┌──────────────▼────────┴─────────────────────────────────────┐
│  decl/login.mbt.md etc. (compiled & executed by moon check/test) │
└─────────────────────────────────────────────────────────────┘
```

## Selected Agent Tools (subset)

Every name below is taken verbatim from the live dictionary (`list-tools` on the CLI / `tools/list` on MCP, 62 entries) — nothing here is a placeholder.

| Tool | Semantics |
| :--- | :--- |
| `list_components` | List all UI components (builtin + user) with variants/categories/descriptions |
| `list_tokens` | List design tokens (colors/spacings/radii/typography) |
| `list_artboards` | List all artboards in the project with metadata and node counts |
| `apply_template` | Instantiate a template as a new artboard (id = template_id unless overridden) |
| `place_component` | Place a component instance on an artboard at final size (w/h applied at place time, so the gate evaluates the final bbox) |
| `update_node` | Edit node properties via space-separated k=v pairs |
| `query_nodes` | Query nodes of an artboard (id/kind/component/rect/style/text) |
| `lint_design` | Design quality lint (contrast/touch-target/spacing/readability); returns structured suggestions |
| `auto_fix` | Auto-fix fixable violations on an artboard |
| `align_nodes` | Align ≥2 nodes (modes: left / right / top / bottom / hcenter / vcenter) |
| `suggest_alignment` | Suggest alignment fixes for an artboard |
| `export_html` | Export the whole project as a self-contained interactive HTML prototype (node-level flows, state CSS, nav stack, toast) |
| `export_svg` | Export one artboard as SVG (themed surface/outline) |
| `export_design_system` | Export an artboard's extracted design system as deliverables: tokens JSON + CSS custom properties |
| `collab_merge` | Multi-agent three-way merge: submit N agents' op sequences, get conflicts + auto-resolution |
| `history` | Design version control: init/commit/log/undo/redo/checkout/diff (time travel + semantic diff) |
| `animation_presets` / `animation_css` | List the 6 animation presets / generate CSS @keyframes for a node |
| `protest` | Run a prototype test script (assertion-based navigation/inputs/render/violations) |
| `variants` | Variant exploration: fork an artboard into named variants (deep copy + state rebuild, atomic precheck), score every artboard (violations/lint/alignment/nodes), merge a source variant into a target (deep copy, same_artboard rejected) |
| `read_mbt` | Return canonical `.mbt.md` source from a base64 document |
| `render_mbt` | Validate + render canonical `.mbt.md` (full artboards JSON) |
| `ddp_view` | Report DDP codec status (read-only view) |
| `generate` | **Generative UI entry (execution tier 1)**: one-sentence intent → engine picks a semantic template, self-heals norms/predicates, returns a report (autofix/missing/score). Prefer over node-by-node placement |
| `batch_apply` | **Execution tier 2**: multiple session ops in ONE call (newline-separated, base64, max 64); executes in order, aborts at the first error and returns its index |

Lower-level primitives such as `create` / `fix` / `autofill` are **ops**, not tools — they live in the 27-entry op dictionary (`list_ops`) and are reached through `batch_apply` or the CLI line protocol.

## Generative UI: genUI First, Tools as the Fallback

Two modes, one engine — both fully retained:

- **genUI (primary)** — `generate` one sentence of intent → complete,
  norms-healed artboard + report (autofix/missing/score); `autofill`
  materializes the report's missing elements; `batch_apply` packs a
  refinement pass into one call.
- **Tool mode (fallback, fully retained)** — the complete per-node
  vocabulary (all 62 tools / 27 ops) stays unchanged: freeform artboards,
  layouts no template matches, surgical edits, probes. The ladder ranks
  channels by cost, not by permission — falling through to tools is correct
  behavior whenever no recipe expresses your intent.

## Built-in Page Templates (17 complete pages)

| Template | Contents |
|:---|:---|
| `login` | Logo + title + email + password + sign-in button + sign-up link |
| `list` | App bar + search bar + category chips + item list (row dividers) + bottom nav |
| `detail` | Back bar + hero image + title + specs + description + primary CTA |
| `checkout` | Back bar + order summary + form fields + fee breakdown (row dividers) + submit |
| `signup` | Title + name + email + password × 2 + sign-up button |
| `dashboard` | App bar + stat cards 2×2 + chart + activity list |
| `profile` | Avatar + name + bio + stats + actions + content list |
| `settings` | 4 groups (notifications/privacy/appearance/about) + sign-out button |
| `list_detail` | List page + detail page |
| `onboarding` | Three-page onboarding |
| `empty_state` | Illustration + copy + CTA button |
| `web_landing` | Web landing page: hero + feature cards + CTA |
| `web_login` | Web login: split layout with branding panel |
| `web_dashboard` | Web dashboard: sidebar + topbar + stat cards + table |
| `pc_app` | Desktop app frame: sidebar navigation + content |
| `adaptive_landing` | Adaptive landing page for web widths |
| `login_v2` | Login page, second style variant |

## Built-in Component Library (65 components × 118 variants)

| Component | Category | Variants |
| :--- | :--- | :--- |
| `button` | actions | primary / secondary / danger |
| `text_input` | inputs | default / filled |
| `card` | layout | elevated |
| `app_bar` | layout | surface / primary |
| `divider` | layout | default |
| `heading` | display | h1 / h2 / h3 / h4 |
| `body_text` | display | body / caption |
| `badge` | display | primary / success |

## Design Lint

| Rule | Severity | Checks |
| :--- | :--- | :--- |
| `contrast` | error | Text contrast ≥ WCAG AA 4.5:1 |
| `touch_target` | warning | Interactive elements ≥ 44×44 |
| `spacing` | info | Padding inside containers ≥ 8 |
| `empty_container` | warning | Frame with no children |

## Quick Start

### Environment Setup

```bash
# 1. Install the MoonBit toolchain (moon ≥ latest stable)
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
moon version    # Verify: ~/.moon/bin/moon is on PATH

# 2. Clone the engine repository
git clone https://github.com/asdshuaishuai/moonviz && cd moonviz

# 3. (Optional, for DDP encrypted distribution) Build the Rust codec
cd ddp && cargo build --release && cd ..
#    Produces ddp/target/release/ddp_codec (stdin JSON → stdout JSON)
#    Override the path with MOONVIZ_DDP_HELPER; the SDK searches ddp/target/{debug,release} automatically

# 4. Full test suite (dynamic: `moon test --target native` is the full matrix; counts grow with the release)
moon test
```

### First Run

```bash
# A. Stateful CLI session: one command per stdin line → one JSON per stdout line
moon run --target native cli
template login t_login 390 844     # Create an artboard from a template
create t_home 390 844              # Target artboard for navigation
update t_login welcome_title text="Welcome back"
flow t_login t_home login_btn      # Sign-in button → navigate to home
export-mbt-human                    # HumanGate validation + returns canonical .mbt.md
exit

# B. Stateless one-shot: render / validate (base64 carries multi-line MBT source)
moon run --target native cli <<< "render-mbt-b64 $(base64 <<< "$MBT")"

# C. MCP Server (stdio JSON-RPC, plugs into any MCP client)
moon run --target native mcp

# D. Prebuilt binaries (no toolchain, millisecond startup)
moon build --release --target native mcp
_build/native/release/build/mcp/mcp.exe   # Self-contained executable (links libc only)

# E. Interactive canvas / scripted demo
moon run --target native playground       # Interactive (`png` command emits a PNG)
moon run playground                       # Scripted demo
```

## MoonBit Package (mooncakes.io)

The engine is also a native MoonBit package on [mooncakes.io](https://mooncakes.io) — embed it directly in any MoonBit project:

```bash
moon add asdshuaishuai/moonviz
```

```moonbit
// Use the SDK facade (sdk/) — same op surface as CLI/MCP/WASM
let p = @sdk.new()
let _ = @sdk.apply(p, "template login t_login 390 844")
let _ = @sdk.apply(p, "place t_login button btn - 20 20 120 44")
let svg = @sdk.render_svg(p, artboard="t_login")     // engine raw output
let mbt = @sdk.canonical(p)                          // canonical .mbt.md fact source
```

Publishing is done from this repo with `moon login` + `moon publish` (mooncakes.io account required).

## Repository Tour

```
moonviz/
├── core/
│   ├── node.mbt       Node tree (scene graph)
│   ├── layout.mbt     Layout solver
│   ├── predicates.mbt Non-crash predicates P0–P4
│   ├── policy.mbt     Dual-route policy (human soft / agent hard)
│   ├── patch.mbt      Transactional patches
│   ├── tokens.mbt     Design tokens (Material 3 style)
│   ├── component.mbt  Component system (65 components × 118 variants)
│   ├── project.mbt    Multi-artboard project + navigation flows + lint + fix suggestions
│   ├── agent_api.mbt  Agent tool API (62 tools + list-ops op dictionary)
│   ├── autofix.mbt    Auto-fix engine (overflow shrink/overlap shift)
│   ├── templates.mbt  Page template library (login/dashboard/settings/profile/empty state…)
│   ├── align.mbt      Smart alignment (grid snap/centering/equal spacing/near-detection)
│   ├── variants.mbt   Variant exploration (fork/score/merge)
│   ├── interaction.mbt Interactive prototypes (Trigger/Action/Transition/nav stack)
│   ├── artifact.mbt   Agent intermediate artifacts (.moonviz cross-agent handoff)
│   ├── runtime.mbt    Embedded runtime SDK (events/render plan/hot reload/input)
│   ├── intelligence.mbt Design intelligence (page-type inference/missing detection/suggestions/scoring)
│   ├── lineage.mbt    Lineage tracking (token/component usage + change impact + design-system audit)
│   ├── prototest.mbt  Prototype testing (assertion-based verification of navigation/input/render/violations)
│   ├── reasoning.mbt  Layout reasoning (natural-language constraints → StackLayout/alignment/scaling)
│   ├── responsive.mbt Responsive breakpoints (phone/tablet/desktop auto-adaptation)
│   ├── collab.mbt     Multi-agent collaboration (operational transform/conflict detection/three-way merge)
│   ├── history.mbt    Design version control (time travel/branching/change replay/undo-redo)
│   ├── critique.mbt   AI design critique (automatic review against 10 design principles)
│   ├── annotate.mbt   Design annotation (auto-generated spec docs/CSS variables/spacing-color-type annotations)
│   ├── animation.mbt  Property animation (keyframes/easing/timeline choreography/CSS export)
│   ├── extract.mbt    Design-system reverse extraction (infer tokens + component patterns from existing designs)
│   ├── theme.mbt      Theme system (13 predefined themes incl. Apple HIG / HarmonyOS / style profiles, auto dark/token switching/registry)
│   ├── slots.mbt      Component slot system (6 composable components/nested content distribution/recursive composition)
│   ├── benchmark.mbt  Performance benchmark engine (node stats/complexity analysis/anti-pattern detection/optimization advice)
│   ├── diff.mbt       Semantic diff (added/moved/resized/restyled)
│   ├── export.mbt     HTML prototype + React TSX export
│   ├── svg.mbt        SVG rendering
│   └── agent_test.mbt Agent workflow end-to-end tests
├── decl/              Declaration DSL + .mbt.md round-trip
├── cli/               Agent CLI (newline-framed JSON-lines protocol; one process = one stateful session)
├── desktop/           Self-rendering service, client-guided (engine has no UI — the client's webview hosts the rendered artifact; system-layer fallback returns results for webview-less native apps)
├── mcp/               MCP Server (stdio JSON-RPC; 62 tools mirroring the CLI)
├── wasm/              WASM boundary — dual builds: wasm-gc (JS hosts, JS String Builtins) + classic standard MVP; 86 exports each (gc/classic lists identical): 62 session_* APIs (36 direct i32-handle APIs incl. session_history undo/redo, session_collab_merge, session_animation_presets/css, session_protest, session_variants + 26 session_*_in slot variants) + 24 stateless APIs & slot helpers (classic exports 87 incl. memory)
├── ddp/               Rust ddp_codec: DDP1 encryption (Argon2id+XChaCha20-Poly1305) / DDP2 keyless (zstd+CRC32)
├── sdk/               MoonBit SDK facade (mooncakes.io: `moon add asdshuaishuai/moonviz` → @sdk.new/apply/render_svg/canonical)
├── sdk/node/          Node SDK "moonviz-engine-sdk": sessions/Project builder/DDP bridge (pure transport)
├── sdk/wasm/          WASM SDK "moonviz-engine-wasm": in-process render/validate, zero toolchain (Node ≥22 / modern browsers)
├── npm/               npm distribution: moonviz-mcp (launcher) + moonviz-skill + moonviz-bin-<platform> (prebuilt platform packages)
├── playground/        Terminal canvas + PNG rendering + REPL
├── site/              Website (GitHub Pages: asdshuaishuai.github.io/moonviz/)
├── scripts/           publish-all.sh / backup-release.sh (release scripts) + check-wasm-abi.mjs
├── examples/          DDP2 parse/render replica samples (CI example repro)
└── docs/              Design documents 01–12 + wasm-abi.md
```

## Webview Self-Rendering (desktop/, client-guided)

The engine provides rendering — but never uses it on its own. The engine has
**no UI, no window, and never acquires a rendering surface by itself**; the
capability is strictly **client-guided**: the client (Tauri / Electron / any
native shell) launches the engine, points it at a source
(`MOONVIZ_DOC=<path.mbt.md>`), and hosts the result:

1. **Client webview surface** — point your webview at the rendered artifact
   (`MOONVIZ_OUT`, default `moonviz-render.html`): a fully self-contained
   interactive prototype (tab switching / flows / toasts / state polymorphism
   baked in). Tauri / Electron ship zero rendering code.
2. **System fallback** — in a native environment with no webview, the engine
   renders via the system layer and returns the result: the artifact on disk,
   or the self-contained HTML on stdout when disk is unavailable.

With no guidance (no `MOONVIZ_DOC`) the engine stays inert — a usage envelope
only, no rendering, no files (CI asserts this). The whole chain
`.mbt.md → load_mbt_project → export_html` runs in-process, pure MoonBit —
no sidecar, no upper-layer framework. See `desktop/README.md`.

## Interactive Prototype System

Prototypes are not static pictures — MoonViz has a complete interaction runtime:

| Concept | Description |
|:---|:---|
| **Trigger** | tap / long_press (duration preserved) / swipe / scroll_end / keyboard / focus / blur — all dispatched by the runtime |
| **Action** | navigate_to / back / toggle_state / set_state / set_text / submit_form (`submit_form:email,pwd`; runtime emits a keyed FormSubmitted) / show_toast / haptic / play_sound |
| **Transition** | push / pop / modal / sheet / fade |
| **ComponentState** | Component polymorphism (default / pressed / disabled / loading) |
| **NavigationState** | Navigation stack (push / pop / back) |
| **Motion** | Engine-sourced motion tokens (120/180/240/360ms scale + easing curves incl. spring) drive the exported prototype: direction-aware transitions (navigate forward / back reversed / tab fade), spring press feedback, staggered entrance (saturating from the 8th node), `prefers-reduced-motion` support, ESC = back |

## Agent Intermediate Artifacts (.moonviz)

Agent A finishes a design → exports a `.moonviz` JSON file → Agent B reads it and continues.

```json
{
  "meta": { "version": "0.1.0", "created_by": "agent-abc", "context": "Food delivery app" },
  "artboards": { "login": { "name": "Login", "size": [390,844], "decl": "..." } },
  "flows": [{ "from": "login", "to": "home", "trigger": "tap:submit" }],
  "todo": ["Add form validation", "Create error state"],
  "notes": [{ "artboard": "login", "note": "Email needs regex", "priority": "high" }]
}
```

## Embedded Runtime SDK

How other projects embed MoonViz:

```moonbit
let rt = MoonVizRT::create(project, initial_artboard="login")?
rt.set_input("email", "user@test.com")
let changes = rt.handle_event(TapEvent(160.0, 422.0))  // → navigate to home
let plan = rt.render_plan()                               // → RenderPlan (backend-agnostic display list)
rt.hot_reload(new_decl)                                   // → hot reload (keeps nav stack and input values)
```

The RenderPlan is a **backend-agnostic display list** (CmdRect / CmdText / CmdLine / CmdClip) that any rendering backend (Canvas / Skia / SVG / terminal / OpenGL) can consume.

## Design Intelligence

The engine does not just execute designs — it **understands** them:

| Capability | Description |
|:---|:---|
| `infer_page_type` | Infer page type from node structure (auth/dashboard/list/profile/settings…) |
| `infer_missing` | Infer missing elements from page type ("login page is missing a forgot-password link") |
| `suggest_improvements` | Suggest improvements based on design principles (hierarchy/spacing/consistency/density) |
| `design_quality_score` | Composite grade A–D (hierarchy/consistency/stability/richness) |

## Lineage Tracking

You changed one token — which nodes are affected?

| Capability | Description |
|:---|:---|
| `token_lineage("primary")` | Every node using the primary color (with artboard + field) |
| `component_lineage("button")` | Location and size of every button instance |
| `impact_analysis(patch)` | Preview a patch's impact (color contrast/size overflow/position) |
| `audit_design_system` | Audit hardcoded colors → suggest nearest-token replacements |

## Prototype Testing

A prototype is not just "looks right" — it is **testable**:

```moonbit
let pt = ProtoTest::create(project, initial="login")?
pt.tap_and_expect_navigate(160, 422, "home")  // tap sign-in → home
pt.back_and_expect("login")                    // back → login
pt.set_input_and_expect("email", "a@b.com")    // input value stored correctly
pt.expect_no_violations()                      // no layout violations
pt.expect_renderable()                         // render plan non-empty
pt.result() // → {"status":"PASS","passed":5,"failed":0}
```

## Layout Reasoning Engine

The agent says "center the buttons", the engine infers parameters and executes — no StackLayout API knowledge required:

```moonbit
p.apply_constraint("center align", artboard="login")   // → center_in_parent
p.apply_constraint("vertical stack", artboard="login") // → StackLayout(Vertical)
p.apply_constraint("equal widths", artboard="login")   // → all width = Fill
p.apply_constraint("spacing 16", artboard="login")     // → gap = 16
p.apply_constraint("scale 1.5x", artboard="login")     // → all sizes × 1.5
p.apply_constraint("grid 8", artboard="login")         // → snap_to_grid(8)
```

14 layout intents in Chinese and English; numbers auto-extracted ("间距 16px" → gap=16.0).

## Responsive Breakpoints

One design adapts automatically to phone/tablet/desktop:

```moonbit
p.generate_responsive(artboard="login")
// → creates login_tablet (834×1194) + login_desktop (1440×900)
//   layout auto-adapts: phone vertical → tablet widened → desktop horizontal multi-column

p.preview_breakpoint(artboard="login", breakpoint="tablet")
// → preview the tablet variant

p.list_breakpoint_variants(artboard="login")
// → [{"breakpoint":"mobile","width":390}, {"breakpoint":"tablet","width":834}, ...]
```

| Breakpoint | Size | Adaptation strategy |
|:---|:---|:---|
| mobile | 390×844 | Vertical single column, compact spacing |
| tablet | 834×1194 | Vertical kept, cards widened ×1.3, spacing 16 |
| desktop | 1440×900 | Horizontal multi-column, spacing 24, margins 48 |

## Multi-Agent Collaboration

The core scenario of the AI era: **multiple agents working on one prototype at the same time**.

```moonbit
let cm = CollabManager::new(base_revision=1)
let agent_a = cm.join("designer_bot")     // Agent A: design the login page
let agent_b = cm.join("ux_optimizer")     // Agent B: optimize layout

agent_a.add_op(OpSetFill("login_btn", "#4B6BFB", "#FF0000"))
agent_b.add_op(OpSetPosition("login_btn", 24.0, 100.0, 400.0, 450.0))

let conflicts = cm.total_conflicts()  // → 0 (different fields, parallel is safe)

// If there is a conflict:
agent_b.add_op(OpSetFill("login_btn", "#4B6BFB", "#00FF00"))  // same field, different value
cm.total_conflicts()  // → 1 (needs resolution)
cm.status()           // → "Conflicts: 1 ⚠"
```

**Conflict rules**:

| Case | Result |
|:---|:---|
| Different nodes | ✅ No conflict |
| Same node, different fields | ✅ No conflict (parallel is safe) |
| Same node, same field, same value | ✅ Idempotent, auto-resolved |
| Same node, same field, different values | ⚠️ Conflict, manual choice required |
| One deletes + the other edits | ⚠️ Conflict, keeping the edit suggested |
| Both delete | ✅ Idempotent |

**Operational transform (OT)**: simultaneous inserts at the same position are ordered by timestamp.

## Design Version Control

Every change produces a commit; agents can time-travel, branch, and replay changes:

```moonbit
let h = DesignHistory::new(doc)
h.commit("agent_a", "change button color", ops, doc)   // rev 1
h.commit("agent_b", "increase spacing", ops2, doc)     // rev 2

h.log()          // → "→ rev2 [agent_b] increase spacing
  rev1 [agent_a] change button color
..."
h.checkout(1)    // → time-travel to rev1's document snapshot
h.undo()         // → back to rev1
h.redo()         // → forward to rev2
h.replay(0, 2)   // → replay all operations
h.branch(1, "experiment") // → branch from rev1
h.diff(0, 2)     // → semantic diff between two revisions
```

## AI Design Critique Engine

The engine reviews prototypes like a **senior designer** — not rule checking (that's lint), but a holistic evaluation against 10 design principles (the 9th, `norms`, scores component-craft deviations; the 10th, `visual`, scores visual-language debts — shadow misuse, indistinguishable cards, non-concentric corners):

| Principle | What is checked |
|:---|:---|
| Visual hierarchy | ≥ 3 font sizes (clear size contrast) |
| Proximity | Spacing between related elements ≥ 8px (Gestalt) |
| Alignment | Nodes snap to the grid |
| Consistency | Colors come from design tokens |
| Whitespace | Reasonable density (not cramped, not sparse) |
| Balance | Left/right visual weight is balanced |
| Focus | A clear primary CTA exists (primary button) |
| Rhythm | Spacing values unify to standard tokens |
| Norms | Component norms: button-label fit, contrast, seam dividers, touch targets |
| Visual | Visual language: shadows belong to containers, cards stay distinguishable, nested corners stay concentric |

```moonbit
p.critique(artboard="login")
// → {"principles":10,"results":[
//     {"principle":"visual_hierarchy","score":9,"verdict":"good",...},
//     {"principle":"visual","score":9,"verdict":"good",...},...]}

p.critique_summary(artboard="login")
// → "Design Critique: B (7/10)"
```

## Design Annotation (Developer Handoff)

Auto-generate a developer handoff spec from the prototype — the equivalent of Figma Dev Mode:

```moonbit
p.generate_spec(artboard="login")
// → Markdown document containing:
//   ## Components (component list + variants + sizes)
//   ## Colors (colors + semantic token mapping)
//   ## Typography (font sizes + tokens)
//   ## Spacing (exact coordinates)
//   ## Layout (flex-direction/gap/padding)
//   ## CSS Custom Properties (--color-* / --spacing-*)
```

## Property Animation System

Prototypes need motion — property interpolation / easing functions / timeline choreography:

```moonbit
let tl = Timeline::new()
tl.add(fade_in_animation("title"))         // fade in
tl.add(slide_in_right("card"))             // slide in from right
tl.add(press_animation("submit_btn"))      // press bounce
tl.add_sequence([modal_present("modal"), shake_animation("error")]) // sequential

tl.to_css() // → generates complete CSS @keyframes + animation
```

**6 easing functions**: Linear / EaseIn / EaseOut / EaseInOut / Spring / Bounce
**6 animation presets**: press / fade_in / slide_in_right / modal_present / shake / pop
**Choreography**: parallel (`add`) / sequential (`add_sequence`) / delayed

## Design-System Reverse Extraction

Hand the engine an existing prototype and it **infers** the design system:

```moonbit
let ds = p.extract_design_system(artboard="dashboard")
ds.summary()
// → Extracted Design System:
//     Colors: 6 tokens
//       primary = #4361EE (used 5x, confidence 0.9)
//       surface = #FFFFFF (used 12x, confidence 0.9)
//       error = #BA1A1A (used 1x, confidence 0.5)
//     Spacing: 3 values
//       md = 8px, xl = 16px, xxl = 24px
//     Typography: 4 sizes
//       h2 = 24px, h3 = 20px, body = 14px, caption = 12px
//     Components: 3 patterns
//       card (4 instances), button (2 instances), heading (3 instances)
```

**Inference logic**:
- Colors: sorted by usage frequency → brightness/saturation analysis → semantic name inferred (primary/surface/error)
- Spacing: gap/padding identified → matched to standard token names (xs/sm/md/lg/xl)
- Font sizes: matched to the standard scale (display/h1-h4/body/caption/overline)
- Components: ≥2 nodes with identical (kind, fill, radius) → inferred as one component pattern

**Extract → reuse loop**: Agent extracts a design system from design A → creates design B with those tokens and components → visual consistency is automatic.

## Theme System

One-click dark/light/custom theme switching — **every node referencing tokens updates automatically**:

```moonbit
p.apply_theme("dark")         // → surface becomes #1A1C1E, text #E0E0E0
p.apply_theme("nord")         // → Nordic palette
p.apply_theme("high_contrast") // → WCAG AAA high contrast

p.set_token("primary", "#FF5722")  // single-token change, global effect
p.preview_themes("btn")            // preview the button under each theme

p.enable_auto_dark()          // derive a dark variant from the current theme
```

**13 predefined themes** (first-class Apple HIG / HarmonyOS aesthetic presets with dark variants, plus vivid/editorial/playful style profiles):

| Theme | Style | primary | surface |
|:---|:---|:---|:---|
| light | Light (default) | #4361EE | #FFFFFF |
| dark | Dark | #A5B4FC | #1A1C1E |
| high_contrast | High contrast | #0000EE | #FFFFFF |
| sepia | Sepia | #8D6E63 | #FAF6F0 |
| nord | Nordic | #88C0D0 | #3B4252 |
| sunset | Warm sunset | #BF360C | #FFF8E1 |
| apple | Apple HIG (#F2F2F7 grouped canvas) | #0068D6 | #FFFFFF |
| apple_dark | Apple HIG dark | #409CFF | #2C2C2E |
| harmony | HarmonyOS (#F1F3F5 layered canvas) | #0A59F7 | #FFFFFF |
| harmony_dark | HarmonyOS dark | #5291FF | #26292D |
| vivid | Vivid (tinted canvas) | #6D28D9 | #FFFFFF |
| editorial | Editorial (paper warm) | #111827 | #FFFFFF |
| playful | Playful (teal + orange) | #0F766E | #FFFFFF |

The aesthetic presets are **accessible translations** of the official palettes, not
copies: every tier is WCAG-calibrated (button text and all three text tiers on all
three surfaces ≥ 4.5:1 — the readability standard applies to every theme). Aliases
normalize: `ios`/`hig` → apple, `harmonyos`/`huawei` → harmony, and a dark word in the
same name (`harmony dark`) lands on the dark preset. Three equivalent channels at
generation time: an aesthetic word in the intent (`apple style login`), the design
spec's `"style":"apple"` key (palette then overrides same-named roles), or `theme apple`.

**Auto dark**: `Theme::auto_dark(light)` → invert each RGB channel (hue rotates 180°) → a dark variant is generated automatically.

## Component Slot System

Like React/Vue children/slots — the agent places content into designated component slots:

```moonbit
p.place_slotted(artboard="page", component_id="modal", instance_id="dialog")
p.fill_slot(artboard="page", instance_id="dialog", slot_name="title", content="Confirm")
p.fill_slot(artboard="page", instance_id="dialog", slot_name="content", content="Are you sure?")
p.fill_slot_with_component(artboard="page", instance_id="dialog",
  slot_name="actions", child_component="button", child_id="ok_btn")  // recursive composition
```

**6 composable components**:

| Component | Slots | Layout |
|:---|:---|:---|
| `card` | header / content / footer | vertical, gap=8, padding=16 |
| `list` | header / item_1..3 | vertical, gap=4 |
| `form_field` | label / input / error | vertical, gap=4 |
| `modal` | title / content / actions | vertical, gap=16, padding=24 |
| `app_bar` | leading / title / trailing | horizontal, gap=12 |
| `tab_bar` | tab_1..4 | horizontal, gap=0 |

**Key capabilities**:
- **Default content**: empty slots auto-fill defaults (Card header → "Title")
- **Recursive composition**: `fill_slot_with_component` puts a Button into the Modal's actions slot
- **Slot inspection**: `list_slots` returns every slot and its current content

## Performance Benchmark Engine

After the agent produces a design, the engine answers "will this design run well":

```moonbit
let bench = p.benchmark_artboard(artboard="dashboard")
// → { nodes: 15, depth: 3, fill: 8, hug: 2, score: 85 }

let proj = p.benchmark()
proj.report()
// → Performance Benchmark Report
//   Overall: B (72/100)
//   Total nodes: 45
//   [dashboard] 15 nodes, depth 3, 8 Fill, 2 Hug, score 85/100
//   [login] 10 nodes, depth 2, 3 Fill, 1 Hug, score 90/100

p.suggest_optimizations(artboard="dashboard")
// → {"optimizations":1,"detail":[{"type":"reduce_fill","description":"8 Fills; fixed sizes would reduce solve work"}]}
```

**Benchmark metrics**:

| Metric | Meaning | Anti-pattern threshold |
|:---|:---|:---|
| node_count | Total nodes | > 100 |
| max_depth | Max tree depth | > 8 |
| fill_node_count | Fill nodes (layout solve cost) | > 30 |
| hug_node_count | Hug nodes (highest cost) | > 20 |
| avg_children | Average children per node | > 15 |
| layout_complexity | Layout solve operation count | - |
| svg_bytes | SVG render output bytes | - |
| memory_estimate | Memory estimate (nodes×200 + text×2) | - |

**Scoring** (0–100): node count(30) + depth(25) + Fill(25) + Hug(20) → A/B/C/D

## Dual Gates and Visual Debt

The two editing routes apply different merge thresholds to the same set of non-crash predicates (P0–P4) (`core/policy.mbt`):

| | HumanGate (`export-mbt-human` / `apply-human-mbt-op-b64`) | AgentGate (`export-mbt-agent` / `apply-agent-mbt-op-b64` / `render-mbt-b64`) |
|---|---|---|
| Structural predicates (lost nodes/empty artboard/broken flows) | **Hard block** — the patch is rejected as a whole | **Hard block** |
| Visual predicates (overflow/overlap/contrast) | Soft warning — merge allowed, violations recorded as **visual debt** | **Hard block** — any violation rejects the whole patch |
| Typical shape | Mid-drag canvas states can be saved with debt | Programmatic edits must be right in one shot |

- **Debt is not an error**: the human route's export carries the current visual debt list in the `debt` field; Studio surfaces it as a badge, and later edits or `auto_fix` can repay it.
- **The agent's responsibility boundary**: zero tolerance on the agent route — the engine returns a Reject with the blocking violation list (artboard + predicate name + details), and the agent fixes and replays the patch; this guarantees agent writes never degrade document quality.
- **Render is acceptance**: `render-mbt-b64` fully rebuilds from source at AgentGate level — products of both routes pass the same render acceptance.

## Integration Overview

Seven integration routes, the same `.mbt.md` fact source, the same dual gates:

| Route | Shape | Fits |
|---|---|---|
| **CLI line protocol** | `moon run --target native cli` (newline-framed JSON; one process = one stateful Project session) | Scripts, CI, manual driving |
| **MCP** | `npx -y moonviz-mcp` (prebuilt platform binary, stdio JSON-RPC) or `moon run --target native mcp` | Claude Desktop / ZCode / Cursor and other MCP clients |
| **Node SDK** | npm `moonviz-engine-sdk` (spawns the CLI: sessions/Project builder/dual-gate ops/DDP bridge) | Node-hosted backends/toolchains |
| **WASM SDK** | npm `moonviz-engine-wasm` (wasm-gc in-process render/validate, JS String passthrough) | Browsers, Edge Functions, dependency-free rendering on Node ≥22 |
| **SKILL** | Repo-root `SKILL.md` (agent operation spec: fact-source discipline/dual-gate semantics/red lines) | Any coding agent's skill mount |
| **DDP container** | Rust `ddp_codec` (DDP1 encrypted / DDP2 keyless) | Encrypted design distribution, read-only viewers |
| **WASM (classic)** | `moon build --target wasm` — pure WASM MVP (0 imports, linear memory), consumed by wasmtime/wasmi and any spec-compliant runtime | Rust hosts, server-side embedding |

Every `engine-v*` tag publishes the **full artifact set** to GitHub Releases: 4 platform binary tarballs + both wasm builds (versioned, e.g. `moonviz-wasm-gc-<ver>.wasm` / `moonviz-wasm-classic-<ver>.wasm`) + the current npm package tarballs. Distribution does not depend on npm alone.

MCP client configuration (npx prebuilt route):

```json
{
  "mcpServers": {
    "moonviz": {
      "command": "npx",
      "args": ["-y", "moonviz-mcp"],
      "env": { "MOONVIZ_DIR": "/path/to/moonviz" }
    }
  }
}
```

Environment variable cheat sheet: `MOONVIZ_DIR` (engine root, must contain `cli/moon.pkg`) · `MOONVIZ_MOON`/`MOON` (moon executable directory) · `MOONVIZ_DDP_HELPER` (full path to ddp_codec) · `MOONVIZ_CLI_BIN` (prebuilt CLI binary, takes precedence over `moon run`).

## Tech Stack and Binary Distribution

### The rendering pipeline in one sentence

One `.mbt.md` → declaration parsing (literate block scanning) → scene graph (node tree + Fixed/Fill/Hug size specs) → **two-pass layout solve** (sizes first, positions second; failure ≠ crash) → P0–P4 non-crash predicates + dual-gate acceptance → three pure-MoonBit render backends: **SVG** (the vector main path: system font stack + elevation shadow tokens + gradient paints), **PNG** (a homegrown software rasterizer: 2x supersampled AA + rounded-corner scanning + a 5×7 bitmap font + pure-MoonBit DEFLATE, 5–20× smaller output), and a **terminal ANSI true-color canvas** (camera pan/zoom + pick & drag). Any host backend (Canvas/Skia/OpenGL) integrates through the backend-agnostic **RenderPlan display list**. The full pipeline is documented in [docs/10-render-pipeline.md](docs/10-render-pipeline.md).

### Stack composition

| Layer | Technology | External dependencies |
|---|---|---|
| Engine kernel + three render backends + CLI/MCP | **100% MoonBit** | `moonbitlang/core` standard library only |
| WASM boundary | MoonBit → wasm-gc | none (JS String Builtins) |
| DDP codec | Rust (standalone ddp_codec process) | argon2 / chacha20poly1305 / zstd |
| npm launcher / Node SDK | very thin JS | zero dependencies |

### Binary distribution: moon exists only at compile time

`moon build --release --target native` produces **self-contained binaries** (CLI 1.26MB / MCP 1.10MB; `otool -L` verifies they link only the system libc). Copy them to a machine without moon or sources and they just work. Distribution matrix:

| Consumer | Needs moon? | Needs engine sources? |
|---|---|---|
| `npx moonviz-mcp` (MCP clients) | ✗ | ✗ (source-side tools set MOONVIZ_DIR) |
| Node SDK + `moonviz-bin-<platform>` | ✗ (auto-discovers the prebuilt CLI) | ✗ |
| Browsers / Edge (moonviz-engine-wasm) | ✗ | ✗ |
| Engine developers | ✓ | ✓ |

Binary archives are also published on GitHub Releases (`engine-v*` tags), so distribution does not depend on npm alone.

### MoonBit toolchain risk management

MoonBit evolves fast; minor versions carry real behavioral risk. Four layers of mitigation:

1. **Artifact freezing** (the fundamental measure): prebuilt binaries and WASM are snapshotted once released — later breaking toolchain changes cannot affect any distributed artifact; language uncertainty is isolated at build time.
2. **Build toolchain**: CI (`binaries.yml`) installs the **latest** moon (pinned versions have been pulled from the download CDN); toolchain upgrades are exercised by the full test suite + CLI/MCP smoke gates on every build.
3. **Protocol stability**: external protocols such as `SolvedLayout` / `GateDecision` / `RenderPlan` are deliberately stable (the solver reserves a Cassowary swap interface) and do not drift with language versions.
4. **Component isolation as backstop**: DDP already demonstrates the standalone-process route for non-MoonBit components; in the extreme, any component can be replaced that way without touching the `.mbt.md` fact-source format.

## Architecture Red Lines

- **The engine depends on no client**: core/decl are pure libraries
- **Agents have zero dependency on the engine internals**: interaction happens over the JSON text protocol
- **100% MoonBit**: zero hand-written JS/Node/frontend code

## Documentation Index

- Website and full usage docs: https://asdshuaishuai.github.io/moonviz/ (usage / CLI / Node SDK / WASM / MCP / SKILL / DDP)

1. [01-architecture.md](docs/01-architecture.md) — Layered architecture
2. [02-mbtmd-format.md](docs/02-mbtmd-format.md) — The `.mbt.md` spec and the declaration DSL
3. [03-scene-graph.md](docs/03-scene-graph.md) — The visual document model
4. [04-layout-and-predicates.md](docs/04-layout-and-predicates.md) — Layout engine and non-crash predicates
5. [05-sync-pipeline.md](docs/05-sync-pipeline.md) — Bidirectional incremental sync pipeline
6. [06-render.md](docs/06-render.md) — Render backends
7. [07-agent-loop.md](docs/07-agent-loop.md) — Agent workflow and error-fix loop
8. [08-roadmap-risks.md](docs/08-roadmap-risks.md) — Implementation path and risks
9. [09-rendering-ecosystem.md](docs/09-rendering-ecosystem.md) — MoonBit rendering ecosystem survey
10. [10-render-pipeline.md](docs/10-render-pipeline.md) — **Complete technical notes on the rendering scheme and pipeline** (declaration parsing → layout → predicates → SVG/PNG/terminal backends + tech stack + binary distribution and toolchain risk)
11. [11-user-components.md](docs/11-user-components.md) — User components (component_compile / component_import / component_export)
12. [12-generative-ui.md](docs/12-generative-ui.md) — Generative UI and the Agent execution strategy (pipeline / report-driven loop / composite intents / integration matrix / invariants)
