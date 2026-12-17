///|
/// Agent 工具 API：LLM Agent 驱动原型设计的标准接口。
///
/// 本文件是**工具能力字典的单一事实源**：MCP 的 tools/list、CLI 的
/// `list-tools`、落地项目的 moonviz-tools.json 全部由 list_tools_json()
/// 生成。参数定义与 mcp/main.mbt 的 execute_tool 实际提取逻辑一一对应，
/// 修改 handler 时必须同步这里（反之亦然）。

// ---------------------------------------------------------------------------
// 工具注册
// ---------------------------------------------------------------------------

///|
/// 单个参数：名称 / JSON 类型 / 说明 / 是否必需
pub(all) struct ToolArg {
  name : String
  type_ : String
  desc : String
  required : Bool
}

///|
pub(all) struct AgentTool {
  name : String
  description : String
  args : Array[ToolArg]
}

///|
fn arg(
  name : String,
  type_ : String,
  desc : String,
  required~ : Bool,
) -> ToolArg {
  { name, type_, desc, required, }
}

///|
fn s(name : String, desc : String) -> ToolArg {
  arg(name, "string", desc, required=true)
}

///|
fn so(name : String, desc : String) -> ToolArg {
  arg(name, "string", desc, required=false)
}

///|
fn n(name : String, desc : String) -> ToolArg {
  arg(name, "number", desc, required=true)
}

///|
/// 可选数字参数（缺省由引擎内部约定，如 place 的 w/h ≤0 = 沿用默认尺寸）
fn no(name : String, desc : String) -> ToolArg {
  arg(name, "number", desc, required=false)
}

