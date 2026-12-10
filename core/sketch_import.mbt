/// Sketch 导入（docs/14）：page/artboard/group/text/rect/image/flow → Project。
/// Sketch 是适配器，不是第二事实源；导入结果仍是 .mbt.md 可承载的 Project。

///|
pub(all) struct SketchImportResult {
  project : Project
  boards : Int
  nodes : Int
  texts : Int
  images : Int
  warnings : Array[String]
  lossy : Array[String]
  device_classes : Array[String]
  /// 识别出的 design spec 草案（"source":"sketch"）；缺项进 spec_gaps
  design_spec : String
  spec_gaps : Array[String]
  /// 组件/交互识别（只报告：components/unmatched/interaction_gaps）
  recognized : String
  /// 入口板：原稿 isFlowHome 标记的板；无标记时回退第一块（= runtime 默认）
  entry_board : String
  /// 入口来源："isFlowHome" | "default"
  entry_source : String
}

///|
struct SkBoardInput {
  page_name : String
  board_name : String
  layer : @json.Json
  object_id : String
  bid : String
  width : Double
  height : Double
}

///|
fn sk_device_class_for(width : Double, height : Double) -> String {
  if width <= 500.0 && height <= 600.0 {
    "wear"
  } else if width < 600.0 {
    "mobile"
  } else if width < 1200.0 {
    "wide"
  } else {
    "pc"
  }
}

///|
fn sk_push_unique(arr : Array[String], v : String) -> Unit {
  for x in arr.iter() {
    if x == v {
      return
    }
  }
  arr.push(v)
}

///|
fn sk_page_files(archive : SketchArchive, warnings : Array[String]) -> Array[String] {
  let out : Array[String] = []
  match archive.json("document.json") {
    Err(e) => {
      warnings.push(e)
      []
    }
    Ok(doc) => {
      for r in sk_jarr(doc, "pages").iter() {
        let ref = sk_jstr(r, "_ref")
        if ref != "" {
          let file = if ref.has_suffix(".json") {
            ref
          } else {
            ref + ".json"
          }
          if archive.has(file) {
            out.push(file)
          } else {
            warnings.push("sketch_page_missing: " + file)
          }
        }
      }
      if out.length() == 0 {
        // document.pages 缺失/无效：回退扫描 pages/*.json
        for name in archive.names.iter() {
          if name.starts_with("pages/") && name.has_suffix(".json") {
            out.push(name)
          }
        }
      }
      out
    }
  }
}

///|
fn sk_layer_is_artboard(layer : @json.Json) -> Bool {
  sk_jclass(layer) == "artboard"
}

///|
fn sk_import_node_id(doc : Document, name : String) -> String {
  let base = if name == "" { "n" } else { sanitize_id(name) }
  let mut id = base
  let mut i = 1
  while doc.nodes.contains(id) {
    id = base + "_" + i.to_string()
    i = i + 1
  }
  id
}

///|
/// 填充降级上报（docs/14 §7.2.6）：渐变/图案/多填充都进 lossy，
/// 不只取首色静默降级。
fn sk_note_fill_lossy(
  layer : @json.Json,
  name : String,
  lossy : Array[String],
) -> Unit {
  let style = match sk_jobj(layer, "style") {
    Some(s) => s
    None => return
  }
  let mut enabled = 0
  let mut gradient = false
  let mut pattern = false
  for fill in sk_jarr(style, "fills").iter() {
    if !sk_jbool(fill, "isEnabled", fallback=true) {
      continue
    }
    enabled = enabled + 1
    let ft = sk_jnum(fill, "fillType", fallback=0.0)
    if ft == 1.0 {
      gradient = true
    } else if ft == 4.0 {
      pattern = true
    }
  }
  if gradient {
    lossy.push("sketch_gradient: " + name)
  }
  if pattern {
    lossy.push("sketch_pattern_fill: " + name)
  }
  if enabled > 1 {
    lossy.push("sketch_multi_fill: " + name)
  }
}

