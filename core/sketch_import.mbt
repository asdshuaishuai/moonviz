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
/// 符号主控索引（docs/14 §7.2.5）：按 `document.pages` 顺序（即
/// `sk_page_files` 的页序）DFS 全部后代，只索引 `symbolMaster`；
/// `symbolInstance` 自带 `layers` 是展开结果而非定义，不下钻。
/// 键统一大写：优先 `symbolID`，缺失回退 `do_objectID`。重复键保留首个
///（页序 + DFS 顺序确定）并上报。索引不建板、不写 `object_map`。
fn sk_index_symbol_masters(
  archive : SketchArchive,
  page_files : Array[String],
  warnings : Array[String],
  lossy : Array[String],
) -> Map[String, @json.Json] {
  let out : Map[String, @json.Json] = Map([])
  for file in page_files.iter() {
    let page = match archive.json(file) {
      Ok(j) => j
      Err(e) => {
        sk_push_unique(warnings, e)
        continue
      }
    }
    for layer in sk_jarr(page, "layers").iter() {
      sk_index_masters_in_layer(layer, out, warnings, lossy, 0)
    }
  }
  out
}

///|
fn sk_index_masters_in_layer(
  layer : @json.Json,
  out : Map[String, @json.Json],
  warnings : Array[String],
  lossy : Array[String],
  depth : Int,
) -> Unit {
  let cls = sk_jclass(layer)
  if cls == "symbolInstance" {
    return
  }
  if cls == "symbolMaster" {
    let name = sk_layer_name(layer, "Symbol")
    let sid = sk_oid_norm(sk_jstr(layer, "symbolID"))
    let oid = sk_oid_norm(sk_jstr(layer, "do_objectID"))
    let key = if sid != "" { sid } else { oid }
    if key == "" {
      lossy.push("sketch_symbol_master_id_missing: " + name)
    } else if out.contains(key) {
      lossy.push("sketch_symbol_master_duplicate: " + key)
    } else {
      out.set(key, layer)
    }
  }
  for child in sk_jarr(layer, "layers").iter() {
    sk_index_masters_in_layer(child, out, warnings, lossy, depth + 1)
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
    Some(ctx) => {
      let mode = sk_jnum(ctx, "blendMode", fallback=0.0)
      if mode != 0.0 && sk_blend_name(mode) is None {
        lossy.push("sketch_blend_not_imported: " + name)
      }
    }
    None => ()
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
/// 符号展开上下文（docs/14 §7.2.5）。`masters` 是整次导入共享的只读索引；
/// `stack`/`depth` 做循环与深度守卫；`scale` 是当前渲染树的累计缩放
///（只作用于几何，不参与实例尺寸校验）；`ns` 非空表示处于克隆子树，
/// 节点 id 走实例命名空间且禁用栈投影；`ov` 是当前克隆帧的 override
/// 作用域（路径感知：local/swaps/blocked/delegated），`ov_prefix` 是当前
/// 节点的 canonical 路径前缀；`shared` 是文档级共享样式索引；`idx_cache`
/// 按 master 缓存后代索引；`budget` 用 `Array[Int]` 共享（struct 按值拷贝
/// Int，Array 是引用）。`in_master_def` 表示当前处于 symbolMaster 定义子树：
/// 定义里的嵌套实例不展开（定义是源，不是渲染内容）。
priv struct SkSymCtx {
  masters : Map[String, @json.Json]
  stack : Array[String]
  depth : Int
  scale : Double
  ns : String
  ov : SkOvScope?
  ov_prefix : String
  shared : SkSharedStyles
  idx_cache : Map[String, SkOvIndex]
  in_master_def : Bool
  budget : Array[Int]
  /// R12：原稿层（ns==""）do_objectID → 出现次数（Map 内部引用共享，
  /// 跨递归/跨板累计）；计数首次达到 2 时上报一条 sketch_duplicate_oid。
  oid_counts : Map[String, Int]
}

///|
/// 通过校验的实例克隆描述；在实例节点插入成功后发射。
priv struct SkSymbolClone {
  master : @json.Json
  symbol_id : String
  scale : Double
}

///|
/// 实例子层签名：补丁据此判断 Project 里的展开内容是否仍与导入时一致。
/// 未编辑则保留原 symbolInstance（保持 master 联动），编辑后才 detach。
/// 用现有节点 JSON 投影做稳定签名；子层增删/改名/几何/样式/文本都会变。
fn sk_symbol_children_signature(
  doc : Document,
  nid : String,
  flow_map~ : Map[String, String] = Map([]),
) -> String {
  let sb = StringBuilder()
  match doc.nodes.get(nid) {
    Some(n) =>
      for cid in n.children.iter() {
        write_node_json(sb, doc, cid)
        // write_node_json 是通用文档投影，不含 layout/flow；补丁判定
        // 必须把这两类编辑也算进签名，否则保留 symbolInstance 会静默丢改。
        sk_symbol_sig_extra(sb, doc, cid, flow_map)
      }
    None => ()
  }
  // wrapper 自身 layout 只在显式设置时进入签名：未设置时零输出，与旧算法
  // 字节一致（存量文档无迁移回归）；编辑后签名变化并触发 detach。
  // wrapper flow 不纳入签名（保留 symbolInstance 即可写回 flow）。
  sk_symbol_sig_layout(sb, doc, nid)
  sk_pad_hex8(sk_fnv32(sb.to_string()))
}

///|
fn sk_symbol_sig_layout(sb : StringBuilder, doc : Document, id : String) -> Unit {
  match doc.nodes.get(id) {
    Some(n) =>
      match n.layout {
        Some(l) => {
          let dir = match l.dir {
            Horizontal => "h"
            Vertical => "v"
          }
          let justify = match l.justify {
            Start => "s"
            Center => "c"
            End => "e"
          }
          sb.write_string(
            "|self-layout:" +
            dir +
            ":" +
            l.gap.to_string() +
            ":" +
            justify +
            ":" +
            l.padding.top.to_string() +
            ":" +
            l.padding.right.to_string() +
            ":" +
            l.padding.bottom.to_string() +
            ":" +
            l.padding.left.to_string(),
          )
        }
        None => ()
      }
    None => ()
  }
}

///|
fn sk_symbol_sig_extra(
  sb : StringBuilder,
  doc : Document,
  id : String,
  flow_map : Map[String, String],
) -> Unit {
  match doc.nodes.get(id) {
    Some(n) => {
      match n.layout {
        Some(l) => {
          let dir = match l.dir {
            Horizontal => "h"
            Vertical => "v"
          }
          let justify = match l.justify {
            Start => "s"
            Center => "c"
            End => "e"
          }
          sb.write_string(
            "|layout:" +
            dir +
            ":" +
            l.gap.to_string() +
            ":" +
            justify +
            ":" +
            l.padding.top.to_string() +
            ":" +
            l.padding.right.to_string() +
            ":" +
            l.padding.bottom.to_string() +
            ":" +
            l.padding.left.to_string(),
          )
        }
        None => ()
      }
      match flow_map.get(id) {
        Some(dest) => sb.write_string("|flow:" + dest)
        None => ()
      }
      for cid in n.children.iter() {
        sk_symbol_sig_extra(sb, doc, cid, flow_map)
      }
    }
    None => ()
  }
}

///|
const SK_SYMBOL_MAX_DEPTH : Int = 16

///|
const SK_SYMBOL_NODE_BUDGET : Int = 20000

///|
fn sk_sym_stack_has(stack : Array[String], sid : String) -> Bool {
  for s in stack.iter() {
    if s == sid {
      return true
    }
  }
  false
}

///|
/// 克隆节点预算：整次导入共享，耗尽只上报一次。
fn sk_symbol_take_budget(
  sym : SkSymCtx,
  name : String,
  lossy : Array[String],
) -> Bool {
  if sym.budget[0] < 0 {
    return false
  }
  if sym.budget[0] == 0 {
    lossy.push("sketch_symbol_budget_exceeded: " + name)
    sym.budget[0] = -1
    return false
  }
  sym.budget[0] = sym.budget[0] - 1
  true
}

///|
/// 实例 `scale`：缺失按 1；非数字/NaN/Inf/<=0/>1e6 视为非法并重置 1。
fn sk_symbol_scale(
  layer : @json.Json,
  name : String,
  lossy : Array[String],
) -> Double {
  let invalid = fn() -> Double {
    lossy.push("sketch_symbol_scale_invalid: " + name)
    1.0
  }
  match layer.value("scale") {
    None => 1.0
    Some(v) =>
      match v.as_number() {
        None => invalid()
        Some(n) =>
          if n.is_nan() || n.is_inf() || n <= 0.0 || n > 1000000.0 {
            invalid()
          } else {
            n
          }
      }
  }
}

///|
/// shapeGroup 只含一个与自身 frame 对齐的 rectangle/oval 时，视觉上等价于
/// 单形状；用外层 style 落成 Rect，不再把它误报成“自由路径降级”。
fn sk_shape_group_primitive(
  layer : @json.Json,
  rw : Double,
  rh : Double,
) -> @json.Json? {
  let kids = sk_jarr(layer, "layers")
  if kids.length() != 1 {
    return None
  }
  let k = kids[0]
  let kc = sk_jclass(k)
  if kc != "rectangle" && kc != "oval" {
    return None
  }
  let (kx, ky, kw, kh) = sk_frame(k)
  if sk_near(kx, 0.0, eps=0.5) &&
    sk_near(ky, 0.0, eps=0.5) &&
    sk_near(kw, rw, eps=0.5) &&
    sk_near(kh, rh, eps=0.5) {
    Some(k)
  } else {
    None
  }
}

///|
/// Sketch curvePoint 的坐标串 "{x, y}" → (x, y)（归一化坐标，可超出 0..1）。
fn sk_point_xy(s : String) -> (Double, Double)? {
  let n = s.length()
  let mut p = 0
  let mut found = false
  while p < n && !found {
    match s.get_char(p) {
      Some(c) =>
        if vec_is_num_start(c.to_int()) {
          found = true
        } else {
          p = p + 1
        }
      None => p = n
    }
  }
  if p >= n {
    return None
  }
  let (x, p1) = match vec_read_number(s, p) {
    Some(pair) => pair
    None => return None
  }
  let mut q = p1
  let mut found2 = false
  while q < n && !found2 {
    match s.get_char(q) {
      Some(c) =>
        if vec_is_num_start(c.to_int()) {
          found2 = true
        } else {
          q = q + 1
        }
      None => q = n
    }
  }
  if q >= n {
    return None
  }
  match vec_read_number(s, q) {
    Some((y, _)) => Some((x, y))
    None => None
  }
}

///|
/// shapePath / line / triangle / polygon / star 都是 curvePoint 轮廓。
fn sk_is_path_class(cls : String) -> Bool {
  cls == "shapePath" ||
  cls == "line" ||
  cls == "triangle" ||
  cls == "polygon" ||
  cls == "star"
}

///|
/// curvePoint 数组 → 子路径。坐标按 (w,h) 放大并加 (ox,oy) 偏移。
fn sk_layer_points_subpath(
  layer : @json.Json,
  w : Double,
  h : Double,
  ox : Double,
  oy : Double,
) -> VecSubpath? {
  let pts_json = sk_jarr(layer, "points")
  if pts_json.length() == 0 {
    return None
  }
  let pts : Array[VecPoint] = []
  for p in pts_json.iter() {
    let xy = match sk_point_xy(sk_jstr(p, "point")) {
      Some(v) => v
      None => return None
    }
    let from = match sk_point_xy(sk_jstr(p, "curveFrom")) {
      Some(v) => v
      None => xy
    }
    let to = match sk_point_xy(sk_jstr(p, "curveTo")) {
      Some(v) => v
      None => xy
    }
    let has_out = sk_jbool(p, "hasCurveFrom", fallback=false)
    let has_in = sk_jbool(p, "hasCurveTo", fallback=false)
    pts.push({
      x: ox + xy.0 * w,
      y: oy + xy.1 * h,
      in_x: ox + to.0 * w,
      in_y: oy + to.1 * h,
      has_in,
      out_x: ox + from.0 * w,
      out_y: oy + from.1 * h,
      has_out,
    })
  }
  let closed = sk_jbool(layer, "isClosed", fallback=false)
  vec_subpath_from_points(pts, closed)
}

///|
fn sk_layer_points_d(
  layer : @json.Json,
  w : Double,
  h : Double,
  ox : Double,
  oy : Double,
) -> String? {
  match sk_layer_points_subpath(layer, w, h, ox, oy) {
    Some(sub) => Some(vec_subpaths_to_d([sub]))
    None => None
  }
}

///|
/// shapeGroup → 复合路径：全部子层都是可轮廓化的 curvePoint/rectangle/oval
/// 且布尔运算为 union（-1/0）时，把各子层轮廓按原顺序拼成多子路径。
/// 子路径顺序与绕向原样保留（nonzero 填洞依赖绕向），不做布尔归一化（R8）。
fn sk_shape_group_path(
  layer : @json.Json,
  scale : Double,
) -> String? {
  let kids = sk_jarr(layer, "layers")
  if kids.length() == 0 {
    return None
  }
  let subs : Array[VecSubpath] = []
  for k in kids.iter() {
    let bo = sk_jnum(k, "booleanOperation", fallback=0.0).to_int()
    if bo != 0 && bo != -1 {
      return None
    }
    let (kx, ky, kw, kh) = sk_frame(k)
    if kw <= 0.0 || kh <= 0.0 {
      return None
    }
    let kc = sk_jclass(k)
    if sk_is_path_class(kc) {
      match sk_layer_points_subpath(k, kw * scale, kh * scale, kx * scale, ky * scale) {
        // 单点/空轮廓子路径无法序列化（vec_subpaths_to_d 会静默丢弃），
        // 整组降级为 Rect 占位并上报，而不是丢掉一个洞/一层（§11.3）。
        Some(sub) => if sub.segs.length() == 0 { return None } else { subs.push(sub) }
        None => return None
      }
    } else if kc == "rectangle" &&
      sk_jnum(k, "fixedRadius", fallback=0.0) <= 0.0 {
      subs.push(
        sk_rect_subpath(
          kx * scale,
          ky * scale,
          kw * scale,
          kh * scale,
        ),
      )
    } else if kc == "oval" {
      subs.push(
        sk_ellipse_subpath(
          kx * scale,
          ky * scale,
          kw * scale,
          kh * scale,
        ),
      )
    } else {
      return None
    }
  }
  if subs.length() == 0 {
    None
  } else {
    Some(vec_subpaths_to_d(subs))
  }
}

///|
fn sk_points_have_corner_radius(layer : @json.Json) -> Bool {
  for p in sk_jarr(layer, "points").iter() {
    if sk_jnum(p, "cornerRadius", fallback=0.0) > 0.0 {
      return true
    }
  }
  false
}

///|
/// 图层/组是否带裁剪蒙版：Sketch 把 `hasClippingMask` 放在蒙版子层，
/// `clippingMaskMode` 放在组上。任一命中即整组降级（R11(b)）。
fn sk_has_clipping_mask(layer : @json.Json) -> Bool {
  if sk_jnum(layer, "clippingMaskMode", fallback=0.0) != 0.0 {
    return true
  }
  for child in sk_jarr(layer, "layers").iter() {
    if sk_jbool(child, "hasClippingMask", fallback=false) {
      return true
    }
    if sk_jnum(child, "clippingMaskMode", fallback=0.0) != 0.0 {
      return true
    }
  }
  false
}

///|
/// 椭圆四段三次贝塞尔（kappa 0.5522847498）：frame 即外接框，误差 <0.03%。
fn sk_ellipse_subpath(
  kx : Double,
  ky : Double,
  kw : Double,
  kh : Double,
) -> VecSubpath {
  let k = 0.5522847498
  let cx = kx + kw / 2.0
  let cy = ky + kh / 2.0
  let rx = kw / 2.0
  let ry = kh / 2.0
  let pts : Array[VecPoint] = [
    {
      x: cx,
      y: cy - ry,
      in_x: cx - rx * k,
      in_y: cy - ry,
      has_in: true,
      out_x: cx + rx * k,
      out_y: cy - ry,
      has_out: true,
    },
    {
      x: cx + rx,
      y: cy,
      in_x: cx + rx,
      in_y: cy - ry * k,
      has_in: true,
      out_x: cx + rx,
      out_y: cy + ry * k,
      has_out: true,
    },
    {
      x: cx,
      y: cy + ry,
      in_x: cx + rx * k,
      in_y: cy + ry,
      has_in: true,
      out_x: cx - rx * k,
      out_y: cy + ry,
      has_out: true,
    },
    {
      x: cx - rx,
      y: cy,
      in_x: cx - rx,
      in_y: cy + ry * k,
      has_in: true,
      out_x: cx - rx,
      out_y: cy - ry * k,
      has_out: true,
    },
  ]
  match vec_subpath_from_points(pts, true) {
    Some(sub) => sub
    None => { start_x: kx, start_y: ky, segs: [], closed: true }
  }
}

///|
fn sk_ellipse_d(
  kx : Double,
  ky : Double,
  kw : Double,
  kh : Double,
) -> String {
  vec_subpaths_to_d([sk_ellipse_subpath(kx, ky, kw, kh)])
}

///|
/// 矩形轮廓（无圆角）→ 子路径；供 shapeGroup 复合路径把 rectangle 子层
/// 转成子路径（保留绕向，不做布尔 union）。
fn sk_rect_subpath(
  kx : Double,
  ky : Double,
  kw : Double,
  kh : Double,
) -> VecSubpath {
  { start_x: kx, start_y: ky, segs: [VecLine(kx + kw, ky), VecLine(kx + kw, ky + kh), VecLine(kx, ky + kh)], closed: true }
}

///|
/// curvePoint 轮廓的局部 bbox（端点 + 实际使用的进出控制柄）。
fn sk_points_bbox(
  layer : @json.Json,
  rw : Double,
  rh : Double,
) -> (Double, Double, Double, Double)? {
  let pts_json = sk_jarr(layer, "points")
  if pts_json.length() == 0 {
    return None
  }
  let mut min_x = 1.0e18
  let mut min_y = 1.0e18
  let mut max_x = -1.0e18
  let mut max_y = -1.0e18
  let mut any = false
  for p in pts_json.iter() {
    let xy = match sk_point_xy(sk_jstr(p, "point")) {
      Some(v) => v
      None => return None
    }
    let xs : Array[Double] = [xy.0 * rw]
    let ys : Array[Double] = [xy.1 * rh]
    if sk_jbool(p, "hasCurveFrom", fallback=false) {
      match sk_point_xy(sk_jstr(p, "curveFrom")) {
        Some(v) => {
          xs.push(v.0 * rw)
          ys.push(v.1 * rh)
        }
        None => ()
      }
    }
    if sk_jbool(p, "hasCurveTo", fallback=false) {
      match sk_point_xy(sk_jstr(p, "curveTo")) {
        Some(v) => {
          xs.push(v.0 * rw)
          ys.push(v.1 * rh)
        }
        None => ()
      }
    }
    for x in xs.iter() {
      if x < min_x {
        min_x = x
      }
      if x > max_x {
        max_x = x
      }
    }
    for y in ys.iter() {
      if y < min_y {
        min_y = y
      }
      if y > max_y {
        max_y = y
      }
    }
    any = true
  }
  if !any {
    None
  } else {
    Some((min_x, min_y, max_x - min_x, max_y - min_y))
  }
}

///|
/// frame 任一维为 0 的 path：按 bbox 建 1px 轴并映射到 0.5（R11(c)）。
fn sk_axis_map(
  v : Double,
  frame : Double,
  bmin : Double,
  bsize : Double,
) -> Double {
  if bsize > 1.0e-9 {
    v * frame - bmin
  } else {
    0.5
  }
}

///|
/// 零维 frame 的 path 映射：输出坐标已乘 gs，原点保持在 bbox 左上（0,0）。
fn sk_layer_points_mapped_d(
  layer : @json.Json,
  rw : Double,
  rh : Double,
  bx : Double,
  by : Double,
  bw : Double,
  bh : Double,
  gs : Double,
) -> String? {
  let pts_json = sk_jarr(layer, "points")
  if pts_json.length() == 0 {
    return None
  }
  let pts : Array[VecPoint] = []
  let tx = fn(v : Double) -> Double {
    sk_axis_map(v, rw, bx, bw) * gs
  }
  let ty = fn(v : Double) -> Double {
    sk_axis_map(v, rh, by, bh) * gs
  }
  for p in pts_json.iter() {
    let xy = match sk_point_xy(sk_jstr(p, "point")) {
      Some(v) => v
      None => return None
    }
    let from = match sk_point_xy(sk_jstr(p, "curveFrom")) {
      Some(v) => v
      None => xy
    }
    let to = match sk_point_xy(sk_jstr(p, "curveTo")) {
      Some(v) => v
      None => xy
    }
    pts.push({
      x: tx(xy.0),
      y: ty(xy.1),
      in_x: tx(to.0),
      in_y: ty(to.1),
      has_in: sk_jbool(p, "hasCurveTo", fallback=false),
      out_x: tx(from.0),
      out_y: ty(from.1),
      has_out: sk_jbool(p, "hasCurveFrom", fallback=false),
    })
  }
  let closed = sk_jbool(layer, "isClosed", fallback=false)
  match vec_subpath_from_points(pts, closed) {
    Some(sub) => Some(vec_subpaths_to_d([sub]))
    None => None
  }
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
  sym : SkSymCtx,
  x_override~ : PosSpec? = None,
  y_override~ : PosSpec? = None,
) -> String? {
  let cls = sk_jclass(layer)
  // 原稿 frame 永远是 raw（父相对）；sym.scale 是当前渲染树的累计缩放。
  // 尺寸校验与样式派生只用 raw，几何最后统一乘一次 gs——禁止用 scaled
  // w/h 再推导半径/字号（否则嵌套缩放会被反复放大，见 docs/14 §7.2.5）。
  let (rx, ry, rw, rh) = sk_frame(layer)
  let gs = sym.scale
  // R11(c)：零维 frame 用 curvePoint 真实 bbox 建 frame 时，节点原点必须
  // 同步平移到「原 frame 原点 + bbox min」，否则路径整体左移/上移 bmin。
  let mut x = rx * gs
  let mut y = ry * gs
  let name = sk_layer_name(layer, cls)
  let is_path_cls = sk_is_path_class(cls)
  // path 类图层的零维 frame 不能兜底 100：改由 curvePoint 真实 bbox 建 frame
  // （R11(c)）。非 path 形状保持既有 100 兜底。
  let mut w = (if rw > 0.0 || is_path_cls { rw } else { 100.0 }) * gs
  let mut h = (if rh > 0.0 || is_path_cls { rh } else { 100.0 }) * gs
  // 裁剪蒙版：普通组/ shapeGroup 整组降级为 Rect 占位，不导入任何子层
  // （含蒙版层），key 用组名（R11(b)）。
  let clipped = (cls == "group" || cls == "shapeGroup") &&
    sk_has_clipping_mask(layer)
  if clipped {
    lossy.push("sketch_clipping_mask_unsupported: " + name)
  }
  // 克隆子树共享节点预算：整次导入 20000 个，耗尽只报一次并停止插入。
  if sym.ns != "" && !sk_symbol_take_budget(sym, name, lossy) {
    return None
  }
  // 节点 id 锚定 do_objectID：补丁回写按 `sanitize_id("sk_" + objectID)` 反查；
  // 无 objectID 的生成节点退回序号（补丁按缺失处理）。
  // 克隆子层用实例命名空间隔离，绝不与定义点/其它实例撞 id。
  let object_id = sk_jstr(layer, "do_objectID")
  // R12：重复 do_objectID 检测只统计原稿层（sym.ns==""，克隆不参与）：
  // 按 raw do_objectID 计数，首次达到 2 时上报恰好一条
  // sketch_duplicate_oid（后续第 3+ 次不重复上报）；节点 id 仍沿用
  // sk_import_node_id 的 _1/_2 后缀规则。
  if sym.ns == "" && object_id != "" {
    let prev = sym.oid_counts.get(object_id).unwrap_or(0)
    let next = prev + 1
    sym.oid_counts.set(object_id, next)
    if next == 2 {
      lossy.push("sketch_duplicate_oid: " + object_id)
    }
  }
  // 路径感知 override：本节点 canonical 路径 = 前缀 + 归一化 oid。
  // 匿名层（无 oid）不可寻址，子层前缀追加哨兵 `#`，绝不误配。
  let oid_norm = sk_oid_norm(object_id)
  let ov_key = if oid_norm != "" && sk_ov_seg_ok(oid_norm) {
    sym.ov_prefix + oid_norm
  } else {
    ""
  }
  let mut ov_attrs : SkOvAttrs? = None
  if ov_key != "" {
    match sym.ov {
      Some(scope) =>
        match scope.local.get(ov_key) {
          Some(a) => {
            scope.consumed.set(ov_key, true)
            ov_attrs = Some(a)
          }
          None => ()
        }
      None => ()
    }
  }
  // overrideValues 只属于 symbolInstance；其它图层的条目逐条上报。
  if cls != "symbolInstance" && sk_jarr(layer, "overrideValues").length() > 0 {
    for ov in sk_jarr(layer, "overrideValues").iter() {
      let key = sk_jstr(ov, "overrideName")
      lossy.push(
        "sketch_symbol_override_unsupported: " +
        name +
        " " +
        (if key == "" { "(empty)" } else { key }) +
        " (overrideValues outside symbolInstance)",
      )
    }
  }
  let seed = if sym.ns != "" {
    if object_id == "" {
      sym.ns + "path_" + path
    } else {
      sym.ns + object_id
    }
  } else if object_id == "" {
    // 无 objectID：用结构路径锚定（board/层序），补丁可按同一路径原地回写
    "sk_path_" + path
  } else {
    "sk_" + object_id
  }
  let nid = sk_import_node_id(doc, seed)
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
  if clipped {
    // 蒙版组不保留任何子层 / 复合路径语义：bbox Rect 占位。
    kind = Rect
  }
  let shape_primitive = if cls == "shapeGroup" && !clipped {
    sk_shape_group_primitive(layer, rw, rh)
  } else {
    None
  }
  let primitive_is_oval = match shape_primitive {
    Some(k) => sk_jclass(k) == "oval"
    None => false
  }
  let (pkw, pkh) = match shape_primitive {
    Some(k) => {
      let (_, _, a, b) = sk_frame(k)
      (a, b)
    }
    None => (rw, rh)
  }
  let primitive_oval_square = primitive_is_oval && sk_near(pkw, pkh, eps=0.01)
  // R12：有效来源类（provenance.source_class）。仅原稿层（sym.ns==""）会
  // 写入节点；克隆节点清空 provenance，不参与 duplicate/导出 raw oid/补丁匹配。
  let source_class = if cls == "text" {
    "text"
  } else if cls == "bitmap" {
    "image"
  } else if cls == "oval" {
    "oval"
  } else if cls == "rectangle" {
    "rectangle"
  } else if cls == "shapeGroup" {
    match shape_primitive {
      Some(k) => if sk_jclass(k) == "oval" { "oval" } else { "rectangle" }
      None => "shapeGroup"
    }
  } else if is_path_cls {
    "shapePath"
  } else if cls == "group" {
    "group"
  } else {
    cls
  }
  // 自由路径：shapePath 等 curvePoint 图层直接取轮廓；shapeGroup 单 primitive
  // 按 oval/rectangle 语义处理，多子层拼复合路径（保留顺序/绕向）。零维 frame
  // 的 path 按 curvePoint bbox 重建 frame（R11(c)），不用 100 兜底。
  let mut path_d : String? = None
  // R12：path 退化（sketch_path_degenerate_frame）已上报标记——后续分支
  // 不得再追加 sketch_shape_unsupported（单键契约）。
  let mut path_degenerate_reported = false
  if !clipped {
    if is_path_cls {
      if rw > 0.0 && rh > 0.0 {
        // R5/§11.3：正 frame 也要校验几何；单点/零长 path 渲染会回退矩形，
        // 必须进 lossy，不能静默写成退化 style.path。
        match sk_layer_points_d(layer, w, h, 0.0, 0.0) {
          Some(d) =>
            if path_geometry_ok(d) {
              path_d = Some(d)
            } else {
              path_degenerate_reported = true
              lossy.push("sketch_path_degenerate_frame: " + name)
            }
          None => {
            path_degenerate_reported = true
            lossy.push("sketch_path_degenerate_frame: " + name)
          }
        }
      } else {
        match sk_points_bbox(layer, rw, rh) {
          Some((bx, by, bw, bh)) =>
            match
              sk_layer_points_mapped_d(
                layer,
                rw,
                rh,
                bx,
                by,
                bw,
                bh,
                gs,
              ) {
              Some(d) =>
                if path_geometry_ok(d) {
                  path_d = Some(d)
                  w = (if bw > 1.0e-9 { bw } else { 1.0 }) * gs
                  h = (if bh > 1.0e-9 { bh } else { 1.0 }) * gs
                  // 路径坐标已减去 bbox min（局部原点 = bbox 左上），节点
                  // 原点随之平移，保持原稿绝对位置（R11(c)）。
                  x = x + bx * gs
                  y = y + by * gs
                  path_degenerate_reported = true
                  lossy.push("sketch_path_degenerate_frame: " + name)
                } else {
                  // 单点/零长：丢弃 path，落 Rect 占位。
                  path_degenerate_reported = true
                  lossy.push("sketch_path_degenerate_frame: " + name)
                }
              None => {
                path_degenerate_reported = true
                lossy.push("sketch_path_degenerate_frame: " + name)
              }
            }
          None => {
            path_degenerate_reported = true
            lossy.push("sketch_path_degenerate_frame: " + name)
          }
        }
      }
    } else if cls == "shapeGroup" {
      if primitive_is_oval {
        if primitive_oval_square {
          // w==h 的 oval 保留圆角语义（corner_radius=w/2），不合成 path。
          path_d = None
        } else {
          let (pkx, pky) = match shape_primitive {
            Some(k) => {
              let (a, b, _, _) = sk_frame(k)
              (a, b)
            }
            None => (0.0, 0.0)
          }
          path_d = Some(
            sk_ellipse_d(pkx * gs, pky * gs, pkw * gs, pkh * gs),
          )
        }
      } else {
        // 单 rectangle/oval primitive 走原生形状语义；多子层才拼复合路径。
        path_d = if shape_primitive is Some(_) {
          None
        } else {
          match sk_shape_group_path(layer, gs) {
            Some(d) =>
              // 复合路径同样要过几何校验：全部子路径退化时渲染回退矩形，
              // 必须进 lossy（§11.3）。
              if path_geometry_ok(d) {
                Some(d)
              } else {
                path_degenerate_reported = true
                lossy.push("sketch_path_degenerate_frame: " + name)
                None
              }
            None => None
          }
        }
      }
      // 复合路径的点级圆角无法在 style.path 中表达（R11(d)）。
      if path_d is Some(_) {
        for k in sk_jarr(layer, "layers").iter() {
          if sk_points_have_corner_radius(k) {
            lossy.push("sketch_path_corner_radius: " + name)
            break
          }
        }
      }
    } else if cls == "oval" {
      if !sk_near(rw, rh, eps=0.01) {
        // w≠h：四段三次贝塞尔闭合 path；矩形/胶囊圆角都是错的近似（R11(a)）。
        path_d = Some(sk_ellipse_d(0.0, 0.0, w, h))
      }
    }
  }
  // 只有本应成为 Group 的容器才尝试栈投影；shapeGroup 等已是 Rect 降级。
  // symbolInstance 自身与克隆子树禁止投影：实例的布局语义在 master，
  // 克隆节点必须保持静态坐标。
  let mut projection : SkStackProjection? = None
  let is_group = match kind {
    Group => true
    _ => false
  }
  if is_group && cls != "symbolInstance" && sym.ns == "" {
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
          match sk_stack_projection(layer, sk_jarr(layer, "layers"), rw, rh) {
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
  // 克隆节点带 groupLayout：静态坐标展开，动态重排语义不迁移。
  if sym.ns != "" && is_group {
    match sk_jobj(layer, "groupLayout") {
      Some(_) => lossy.push("sketch_symbol_layout_static: " + name)
      None => ()
    }
  }
  let mut style = sk_layer_style(layer, archive, warnings, lossy, name)
  // 基础填充 alpha：显式颜色 override 不透明时用于清除旧基色 alpha。
  // fill alpha 已进 paint 栈；节点 opacity 不再包含它。
  let base_fill_alpha = 1.0
  // 原稿 context opacity：基色 alpha=0 时 style.opacity 无法反推 ctx，
  // 显式颜色 override 需用它恢复上下文透明度。
  let base_ctx_opacity = match sk_jobj(layer, "style") {
    Some(st) =>
      match sk_jobj(st, "contextSettings") {
        Some(ctx) => sk_jnum(ctx, "opacity", fallback=1.0)
        None => 1.0
      }
    None => 1.0
  }
  let mut text = ""
  let mut sym_clone : SkSymbolClone? = None
  let mut sym_scope : SkOvScope? = None
  // 文本颜色的 alpha 已乘进基础 opacity；override 的 style_opacity 覆盖时
  // 仍需保留它（否则文字 alpha 被静默丢弃）。
  let mut ov_text_alpha = 1.0
  // 实例的有效可见性：自身 isVisible 先被 override 覆盖，再参与展开判定。
  let eff_visible = match ov_attrs {
    Some(a) => a.visible.unwrap_or(sk_jbool(layer, "isVisible", fallback=true))
    None => sk_jbool(layer, "isVisible", fallback=true)
  }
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
    ov_text_alpha = text_alpha
    let opacity = if style.opacity * text_alpha > 1.0 {
      1.0
    } else {
      style.opacity * text_alpha
    }
    let font_name = sk_text_font_name(layer)
    style = {
      ..style,
      font_size: fs,
      text_color: sk_text_color(layer),
      text_align: sk_text_align(layer, name=name, lossy=lossy),
      font_weight: sk_text_weight_of_name(font_name),
      font_style: sk_font_style_of_name(font_name),
      opacity,
    }
    counters[1] = counters[1] + 1
  } else if cls == "oval" || (cls == "shapeGroup" && primitive_is_oval) {
    match path_d {
      Some(d) => style = { ..style, path: d, }
      None => {
        // w==h：正圆，corner_radius=w/2；禁止 min(w,h)/2 胶囊近似。
        let base = if cls == "oval" {
          if rw < rh { rw } else { rh }
        } else if pkw < pkh {
          pkw
        } else {
          pkh
        }
        style = { ..style, corner_radius: base / 2.0, }
      }
    }
  } else if cls == "rectangle" || cls == "shapeGroup" {
    let radius = match shape_primitive {
      Some(k) => sk_jnum(k, "fixedRadius", fallback=0.0)
      None =>
        if path_d is None {
          sk_jnum(layer, "fixedRadius", fallback=0.0)
        } else {
          0.0
        }
    }
    if radius > 0.0 {
      style = { ..style, corner_radius: radius, }
    }
    if cls == "shapeGroup" && shape_primitive is None {
      match path_d {
        Some(d) => style = { ..style, path: d, }
        None =>
          if !clipped &&
            !path_degenerate_reported &&
            sk_jarr(layer, "layers").length() > 0 {
            lossy.push("sketch_shape_unsupported: " + name)
          }
      }
    }
  } else if is_path_cls {
    match path_d {
      Some(d) => style = { ..style, path: d, }
      None =>
        // R12：正 frame 退化已由 sketch_path_degenerate_frame 上报，不再
        // 追加 sketch_shape_unsupported（degenerate 单键契约）。
        if !path_degenerate_reported && rw > 0.0 && rh > 0.0 {
          lossy.push("sketch_shape_unsupported: " + name)
        }
    }
    if sk_points_have_corner_radius(layer) {
      lossy.push("sketch_path_corner_radius: " + name)
    }
  } else if cls == "bitmap" {
    // 图片 override 优先于 master 原图：命中即用，不再回退原 ref。
    let override_image = match ov_attrs {
      Some(a) => a.image_data
      None => None
    }
    match override_image {
      Some(data) => {
        text = data
        counters[2] = counters[2] + 1
      }
      None => {
        let ref = match sk_jobj(layer, "image") {
          Some(img) => sk_jstr(img, "_ref")
          None => ""
        }
        if ref != "" {
          match sk_image_data_url(archive, ref) {
            Some(data) => {
              text = data
              counters[2] = counters[2] + 1
            }
            None => warnings.push("sketch_image_missing: " + ref)
          }
        } else {
          warnings.push("sketch_image_ref_missing: " + name)
        }
      }
    }
  } else if cls == "symbolMaster" {
    // 定义点保留 v1 行为：摊平为 Group/Frame 并递归子层。定义点自身的
    // 背景色不物化（实例背景另按 includeBackgroundColorInInstance 处理），
    // 但必须上报，避免静默丢色。
    lossy.push("sketch_symbol_flattened: " + name)
    if sk_jbool(layer, "hasBackgroundColor", fallback=false) {
      lossy.push("sketch_symbol_master_background_ignored: " + name)
    }
  } else if cls == "symbolInstance" {
    if sym.in_master_def {
      // 定义是源而不是渲染内容：定义里的嵌套实例不展开，避免补丁把
      // 共享定义自动 detach 成普通 Group。定义源整体静态化，不解析
      // overrideValues（只发既有 definition_instance_static）。
      lossy.push("sketch_symbol_definition_instance_static: " + name)
    } else {
      let own_items = sk_override_collect(layer, name, lossy)
      let delegated : Array[SkOv] = if ov_key != "" {
        match sym.ov {
          Some(scope) =>
            match scope.delegated.get(ov_key) {
              Some(arr) => arr
              None => []
            }
          None => []
        }
      } else {
        []
      }
      // 父帧 swap（路径命中本实例）决定本帧展开哪个 master；失败则仍按
      // 原 symbolID 展开，但 blocked 已由 resolve 记录。
      let own_sid = sk_oid_norm(sk_jstr(layer, "symbolID"))
      let mut effective_sid = own_sid
      let mut swapped = false
      if ov_key != "" {
        match sym.ov {
          Some(scope) =>
            match scope.swaps.get(ov_key) {
              Some(sid) => {
                effective_sid = sid
                swapped = true
              }
              None => ()
            }
          None => ()
        }
      }
      let mut abort = false
      if effective_sid == "" {
        lossy.push("sketch_symbol_master_id_missing: " + name)
        abort = true
      } else {
        match sym.masters.get(effective_sid) {
          None => {
            lossy.push(
              "sketch_symbol_master_missing: " + name + " (" + effective_sid + ")",
            )
            abort = true
          }
          Some(master) => {
            if !eff_visible {
              lossy.push("sketch_symbol_hidden_flattened: " + name)
              abort = true
            } else if sk_sym_stack_has(sym.stack, effective_sid) {
              lossy.push("sketch_symbol_cycle: " + name)
              abort = true
            } else if sym.depth >= SK_SYMBOL_MAX_DEPTH {
              lossy.push("sketch_symbol_depth_exceeded: " + name)
              abort = true
            } else {
              let s = sk_symbol_scale(layer, name, lossy)
              let (_, _, mw, mh) = sk_frame(master)
              let master_ok = mw > 0.0 && mh > 0.0
              let size_ok = sk_near(rw, mw * s, eps=0.5) &&
                sk_near(rh, mh * s, eps=0.5)
              if !master_ok {
                lossy.push("sketch_symbol_master_invalid: " + name)
                abort = true
              } else if !size_ok && !swapped {
                // 尺寸校验只用 raw instance frame vs raw master × 实例 scale；
                // 外层累计 gs 只影响几何，不参与比较。
                lossy.push(
                  "sketch_symbol_size_mismatch: " +
                  name +
                  " (" +
                  mw.to_string() +
                  "x" +
                  mh.to_string() +
                  " -> " +
                  rw.to_string() +
                  "x" +
                  rh.to_string() +
                  ")",
                )
                abort = true
              } else {
                // swap 尺寸不符仍按实例既有 frame 展开（保留用户原尺寸，
                // 不猜 Smart Layout、不改 frame）。
                if swapped && !size_ok {
                  lossy.push(
                    "sketch_symbol_override_swap_size_mismatch: " + name,
                  )
                }
                if sk_jarr(layer, "layers").length() > 0 {
                  lossy.push("sketch_symbol_instance_layers_ignored: " + name)
                }
                // 优先级：外层实例传来的显式 override（delegated）高于
                // master 内嵌套实例自身的 overrideValues（源默认值）。
                // 先 push delegated，后者同 key 被 keep-first 覆盖。
                let pending : Array[SkOv] = []
                for it in delegated.iter() {
                  pending.push(it)
                }
                for it in own_items.iter() {
                  pending.push(it)
                }
                let scope = sk_override_resolve(
                  pending,
                  master,
                  sym.masters,
                  sym.idx_cache,
                  sym.shared,
                  archive,
                  name,
                  lossy,
                  explicit_count=delegated.length(),
                )
                sym_clone = Some({ master, symbol_id: effective_sid, scale: s })
                sym_scope = Some(scope)
              }
            }
          }
        }
      }
      if abort {
        // 统一 abort 契约：恰好一条实例级 lossy（上面已发）+ 每条
        // own/delegated override 一条 unresolved(instance not expanded)。
        let all : Array[SkOv] = []
        for it in own_items.iter() {
          all.push(it)
        }
        for it in delegated.iter() {
          all.push(it)
        }
        sk_override_report_unexpanded(all, name, lossy)
      }
    }
  } else if cls != "group" &&
    cls != "artboard" &&
    cls != "page" &&
    !sk_is_path_class(cls) {
    lossy.push("sketch_unknown_layer: " + cls + " " + name)
  }
  // 蒙版组降级为纯 bbox Rect 占位：不保留圆角/path 语义。
  if clipped {
    style = { ..style, corner_radius: 0.0, path: "" }
  }
  // 路径感知 override：style_* → textStyle → 显式字段；text/image/visible
  // 在各自分支/这里落位。缩放块之前应用，保证字号/描边只被 gs 乘一次。
  match ov_attrs {
    Some(a) => {
      style = sk_override_apply_style(
        a,
        style,
        ov_text_alpha,
        base_fill_alpha,
        base_ctx_opacity,
        cls,
        name,
        lossy,
      )
      if cls == "text" {
        match a.text {
          Some(t) => text = t
          None => ()
        }
      }
    }
    None => ()
  }
  // 克隆子树样式缩放：raw 派生完成后统一乘一次。
  if sym.ns != "" && gs != 1.0 {
    style = {
      ..style,
      stroke_width: style.stroke_width * gs,
      font_size: style.font_size * gs,
      corner_radius: style.corner_radius * gs,
    }
  }
  // R12：provenance 只在原稿层写入（sym.ns==""）；克隆节点不携带
  // sketch_oid/source_class（不参与 duplicate/导出 raw oid/补丁匹配）。
  // path 节点（含克隆）写 path_frame_w/h = 导入后最终节点尺寸（零维 frame
  // 用 bbox 重建后的 w/h）。非 path 节点保持 0/0。
  let prov_oid = if sym.ns == "" { object_id } else { "" }
  let prov_class = if sym.ns == "" { source_class } else { "" }
  let is_path_node = match style.path.trim() {
    "" | "none" => false
    _ => true
  }
  let (pf_w, pf_h) = if is_path_node { (w, h) } else { (0.0, 0.0) }
  style = {
    ..style,
    sketch_oid: prov_oid,
    source_class: prov_class,
    path_frame_w: pf_w,
    path_frame_h: pf_h,
  }
  let base = Node::make(nid, kind)
  // component 是补丁区分“已展开实例”的持久标记：展开成功的 symbolInstance
  // 节点记 `symbol_instance`，未展开/定义点嵌套实例保持常规 group/frame。
  // 没有它时，“实例子层被全部删除”与“从未展开”在 Project 里不可区分。
  let component = match sym_clone {
    Some(_) => "symbol_instance"
    None => base.component
  }
  let node = {
    ..base,
    name,
    width: Fixed(w),
    height: Fixed(h),
    x: x_override.unwrap_or(Fixed(x)),
    y: y_override.unwrap_or(Fixed(y)),
    layout: match projection {
      Some(p) => Some(p.layout)
      None => None
    },
    component,
    style,
    text,
  }
  if !doc.insert_node(node, parent) {
    warnings.push("sketch_node_insert_failed: " + name)
    return None
  }
  counters[0] = counters[0] + 1
  // flow：源节点的 tap 去向。实例自身照旧导入；克隆子层不复制热区。
  match sk_jobj(layer, "flow") {
    Some(flow) => {
      if sym.ns != "" {
        lossy.push("sketch_symbol_flow_skipped: " + name)
      } else {
        let dest = sk_jstr(flow, "destinationArtboardID")
        if dest != "" {
          match object_map.get(dest) {
            Some(to) => flows.push((board_id, to, nid))
            None => warnings.push("sketch_flow_dest_unknown: " + dest)
          }
        }
      }
    }
    None => ()
  }
  // 实例发射：节点插入成功后再物化 master 子树，保证克隆 ID 以实例 nid
  // 为命名空间前缀（同 master 多实例、重复 objectID 均稳定区分）。
  if sym_clone is Some(c) {
    if sk_jbool(c.master, "hasBackgroundColor", fallback=false) &&
      sk_jbool(c.master, "includeBackgroundColorInInstance", fallback=false) {
      match sk_jobj(c.master, "backgroundColor") {
        Some(bg) => {
          if sk_symbol_take_budget(sym, name + " Background", lossy) {
            let bg_node = {
              ..Node::make(
                sk_import_node_id(doc, "sk_sym_" + nid + "_bg"),
                Rect,
              ),
              name: name + " Background",
              width: Fixed(rw * gs),
              height: Fixed(rh * gs),
              x: Fixed(0.0),
              y: Fixed(0.0),
              style: { ..NodeStyle::default(), fill: sk_color_hex(bg), },
            }
            if doc.insert_node(bg_node, nid) {
              counters[0] = counters[0] + 1
            } else {
              warnings.push("sketch_node_insert_failed: " + name + " Background")
            }
          }
        }
        None => lossy.push("sketch_symbol_background_unsupported: " + name)
      }
    }
    let stack = sym.stack.copy()
    stack.push(c.symbol_id)
    // 克隆帧的 override 是独立命名空间：canonical path 从 master 直接子层
    // 重新开始（ov_prefix 空串）。`sym_scope` 是本帧已解析的 local/swaps/
    // delegated；父帧上下文只通过 pending 传递，不共享 prefix。
    let child_sym = {
      ..sym,
      stack,
      depth: sym.depth + 1,
      scale: gs * c.scale,
      ns: "sk_sym_" + nid + "_",
      ov: sym_scope,
      ov_prefix: "",
      in_master_def: false,
    }
    let mut sidx = 0
    for child in sk_jarr(c.master, "layers").iter() {
      let _ = sk_import_layer(
        archive,
        doc,
        child,
        nid,
        path + "/sym/" + sidx.to_string(),
        board_id,
        object_map,
        flows,
        warnings,
        lossy,
        counters,
        child_sym,
      )
      sidx = sidx + 1
    }
    // 克隆结束：未到达的 local 目标逐条上报（预算耗尽时跳过以免刷屏）。
    match sym_scope {
      Some(scope) =>
        sk_override_report_unreached(scope, name, sym.budget, lossy)
      None => ()
    }
    // 签名不在此处落定：spec 令牌会在整次导入末尾重着色节点，
    // 必须等重着色完成后再按后序 DFS 写 symbol_instance_<sig>
    // （见 sk_finalize_symbol_signatures），否则无编辑补丁会误 detach。
  }
  // 递归子层：Group/未知容器保留层级；Rect/Bitmap/Text 不吸收子层
  // （shapeGroup 的自由路径按外接框降级，已在上面记 lossy）。
  // symbolInstance 的子层是展开产物，统一走上面的克隆发射，不递归原稿 layers。
  let recurse = match kind {
    Group | Frame => cls != "symbolInstance"
    _ => false
  }
  if recurse {
    // 普通容器只延长 canonical 路径前缀，绝不重置 override 作用域
    //（旧实现新建空 Map 才会把后续 text 兄弟的 override 抹掉）。
    // 匿名层（无 oid）追加不可命中哨兵 `#`，其子树不可寻址。
    let child_prefix = if ov_key != "" {
      ov_key + "/"
    } else {
      sym.ov_prefix + "#"
    }
    let child_sym = {
      ..sym,
      ov_prefix: child_prefix,
      in_master_def: sym.in_master_def || cls == "symbolMaster",
    }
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
        child_sym,
        x_override=xo,
        y_override=yo,
      )
      idx = idx + 1
    }
  }
  Some(nid)
}

///|
/// 展开实例签名落定（整次导入末尾、spec 重着色之后）：对每个 Document
/// 从根做**后序 DFS**——先递归子层、再处理本节点。只有内层签名先落定，
/// 外层 `write_node_json` 嵌入的才是内层最终 `<sig>`，与补丁侧按存储
/// component 重算签名一致。禁止用 Map.keys() 普通遍历（顺序不确定）。
fn sk_finalize_symbol_signatures(project : Project) -> Unit {
  for bid in project.artboards.keys() {
    match project.artboards.get(bid) {
      Some(ab) => sk_finalize_sig_nodes(ab.doc, ab.doc.root_id)
      None => ()
    }
  }
}

///|
fn sk_finalize_sig_nodes(doc : Document, id : String) -> Unit {
  match doc.nodes.get(id) {
    Some(n) => {
      let kids = n.children.copy()
      for cid in kids.iter() {
        sk_finalize_sig_nodes(doc, cid)
      }
      if n.component == "symbol_instance" {
        let sig = sk_symbol_children_signature(doc, id)
        let _ = doc.update_node(id, fn(m) {
          { ..m, component: "symbol_instance_" + sig }
        })
      }
    }
    None => ()
  }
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
  // 符号索引先于建板：实例可引用任意页（含实例之后的 Symbols 页）的 master。
  // 索引只读，不建板、不写 object_map。
  let masters = sk_index_symbol_masters(archive, page_files, warnings, lossy)
  // 共享样式容器先建索引：override 的 textStyle/layerStyle 按文档级 id 查找。
  let shared_styles = match archive.json("document.json") {
    Ok(document) => sk_shared_styles_build(document)
    Err(_) => SkSharedStyles::default()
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
  // 根符号环境：每块板共用同一 masters/预算；派生环境在递归里按值拷贝。
  let sym_root : SkSymCtx = {
    masters,
    stack: [],
    depth: 0,
    scale: 1.0,
    ns: "",
    ov: None,
    ov_prefix: "",
    shared: shared_styles,
    idx_cache: Map([]),
    in_master_def: false,
    budget: [SK_SYMBOL_NODE_BUDGET],
    oid_counts: Map([]),
  }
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
        sym_root,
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
  // spec 重着色完成后再按后序 DFS 落定展开实例签名：否则无编辑补丁会把
  // 导入期的重着色当成用户编辑并 detach。
  sk_finalize_symbol_signatures(project)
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