///|
/// 引擎内置工具清单：与 mcp/main.mbt execute_tool 的分支一一对应
///（不写死数字，分支数随工具注册演进，漂移由 wbtest 锚定）。
pub fn list_tools() -> Array[AgentTool] {
  let tools : Array[AgentTool] = []
  let add = fn(name : String, description : String, args : Array[ToolArg]) {
    tools.push({ name, description, args, })
  }
  // ---- 组件库 ----
  add(
    "list_templates",
    "List all available page templates (id/name/size). Pick one, then apply_template.",
    [],
  )
  add(
    "list_components",
    "List all UI components (builtin + user) with variants/categories/descriptions.",
    [],
  )
  add(
    "component_compile",
    "Compile & register a user component from a .mbt.md declaration.",
    [s("source_b64", "base64(utf8) user component declaration")],
  )
  add(
    "component_describe",
    "Describe a user component: params/variants/usage string.",
    [s("component_id", "user component id")],
  )
  add(
    "component_export",
    "Export a user component declaration (base64 .mbt.md).",
    [s("component_id", "user component id")],
  )
  add("component_import", "Import user components from MCF bundle.", [
    s("mcf_b64", "base64 MCF bundle"),
  ])
  add("component_delete", "Delete a user component.", [
    s("component_id", "user component id"),
  ])
  add(
    "library_snapshot",
    "Snapshot the whole user component library (for persistence).",
    [],
  )
  add("library_restore", "Restore user components at session start.", [
    s("source_b64s", "space-separated base64 declarations"),
  ])
  // ---- 项目 / 令牌 / 主题 ----
  add(
    "list_tokens",
    "List design tokens (colors/spacings/radii/typography). Reference these for visual consistency.",
    [],
  )
  add(
    "list_themes",
    "List builtin theme names (light/dark/high_contrast/sepia/nord/sunset/apple/apple_dark/harmony/harmony_dark/vivid/editorial/playful).",
    [],
  )
  add(
    "list_artboards",
    "List all artboards in the project with metadata and node counts.",
    [],
  )
  add(
    "apply_theme",
    "Switch global theme: rewrites matching node colors via role recolor (reversible). Frontmatter `theme:` persists it.",
    [s("theme", "theme name from list_themes")],
  )
  add(
    "set_token",
    "Override a single design token; recolors old-value literals immediately and persists via frontmatter `tokens:`. Setting the default value back reverts it.",
    [
      s("token", "token role, e.g. primary"),
      s("value", "hex color value, e.g. #FF7A45"),
    ],
  )
  // ---- 画板 / 模板 ----
  add(
    "apply_template",
    "Instantiate a template as a new artboard (id = template_id unless overridden).",
    [
      s("template_id", "template id from list_templates"),
      so("artboard", "artboard id for the new board (default: template_id)"),
      so("name", "alias of artboard"),
    ],
  )
  add(
    "export_artifact",
    "Export an MBT-derived artifact bundle for this agent session.",
    [],
  )
  // ---- 节点查询 / 编辑 ----
  add(
    "query_nodes",
    "Query nodes of an artboard (id/kind/component/rect/style/text). style.path is the resolved path (authored path scaled from path_frame_w/h to the solved rect), suppressed for non-Rect nodes; style includes path_frame_w/h, and sketch_oid/source_class/path_error only when non-empty (path_error is Rect-only).",
    [s("artboard", "artboard id")],
  )
  add(
    "place_component",
    "Place a component instance on an artboard at final size (w/h applied at place time, so gate surfaces evaluate the final bbox). Transactional: all k=v (including path) are validated on the staged node before a single insert_node commit; any failure leaves the document unchanged and inserts nothing. k=v path writes use the shared validate_edit_kvs rules (kind=Rect only; path_invalid:<offset>, path_numeric_range:<offset>, path_degenerate:<reason>, path_requires_rect:<kind>, path_size_unsupported:hug, invalid_number:<field> for zero path-node w/h, unknown k=v -> place_unknown_key:<key>); a successful path write records path_frame_w/h and clears path_error. Numeric args x/y/w/h are strict decimals (invalid_number:<key>).",
    [
      s("artboard", "artboard id"),
      s("component_id", "component id from list_components"),
      s("instance_id", "unique node id for the instance"),
      so("variant", "variant name (or '-' for default)"),
      n("x", "x position"),
      n("y", "y position"),
      no("w", "final width (>0 overrides default size; omit to keep default)"),
      no("h", "final height (>0 overrides default size; omit to keep default)"),
      so("args", "space-separated k=v slots for user component params"),
    ],
  )
  add("update_node", "Edit node properties via space-separated k=v pairs.", [
    s("artboard", "artboard id"),
    s("node_id", "node id"),
    s(
      "args", "k=v keys: w h text fill text_color stroke stroke_width radius opacity font_size weight shadow rotate blur blend line_height tracking flip text_align font_style stroke_dash path visible constraint. Image src goes in text=<url>. path is SVG path data M/L/H/V/C/S/Q/T/A/Z in node-local pixels, kind=Rect only; empty or none clears (also resets path_frame_w/h and path_error). A path write records path_frame_w/h = final Fixed size; later w/h changes do NOT rewrite authored style.path, they only validate strict scaling against authored frame (path_numeric_range:0 on overflow) and reads/renders use the resolved path; path nodes reject zero Fixed w/h. All numeric keys are strict whole-token decimals. Validation is strict and atomic: path_invalid:<offset>, path_numeric_range:<offset>, path_degenerate:no_drawable_segment|zero_length, path_requires_rect:<kind>, path_size_unsupported:hug, invalid_number:<field>; on error the document is unchanged",
    ),
  ])
  add("move_node", "Move a node to absolute x/y.", [
    s("artboard", "artboard id"),
    s("node_id", "node id"),
    n("x", "new x"),
    n("y", "new y"),
  ])
  add("group_nodes", "Group >=2 nodes into a frame/group.", [
    s("artboard", "artboard id"),
    s("new_id", "group id"),
    s("nodes", "comma-separated node ids"),
  ])
  add("ungroup_node", "Ungroup a group; children return to parent.", [
    s("artboard", "artboard id"),
    s("node_id", "group id to dissolve"),
  ])
  add(
    "align_nodes",
    "Align >=2 nodes. modes: left right top bottom hcenter vcenter.",
    [
      s("artboard", "artboard id"),
      s("mode", "alignment mode"),
      s("nodes", "comma-separated node ids"),
    ],
  )
  add(
    "resize_canvas",
    "Resize an artboard canvas. Atomic: width/height must be strict finite numbers >0 and <=1e6 (invalid_number:<key>); reflow failures return invalid_resize_size:<w>x<h> or invalid_resize_size:<node_id> and leave the original document unchanged. Authored style.path/path_frame are never rewritten: path scaling overflow fails the whole resize, valid paths resolve to the new solved size at read time.",
    [
      s("artboard", "artboard id"),
      n("width", "new width (finite, >0, <=1e6)"),
      n("height", "new height (finite, >0, <=1e6)"),
    ],
  )
  add(
    "restyle_component",
    "Restyle a user component definition (affects instances).",
    [
      s("artboard", "artboard id"),
      s("component_id", "component id"),
      s("args", "space-separated k=v pairs"),
    ],
  )
  // ---- 质量 / 智能建议 ----
  add(
    "lint_design",
    "Design quality lint: contrast/touch-target/spacing/readability. Returns structured suggestions.",
    [s("artboard", "artboard id")],
  )
  add("critique", "AI-flavored design critique for an artboard.", [
    s("artboard", "artboard id"),
  ])
  add(
    "benchmark",
    "Run the engine benchmark suite (render/validate timings).",
    [],
  )
  add("auto_fix", "Auto-fix fixable violations on an artboard.", [
    s("artboard", "artboard id"),
  ])
  add("generate_spec", "Generate a structured design spec from an artboard.", [
    s("artboard", "artboard id"),
  ])
  add(
    "infer_page_type",
    "Infer the page type (login/list/detail/dashboard...).",
    [s("artboard", "artboard id")],
  )
  add("infer_missing", "Infer and suggest missing elements for an artboard.", [
    s("artboard", "artboard id"),
  ])
  add("suggest_alignment", "Suggest alignment fixes for an artboard.", [
    s("artboard", "artboard id"),
  ])
  add(
    "extract_design_system",
    "Extract the implicit design system (palette/typography/spacing) from an artboard.",
    [s("artboard", "artboard id")],
  )
  add(
    "export_design_system",
    "Export an artboard's extracted design system as deliverables: tokens JSON (machine) + CSS custom properties (frontend-ready).",
    [s("artboard", "artboard id")],
  )
  add(
    "generate_responsive",
    "Generate responsive variants (_tablet/_desktop) for an artboard.",
    [s("artboard", "artboard id")],
  )
  // ---- 生成式 UI（执行策略第一级：意图声明，引擎生成）----
  add(
    "generate",
    "Generative UI entry: describe the page in one sentence; the engine picks a semantic template, self-heals norms/predicates, and returns a report (autofix/missing/score). Prefer this over placing nodes one by one — the agent declares intent, the engine generates. Composite intent: \"+\"-separated segments (e.g. \"登录+注册\", max 4) expand to multiple artboards wired with adjacent auto-navigation flows, returned as a mode:\"multi\" envelope (count/artboards/flows).",
    [
      s(
        "intent", "one-sentence page intent (zh/en keywords, e.g. \"登录页 dark\" / \"web 落地页\" / dashboard); composite \"登录+注册\" splits on \"+\" (max 4 segments) → mode:\"multi\" envelope. NOTE: theme applies project-wide (recolors all existing artboards)",
      ),
      so("name", "artboard name (default = template id)"),
      s(
        "spec", "design spec JSON (issue #24, required): {v, palette{primary/background/surface/text/muted/danger/success}, typography{display/h1/h2/h3/h4/body/caption}, spacing[], radius{sm/md/lg}, rules[]}. Absent/blank → {ok:false,error:design_spec_required,design_spec_draft:{…}} — persist the draft, then retry generate with it; the engine never silently falls back to its built-in design system",
      ),
    ],
  )
  add(
    "generate_from_doc",
    "Enforced spec workflow: extract the design spec from a DESIGN DOCUMENT (palette/typography/radius/motion + device section), then generate. Missing platform_class returns platform_class_ask (options wear/mobile/wide/pc/web); mobile+wide+pc auto-enables the 2in1 adaptive standard. The document must contain ## 设备适配 with one section per declared device class; missing key items return design_doc_spec_gaps/design_doc_platform_gaps and nothing is generated. On success the envelope carries spec_source:\"design_doc\" + platform_class/two_in_one; recursive layout audit hard issues and artboard-size inconsistency block delivery. Verify with design_compliance.",
    [
      s("intent", "one-sentence page intent (same grammar as generate)"),
      s(
        "doc", "design document markdown text (sections: 配色/字号/圆角/间距/动效/交互 or English equivalents)",
      ),
      so("name", "artboard name (default = template id)"),
      s(
        "platform_class",
        "device classes, comma-separated: wear | mobile | wide | pc | web. Missing = platform_class_ask; mobile+wide+pc auto-enables 2in1.",
      ),
      so(
        "standard", "auto (default) | 2in1 | independent — opt out of automatic 2in1",
      ),
    ],
  )
  add(
    "import_sketch",
    "Import a .sketch archive (v123 baseline) into the session: artboards, groups, text, rectangles/ovals, bitmaps (data URL) and tap flows become a Project. Symbol instances expand against a cross-page symbolMaster index (instance scale, path-aware overrideValues for text/image/visibility/color/text style/layer style and nested symbol swap, background, cycle/depth/node-budget guards; definition subtrees keep nested instances static). Also derives a design_spec draft (source:sketch — background/primary/surface/text colors, body/h1/caption sizes, sm/md/lg radii), a spec_gaps array for missing keys (never invented), and report-only component candidates (app_bar/tab_bar/button/text_input/card/list_item in recognized.components), state candidates from layer names (pressed/disabled/hover/active in recognized.states), plus interaction_gaps. ZIP limits and path traversal are enforced; fills[] round-trip as a canonical paint stack (multi-fill, N-stop linear/radial gradients, pattern images, per-paint alpha/blend, disabled). ShapePath/line/triangle/polygon/star and compound shapeGroup paths import as vector NodeStyle.path (arcs converted to cubic Bezier); oval w==h keeps corner_radius=w/2 while w!=h becomes a four-cubic Bezier path (no capsule approximation), and clipping-mask groups degrade to a bbox Rect placeholder (children=[], sketch_clipping_mask_unsupported:<group>) with zero-dimension path frames rebuilt from curvePoint bbox (sketch_path_degenerate_frame). flips (isFlippedHorizontal/Vertical), border dashPattern (mapped to dashed/dotted), and node-level blendMode round-trip. Library symbols, Smart Layout dynamic semantics, boolean difference/intersection, clipping masks, point cornerRadius, shadows and angular/noise gradients or pattern-tile scaling are reported in lossy (never silently dropped); Vector provenance IS persisted: original layers record sketch_oid (raw do_objectID) and source_class (text/image/oval/rectangle/shapeGroup/shapePath/group); path nodes record path_frame_w/h; symbol-expanded clones carry empty provenance. Duplicate do_objectID among original layers reports sketch_duplicate_oid:<oid> once (node ids keep _1/_2 suffixes). A positive-frame path whose outline is degenerate reports only sketch_path_degenerate_frame (single key, no sketch_shape_unsupported). Lenient JSON load records path_error for invalid Rect path; strict load is from_json_strict. Returns board/node/text/image counts + device_classes + entry_board/entry_source (Sketch isFlowHome, else first board) + design_spec + spec_gaps + recognized + warnings/lossy (empty arrays are []).",
    [
      s(
        "data_b64", "base64 of the .sketch ZIP bytes (line protocol safe; no file path needed)",
      ),
    ],
  )
  add(
    "export_sketch",
    "Export the current Project as a deterministic .sketch ZIP (v123, stable UUIDs/entry order): fills[] are written layer by layer (solid/gradient with all stops/pattern image, per-paint alpha/blend, isEnabled), vector paths become shapePath/shapeGroup (single subpath -> shapePath, multiple -> shapeGroup union; mixed winding reports sketch_path_compound_union; degenerate paths fall back to rectangle with sketch_path_export_unsupported), and a w==h full-radius Rect is written as _class=oval without fixedRadius. Vector provenance is honored: raw sketch_oid is claimed through a shared SkOidLedger (first holder keeps the raw oid; missing/duplicate nodes fall back to a derived UUID, keeping do_objectID unique across boards/page/document), points are built from the resolved path (authored path scaled by path_frame_w/h to the target frame), and an oval-sourced node (source_class==oval) with w!=h exported as shapePath reports sketch_oval_as_shape_path:<name>; w==h ovals export as _class=oval and single-rectangle shapeGroups do not report. Node flip/dash/node-level blend are written; text colour falls back to a representative solid when it is a gradient. Returns base64 in b64 plus boards/nodes/images counts, the board written as isFlowHome (entry_board), and warnings/lossy. entry_board defaults to the first board with no incoming flow, else the first board. Regenerate semantics. Use patch_sketch instead when the original archive should keep its unknown fields/unmapped layers.",
    [
      so(
        "entry_board",
        "board id to mark isFlowHome (Sketch prototype start); default = first root board",
      ),
    ],
  )
  add(
    "patch_sketch",
    "Patch the ORIGINAL .sketch archive with the current Project: mapped layers are rewritten (frame/style/text/visibility/rotation/flip/dash/context blendMode; fills[] merge with the original by index — disabled layers stay put, extra enabled layers are removed with sketch_patch_fill_removed, unknown fill keys are preserved), mapped-but-missing layers are removed, new Project nodes are appended, and unknown JSON fields (userInfo/plugin data/future fields) are preserved. Vector provenance is honored: layers match back by raw sketch_oid first (duplicate oids keep the deterministic base/base_1 allocation order; nodes without provenance fall back to the legacy sk_<oid> match), and materialized new layers claim oIDs from a ledger seeded with the original archive do_objectIDs so no duplicate do_objectID is created. Vector paths are written back per subpath from the resolved path (authored path scaled by path_frame_w/h): single shapePath or shapeGroup children keep original points unless the resolved path actually changed; point cornerRadius is preserved by index when the point count is stable, otherwise written 0 with sketch_patch_point_radius_lost; an unknown baseline reports sketch_patch_baseline_unknown and leaves points untouched. shapeGroup radius writes the unique rectangle child (never the group) and reports sketch_patch_radius_unsupported for multi-child/non-implicit cases. Expanded symbolInstance layers whose rendered children were edited (signature changed, including layout/flow) detach to a plain group (symbolID/overrideValues dropped, sketch_symbol_detached reported); unedited expanded instances and unresolved instances keep their original symbolInstance. Boards pair in import order. Returns base64 in b64 plus boards/updated/added/removed counts, entry_board and warnings/lossy. Use the original bytes returned by import_sketch.",
    [
      s(
        "data_b64", "base64 of the ORIGINAL .sketch ZIP that was imported (patch base)",
      ),
      so(
        "entry_board",
        "board id to write as isFlowHome (others cleared); default = preserve original flags",
      ),
    ],
  )
  add(
    "spec_extract",
    "Extract a design spec from a DESIGN DOCUMENT (markdown: palette/typography/radius/motion/touch sections) WITHOUT generating — deterministic keyword+number scan; missing key items are listed in gaps (the engine never guesses). Use it to validate or dry-run a document before generate_from_doc, or to produce a spec the agent can persist and pass to generate. Same output shape as the CLI spec-extract command: {ok, spec, extracted[], gaps[]}.",
    [
      s(
        "doc", "design document markdown text (sections: 配色/字号/圆角/间距/动效/交互 or English equivalents)",
      ),
    ],
  )
  add(
    "design_compliance",
    "Compliance check: six machine checks — color (fills/text trace to the spec palette/roles), type (font sizes on the spec scale), radius (corners on spec tiers), motion (engine motion tokens equal spec.motion), device (touch/pointer target, text floor, safe area, 2in1 panes by device class), layout (recursive audit hard issues + same-device-class artboard-size consistency). Use after any generation/edit to prove the UI obeys the spec and is layout-sane.",
    [s("artboard", "artboard id")],
  )
  add(
    "batch_apply",
    "Generative execution tier 2: apply multiple session ops in ONE call (newline-separated ops, base64 of the block). Executes in order, aborts at the first error and returns its index. Prefer over N single calls for deterministic refinements.",
    [
      s(
        "operations_b64", "base64 of newline-separated ops (e.g. update home title text=... lines), max 64",
      ),
    ],
  )
  // ---- 交互 / 状态 ----
  add(
    "interact",
    "Attach an interaction to a node (writes ⚡trigger→action marker).",
    [
      s("artboard", "artboard id"),
      s("node_id", "node id"),
      s(
        "trigger", "tap|long_press|swipe_left|swipe_right|swipe_up|swipe_down|scroll_end|keyboard_enter|focus|blur",
      ),
      s(
        "action_spec", "back|haptic|navigate_to:<board>|show_toast:\"msg\"|play_sound:<name>|toggle_state:<node>|set_state:<node>:<state>|set_text:<node>:\"txt\"|submit_form:<field>,<field>",
      ),
    ],
  )
  add("uninteract", "Detach all interactions from a node.", [
    s("artboard", "artboard id"),
    s("node_id", "node id"),
  ])
  add(
    "interactions",
    "List interactions of an artboard (v2: node/trigger/action{kind,params}/source/supported; builtin back nodes included).",
    [s("artboard", "artboard id")],
  )
  add(
    "define_state",
    "Define a component state variant (patch applied at render). Numeric args radius/font_size are strict whole-token decimals (invalid_number:<key>).",
    [
      s("artboard", "artboard id"),
      s("node_id", "node id"),
      s("state_name", "state name, e.g. pressed/disabled"),
      so("args", "k=v keys: fill text_color stroke text radius font_size"),
    ],
  )
  add(
    "set_state",
    "Set the current state of a node ([cur:<name>] marker persists it).",
    [
      s("node_id", "node id"),
      s("state_name", "state name from define_state"),
      so("artboard", "artboard id; required when node ids repeat across boards"),
      so("toggle", "\"true\" to toggle between default and the state"),
    ],
  )
  add("list_states", "List component states defined on an artboard.", [
    s("artboard", "artboard id"),
  ])
  // ---- 源码 / 导出 ----
  add("read_mbt", "Return canonical .mbt.md source from a base64 document.", [
    s("source_b64", "base64(utf8) .mbt.md source"),
  ])
  add(
    "render_mbt",
    "Validate + render canonical .mbt.md (full artboards JSON). Invalid or degenerate style.path falls back to the node rectangle in SVG/HTML/React (render_svg returns String, no diagnostics channel); diagnostics are reported separately by vector_issues, and lenient document debts by Document::path_debts (path_debt array and path_debt_count in commit_and_render envelopes). Strict JSON load (from_json_strict) rejects invalid or non-Rect path; lenient from_json keeps the authored string and records path_error (Rect only). Display list hosts needing degradation boundaries use render_plan_report() -> RenderPlanReport{plan,unsupported,protocol} (protocol render_plan_report:v1, entries render_plan_unsupported:<node_id> for path nodes, empty list []); RenderPlan/RenderCommand are unchanged (no CmdPath) and path nodes emit a square bbox CmdRect (radius=0.0, corner_radius not applied); PNG/terminal path fallback uses the same square bbox with no corner_radius and no fake border when stroke=none (non-path nodes keep radius/default stroke), and vec_path_drawable is the shared drawable predicate.",
    [s("source_b64", "base64(utf8) .mbt.md source")],
  )
  add(
    "export_html",
    "Export the whole project as a self-contained interactive HTML prototype (node-level flows, state CSS, nav stack, toast).",
    [],
  )
  add("export_svg", "Export one artboard as SVG (themed surface/outline).", [
    s("artboard", "artboard id"),
  ])
  add("ddp_view", "Report DDP codec status (read-only view).", [])
  add(
    "list_ops",
    "Machine-readable CLI op surface: all \{op_entries().length()} mutating ops with usage/category/gates/description (source of the moonviz-ops.json dictionary).",
    [],
  )
  add(
    "history",
    "Design version control on the current artboard: time-travel, branch-less commit log, semantic diff. command: init|commit|log|undo|redo|checkout|diff; args: artboard, message, rev, from, to",
    [
      arg(
        "command",
        "string",
        "init|commit|log|undo|redo|checkout|diff",
        required=true,
      ),
      arg("artboard", "string", "artboard id (init/commit)", required=false),
      arg("message", "string", "commit message", required=false),
      arg("rev", "string", "target revision (checkout)", required=false),
      arg("from", "string", "diff from revision", required=false),
      arg("to", "string", "diff to revision", required=false),
    ],
  )
  add(
    "protest",
    "Run a prototype test script against an artboard (assertion-based: navigation/inputs/render/violations). script: tap:x:y>board; back>board; swipe:left>board; set:node:value; noviol; render",
    [
      arg("artboard", "string", "artboard id", required=true),
      arg("script", "string", "semicolon-separated assertions", required=true),
    ],
  )
  add(
    "animation_presets",
    "List the 6 builtin animation presets (press/fade_in/slide_in_right/modal_present/shake/pop).",
    [],
  )
  add(
    "animation_css",
    "Generate CSS @keyframes + animation for a node with a preset. args: node_id, preset. The emitted rule targets the SVG DOM id `#n_<node_id>` (matches render_svg's `<g id=\"n_...\">`).",
    [
      arg("node_id", "string", "target node id", required=true),
      arg(
        "preset",
        "string",
        "press|fade_in|slide_in_right|modal_present|shake|pop",
        required=true,
      ),
    ],
  )
  add(
    "collab_merge",
    "Multi-agent three-way merge: submit N agents' op sequences, get conflicts + auto-resolution. spec: <base_rev> <agent>=<op>[+op...] ... (op grammar: insert/delete/move/fill/radius/font/text/pos/size/gap)",
    [
      arg(
        "spec",
        "string",
        "<base_rev> <agent>=<op>[+op...] ...",
        required=true,
      ),
    ],
  )
  add(
    "variants",
    "Variant exploration: fork <base> <name>[,<name>...] duplicates an artboard (deep tree copy + state rebuild, atomic precheck); score ranks all artboards by predicate violations / lint / alignment hints / node count; merge <source> <target> replaces target with a deep copy of source (same_artboard rejected). Errors: unknown_artboard, variant_exists:<name>, variant_duplicate:<name>, variant_names_empty, same_artboard:<id>, variant_usage.",
    [
      arg(
        "command",
        "string",
        "variant exploration spec: fork <base> <name>[,<name>...] | score | merge <source> <target>",
        required=true,
      ),
    ],
  )
  tools
}