///|
/// 未映射样式只报“原稿存在该字段”，不做语义猜测：
/// 阴影 / blendMode / 虚线。line-height/kerning/textBehaviour 另见 docs/14。
fn sk_note_style_lossy(
  layer : @json.Json,
  name : String,
  lossy : Array[String],
) -> Unit {
  let style = match sk_jobj(layer, "style") {
    Some(s) => s
    None => return
  }
  for shadow in sk_jarr(style, "shadows").iter() {
    if sk_jbool(shadow, "isEnabled", fallback=true) {
      lossy.push("sketch_shadow_not_imported: " + name)
      break
    }
  }
  match sk_jobj(style, "contextSettings") {
    Some(ctx) =>
      if sk_jnum(ctx, "blendMode", fallback=0.0) != 0.0 {
        lossy.push("sketch_blend_not_imported: " + name)
      }
    None => ()
  }
  for border in sk_jarr(style, "borders").iter() {
    if sk_jbool(border, "isEnabled", fallback=true) &&
      sk_jarr(border, "dashPattern").length() > 0 {
      lossy.push("sketch_dash_not_imported: " + name)
      break
    }
  }
}

///|
/// 群组布局的静态投影：Frame + StackLayout，以及每个直接子层的位置规格。
/// Sketch 的 Inferred（Smart Layout）/ Flex 布局都只表达静态排列，
/// 子层 frame 已经在文件里；这里把它们投影成可求解的栈，几何必须逐像素保持。
priv struct SkStackProjection {
  layout : StackLayout
  x_specs : Array[PosSpec]
  y_specs : Array[PosSpec]
}

///|
/// 浮点近似（Sketch 的 frame 允许 0.5px 级舍入）。
fn sk_near(a : Double, b : Double, eps~ : Double = 0.01) -> Bool {
  let d = if a > b { a - b } else { b - a }
  d <= eps
}

///|
/// 把 `groupLayout` 投影为栈布局。失败返回 lossy 原因，调用方回退 Group。
///
/// - Inferred / Smart Layout（`MSImmutableInferredGroupLayout`）：只有
///   `axis` + `layoutAnchor`，间距由子层 frame 推断；要求沿轴严格等距。
/// - Flex Layout（`MSImmutableFlexGroupLayout`）：分组自带 padding/gap 字段，
///   但这里仍从子层 frame 反推（静态几何优先）；换行（wrapping）无法用
///   单轴栈表达，直接回退。
/// - Freeform / 缺省：不是布局，静默返回 `freeform`。
fn sk_stack_projection(
  layer : @json.Json,
  layers : Array[@json.Json],
  gw : Double,
  gh : Double,
) -> Result[SkStackProjection, String] {
  let gl = match sk_jobj(layer, "groupLayout") {
    Some(g) => g
    None => return Err("freeform")
  }
  let cls = sk_jclass(gl)
  let horizontal = if cls == "MSImmutableInferredGroupLayout" {
    let axis = sk_jnum(gl, "axis", fallback=0.0)
    if axis == 0.0 {
      true
    } else if axis == 1.0 {
      false
    } else {
      return Err("axis")
    }
  } else if cls == "MSImmutableFlexGroupLayout" {
    if sk_jbool(gl, "wrappingEnabled", fallback=false) {
      return Err("wrapping")
    }
    let axis = sk_jnum(gl, "flexDirection", fallback=0.0)
    if axis == 0.0 {
      true
    } else if axis == 1.0 {
      false
    } else {
      return Err("axis")
    }
  } else if cls == "MSImmutableFreeformGroupLayout" {
    return Err("freeform")
  } else {
    return Err("class")
  }
  let n = layers.length()
  if n == 0 {
    return Err("no_children")
  }
  if gw <= 0.0 || gh <= 0.0 {
    return Err("invalid_size")
  }
  let xs : Array[Double] = []
  let ys : Array[Double] = []
  let ws : Array[Double] = []
  let hs : Array[Double] = []
  for child in layers.iter() {
    let (x, y, w, h) = sk_frame(child)
    if w <= 0.0 || h <= 0.0 {
      return Err("invalid_size")
    }
    xs.push(x)
    ys.push(y)
    ws.push(w)
    hs.push(h)
  }
  let main_pos = if horizontal { xs } else { ys }
  let main_size = if horizontal { ws } else { hs }
  let cross_pos = if horizontal { ys } else { xs }
  let cross_size = if horizontal { hs } else { ws }
  let group_main = if horizontal { gw } else { gh }
  let group_cross = if horizontal { gh } else { gw }
  if main_pos[0] < -0.01 {
    return Err("out_of_bounds")
  }
  let mut gap = 0.0
  let mut i = 1
  while i < n {
    let g = main_pos[i] - (main_pos[i - 1] + main_size[i - 1])
    if g < -0.01 {
      return Err("overlap")
    }
    if i == 1 {
      gap = g
    } else if !sk_near(g, gap) {
      return Err("non_uniform_gap")
    }
    i = i + 1
  }
  let last_end = main_pos[n - 1] + main_size[n - 1]
  if last_end > group_main + 0.01 {
    return Err("out_of_bounds")
  }
  let mut cross_min = cross_pos[0]
  let mut cross_max = cross_pos[0] + cross_size[0]
  let mut j = 1
  while j < n {
    let start = cross_pos[j]
    let end = start + cross_size[j]
    if start < cross_min {
      cross_min = start
    }
    if end > cross_max {
      cross_max = end
    }
    j = j + 1
  }
  if cross_min < -0.01 || cross_max > group_cross + 0.01 {
    return Err("out_of_bounds")
  }
  let pad_start = if main_pos[0] < 0.0 { 0.0 } else { main_pos[0] }
  let pad_end = if group_main - last_end < 0.0 {
    0.0
  } else {
    group_main - last_end
  }
  let cross_pad_start = if cross_min < 0.0 { 0.0 } else { cross_min }
  let cross_pad_end = if group_cross - cross_max < 0.0 {
    0.0
  } else {
    group_cross - cross_max
  }
  let padding = if horizontal {
    {
      top: cross_pad_start,
      right: pad_end,
      bottom: cross_pad_end,
      left: pad_start,
    }
  } else {
    {
      top: pad_start,
      right: cross_pad_end,
      bottom: pad_end,
      left: cross_pad_start,
    }
  }
  let x_specs : Array[PosSpec] = []
  let y_specs : Array[PosSpec] = []
  for k in 0..<n {
    let cross = cross_pos[k] - cross_pad_start
    if horizontal {
      x_specs.push(AlignStart(0.0))
      y_specs.push(Fixed(cross))
    } else {
      x_specs.push(Fixed(cross))
      y_specs.push(AlignStart(0.0))
    }
  }
  Ok({
    layout: {
      dir: if horizontal { Horizontal } else { Vertical },
      gap,
      justify: Start,
      padding,
    },
    x_specs,
    y_specs,
  })
}