///|
/// MCP tools/list 兼容的工具字典：
/// [{"name","description","inputSchema":{"type":"object","properties":{...},"required":[...]}}]
///
/// CLI `list-tools`、落地项目（Studio/playground）的 moonviz-tools.json
/// 均以本函数输出为准。
pub fn list_tools_json() -> String {
  let tools = list_tools()
  let parts : Array[String] = []
  for t in tools.iter() {
    let props : Array[String] = []
    let required : Array[String] = []
    for a in t.args.iter() {
      props.push(
        "\"\{a.name}\":{\"type\":\"\{a.type_}\",\"description\":\"\{json_escape(a.desc)}\"}",
      )
      if a.required {
        required.push("\"\{a.name}\"")
      }
    }
    let props_j = props.join(",")
    let required_j = required.join(",")
    parts.push(
      "{\"name\":\"\{t.name}\",\"description\":\"\{json_escape(t.description)}\",\"inputSchema\":{\"type\":\"object\",\"properties\":{\{props_j}},\"required\":[\{required_j}]}}",
    )
  }
  let joined = parts.join(",")
  "[\{joined}]"
}

// ---------------------------------------------------------------------------
// CLI op 面字典（list-ops）
// ---------------------------------------------------------------------------

///|
/// 单条 mutating op：名称 / 用法（与 ops.mbt 分发器的
/// `mbt_operation_usage:` 逐字一致）/ 分类 / 说明。
pub(all) struct OpEntry {
  op : String
  usage : String
  category : String
  description : String
}