///|
fn sk_import_layer(
  archive : SketchArchive,
  doc : Document,
  layer : @json.Json,
  parent : String,
  path : String,
  board_id : String,
  object_map : Map[String, String],
  flows : Array[(String, String, String)],
  warnings : Array[String],
  lossy : Array[String],
  counters : Array[Int],
  x_override~ : PosSpec? = None,
  y_override~ : PosSpec? = None,
) -> String? {
  let cls = sk_jclass(layer)
  let (x, y, w, h) = sk_frame(layer)
  let name = sk_layer_name(layer, cls)
  // 节点 id 锚定 do_objectID：补丁回写按 `sanitize_id("sk_" + objectID)` 反查；
  // 无 objectID 的生成节点退回序号（补丁按缺失处理）。
  let object_id = sk_jstr(layer, "do_objectID")
  let seed = if object_id == "" {
    // 无 objectID：用结构路径锚定（board/层序），补丁可按同一路径原地回写
    "sk_path_" + path
  } else {
    "sk_" + object_id
  }
  let nid = sk_import_node_id(doc, seed)
  sk_note_fill_lossy(layer, name, lossy)
  sk_note_style_lossy(layer, name, lossy)
  // 布局约束不进 Project：非默认 resizingConstraint（63）与锁定比例上报。
  if sk_jnum(layer, "resizingConstraint", fallback=63.0) != 63.0 {
    lossy.push("sketch_constraint_lost: " + name)
  }
  match sk_jobj(layer, "frame") {
    Some(f) =>
      if sk_jbool(f, "constrainProportions", fallback=false) {
        lossy.push("sketch_constraint_lost: " + name + " (proportions)")
      }
    None => ()
  }
  let mut kind = match cls {
    "text" => Text
    "bitmap" => Image
    "rectangle" | "oval" | "shapeGroup" | "shapePath" | "line" | "triangle" |
    "polygon" | "star" => Rect
    _ => Group
  }
  // 只有本应成为 Group 的容器才尝试栈投影；shapeGroup 等已是 Rect 降级。
  let mut projection : SkStackProjection? = None
  let is_group = match kind {
    Group => true
    _ => false
  }
  if is_group {
    match sk_jobj(layer, "groupLayout") {
      Some(g) => {
        let gl_class = sk_jclass(g)
        if gl_class == "" {
          lossy.push("sketch_smart_layout_flattened: " + name + " (class)")
        } else {
          let is_flex = gl_class == "MSImmutableFlexGroupLayout"
          let static_key = if is_flex {
            "sketch_flex_layout_static: "
          } else {
            "sketch_smart_layout_static: "
          }
          let flat_key = if is_flex {
            "sketch_flex_layout_flattened: "
          } else {
            "sketch_smart_layout_flattened: "
          }
          match sk_stack_projection(layer, sk_jarr(layer, "layers"), w, h) {
            Ok(p) => {
              projection = Some(p)
              kind = Frame
              lossy.push(static_key + name)
            }
            Err(reason) =>
              if reason != "freeform" {
                lossy.push(flat_key + name + " (" + reason + ")")
              }
          }
        }
      }
      None => ()
    }
  }
  let mut style = sk_layer_style(layer)
  let mut text = ""
  if cls == "text" {
    match sk_jobj(layer, "attributedString") {
      Some(a) =>
        if sk_jarr(a, "attributes").length() > 1 {
          lossy.push("sketch_text_runs: " + name)
        }
      None => ()
    }
    text = sk_text_string(layer)
    let fs = sk_text_font_size(layer)
    let text_alpha = sk_text_color_alpha(layer)
    let opacity = if style.opacity * text_alpha > 1.0 {
      1.0
    } else {
      style.opacity * text_alpha
    }
    style = {
      ..style,
      font_size: fs,
      text_color: sk_text_color(layer),
      text_align: sk_text_align(layer, name=name, lossy=lossy),
      font_weight: sk_text_weight(layer),
      opacity,
    }
    counters[1] = counters[1] + 1
  } else if cls == "oval" {
    let r = if w < h { w / 2.0 } else { h / 2.0 }
    style = { ..style, corner_radius: r, }
  } else if cls == "rectangle" || cls == "shapeGroup" {
    let radius = sk_jnum(layer, "fixedRadius", fallback=0.0)
    if radius > 0.0 {
      style = { ..style, corner_radius: radius, }
    }
    if cls == "shapeGroup" && sk_jarr(layer, "layers").length() > 0 {
      lossy.push("sketch_shape_unsupported: " + name)
    }
  } else if cls == "bitmap" {
    let ref = match sk_jobj(layer, "image") {
      Some(img) => sk_jstr(img, "_ref")
      None => ""
    }
    if ref != "" {
      match archive.bytes(ref) {
        Some(bytes) => {
          let ext = if ref.has_suffix(".png") {
            "png"
          } else if ref.has_suffix(".jpg") || ref.has_suffix(".jpeg") {
            "jpeg"
          } else if ref.has_suffix(".webp") {
            "webp"
          } else if ref.has_suffix(".svg") {
            "svg+xml"
          } else {
            "png"
          }
          text = "data:image/" +
            ext +
            ";base64," +
            @base64.encode(bytes.exact_view())
          counters[2] = counters[2] + 1
        }
        None => warnings.push("sketch_image_missing: " + ref)
      }
    } else {
      warnings.push("sketch_image_ref_missing: " + name)
    }
  } else if cls == "symbolInstance" || cls == "symbolMaster" {
    lossy.push("sketch_symbol_flattened: " + name)
  } else if cls != "group" && cls != "artboard" && cls != "page" {
    lossy.push("sketch_unknown_layer: " + cls + " " + name)
  }
  let node = {
    ..Node::make(nid, kind),
    name,
    width: Fixed(if w > 0.0 { w } else { 100.0 }),
    height: Fixed(if h > 0.0 { h } else { 100.0 }),
    x: x_override.unwrap_or(Fixed(x)),
    y: y_override.unwrap_or(Fixed(y)),
    layout: match projection {
      Some(p) => Some(p.layout)
      None => None
    },
    style,
    text,
  }
  if !doc.insert_node(node, parent) {
    warnings.push("sketch_node_insert_failed: " + name)
    return None
  }
  counters[0] = counters[0] + 1
  // flow：源节点的 tap 去向
  match sk_jobj(layer, "flow") {
    Some(flow) => {
      let dest = sk_jstr(flow, "destinationArtboardID")
      if dest != "" {
        match object_map.get(dest) {
          Some(to) => flows.push((board_id, to, nid))
          None => warnings.push("sketch_flow_dest_unknown: " + dest)
        }
      }
    }
    None => ()
  }
  // 递归子层：Group/未知容器保留层级；Rect/Bitmap/Text 不吸收子层
  // （shapeGroup 的自由路径按外接框降级，已在上面记 lossy）。
  let recurse = match kind {
    Group | Frame => true
    _ => false
  }
  if recurse {
    let mut idx = 0
    for child in sk_jarr(layer, "layers").iter() {
      let xo : PosSpec? = match projection {
        Some(p) => Some(p.x_specs[idx])
        None => None
      }
      let yo : PosSpec? = match projection {
        Some(p) => Some(p.y_specs[idx])
        None => None
      }
      let _ = sk_import_layer(
        archive,
        doc,
        child,
        nid,
        path + "/" + idx.to_string(),
        board_id,
        object_map,
        flows,
        warnings,
        lossy,
        counters,
        x_override=xo,
        y_override=yo,
      )
      idx = idx + 1
    }
  }
  Some(nid)
}

///|
/// 打开 .sketch 字节并导入为 Project。
pub fn sketch_import(data : Bytes) -> Result[SketchImportResult, String] {
  let archive = match SketchArchive::open(data) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let warnings : Array[String] = []
  let lossy : Array[String] = []
  for name in archive.names.iter() {
    if name.has_prefix("fonts/") {
      lossy.push("sketch_font_embedded: " + name)
      break
    }
  }
  let device_classes : Array[String] = []
  if archive.format_version > 123 {
    warnings.push(
      "sketch_format_newer: " +
      archive.format_version.to_string() +
      "（只读尽力解析）",
    )
  } else if archive.format_version == 0 {
    warnings.push("sketch_format_missing: meta.version 缺失")
  }
  let page_files = sk_page_files(archive, warnings)
  if page_files.length() == 0 {
    return Err("sketch_no_pages")
  }
  let project = Project::new()
  let boards : Array[SkBoardInput] = []
  let object_map : Map[String, String] = Map([])
  let mut board_index = 0
  // 入口板：Sketch 用 artboard.isFlowHome 指定原型起点；多个标记只取首个并告警
  let mut entry_board = ""
  let mut entry_source = "default"
  let mut entry_conflict = false
  // 第一遍：建板 + objectID → board id
  for file in page_files.iter() {
    let page = match archive.json(file) {
      Ok(j) => j
      Err(e) => {
        warnings.push(e)
        continue
      }
    }
    let page_name = sk_jstr(page, "name", fallback="Page")
    let layers = sk_jarr(page, "layers")
    let mut found = false
    for layer in layers.iter() {
      if !sk_layer_is_artboard(layer) {
        continue
      }
      found = true
      let (_, _, w, h) = sk_frame(layer)
      let bw = if w > 0.0 { w } else { 390.0 }
      let bh = if h > 0.0 { h } else { 844.0 }
      let board_name = sk_layer_name(layer, "Artboard")
      let display = if page_name == "" || page_name == "Page 1" {
        board_name
      } else {
        page_name + " / " + board_name
      }
      let bid = "sk_board_" + board_index.to_string()
      board_index = board_index + 1
      let ab = project.create_artboard(name=bid, width=bw, height=bh)
      match project.artboards.get(ab) {
        Some(meta) => project.artboards.set(ab, { ..meta, name: display })
        None => ()
      }
      let object_id = sk_jstr(layer, "do_objectID")
      if object_id != "" {
        object_map.set(object_id, bid)
      }
      if sk_jbool(layer, "isFlowHome", fallback=false) {
        if entry_board == "" {
          entry_board = bid
          entry_source = "isFlowHome"
        } else {
          entry_conflict = true
        }
      }
      boards.push({
        page_name,
        board_name,
        layer,
        object_id,
        bid,
        width: bw,
        height: bh,
      })
      sk_push_unique(device_classes, sk_device_class_for(bw, bh))
    }
    // 页面没有 artboard：整页作为一块板导入
    if !found && layers.length() > 0 {
      let bid = "sk_board_" + board_index.to_string()
      board_index = board_index + 1
      let _ = project.create_artboard(name=bid, width=390.0, height=844.0)
      boards.push({
        page_name,
        board_name: page_name,
        layer: page,
        object_id: "",
        bid,
        width: 390.0,
        height: 844.0,
      })
      sk_push_unique(device_classes, "mobile")
    }
  }
  if boards.length() == 0 {
    return Err("sketch_no_artboards")
  }
  if entry_conflict {
    warnings.push(
      "sketch_multiple_flow_home: 多个 artboard.isFlowHome，取第一个 " + entry_board,
    )
  }
  if entry_board == "" {
    entry_board = boards[0].bid
    entry_source = "default"
  }
  // 第二遍：导入图层 + flow
  let flows : Array[(String, String, String)] = []
  let counters : Array[Int] = [0, 0, 0] // nodes, texts, images
  for b in boards.iter() {
    let meta = match project.artboards.get(b.bid) {
      Some(m) => m
      None => continue
    }
    let doc = meta.doc
    // 画板背景
    if sk_jbool(b.layer, "hasBackgroundColor", fallback=false) {
      match sk_jobj(b.layer, "backgroundColor") {
        Some(c) => {
          let fill = sk_color_hex(c)
          let _ = doc.update_node(doc.root_id, fn(n) {
            { ..n, style: { ..n.style, fill, } }
          })
        }
        None => ()
      }
    }
    let layers = if sk_layer_is_artboard(b.layer) {
      sk_jarr(b.layer, "layers")
    } else {
      sk_jarr(b.layer, "layers")
    }
    let mut idx = 0
    for layer in layers.iter() {
      let _ = sk_import_layer(
        archive,
        doc,
        layer,
        doc.root_id,
        b.bid + "/" + idx.to_string(),
        b.bid,
        object_map,
        flows,
        warnings,
        lossy,
        counters,
      )
      idx = idx + 1
    }
  }
  for f in flows.iter() {
    let (from, to, node) = f
    project.flows.push({
      from,
      to,
      trigger: "tap:" + node,
      transition: "push",
    })
  }
  // 逐板布局审计：导入稿不阻断，hard 数随结果上报
  let mut layout_hard = 0
  for b in boards.iter() {
    for issue in layout_audit_document(
      b.bid,
      project.artboards.get(b.bid).unwrap().doc,
    ).iter() {
      if issue.severity == "hard" {
        layout_hard = layout_hard + 1
      }
    }
  }
  if layout_hard > 0 {
    warnings.push("sketch_layout_hard: " + layout_hard.to_string())
  }
  let stats : SkSpecStats = {
    fills: Map([]),
    texts: Map([]),
    sizes: Map([]),
    radii: [],
    background: "",
  }
  for b in boards.iter() {
    match project.artboards.get(b.bid) {
      Some(meta) => {
        match meta.doc.nodes.get(meta.doc.root_id) {
          Some(root) =>
            if root.style.fill != "none" && stats.background == "" {
              stats.background = root.style.fill
            }
          None => ()
        }
        sk_collect_spec(meta.doc, stats)
      }
      None => ()
    }
  }
  let (design_spec, spec_gaps) = sk_build_spec(stats)
  // spec 第一权威：识别稿随项目生效（critique/norms/重生成读 project.design_spec）
  project.design_spec = design_spec
  // spec 令牌同步落到 DesignTokens：comply/generate 按同一份配色判定，
  // 不再拿默认主题调色板去判导入稿。
  let _ = project.apply_spec_tokens(design_spec)
  // 入口板随 Project 落库：runtime 默认起点、norms 入口豁免、MBT entry 都读它
  project.entry_board = entry_board
  let recognized = sketch_recognize(project, entry_board=entry_board)
  Ok({
    project,
    boards: boards.length(),
    nodes: counters[0],
    texts: counters[1],
    images: counters[2],
    warnings,
    lossy,
    device_classes,
    design_spec,
    spec_gaps,
    recognized,
    entry_board,
    entry_source,
  })
}