///|
/// CLI op 面注册表：Agent 与 Human 双路线共享的全部 mutating 操作。
///
/// ⚠️ 与 core/ops.mbt 的 apply_operation 分发器一一对应——新增 op 时
/// 三处同步：分发器分支、本注册表、SKILL.md 语法块。drift-guard 测试
/// （ops_registry_wbtest.mbt）会对每条注册 op 实际打一遍分发器，usage
/// 不一致或漏注册都会红。
pub fn op_entries() -> Array[OpEntry] {
  let ops : Array[OpEntry] = []
  let add = fn(
    op : String,
    usage : String,
    category : String,
    description : String,
  ) {
    ops.push({ op, usage, category, description, })
  }
  // ---- 结构 ----
  add(
    "create", "create <name> [width] [height]", "structural", "Create a blank artboard.",
  )
  add(
    "template", "template <template> <name> [width] [height]", "structural", "Instantiate a page template as a new artboard (id = template_id).",
  )
  add(
    "place", "place <artboard> <component> <id> [variant|-] [x] [y] [w] [h] [k=v ...]",
    "structural", "Place a component instance at final size (gate evaluates final bbox; user-component params as trailing k=v). Transactional: validate_edit_kvs validates all k=v (including path) on the staged node before a single insert_node commit; failure leaves the document unchanged and inserts nothing. path k=v follows update_node rules (kind=Rect; path_invalid/path_numeric_range/path_degenerate/path_requires_rect/path_size_unsupported:hug/invalid_number for zero path-node w/h; unknown k=v -> place_unknown_key:<key>); a successful path write records path_frame_w/h. Position args x/y/w/h are strict decimals (place_invalid_arg:<token>); k=v w/h zero on a path node returns invalid_number:w|h.",
  )
  add(
    "duplicate", "duplicate <artboard> <new_name>", "structural", "Duplicate an artboard.",
  )
  add(
    "delete-artboard", "delete-artboard <artboard>", "structural", "Delete an artboard and its flows.",
  )
  add(
    "update", "update <artboard> <node> k=v", "structural", "Edit node properties via k=v pairs (w h text fill text_color stroke radius opacity font_size ...). fill is a canonical paint-list (linear:/radial:/image:/multi separated by ';'; *alpha, ~blend, !disabled); invalid paint returns paint_invalid. Image src lives in text=<url>. path is SVG path data M/L/H/V/C/S/Q/T/A/Z in node-local pixels, kind=Rect only; empty/none clears and resets path_frame_w/h/path_error; a path write records path_frame_w/h = final Fixed size; later w/h changes never rewrite authored style.path (read/render use resolved path; scale overflow -> path_numeric_range:0); path nodes reject zero Fixed w/h. Numeric keys are strict whole-token decimals. Strict errors path_invalid:<offset>, path_numeric_range:<offset>, path_degenerate:<reason>, path_requires_rect:<kind>, path_size_unsupported:hug, invalid_number:<field>, and a failed batch leaves the document unchanged.",
  )
  add(
    "move", "move <artboard> <node> <x> <y>", "structural", "Move a node to absolute x/y.",
  )
  add(
    "copy", "copy <artboard> <node> <new_id> [dx] [dy]", "structural", "Copy a node to a new id with optional offset.",
  )
  add("delete", "delete <artboard> <node>", "structural", "Delete a node.")
  add(
    "reorder", "reorder <artboard> <node> front|back|up|down", "structural", "Change z-order of a node.",
  )
  add(
    "flip", "flip <artboard> <node> h|v|both|none", "structural", "Flip a node horizontally/vertically.",
  )
  add(
    "group", "group <artboard> <group_id> <n1> <n2> [n3 ...]", "structural", "Group nodes into a frame/group.",
  )
  add(
    "ungroup", "ungroup <artboard> <group_id>", "structural", "Dissolve a group; children return to the parent.",
  )
  add(
    "align", "align <artboard> <mode> <n1> <n2> [n3 ...]", "structural", "Align >=2 nodes (left/right/top/bottom/hcenter/vcenter).",
  )
  add(
    "resize-canvas", "resize-canvas <artboard> <width> <height>", "structural", "Resize an artboard canvas. width/height must be strict finite decimals >0 and <=1e6 (invalid_number:<field>); the whole resize is atomic: invalid_resize_size:<w>x<h> or invalid_resize_size:<node_id> leaves the original document unchanged. Authored style.path/path_frame are never rewritten; path scaling overflow fails the whole resize, valid paths resolve to the new solved size at read time.",
  )
  add(
    "responsive", "responsive <artboard>", "structural", "Generate responsive variants (_tablet/_desktop) of an artboard.",
  )
  add(
    "restyle", "restyle <artboard> <component_id> k=v [k=v ...]", "structural", "Restyle a component definition (affects its instances).",
  )
  // ---- 交互 ----
  add(
    "interact", "interact <artboard> <node> <trigger> <action_spec>", "interaction",
    "Attach an interaction (writes the ⚡trigger→action name marker).",
  )
  add(
    "uninteract", "uninteract <artboard> <node>", "interaction", "Detach all interactions from a node.",
  )
  // ---- 组件状态 ----
  add(
    "state", "state <artboard> <node> <state_name> k=v [k=v ...]", "state", "Define a state patch (fill/text_color/stroke/text/radius/font_size). radius/font_size are strict whole-token decimals (invalid_number:<field>); non-numeric keys are unaffected. State fill/text_color only accepts none or one solid (#hex/token); multi/gradient/image returns state_paint_unsupported (base multi-paint returns state_paint_multi_unsupported).",
  )
  add(
    "set-state", "set-state <node> <state_name> [toggle] [artboard]", "state", "Set the current state; [cur:<name>] marker persists it in the document.",
  )
  // ---- 导航 / 主题 / 令牌 / 债 ----
  add(
    "flow", "flow <from> <to> <trigger|node> [transition]", "navigation", "Add a navigation edge: bare node id = tap:<node>; also accepts swipe_left/swipe_right/swipe_up/swipe_down, long_press[:sec], focus[:node], blur[:node], scroll_end, keyboard_enter. Optional transition: push (default)/pop/modal_present/modal_dismiss/sheet_present/fade/none.",
  )
  add(
    "unflow", "unflow <from> <to> <trigger|node>", "navigation", "Remove a single navigation edge (same trigger grammar as flow).",
  )
  add(
    "theme", "theme <name>", "theme", "Switch global theme: role-recolors matching literals (reversible) and persists via frontmatter `theme:`.",
  )
  add(
    "token", "token <name> <value>", "tokens", "Override a COLOR design token: recolors old-value literals, persists via frontmatter `tokens:`; setting the default value back reverts.",
  )
  add(
    "autofill", "autofill <artboard>", "debt", "Materialize the infer_missing report as real nodes (per page-type recipes), then auto_fix settles overlaps/overflows. Idempotent: filled text satisfies the detector. NOTE (issue #25): mock data gaps (\"mock_missing\":[node ids]) are only DETECTED by the engine — empty list/table/card shells and placeholder texts (TBD/TODO/Lorem/xxx/Item 1/项目一). The engine never fabricates sample content: you must fill domain-semantic entries yourself (update/place), ≥2 per container.",
  )
  add(
    "fix", "fix <artboard>", "debt", "Debt-repayment auto-fix: commits only when total violations strictly decrease; the remainder is accepted as visual debt (HumanGate fallback).",
  )
  ops
}

///|
/// CLI op 面字典（list-ops / list_ops 输出）：
/// [{"op","usage","category","description","gates":{"agent":true,"human":true}}]
///
/// 全部 mutating op 在双路线共享（条数随注册表演进，由
/// core/ops_registry_wbtest 锚定，不写死数字；差别在提交门禁的校验强度：
/// AgentGate 硬拦结构违规，HumanGate 放行视觉债）；fix 的还债特例写进
/// description。
pub fn list_ops_json() -> String {
  let gates = "{\"agent\":true,\"human\":true}"
  let parts : Array[String] = []
  for e in op_entries().iter() {
    parts.push(
      "{\"op\":\"\{e.op}\",\"usage\":\"\{json_escape(e.usage)}\",\"category\":\"\{e.category}\",\"description\":\"\{json_escape(e.description)}\",\"gates\":\{gates}}",
    )
  }
  let joined = parts.join(",")
  "[\{joined}]"
}