///|
/// 导入结果摘要 JSON（inspect / 信封用）。
pub fn sketch_import_summary_json(result : SketchImportResult) -> String {
  let warnings : Array[String] = []
  for w in result.warnings.iter() {
    warnings.push("\"" + json_escape(w) + "\"")
  }
  let lossy : Array[String] = []
  for l in result.lossy.iter() {
    lossy.push("\"" + json_escape(l) + "\"")
  }
  let devices : Array[String] = []
  for d in result.device_classes.iter() {
    devices.push("\"" + json_escape(d) + "\"")
  }
  let gaps : Array[String] = []
  for g in result.spec_gaps.iter() {
    gaps.push("\"" + json_escape(g) + "\"")
  }
  "{\"ok\":true,\"boards\":" +
  result.boards.to_string() +
  ",\"nodes\":" +
  result.nodes.to_string() +
  ",\"texts\":" +
  result.texts.to_string() +
  ",\"images\":" +
  result.images.to_string() +
  ",\"device_classes\":[" +
  devices.join(",") +
  "],\"warnings\":[" +
  warnings.join(",") +
  "],\"lossy\":[" +
  lossy.join(",") +
  "],\"design_spec\":" +
  result.design_spec +
  ",\"spec_gaps\":[" +
  gaps.join(",") +
  "],\"entry_board\":\"" +
  json_escape(result.entry_board) +
  "\",\"entry_source\":\"" +
  json_escape(result.entry_source) +
  "\",\"recognized\":" +
  result.recognized +
  "}"
}


// ---------------------------------------------------------------------------
// 设计令牌 / spec 识别（docs/14 §7.4.3）
// ---------------------------------------------------------------------------

///|
struct SkSpecStats {
  fills : Map[String, Int]
  texts : Map[String, Int]
  sizes : Map[Double, Int]
  radii : Array[Double]
  mut background : String
}

///|
fn sk_count(m : Map[String, Int], key : String) -> Unit {
  if key == "" || key == "none" {
    return
  }
  let n = match m.get(key) {
    Some(v) => v
    None => 0
  }
  m.set(key, n + 1)
}

///|
fn sk_mode_string(m : Map[String, Int]) -> String {
  let mut best = ""
  let mut best_n = 0
  for k in m.keys() {
    let n = m.get(k).unwrap_or(0)
    if n > best_n {
      best = k
      best_n = n
    }
  }
  best
}

///|
fn sk_mode_double(m : Map[Double, Int]) -> Double? {
  let mut best : Double? = None
  let mut best_n = 0
  for k in m.keys() {
    let n = m.get(k).unwrap_or(0)
    if n > best_n {
      best = Some(k)
      best_n = n
    }
  }
  best
}

///|
fn sk_color_chroma(hex : String) -> Int {
  match sk_hex_rgb(hex) {
    Some(rgb) => {
      let (r, g, b) = rgb
      let mx = if r > g && r > b { r } else if g > b { g } else { b }
      let mn = if r < g && r < b { r } else if g < b { g } else { b }
      mx - mn
    }
    None => 0
  }
}

///|
fn sk_color_light(hex : String) -> Bool {
  match sk_hex_rgb(hex) {
    Some(rgb) => {
      let (r, g, b) = rgb
      (r + g + b) / 3 > 200
    }
    None => false
  }
}

///|
fn sk_collect_spec(doc : Document, stats : SkSpecStats) -> Unit {
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      None => ()
      Some(n) => {
        if n.style.fill != "none" {
          sk_count(stats.fills, n.style.fill)
        }
        let is_text = match n.kind {
          Text => true
          _ => false
        }
        if is_text {
          sk_count(stats.texts, n.style.text_color)
          let size = n.style.font_size
          if size > 0.0 {
            let old = stats.sizes.get(size).unwrap_or(0)
            stats.sizes.set(size, old + 1)
          }
        }
        if n.style.corner_radius > 0.0 && n.style.corner_radius < 999.0 {
          stats.radii.push(n.style.corner_radius)
        }
      }
    }
  }
}

///|
fn sk_build_spec(stats : SkSpecStats) -> (String, Array[String]) {
  let gaps : Array[String] = []
  let background = if stats.background != "" && stats.background != "none" {
    stats.background
  } else {
    gaps.push("palette.background")
    ""
  }
  // 主色：有彩度且非背景的高频填色；没有则留缺口（不臆造品牌色）
  let mut primary = ""
  let mut primary_n = 0
  for k in stats.fills.keys() {
    if k == background {
      continue
    }
    let n = stats.fills.get(k).unwrap_or(0)
    if sk_color_chroma(k) >= 24 && n > primary_n {
      primary = k
      primary_n = n
    }
  }
  if primary == "" {
    gaps.push("palette.primary")
  }
  // 卡面：浅色高频填色（非背景）
  let mut surface = ""
  let mut surface_n = 0
  for k in stats.fills.keys() {
    if k == background || k == primary {
      continue
    }
    let n = stats.fills.get(k).unwrap_or(0)
    if sk_color_light(k) && n > surface_n {
      surface = k
      surface_n = n
    }
  }
  if surface == "" {
    gaps.push("palette.surface")
  }
  let text_primary = sk_mode_string(stats.texts)
  if text_primary == "" {
    gaps.push("palette.text")
  }
  // 次要文字：第二高频且不同于正文
  let mut text_secondary = ""
  let mut second_n = 0
  for k in stats.texts.keys() {
    if k == text_primary {
      continue
    }
    let n = stats.texts.get(k).unwrap_or(0)
    if n > second_n {
      text_secondary = k
      second_n = n
    }
  }
  if text_secondary == "" {
    gaps.push("palette.muted")
  }
  // 错误色：红显著高于绿/蓝
  let mut error = ""
  for k in stats.fills.keys() {
    match sk_hex_rgb(k) {
      Some(rgb) => {
        let (r, g, b) = rgb
        if r > g + 40 && r > b + 40 {
          error = k
        }
      }
      None => ()
    }
  }
  let body = sk_mode_double(stats.sizes)
  if body is None {
    gaps.push("typography.body")
  }
  let mut max_size = 0.0
  let mut min_size = 1.0e9
  for k in stats.sizes.keys() {
    if k > max_size {
      max_size = k
    }
    if k < min_size {
      min_size = k
    }
  }
  // 圆角三档：min / 中位 / max（同值去重后不足 3 档时复用）
  let radii = stats.radii.copy()
  let rn = radii.length()
  for a in 0..<rn {
    for b in 0..<(rn - 1 - a) {
      if radii[b] > radii[b + 1] {
        let tmp = radii[b]
        radii[b] = radii[b + 1]
        radii[b + 1] = tmp
      }
    }
  }
  let rs = if rn > 0 { radii[0] } else { 0.0 }
  let rm = if rn > 0 { radii[rn / 2] } else { 0.0 }
  let rl = if rn > 0 { radii[rn - 1] } else { 0.0 }
  if rn == 0 {
    gaps.push("radius.sm")
  }
  let pp : Array[String] = []
  if primary != "" {
    pp.push("\"primary\":\"" + primary + "\"")
  }
  if surface != "" {
    pp.push("\"surface\":\"" + surface + "\"")
  }
  if background != "" {
    pp.push("\"background\":\"" + background + "\"")
  }
  if text_primary != "" {
    pp.push("\"text\":\"" + text_primary + "\"")
  }
  if text_secondary != "" {
    pp.push("\"muted\":\"" + text_secondary + "\"")
  }
  if error != "" {
    pp.push("\"error\":\"" + error + "\"")
  }
  let tp : Array[String] = []
  if body is Some(v) {
    tp.push("\"body\":" + v.to_string())
  }
  if max_size > 0.0 {
    tp.push("\"h1\":" + max_size.to_string())
  }
  if min_size < 1.0e9 {
    tp.push("\"caption\":" + min_size.to_string())
  }
  let rp : Array[String] = []
  if rn > 0 {
    rp.push("\"sm\":" + rs.to_string())
    rp.push("\"md\":" + rm.to_string())
    rp.push("\"lg\":" + rl.to_string())
  }
  let spec = "{\"v\":1,\"source\":\"sketch\",\"palette\":{" +
    pp.join(",") +
    "},\"typography\":{" +
    tp.join(",") +
    "},\"radius\":{" +
    rp.join(",") +
    "}}"
  (spec, gaps)
}
